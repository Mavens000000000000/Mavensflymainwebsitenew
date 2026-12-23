/**
 * The shared in-memory Firestore (mem-db.mjs) plus what the traveller
 * allocation code leans on and the shared fake does not have:
 *
 *   - FieldValue.delete / arrayUnion / arrayRemove on update, also on a
 *     dotted path;
 *   - tx.getAll(...refs) inside a transaction (one round trip, as in
 *     the Admin SDK);
 *   - read counters: `stats.reads` (documents read; a query counts the
 *     documents it returns, one at least) and
 *     `stats.trips` (sequential waits: reads issued together count once,
 *     measured with a per-read latency when `stats.latency` is set);
 *   - hooks: `stats.onUpdate` (awaited before an update lands) and
 *     `stats.beforeTx` (awaited before a transaction queues), to force
 *     an interleaving two users would hit on the real database.
 *
 * A separate file, so mem-db.mjs and every rig on it stay untouched.
 */
import { memDb as baseMemDb } from './mem-db.mjs';

export const FieldValue = {
  delete: () => ({ __fv: 'delete' }),
  arrayUnion: (...v) => ({ __fv: 'union', v }),
  arrayRemove: (...v) => ({ __fv: 'remove', v }),
};

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)));

/** Applies one update map to a stored document, sentinels included. */
function applyUpdate(cur, d) {
  for (const [k, v] of Object.entries(d)) {
    const parts = k.split('.');
    let o = cur;
    for (let i = 0; i < parts.length - 1; i++) {
      if (typeof o[parts[i]] !== 'object' || o[parts[i]] === null) o[parts[i]] = {};
      o = o[parts[i]];
    }
    const last = parts[parts.length - 1];
    if (v && typeof v === 'object' && v.__fv) {
      const arr = Array.isArray(o[last]) ? o[last] : [];
      if (v.__fv === 'delete') delete o[last];
      else if (v.__fv === 'union') o[last] = [...arr, ...v.v.filter((x) => !arr.some((y) => same(x, y))).map(clone)];
      else if (v.__fv === 'remove') o[last] = arr.filter((y) => !v.v.some((x) => same(x, y)));
      continue;
    }
    o[last] = clone(v);
  }
}

export function memDb() {
  const raw = baseMemDb();
  const stats = { reads: 0, trips: 0, latency: 0, onUpdate: [], beforeTx: [] };
  let inFlight = 0;
  // A trip is a wait no other read overlapped: reads issued together
  // (Promise.all, getAll) are one trip, as on the real database.
  // [n]: documents read, or a function of the answer (a query is
  // billed per document it returns, one at least).
  const read = async (fn, n = 1) => {
    if (inFlight === 0) stats.trips++;
    inFlight++;
    try {
      if (stats.latency) await new Promise((r) => setTimeout(r, stats.latency));
      const out = await fn();
      stats.reads += typeof n === 'function' ? n(out) : n;
      return out;
    } finally {
      // The next read issued in the same tick still overlaps this one.
      await null;
      inFlight--;
    }
  };
  const wrapRef = (col, id, base) => {
    const ref = {
      id,
      path: `${col}/${id}`,
      _raw: base,
      async get() {
        const s = await read(() => base.get());
        return { ...s, ref };
      },
      set: (d, o) => base.set(d, o),
      create: (d) => base.create(d),
      async update(d) {
        for (const h of stats.onUpdate) await h(`${col}/${id}`, d);
        const cur = raw.store.get(`${col}/${id}`);
        if (!cur) throw new Error('update on missing doc');
        applyUpdate(cur, d);
      },
      delete: () => base.delete(),
      collection: (sub) => wrapCol(`${col}/${id}/${sub}`, base.collection(sub)),
    };
    return ref;
  };
  const wrapCol = (col, b) => {
    const w = {
      where: (...a) => { b.where(...a); return w; },
      orderBy: (...a) => { b.orderBy(...a); return w; },
      limit: (n) => { b.limit(n); return w; },
      async get() {
        const r = await read(() => b.get(), (x) => Math.max(1, x.docs.length));
        return { ...r, docs: r.docs.map((d) => ({ ...d, ref: wrapRef(col, d.id, d.ref) })) };
      },
      doc: (id) => {
        const base = b.doc(id);
        return wrapRef(col, base.id, base);
      },
      add: async (d) => { const r = await b.add(d); return wrapRef(col, r.id, r); },
    };
    return w;
  };
  const db = {
    store: raw.store,
    stats,
    collection: (c) => wrapCol(c, raw.collection(c)),
    doc: (p) => { const [c, i] = p.split('/'); return db.collection(c).doc(i); },
    batch() {
      const ops = [];
      return {
        set(ref, d, o) { ops.push(() => ref.set(d, o)); return this; },
        update(ref, d) { ops.push(() => ref.update(d)); return this; },
        delete(ref) { ops.push(() => ref.delete()); return this; },
        async commit() { for (const op of ops) await op(); ops.length = 0; },
      };
    },
    async runTransaction(fn) {
      for (const h of stats.beforeTx) await h();
      return raw.runTransaction((tx) => fn({
        get: (ref) => tx.get(ref),
        // One round trip for every document, as the Admin SDK's getAll.
        getAll: (...refs) => read(() => Promise.all(refs.map((r) => tx.get(r._raw || r)))
          .then((snaps) => snaps.map((s, i) => ({ ...s, ref: refs[i] }))), refs.length),
        set: (ref, d, o) => tx.set(ref, d, o),
        create: (ref, d) => tx.create(ref, d),
        update: (ref, d) => tx.update(ref, d),
        delete: (ref) => tx.delete(ref),
      }));
    },
  };
  return db;
}

// Self-test: `node tool/rules/mem-db-fv.mjs` checks the sentinels,
// getAll and the trip counter on their own.
if (import.meta.url === `file://${process.argv[1]}`) {
  const db = memDb();
  let pass = 0; let fail = 0;
  const check = (n, ok) => { if (ok) pass++; else { fail++; console.log('FAIL', n); } };
  await db.doc('a/1').set({ list: ['x'], nested: { keep: 1, drop: 2 }, gone: 1 });
  await db.doc('a/1').update({ list: FieldValue.arrayUnion('y', 'x'), 'nested.drop': FieldValue.delete(), gone: FieldValue.delete() });
  let d = db.store.get('a/1');
  check('arrayUnion adds once', same(d.list, ['x', 'y']));
  check('delete on a dotted path and a top field', same(d.nested, { keep: 1 }) && !('gone' in d));
  await db.doc('a/1').update({ list: FieldValue.arrayRemove('x') });
  d = db.store.get('a/1');
  check('arrayRemove', same(d.list, ['y']));
  await db.doc('a/2').set({ n: 2 });
  db.stats.reads = 0; db.stats.trips = 0;
  const got = await db.runTransaction(async (tx) => {
    const snaps = await tx.getAll(db.doc('a/1'), db.doc('a/2'), db.doc('a/3'));
    tx.update(db.doc('a/2'), { n: 3 });
    return snaps.map((s) => s.exists);
  });
  check('getAll reads several in one trip', same(got, [true, true, false]) && db.stats.trips === 1 && db.stats.reads === 3);
  check('a write inside the transaction lands', db.store.get('a/2').n === 3);
  db.stats.trips = 0;
  await Promise.all([db.doc('a/1').get(), db.collection('a').get()]);
  check('reads issued together are one trip', db.stats.trips === 1);
  await db.doc('a/1').get(); await db.doc('a/2').get();
  check('reads one after the other are two more', db.stats.trips === 3);
  console.log(`mem-db-fv: ${pass} passed, ${fail} failed`);
  process.exit(fail ? 1 : 0);
}
