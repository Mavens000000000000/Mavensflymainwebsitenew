/**
 * §11 — the WhatsApp that goes only if the email went unread.
 *
 * Before this, both channels fired at the moment of approval. That is
 * one message too many for the customer who is already reading the
 * email, and — more expensively — it spends the WhatsApp at the one
 * moment it is least useful. A quotation that lands in spam is worth
 * chasing fifteen minutes later; a quotation being read right now is
 * not worth interrupting.
 *
 * ── HOW IT STAYS CHEAP ────────────────────────────────────────────────
 *
 * One tiny document per pending fallback, DELETED the moment it
 * resolves. The scan is therefore `dueAt <= now` over a collection that
 * is empty most of the time — a single-field index, no composite, and
 * no growing tail of finished rows to page through. The read
 * amplification that took this project over its Firestore quota came
 * from exactly the opposite shape: an unfiltered scan of a collection
 * that only ever grew.
 *
 * ── WHAT IT WILL NOT DO ───────────────────────────────────────────────
 *
 * It will not send twice. The timer document is deleted AFTER the
 * attempt, not before, so a crash mid-send retries rather than silently
 * dropping the only chase a customer gets; what makes that retry safe is
 * the WhatsApp path's own durable once-stamp (customerWaNotified). A
 * timer that keeps failing is abandoned after three passes — a chase
 * that has failed three times is a problem for a person, not a loop.
 *
 * It will not carry anything internal. The message is built by
 * notifyCustomerWhatsApp — selling price only, no supplier, no cost, no
 * margin, no sheet — and the PDF link is the same signed URL the
 * customer already had.
 */

const { wasRead, DEFAULT_FALLBACK_MINUTES } = require("./quote-view");

/** Passes a failing timer gets before it is abandoned. */
const MAX_ATTEMPTS = 3;

/** How long to wait, from settings, clamped to something sane. A zero
 *  here would fire the "fallback" before the email had left the queue. */
function fallbackMinutes(settings) {
  const n = Number((settings || {}).quoteFallbackMinutes);
  if (!Number.isFinite(n) || n <= 0) return DEFAULT_FALLBACK_MINUTES;
  return Math.min(Math.max(Math.round(n), 2), 24 * 60);
}

/** Is the deferred-WhatsApp behaviour on at all? Off = the WhatsApp
 *  goes immediately, exactly as it did before this existed. */
function fallbackEnabled(settings) {
  return (settings || {}).quoteFallbackEnabled !== false;
}

/**
 * Arm the timer for one request. Called after the quotation email is
 * accepted for delivery — never before, because a fallback for an email
 * that was never sent would arrive as a mysterious second message.
 */
async function scheduleFallback(db, { requestId, reference, token,
  minutes, now = Date.now() }) {
  const dueAt = new Date(now + minutes * 60 * 1000).toISOString();
  await db.collection("quoteFallback").doc(String(requestId)).set({
    requestId: String(requestId),
    reference: String(reference || ""),
    token: String(token || ""),
    dueAt,
    armedAt: new Date(now).toISOString(),
  }).catch(() => {});
  return dueAt;
}

/** Disarm — the customer replied, the desk cancelled, the request moved
 *  on. Silent: a timer that was never armed is not an error. */
async function cancelFallback(db, requestId) {
  await db.collection("quoteFallback").doc(String(requestId)).delete()
    .catch(() => {});
}

/**
 * Fire every fallback that has come due.
 *
 * Returns a report array — one entry per timer examined, each naming
 * what happened to it. "Nothing was sent" must always be
 * distinguishable from "nothing ran".
 */
/**
 * When the next timer falls due, so the scanner can go quiet until then.
 *
 * Costs one document read and saves up to five minutes of empty
 * queries. Deliberately conservative: an unreadable answer returns a
 * short gate rather than a long one, because being a minute late on a
 * customer chase is a small cost and missing one entirely is not.
 */
async function nextDueAt(db, nowIso, now) {
  const SHORT = now + 60000;
  const QUIET = now + 5 * 60000;
  try {
    const snap = await db.collection("quoteFallback")
      .where("dueAt", ">", nowIso)
      .orderBy("dueAt")
      .limit(1)
      .get();
    if (snap.empty) return QUIET;
    const at = Date.parse((snap.docs[0].data() || {}).dueAt || "");
    if (!Number.isFinite(at)) return SHORT;
    // Never gate past the moment it is actually due.
    return Math.min(at, QUIET);
  } catch {
    return SHORT;
  }
}

async function runQuoteFallback(db, {
  sendWhatsApp, twilioConfig, notifyCustomerWhatsApp, log,
  now = Date.now(), limit = 25, scanGateUntil = 0,
} = {}) {
  // ── DON'T ASK WHEN THE ANSWER CANNOT HAVE CHANGED ──────────────────
  //
  // Firestore charges a read for a query that matches nothing, so this
  // minute tick cost ~1,440 reads a day to discover, almost every time,
  // that no quotation was waiting. Live Diagnostics had
  // `fallback:due-scan` as the single largest read source at 49 an
  // hour — more than the templates and the registry combined.
  //
  // The gate is the same pattern the fast reminders use: the caller
  // holds the returned `nextScanAt` and passes it back, so the state
  // lives with the scheduler rather than hidden in this module. Nothing
  // is missed, because the gate can only ever be set to a moment when
  // no timer is yet due.
  if (scanGateUntil && now < scanGateUntil) return [];

  const nowIso = new Date(now).toISOString();
  let due;
  try {
    // eslint-disable-next-line global-require
    const { count } = require("./read-meter.js");
    due = count("fallback:due-scan", await db.collection("quoteFallback")
      .where("dueAt", "<=", nowIso)
      .limit(limit)
      .get());
  } catch (e) {
    return [{ result: `query failed: ${String(e.message || e)}` }];
  }
  if (due.empty) {
    // Nothing is due. Ask again when the EARLIEST pending timer comes
    // round, or in five minutes if there are none at all — one extra
    // document read now buys up to five minutes of silence.
    const out = [];
    out.nextScanAt = await nextDueAt(db, nowIso, now);
    return out;
  }

  const settings = (await db.doc("settings/integrations").get())
    .data() || {};
  const report = [];
  for (const d of due.docs) {
    const t = d.data() || {};
    const requestId = String(t.requestId || d.id);
    const entry = { requestId, reference: t.reference || "" };
    try {
      // Was it read? The view document is the only place that knows.
      let view = null;
      if (t.token) {
        const vs = await db.collection("quoteViews").doc(String(t.token))
          .get();
        view = vs.exists ? vs.data() || {} : null;
      }
      if (wasRead(view)) {
        // The whole point: a customer who has read the quotation is not
        // chased. A PREFETCHED open does not count — see quote-view.js.
        entry.result = view.viewedAt ? "opened (viewed the PDF)" : "opened";
        await d.ref.delete().catch(() => {});
        report.push(entry);
        continue;
      }
      if (!fallbackEnabled(settings)) {
        entry.result = "fallback disabled by admin";
        await d.ref.delete().catch(() => {});
        report.push(entry);
        continue;
      }
      const snap = await db.collection("hotelRequests").doc(requestId).get();
      const data = snap.exists ? snap.data() || {} : null;
      if (!data) {
        entry.result = "request gone";
        await d.ref.delete().catch(() => {});
        report.push(entry);
        continue;
      }
      const verdict = await notifyCustomerWhatsApp(db, requestId, data,
        { sendWhatsApp, twilioConfig });
      entry.result = `unread → whatsapp: ${verdict}`;
      // Deleted after the attempt, whatever the verdict: the WhatsApp
      // path has its own durable once-stamp, so a retry cannot double
      // send — but a timer left armed would fire every minute forever.
      await d.ref.delete().catch(() => {});
      if (log) {
        log.info("quote fallback", { requestId, reference: entry.reference,
          verdict });
      }
    } catch (e) {
      const why = String(e && e.message ? e.message : e).slice(0, 200);
      const attempts = Number(t.attempts || 0) + 1;
      if (attempts >= MAX_ATTEMPTS) {
        // Three failures is a problem for a person, not a loop. The
        // request keeps its own delivery state; this timer stops.
        entry.result = `given up after ${attempts}: ${why}`;
        await d.ref.delete().catch(() => {});
      } else {
        // Retried on the next pass rather than silently costing the
        // customer their only chase.
        entry.result = `failed (attempt ${attempts}): ${why}`;
        await d.ref.set({ attempts, lastError: why }, { merge: true })
          .catch(() => {});
      }
    }
    report.push(entry);
  }
  return report;
}

module.exports = {
  runQuoteFallback, scheduleFallback, cancelFallback, fallbackMinutes,
  fallbackEnabled,
};
