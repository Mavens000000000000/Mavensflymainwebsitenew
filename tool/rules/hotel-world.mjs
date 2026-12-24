/**
 * The in-memory database of the hotel-stay rigs: mem-db.mjs, made to
 * behave as Firestore does in four ways these rules lean on, and the real
 * API running on it. Made-up data only.
 *
 *   - Every read is counted as it is billed: a query bills the documents
 *     it returns, and one when it returns none.
 *   - A map comes back with its keys in another order. Code that compares
 *     two maps by their text would call every save a change.
 *   - `undefined` in a written document is refused.
 *   - A collection asked for twice starts a new query each time.
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);

const isMap = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const turned = (v) => {
  if (Array.isArray(v)) return v.map(turned);
  if (!isMap(v)) return v;
  return Object.fromEntries(Object.keys(v).sort().reverse()
    .map((k) => [k, turned(v[k])]));
};
const refuseUndefined = (v, at = 'document') => {
  if (v === undefined) throw new Error(`undefined written at ${at}`);
  if (Array.isArray(v)) v.forEach((x, i) => refuseUndefined(x, `${at}[${i}]`));
  else if (isMap(v)) {
    for (const [k, x] of Object.entries(v)) refuseUndefined(x, `${at}.${k}`);
  }
};

/** seed: { collection: { id: document } } */
export function hotelWorld(seed = {}) {
  const inner = memDb();
  const meter = { reads: 0, writes: 0, by: {} };
  const bill = (n, where) => {
    meter.reads += n;
    meter.by[where] = (meter.by[where] || 0) + n;
  };
  const write = (fn) => (...args) => {
    if (args.length && isMap(args[0])) refuseUndefined(args[0]);
    meter.writes += 1;
    return fn(...args);
  };
  const docOf = (ref, name) => ({
    id: ref.id,
    async get() {
      bill(1, name);
      const s = await ref.get();
      return { ...s, ref: docOf(ref, name), data: () => turned(s.data()) };
    },
    set: write((d, o) => ref.set(d, o)),
    create: write((d) => ref.create(d)),
    update: write((d) => ref.update(d)),
    delete: write(() => ref.delete()),
    collection: (sub) => collectionOf(() => ref.collection(sub), `${name}/${sub}`),
  });
  const collectionOf = (open, name) => {
    const query = (steps) => ({
      where: (...a) => query([...steps, (q) => q.where(...a)]),
      orderBy: (...a) => query([...steps, (q) => q.orderBy(...a)]),
      limit: (n) => query([...steps, (q) => q.limit(n)]),
      async get() {
        const s = await steps.reduce((q, step) => step(q), open()).get();
        bill(Math.max(1, s.docs.length), name);
        const docs = s.docs.map((d) => ({ ...d, ref: docOf(d.ref, name),
          data: () => turned(d.data()) }));
        return { docs, size: docs.length, empty: !docs.length };
      },
      doc: (id) => docOf(open().doc(id), name),
      add: write((d) => open().add(d)),
    });
    return query([]);
  };
  const db = {
    store: inner.store,
    collection: (name) => collectionOf(() => inner.collection(name), name),
    doc: (path) => { const [c, id] = path.split('/'); return db.collection(c).doc(id); },
    runTransaction: (fn) => inner.runTransaction(fn),
    batch() {
      const ops = [];
      const b = {
        set: (r, d, o) => { ops.push(() => r.set(d, o)); return b; },
        update: (r, d) => { ops.push(() => r.update(d)); return b; },
        delete: (r) => { ops.push(() => r.delete()); return b; },
        commit: async () => { for (const op of ops) await op(); },
      };
      return b;
    },
  };
  for (const [col, docs] of Object.entries(seed)) {
    for (const [id, d] of Object.entries(docs)) {
      inner.store.set(`${col}/${id}`, JSON.parse(JSON.stringify(d)));
    }
  }
  return {
    db, meter,
    reset() { meter.reads = 0; meter.writes = 0; meter.by = {}; },
    /** The stored document itself, to read or to change by hand. */
    at: (path) => inner.store.get(path),
    /** Writes a document as another program would: not on the meter. */
    put: (path, d) => inner.store.set(path, JSON.parse(JSON.stringify(d))),
    drop: (path) => inner.store.delete(path),
    /** Everything of these collections, or of all of them when none is
     * named, as one text: to compare byte for byte. */
    text: (...cols) => JSON.stringify([...inner.store.entries()]
      .filter(([k]) => !cols.length || cols.some((c) => k.startsWith(`${c}/`)))),
    all: (col) => [...inner.store.entries()]
      .filter(([k]) => k.startsWith(`${col}/`) && !k.slice(col.length + 1).includes('/'))
      .map(([k, v]) => ({ id: k.slice(col.length + 1), ...v })),
    timeline: (number) => [...inner.store.entries()]
      .filter(([k]) => k.startsWith(`confirmedBookings/${number}/timeline/`))
      .map(([, v]) => v),
  };
}

/** One login of each kind the rigs need: [department, permissions]. */
export const LOGINS = {
  sales: ['sales', ['invoices.view', 'invoices.create', 'invoices.edit',
    'quotations.view', 'quotations.manage']],
  accounts: ['accounts', ['accounts.view', 'accounts.post', 'invoices.view',
    'invoices.create', 'invoices.edit']],
  desk: ['hotels', ['bookings.view', 'bookings.update']],
  visitor: ['hr', ['users.view']],
};
export const mail = (who) => `${who}@example.test`;

/**
 * The real API on [world]. `call(who, path, body)` signs in as one of
 * LOGINS, or as the CEO, and answers {status, body}. The CEO's address
 * stays in the variable it is read into; no rig prints it.
 */
export async function api(world, options = {}) {
  const { createApp } = require('../../server/app.js');
  const { SUPER_ADMINS } = require('../../functions/staff-scope.js');
  for (const [who, [department, perms]] of Object.entries(LOGINS)) {
    world.put(`staff/${mail(who)}`, { name: `The ${who} login`, department,
      enabled: true, permsConfigured: true,
      perms: Object.fromEntries(perms.map((p) => [p, true])) });
  }
  const quiet = { info() {}, warn() {}, error() {} };
  const app = createApp(world.db, { log: quiet,
    FieldValue: { delete: () => null }, ...options,
    auth: { verifyIdToken: async (token) => ({ email_verified: true,
      email: token === 'ceo' ? SUPER_ADMINS[0] : mail(token) }) } });
  const server = await new Promise((done) => {
    const s = app.listen(0, '127.0.0.1', () => done(s));
  });
  const root = `http://127.0.0.1:${server.address().port}`;
  return {
    async call(who, path, body) {
      const r = await fetch(root + path, { method: 'POST',
        headers: { 'Content-Type': 'application/json',
          Authorization: `Bearer ${who}` },
        body: JSON.stringify(body) });
      return { status: r.status, body: await r.json().catch(() => ({})) };
    },
    async close() {
      server.closeAllConnections();
      await new Promise((done) => { server.close(done); });
    },
  };
}

// ── Made-up invoices, as the console writes them ───────────────────────

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug',
  'Sep', 'Oct', 'Nov', 'Dec'];
/** "2027-01-10" as the console prints a day: "10 Jan 2027". */
export const paper = (day) => {
  const [y, m, d] = day.split('-').map(Number);
  return `${d} ${MONTHS[m - 1]} ${y}`;
};
const nightsOf = (a, b) => Math.round((Date.parse(b) - Date.parse(a)) / 86400000);
const s = (n) => (n === 1 ? '' : 's');

/**
 * A hotel line of the invoice editor (hotelLine, lib/data/
 * invoice_service_lines.dart), in each of its four ways to price: [basis]
 * is 'room' (per room per night), 'person' (per person per night), 'stay'
 * (per person for the stay) or 'total'. [old]: in the words from before the
 * rooms (22 December). The rig proves that it equals the line the real
 * editor writes (hotelstays.fixtures.json).
 */
export function hotelLine(o = {}) {
  const x = { hotel: 'Sample Towers', city: 'Makkah', room: 'Quad', meal: '',
    from: '2027-01-10', to: '2027-01-15', rooms: 1, adults: 0, children: 0,
    infants: 0, guests: [], hcn: '', unit: 30000, basis: 'room', old: false, ...o };
  const nights = nightsOf(x.from, x.to);
  const persons = x.adults + x.children + x.infants;
  const by = [[x.adults, 'adult', 'adults'], [x.children, 'child', 'children'],
    [x.infants, 'infant', 'infants']].filter(([n]) => n > 0)
    .map(([n, one, many]) => `${n} ${n === 1 ? one : many}`);
  const who = x.children + x.infants > 0 ? by.join(', ')
    : x.adults > 0 ? String(x.adults) : '';
  const [n, r, p] = [`${nights} night${s(nights)}`, `${x.rooms} room${s(x.rooms)}`,
    `${persons} person${s(persons)}`];
  const pkr = (v) => `PKR ${v.toLocaleString('en-US')}`;
  // The quantity: nights × rooms, persons × nights, persons, or 1.
  const [qty, tag, words, sum] = {
    room: [nights * x.rooms, '', 'Per room per night', (t) => `${pkr(x.unit)} × ${r} × ${n} = ${t}`],
    person: [Math.max(1, persons) * nights, '(per person sharing)',
      x.old ? 'Per person' : 'Per person per night',
      (t) => `${pkr(x.unit)} per person × ${p} × ${n} = ${t}${x.old ? '' : ` (${r})`}`],
    stay: [Math.max(1, persons), '(per person for the stay)', 'Per person for the stay',
      (t) => `${pkr(x.unit)} per person for the stay × ${p} = ${t} (${r}, ${n})`],
    total: [1, '(total for the stay)', 'Total',
      (t) => `Total for the stay: ${t} (${n} × ${r}${persons > 0 ? `, ${p}` : ''})`],
  }[x.basis];
  return {
    title: ['Hotel', [x.hotel, x.city].filter(Boolean).join(', '), x.room,
      x.meal, x.adults > 0 ? `${x.adults} guest${s(x.adults)}` : '',
      `${paper(x.from)} › ${paper(x.to)}`, `${n} × ${r}`, tag].filter(Boolean).join(' · '),
    qty, unitPkr: x.unit,
    details: [['Hotel', x.hotel], ['City', x.city], ['Room type', x.room],
      ['Meal plan', x.meal], ['Guests', who], ['Check-in', paper(x.from)],
      ['Check-out', paper(x.to)], ['Nights', String(nights)],
      ['Rooms', String(x.rooms)], ['Hotel confirmation no. (HCN)', x.hcn],
      ...x.guests.map((g, i) => [`Traveller ${i + 1}`, g]),
      ['Rate basis', words], ['Calculation', sum(pkr(x.unit * qty))],
    ].filter(([, v]) => v).map(([l, v]) => ({ l, v })),
  };
}
export const visaLine = (unit = 45000) => ({ title: 'Visa · Umrah · Saudi Arabia',
  qty: 1, unitPkr: unit, details: [{ l: 'Visa type', v: 'Umrah' }] });

/**
 * A transport line of the invoice editor (transportLine, lib/data/
 * invoice_service_lines.dart). The rig transfers.test.mjs proves that it
 * equals the line the real editor writes (transfers.fixtures.json).
 */
export function tripLine(o = {}) {
  const x = { route: 'Jeddah Airport › Makkah hotel', vehicle: 'HiAce',
    day: '2027-01-10', vehicles: 1, persons: 6, names: [], unit: 22000, ...o };
  const on = x.day ? paper(x.day) : '';
  return {
    title: ['Transport', x.route, x.vehicle, on,
      x.persons > 0 ? `${x.persons} person${s(x.persons)}` : ''].filter(Boolean).join(' · '),
    qty: x.vehicles, unitPkr: x.unit,
    details: [['Route', x.route], ['Vehicle', x.vehicle], ['Service date', on],
      ['Vehicles', String(x.vehicles)], ['Persons', x.persons > 0 ? String(x.persons) : ''],
      ['Passengers', x.names.join('\n')]].filter(([, v]) => v).map(([l, v]) => ({ l, v })),
  };
}

/** A sales invoice as the console stores one. */
export const invoice = (number, items, o = {}) => ({ number, kind: 'invoice',
  partyType: 'b2c', customerName: 'Adeel Sample', phone: '0300 0000001',
  email: 'adeel@example.test', dept: 'sales', items, discountPkr: 0,
  discountPct: 0, marginPkr: 0, taxPkr: 0, paidPkr: 0, status: 'unpaid',
  notes: '', terms: '', createdBy: mail('sales'),
  createdAt: '2026-12-21T06:00:00.000Z', paidAt: null, paymentMethod: null,
  relatedNumber: null, ...o });

/** The hotel services of a booking that stand: not cancelled. */
export const standing = (b) => ((b || {}).components || [])
  .filter((c) => c.kind === 'hotel' && c.status !== 'cancelled');
/** The transfers of a booking that stand. */
export const driving = (b) => ((b || {}).components || [])
  .filter((c) => c.kind === 'transport' && c.status !== 'cancelled');
/** One transfer as the dispatcher reads it on the board. */
export const ride = (c) => {
  const f = (c || {}).fields || {};
  return { way: f.route || [f.pickupPoint, f.dropPoint].filter(Boolean).join(' › '),
    car: f.vehicle || '', day: f.serviceDate || day((c || {}).startAt), time: f.pickupTime || '',
    people: f.pax || '', names: f.travellers || '' };
};
/** The Pakistan day of a stored moment. */
export const day = (v) => (v
  ? new Date(Date.parse(v) + 5 * 3600000).toISOString().slice(0, 10) : '');
/** One service as a clerk would read it on the board. */
export const told = (c) => {
  const f = (c || {}).fields || {};
  return { hotel: f.hotelName || '', city: f.city || '', room: f.roomType || '',
    rooms: f.rooms || '', in: day((c || {}).startAt), out: day((c || {}).endAt),
    guests: f.travellers || '', hcn: (c || {}).supplierRef || '' };
};
