/**
 * An in-memory Firestore, covering the surface this pipeline touches.
 *
 * Shared by the rigs that need a whole database rather than a stub —
 * the Gateway acceptance rig and the §18 journey. One copy, so a fix to
 * the fake (merge semantics, dotted field paths, ordering) is a fix for
 * every rig that leans on it rather than a divergence between two
 * hand-maintained copies.
 */
export function memDb() {
  const store = new Map();
  let autoId = 0;
  let txChain = Promise.resolve();
  const clone = (v) => JSON.parse(JSON.stringify(v));
  const setPath = (obj, key, val) => {
    const parts = key.split('.');
    let o = obj;
    for (let i = 0; i < parts.length - 1; i++) {
      if (typeof o[parts[i]] !== 'object' || o[parts[i]] === null) o[parts[i]] = {};
      o = o[parts[i]];
    }
    o[parts[parts.length - 1]] = val;
  };
  const docRef = (col, id) => ({
    id,
    async get() {
      const d = store.get(`${col}/${id}`);
      return { exists: !!d, id, data: () => (d ? clone(d) : undefined) };
    },
    async set(d, opts) {
      const cur = (opts && opts.merge && store.get(`${col}/${id}`)) || {};
      store.set(`${col}/${id}`, { ...cur, ...clone(d) });
    },
    // Create-only, as Firestore's: an existing document is refused.
    async create(d) {
      if (store.has(`${col}/${id}`)) {
        const e = new Error(`6 ALREADY_EXISTS: ${col}/${id}`);
        e.code = 6;
        throw e;
      }
      store.set(`${col}/${id}`, clone(d));
    },
    async update(d) {
      const cur = store.get(`${col}/${id}`);
      if (!cur) throw new Error('update on missing doc');
      for (const [k, v] of Object.entries(d)) {
        if (k.includes('.')) setPath(cur, k, clone(v));
        else cur[k] = clone(v);
      }
    },
    // Real deletes: the §11 timer sweep clears a resolved chase by
    // deleting its document, and a fake that kept it would re-fire the
    // same WhatsApp on every pass.
    async delete() { store.delete(`${col}/${id}`); },
    // Subcollections. Supplier cost and margin live in
    // hotelRequests/{id}/private/costing precisely BECAUSE a
    // subcollection does not inherit its parent's read rule — so a fake
    // that cannot express one cannot exercise the code that keeps the
    // customer out of the buy price.
    collection(sub) { return collection(`${col}/${id}/${sub}`); },
  });
  const collection = (col) => {
    const q = { filters: [], order: null, lim: Infinity };
    const b = {
      // Operators, not just equality: the §11 timer sweep is a range
      // query, and a fake that silently answered it as "==" would make
      // an unread quotation look like a chased one.
      where(f, op, v) { q.filters.push([f, op, v]); return b; },
      orderBy(f) { q.order = f; return b; },
      limit(n) { q.lim = n; return b; },
      async get() {
        // DIRECT children only. The store is flat, so
        // `hotelRequests/r1/private/costing` also starts with
        // `hotelRequests/` — without the slash test, listing requests
        // would return costing documents as if they were requests.
        let rows = [...store.entries()]
          .filter(([k]) => k.startsWith(`${col}/`) &&
            !k.slice(col.length + 1).includes('/'))
          .map(([k, v]) => ({ id: k.slice(col.length + 1), d: v }));
        for (const [f, op, v] of q.filters) {
          rows = rows.filter((r) => {
            const a = String(f).split('.').reduce((o, k) => (o == null ? undefined : o[k]), r.d);
            switch (op) {
              case '<': return a < v;
              case '<=': return a <= v;
              case '>': return a > v;
              case '>=': return a >= v;
              case 'in': return Array.isArray(v) && v.includes(a);
              case 'array-contains': return Array.isArray(a) && a.includes(v);
              default: return a === v;
            }
          });
        }
        if (q.order) {
          rows.sort((a, b2) =>
            String(b2.d[q.order] || '').localeCompare(String(a.d[q.order] || '')));
        }
        rows = rows.slice(0, q.lim);
        const docs = rows.map((r) => ({
          id: r.id, exists: true, ref: docRef(col, r.id), data: () => clone(r.d),
        }));
        return { docs, empty: docs.length === 0, size: docs.length };
      },
      doc: (id) => docRef(col, id ?? `auto-${++autoId}`),
      async add(d) { const r = docRef(col, `auto-${++autoId}`); await r.set(d); return r; },
    };
    return b;
  };
  return {
    store,
    doc: (path) => { const [c, i] = path.split('/'); return docRef(c, i); },
    collection,
    // Transactions, serialized through a promise chain so concurrent
    // callers queue instead of interleaving — the counter tests lean
    // on this to prove two same-second issues cannot mint one number.
    // tx.set/update/delete delegate to the docRef methods, whose
    // bodies mutate the store synchronously (no awaits inside), so an
    // un-awaited tx.set still lands before the transaction returns.
    // No rollback simulation: a throwing fn leaves earlier writes in
    // place, unlike real Firestore — nothing here tests mid-tx abort.
    runTransaction(fn) {
      const run = txChain.then(async () => {
        // As Firestore does: a read after a write in one transaction
        // is refused. Without this the fake let through an order the
        // real database rejects (confirming a B2B quotation, Dec 2026).
        let wrote = false;
        const w = (f) => (...args) => { wrote = true; return f(...args); };
        const tx = {
          get: (ref) => {
            if (wrote) {
              throw new Error('Firestore transactions require all reads ' +
                'to be executed before all writes.');
            }
            return ref.get();
          },
          set: w((ref, d, opts) => ref.set(d, opts)),
          create: w((ref, d) => ref.create(d)),
          update: w((ref, d) => ref.update(d)),
          delete: w((ref) => ref.delete()),
        };
        return fn(tx);
      });
      txChain = run.catch(() => {});
      return run;
    },
    // WriteBatch, as far as this pipeline leans on it: queued set/delete
    // applied on commit. (No atomicity simulation — nothing here tests
    // mid-batch failure against the fake.)
    batch() {
      const ops = [];
      return {
        set(ref, d, opts) { ops.push(() => ref.set(d, opts)); return this; },
        update(ref, d) { ops.push(() => ref.update(d)); return this; },
        delete(ref) { ops.push(() => ref.delete()); return this; },
        async commit() {
          for (const op of ops) await op();
          ops.length = 0;
        },
      };
    },
  };
}
