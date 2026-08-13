/**
 * The fast fallback reminder (§6 of the pipeline brief).
 *
 * When a service's pipeline arms it, a vendor who has not quoted within
 * the configured minutes of the initial notification gets ONE follow-up
 * WhatsApp: "Request MF-… is still awaiting your quotation." Admin
 * configures the delay per service (default 5 minutes) and the switch —
 * nothing here is hard-coded.
 *
 * Anti-spam by construction:
 *  - one reminder per REQUEST, ever (`fastRemindedAt` on the fan-out
 *    record is the durable marker — a restart cannot re-send);
 *  - a request with ANY quote already in is marked skipped, not sent;
 *  - records older than 24h are left alone, so arming the switch on a
 *    system with history does not blast every old request;
 *  - quiet hours defer through the existing vendorMessages queue.
 *
 * Runs from the minute cron; exits in one cheap registry read when no
 * service has the switch on.
 */

const { normalizePhone } = require("./twilio");
const { inQuietHours, quietHoursEndMs } = require("./notify-policy.js");
const { loadRegistry } = require("./service-registry.js");
const { loadVendorTemplates, pickTemplate } = require("./wa-templates.js");

const HORIZON_MS = 24 * 3600000;

async function runFastReminders(db, { sendWhatsApp, twilioConfig,
  now = Date.now() } = {}) {
  const registry = await loadRegistry(db);
  const anyArmed = Object.values(registry)
    .some((e) => e.reminderEnabled === true);
  if (!anyArmed) return { checked: 0, sent: 0 };

  const settings = (await db.doc("settings/integrations").get()).data() || {};
  const templates = await loadVendorTemplates(db);
  const snap = await db.collection("requestFanout").limit(300).get();
  let checked = 0;
  let sent = 0;
  let cfg = null;

  for (const doc of snap.docs) {
    const f = doc.data() || {};
    if (!f.done || f.fastRemindedAt) continue;
    const entry = registry[f.serviceKey];
    if (!entry || entry.reminderEnabled !== true) continue;
    if (entry.waEnabled === false) continue;
    const waWent = (f.whatsapp || [])
      .some((w) => w.ok === true || w.queued === true);
    if (!waWent) continue;
    const age = now - Date.parse(f.at || "");
    if (!Number.isFinite(age) || age < entry.reminderMinutes * 60000) {
      continue;
    }
    if (age > HORIZON_MS) continue;
    checked++;

    const ref = String(f.reference || "");
    // A quote from ANY vendor stands the request down — the reminder
    // exists to break silence, not to hurry a comparison.
    const quotes = await db.collection("hotelQuotes")
      .where("requestNumber", "==", ref).limit(1).get();
    if (!quotes.empty) {
      await doc.ref.set({ fastRemindedAt: "stood down — quote already in" },
        { merge: true }).catch(() => {});
      continue;
    }

    if (!cfg) cfg = await twilioConfig(db);
    if (!cfg.sid || !cfg.token || !cfg.from) {
      return { checked, sent, error: "Twilio not configured" };
    }
    const tpl = pickTemplate(templates, f.serviceKey, "reminder");
    const vars = { 1: ref, 2: entry.name || f.serviceKey,
      3: "Still awaiting your quotation" };
    const body = [
      "⏰ *Reminder — MavensFly*",
      `Ref: ${ref} (${entry.name || f.serviceKey})`,
      "",
      `Request ${ref} is still awaiting your quotation. Please update ` +
        "the row in your assigned Google Sheet.",
    ].join("\n");

    const results = [];
    for (const v of (f.vendors || [])) {
      let vd = await db.collection("vendors").doc(String(v.vendor)).get();
      if (!vd.exists) {
        vd = await db.collection("hotelVendors").doc(String(v.vendor)).get();
      }
      const vData = vd.data() || {};
      if (vData.notifyWhatsApp === false) continue;
      const to = normalizePhone(vData.phone);
      if (!to) continue;
      if (tpl && tpl.blocked) {
        results.push({ vendor: v.vendor, ok: false,
          error: `template_not_usable: "${tpl.name}" is disabled` });
        continue;
      }
      if (inQuietHours(settings, now)) {
        await db.collection("vendorMessages")
          .doc(`fastrem_${ref}_${v.vendor}`)
          .set({
            vendorId: v.vendor, requestRef: ref, kind: "fastReminder",
            body,
            ...(tpl ? { contentSid: tpl.sid, contentVariables: vars } : {}),
            sent: false,
            sendAfter: new Date(quietHoursEndMs(settings, now)).toISOString(),
            at: new Date(now).toISOString(),
          }).catch(() => {});
        results.push({ vendor: v.vendor, queued: true });
        continue;
      }
      try {
        const r = await sendWhatsApp(cfg.sid, cfg.token, cfg.from, to, body,
          tpl ? { contentSid: tpl.sid, contentVariables: vars } : {});
        results.push({ vendor: v.vendor, ok: r.ok, status: r.status });
      } catch (e) {
        results.push({ vendor: v.vendor, ok: false,
          error: String(e).slice(0, 120) });
      }
    }
    sent += results.filter((r) => r.ok || r.queued).length;
    await doc.ref.set({
      fastRemindedAt: new Date(now).toISOString(),
      fastReminder: results,
    }, { merge: true }).catch(() => {});
  }
  return { checked, sent };
}

module.exports = { runFastReminders };
