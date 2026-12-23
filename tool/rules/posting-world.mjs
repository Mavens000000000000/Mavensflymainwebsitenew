/**
 * A Posting Center on the in-memory database, for the rigs that drive
 * its real routes: who signs in, what is stored, what the server read
 * and what it changed.
 *
 * Every name, passport and address is made up.
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');

export const ACCOUNTS = 'accounts@example.test';
export const SALES = 'sales@example.test';
export const VISA_DESK = 'visa.desk@example.test';
export const VIEWER = 'viewer@example.test';

/** 1:1 what is stored at [path], or undefined. */
const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)));

/**
 * [data] as Firestore takes it. For one `undefined` in it Firestore
 * refuses the whole save; the in-memory database would drop the field.
 */
function noGaps(data, at = '') {
  for (const [k, v] of Object.entries(data)) {
    if (v === undefined) throw new Error(`Cannot use "undefined" as a Firestore value (found in field "${at}${k}").`);
    if (v && typeof v === 'object') noGaps(v, `${at}${k}.`);
  }
  return data;
}

/**
 * What Firestore does with its marks in an update: a list grows or shrinks,
 * a field goes. The in-memory database would store the mark itself.
 */
class Mark { constructor(work) { this.work = work; } }
const listOf = (v) => (Array.isArray(v) ? v : []);
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
export const FieldValue = {
  delete: () => new Mark(() => undefined),
  arrayUnion: (...v) => new Mark((was) => [...listOf(was),
    ...v.filter((x) => !listOf(was).some((y) => equal(x, y)))]),
  arrayRemove: (...v) => new Mark((was) => listOf(was).filter((x) => !v.some((y) => equal(x, y)))),
};
/** [patch] with its marks worked out on [was], and the names of what goes. */
function worked(patch, was) {
  const out = {}, gone = [];
  for (const [k, v] of Object.entries(patch)) {
    const now = v instanceof Mark ? v.work((was || {})[k]) : v;
    if (now === undefined) gone.push(k); else out[k] = now;
  }
  return { out, gone };
}

/**
 * The database with two notebooks: `seen` counts what was read the way
 * Firestore bills it (one per document, at least one per question) and
 * keeps the questions themselves (`asked`), and `updates` every change
 * made to a record that already existed.
 *
 * While `seen.timed` is set `seen.trips` counts how often somebody waits for
 * the database: what is asked together is one trip, and what is asked one
 * after another is one trip each.
 */
function watched(db) {
  const seen = { queries: 0, docs: 0, asked: [], timed: false, trips: 0 };
  let under = 0;
  const trip = async () => {
    if (!seen.timed) return;
    if (!under++) seen.trips++;
    await new Promise((r) => { setImmediate(r); });
    under--;
  };
  const updates = [];
  const { due, wasRead } = moments(db);
  const wrapDoc = (ref, path) => ({ ...ref,
    get: async () => {
      seen.queries++; seen.docs++;
      await trip();
      const snap = frozen(due, await ref.get());
      await wasRead([path]);
      return snap;
    },
    set: (data, opts) => ref.set(noGaps(data), opts),
    create: (data) => ref.create(noGaps(data)),
    update: async (patch) => {
      noGaps(patch);
      const { out, gone } = worked(patch, db.store.get(path));
      updates.push({ path, patch: clone({ ...out, ...Object.fromEntries(gone.map((k) => [k, null])) }) });
      await ref.update(out);
      for (const k of gone) delete db.store.get(path)[k];
    },
  });
  const raw = db.collection;
  db.collection = (col) => {
    const wrap = (b) => new Proxy(b, { get(t, k) {
      if (k === 'where' || k === 'orderBy' || k === 'limit') {
        return (...a) => {
          if (k === 'where' && a[1] === 'in' && a[2].length > 30) {
            throw new Error(`Firestore takes at most 30 values in one "in", not ${a[2].length}`);
          }
          t[k](...a);
          return wrap(t);
        };
      }
      if (k === 'get') {
        return async () => {
          await trip();
          const r = await t.get();
          seen.asked.push({ of: col, where: clone(t.q.filters) });
          seen.queries++;
          seen.docs += Math.max(1, r.size);
          const found = r.docs.map((d) => frozen(due, d));
          await wasRead(r.docs.map((d) => `${col}/${d.id}`));
          return { ...r, docs: found.map((d) => ({ ...d, ref: wrapDoc(d.ref, `${col}/${d.id}`) })) };
        };
      }
      if (k === 'doc') return (id) => { const d = t.doc(id); return wrapDoc(d, `${col}/${d.id}`); };
      return t[k];
    } });
    return wrap(raw(col));
  };
  return { seen, updates, due };
}

/** [snap] as it was read: the in-memory database looks only when it is asked for the data. */
function frozen(due, snap) {
  if (!due.size) return snap;
  const data = snap.data();
  return { ...snap, data: () => clone(data) };
}
/** Somebody wrote what a transaction has just read. */
class Clash { constructor(work) { this.work = work; } }
/**
 * Two people at the same moment. `due` says what somebody else does as soon as
 * a record has been read, by its path. Whoever reads it plainly goes on with
 * what he read, which is old by then. A transaction is run again from its
 * first line, as Firestore does when what it read has been written since.
 */
function moments(db) {
  const due = new Map();
  let inside = false;
  const wasRead = async (paths) => {
    const path = paths.find((p) => due.has(p));
    if (path === undefined) return;
    const work = due.get(path);
    due.delete(path);
    if (inside) throw new Clash(work);
    await work();
  };
  const run = db.runTransaction;
  db.runTransaction = async (fn) => {
    for (;;) {
      let clash = null;
      const out = await run(async (tx) => {
        inside = true;
        try { return await fn(tx); }
        catch (e) { if (!(e instanceof Clash)) throw e; clash = e; return undefined; }
        finally { inside = false; }
      });
      if (!clash) return out;
      await clash.work();
    }
  };
  return { due, wasRead };
}

/**
 * A fresh Posting Center. `close()` it at the end. With [marks] the routes are
 * given Firestore's own marks; without, only a stand-in for "take this field
 * away", which leaves the field empty.
 */
export async function postingWorld({ marks = false } = {}) {
  const db = memDb();
  const { seen, updates, due } = watched(db);
  let who = ACCOUNTS;
  const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
    FieldValue: marks ? FieldValue : { delete: () => null },
    auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  /** As [email]: GET [path], or POST it with [body]. */
  const call = async (email, path, body) => {
    who = email;
    const headers = { Authorization: 'Bearer x' };
    const r = await fetch(`http://127.0.0.1:${srv.address().port}${path}`,
      body === undefined ? { headers } : { method: 'POST',
        headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const put = (path, data) => { db.store.set(path, clone(data)); };
  const get = (path) => clone(db.store.get(path));
  const login = (email, name, department, perms) => put(`staff/${email}`, { name, department,
    enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])) });
  login(ACCOUNTS, 'Test Accounts', 'accounts', ['accounts.view', 'accounts.post']);
  login(SALES, 'Test Sales', 'sales', ['invoices.create', 'bookings.update', 'bookings.view']);
  login(VISA_DESK, 'Test Visa Desk', 'visas', ['bookings.view', 'bookings.update']);
  login(VIEWER, 'Test Viewer', 'visas', ['bookings.view']);
  put('parties/AG1', { type: 'agent', name: 'Test Agent One', enabled: true });
  put('parties/AG2', { type: 'agent', name: 'Test Agent Two', enabled: true });
  put('parties/CU1', { type: 'customer', name: 'Test Customer', enabled: true });
  put('parties/V1', { type: 'vendor', name: 'Test Vendor One', enabled: true });
  put('parties/V2', { type: 'vendor', name: 'Test Vendor Two', enabled: true });

  return { db, call, put, get, login, seen, updates,
    /** As soon as somebody has read the record [path], [work] is done by somebody else. */
    meanwhile: (path, work) => { due.set(path, work); },
    /** November 2026 and everything before it is closed. */
    closeNovember: () => put('settings/books', { closedThrough: '2026-11',
      closedUntilIso: '2026-11-30T19:00:00.000Z' }),
    /** A vendor bill of PKR 30,000 as posting writes it. */
    bill: (id, extra = {}) => put(`finTxns/${id}`, { voucher: 'bill', refNo: id,
      date: '2026-12-10T10:00:00.000Z', debitAccountId: 'cos_visas', creditAccountId: 'ap',
      amountPkr: 30000, partyId: 'V1', currency: 'PKR', fxRate: 1, amountFx: 0,
      voided: false, approved: true, ...extra }),
    /** A payment voucher that names that bill. */
    payment: (id, billId, extra = {}) => put(`finTxns/${id}`, { voucher: 'payment',
      refNo: 'MF-PV-261225-0001', date: '2026-12-25T10:00:00.000Z', debitAccountId: 'ap',
      creditAccountId: 'bank', amountPkr: 30000, partyId: 'V1', billId,
      voided: false, approved: true, ...extra }),
    /** The entry that takes a bill back out (Costs and vendors). */
    reversal: (billRef, extra = {}) => put(`finTxns/${billRef}-REV`, { voucher: 'journal',
      refNo: `${billRef}-REV`, date: '2026-12-26T10:00:00.000Z', debitAccountId: 'ap',
      creditAccountId: 'cos_visas', amountPkr: 30000, partyId: 'V1',
      voided: false, approved: true, ...extra }),
    close: () => srv.close() };
}
