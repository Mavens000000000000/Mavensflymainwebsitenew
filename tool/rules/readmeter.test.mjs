// P1 — what is reading Firestore, and how much.
//
// The August outage spent a day's read quota and stopped the business,
// and the hours went on finding WHICH code was reading. A total tells
// you the bill; this has to tell you the line to change. So the meter
// is asserted on the two things that make it useful — attribution, and
// counting the way Firestore BILLS rather than the way it feels.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { note, count, report, reset } =
  require('../../functions/read-meter.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const HOUR = 3600000;
const T0 = Date.parse('2026-08-14T10:00:00.000Z');

console.log('\n── 1. It counts the way Firestore bills ──');
{
  reset();
  count('q:three', { docs: [1, 2, 3] }, T0);
  check('a query bills one read per document returned',
    report({ at: T0 }).docs === 3);

  reset();
  count('q:empty', { docs: [], empty: true }, T0);
  // The one that matters: a per-minute scan of an empty collection is
  // NOT free, and a meter that reported zero for it would hide exactly
  // the pattern that caused the outage.
  check('an EMPTY query still bills one — a scan of nothing is not free',
    report({ at: T0 }).docs === 1);

  reset();
  count('d:missing', { exists: false }, T0);
  check('a get bills one whether or not the document exists',
    report({ at: T0 }).docs === 1);

  reset();
  count('q:size', { size: 12 }, T0);
  check('a snapshot that reports only a size is counted by it',
    report({ at: T0 }).docs === 12);
}

console.log('\n── 2. It says WHICH code, not just how much ──');
{
  reset();
  count('pull:requests', { docs: new Array(500) }, T0);
  count('pull:vendors', { docs: new Array(6) }, T0);
  count('pull:vendors', { docs: new Array(6) }, T0);
  count('fanout:settings', { exists: true }, T0);
  const r = report({ at: T0 });
  check('the worst offender is first',
    r.top[0].site === 'pull:requests' && r.top[0].docs === 500);
  check('repeat calls to one site are added up, and counted',
    r.top[1].site === 'pull:vendors' && r.top[1].docs === 12 &&
    r.top[1].calls === 2);
  // A big job and a frequent one need different fixes; the per-call
  // number is what tells them apart.
  check('per-call cost is reported, so a big job and a frequent one '
    + 'are distinguishable',
    r.top[0].perCall === 500 && r.top[1].perCall === 6);
  check('the total is the sum', r.docs === 513);
  check('and the list can be trimmed',
    report({ at: T0, limit: 2 }).top.length === 2);
}

console.log('\n── 3. A rolling DAY, because that is what the quota is ──');
{
  reset();
  count('old', { docs: new Array(100) }, T0 - 30 * HOUR);
  count('recent', { docs: new Array(5) }, T0);
  const r = report({ at: T0 });
  check('yesterday-but-one has fallen out of the window',
    r.docs === 5 && !r.top.some((x) => x.site === 'old'));

  reset();
  for (let h = 0; h < 24; h++) {
    count('steady', { docs: new Array(10) }, T0 + h * HOUR);
  }
  const full = report({ at: T0 + 23 * HOUR });
  check('a full day is kept', full.docs === 240);
  check('and projected honestly when a full day has been observed',
    full.projectedPerDay === 240, String(full.projectedPerDay));
}

console.log('\n── 4. The projection is honest after twenty minutes ──');
{
  // Which is exactly when somebody looks: right after a deploy.
  reset();
  count('boot', { docs: new Array(50) }, T0);
  const r = report({ at: T0 });
  check('one hour observed, 50 docs → 1,200 a day',
    r.observedHours === 1 && r.projectedPerDay === 1200);
  check('and it says how much it has actually seen, so the number can '
    + 'be judged', r.observedHours === 1 && r.windowHours === 24);
}

console.log('\n── 5. It cannot break the thing it measures ──');
{
  reset();
  const snap = { docs: [1, 2] };
  check('count() hands the snapshot straight back',
    count('x', snap, T0) === snap);
  check('a null snapshot is passed through, not counted',
    count('x', null, T0) === null && report({ at: T0 }).docs === 2);
  note('', 5, T0);
  note('bad', Number.NaN, T0);
  note('neg', -10, T0);
  check('nonsense is ignored rather than corrupting the totals',
    report({ at: T0 }).docs === 2);
  check('an empty meter reports zero, not a crash',
    (reset(), report({ at: T0 }).docs === 0));
}

// ── 6. The pull stops scanning ──────────────────────────────────────
//
// THE fix this work exists for. The vendor pull loaded the last 500
// requests on every pass to build a map it then used two entries of. At
// the default five-minute cadence that is 288 scans a day — the largest
// single reader in the system, re-reading the same documents whether or
// not a supplier had touched anything.
console.log('\n── 6. A quiet pull reads almost nothing ──');
{
  const { pullQuotes } = require('../../functions/vendor-pull.js');
  const reads = [];
  const requestDocs = [
    { id: 'r1', number: 'MF-1', service: 'hotel', status: 'SENT_TO_VENDORS' },
  ];
  const db = {
    doc: (path) => ({
      get: async () => { reads.push(path); return { data: () => ({}) }; },
    }),
    collection: (name) => ({
      where: (field, _op, value) => ({
        limit: () => ({
          get: async () => {
            reads.push(`${name}.where(${field})`);
            const docs = requestDocs
              .filter((r) => String(r[field] ?? '') === String(value))
              .map((r) => ({ id: r.id, data: () => r }));
            return { docs, empty: docs.length === 0 };
          },
        }),
        get: async () => {
          reads.push(`${name}.where`);
          return { docs: [], empty: true };
        },
      }),
      orderBy: () => ({
        limit: () => ({
          get: async () => {
            reads.push(`${name}.SCAN`);
            return { docs: requestDocs.map((r) => ({ id: r.id, data: () => r })) };
          },
        }),
      }),
      get: async () => { reads.push(`${name}.all`); return { docs: [] }; },
      doc: () => ({
        get: async () => ({ exists: false, data: () => undefined }),
        set: async () => {}, update: async () => {},
      }),
      add: async () => {},
    }),
  };
  await pullQuotes(db, async () => ({ ok: true, json: async () => ({}) }));
  check('no vendor configured → the request collection is never scanned',
    !reads.some((r) => r.endsWith('.SCAN')), reads.join(', '));
  check('and nothing is read per REQUEST either — a quiet pass costs '
    + 'only its configuration',
    !reads.some((r) => r.startsWith('hotelRequests.where')),
    reads.join(', '));
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
