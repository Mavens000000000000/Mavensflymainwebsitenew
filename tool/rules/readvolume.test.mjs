// Read volume: fix the biggest source, do not buy 20% with staleness.
//
// Live Diagnostics showed ~3,960 reads/day against a 10,000 target, up
// from ~1,104 earlier the same day. Top sources: `fallback:due-scan` 49
// an hour, `wa-templates:load` 34, `registry:load` 21.
//
// ── WHAT I TRIED FIRST, AND WHY IT IS NOT HERE ─────────────────────────
//
// I cached the service registry and the template registry, and reverted
// both. The argument against is the same in each case and is worth
// writing down so it does not have to be rediscovered:
//
//   - the registry carries the per-service MARGIN. A stale copy prices
//     real money wrongly for the length of the TTL.
//   - the template registry feeds the send-time guard that decides
//     whether a rejected template blocks a message.
//
// Together they were ~1,300 reads a day — 13% of the budget — bought
// with a staleness window on two answers that must be right.
//
// `fallback:due-scan` was larger than both combined and had no such
// cost. Firestore charges a read for a query that matches NOTHING, and
// that scan ran every minute to discover, almost always, that no
// quotation was waiting. Gating it cannot make any answer wrong: the
// gate is only ever set to a moment at which no timer is yet due.
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { runQuoteFallback } = require('../../functions/quote-fallback.js');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

/** A db that counts the two query shapes the scanner uses. */
function scanDb({ dueDocs = [], nextDue = null } = {}) {
  const state = { scans: 0, probes: 0 };
  return {
    state,
    collection: () => ({
      where: () => ({
        limit: () => ({ get: async () => {
          state.scans++;
          return { empty: dueDocs.length === 0, docs: dueDocs };
        } }),
        orderBy: () => ({ limit: () => ({ get: async () => {
          state.probes++;
          return nextDue
            ? { empty: false, docs: [{ data: () => ({ dueAt: nextDue }) }] }
            : { empty: true, docs: [] };
        } }) }),
      }),
    }),
    doc: () => ({ get: async () => ({ data: () => ({}) }) }),
  };
}

console.log('\nread volume — the minute tick stops asking when it cannot know');

{
  // An hour of ticks with nothing pending. Before the gate this was 60
  // reads to learn nothing 60 times.
  const db = scanDb({});
  let gate = 0;
  for (let m = 0; m < 60; m++) {
    const r = await runQuoteFallback(db, { now: m * 60000, scanGateUntil: gate });
    if (r.nextScanAt) gate = r.nextScanAt;
  }
  const total = db.state.scans + db.state.probes;
  check('an idle hour costs far fewer than 60 reads', total < 30,
    `${total} reads (${db.state.scans} scans + ${db.state.probes} probes)`);
  check('and it still ran at all — a gate that never opens is a broken job',
    db.state.scans > 0);
}

console.log('\nread volume — the gate cannot make the scanner late');

{
  // A timer due in three minutes must be picked up in three minutes,
  // not held for the idle-gate's five.
  const soon = new Date(3 * 60000).toISOString();
  const db = scanDb({ nextDue: soon });
  const r = await runQuoteFallback(db, { now: 0, scanGateUntil: 0 });
  check('the gate is set to the moment the next timer is due, not later',
    r.nextScanAt <= 3 * 60000, `${r.nextScanAt} vs ${3 * 60000}`);
}

{
  // Due work is never skipped by a gate that has already opened.
  const db = scanDb({ dueDocs: [] });
  const r = await runQuoteFallback(db, { now: 10 * 60000,
    scanGateUntil: 5 * 60000 });
  check('a gate in the past does not suppress the scan',
    db.state.scans === 1, `${db.state.scans} scans`);
  void r;
}

{
  const db = scanDb({ dueDocs: [] });
  await runQuoteFallback(db, { now: 0, scanGateUntil: 60 * 60000 });
  check('a gate in the future suppresses the scan entirely',
    db.state.scans === 0, `${db.state.scans} scans`);
}

{
  // An unreadable probe must gate SHORT, not long: being a minute late
  // on a customer chase is cheap, missing one is not.
  const db = {
    state: {},
    collection: () => ({
      where: () => ({
        limit: () => ({ get: async () => ({ empty: true, docs: [] }) }),
        orderBy: () => ({ limit: () => ({ get: async () => {
          throw new Error('unavailable');
        } }) }),
      }),
    }),
  };
  const r = await runQuoteFallback(db, { now: 0, scanGateUntil: 0 });
  check('a failed probe gates for a minute, not five',
    r.nextScanAt <= 60000, String(r.nextScanAt));
}

console.log('\nread volume — the scheduler owns the gate, not the module');

{
  const crons = readFileSync(`${ROOT}/server/crons.js`, 'utf8');
  check('the cron holds the gate and feeds it back',
    /scanGateUntil: quoteFallbackGate/.test(crons));
  check('and updates it from the returned value',
    /quoteFallbackGate = fb\.nextScanAt/.test(crons));
  // Hidden module state is what made the fast-reminder scan hard to
  // reason about; the same mistake is not repeated here.
  const fb = readFileSync(`${ROOT}/functions/quote-fallback.js`, 'utf8');
  check('the module keeps no scan state of its own',
    !/^let (lastScan|gate|nextScan)/m.test(fb));
}

console.log('\nread volume — the two caches I reverted stay reverted');

{
  const reg = readFileSync(`${ROOT}/functions/service-registry.js`, 'utf8');
  check('the service registry is NOT cached — a margin prices money',
    !/registryCache/.test(reg),
    'a cache is back; a stale margin is a wrong price on a real booking');

  const wa = readFileSync(`${ROOT}/functions/wa-templates.js`, 'utf8');
  check('the template registry is NOT cached — it feeds the send guard',
    !/templateCache/.test(wa),
    'a cache is back; a stale verdict decides whether a message is blocked');
}

console.log(`\nreadvolume: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
