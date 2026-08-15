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
 *
 * READ BUDGET (live outage, 14 Aug 2026 — this function took the whole
 * platform down). It used to scan `requestFanout` UNFILTERED, up to 300
 * documents, EVERY MINUTE: 300 x 1440 = 432,000 Firestore reads a day
 * against a free-tier allowance of 50,000. The quota was exhausted
 * before breakfast every day, which failed the API's health probe and
 * took the container out of the Coolify proxy. Two bounds now hold the
 * cost down, and neither can delay a reminder:
 *
 *  - the scan is WINDOWED to the last 24h (`at >= cutoff`), which is
 *    already the only age this function acts on (HORIZON_MS), so the
 *    working set is a day of requests instead of the whole history;
 *  - the scan is GATED: after each pass it computes the earliest moment
 *    any record could next become due and refuses to look again before
 *    then. A request created one millisecond after a pass still cannot
 *    be due for `reminderMinutes` (minimum 5), so waiting that long
 *    provably never sends a reminder late.
 */

const { normalizePhone } = require("./twilio");
const { inQuietHours, quietHoursEndMs } = require("./notify-policy.js");
const { loadRegistry } = require("./service-registry.js");
const { loadVendorTemplates, pickTemplate } = require("./wa-templates.js");

const HORIZON_MS = 24 * 3600000;

/** Nothing can be due sooner than the shortest armed delay. */
const MIN_GATE_MS = 60000;

/**
 * @param {object} opts.scanGateUntil epoch ms before which this pass is
 *   a no-op. The CALLER owns this value (crons.js keeps it next to
 *   `lastPull`) and feeds back the `nextScanAt` of the previous pass —
 *   module-level state would leak between the rig's hand-driven clocks
 *   and make the gate untestable.
 */
async function runFastReminders(db, { sendWhatsApp, twilioConfig,
  now = Date.now(), scanGateUntil = 0 } = {}) {
  // Checked BEFORE the registry read: a held pass costs zero Firestore
  // reads, which is the entire point.
  if (now < scanGateUntil) {
    return { checked: 0, sent: 0, held: true, nextScanAt: scanGateUntil };
  }

  const registry = await loadRegistry(db);
  const armed = Object.values(registry)
    .filter((e) => e.reminderEnabled === true);
  // The soonest any request could become due, used to size every gate
  // below. Never shorter than a minute, so a misconfigured 0 cannot
  // spin the scan back up to once a minute.
  const soonestDueMs = Math.max(
    MIN_GATE_MS,
    Math.min(...armed.map((e) => Number(e.reminderMinutes || 5) * 60000),
      HORIZON_MS));
  if (armed.length === 0) {
    // Nothing armed: hold five minutes. Arming a service takes effect
    // on the next gate expiry, and a reminder cannot be wanted sooner
    // than its own delay anyway.
    return { checked: 0, sent: 0, nextScanAt: now + 5 * 60000 };
  }

  const settings = (await db.doc("settings/integrations").get()).data() || {};
  const templates = await loadVendorTemplates(db);
  // Windowed to the horizon this function acts on. `at` is a stored
  // ISO-8601 string, so a lexicographic range IS a chronological one.
  // Records without `at` are unreachable here and were already skipped
  // by the age check below, so nothing changes behaviourally.
  const cutoffIso = new Date(now - HORIZON_MS).toISOString();
  const snap = await db.collection("requestFanout")
    .where("at", ">=", cutoffIso)
    .limit(300)
    .get();
  // Provisional; tightened after the pass onto anything already
  // waiting. A throw before then leaves the CALLER's previous gate in
  // place rather than hammering a failing backend every minute.
  let nextScanAt = now + soonestDueMs;
  let checked = 0;
  let sent = 0;
  let cfg = null;
  // The soonest moment a record ALREADY in this window becomes due.
  // Without it the gate could out-wait a request that was created four
  // minutes before this pass, and the reminder would land late.
  let earliestDueAt = Infinity;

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
      if (Number.isFinite(age)) {
        earliestDueAt = Math.min(earliestDueAt,
          Date.parse(f.at) + entry.reminderMinutes * 60000);
      }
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
          error: `template_not_usable: "${tpl.name}" cannot be sent — ` +
            `${tpl.why || "it is disabled"}` });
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
  // Tighten the provisional gate onto a record that is already waiting:
  // never look later than the first moment something can actually fire.
  if (earliestDueAt < nextScanAt) {
    nextScanAt = Math.max(earliestDueAt, now + MIN_GATE_MS);
  }
  return { checked, sent, nextScanAt };
}

module.exports = { runFastReminders };
