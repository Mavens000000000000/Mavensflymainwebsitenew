// A staff notification that nothing can ever read.
//
// The listener that drains the queue is
//
//     db.collection("notificationOutbox").where("delivered", "==", false)
//
// and a Firestore equality filter DOES NOT MATCH A DOCUMENT WHERE THE
// FIELD IS ABSENT. Three server events wrote straight into the outbox
// and left `delivered` out, so their documents matched nothing and were
// read by nothing, for ever. They did not reach the in-app bell either,
// because that reads `notifications` and none of the three wrote there.
//
// The three were: a new customer request, a vendor quote arriving, and a
// vendor confirming or issuing a booking — three of the four most
// valuable things that happen in this business, going nowhere, while the
// code around them looked finished.
//
// Nothing failed. There was no error, no log line and no red anything.
// That is why the last assertion here is a source guard: the fix is a
// helper, and a helper only helps while people use it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { queueStaffNotification } from '../../functions/notify-outbox.js';

/** Records every write, the way the real listener would see them. */
function fakeDb() {
  const docs = new Map();
  const mk = (path) => ({
    id: path.split('/').pop(),
    async set(body, opts) {
      const prev = opts && opts.merge ? (docs.get(path) || {}) : {};
      docs.set(path, { ...prev, ...body });
    },
    async get() {
      const d = docs.get(path);
      return { exists: d !== undefined, data: () => d };
    },
  });
  let auto = 0;
  return {
    docs,
    collection: (c) => ({
      doc: (id) => mk(`${c}/${id ?? `auto${++auto}`}`),
    }),
    of: (c) => [...docs.entries()]
      .filter(([k]) => k.startsWith(`${c}/`))
      .map(([, v]) => v),
  };
}

test('it writes BOTH the bell and the delivery queue', async () => {
  const db = fakeDb();
  await queueStaffNotification(db, {
    title: 'New umrah request — MF-REQ-1', dept: 'umrah', type: 'lead',
  });
  assert.equal(db.of('notifications').length, 1);
  assert.equal(db.of('notificationOutbox').length, 1);
});

test('the queue document carries delivered:false — THE defect', async () => {
  // Without this exact field the listener's equality filter skips the
  // document silently and it is never delivered by anything.
  const db = fakeDb();
  await queueStaffNotification(db, { title: 'x' });
  const [q] = db.of('notificationOutbox');
  assert.equal(q.delivered, false);
  assert.ok(Object.hasOwn(q, 'delivered'),
    'absent is not the same as false — that is the whole bug');
});

test('and channels — the CATALOGUE\'s, not every channel there is',
  async () => {
    // It used to be a hardcoded ['push','whatsapp'] on every
    // notification, which is how a lead status change came to WhatsApp
    // the whole department. The channels are now the event's own, and
    // the deliverer narrows them again per recipient.
    const db = fakeDb();
    await queueStaffNotification(db, { title: 'x' });
    assert.deepEqual(db.of('notificationOutbox')[0].channels, ['inApp']);
    await queueStaffNotification(db, { title: 'y', event: 'lead.new' });
    const loud = db.of('notificationOutbox')
      .find((q) => q.event === 'lead.new');
    assert.deepEqual(loud.channels, ['inApp', 'whatsapp', 'push']);
  });

test('the BELL copy carries no delivery fields', async () => {
  // The in-app notification is not a queue item. `delivered` on it
  // would be meaningless, and `readBy` is what it actually uses.
  const db = fakeDb();
  await queueStaffNotification(db, { title: 'x' });
  const [bell] = db.of('notifications');
  assert.equal(Object.hasOwn(bell, 'delivered'), false);
  assert.deepEqual(bell.readBy, []);
});

test('a derived key makes a retry update, not duplicate', async () => {
  // The vendor pull runs every few minutes and re-reads the same rows.
  const db = fakeDb();
  for (let i = 0; i < 3; i++) {
    await queueStaffNotification(db, {
      key: 'vendorquote_v1_MF-REQ-1', title: 'Quote received — MF-REQ-1',
    });
  }
  assert.equal(db.of('notifications').length, 1);
  assert.equal(db.of('notificationOutbox').length, 1);
});

test('a key already DELIVERED is not re-armed — said once', async () => {
  // The booking alert sweep re-raises the same day-keyed deadline every
  // fifteen minutes. The key bounded the document count; it did not
  // bound the send count: each re-raise reset delivered/attempts and
  // the sweep sent the WhatsApp again, ~96 times a night.
  const db = fakeDb();
  const key = 'bkdeadline_MF-BKG-1_h1_ticketing_20260907';
  await queueStaffNotification(db, { key, title: 'Ticketing limit in 20h',
    event: 'booking.deadline' });
  // The sweep delivered it, and the desk read it.
  const [q] = db.of('notificationOutbox');
  q.delivered = true; q.attempts = 1;
  const [b] = db.of('notifications');
  b.readBy = ['desk@mavensfly.dev'];
  const r = await queueStaffNotification(db, { key,
    title: 'Ticketing limit in 19h', event: 'booking.deadline' });
  assert.equal(r.repeated, true);
  const [q2] = db.of('notificationOutbox');
  assert.equal(q2.delivered, true, 'not re-armed');
  assert.equal(q2.attempts, 1);
  const [b2] = db.of('notifications');
  assert.equal(b2.title, 'Ticketing limit in 19h', 'the bell keeps the news');
  assert.deepEqual(b2.readBy, ['desk@mavensfly.dev'], 'and stays read');
});

test('a key still WAITING keeps its attempt count', async () => {
  const db = fakeDb();
  await queueStaffNotification(db, { key: 'k1', title: 'x' });
  const [q] = db.of('notificationOutbox');
  q.attempts = 2;
  await queueStaffNotification(db, { key: 'k1', title: 'x again' });
  const [q2] = db.of('notificationOutbox');
  assert.equal(q2.delivered, false);
  assert.equal(q2.attempts, 2);
});

test('without a key, each call is its own notification', async () => {
  const db = fakeDb();
  await queueStaffNotification(db, { title: 'a' });
  await queueStaffNotification(db, { title: 'b' });
  assert.equal(db.of('notifications').length, 2);
});

test('the defaults are the shape the deliverer reads', async () => {
  const db = fakeDb();
  await queueStaffNotification(db, { title: 'x' });
  const [q] = db.of('notificationOutbox');
  // deliverOutbox resolves recipients from dept + toEmail and filters on
  // type against the mute list. Absent is not the same as empty for the
  // first two: `n.toEmail` being undefined works, but the mute check
  // reads `n.type` and a missing one would never match a muted entry.
  assert.equal(q.type, 'general');
  assert.equal(q.dept, '');
  assert.equal(q.toEmail, '');
  assert.ok(q.at, 'without a timestamp the bell cannot order it');
});

test('the three events that were stranded now go through the helper',
  async () => {
    const fanout = readFileSync(
      new URL('../../functions/request-fanout.js', import.meta.url), 'utf8');
    const pull = readFileSync(
      new URL('../../functions/vendor-pull.js', import.meta.url), 'utf8');
    assert.match(fanout, /queueStaffNotification\(db, \{[\s\S]{0,400}New \$\{req\.service\} request/,
      'the new-request ping');
    assert.match(pull, /queueStaffNotification\(db, \{[\s\S]{0,300}Booking received/,
      'the vendor-booking ping');
    assert.match(pull, /queueStaffNotification\(db, \{[\s\S]{0,300}Quote received/,
      'the vendor-quote ping');
  });

test('NOTHING writes the outbox by hand any more', () => {
  // The guard that matters. A helper only helps while people use it,
  // and the original defect was three call sites each forgetting the
  // same field.
  //
  // One exception, named: campaignLeadNotifications builds batch OPS
  // rather than performing writes, because its documents must land in
  // the SAME commit as `fanout.done` — a notification write that landed
  // before that flag would re-fire the whole fan-out on itself. It sets
  // `delivered: false` itself and is asserted below.
  for (const f of ['functions/request-fanout.js', 'functions/vendor-pull.js',
    'server/sheets-import.js', 'server/triggers.js', 'server/app.js']) {
    const src = readFileSync(new URL(`../../${f}`, import.meta.url), 'utf8');
    for (const m of src.matchAll(/collection\("notificationOutbox"\)/g)) {
      const around = src.slice(Math.max(0, m.index - 220), m.index + 260);
      const allowed = around.includes('.where(')
        || around.includes('ops.push(')
        || around.includes('db.collection("notificationOutbox").doc(key)');
      assert.ok(allowed,
        `${f} writes the outbox directly at offset ${m.index} — use `
        + 'queueStaffNotification so it cannot forget `delivered`');
    }
  }
});

test('the batch exception still sets the field itself', () => {
  const src = readFileSync(
    new URL('../../functions/request-fanout.js', import.meta.url), 'utf8');
  // The DEFINITION, not the first mention of the name. `indexOf` on the
  // bare identifier landed on whichever comment happened to discuss the
  // function first, and read 3000 characters of prose instead of code —
  // a guard that passes or fails on where somebody put a paragraph.
  const at = src.indexOf('function campaignLeadNotifications(');
  assert.ok(at > 0, 'campaignLeadNotifications was renamed or removed');
  const body = src.slice(at, at + 3000);
  assert.match(body, /delivered: false/,
    'the one hand-built outbox write must still carry the field');
});
