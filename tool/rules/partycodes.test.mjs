// Agent, vendor and customer codes: given once, never twice.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const pc = require('../../functions/party-codes.js');
let pass = 0, fail = 0;
const check = (n, ok, d = '') => { if (ok) pass++; else { fail++; console.log('FAIL', n, d); } };
function fakeDb(parties) {
  const store = { parties, counters: {} };
  const ref = (col, id) => ({ col, id,
    get: async () => ({ exists: !!store[col][id], id, data: () => store[col][id] }),
    set: async (v) => { store[col][id] = { ...(store[col][id] || {}), ...v }; } });
  return { store,
    doc: (path) => ref(...path.split('/')),
    collection: (col) => ({ doc: (id) => ref(col, id),
      get: async () => ({ docs: Object.entries(store[col]).map(([id, d]) => ({ id, data: () => d })) }) }),
    runTransaction: async (fn) => fn({
      get: (r) => r.get(),
      set: (r, v) => { store[r.col][r.id] = { ...(store[r.col][r.id] || {}), ...v }; },
      update: (r, v) => { store[r.col][r.id] = { ...store[r.col][r.id], ...v }; } }) };
}
check('format', pc.codeOf('agent', 1) === 'AG-0001' && pc.codeOf('vendor', 12) === 'VN-0012' && pc.codeOf('customer', 3) === 'CU-0003' && pc.codeOf('agent', 12345) === 'AG-12345');
const db = fakeDb({
  a1: { name: 'Zed Travels', type: 'agent', createdAt: '2026-01-02' },
  a2: { name: 'Al Noor', type: 'agent', createdAt: '2026-01-01' },
  a3: { name: 'Kept', type: 'agent', code: 'AG-0007' },
  v1: { name: 'Saudia', type: 'vendor' },
  c1: { name: 'Bilal', type: 'customer' },
  c2: { name: 'No type' },
});
const r = await pc.runPartyCodeSweep(db);
const p = db.store.parties;
check('every account is coded', r.made === 5 && Object.values(p).every((x) => /^(AG|VN|CU)-\d{4}$/.test(x.code)), JSON.stringify(p));
check('an existing code is never changed', p.a3.code === 'AG-0007');
check('new agent codes start above the highest in use, oldest first', p.a2.code === 'AG-0008' && p.a1.code === 'AG-0009', `${p.a2.code} ${p.a1.code}`);
check('vendors and customers count on their own', p.v1.code === 'VN-0001' && p.c1.code === 'CU-0001' && p.c2.code === 'CU-0002');
const codes = Object.values(p).map((x) => x.code);
check('no code is given twice', new Set(codes).size === codes.length);
check('a second sweep changes nothing', (await pc.runPartyCodeSweep(db)).made === 0);
p.n1 = { name: 'New Agent', type: 'agent' };
check('a new account takes the next number', await pc.ensurePartyCode(db, 'n1') === 'AG-0010' && await pc.ensurePartyCode(db, 'n1') === 'AG-0010');
check('a missing account is given nothing', await pc.ensurePartyCode(db, 'nope') === '');
console.log(`partycodes: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
