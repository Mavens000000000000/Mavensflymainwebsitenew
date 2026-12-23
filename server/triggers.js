/**
 * Firestore triggers, without Cloud Functions: Admin SDK listeners.
 *
 * This is the delicate half of the Coolify migration. A Cloud Functions
 * trigger fires exactly once per event; an `onSnapshot` listener replays
 * the CURRENT state of its query every time the process starts. So every
 * handler here is anchored to a durable processed-marker on the document
 * itself — never to process memory — and a restart can re-read but never
 * re-send:
 *
 *   collection            marker                     restart behaviour
 *   ─ notificationOutbox  delivered == true          query excludes done docs
 *   ─ inquiries/bookings/ fanout.done == true        re-read, skipped in code;
 *     hotelRequests                                  docs older than 6h are
 *                                                    additionally treated as
 *                                                    backfill by fanOut itself
 *   ─ (refanout)          fanoutRetry flag deleted   flag cleared BEFORE the
 *                                                    resend, so a crash mid-
 *                                                    resend does not loop
 *   ─ hotelRequests email customerNotified stamp     at most one email per
 *                                                    request, ever
 *   ─ vendorMessages      sent == true               query excludes sent docs;
 *                                                    failed sends retry via
 *                                                    the hourly flush, not by
 *                                                    hammering in a loop
 *
 * Two in-memory guards complement the markers (they bound behaviour
 * WITHIN one process lifetime; the markers own correctness ACROSS them):
 *  - `inFlight`: a marker write races the next snapshot notification, so
 *    a doc being processed is never entered twice concurrently.
 *  - `attempted`: a failed delivery writes an error field, which is
 *    itself a document change; without this set, the failure write would
 *    re-trigger the handler and hammer the failing dependency forever.
 *    One attempt per doc per process; restarts and the hourly flush are
 *    the retry schedule.
 *
 * Read cost: every request-collection listener is WINDOWED (leads 60
 * days, hotelRequests a year), so a restart's initial snapshot is
 * bounded instead of replaying the whole history. The desk buttons that
 * must work on a request of any age — row repair, resend, retry
 * customer delivery — ride three tiny equality listeners on their flags,
 * whose snapshots are empty except in the seconds between a press and
 * its processing. fanOut's own 6-hour backfill rule keeps the window
 * safe for fan-out; the durable once-stamps (customerNotified,
 * vendorOutcome, vendorWon) keep it safe for the announcements.
 */

const { SOURCES, fanOut, repairRequestRows } =
  require("../functions/request-fanout");
const { announceQuoteSelection, announceCustomerConfirmed } =
  require("../functions/quote-outcome");
const { notifyCustomer, notifyCustomerWhatsApp } =
  require("../functions/customer-email");
const { extractTicket } = require("../functions/ticket-extract");
const { extractDocument } = require("../functions/document-extract");
const { deliverOutbox } = require("../functions/notify-outbox");
const { ringForPayment } = require("../functions/desk-notices");
const { deliverVendorMessage } = require("../functions/vendor-message");
const { twilioConfig, sendWhatsApp } = require("../functions/twilio");

/**
 * @param db         Firestore (Admin SDK; emulator in tests)
 * @param opts.messaging   admin.messaging() or null to skip FCM
 * @param opts.FieldValue  admin.firestore.FieldValue (for delete())
 * @param opts.log         structured logger
 * @param opts.fetchImpl   injected for tests; defaults to global fetch
 * @returns { stop() } — detaches every listener (used by tests to prove
 *          a restart cannot double-send)
 */
function startListeners(db, { messaging = null, FieldValue, log,
  fetchImpl = fetch, extractFn = extractTicket,
  extractDocFn = extractDocument }) {
  const unsubs = [];
  const inFlight = new Set();
  const attempted = new Set();
  // hotelRequests doc id -> last seen selectedQuoteId, so the email
  // handler can detect the transition the Cloud Function saw as
  // before/after. Only the one field is kept, not the document.
  const prevSelected = new Map();
  // inquiry doc id -> the handling-lock fields as last seen, so the
  // Wave G handling alerts can compare before/after the way a Cloud
  // Function trigger would. Slim on purpose: the whole document is
  // not needed to know who held the lock, and the window is bounded.
  // First sight records and says nothing — a lead already handled at
  // boot must not announce "started handling" (see
  // functions/lead-handling-alerts.js).
  const prevHandling = new Map();
  // booking doc id -> the track-mirror signature last written, so a
  // booking is re-mirrored only when a field the tracker reads moves
  // (functions/booking-track-mirror.js). First sight mirrors — a
  // booking created while the server was down is exactly the one the
  // customer will track first — and the write is an idempotent
  // merge-set on the reference, so a boot replay rewrites the same
  // document with the same values rather than duplicating anything.
  const prevBookingTrack = new Map();
  // The two AI-extraction listeners were plain `collection.onSnapshot()`
  // with no window, so every process start billed one read per
  // document in hotelQuotes (one per vendor per request, for ever) and
  // bookingDocuments, and kept both whole collections resident for
  // diffing — thousands of reads per restart against a 50,000/day
  // free quota, on a day with three deploys. Everything the extractor
  // could still usefully read was written in the last month; a desk
  // "Re-run extraction" on something older than that re-triggers
  // nothing, which is the documented edge of this window.
  const extractSince = new Date(Date.now() - 30 * 86400000).toISOString();

  const withGuard = async (key, fn) => {
    if (inFlight.has(key)) return;
    inFlight.add(key);
    try {
      await fn();
    } catch (e) {
      log.error("trigger handler failed", { key, error: String(e).slice(0, 500) });
    } finally {
      inFlight.delete(key);
    }
  };

  // ── confirmedBookings → the owner's booking sheet ─────────────────────
  //
  // Every change to a confirmed booking is mirrored into "MavensFLY
  // Confirmed Booking Data", one row per booking, forever. Three
  // properties matter and each is deliberate:
  //
  //   ASYNC. Nothing here is on the console's save path. A booking must
  //   never fail to save because a spreadsheet is unreachable — the
  //   brief's rule, and the same rule the vendor fan-out has followed
  //   since the incident that produced it.
  //
  //   BOUNDED. The query is `updatedAt > startup`, so a restart replays
  //   nothing and the listener costs no reads on a quiet day. Anything
  //   older that still owes the sheet a write is picked up by the heal
  //   pass in crons.js.
  //
  //   SELF-TERMINATING. Recording the outcome writes to the booking,
  //   which fires this listener again. `needsMirror` compares the
  //   stamp's `for` to `updatedAt`, so the second event is a no-op
  //   instead of the infinite loop it would otherwise be.
  const bookingCutoffIso = new Date().toISOString();
  // The previous version of each booking this process has seen, so a
  // change can be compared rather than guessed at. Only what the alert
  // rules read is needed, but keeping the whole document is simpler and
  // the window is bounded by the query above.
  const bookingPrev = new Map();
  unsubs.push(
    db.collection("confirmedBookings")
      .where("updatedAt", ">", bookingCutoffIso)
      .onSnapshot((snap) => {
        for (const change of snap.docChanges()) {
          if (change.type === "removed") continue;
          const doc = change.doc;
          const data = doc.data() || {};
          // eslint-disable-next-line global-require
          const bm = require("../functions/booking-mirror.js");
          if (!bm.needsMirror(data)) continue;
          // The `attempted` set, like the outbox and both extract
          // handlers. withGuard only dedupes what is IN FLIGHT — it
          // releases the key in its finally — and a failed mirror
          // writes `bookingMirror: {status:"error", attempts, error}`
          // onto the very document this listener watches. That write is
          // a change, needsMirror is still true, and the handler runs
          // again: the header at the top of this file describes exactly
          // this loop and every other listener here already guards
          // against it. The 5-minute heal pass in crons.js is the retry
          // schedule, which is the whole reason it exists.
          const mirrorKey = `bookingmirror:${doc.id}:${data.updatedAt}`;
          if (attempted.has(mirrorKey)) continue;
          attempted.add(mirrorKey);
          withGuard(mirrorKey, async () => {
            // eslint-disable-next-line global-require
            const { postGateway } = require("../functions/request-fanout");
            const settings =
              (await db.doc("settings/integrations").get()).data() || {};
            await bm.syncBookingToSheet(db, doc.ref, data,
              { postGateway, settings, log });
            // …and tell whoever needs to know. Deliberately after the
            // mirror and inside the same guard: neither is on the
            // console's save path, and a failure in one must not stop
            // the other.
            // eslint-disable-next-line global-require
            const alerts = require("../functions/booking-alerts.js");
            // eslint-disable-next-line global-require
            const { queueStaffNotification } =
              require("../functions/notify-outbox.js");
            const before = bookingPrev.get(doc.id) || null;
            bookingPrev.set(doc.id, data);
            await alerts.raiseBookingAlerts(db, data, {
              queue: queueStaffNotification,
              change: { before, after: data },
              // A booking this process has never seen is only NEW if it
              // was created since it started watching. Without this, an
              // edit to a three-month-old booking announces it as
              // freshly confirmed on every deploy.
              newSince: bookingCutoffIso,
            });
          });
        }
      }, (e) => log.error("confirmedBookings listener", {
        error: String(e).slice(0, 300),
      })));

  // ── notificationOutbox → WhatsApp + FCM ────────────────────────────────
  // The Flutter writer always sets `delivered: false`, so the marker is
  // queryable and a restart's initial snapshot contains only real work.
  unsubs.push(
    db.collection("notificationOutbox")
      .where("delivered", "==", false)
      .onSnapshot((snap) => {
        for (const change of snap.docChanges()) {
          if (change.type === "removed") continue;
          const doc = change.doc;
          const key = `outbox:${doc.id}`;
          if (attempted.has(key)) continue;
          attempted.add(key);
          withGuard(key, async () => {
            const r = await deliverOutbox(db, messaging, doc.data() || {},
              doc.ref, { sendWhatsApp, twilioConfig }) || {};
            // deliverOutbox distinguishes five outcomes and this logged
            // "delivered" for all of them. Somebody reading the
            // container log because the ticketing desk never got a
            // 20-hour deadline alert found `notification delivered` for
            // the exact document Twilio had rejected five times.
            const verdict = r.skipped ? `skipped: ${r.skipped}`
              : r.deferred ? `deferred: ${r.deferred}`
                : r.retrying ? "retrying after a failure"
                  : r.failed ? "FAILED — gave up" : "delivered";
            const line = `notification ${verdict}`;
            if (r.failed) log.error(line, { id: doc.id });
            else log.info(line, { id: doc.id });
          });
        }
      }, (e) => log.error("outbox listener error", { error: String(e) }))
  );

  // ── paymentSubmissions → the bell of the Accounts desk by name ─────────
  // The route that takes a payment in rings the department; the database
  // shows that notice to Accounts only. Watched is what still waits, so a
  // restart replays little, and a copy that is there is left as it is.
  unsubs.push(
    db.collection("paymentSubmissions")
      .where("status", "==", "pending")
      .onSnapshot((snap) => {
        for (const change of snap.docChanges()) {
          if (change.type !== "added") continue;
          const doc = change.doc;
          withGuard(`payment:${doc.id}`,
            () => ringForPayment(db, doc.id, doc.data()));
        }
      }, (e) => log.error("paymentSubmissions listener error",
        { error: String(e) }))
  );

  // ── request collections: fan-out + resend + customer email ────────────
  // One listener per collection covers what used to be three functions
  // (distribute_*, refanout_*, and for hotelRequests also
  // emailCustomerOnApproval), because they all watch the same documents.
  // The lead collections (inquiries/bookings) grow with campaign
  // lifetime, and every restart re-delivered the FULL initial snapshot
  // of both — thousands of documents billed to re-establish "nothing to
  // do" (their fan-outs are long done). A rolling window bounds that:
  // new documents always carry a fresh createdAt, and an OLD lead
  // edited beyond the window has fanout.done anyway. hotelRequests is
  // deliberately NOT windowed — the desk legitimately approves and
  // confirms requests weeks old, and those transitions must be seen.
  const leadCutoffIso =
    new Date(Date.now() - 60 * 24 * 3600_000).toISOString();
  // hotelRequests gets a YEAR — the desk legitimately approves and
  // confirms requests weeks old, and a year is far beyond any request
  // that is still being worked. What survives beyond the window are the
  // DESK BUTTONS: rowRepair, fanoutRetry and notifyCustomerRetry each
  // get their own equality listener, whose snapshots are almost always
  // empty (the flags are deleted the moment they are processed), so a
  // repair or resend pressed on a request of ANY age is still seen.
  // The one thing that goes quiet beyond the window is the AUTOMATIC
  // approval email on a >1-year-old request — and the desk's "Retry
  // customer delivery" button is the recovery for exactly that.
  const requestCutoffIso =
    new Date(Date.now() - 365 * 24 * 3600_000).toISOString();
  // A doc inside the window that carries a flag is delivered by TWO of
  // these listeners. The guard key alone only stops CONCURRENT double
  // handling, so each flag sighting is deduped on the document's
  // updateTime: both listeners see the same revision, the first one
  // wins, and a later re-press (a new revision) processes again.
  const flagSeen = new Set();
  const seenFlag = (flag, collection, doc) => {
    const rev = doc.updateTime && doc.updateTime.toMillis
      ? doc.updateTime.toMillis() : "";
    const key = `${flag}:${collection}:${doc.id}:${rev}`;
    if (flagSeen.has(key)) return true;
    flagSeen.add(key);
    return false;
  };
  for (const collection of SOURCES) {
    // `primary: false` marks the flag listeners: a processed flag makes
    // the doc LEAVE that query as a "removed" event while the document
    // itself still exists, and that event must not clear the in-memory
    // selection state the primary listener maintains.
    const queries = collection === "hotelRequests"
      ? [
          { primary: true,
            base: db.collection(collection)
              .where("createdAt", ">", requestCutoffIso) },
          { primary: false,
            base: db.collection(collection)
              .where("rowRepair", "==", true) },
          { primary: false,
            base: db.collection(collection)
              .where("fanoutRetry", "==", true) },
          { primary: false,
            base: db.collection(collection)
              .where("notifyCustomerRetry", "==", true) },
        ]
      : [{ primary: true,
          base: db.collection(collection)
            .where("createdAt", ">", leadCutoffIso) }];
    for (const { primary, base } of queries) {
    unsubs.push(
      base.onSnapshot((snap) => {
        for (const change of snap.docChanges()) {
          const doc = change.doc;
          const data = doc.data() || {};

          if (change.type === "removed") {
            if (primary) {
              prevSelected.delete(doc.id);
              prevHandling.delete(doc.id);
              prevBookingTrack.delete(doc.id);
            }
            continue;
          }

          // A lead's first sight: its owner field, status, department
          // and duplicate check (functions/lead-ownership.js), and a
          // supplier request's lead. Each is marked on the document, so
          // a replayed snapshot does nothing.
          if (primary && change.type === "added") {
            if (collection === "hotelRequests" && !data.leadMirror) {
              withGuard(`leadmirror:${doc.id}`, () =>
                require("../functions/lead-ownership.js")
                  .mirrorRequestLead(db, doc.id, data)
                  .catch((e) => log.error("lead mirror failed", {
                    id: doc.id, error: String(e) })));
            } else if (collection !== "hotelRequests" && !data.intakeAt) {
              withGuard(`leadintake:${collection}:${doc.id}`, () =>
                require("../functions/lead-ownership.js")
                  .intakeLead(db, collection, doc.id, data)
                  .catch((e) => log.error("lead intake failed", {
                    id: doc.id, error: String(e) })));
            }
          }

          // Row repair: rewrite the grey request columns in the
          // supplier's sheet and tell NOBODY. A resend would re-WhatsApp
          // every supplier, which to correct a mislabelled cell is worse
          // than the mislabelled cell.
          if (data.rowRepair === true) {
            if (seenFlag("rowrepair", collection, doc)) continue;
            withGuard(`rowrepair:${collection}:${doc.id}`, async () => {
              await doc.ref
                .update({ rowRepair: FieldValue.delete() })
                .catch(() => {});
              try {
                const r = await repairRequestRows(db, collection, doc.id);
                await doc.ref.update({ rowRepairResult: {
                  at: new Date().toISOString(), ...r } }).catch(() => {});
                log.info("row repair done", { collection, id: doc.id,
                  service: r.service || "", vendors: (r.vendors || []).length });
              } catch (e) {
                await doc.ref.update({ rowRepairResult: {
                  at: new Date().toISOString(), ok: false,
                  error: String(e).slice(0, 400) } }).catch(() => {});
              }
            });
            continue;
          }

          if (data.fanoutRetry === true &&
              seenFlag("refanout", collection, doc)) {
            // Another of the overlapping listeners already handled this
            // exact revision of the flag — see flagSeen above.
          } else if (data.fanoutRetry === true) {
            // Resend on demand. Same code path as the refanout_* functions:
            // clear the flag FIRST so a failure inside fanOut cannot loop,
            // then re-run the SAME fan-out with the guard stripped. The
            // Apps Script is idempotent on requestId, so a supplier who
            // already has the row cannot receive it twice.
            withGuard(`refanout:${collection}:${doc.id}`, async () => {
              await doc.ref
                .update({ fanoutRetry: FieldValue.delete() })
                .catch(() => {});
              try {
                const { fanout, fanoutRetry, ...clean } = data;
                // manual:true — the desk's "Send to vendors" click releases
                // requests held by autoFanout=false or a fixed field.
                await fanOut(db, collection, doc.id, clean,
                  sendWhatsApp, twilioConfig, undefined, { manual: true, log });
                log.info("refanout done", { collection, id: doc.id });
              } catch (e) {
                await doc.ref
                  .update({ fanout: { done: true, error: String(e).slice(0, 400) } })
                  .catch(() => {});
              }
            });
          } else if (change.type === "added" &&
            !(data.fanout && (data.fanout.done || data.fanout.held))) {
            // First sight of an unprocessed request. On a restart this
            // branch re-reads old unmarked docs too — fanOut's isBackfill
            // rule (created more than 6h ago) marks those done WITHOUT
            // sending, so a long outage cannot flood suppliers on boot.
            withGuard(`fanout:${collection}:${doc.id}`, async () => {
              try {
                await fanOut(db, collection, doc.id, data,
                  sendWhatsApp, twilioConfig, undefined, { log });
                log.info("fanout done", { collection, id: doc.id });
              } catch (e) {
                // Never leave it unmarked: an unmarked doc would be
                // retried on every restart, and a retried fan-out means
                // duplicate sheet rows if the failure was partial.
                await doc.ref
                  .update({ fanout: { done: true, error: String(e).slice(0, 400) } })
                  .catch(() => {});
              }
            });
          }

          // Handling-lock alerts — inquiries only (v1.3.0 Wave G).
          // The staff app writes `handledBy` + an `activity` row in
          // one transaction; this compares the lock fields against
          // the last version this process saw and raises at most one
          // of lead.handled / lead.released / lead.reassigned. A
          // status-only change or a note add does not move
          // `handledBy`, so it raises none of them — lead.status
          // already covers those. The 60-day window above is the
          // documented trade-off: a lead claimed more than 60 days
          // after it arrived is outside this listener (the lock and
          // the activity row still record it; only the ping is
          // missed). The guard key carries the transition itself, so
          // a claim and a release a second apart are two events, not
          // one dropped by the in-flight guard.
          if (collection === "inquiries") {
            const prev = prevHandling.get(doc.id) || null;
            prevHandling.set(doc.id, {
              handledBy: data.handledBy,
              handledByName: data.handledByName,
              name: data.name,
              department: data.department,
              dept: data.dept,
              handledAt: data.handledAt,
              updatedAt: data.updatedAt,
            });
            if (prev &&
                String(prev.handledBy || "").toLowerCase() !==
                  String(data.handledBy || "").toLowerCase()) {
              const stamp = (data.updatedAt &&
                  typeof data.updatedAt.toMillis === "function")
                ? data.updatedAt.toMillis()
                : String(data.updatedAt || data.handledAt || "");
              withGuard(
                `handling:${doc.id}:${prev.handledBy || ""}->` +
                  `${data.handledBy || ""}:${stamp}`,
                async () => {
                  // eslint-disable-next-line global-require
                  const { raiseHandlingAlerts } =
                    require("../functions/lead-handling-alerts.js");
                  // eslint-disable-next-line global-require
                  const { queueStaffNotification } =
                    require("../functions/notify-outbox.js");
                  await raiseHandlingAlerts(db, doc.id, {
                    queue: queueStaffNotification,
                    change: { before: prev, after: data },
                    log,
                  });
                });
            }
          }

          // Booking → tracker mirror (T-9). A package/visa booking
          // writes `bookings` and no `hotelRequestStatus` document, so
          // /track answered found:false for every HTML booking. This
          // mirrors the booking into the collection the tracker
          // reads, keyed by its requestRef, whenever a field the
          // tracker reads moves (the signature). The write never
          // touches the booking itself, so it cannot re-trigger this
          // listener; and it is a merge-set on a deterministic id,
          // so a replay rewrites one document instead of duplicating
          // it. The 60-day window above is the documented edge: a
          // booking older than that, confirmed by the desk, keeps
          // the mirror it got inside the window.
          if (collection === "bookings") {
            // eslint-disable-next-line global-require
            const btm = require("../functions/booking-track-mirror.js");
            const sig = btm.trackMirrorSignature(data);
            if (prevBookingTrack.get(doc.id) !== sig) {
              prevBookingTrack.set(doc.id, sig);
              withGuard(`bookingtrack:${doc.id}:${sig}`, async () => {
                await btm.mirrorBookingToTrack(db, data, { log });
              });
            }
          }

          // Customer email on rate selection — hotelRequests only.
          // The Cloud Function saw before/after; a listener sees only
          // "now", so the last seen selectedQuoteId is kept in memory.
          // On first sight (boot, or created during downtime) `before`
          // is undefined: that deliberately treats an existing selection
          // as "just selected" so approvals made while the server was
          // down still reach the customer — and the durable
          // customerNotified stamp guarantees at most one email per
          // request no matter how many restarts replay this.
          if (collection === "hotelRequests") {
            // The desk's Retry button for customer delivery: clears the
            // once-stamps and re-runs BOTH channels. Flag cleared first
            // so a crash mid-retry cannot loop.
            if (data.notifyCustomerRetry === true) {
              if (seenFlag("notify-retry", collection, doc)) continue;
              withGuard(`notify-retry:${doc.id}`, async () => {
                await doc.ref.update({
                  notifyCustomerRetry: FieldValue.delete(),
                }).catch(() => {});
                const { customerNotified, customerWaNotified,
                  notifyCustomerRetry, ...clean } = data;
                try {
                  const verdict = await notifyCustomer(db, fetchImpl,
                    doc.id, { selectedQuoteId: "" }, clean);
                  log.info("customer email retry", { id: doc.id, verdict });
                } catch (e) {
                  log.error("customer email retry failed",
                    { id: doc.id, error: String(e).slice(0, 200) });
                }
                const wv = await notifyCustomerWhatsApp(db, doc.id, clean,
                  { sendWhatsApp, twilioConfig }).catch((e) => String(e));
                log.info("customer wa retry", { id: doc.id, verdict: wv });
              });
              continue;
            }
            const before = { selectedQuoteId: prevSelected.get(doc.id) };
            const justSelected = !!data.selectedQuoteId &&
              data.selectedQuoteId !== before.selectedQuoteId;
            prevSelected.set(doc.id, data.selectedQuoteId);

            // Tell the SUPPLIERS where they stand — separately from the
            // customer email, and not conditional on it. Whether we
            // email the customer is a marketing setting; whether a
            // supplier who quoted for us finds out they lost is a
            // matter of not wasting their time. A vendor holding space
            // for a booking that is never coming loses money on our
            // behalf, so "lost" is said immediately, to everyone asked.
            // Restart guard: on boot the initial snapshot delivers
            // every request as "added" with no previous state, so every
            // request that EVER had a selection looked freshly
            // selected — and each deploy re-WhatsApped suppliers about
            // outcomes from days ago. vendorOutcome is the durable
            // record of what was already announced: same quote id (or,
            // for legacy stamps without one, any outcome seen during a
            // boot replay) means the suppliers were already told.
            const outcome = data.vendorOutcome || {};
            const alreadyAnnounced = outcome.selectedQuoteId
              ? outcome.selectedQuoteId === String(data.selectedQuoteId)
              : (before.selectedQuoteId === undefined &&
                  !!data.vendorOutcome);
            if (justSelected && !alreadyAnnounced) {
              // Keyed on the QUOTE, not the request. The desk can
              // approve A and, seeing the wrong row, approve B ten
              // seconds later; with a per-request key B's change
              // arrived while A's announce and email were still in
              // flight, withGuard dropped it silently, prevSelected
              // had already moved to B, and nothing ever re-ran — the
              // customer held A's price, A's supplier was told it won.
              withGuard(`vendorstatus:${doc.id}:${data.selectedQuoteId}`, () =>
                announceQuoteSelection(db, doc.id, data, { log })
                  .catch((e) => log.error("vendor status announce failed",
                    { id: doc.id, error: String(e).slice(0, 300) })));
            }

            // The desk's "Move to: Confirmed" chip — tell the WINNING
            // supplier the customer confirmed. The function existed and
            // was exported; nothing ever called it, so the sheet said
            // QUOTATION WON — CONFIRMED only in the template registry.
            // `vendorWon` is the durable once-marker the announce
            // itself stamps, so a restart can never re-ping a supplier
            // who was already told.
            if (String(data.status || "") === "CONFIRMED" &&
                !data.vendorWon &&
                (data.vendorOutcome || {}).selectedVendor) {
              withGuard(`vendorwon:${doc.id}`, () =>
                announceCustomerConfirmed(db, doc.id, data, { log })
                  .catch((e) => log.error("vendor won announce failed",
                    { id: doc.id, error: String(e).slice(0, 300) })));
            }

            withGuard(`email:${doc.id}:${data.selectedQuoteId || ""}`, async () => {
              let emailVerdict = "";
              try {
                const verdict = await notifyCustomer(
                  db, fetchImpl, doc.id, before, data);
                emailVerdict = verdict;
                if (verdict !== "no selection change" &&
                    verdict !== "already notified") {
                  await doc.ref
                    .update({ customerEmail: { at: new Date().toISOString(), verdict } })
                    .catch(() => {});
                  log.info("customer email", { id: doc.id, verdict });
                }
              } catch (e) {
                await doc.ref
                  .update({
                    customerEmail: {
                      at: new Date().toISOString(),
                      verdict: `failed: ${String(e).slice(0, 300)}`,
                    },
                  })
                  .catch(() => {});
              }
              // WhatsApp rides the same transition, after the email —
              // its own once-stamp keeps it single-shot across restarts.
              const justSelected = !!data.selectedQuoteId &&
                data.selectedQuoteId !== before.selectedQuoteId;
              if (justSelected) {
                // §11 — the WhatsApp waits for the email to go unread.
                //
                // Both channels used to fire at once. That is one
                // message too many for the customer already reading the
                // email, and it spends the WhatsApp at the moment it is
                // least useful. It is deferred ONLY when there is
                // something to wait for: a request with no email
                // address, or a quotation whose email did not go, gets
                // the WhatsApp immediately as before — waiting on an
                // email that will never arrive is how a customer ends up
                // hearing nothing at all.
                let armed = false;
                try {
                  const t = await db.collection("quoteFallback")
                    .doc(doc.id).get();
                  armed = t.exists;
                } catch { /* treat as not armed: send now */ }
                if (armed) {
                  log.info("customer whatsapp deferred", { id: doc.id });
                }
                const wv = armed ? "deferred (email tracking armed)"
                  : await notifyCustomerWhatsApp(db, doc.id, data,
                    { sendWhatsApp, twilioConfig }).catch((e) => String(e));
                if (wv !== "already notified" && wv !== "no selection") {
                  log.info("customer whatsapp", { id: doc.id, verdict: wv });
                }
                // The customer's tracker gets the SAFE flight details —
                // exactly the reviewed ticket fields the email carries.
                // No vendor identity, no cost, no margin: those fields
                // do not exist on the ticket map by construction.
                // Skipped on boot replays ("already notified"): the
                // mirror was copied when the approval really happened,
                // and re-copying it on every restart was a quote read
                // plus a status write per approved request per boot.
                if (emailVerdict !== "already notified") {
                try {
                  const qd = (await db.collection("hotelQuotes")
                    .doc(String(data.selectedQuoteId)).get()).data() || {};
                  if (qd.ticket && (data.number || data.requestRef)) {
                    await db.collection("hotelRequestStatus")
                      .doc(String(data.number || data.requestRef))
                      .set({ ticket: qd.ticket }, { merge: true });
                  }
                } catch { /* the tracker extra never blocks approval */ }
                }
              }
            });
          }
        }
      }, (e) => log.error("request listener error", { collection, error: String(e) }))
    );
    }
  }

  // ── hotelQuotes with a screenshot → AI ticket extraction ───────────────
  // Background by design: the quote is already imported and visible on
  // the desk before extraction starts, and whatever the AI reads lands
  // as an UPDATE the desk reviews and can correct. extractStatus is the
  // durable once-marker: unconfigured/failed/needs_review all set it, so
  // a restart can never re-bill the same screenshot. The desk's
  // "Re-run extraction" clears the field, which re-triggers this.
  // ── hotelQuotes: fresh ones by syncedAt, re-runs by request ──────
  // The desk's "Re-run extraction" and the boot recovery sweep stamp
  // extractRequestedAt, so a quote of ANY age they point at is seen —
  // the dedicated-flag pattern every other desk button uses (§15 of
  // the server rig: "desk buttons work at any age"). `attempted`
  // dedupes a document both queries return.
  const onQuoteChanges = (snap) => {
      for (const change of snap.docChanges()) {
        if (change.type === "removed") continue;
        const doc = change.doc;
        const q = doc.data() || {};
        const imageUrl = q.archivedUrl || q.attachmentUrl || "";
        if (!imageUrl || q.extractStatus) continue;
        const key = `extract:${doc.id}`;
        if (attempted.has(key)) continue;
        attempted.add(key);
        withGuard(key, async () => {
          try {
            // Anthropic key/model: write-only vault (Admin -> Email & AI
            // Setup) wins, env stays the fallback inside extractTicket.
            let ai = {};
            try {
              ai = (await db.doc("secrets/anthropic").get()).data() || {};
            } catch { /* env fallback */ }
            const r = await extractFn({
              imageUrl, fetchImpl,
              ...(ai.apiKey ? { apiKey: ai.apiKey } : {}),
              ...(ai.model ? { model: ai.model } : {}),
            });
            await doc.ref.update({
              ticket: r.fields,
              extractStatus: r.status,
              extractNote: r.note || "",
              extractMissing: r.missing || [],
              extractedAt: new Date().toISOString(),
            });
            log.info("ticket extracted",
              { id: doc.id, status: r.status });
          } catch (e) {
            // Transport-level failure: marked, visible, retryable from
            // the desk — never a silent loop, never a lost quote.
            await doc.ref.update({
              extractStatus: "failed",
              extractNote: String(e).slice(0, 300),
              extractedAt: new Date().toISOString(),
            }).catch(() => {});
          } finally {
            // The update above re-fires this listener; extractStatus
            // being set makes it a no-op. Allow desk-triggered re-runs.
            attempted.delete(key);
          }
        });
      }
  };
  const onQuoteError = (e) =>
    log.error("extract listener error", { error: String(e) });
  unsubs.push(
    db.collection("hotelQuotes").where("syncedAt", ">=", extractSince)
      .onSnapshot(onQuoteChanges, onQuoteError));
  unsubs.push(
    db.collection("hotelQuotes")
      .where("extractRequestedAt", ">=", extractSince)
      .onSnapshot(onQuoteChanges, onQuoteError));

  // ── bookingDocuments → AI reading, per service (§7) ───────────────────
  // Background, like the ticket extraction above and for the same
  // reasons: the document is already filed and openable from the desk
  // before this starts, and whatever is read lands as an UPDATE a person
  // reviews. `extractStatus` is the durable once-marker — unconfigured,
  // failed and needs_review all set it — so a restart can never re-bill
  // the same document, and clearing it from the desk re-runs the read.
  //
  // The service key travels with the document (it was resolved from the
  // sheet tab it arrived on), so a hotel voucher is read with the hotel
  // field list and never the flight one.
  const onDocumentChanges = (snap) => {
      for (const change of snap.docChanges()) {
        if (change.type === "removed") continue;
        const doc = change.doc;
        const b = doc.data() || {};
        const url = b.archivedUrl || b.documentUrl || "";
        if (!url || b.extractStatus) continue;
        const key = `docextract:${doc.id}`;
        if (attempted.has(key)) continue;
        attempted.add(key);
        withGuard(key, async () => {
          try {
            let ai = {};
            try {
              ai = (await db.doc("secrets/anthropic").get()).data() || {};
            } catch { /* env fallback inside the extractor */ }
            const r = await extractDocFn({
              url, serviceKey: b.serviceKey || "", fetchImpl,
              ...(ai.apiKey ? { apiKey: ai.apiKey } : {}),
              ...(ai.model ? { model: ai.model } : {}),
            });
            await doc.ref.update({
              extracted: r.fields,
              extractStatus: r.status,
              extractNote: r.note || "",
              extractMissing: r.missing || [],
              extractedAt: new Date().toISOString(),
            });
            // The desk reads the request, not this collection, so the
            // summary rides across. Reference and fields only — no
            // amount is copied onto the request, because nothing read
            // off a document may touch the selling chain.
            //
            // Filed under the phase the pull stamped. Every reading
            // used to land in vendorBooking — so the ISSUED ticket's
            // reading overwrote the held reservation's, the desk card
            // lost the hold's facts, and the voucher, which reads only
            // issuedDocument.extracted (voucher-model.js), answered
            // "No service date could be read" for every request whose
            // supplier had filed an issued document. The Issue voucher
            // button could only refuse.
            if (b.requestId) {
              const slot = b.phase === "issued" ? "issuedDocument"
                : "vendorBooking";
              await db.collection("hotelRequests").doc(String(b.requestId))
                .set({
                  [slot]: {
                    extracted: r.fields,
                    extractStatus: r.status,
                    extractedAt: new Date().toISOString(),
                  },
                }, { merge: true }).catch(() => {});
            }
            log.info("booking document read",
              { id: doc.id, service: b.serviceKey || "", status: r.status });
          } catch (e) {
            await doc.ref.update({
              extractStatus: "failed",
              extractNote: String(e).slice(0, 300),
              extractedAt: new Date().toISOString(),
            }).catch(() => {});
          } finally {
            attempted.delete(key);
          }
        });
      }
  };
  const onDocumentError = (e) =>
    log.error("booking extract listener error", { error: String(e) });
  unsubs.push(
    db.collection("bookingDocuments").where("at", ">=", extractSince)
      .onSnapshot(onDocumentChanges, onDocumentError));
  // Same dedicated flag as the quotes: a re-read asked for from the
  // desk or the recovery sweep is seen whatever the document's age.
  unsubs.push(
    db.collection("bookingDocuments")
      .where("extractRequestedAt", ">=", extractSince)
      .onSnapshot(onDocumentChanges, onDocumentError));

  // ── vendorMessages → WhatsApp to the supplier ──────────────────────────
  // Quiet-hours deferred messages (they carry sendAfter) return
  // "deferred" and are NOT marked attempted — the hourly flush owns
  // them. A real failure writes sent:false + error, which is why the
  // attempted set exists: that write must not re-trigger the send.
  unsubs.push(
    db.collection("vendorMessages")
      .where("sent", "==", false)
      .onSnapshot((snap) => {
        for (const change of snap.docChanges()) {
          if (change.type === "removed") continue;
          const doc = change.doc;
          const key = `vmsg:${doc.id}`;
          if (attempted.has(key)) continue;
          withGuard(key, async () => {
            const verdict = await deliverVendorMessage(
              db, doc.data() || {}, doc.ref, { sendWhatsApp, twilioConfig });
            if (verdict !== "deferred") attempted.add(key);
            if (verdict !== "deferred" && verdict !== "already sent") {
              log.info("vendor message", { id: doc.id, verdict });
            }
          });
        }
      }, (e) => log.error("vendorMessages listener error", { error: String(e) }))
  );

  // ── staff/{email}/mySheet/{inquiryId} → lead.sentToSheet ─────────────
  // A collection-group listen: one listener for every staff member's
  // sheet. Only CREATION is news — resyncs and sheet-local edits are
  // updates, and the derived notification key (one sheet row per
  // inquiry per owner, ever) makes a restart's replay of existing rows
  // harmless. The six-hour backfill guard in raiseSentToSheetAlert
  // keeps the first deploy of this listener from announcing every row
  // that already exists. The owner is the path segment, not a field:
  // the path is where the row lives, and a field could disagree.
  unsubs.push(
    db.collectionGroup("mySheet")
      .onSnapshot((snap) => {
        for (const change of snap.docChanges()) {
          if (change.type !== "added") continue;
          const doc = change.doc;
          const parts = String(doc.ref.path || "").split("/");
          // staff / {email} / mySheet / {inquiryId}
          const ownerEmail = parts.length >= 4 ? parts[1] : "";
          const key = `mysheet:${ownerEmail}:${doc.id}`;
          if (attempted.has(key)) continue;
          attempted.add(key);
          withGuard(key, async () => {
            // eslint-disable-next-line global-require
            const { raiseSentToSheetAlert } =
              require("../functions/lead-handling-alerts.js");
            // eslint-disable-next-line global-require
            const { queueStaffNotification } =
              require("../functions/notify-outbox.js");
            await raiseSentToSheetAlert(db, {
              ownerEmail,
              inquiryId: doc.id,
              entry: doc.data() || {},
            }, { queue: queueStaffNotification, log });
          });
        }
      }, (e) => log.error("mySheet listener error", { error: String(e) }))
  );

  return {
    stop() {
      for (const u of unsubs) u();
      unsubs.length = 0;
    },
  };
}

/**
 * One-shot recovery for extractions that failed under the old fetch
 * path (Drive viewer HTML instead of bytes). Re-queues them through
 * the FIXED extractors by blanking extractStatus — the listeners above
 * treat "" as "not yet extracted" and refire, each doc guarded by its
 * own once-marker, so this sweep itself never calls the AI.
 *
 * Scope is deliberately narrow, because a re-run overwrites the stored
 * fields and the desk may have typed real data into a needs_review
 * quote:
 *  - 'failed' always re-runs (its fields are all-null by construction);
 *  - 'needs_review' re-runs ONLY when every extracted field is still
 *    empty — nothing read, nothing typed, nothing to lose.
 *
 * The settings/maintenance marker makes the sweep once-per-fix: it is
 * written BEFORE the re-queue, so a crash mid-sweep can at worst leave
 * some docs un-requeued (recoverable from the desk button), never a
 * restart loop that re-bills the same screenshots.
 */
async function runExtractRecovery(db, { log }) {
  const MARK = "extractRecoveryV1At";
  const markRef = db.doc("settings/maintenance");
  try {
    const seen = (await markRef.get()).data() || {};
    if (seen[MARK]) return { ran: false, requeued: 0 };
  } catch { /* unreadable marker: treat as not-run */ }
  await markRef.set({ [MARK]: new Date().toISOString() }, { merge: true });

  const empty = (m) => !m || Object.values(m).every(
    (v) => v === null || v === undefined || v === "");
  let requeued = 0;
  const sweep = async (col, urlOf, fieldsKey) => {
    const snap = await db.collection(col)
      .where("extractStatus", "in", ["failed", "needs_review"]).get();
    for (const doc of snap.docs) {
      const d = doc.data() || {};
      if (!urlOf(d)) continue;
      if (d.extractStatus === "needs_review" && !empty(d[fieldsKey])) {
        continue;
      }
      // The flag the second extraction listener watches, so a casualty
      // older than the fresh-quote window is still re-read.
      await doc.ref.update({ extractStatus: "",
        extractRequestedAt: new Date().toISOString() });
      requeued++;
    }
  };
  await sweep("hotelQuotes",
    (d) => d.archivedUrl || d.attachmentUrl || "", "ticket");
  await sweep("bookingDocuments",
    (d) => d.archivedUrl || d.documentUrl || "", "extracted");
  log.info("extract recovery", { requeued });
  return { ran: true, requeued };
}

/**
 * Moves supplier cost and margin off the customer-readable request.
 *
 * ── THE LEAK ──────────────────────────────────────────────────────────
 *
 * `firestore.rules` lets a signed-in customer read their OWN
 * hotelRequests document (`ownsEmail()`), which is right — it is their
 * request. But the desk stamped `costPkr`, `marginPkr` and
 * `marginSource` onto that same document at approval, under a comment
 * claiming they were "nowhere a customer can" see them. They were
 * exactly somewhere a customer can. `account_screen.dart` already
 * streams the whole document to the logged-in customer; every field
 * crossed the wire, and only four were drawn.
 *
 * `hotelRequestStatus` exists precisely to be the customer-safe mirror.
 * The fix is not to close the customer's read — it is to stop putting
 * the buy price on the document they are entitled to read.
 *
 * ── THE MOVE ──────────────────────────────────────────────────────────
 *
 * Subcollections do NOT inherit their parent's rules, so
 * `hotelRequests/{id}/private/costing` is unreachable to a customer who
 * can read the parent. Both writers (the desk and the auto-send path)
 * now write there; this sweep relocates what is already in production.
 *
 * Private copy FIRST, parent fields deleted SECOND: a crash in between
 * leaves the numbers in both places, which is recoverable. The reverse
 * order could lose them.
 *
 * `sellingPkr` deliberately STAYS on the parent — it is what the
 * customer is being asked to pay, and the public mirror already carries
 * it as `tentativeRatePkr`.
 *
 * Self-terminating and safe to run on every boot: the query selects
 * documents that still carry `costPkr`, so a migrated estate matches
 * nothing. No marker needed, and nothing to reset if a deploy rolls
 * back and an old container writes one more.
 */
async function runCostingPrivacySweep(db, { FieldValue, log }) {
  let moved = 0;
  try {
    for (let pass = 0; pass < 12; pass++) {
      const snap = await db.collection("hotelRequests")
        .where("costPkr", ">", 0).limit(200).get();
      if (snap.empty) break;
      for (const doc of snap.docs) {
        const d = doc.data() || {};
        await doc.ref.collection("private").doc("costing").set({
          costPkr: Number(d.costPkr) || 0,
          marginPkr: Number(d.marginPkr) || 0,
          marginSource: String(d.marginSource || ""),
          movedAt: new Date().toISOString(),
        }, { merge: true });
        await doc.ref.update({
          costPkr: FieldValue.delete(),
          marginPkr: FieldValue.delete(),
          marginSource: FieldValue.delete(),
        });
        moved++;
      }
      if (snap.size < 200) break;
    }
  } catch (e) {
    log.error("costing privacy sweep failed", {
      error: String(e), moved,
    });
    return { moved, ok: false };
  }
  if (moved) log.info("costing privacy sweep", { moved });
  return { moved, ok: true };
}

/** Digits only, last 10 — mirrors Party.normalisePhone in Dart. */
function normalisePhone(raw) {
  const digits = String(raw || "").replace(/[^0-9]/g, "");
  return digits.length > 10 ? digits.slice(-10) : digits;
}

/** Case-folded, whitespace-collapsed — mirrors Party.normaliseName. */
function normaliseName(raw) {
  return String(raw || "").toLowerCase()
    .replace(/[^a-z0-9 ]/g, " ").replace(/\s+/g, " ").trim();
}

/**
 * Backfills the match keys every existing party is missing.
 *
 * `partyIdFor` now resolves a customer by `phoneKey` / `nameKey`
 * instead of by exact string, which is what stops "0300-1234567" and
 * "03001234567" becoming two people. Parties written before those keys
 * existed carry neither, so without this they would never match and the
 * duplicate-minting would simply continue against them.
 *
 * This ADDS keys. It does not merge, rename, or delete anything: two
 * customers that turn out to share a key stay two documents, and the
 * matcher will settle on whichever it finds first. Merging party
 * records moves money between statements and is a decision for a human,
 * not a boot sweep — the count of collisions is logged so the owner can
 * see whether there is anything to merge at all.
 *
 * Self-terminating: it selects parties whose `nameKey` is missing.
 */
async function runPartyKeySweep(db, { log }) {
  let keyed = 0;
  const seen = new Map();
  try {
    // The fallback scan is PAGED. It used to re-read the first 500
    // parties on every pass, so once those were keyed the loop saw
    // nothing left to do and stopped — parties 501 onward never got
    // their keys, and partyIdFor kept minting a duplicate customer for
    // every '0300-1234567' typed as '03001234567'. Self-terminating
    // now means what the header says: every party, once.
    const PAGE = 500;
    let cursor = null;
    let scannedAll = false;
    for (let pass = 0; pass < 40; pass++) {
      const snap = await db.collection("parties")
        .where("nameKey", "==", null).limit(200).get()
        .catch(() => null);
      // `== null` matches only documents where the field is explicitly
      // null, not where it is absent — so fall back to the paged scan.
      let docs;
      if (snap && !snap.empty) {
        docs = snap.docs;
      } else {
        let q = db.collection("parties").orderBy("__name__").limit(PAGE);
        if (cursor) q = q.startAfter(cursor);
        const page = await q.get();
        if (page.empty) break;
        cursor = page.docs[page.docs.length - 1];
        scannedAll = page.docs.length < PAGE;
        docs = page.docs.filter((d) => !(d.data() || {}).nameKey);
        if (!docs.length) {
          if (scannedAll) break;
          continue;
        }
      }
      for (const doc of docs) {
        const d = doc.data() || {};
        const nameKey = normaliseName(d.name);
        const phoneKey = normalisePhone(d.phone);
        await doc.ref.set({ nameKey, phoneKey }, { merge: true });
        const k = phoneKey || nameKey;
        if (k) seen.set(k, (seen.get(k) || 0) + 1);
        keyed++;
      }
      if (snap && !snap.empty ? docs.length < 200 : scannedAll) break;
    }
  } catch (e) {
    log.error("party key sweep failed", { error: String(e), keyed });
    return { keyed, collisions: 0, ok: false };
  }
  let collisions = 0;
  for (const n of seen.values()) if (n > 1) collisions += n - 1;
  if (keyed) {
    log.info("party key sweep", {
      keyed,
      // Not merged — reported. A human decides whether two statements
      // are the same customer.
      duplicatesFound: collisions,
    });
  }
  return { keyed, collisions, ok: true };
}

module.exports = {
  startListeners, runExtractRecovery, runCostingPrivacySweep,
  runPartyKeySweep,
};
