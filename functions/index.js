/**
 * MavensFly notification dispatcher.
 *
 * The Flutter app mirrors every in-app notification into
 * `notificationOutbox` (see lib/data/notifications.dart). This function
 * triggers on each new outbox document and delivers it externally:
 *
 *  - WhatsApp via the Twilio API (recommended channel)
 *  - FCM push to staff device tokens (staff/{email}.fcmTokens array)
 *
 * Recipients are resolved by department and permission scope:
 *  - notification.toEmail set  → only that user
 *  - notification.dept set     → enabled staff of that department
 *                                 + System Admins
 *  - always                    → the CEO WhatsApp number configured in
 *                                 settings/notifications.ceoWhatsApp
 *  WhatsApp goes only to users whose mobile number is VERIFIED
 *  (staff.phoneVerified == true).
 *
 * Secrets (set once, never stored in Firestore or the app):
 *   firebase functions:secrets:set TWILIO_ACCOUNT_SID
 *   firebase functions:secrets:set TWILIO_AUTH_TOKEN
 *   firebase functions:secrets:set TWILIO_WHATSAPP_FROM   # e.g. whatsapp:+14155238886
 *
 * Deploy:  firebase deploy --only functions   (requires the Blaze plan)
 */

const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");
const { SOURCES, fanOut } = require("./request-fanout");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { pullQuotes } = require("./vendor-pull");
const { queueReminders } = require("./reminders");
const { onDocumentUpdated } = require("firebase-functions/v2/firestore");
const { notifyCustomer } = require("./customer-email");
const { onRequest } = require("firebase-functions/v2/https");
const { trackByPhone } = require("./track");

admin.initializeApp();

/**
 * Twilio credentials come from the write-only Firestore vault
 * (`secrets/twilio`), which the CEO fills in from Admin → Twilio /
 * WhatsApp Setup. Firestore rules make the document unreadable by any
 * client; only this function (Admin SDK) can consume it. Environment
 * variables act as a fallback for anyone preferring CLI secrets.
 */
async function twilioConfig(db) {
  const doc = await db.doc("secrets/twilio").get();
  const d = doc.data() || {};
  return {
    sid: d.accountSid || process.env.TWILIO_ACCOUNT_SID || "",
    token: d.authToken || process.env.TWILIO_AUTH_TOKEN || "",
    from: d.whatsappFrom || process.env.TWILIO_WHATSAPP_FROM || "",
  };
}

/** Normalises "0300 1234567" / "3001234567" → "+923001234567". */
function normalizePhone(raw) {
  if (!raw) return null;
  let p = String(raw).replace(/[^\d+]/g, "");
  if (p.startsWith("00")) p = `+${p.slice(2)}`;
  if (p.startsWith("0")) p = `+92${p.slice(1)}`; // default country: PK
  if (!p.startsWith("+")) p = `+${p}`;
  return p.length >= 11 ? p : null;
}

async function sendWhatsApp(sid, token, from, to, body) {
  const url = `https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`;
  const auth = Buffer.from(`${sid}:${token}`).toString("base64");
  const res = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Basic ${auth}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: new URLSearchParams({
      From: from,
      To: `whatsapp:${to}`,
      Body: body,
    }),
  });
  const json = await res.json().catch(() => ({}));
  return { to, ok: res.ok, status: res.status, sid: json.sid || null };
}

exports.deliverNotification = onDocumentCreated(
  {
    document: "notificationOutbox/{id}",
    region: "us-central1",
    retry: false,
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const n = snap.data();
    const db = admin.firestore();

    const settings =
      (await db.doc("settings/notifications").get()).data() || {};
    const whatsappOn = settings.whatsappEnabled !== false;
    const pushOn = settings.pushEnabled !== false;
    const mutedTypes = settings.mutedTypes || [];
    if (mutedTypes.includes(n.type)) {
      await snap.ref.update({ delivered: true, skipped: "muted type" });
      return;
    }

    // Per-event WhatsApp template, editable in Admin → WhatsApp
    // Templates (settings/waTemplates). Placeholders: {title} {body}
    // {department} {by} {date}.
    const templates =
      ((await db.doc("settings/waTemplates").get()).data() || {})
        .events || {};
    const tpl =
      templates[n.type || "general"] || templates["general"] || {};
    const eventEnabled = tpl.enabled !== false;

    // ── Resolve recipients ────────────────────────────────────────────
    const staffSnap = await db
      .collection("staff")
      .where("enabled", "==", true)
      .get();
    const staff = staffSnap.docs.map((d) => ({ email: d.id, ...d.data() }));
    const targets = staff.filter((s) => {
      if (s.isTestAccount) return false;
      if (n.toEmail) return s.email === n.toEmail;
      if (s.role === "systemAdmin") return true;
      return !n.dept || s.department === n.dept;
    });

    const dateLabel = new Date().toLocaleString("en-GB", {
      timeZone: "Asia/Karachi",
      day: "numeric",
      month: "short",
      hour: "numeric",
      minute: "2-digit",
      hour12: true,
    });
    const deptNames = {
      super: "Super Admin", sales: "Sales Department",
      umrah: "Umrah Packages", visas: "Visa Department",
      hotels: "Hotels Department", ticketing: "Ticketing Department",
      groupTickets: "Group Tickets", transport: "Transport Department",
      tours: "International Tours", accounts: "Accounts & Finance",
      hr: "HR Department",
    };
    const text = (tpl.template ||
      "🔔 *MavensFly Portal*\n{title}\n{body}\n{date}")
      .replaceAll("{title}", n.title || "")
      .replaceAll("{body}", n.body || "")
      .replaceAll("{department}", deptNames[n.dept] || n.dept || "")
      .replaceAll("{by}", n.byEmail || "the portal")
      .replaceAll("{date}", dateLabel)
      .split("\n")
      .filter((l) => l.trim() !== "")
      .join("\n");

    // ── WhatsApp via Twilio ───────────────────────────────────────────
    const waResults = [];
    if (whatsappOn && eventEnabled) {
      const numbers = new Set();
      const ceo = normalizePhone(settings.ceoWhatsApp);
      if (ceo) numbers.add(ceo);
      for (const s of targets) {
        if (s.phoneVerified) {
          const p = normalizePhone(s.phone);
          if (p) numbers.add(p);
        }
      }
      const { sid, token, from } = await twilioConfig(db);
      if (sid && token && from) {
        for (const to of numbers) {
          try {
            waResults.push(await sendWhatsApp(sid, token, from, to, text));
          } catch (e) {
            waResults.push({ to, ok: false, error: String(e) });
          }
        }
      } else {
        waResults.push({
          ok: false,
          error: "Twilio not configured — Admin → Twilio / WhatsApp Setup",
        });
      }
    }

    // ── FCM push (tokens registered by the mobile app) ───────────────
    const pushResults = [];
    if (pushOn) {
      const tokens = targets.flatMap((s) => s.fcmTokens || []);
      if (tokens.length > 0) {
        const res = await admin.messaging().sendEachForMulticast({
          tokens,
          notification: { title: n.title, body: n.body || "" },
          data: { type: n.type || "general", dept: n.dept || "" },
          android: {
            priority: "high",
            notification: { sound: "default", defaultVibrateTimings: true },
          },
          apns: {
            payload: { aps: { sound: "default", badge: 1 } },
          },
        });
        pushResults.push({
          sent: res.successCount,
          failed: res.failureCount,
        });
      }
    }

    await snap.ref.update({
      delivered: true,
      deliveredAt: admin.firestore.FieldValue.serverTimestamp(),
      whatsapp: waResults,
      push: pushResults,
    });
  }
);

/**
 * ─────────────────────────────────────────────────────────────────────────
 * Vendor fan-out — one trigger per request collection.
 *
 * A customer request used to land in Firestore and stop there. Nothing
 * told a vendor, nothing reached a sheet, and the only way to learn a
 * request had arrived was to open the admin console and look. See
 * request-fanout.js for the reasoning; this file only registers the
 * triggers and lends it the Twilio helpers above so there is one
 * implementation of "send a WhatsApp", not two.
 *
 * `retry: false` deliberately: a retried fan-out re-appends rows to a
 * vendor's sheet, and a duplicated request is worse for a supplier than a
 * late one. Failures are recorded on the request instead.
 *
 * A note on cost: each of these reads settings/integrations and the
 * vendor list per request. At this business's volume that is a handful of
 * reads a day. If request volume ever makes that matter, cache the vendor
 * list in memory across warm invocations — do not batch the deliveries,
 * because a vendor waiting on another vendor's slow sheet is the failure
 * mode this design exists to avoid.
 * ─────────────────────────────────────────────────────────────────────────
 */
for (const collection of SOURCES) {
  exports[`distribute_${collection}`] = onDocumentCreated(
    { document: `${collection}/{id}`, region: "us-central1", retry: false },
    async (event) => {
      const snap = event.data;
      if (!snap) return;
      const data = snap.data() || {};
      // Guard: a replay, a restore, or an admin re-import must not send a
      // supplier the same request twice.
      if (data.fanout && data.fanout.done) return;
      try {
        await fanOut(
          admin.firestore(),
          collection,
          event.params.id,
          data,
          sendWhatsApp,
          twilioConfig
        );
      } catch (e) {
        // Never throw: an exception here would be retried by the platform
        // on some error classes, and a retry means duplicate sheet rows.
        // Record it where the owner can see it instead.
        await snap.ref
          .update({ fanout: { done: true, error: String(e).slice(0, 400) } })
          .catch(() => {});
      }
    }
  );
}

/**
 * Vendor sheets → Firestore, every 15 minutes.
 *
 * The push half of the pipeline has always worked; nothing brought the
 * answers back for a vendor configured the way the setup guide describes
 * (see functions/vendor-pull.js for why the admin's own sync did not
 * cover it). Suppliers type their rate into the tinted columns and it
 * needs to arrive without a staff member having the console open.
 *
 * Fifteen minutes is chosen against how a supplier actually works: they
 * fill several rows in a sitting, and a shorter interval mostly re-reads
 * the same unanswered rows. Every pull is idempotent — one quote document
 * per vendor per request — so a slow interval costs latency and never
 * duplicates.
 */
exports.pullVendorQuotes = onSchedule(
  { schedule: "every 15 minutes", region: "us-central1", timeoutSeconds: 300 },
  async () => {
    const result = await pullQuotes(admin.firestore(), fetch);
    // Written where the owner can see which supplier answered and which
    // sheet is broken, rather than only into the function log.
    await admin
      .firestore()
      .collection("vendorPulls")
      .add({ at: new Date().toISOString(), ...result })
      .catch(() => {});
  }
);

/**
 * A rate was chosen for a customer — tell them (§17).
 *
 * Fires on the transition only: `selectedQuoteId` going from empty (or
 * from another quote) to a quote. A desk editing an internal note on an
 * already-approved request must not send the customer a second
 * quotation.
 *
 * OFF until settings/integrations.emailCustomers is exactly true. There
 * are live requests in the database right now, and deploying a function
 * that emails real customers the moment it lands is not a decision code
 * gets to make.
 *
 * retry:false, matching the other triggers — a retried send is a second
 * email quoting a rate, which is worse for a customer than a late one.
 * The verdict is recorded on the request either way.
 */
exports.emailCustomerOnApproval = onDocumentUpdated(
  { document: "hotelRequests/{id}", region: "us-central1", retry: false },
  async (event) => {
    const before = event.data?.before?.data() || {};
    const after = event.data?.after?.data() || {};
    try {
      const verdict = await notifyCustomer(
        admin.firestore(),
        fetch,
        event.params.id,
        before,
        after
      );
      if (verdict !== "no selection change" && verdict !== "already notified") {
        await event.data.after.ref
          .update({ customerEmail: { at: new Date().toISOString(), verdict } })
          .catch(() => {});
      }
    } catch (e) {
      // Never throw: the platform retries some error classes and a retry
      // means a second quotation in the customer's inbox.
      await event.data.after.ref
        .update({
          customerEmail: {
            at: new Date().toISOString(),
            verdict: `failed: ${String(e).slice(0, 300)}`,
          },
        })
        .catch(() => {});
    }
  }
);

/**
 * Public request tracking by phone number.
 *
 * The storefront can no longer query `hotelRequestStatus` by phoneKey —
 * that rule granted `list` to the whole internet, which published every
 * customer's number, destination and dates. See functions/track.js.
 *
 * Unauthenticated on purpose: the caller is a visitor who lost their
 * reference. What protects the data is that they must already know the
 * phone number, and that the response carries no identifying field.
 */
exports.trackRequest = onRequest(
  { region: "us-central1", cors: true, maxInstances: 10 },
  async (req, res) => {
    const phone = String(
      (req.query && req.query.phone) || (req.body && req.body.phone) || ""
    );
    if (!phone) {
      res.status(400).json({ error: "phone required" });
      return;
    }
    try {
      const found = await trackByPhone(admin.firestore(), phone);
      // 200 with found:false rather than 404 — a different status code
      // for "no such request" is an oracle worth nothing to the visitor
      // and something to anyone probing numbers.
      res.status(200).json(found ? { found: true, ...found } : { found: false });
    } catch (e) {
      console.error(e);
      res.status(500).json({ error: "lookup failed" });
    }
  }
);

/**
 * A revision request reaches the supplier (§15).
 *
 * The admin writes the intent into `vendorMessages`; this delivers it.
 * Two reasons it is split that way: Twilio's credentials live only here,
 * and a queued intent survives a delivery failure — the document keeps
 * the reason, so a message that did not send is a visible row rather
 * than a click that appeared to work.
 *
 * The supplier is told the reference and what to change. Nothing about
 * the customer, and nothing about what any other supplier quoted.
 */
exports.deliverVendorMessage = onDocumentCreated(
  { document: "vendorMessages/{id}", region: "us-central1", retry: false },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const m = snap.data() || {};
    if (m.sent) return;
    // A message queued during quiet hours carries its release time; the
    // hourly flush below sends it then. Sending it now, from the
    // create trigger, would defeat the whole point of the queue.
    if (m.sendAfter && Date.parse(m.sendAfter) > Date.now()) return;
    const db = admin.firestore();
    const fail = (why) =>
      snap.ref.update({ sent: false, error: String(why).slice(0, 300) })
        .catch(() => {});
    try {
      // `vendors` with the same fallback the rest of the pipeline uses,
      // so a half-migrated system still reaches the supplier.
      let doc = await db.collection("vendors").doc(m.vendorId).get();
      if (!doc.exists) {
        doc = await db.collection("hotelVendors").doc(m.vendorId).get();
      }
      const v = doc.data() || {};
      const to = normalizePhone(v.phone);
      if (!to) return fail("vendor has no usable WhatsApp number");

      const { sid, token, from } = await twilioConfig(db);
      if (!sid || !token || !from) return fail("Twilio not configured");

      const body = [
        "\u{1F9FE} *MavensFly \u2014 please re-quote*",
        `Ref: ${m.requestRef || ""}`,
        "",
        m.body || "Please review your quotation for this request.",
        "",
        "Update your sheet and we will pick it up automatically.",
      ]
        .filter((l) => l !== "")
        .join("\n");

      const r = await sendWhatsApp(sid, token, from, to, body);
      await snap.ref.update({
        sent: !!r.ok,
        deliveredAt: new Date().toISOString(),
        ...(r.ok ? { error: "" } : { error: `Twilio ${r.status}` }),
      });
    } catch (e) {
      await fail(e);
    }
  }
);

/**
 * Chase suppliers who have not answered (§19), hourly.
 *
 * Hourly rather than every fifteen minutes because the thresholds are
 * measured in DAYS — a reminder that is an hour later than it could have
 * been is not a worse reminder, and every extra run is another pass over
 * the request list for nothing.
 *
 * The timings are the owner's: settings/procurement.reminderHours, e.g.
 * [24, 72]. `remindVendors: false` switches it off entirely.
 */
exports.remindVendors = onSchedule(
  { schedule: "every 60 minutes", region: "us-central1", timeoutSeconds: 300 },
  async () => {
    const result = await queueReminders(admin.firestore(), Date.now());

    // Release anything quiet-hours queued whose time has come, and any
    // internal staff pings the pull filed. Hourly is enough: a message
    // already held for the night does not mind ten more minutes.
    try {
      const db = admin.firestore();
      const { sid, token, from } = await twilioConfig(db);
      if (sid && token && from) {
        const now = Date.now();
        const held = await db
          .collection("vendorMessages")
          .where("sent", "==", false)
          .get();
        for (const doc of held.docs) {
          const msg = doc.data() || {};
          if (msg.sendAfter && Date.parse(msg.sendAfter) > now) continue;
          if (!msg.sendAfter) continue; // create-trigger territory
          let v = await db.collection("vendors").doc(msg.vendorId).get();
          if (!v.exists) {
            v = await db.collection("hotelVendors").doc(msg.vendorId).get();
          }
          const to = normalizePhone((v.data() || {}).phone);
          if (!to) {
            await doc.ref.update({ sent: false, error: "no number" });
            continue;
          }
          const r = await sendWhatsApp(sid, token, from, to, msg.body || "");
          await doc.ref.update({
            sent: !!r.ok,
            deliveredAt: new Date().toISOString(),
            ...(r.ok ? { error: "" } : { error: `Twilio ${r.status}` }),
          });
        }
        const internal = await db
          .collection("internalMessages")
          .where("sent", "==", false)
          .get();
        for (const doc of internal.docs) {
          const msg = doc.data() || {};
          const to = normalizePhone(msg.to);
          if (!to) {
            await doc.ref.update({ sent: false, error: "bad number" });
            continue;
          }
          const r = await sendWhatsApp(sid, token, from, to, msg.body || "");
          await doc.ref.update({
            sent: !!r.ok,
            deliveredAt: new Date().toISOString(),
            ...(r.ok ? { error: "" } : { error: `Twilio ${r.status}` }),
          });
        }
      }
    } catch (e) {
      console.error("deferred-message flush failed:", e);
    }
    if (result.queued) {
      console.log(`queued ${result.queued} vendor reminder(s)`);
    }
  }
);

/**
 * Resend to vendors, on demand (delivery-failure recovery).
 *
 * The create-time fan-out runs once and never retries by design — a
 * platform retry would duplicate sheet rows. When every delivery failed
 * (endpoint down, token stale), the desk sets `fanoutRetry: true` on the
 * request and this runs the SAME fan-out again with the guard cleared.
 * The Apps Script is idempotent on requestId, so a supplier who already
 * has the row cannot receive it twice; only the ones who missed it gain
 * a row.
 */
for (const collection of SOURCES) {
  exports[`refanout_${collection}`] = onDocumentUpdated(
    { document: `${collection}/{id}`, region: "us-central1", retry: false },
    async (event) => {
      const after = event.data && event.data.after;
      if (!after) return;
      const data = after.data() || {};
      if (data.fanoutRetry !== true) return;
      // Clear the flag FIRST so a failure inside fanOut cannot loop this
      // trigger; the outcome lands in the fanout record either way.
      await after.ref.update({ fanoutRetry: admin.firestore.FieldValue.delete() })
        .catch(() => {});
      try {
        const { fanout, fanoutRetry, ...clean } = data;
        await fanOut(
          admin.firestore(), collection, event.params.id, clean,
          sendWhatsApp, twilioConfig
        );
      } catch (e) {
        await after.ref
          .update({ fanout: { done: true, error: String(e).slice(0, 400) } })
          .catch(() => {});
      }
    }
  );
}

