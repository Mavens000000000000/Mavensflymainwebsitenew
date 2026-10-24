/**
 * ═══════════════════════════════════════════════════════════════════
 * ⛔ DO NOT DEPLOY THIS FILE — READ FIRST ⛔
 * ═══════════════════════════════════════════════════════════════════
 * This is a SUPERSEDED Cloud Functions shell, kept for reference only.
 * Production is server/ running on Coolify (see docs/COOLIFY_MIGRATION.md).
 * Deploying this shell alongside server/ makes EVERY trigger fire TWICE:
 * double WhatsApp messages to customers, double vendor-sheet rows,
 * double fan-out. That is not hypothetical — it is why the guards exist:
 *
 *   • deploy.sh --all REFUSES to deploy functions/ unless
 *     MF_ALLOW_FUNCTIONS_DEPLOY=1 is set deliberately;
 *   • .github/workflows/deploy.yml FAILS if a functions deploy step
 *     ever re-enters it;
 *   • firebase.json no longer declares a functions source, so even a
 *     bare `firebase deploy` cannot ship this shell by accident.
 *
 * If you are here because you want to "move back onto Cloud Functions",
 * that is a migration decision for the owner, not a deploy flag — it
 * needs server/ switched OFF first. Until then: do not deploy this.
 * (Comment-only note. No behaviour in this file or in server/ changed.)
 * ═══════════════════════════════════════════════════════════════════
 *
 * MavensFly Cloud Functions shell — kept for reference, superseded by
 * the Coolify server.
 *
 * Every trigger body now lives in a dependency-injected sibling module
 * (twilio.js, notify-outbox.js, vendor-message.js, message-flush.js,
 * request-fanout.js, vendor-pull.js, customer-email.js, track.js,
 * reminders.js). This file only registers Cloud Functions triggers
 * around them.
 *
 * Deploying THIS file requires the Blaze plan, which is exactly why the
 * same modules are also mounted by `server/index.js` — a plain Node
 * service on the Coolify box that needs no Firebase billing at all.
 * That server is the production runtime; this shell exists so the
 * project can move back onto Cloud Functions later without a rewrite,
 * and so there is never a second implementation to drift.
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
const { twilioConfig, sendWhatsApp } = require("./twilio");
const { deliverOutbox } = require("./notify-outbox");
const { deliverVendorMessage } = require("./vendor-message");
const { flushDeferredMessages } = require("./message-flush");

admin.initializeApp();

/**
 * Outbox -> WhatsApp + FCM. See notify-outbox.js for recipient
 * resolution and templates.
 */
exports.deliverNotification = onDocumentCreated(
  {
    document: "notificationOutbox/{id}",
    region: "us-central1",
    retry: false,
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    await deliverOutbox(
      admin.firestore(), admin.messaging(), snap.data(), snap.ref,
      { sendWhatsApp, twilioConfig }
    );
  }
);

/**
 * Vendor fan-out — one trigger per request collection.
 *
 * `retry: false` deliberately: a retried fan-out re-appends rows to a
 * vendor's sheet, and a duplicated request is worse for a supplier than
 * a late one. Failures are recorded on the request instead. The
 * `fanout.done` marker is the replay guard — a restore or an admin
 * re-import must not send a supplier the same request twice.
 */
for (const collection of SOURCES) {
  exports[`distribute_${collection}`] = onDocumentCreated(
    { document: `${collection}/{id}`, region: "us-central1", retry: false },
    async (event) => {
      const snap = event.data;
      if (!snap) return;
      const data = snap.data() || {};
      if (data.fanout && (data.fanout.done || data.fanout.held)) return;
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
        await snap.ref
          .update({ fanout: { done: true, error: String(e).slice(0, 400) } })
          .catch(() => {});
      }
    }
  );
}

/**
 * Vendor sheets -> Firestore, every 15 minutes. Every pull is
 * idempotent — one quote document per vendor per request — so a slow
 * interval costs latency and never duplicates.
 */
exports.pullVendorQuotes = onSchedule(
  { schedule: "every 15 minutes", region: "us-central1", timeoutSeconds: 300 },
  async () => {
    const result = await pullQuotes(admin.firestore(), fetch);
    await admin
      .firestore()
      .collection("vendorPulls")
      .add({ at: new Date().toISOString(), ...result })
      .catch(() => {});
  }
);

/**
 * A rate was chosen for a customer — tell them (§17). Fires on the
 * `selectedQuoteId` transition only; OFF until
 * settings/integrations.emailCustomers is exactly true; at most one
 * email per request (customerNotified marker in customer-email.js).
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
 * Public request tracking by phone number. Unauthenticated on purpose:
 * the caller must already know the phone number and the response
 * carries no identifying field. See track.js.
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

/** A revision request reaches the supplier (§15). See vendor-message.js. */
exports.deliverVendorMessage = onDocumentCreated(
  { document: "vendorMessages/{id}", region: "us-central1", retry: false },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    await deliverVendorMessage(
      admin.firestore(), snap.data() || {}, snap.ref,
      { sendWhatsApp, twilioConfig }
    );
  }
);

/**
 * Chase suppliers who have not answered (§19), hourly, and release
 * anything quiet-hours queued whose time has come. Thresholds are the
 * owner's: settings/procurement.reminderHours.
 */
exports.remindVendors = onSchedule(
  { schedule: "every 60 minutes", region: "us-central1", timeoutSeconds: 300 },
  async () => {
    const db = admin.firestore();
    const result = await queueReminders(db, Date.now());
    try {
      await flushDeferredMessages(db, { sendWhatsApp, twilioConfig });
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
 * When every delivery failed (endpoint down, token stale), the desk sets
 * `fanoutRetry: true` and this runs the SAME fan-out again with the
 * guard cleared. The Apps Script is idempotent on requestId, so a
 * supplier who already has the row cannot receive it twice.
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
          sendWhatsApp, twilioConfig, undefined, { manual: true }
        );
      } catch (e) {
        await after.ref
          .update({ fanout: { done: true, error: String(e).slice(0, 400) } })
          .catch(() => {});
      }
    }
  );
}
