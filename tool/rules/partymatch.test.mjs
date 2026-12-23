// The customer list stops filling with people nobody typed.
//
// ── THE OWNER'S COMPLAINT ──────────────────────────────────────────────
//
// Posting a ticket sale "forces users to unnecessarily select names from
// strange existing lists". Four independent causes, and fixing the
// picker alone would have left the list just as strange:
//
//   1. `partyIdFor` matched `phone` and `name` by EXACT STRING, and a
//      miss did not fail — it CREATED a party. "0300-1234567" and
//      "03001234567" became two customers; so did "Ahmed Khan" and
//      "ahmed khan". Every invoice save, every mark-paid, every booking
//      import and every CSV row ran through it.
//   2. The picker was a Material dropdown over the whole collection —
//      no search of any kind.
//   3. "New customer" opened a `void` dialog nobody awaited, so the
//      customer just created was not the one the voucher posted against.
//   4. The six SALE tiles passed no partyType, so the filter
//      short-circuited and B2B agents appeared under "Customer *" — in
//      a business the owner declared B2C only. The RECEIPT tile did
//      pass it, so the two tiles disagreed with each other.
import { readFileSync } from 'node:fs';
import { runPartyKeySweep } from '../../server/triggers.js';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const MODEL = readFileSync(`${ROOT}/lib/data/models/finance_models.dart`, 'utf8');
const REPO = readFileSync(
  `${ROOT}/lib/features/admin/admin_providers.dart`, 'utf8');
const FIN = readFileSync(`${ROOT}/lib/features/admin/admin_finance.dart`, 'utf8');
const SAAS = readFileSync(
  `${ROOT}/lib/features/admin/admin_finance_saas.dart`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// The Dart normalisers, mirrored — the sweep must agree with them or a
// backfilled key never matches what the client writes.
const normPhone = (raw) => {
  const d = String(raw || '').replace(/[^0-9]/g, '');
  return d.length > 10 ? d.slice(-10) : d;
};
const normName = (raw) => String(raw || '').toLowerCase()
  .replace(/[^a-z0-9 ]/g, ' ').replace(/\s+/g, ' ').trim();

console.log('\nparty match — one customer, however the phone was written');

for (const [a, b] of [
  ['+92 300 1234567', '03001234567'],
  ['0300-1234567', '0300 1234567'],
  ['+923001234567', '300 1234 567'],
]) {
  check(`"${a}" and "${b}" are the same customer`,
    normPhone(a) === normPhone(b) && normPhone(a) !== '',
    `${normPhone(a)} vs ${normPhone(b)}`);
}
check('a genuinely different number is NOT merged in',
  normPhone('03001234567') !== normPhone('03007654321'));
check('a short number is kept whole rather than padded',
  normPhone('12345') === '12345');

for (const [a, b] of [
  ['Ahmed Khan', 'ahmed khan'],
  ['AHMED  KHAN', 'Ahmed Khan'],
  ['Ahmed-Khan', 'Ahmed Khan.'],
]) {
  check(`"${a}" and "${b}" are the same customer`,
    normName(a) === normName(b) && normName(a) !== '');
}
check('different people stay different',
  normName('Ahmed Khan') !== normName('Ahmad Khan'));

console.log('\nparty match — the Dart side agrees with the server side');

check('Party exposes phoneKey', /String get phoneKey/.test(MODEL));
check('Party exposes nameKey', /String get nameKey/.test(MODEL));
check('both are persisted, or nothing can query them',
  /'phoneKey': phoneKey/.test(MODEL) && /'nameKey': nameKey/.test(MODEL));
check('normalisePhone keeps the last 10 digits',
  /digits\.length > 10[\s\S]{0,120}substring\(digits\.length - 10\)/.test(MODEL));
check('normaliseName folds case and collapses whitespace',
  /toLowerCase\(\)[\s\S]{0,200}replaceAll\(RegExp\(r'\\s\+'\), ' '\)/.test(MODEL));

console.log('\nparty match — a near miss no longer mints a new customer');

check('partyIdFor queries phoneKey', /where\('phoneKey', isEqualTo: pk\)/.test(REPO));
check('and nameKey', /where\('nameKey', isEqualTo: nk\)/.test(REPO));
check('raw fields are still tried, for parties written before the keys',
  /where\('phone', isEqualTo: phone\.trim\(\)\)/.test(REPO) &&
  /where\('name', isEqualTo: n\)/.test(REPO),
  'the migration window would mint duplicates against legacy parties');
{
  // The create must be the LAST resort, after every lookup. The lookups
  // stand together in _findPartyId, which opens nothing (an invoice given to
  // another account asks it too); partyIdFor opens one only when none was
  // found.
  const body = (name) => new RegExp(
    `Future<String\\?> ${name}\\([\\s\\S]*?\\n  \\}`).exec(REPO)?.[0] ?? '';
  const find = body('_findPartyId');
  const fn = body('partyIdFor');
  const looked = fn.indexOf('await _findPartyId(');
  const create = fn.indexOf('.add(');
  check('creating is the last resort, after every lookup',
    looked > 0 && create > looked
      && /if \(found != null\) return found;/.test(fn.slice(looked, create))
      && !/isEqualTo:/.test(fn),
    'a lookup runs after the create — the order decides whether a '
    + 'duplicate is born');
  check('every key is looked up before that, and looking opens nothing',
    ['phoneKey', 'phone', 'nameKey', 'name']
      .every((k) => find.includes(`where('${k}', isEqualTo:`))
      && !/\.(add|set|update)\(/.test(find));
}

console.log('\nposting — search, not a scroll');

check('the party picker is an Autocomplete', /Autocomplete<Party>/.test(FIN));
check('it searches the name', /p\.nameKey\.contains\(q\)/.test(FIN));
check('and the phone, which is what an operator reads off a message',
  /p\.phoneKey\.contains\(digits\)/.test(FIN));
check('the old search-less dropdown is gone',
  !/DropdownButtonFormField<String>\(\s*\n\s*initialValue: _partyId/.test(FIN),
  'the whole parties collection is still rendered as one menu');
check('typing past a selection clears it',
  /if \(sel != null && t != sel\)[\s\S]{0,80}_partyId = null/.test(FIN),
  'a voucher could post against a party the operator moved away from');

console.log('\nposting — "New customer" selects the customer it creates');

check('showPartyDialog returns an id', /Future<String\?> showPartyDialog/.test(FIN));
check('over a typed dialog route', /return (?:await )?showDialog<String>\(/.test(FIN));
check('and pops WITH the id', /Navigator\.pop\(context, id\)/.test(FIN));
check('the posting dialog awaits it and selects the result',
  // 400, not 220: the handler sits six levels deep inside the dialog
  // tree, and the indentation alone is most of the gap.
  /final id = await showPartyDialog\([\s\S]{0,400}_partyId = id/.test(FIN));

console.log('\nposting — a B2C sale offers customers, not agents');

{
  const tiles = SAAS.match(/showVoucherDialog\([^;]*?VoucherType\.sale,[^;]*?\)/gs) || [];
  // The bare sale door was removed (2026-12-12): a sale is entered once,
  // as an invoice, so it cannot be counted twice. Should a tile return,
  // it must scope its picker (next check).
  check('no screen opens a bare sale voucher: a sale is entered once, as an invoice',
    tiles.length === 0, `${tiles.length} sale tiles found`);
  check('and every one scopes its picker to customers',
    tiles.every((t) => /partyType: 'customer'/.test(t)),
    `${tiles.filter((t) => !/partyType: 'customer'/.test(t)).length} still unscoped`);
}

console.log('\nposting — the dialog accepts what an accountant types');

check('a forward-dated sale is possible',
  !/lastDate: DateTime\.now\(\)\.add\(const Duration\(days: 1\)\),\s*\n\s*\)/
    .test(FIN) && /lastDate: DateTime\(DateTime\.now\(\)\.year \+ 2\)/.test(FIN),
  'a deposit against next month\'s departure could not be entered');
check('a decimal amount is kept to two places, not refused',
  /double\.tryParse\(typed\)/.test(FIN) && /money2\(asDouble\)/.test(FIN),
  '"12,500.50" answered "Enter a valid amount"');
check('and a genuinely bad amount says what it saw',
  /is not a number/.test(FIN));

console.log('\nparty match — the backfill gives existing parties their keys');

{
  const store = new Map([
    ['p1', { name: 'Ahmed Khan', phone: '+92 300 1234567' }],
    ['p2', { name: 'ahmed  khan', phone: '03001234567' }],
    ['p3', { name: 'Fatima Bibi', phone: '0321 9876543' }],
    ['p4', { name: 'Already Keyed', phone: '0300 1112223',
      nameKey: 'already keyed', phoneKey: '3001112223' }],
  ]);
  // The paged scan the sweep really makes: ordered by id, a page at a
  // time, from after the last document of the previous page.
  const pageOf = (after, lim) => {
    const all = [...store.entries()].sort(([a], [b]) => a < b ? -1 : 1)
      .filter(([id]) => !after || id > after.id)
      .slice(0, lim)
      .map(([id, d]) => ({
        id, data: () => d,
        ref: { set: async (patch) => Object.assign(d, patch) },
      }));
    return { docs: all, empty: all.length === 0, size: all.length };
  };
  const db = {
    collection: () => ({
      where: () => ({ limit: () => ({ get: async () => ({ empty: true, docs: [] }) }) }),
      orderBy: () => {
        let after = null, lim = Infinity;
        const q = {
          limit(n) { lim = n; return q; },
          startAfter(doc) { after = doc; return q; },
          get: async () => pageOf(after, lim),
        };
        return q;
      },
    }),
  };
  const logged = [];
  const log = { info: (m, x) => logged.push(x), error: (m, x) => logged.push(x) };

  const r1 = await runPartyKeySweep(db, { log });
  check('it keys only the parties that lacked keys', r1.ok && r1.keyed === 3,
    JSON.stringify(r1));
  check('and the keys it wrote match the Dart normalisers',
    store.get('p1').phoneKey === '3001234567' &&
    store.get('p1').nameKey === 'ahmed khan',
    JSON.stringify(store.get('p1')));
  check('an already-keyed party is left alone',
    store.get('p4').nameKey === 'already keyed');
  check('it REPORTS the duplicates it found rather than merging them',
    r1.collisions === 1,
    `collisions ${r1.collisions} — merging statements is a human decision`);
  check('p1 and p2 now resolve to the same key, so no THIRD is minted',
    store.get('p1').phoneKey === store.get('p2').phoneKey);

  const r2 = await runPartyKeySweep(db, { log });
  check('a second run keys nothing — safe on every boot',
    r2.ok && r2.keyed === 0, JSON.stringify(r2));

  // The tail. 1,200 unkeyed parties is three pages; the old scan read
  // the same first 500 every pass and never reached the other 700.
  for (let i = 0; i < 1200; i++) {
    store.set(`z${String(i).padStart(4, '0')}`,
      { name: `Party ${i}`, phone: `0300${String(1000000 + i)}` });
  }
  const r3 = await runPartyKeySweep(db, { log });
  const unkeyed = [...store.values()].filter((d) => !d.nameKey).length;
  check('every party gets its keys, not just the first page',
    r3.ok && r3.keyed === 1200 && unkeyed === 0,
    `keyed ${r3.keyed}, still unkeyed ${unkeyed}`);
}

console.log(`\npartymatch: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
