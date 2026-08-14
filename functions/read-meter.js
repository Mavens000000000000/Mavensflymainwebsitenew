/**
 * How many documents this process reads, and which line of code read
 * them.
 *
 * ── WHY ────────────────────────────────────────────────────────────────
 *
 * On 14 August 2026 the daily Firestore read quota was exhausted and the
 * whole business stopped: the API could not read its own configuration,
 * so fan-out had no Gateway URL and deliveries hung. The cause was one
 * scheduled scan reading a collection it did not need — and it took
 * hours to find, because nothing in the system could answer "what is
 * reading?". The Firebase console shows a total; a total tells you the
 * bill, not the line to change.
 *
 * The plan moved to Blaze, so this is now a COST problem rather than an
 * outage problem, which makes it easier to ignore and no less real: an
 * unattended scan bills for every one of its documents, every minute,
 * forever.
 *
 * ── WHAT IT COSTS TO RUN ───────────────────────────────────────────────
 *
 * Nothing measurable. Two integers per call site per hour, held in
 * memory, no writes. It is deliberately NOT persisted every tick: a
 * meter that wrote its own readings would be a meter that costs more
 * than it measures.
 *
 * ── WHAT THE NUMBERS MEAN ──────────────────────────────────────────────
 *
 * `docs` is documents billed, as Firestore counts them:
 *   - a query bills one read per document returned, and one for an
 *     empty result (that minimum is exactly what makes a per-minute
 *     scan of an empty collection non-free);
 *   - a document get bills one whether or not the document exists.
 *
 * Live listeners bill the initial snapshot in full and then only the
 * changes, so their sites are recorded on the initial delivery and on
 * each change — which is why a restart is visible in the report as a
 * spike rather than being invisible.
 */

/** Hours of history kept. One day, so the report answers the question
 *  the quota is actually asked in: reads per DAY. */
const WINDOW_HOURS = 24;

/** hourKey -> Map<site, {docs, calls}> */
const buckets = new Map();

const hourKey = (at) => Math.floor(at / 3600000);

function trim(now) {
  const oldest = hourKey(now) - (WINDOW_HOURS - 1);
  for (const k of buckets.keys()) {
    if (k < oldest) buckets.delete(k);
  }
}

/**
 * Record `docs` documents billed to `site`.
 *
 * `site` is a stable, greppable label — "pull:requests",
 * "fanout:vendors" — not a stack trace. A stack trace tells you where
 * the read was issued; a label tells you which BEHAVIOUR to change,
 * which is the thing a person can act on.
 */
function note(site, docs, at = Date.now()) {
  const n = Number(docs);
  if (!site || !Number.isFinite(n) || n < 0) return;
  const k = hourKey(at);
  let hour = buckets.get(k);
  if (!hour) { hour = new Map(); buckets.set(k, hour); trim(at); }
  const cur = hour.get(site) || { docs: 0, calls: 0 };
  cur.docs += n;
  cur.calls += 1;
  hour.set(site, cur);
}

/**
 * Count a snapshot and hand it straight back, so a read site reads as
 * one expression and cannot accidentally return the meter instead:
 *
 *   const snap = count("pull:requests", await ref.get());
 *
 * Firestore bills a minimum of one read for a query that matches
 * nothing; `empty` is counted as 1 for that reason, not as a rounding
 * convenience. Getting this wrong in the optimistic direction is how a
 * per-minute scan looks free in a report and is not free on the bill.
 */
function count(site, snap, at = Date.now()) {
  if (!snap) return snap;
  let docs;
  if (Array.isArray(snap.docs)) docs = Math.max(snap.docs.length, 1);
  else if (typeof snap.size === "number") docs = Math.max(snap.size, 1);
  else docs = 1; // a single document get, existing or not
  note(site, docs, at);
  return snap;
}

/** The rolling-day picture, worst first. */
function report({ limit = 20, at = Date.now() } = {}) {
  trim(at);
  const totals = new Map();
  for (const hour of buckets.values()) {
    for (const [site, v] of hour) {
      const cur = totals.get(site) || { docs: 0, calls: 0 };
      cur.docs += v.docs;
      cur.calls += v.calls;
      totals.set(site, cur);
    }
  }
  const top = [...totals.entries()]
    .map(([site, v]) => ({ site, ...v,
      // What a site costs EACH time it runs is the number that says
      // whether it is a big job or a frequent one — two very different
      // fixes.
      perCall: Math.round((v.docs / Math.max(v.calls, 1)) * 10) / 10 }))
    .sort((a, b) => b.docs - a.docs);
  const docs = top.reduce((t, r) => t + r.docs, 0);
  const hours = Math.max(buckets.size, 1);
  return {
    windowHours: WINDOW_HOURS,
    observedHours: hours,
    docs,
    calls: top.reduce((t, r) => t + r.calls, 0),
    // Straight-line projection from what has actually been observed —
    // honest when the process has been up for twenty minutes, which is
    // exactly when somebody looks after a deploy.
    projectedPerDay: Math.round((docs / hours) * 24),
    top: top.slice(0, limit),
  };
}

function reset() { buckets.clear(); }

module.exports = { note, count, report, reset, WINDOW_HOURS };
