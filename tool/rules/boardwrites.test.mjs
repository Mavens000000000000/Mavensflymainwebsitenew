/**
 * Every write the two operations boards make, against the rules.
 *
 * The boards add no rule: each press is one transaction that reads the
 * fresh booking and then either updates `ops.<cid>` leaves by field path
 * (an ops-only press: On the way, Checked in, a note) or writes the whole
 * booking with merge plus those leaves (a line press: a driver, a
 * cancel), and in the same transaction appends one `timeline` entry
 * (design 3.9.2). Saved drivers are one document, settings/
 * transportDrivers, read by staff and written by the owner logins only
 * (3.9.4). This proves all of it in the emulator, under the repository's
 * rules or under the file RULES_FILE names — run it twice, the second
 * time with the 2 October file (`git show 266e489:firestore.rules`), the
 * best estimate of what is live:
 *
 *   firebase emulators:exec --only firestore --project mavensfly-rules-test \
 *     "node tool/rules/boardwrites.test.mjs"
 *   RULES_FILE=<the 266e489 file> firebase emulators:exec … (the same)
 *
 * The owner login's address is read at run time from kSuperAdminEmails
 * and checked against the rules' own isSuperAdmin() list. It is never
 * printed: every line here says "owner".
 */
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import {
  arrayUnion, collection, deleteField, doc, FieldPath, getDoc, getDocs,
  runTransaction, setDoc,
} from 'firebase/firestore';
import { projectFor } from './fresh.mjs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const RULES_PATH = process.env.RULES_FILE || `${ROOT}/firestore.rules`;
const RULES = readFileSync(RULES_PATH, 'utf8');
const [HOST, PORT] = (process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080')
  .split(':');

let pass = 0; let fail = 0;
const check = async (name, fn) => {
  try {
    await fn();
    console.log(`  ok    ${name}`);
    pass++;
  } catch (e) {
    // The first line only, with any address masked: an error message
    // could echo a token's email.
    const line = String(e).split('\n')[0]
      .replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+/g, '<address>');
    console.log(`  FAIL  ${name}\n        ${line}`);
    fail++;
  }
};
const expect = (cond, what) => {
  if (!cond) throw new Error(what);
};

// ── The owner login, from the console's own list ───────────────────────
//
// kSuperAdminEmails (lib/features/admin/admin_providers.dart) is what the
// console calls an owner; isSuperAdmin() in the rules is what the server
// does. The address used here must be in both.
function quotedAddresses(text) {
  return [...text.matchAll(/'([^'\s]+@[^'\s]+)'/g)].map((m) => m[1]);
}
const providers = readFileSync(
  `${ROOT}/lib/features/admin/admin_providers.dart`, 'utf8');
const consoleBlock = /const kSuperAdminEmails = \[([\s\S]*?)\];/
  .exec(providers);
const consoleOwners = consoleBlock ? quotedAddresses(consoleBlock[1]) : [];
const rulesBlock = /function isSuperAdmin\(\) \{([\s\S]*?)\n\s*\}/.exec(RULES);
const rulesOwners = rulesBlock ? quotedAddresses(rulesBlock[1]) : [];
const OWNER = consoleOwners.find((a) => rulesOwners.includes(a)) || '';

console.log(`\nboardwrites — rules: ${RULES_PATH === `${ROOT}/firestore.rules`
  ? 'firestore.rules (repository)' : 'RULES_FILE'}, sha256 `
  + `${createHash('sha256').update(RULES).digest('hex').slice(0, 12)}…`);

const env = await initializeTestEnvironment({
  projectId: projectFor(import.meta.url),
  firestore: { rules: RULES, host: HOST, port: Number(PORT) },
});
await env.clearFirestore();

const EDITOR = 'ops.editor@example.test';
const VIEWER = 'ops.viewer@example.test';
const STRANGER = 'not.staff@example.test';
const NUMBER = 'MF-BKG-261208-123450';
const CANCELLED = 'MF-BKG-261208-123460';
const SEEDED_UPDATED_AT = '2026-12-08T08:00:00.000Z';

/** A booking as ConfirmedBooking.toMap() writes it. */
function bookingMap({ number = NUMBER, stage = 'confirmed',
  components } = {}) {
  return {
    number, stage, customerName: 'Tariq Mahmood', phone: '+92 300 0000000',
    // Given to the view-only login: since 2026-12-14 a salesperson
    // sees the bookings they made or were given, not a colleague's.
    email: '', dept: 'sales', assignedTo: VIEWER, priority: 'normal',
    requestRef: '', quotationNumber: '', invoiceNumber: '', leadId: '',
    leadCollection: '', groupId: '',
    components: components || [
      { id: 'c1', kind: 'transport', status: 'confirmed', supplierId: '',
        supplierName: 'Al Rayyan Transport', supplierRef: 'ART-5521',
        startAt: '2026-12-08T13:00:00.000Z', endAt: '2026-12-08T14:30:00.000Z',
        tzLabel: 'PKT', pax: 0, costPkr: 0, sellPkr: 0, deadlines: [],
        fields: { vehicle: 'GMC Yukon XL', pickupPoint: 'Jeddah Airport',
          dropPoint: 'Makkah · Al Safa Heights', airport: 'JED',
          serviceDate: '2026-12-08', pickupTime: '16:00' } },
      { id: 'c2', kind: 'transport', status: 'requested', supplierId: '',
        supplierName: 'Al Rayyan Transport', supplierRef: '',
        startAt: '2026-12-12T06:00:00.000Z', tzLabel: 'PKT', pax: 0,
        costPkr: 0, sellPkr: 0, deadlines: [],
        fields: { pickupPoint: 'Makkah hotel', dropPoint: 'Jeddah Airport',
          serviceDate: '2026-12-12', pickupTime: '09:00' } },
      { id: 'h1', kind: 'hotel', status: 'confirmed', supplierId: '',
        supplierName: 'Dar Al Noor', supplierRef: 'DAN-000002',
        startAt: '2026-12-07T19:00:00.000Z', endAt: '2026-12-11T19:00:00.000Z',
        tzLabel: 'PKT', pax: 3, costPkr: 0, sellPkr: 0, deadlines: [],
        fields: { hotelName: 'Dar Al Noor', city: 'Makkah' } },
    ],
    otherCosts: [], tasks: [],
    cancellation: stage === 'cancelled'
      ? { reason: 'Visa refused', at: '2026-12-07T10:00:00.000Z' } : {},
    notes: '', createdBy: 'ops.editor@example.test',
    createdAt: '2026-12-01T09:00:00.000Z', updatedAt: SEEDED_UPDATED_AT,
    travelStartAt: '2026-12-07T19:00:00.000Z',
    travelEndAt: '2026-12-12T06:00:00.000Z',
  };
}

await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, `staff/${EDITOR}`), {
    email: EDITOR, name: 'Ops Editor', department: 'sales', enabled: true,
    role: 'staff', permsConfigured: true,
    perms: { 'bookings.view': true, 'bookings.update': true },
  });
  await setDoc(doc(db, `staff/${VIEWER}`), {
    email: VIEWER, name: 'Ops Viewer', department: 'sales', enabled: true,
    role: 'staff', permsConfigured: true, perms: { 'bookings.view': true },
  });
  await setDoc(doc(db, `confirmedBookings/${NUMBER}`), bookingMap());
  await setDoc(doc(db, `confirmedBookings/${CANCELLED}`),
    bookingMap({ number: CANCELLED, stage: 'cancelled' }));
  await setDoc(doc(db, 'settings/transportDrivers'), {
    drivers: [
      { id: 'd_m3x8k2', name: 'Naveed Akhtar', phone: '+92 312 0000000',
        vehicle: 'Toyota HiAce', active: true },
      { id: 'd_m3x8q9', name: 'Imran Yousaf', phone: '+92 301 0000000',
        vehicle: 'Hyundai Staria', active: false },
    ],
    updatedAt: '2026-12-08T08:02:10.000Z', updatedBy: 'seed',
  });
});

const as = (email) =>
  env.authenticatedContext(email, { email, email_verified: true }).firestore();
/** The stored document, read with the rules out of the way. */
async function stored(path) {
  let data = null;
  await env.withSecurityRulesDisabled(async (ctx) => {
    const snap = await getDoc(doc(ctx.firestore(), path));
    data = snap.exists() ? snap.data() : null;
  });
  return data;
}
async function timelineOf(number) {
  let rows = [];
  await env.withSecurityRulesDisabled(async (ctx) => {
    const snap = await getDocs(collection(ctx.firestore(),
      `confirmedBookings/${number}/timeline`));
    rows = snap.docs.map((d) => d.data());
  });
  return rows;
}

const stamp = (at, by, byName) => ({ statusAt: at, statusBy: by,
  statusByName: byName });

/**
 * An ops-only press, as FirestoreOpsWriter.run writes it: field-path
 * leaves under ops.<cid>, history and notes by arrayUnion, plus one
 * timeline entry — one transaction. `updatedAt` is not touched.
 */
function opsOnlyPress(db, number, cid, { set = {}, remove = [],
  history = null, note = null, timeline = null }) {
  // As in the console's writer, the body never throws: it returns an
  // outcome, and a missing booking writes nothing.
  return runTransaction(db, async (tx) => {
    const ref = doc(db, `confirmedBookings/${number}`);
    const snap = await tx.get(ref);
    if (!snap.exists()) return 'refused';
    const pairs = [];
    for (const [leaf, v] of Object.entries(set)) {
      pairs.push(new FieldPath('ops', cid, leaf), v);
    }
    for (const leaf of remove) {
      pairs.push(new FieldPath('ops', cid, leaf), deleteField());
    }
    if (history) pairs.push(new FieldPath('ops', cid, 'history'), arrayUnion(history));
    if (note) pairs.push(new FieldPath('ops', cid, 'notes'), arrayUnion(note));
    if (pairs.length) tx.update(ref, pairs[0], pairs[1], ...pairs.slice(2));
    if (timeline) {
      tx.set(doc(collection(ref, 'timeline')), { ...timeline, componentId: cid });
    }
    return 'written';
  });
}

/**
 * A line press, as FirestoreOpsWriter.run writes it: the whole booking
 * from the FRESH read with the one line replaced, `updatedAt` = the press
 * moment, and the ops leaves of that line, merged in one set — plus one
 * timeline entry.
 */
function linePress(db, number, cid, { line, at, opsLeaves, history,
  timeline = null }) {
  return runTransaction(db, async (tx) => {
    const ref = doc(db, `confirmedBookings/${number}`);
    const snap = await tx.get(ref);
    if (!snap.exists()) return 'refused';
    const fresh = snap.data();
    const next = { ...fresh };
    delete next.ops;   // toMap() never writes ops
    next.components = fresh.components.map((c) => (c.id === cid ? line(c) : c));
    tx.set(ref, {
      ...next,
      updatedAt: at,
      ops: { [cid]: { ...opsLeaves, history: arrayUnion(history) } },
    }, { merge: true });
    if (timeline) {
      tx.set(doc(collection(ref, 'timeline')), { ...timeline, componentId: cid });
    }
    return 'written';
  });
}

// ── 1. An editor (bookings.update) makes every kind of press ──────────
console.log('\n── 1. an editor presses: ops-only, line press, note, timeline ──');
{
  const db = as(EDITOR);
  const by = [EDITOR, 'Ops Editor'];
  const t1 = '2026-12-08T10:15:40.010Z';
  await check('Assign driver (line press, set-merge) with its timeline entry',
    () => assertSucceeds(linePress(db, NUMBER, 'c1', {
      line: (c) => ({ ...c, fields: { ...c.fields,
        driverName: 'Naveed Akhtar', driverContact: '+92 312 0000000' } }),
      at: t1,
      opsLeaves: { day: '2026-12-08', ...stamp(t1, ...by),
        reason: deleteField() },
      history: { action: 'assignDriver', from: 'requested',
        to: 'driverAssigned', at: t1, by: by[0], byName: by[1],
        driverName: 'Naveed Akhtar', driverContact: '+92 312 0000000',
        prevDriverName: '', prevDriverContact: '' },
      timeline: { what: 'Trip c1 › Driver assigned',
        detail: 'Naveed Akhtar · +92 312 0000000', by: by[0], at: t1 },
    })));
  await check('the line now carries the driver, and updatedAt is the press',
    async () => {
      const b = await stored(`confirmedBookings/${NUMBER}`);
      expect(b.components[0].fields.driverName === 'Naveed Akhtar', 'name');
      expect(b.components[0].fields.driverContact === '+92 312 0000000',
        'phone');
      expect(b.updatedAt === t1, `updatedAt ${b.updatedAt}`);
      expect(b.ops.c1.history.length === 1, 'one history entry');
      expect(b.ops.c1.day === '2026-12-08', 'day stamped');
      expect(b.components.length === 3, 'every other line kept');
    });

  const t2 = '2026-12-08T11:15:02.120Z';
  let before = null;
  await check('Mark on the way (ops-only, field paths) with its timeline entry',
    async () => {
      before = await stored(`confirmedBookings/${NUMBER}`);
      await assertSucceeds(opsOnlyPress(db, NUMBER, 'c1', {
        set: { status: 'onTheWay', day: '2026-12-08', ...stamp(t2, ...by) },
        remove: ['reason'],
        history: { action: 'advance', from: 'driverAssigned', to: 'onTheWay',
          at: t2, by: by[0], byName: by[1] },
        timeline: { what: 'Trip c1 › On the way',
          detail: 'Jeddah Airport › Makkah · Al Safa Heights · 8 Dec 16:00',
          by: by[0], at: t2 },
      }));
    });
  await check('an ops-only press leaves updatedAt and every line as they were',
    async () => {
      const b = await stored(`confirmedBookings/${NUMBER}`);
      expect(b.ops.c1.status === 'onTheWay', 'status written');
      expect(b.ops.c1.history.length === 2, 'history appended');
      expect(b.updatedAt === before.updatedAt, 'updatedAt moved');
      expect(JSON.stringify(b.components) === JSON.stringify(before.components),
        'a line changed');
    });

  const t3 = '2026-12-08T11:20:00.000Z';
  await check('Add a note (ops-only arrayUnion) with its timeline entry',
    () => assertSucceeds(opsOnlyPress(db, NUMBER, 'c1', {
      note: { at: t3, by: by[0], byName: by[1], headline: 'Flight delayed',
        text: 'Now arrives 15:35, was 14:05.' },
      timeline: { what: 'Trip c1 › Note',
        detail: 'Flight delayed — Now arrives 15:35, was 14:05.',
        by: by[0], at: t3 },
    })));

  const t4 = '2026-12-08T09:10:44.300Z';
  await check('Mark checked in on a stay (ops-only)',
    () => assertSucceeds(opsOnlyPress(db, NUMBER, 'h1', {
      set: { status: 'checkedIn', checkedInAt: t4, day: '2026-12-08',
        ...stamp(t4, ...by) },
      remove: ['reason', 'checkedOutAt', 'leftOn'],
      history: { action: 'checkIn', from: 'confirmed', to: 'checkedIn',
        at: t4, by: by[0], byName: by[1] },
      timeline: { what: 'Stay h1 › Checked in',
        detail: 'Dar Al Noor, Makkah · Tariq Mahmood', by: by[0], at: t4 },
    })));

  const t5 = '2026-12-08T11:30:00.000Z';
  await check('Cancel trip (line press: the line\'s status, never the stage) '
    + 'needs no bookings.cancel',
  () => assertSucceeds(linePress(db, NUMBER, 'c2', {
    line: (c) => ({ ...c, status: 'cancelled' }),
    at: t5,
    opsLeaves: { reason: 'Customer changed plans', day: '2026-12-12',
      ...stamp(t5, ...by) },
    history: { action: 'cancel', from: 'requested', to: 'cancelled', at: t5,
      by: by[0], byName: by[1], reason: 'Customer changed plans',
      prevLineStatus: 'requested' },
    timeline: { what: 'Trip c2 › Cancelled',
      detail: 'Reason: Customer changed plans · Was On request with the '
        + 'supplier', by: by[0], at: t5 },
  })));
  await check('a line press merges ops leaf by leaf: the other lines\' ops '
    + 'and this line\'s notes survive', async () => {
    const b = await stored(`confirmedBookings/${NUMBER}`);
    expect(b.components[1].status === 'cancelled', 'line cancelled');
    expect(b.stage === 'confirmed', 'stage untouched');
    expect(b.ops.h1 && b.ops.h1.status === 'checkedIn', 'ops.h1 lost');
    expect(b.ops.c1 && b.ops.c1.status === 'onTheWay', 'ops.c1 lost');
    expect(b.ops.c1.notes && b.ops.c1.notes.length === 1, 'notes lost');
    expect(b.ops.c2.reason === 'Customer changed plans', 'reason');
    expect(b.updatedAt === t5, 'updatedAt is the cancel moment');
  });
  await check('one timeline entry per press, each naming its line', async () => {
    const rows = await timelineOf(NUMBER);
    expect(rows.length === 5, `${rows.length} entries`);
    expect(rows.every((r) => typeof r.at === 'string' && r.componentId),
      'componentId and an ISO at on every entry');
  });

  await check('Add a note on a CANCELLED booking (the one press it keeps)',
    () => assertSucceeds(opsOnlyPress(db, CANCELLED, 'c1', {
      note: { at: t3, by: by[0], byName: by[1], headline: 'Refund asked' },
      timeline: { what: 'Trip c1 › Note', detail: 'Refund asked',
        by: by[0], at: t3 },
    })));
}

// ── 2. A viewer (bookings.view only) is refused all three ─────────────
console.log('\n── 2. a viewer cannot press anything ──');
{
  const db = as(VIEWER);
  const by = [VIEWER, 'Ops Viewer'];
  const at = '2026-12-08T12:00:00.000Z';
  const before = await stored(`confirmedBookings/${NUMBER}`);
  const timelineBefore = (await timelineOf(NUMBER)).length;
  await check('can read the booking (the board shows it)',
    () => assertSucceeds(getDoc(doc(db, `confirmedBookings/${NUMBER}`))));
  await check('refused: an ops-only field-path update', () =>
    assertFails(opsOnlyPress(db, NUMBER, 'c1', {
      set: { status: 'pickedUp', day: '2026-12-08', ...stamp(at, ...by) },
      history: { action: 'advance', from: 'onTheWay', to: 'pickedUp', at,
        by: by[0], byName: by[1] },
      timeline: null,
    })));
  await check('refused: a line press (set-merge)', () =>
    assertFails(linePress(db, NUMBER, 'c1', {
      line: (c) => ({ ...c, fields: { ...c.fields, driverName: 'Somebody',
        driverContact: '+92 300 1111111' } }),
      at, opsLeaves: { day: '2026-12-08', ...stamp(at, ...by) },
      history: { action: 'changeDriver', from: 'onTheWay', to: 'onTheWay',
        at, by: by[0], byName: by[1] },
      timeline: null,
    })));
  await check('refused: a timeline entry on its own', () =>
    assertFails(setDoc(doc(collection(db,
      `confirmedBookings/${NUMBER}/timeline`)), { what: 'Trip c1 › Note',
      detail: 'x', by: by[0], at, componentId: 'c1' })));
  await check('refused: the whole press, timeline included', () =>
    assertFails(opsOnlyPress(db, NUMBER, 'c1', {
      note: { at, by: by[0], byName: by[1], headline: 'Not allowed' },
      timeline: { what: 'Trip c1 › Note', detail: 'Not allowed', by: by[0],
        at },
    })));
  await check('and nothing was written', async () => {
    const b = await stored(`confirmedBookings/${NUMBER}`);
    expect(JSON.stringify(b) === JSON.stringify(before), 'booking changed');
    expect((await timelineOf(NUMBER)).length === timelineBefore,
      'timeline changed');
  });
}

// ── 3. Saved drivers: staff read, owners write ────────────────────────
console.log('\n── 3. settings/transportDrivers ──');
{
  const editDrivers = (db, by) => runTransaction(db, async (tx) => {
    const ref = doc(db, 'settings/transportDrivers');
    const snap = await tx.get(ref);
    const drivers = (snap.exists() ? snap.data().drivers : []) || [];
    tx.set(ref, {
      drivers: [...drivers, { id: `d_${Date.now().toString(36)}`,
        name: 'Asif Javed', phone: '+92 321 0000000', vehicle: '',
        active: true }],
      updatedAt: new Date().toISOString(),
      updatedBy: by,
    });
  });
  await check('an editor reads them', () => assertSucceeds(getDoc(doc(
    as(EDITOR), 'settings/transportDrivers'))));
  await check('a viewer reads them', () => assertSucceeds(getDoc(doc(
    as(VIEWER), 'settings/transportDrivers'))));
  await check('a signed-in account that is not staff cannot', () =>
    assertFails(getDoc(doc(as(STRANGER), 'settings/transportDrivers'))));
  await check('the internet cannot', () => assertFails(getDoc(doc(
    env.unauthenticatedContext().firestore(), 'settings/transportDrivers'))));
  await check('an editor\'s write is refused', () =>
    assertFails(editDrivers(as(EDITOR), EDITOR)));
  await check('the owner address is one the rules know as an owner',
    async () => {
      expect(consoleOwners.length > 0, 'kSuperAdminEmails not found');
      expect(rulesOwners.length > 0, 'isSuperAdmin() not found in the rules');
      expect(OWNER, 'no kSuperAdminEmails address is in isSuperAdmin()');
    });
  await check('an owner login\'s write succeeds', () =>
    assertSucceeds(editDrivers(as(OWNER), OWNER)));
  await check('and holds the new driver, stamped by the owner', async () => {
    const d = await stored('settings/transportDrivers');
    expect(d.drivers.length === 3, `${d.drivers.length} drivers`);
    // Compared in memory, never printed.
    expect(d.updatedBy === OWNER, 'updatedBy is not the owner login');
  });
}

await env.clearFirestore();
await env.cleanup();
console.log(`\nboardwrites: ${pass} passed, ${fail} failed`);
if (fail > 0) process.exit(1);
