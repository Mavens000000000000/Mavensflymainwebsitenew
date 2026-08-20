/**
 * Chasing suppliers who have not answered, without chasing the ones who
 * have.
 *
 * A reminder is a WhatsApp to a real business partner. Most of what is
 * asserted here is about NOT sending one: not to somebody who already
 * replied, not to somebody we never contacted, not twice for the same
 * threshold, and not four hundred at once the first time it runs.
 *
 *   node tool/rules/reminders.test.mjs
 */
import { queueReminders, dueLevel, scheduleFrom, MAX_PER_RUN }
  from '../../functions/reminders.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const HOUR = 3600000;
const NOW = Date.parse('2026-08-10T12:00:00Z');
const ago = (h) => new Date(NOW - h * HOUR).toISOString();

/** A fake Firestore holding exactly what queueReminders reads. */
function makeDb({ settings = {}, requests = [], fanouts = {}, quotes = {},
                  messages = {} } = {}) {
  const written = {};
  const docIn = (name, id) => ({
    get: async () => {
      const store = { requestFanout: fanouts, hotelQuotes: quotes,
                      vendorMessages: { ...messages, ...written } }[name] || {};
      const d = store[id];
      return { exists: !!d, data: () => d };
    },
    set: async (d) => { written[id] = d; },
  });
  return {
    written,
    doc: (path) => ({
      get: async () => ({
        data: () => (path === 'settings/procurement' ? settings : {}),
      }),
    }),
    collection: (name) => ({
      // The real query is where('status','in',OPEN_STATUSES).limit(N);
      // the fake applies the filter for real so a test request with a
      // closed status is dropped by the same mechanism production uses.
      where: (field, op, values) => ({
        limit: () => ({
          get: async () => ({
            docs: requests
              .filter((r) => op !== 'in' ||
                (Array.isArray(values) && values.includes(r[field])))
              .map((r) => ({ id: r.id, data: () => r })),
          }),
        }),
      }),
      doc: (id) => docIn(name, id),
    }),
  };
}

const OPEN = {
  id: 'r1', requestRef: 'MF-REQ-260810-1111',
  status: 'SENT_TO_VENDORS', createdAt: ago(30),
};
const FANOUT = {
  'hotelRequests_r1': {
    at: ago(30),
    vendors: [
      { vendor: 'v-a', name: 'A', sheet: 'ok' },
      { vendor: 'v-b', name: 'B', sheet: 'ok' },
      { vendor: 'v-none', name: 'No endpoint', sheet: 'not configured' },
      { vendor: 'v-broke', name: 'Broken', sheet: 'failed 500: boom' },
    ],
  },
};

console.log('\n── 1. Which reminder is due ──');
check('nothing before the first threshold', dueLevel(10, [24, 72]) === 0);
check('level 1 once the first passes', dueLevel(30, [24, 72]) === 1);
check('level 2 once the second passes', dueLevel(80, [24, 72]) === 2);
check('it does not keep climbing past the last', dueLevel(500, [24, 72]) === 2);

console.log('\n── 2. The owner configures the timings ──');
check('a configured schedule is used', scheduleFrom({ reminderHours: [6, 12] })
  .join() === '6,12');
check('out-of-order hours are sorted',
  scheduleFrom({ reminderHours: [72, 24] }).join() === '24,72');
// A zero threshold would fire the instant the request went out, which
// reads to a supplier as a system fault rather than a chase.
check('zero and negative thresholds are dropped',
  scheduleFrom({ reminderHours: [0, -5, 24] }).join() === '24');
check('rubbish falls back to the default',
  scheduleFrom({ reminderHours: 'soon' }).length === 2);
check('no setting at all falls back to the default',
  scheduleFrom({}).length === 2 && scheduleFrom(null).length === 2);

console.log('\n── 3. Who gets chased ──');
{
  const db = makeDb({ requests: [OPEN], fanouts: FANOUT });
  const out = await queueReminders(db, NOW);
  const ids = Object.keys(db.written);
  check('the two suppliers who were reached and are silent',
    out.queued === 2, JSON.stringify(out));
  check('a supplier with no endpoint is NOT chased',
    !ids.some((i) => i.includes('v-none')),
    'chasing them is chasing our own configuration');
  check('nor one whose sheet failed — they were never told',
    !ids.some((i) => i.includes('v-broke')));
  check('the message says how long it has been open',
    Object.values(db.written)[0].body.includes('30 hours'));
  check('and offers the answer that also helps us',
    Object.values(db.written)[0].body.includes('not available'));
  check('it is queued, not sent — delivery is the function\'s job',
    Object.values(db.written)[0].sent === false);
}

console.log('\n── 4. Who does not ──');
{
  // Answered. The single most important refusal here: reminding a
  // supplier about a request they answered yesterday is how a
  // procurement contact starts muting you.
  const db = makeDb({
    requests: [OPEN], fanouts: FANOUT,
    quotes: { 'v-a_MF-REQ-260810-1111': { rate: 185000 } },
  });
  const out = await queueReminders(db, NOW);
  check('a supplier who already quoted is left alone', out.queued === 1);
  check('and it was the other one', Object.keys(db.written)[0].includes('v-b'));
}
{
  const db = makeDb({
    requests: [{ ...OPEN, status: 'CONFIRMED' }], fanouts: FANOUT,
  });
  check('nobody is chased for a request already decided',
    (await queueReminders(db, NOW)).queued === 0);
}
{
  const db = makeDb({
    requests: [{ ...OPEN, createdAt: ago(2) }],
    fanouts: { 'hotelRequests_r1': { ...FANOUT['hotelRequests_r1'], at: ago(2) } },
  });
  check('nobody is chased before the first threshold',
    (await queueReminders(db, NOW)).queued === 0);
}
{
  // No fan-out record means the request never went anywhere. There is
  // nobody to chase, and inventing a reminder would message suppliers
  // about a request they have never seen.
  const db = makeDb({ requests: [OPEN], fanouts: {} });
  check('a request that never went out chases nobody',
    (await queueReminders(db, NOW)).queued === 0);
}
{
  const db = makeDb({
    requests: [OPEN], fanouts: FANOUT, settings: { remindVendors: false },
  });
  const out = await queueReminders(db, NOW);
  check('the owner can switch it off entirely',
    out.queued === 0 && out.skipped === 'disabled');
}
{
  // Server timestamps and clocks disagree. A send stamped in the future
  // must not read as a very large wait and fire every level at once.
  const db = makeDb({
    requests: [OPEN],
    fanouts: { 'hotelRequests_r1': { ...FANOUT['hotelRequests_r1'], at: ago(-5) } },
  });
  check('a clock skewed into the future chases nobody',
    (await queueReminders(db, NOW)).queued === 0);
}

console.log('\n── 5. It cannot double-send ──');
{
  const db = makeDb({
    requests: [OPEN], fanouts: FANOUT,
    messages: { 'reminder_MF-REQ-260810-1111_v-a_1': { sent: true } },
  });
  const out = await queueReminders(db, NOW);
  check('an already-queued reminder is not queued again', out.queued === 1);
  // Deterministic ids rather than a flag somebody maintains: running the
  // job twice in the same hour must be a no-op.
  const twice = makeDb({ requests: [OPEN], fanouts: FANOUT });
  const first = await queueReminders(twice, NOW);
  const second = await queueReminders(twice, NOW);
  check('running it twice queues nothing the second time',
    first.queued === 2 && second.queued === 0,
    `${first.queued} then ${second.queued}`);
}
{
  // Level 2 is a different message from level 1 and IS sent, once.
  const db = makeDb({
    requests: [{ ...OPEN, createdAt: ago(90) }],
    fanouts: { 'hotelRequests_r1': { ...FANOUT['hotelRequests_r1'], at: ago(90) } },
    messages: {
      'reminder_MF-REQ-260810-1111_v-a_1': { sent: true },
      'reminder_MF-REQ-260810-1111_v-b_1': { sent: true },
    },
  });
  const out = await queueReminders(db, NOW);
  check('a second reminder follows at the second threshold',
    out.queued === 2 && Object.keys(db.written).every((i) => i.endsWith('_2')),
    Object.keys(db.written).join(','));
}

console.log('\n── 6. A backlog does not become a broadcast ──');
{
  // Switching this on with three hundred stale requests would otherwise
  // fire six hundred WhatsApps in one minute — the same shape as the
  // Excel-import blast, and the same answer.
  const many = Array.from({ length: 100 }, (_, i) => ({
    ...OPEN, id: `r${i}`, requestRef: `MF-REQ-260810-${1000 + i}`,
  }));
  const fan = {};
  for (const r of many) {
    fan[`hotelRequests_${r.id}`] = FANOUT['hotelRequests_r1'];
  }
  const db = makeDb({ requests: many, fanouts: fan });
  const out = await queueReminders(db, NOW);
  check(`one run is capped at ${MAX_PER_RUN}`, out.queued === MAX_PER_RUN,
    `queued ${out.queued}`);
  check('and the rest simply wait for the next hour',
    Object.keys(db.written).length === MAX_PER_RUN);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
