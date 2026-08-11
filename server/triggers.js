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
 * Read cost, stated honestly: the request-collection listeners take the
 * whole collection in their initial snapshot (Firestore cannot query
 * "field is absent", and `fanout.done` lives in a map). At this
 * business's volume — a handful of requests a day — that is pennies of
 * reads per restart. If volume ever grows, add a `where("createdAt",
 * ">", cutoff)` window; fanOut's own 6-hour backfill rule already makes
 * that safe.
 */

const { SOURCES, fanOut } = require("../functions/request-fanout");
const { notifyCustomer } = require("../functions/customer-email");
const { deliverOutbox } = require("../functions/notify-outbox");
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
function startListeners(db, { messaging = null, FieldValue, log, fetchImpl = fetch }) {
  const unsubs = [];
  const inFlight = new Set();
  const attempted = new Set();
  // hotelRequests doc id -> last seen selectedQuoteId, so the email
  // handler can detect the transition the Cloud Function saw as
  // before/after. Only the one field is kept, not the document.
  const prevSelected = new Map();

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
            await deliverOutbox(db, messaging, doc.data() || {}, doc.ref, {
              sendWhatsApp, twilioConfig,
            });
            log.info("notification delivered", { id: doc.id });
          });
        }
      }, (e) => log.error("outbox listener error", { error: String(e) }))
  );

  // ── request collections: fan-out + resend + customer email ────────────
  // One listener per collection covers what used to be three functions
  // (distribute_*, refanout_*, and for hotelRequests also
  // emailCustomerOnApproval), because they all watch the same documents.
  for (const collection of SOURCES) {
    unsubs.push(
      db.collection(collection).onSnapshot((snap) => {
        for (const change of snap.docChanges()) {
          const doc = change.doc;
          const data = doc.data() || {};

          if (change.type === "removed") {
            prevSelected.delete(doc.id);
            continue;
          }

          if (data.fanoutRetry === true) {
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
                  sendWhatsApp, twilioConfig, undefined, { manual: true });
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
                  sendWhatsApp, twilioConfig);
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
            const before = { selectedQuoteId: prevSelected.get(doc.id) };
            prevSelected.set(doc.id, data.selectedQuoteId);
            withGuard(`email:${doc.id}`, async () => {
              try {
                const verdict = await notifyCustomer(
                  db, fetchImpl, doc.id, before, data);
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
            });
          }
        }
      }, (e) => log.error("request listener error", { collection, error: String(e) }))
    );
  }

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

  return {
    stop() {
      for (const u of unsubs) u();
      unsubs.length = 0;
    },
  };
}

module.exports = { startListeners };
