/**
 * Every Firestore write of multi-currency step 1, against the rules.
 *
 * Step 1 adds no rule. The owner's rate save is ONE transaction that
 * replaces `settings/fxRates` with the next table and appends one entry
 * to `settings/fxRatesLog` (arrayUnion, merge), the documents that
 * lib/data/rate_table_repo.dart writes; the shapes come from the
 * `saves` of fxrates.fixtures.json, which test/rate_table_test.dart
 * proves the Dart produces. The weekly bell item is the fixture's
 * `reminder`, written exactly as the console writes it. Then the
 * supplier's usual currency, the desk's currency pick, the desk's sheet
 * sync, the approval chain with its new costing keys, the old desk
 * table and the quotations a client must never write.
 *
 * Run it twice, under the repository's rules and under the file
 * RULES_FILE names — the second time with the 2 October file
 * (`git show 266e489:firestore.rules`), the best estimate of what is
 * live; delete that copy after the run, it holds the owner addresses:
 *
 *   firebase emulators:exec --only firestore --project mavensfly-rules-test \
 *     "node tool/rules/fxwrites.test.mjs"
 *   RULES_FILE=<the 266e489 file> firebase emulators:exec … (the same)
 *
 * Two results differ between the files on purpose, and each is expected
 * from the rules text itself, never weakened: an account whose permission
 * map is empty sets a usual currency only where the rules carry the
 * department defaults (`function deptDefaultPerm(`), and a client reads a
 * quotation by number only where the rules have a quotations block
 * (`match /quotations/{number}`).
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
  arrayUnion, collection, doc, getDoc, getDocs, increment, limit, query,
  runTransaction, setDoc, setLogLevel, updateDoc, where, writeBatch,
} from 'firebase/firestore';
import { projectFor } from './fresh.mjs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const REPO_RULES = `${ROOT}/firestore.rules`;
const RULES_PATH = process.env.RULES_FILE || REPO_RULES;
const RULES = readFileSync(RULES_PATH, 'utf8');
const [HOST, PORT] = (process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080')
  .split(':');
const FIX = JSON.parse(
  readFileSync(`${ROOT}/tool/rules/fxrates.fixtures.json`, 'utf8'));

// The SDK logs every refused write with the emulator's trace; each case's
// own result is printed below, so the trace is noise here.
setLogLevel('silent');

// What this rules text grants that the other file does not.
const HAS_DEPT_DEFAULTS = RULES.includes('function deptDefaultPerm(');
const HAS_QUOTATIONS_BLOCK = RULES.includes('match /quotations/{number}');

const mask = (s) =>
  String(s).replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+/g, '<address>');
let pass = 0; let fail = 0;
const check = async (name, fn) => {
  try {
    await fn();
    console.log(`  ok    ${name}`);
    pass++;
  } catch (e) {
    // The first line only, with any address masked: an error message
    // could echo a token's email.
    console.log(`  FAIL  ${name}\n        ${mask(String(e).split('\n')[0])}`);
    fail++;
  }
};
const expect = (cond, what) => {
  if (!cond) throw new Error(what);
};
const allowedIf = (allowed, p) => (allowed ? assertSucceeds(p) : assertFails(p));

// ── The owner login, from the console's own list ───────────────────────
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

console.log(`\nfxwrites — rules: ${RULES_PATH === REPO_RULES
  ? 'firestore.rules (repository)' : 'RULES_FILE'}, sha256 `
  + `${createHash('sha256').update(RULES).digest('hex').slice(0, 12)}…, `
  + `${(RULES.match(/\n/g) || []).length} lines; department defaults `
  + `${HAS_DEPT_DEFAULTS ? 'present' : 'absent'}, quotations block `
  + `${HAS_QUOTATIONS_BLOCK ? 'present' : 'absent'}`);

const env = await initializeTestEnvironment({
  projectId: projectFor(import.meta.url),
  firestore: { rules: RULES, host: HOST, port: Number(PORT) },
});
await env.clearFirestore();

const SALES = 'sales.person@example.test';
const ACCOUNTS = 'accounts.manager@example.test';
const HOTELS = 'hotels.desk@example.test';
const TRANSPORT = 'transport.desk@example.test';
const VIEWER = 'desk.viewer@example.test';
const SUPERDEPT = 'super.dept@example.test';
const SYSADMIN = 'system.admin@example.test';
const EMPTYMAP = 'hotels.emptymap@example.test';
const DISABLED = 'disabled.staff@example.test';
const UNVERIFIED = 'unverified.staff@example.test';
const CUSTOMER = 'customer@example.test';

const REQ = 'MF-REQ-261208-0001';
const AT = '2026-12-08T05:05:00.000Z';

const staff = (email, department, perms, extra = {}) => ({
  email, name: email.split('@')[0], department, enabled: true, role: 'staff',
  permsConfigured: true, perms, ...extra,
});

/** A vendor as Vendor.toMap() writes it (lib/data/models/vendor.dart). */
const vendorMap = (name) => ({
  service: 'hotel', services: ['hotel'], name, contact: '', phone: '',
  email: '', driveFolderUrl: '', dept: 'hotels', priority: 0, sheetUrl: '',
  sheetWebhookUrl: 'https://example.test/hook', notifyWhatsApp: false,
  whatsappVerified: false, sheetId: '', gid: '', enabled: true,
  quotesCount: 0, acceptedCount: 0, lastSyncAt: null, lastTabSyncAt: null,
  lastGatewayAttemptAt: null, lastGatewayAction: '', syncHealthy: true,
  lastSyncError: '', lastError: '', tokenOk: true, tier: 'standard',
  includeInFanout: true,
});

/** A quote as VendorQuote.toMap() writes it (hotel_procurement.dart). */
const quoteMap = (over = {}) => ({
  requestNumber: REQ, vendorId: 'v1', vendorName: 'Makkah Rooms',
  available: true, rate: 1500, ratePkr: 0, adultRate: 0, childRate: 0,
  infantRate: 0, currency: '', roomType: '', mealPlan: '', notes: '',
  validity: '', attachmentUrl: '', archivedUrl: '', status: 'pending',
  ticket: {}, extractStatus: '', extractNote: '', reviewNote: '',
  reviewedBy: '', reviewedAt: null, respondedAt: AT, syncedAt: AT, ...over,
});

await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  const salesPerms = {
    'quotations.view': true, 'quotations.manage': true, 'crm.view': true,
    'crm.edit': true, 'invoices.view': true, 'invoices.create': true,
    'bookings.view': true, 'notifications.view': true };
  await setDoc(doc(db, `staff/${SALES}`), staff(SALES, 'sales', salesPerms,
    { name: 'Sales Person' }));
  await setDoc(doc(db, `staff/${ACCOUNTS}`), staff(ACCOUNTS, 'accounts', {
    'accounts.view': true, 'accounts.post': true, 'accounts.reports': true,
    'accounts.costing': true, 'invoices.view': true, 'invoices.edit': true,
    'crm.view': true, 'quotations.view': true, 'notifications.view': true }));
  await setDoc(doc(db, `staff/${HOTELS}`), staff(HOTELS, 'hotels', {
    'procurement.view': true, 'procurement.manage': true,
    'procurement.vendors': true, 'bookings.view': true,
    'quotations.view': true }, { name: 'Hotels Desk' }));
  await setDoc(doc(db, `staff/${TRANSPORT}`), staff(TRANSPORT, 'transport', {
    'procurement.view': true, 'procurement.manage': true }));
  await setDoc(doc(db, `staff/${VIEWER}`), staff(VIEWER, 'hotels', {
    'procurement.view': true }));
  // A staff record whose department says Super Admin: the console's menu
  // calls this login a super admin, the rules do not — only the owner
  // addresses are isSuperAdmin().
  await setDoc(doc(db, `staff/${SUPERDEPT}`), {
    email: SUPERDEPT, name: 'Super Dept', department: 'super', enabled: true,
    role: 'staff' });
  await setDoc(doc(db, `staff/${SYSADMIN}`), staff(SYSADMIN, 'sales', {},
    { role: 'systemAdmin', permsConfigured: false }));
  await setDoc(doc(db, `staff/${EMPTYMAP}`), staff(EMPTYMAP, 'hotels', {}));
  await setDoc(doc(db, `staff/${DISABLED}`), staff(DISABLED, 'sales',
    salesPerms, { enabled: false }));
  await setDoc(doc(db, `staff/${UNVERIFIED}`), staff(UNVERIFIED, 'sales',
    salesPerms));

  await setDoc(doc(db, 'settings/currencyRates'), { SAR: 74, USD: 278, AED: 76 });
  await setDoc(doc(db, 'vendors/v1'), vendorMap('Makkah Rooms'));
  // A supplier still only in the pre-rename collection.
  await setDoc(doc(db, 'hotelVendors/hv1'), vendorMap('Old Ledger Hotel'));
  await setDoc(doc(db, 'hotelQuotes/q1'), quoteMap());
  await setDoc(doc(db, 'hotelQuotes/q2'),
    quoteMap({ vendorId: 'v2', vendorName: 'Taiba Stay', currency: 'SAR' }));
  await setDoc(doc(db, 'hotelRequests/r1'), {
    number: REQ, email: 'pilgrim@example.test', status: 'quotationsReceived',
    city: 'Makkah', hotelName: '', timeline: [] });
  await setDoc(doc(db, 'hotelRequests/r1/private/costing'), { costPkr: 0 });
  await setDoc(doc(db, `hotelRequestStatus/${REQ}`), {
    status: 'quotationsReceived', hotel: 'Makkah', city: 'Makkah',
    updatedAt: AT });
  await setDoc(doc(db, 'quotations/MF-QTN-1'), {
    number: 'MF-QTN-1', preparedBy: 'Sales Person',
    quotation: { pricing: { roe: 77 } } });
});

const ctx = (email, verified = true) =>
  env.authenticatedContext(email, { email, email_verified: verified })
    .firestore();
const anon = env.unauthenticatedContext().firestore();
const read = async (path) => {
  let data;
  await env.withSecurityRulesDisabled(async (c) => {
    const s = await getDoc(doc(c.firestore(), path));
    data = s.exists() ? s.data() : undefined;
  });
  return data;
};

/** The fixture's documents as the owner's session writes them. */
const asOwner = (v) =>
  JSON.parse(JSON.stringify(v).replaceAll('owner@example.test', OWNER));

/**
 * One rate save, exactly as saveRateEdit makes it: one transaction that
 * reads both documents, replaces the table and appends the entry.
 */
const saveRates = (db, save) => {
  const table = asOwner(save.table);
  const entry = asOwner(save.entry);
  return runTransaction(db, async (tx) => {
    const tableRef = doc(db, 'settings/fxRates');
    const logRef = doc(db, 'settings/fxRatesLog');
    await tx.get(tableRef);
    await tx.get(logRef);
    tx.set(tableRef, table);
    tx.set(logRef, {
      schema: 1, count: save.count, updatedAt: entry.at,
      entries: arrayUnion(entry),
    }, { merge: true });
  });
};
const [FIRST_SAVE, CHANGE_SAVE] = FIX.saves;

console.log('\n── W1 + W2: the rate table and its history, one transaction ──');
await check('the owner address is in kSuperAdminEmails AND isSuperAdmin()',
  async () => expect(OWNER, 'no address common to the console and the rules'));
await check('owner: the first save (table + first history entry)',
  async () => {
    await assertSucceeds(saveRates(ctx(OWNER), FIRST_SAVE));
    const table = await read('settings/fxRates');
    const log = await read('settings/fxRatesLog');
    expect(table.version === 1 && table.firstRatesAt === FIRST_SAVE.now,
      'the table is not the first save');
    expect(table.agency.SAR === 76.5 && table.market.USD === 280.95,
      'the rates were not stored as typed');
    expect(log.count === 1 && log.entries.length === 1
      && log.entries[0].id === 'r0001' && log.entries[0].kind === 'first',
    'the history does not hold the first entry');
  });
await check('owner: a change appends to the history, oldest first',
  async () => {
    await assertSucceeds(saveRates(ctx(OWNER), CHANGE_SAVE));
    const table = await read('settings/fxRates');
    const log = await read('settings/fxRatesLog');
    expect(table.version === 2 && table.market.SAR === 75.1
      && table.firstRatesAt === FIRST_SAVE.now, 'the table is not the change');
    expect(log.count === 2 && log.schema === 1
      && log.entries.map((e) => e.id).join() === 'r0001,r0002',
    `history ids ${log.entries.map((e) => e.id).join()}`);
  });
for (const [who, email] of [['a "super" department record', SUPERDEPT],
  ['Accounts', ACCOUNTS], ['Sales', SALES], ['the Hotels desk', HOTELS],
  ['a System Admin', SYSADMIN]]) {
  await check(`${who} cannot save rates`,
    () => assertFails(saveRates(ctx(email), CHANGE_SAVE)));
}
await check('after the refusals the table and history are the owner\'s two saves',
  async () => {
    const table = await read('settings/fxRates');
    const log = await read('settings/fxRatesLog');
    expect(table.version === 2 && log.entries.length === 2,
      `version ${table.version}, ${log.entries.length} entries`);
  });

console.log('\n── Reads of both documents ──');
for (const [who, email] of [['owner', OWNER], ['Sales', SALES],
  ['Accounts', ACCOUNTS], ['the Hotels desk', HOTELS],
  ['the Transport desk', TRANSPORT], ['a view-only desk login', VIEWER],
  ['a "super" department record', SUPERDEPT], ['a System Admin', SYSADMIN],
  ['an account with an empty permission map', EMPTYMAP]]) {
  await check(`${who} reads the table and its history`, async () => {
    await assertSucceeds(getDoc(doc(ctx(email), 'settings/fxRates')));
    await assertSucceeds(getDoc(doc(ctx(email), 'settings/fxRatesLog')));
  });
}
for (const [who, db] of [['the internet', anon],
  ['a signed-in customer', ctx(CUSTOMER)],
  ['a disabled staff account', ctx(DISABLED)],
  ['a staff address with an unverified token', ctx(UNVERIFIED, false)]]) {
  await check(`${who} cannot read the table or its history`, async () => {
    await assertFails(getDoc(doc(db, 'settings/fxRates')));
    await assertFails(getDoc(doc(db, 'settings/fxRatesLog')));
  });
}

console.log('\n── W3: the activity line of each changed number ──');
await check('owner: AdminRepo.logChange\'s line (action rates)',
  () => assertSucceeds(setDoc(doc(collection(ctx(OWNER), 'activity')), {
    byEmail: OWNER, dept: 'super', action: 'rates',
    summary: 'SAR market rate 74.92 › 75.10',
    field: 'settings/fxRates.market.SAR', previousValue: '74.92',
    newValue: '75.10', at: CHANGE_SAVE.now })));
await check('owner: the cushion\'s line, a save that changes only the cushion (design 10.2)',
  () => assertSucceeds(setDoc(doc(collection(ctx(OWNER), 'activity')), {
    byEmail: OWNER, dept: 'super', action: 'rates',
    summary: 'SAR cushion 1.50 › 2.00',
    field: 'settings/fxRates.cushion.SAR', previousValue: '1.50',
    newValue: '2.00', at: CHANGE_SAVE.now })));
await check('a signed-in customer cannot add one',
  () => assertFails(setDoc(doc(collection(ctx(CUSTOMER), 'activity')), {
    byEmail: CUSTOMER, dept: '', action: 'rates', summary: 'x', at: AT })));

console.log('\n── W4: the weekly bell item, in-app only ──');
const NOTE = `notifications/${FIX.reminder.id}`;
const REMINDER = FIX.reminder.data;
await check('Sales creates it (fixed id, merge-set, no readBy key)',
  () => assertSucceeds(setDoc(doc(ctx(SALES), NOTE), REMINDER, { merge: true })));
await check('owner reads it',
  () => assertSucceeds(getDoc(doc(ctx(OWNER), NOTE))));
await check('owner marks it read (readBy only)',
  () => assertSucceeds(updateDoc(doc(ctx(OWNER), NOTE),
    { readBy: arrayUnion(OWNER) })));
await check('the Hotels desk merges the identical item: allowed, the read mark stays',
  async () => {
    await assertSucceeds(setDoc(doc(ctx(HOTELS), NOTE), REMINDER,
      { merge: true }));
    const n = await read(NOTE);
    expect(Array.isArray(n.readBy) && n.readBy.length === 1
      && n.readBy[0] === OWNER, 'the read mark was lost');
    expect(n.body === REMINDER.body && n.at === REMINDER.at,
      'the item changed');
  });
await check('a different body under the same id is refused',
  () => assertFails(setDoc(doc(ctx(ACCOUNTS), NOTE),
    { ...REMINDER, body: `${REMINDER.body} ` }, { merge: true })));
await check('Sales cannot read it (it is addressed to the owner\'s department)',
  () => assertFails(getDoc(doc(ctx(SALES), NOTE))));
await check('a "super" department record and a System Admin read it',
  async () => {
    await assertSucceeds(getDoc(doc(ctx(SUPERDEPT), NOTE)));
    await assertSucceeds(getDoc(doc(ctx(SYSADMIN), NOTE)));
  });

console.log('\n── W5: the supplier\'s usual currency ──');
await check('the Hotels desk saves the vendor dialog with usualCurrency (set-merge, as saveDoc writes)',
  () => assertSucceeds(setDoc(doc(ctx(HOTELS), 'vendors/v1'),
    { ...vendorMap('Makkah Rooms'), usualCurrency: 'SAR' }, { merge: true })));
await check('the Hotels desk remembers a pick as the usual currency (update)',
  () => assertSucceeds(updateDoc(doc(ctx(HOTELS), 'vendors/v1'),
    { usualCurrency: 'AED' })));
await check('owner sets it',
  () => assertSucceeds(updateDoc(doc(ctx(OWNER), 'vendors/v1'),
    { usualCurrency: 'SAR' })));
await check('the Transport desk (procurement.manage, no vendors) is refused',
  async () => {
    await assertFails(updateDoc(doc(ctx(TRANSPORT), 'vendors/v1'),
      { usualCurrency: 'PKR' }));
    await assertFails(setDoc(doc(ctx(TRANSPORT), 'vendors/v1'),
      { usualCurrency: 'PKR' }, { merge: true }));
  });
await check('Sales is refused',
  () => assertFails(updateDoc(doc(ctx(SALES), 'vendors/v1'),
    { usualCurrency: 'SAR' })));
await check('a supplier only in hotelVendors: the update fails and leaves no stub in vendors',
  async () => {
    let code = '';
    try {
      await updateDoc(doc(ctx(HOTELS), 'vendors/hv1'), { usualCurrency: 'SAR' });
    } catch (e) {
      code = e.code || '';
    }
    expect(code === 'not-found', `expected not-found, got "${code}"`);
    expect((await read('vendors/hv1')) === undefined, 'a stub was created');
  });
await check(`an account with an empty permission map sets it: ${HAS_DEPT_DEFAULTS
  ? 'allowed (department defaults)' : 'refused (no department defaults)'}`,
  () => allowedIf(HAS_DEPT_DEFAULTS, updateDoc(doc(ctx(EMPTYMAP), 'vendors/v1'),
    { usualCurrency: 'SAR' })));

console.log('\n── W6, W7: the currency of a quote whose cell was empty ──');
const PICK = { currencyPick: 'SAR', currencyPickByName: 'Hotels Desk',
  currencyPickAt: AT };
await check('the Hotels desk records its pick (update)',
  () => assertSucceeds(updateDoc(doc(ctx(HOTELS), 'hotelQuotes/q1'), PICK)));
await check('the Transport desk (procurement.manage) may too',
  () => assertSucceeds(updateDoc(doc(ctx(TRANSPORT), 'hotelQuotes/q1'),
    { ...PICK, currencyPick: 'AED' })));
await check('a view-only desk login is refused',
  () => assertFails(updateDoc(doc(ctx(VIEWER), 'hotelQuotes/q1'), PICK)));
await check('Sales is refused',
  () => assertFails(updateDoc(doc(ctx(SALES), 'hotelQuotes/q1'), PICK)));
await check('the desk\'s sheet sync reads the stored quote, then merges a blank currency',
  async () => {
    const db = ctx(HOTELS);
    await assertSucceeds(getDoc(doc(db, 'hotelQuotes/q1')));
    await assertSucceeds(setDoc(doc(db, 'hotelQuotes/q1'),
      quoteMap({ currency: '' }), { merge: true }));
    const { currency, ...withoutCurrency } = quoteMap();
    expect(currency === '', 'the fixture quote changed');
    await assertSucceeds(setDoc(doc(db, 'hotelQuotes/q1'), withoutCurrency,
      { merge: true }));
    const q = await read('hotelQuotes/q1');
    expect(q.currencyPick === 'AED', 'the sync wiped the desk\'s pick');
  });
await check('the sync\'s read: a view-only desk login may, Sales may not',
  async () => {
    await assertSucceeds(getDoc(doc(ctx(VIEWER), 'hotelQuotes/q1')));
    await assertFails(getDoc(doc(ctx(SALES), 'hotelQuotes/q1')));
  });

console.log('\n── W8: the approval chain, with step-1 figures ──');
await check('the Hotels desk approves one quote and rejects the other (one batch)',
  async () => {
    const db = ctx(HOTELS);
    const batch = writeBatch(db);
    batch.update(doc(db, 'hotelQuotes/q1'), { status: 'approved' });
    batch.update(doc(db, 'hotelQuotes/q2'), { status: 'rejected' });
    await assertSucceeds(batch.commit());
  });
await check('the vendor tally (acceptedCount only) passes for procurement.manage alone',
  () => assertSucceeds(setDoc(doc(ctx(TRANSPORT), 'vendors/v1'),
    { acceptedCount: increment(1) }, { merge: true })));
await check('the request moves on and its public mirror takes the selling price',
  async () => {
    const db = ctx(HOTELS);
    await assertSucceeds(updateDoc(doc(db, 'hotelRequests/r1'), {
      status: 'rateSelected', selectedQuoteId: 'q1',
      timeline: arrayUnion({ status: 'rateSelected', at: AT,
        note: 'Makkah Rooms approved — cost Rs 112,380, selling Rs 126,225' }),
    }));
    await assertSucceeds(setDoc(doc(db, `hotelRequestStatus/${REQ}`), {
      status: 'rateSelected', hotel: 'Makkah', city: 'Makkah',
      tentativeRatePkr: 126225, updatedAt: AT }, { merge: true }));
  });
await check('the private costing with its new keys (cushion, currency, rates)',
  () => assertSucceeds(setDoc(doc(ctx(HOTELS),
    'hotelRequests/r1/private/costing'), {
    costPkr: 112380, marginPkr: 13845, marginSource: 'house default', at: AT,
    cushionPkr: 2370, currency: 'SAR', amountFx: 1500, fxTable: 'fxRates',
    fxMarket: 74.92, fxRoe: 76.5 }, { merge: true })));
await check('a view-only desk login cannot write the costing',
  () => assertFails(setDoc(doc(ctx(VIEWER), 'hotelRequests/r1/private/costing'),
    { cushionPkr: 0 }, { merge: true })));
await check('the selling price on the request',
  () => assertSucceeds(updateDoc(doc(ctx(HOTELS), 'hotelRequests/r1'),
    { sellingPkr: 126225 })));
const bill = (createdBy) => ({
  voucher: 'bill', date: AT, debitAccountId: 'cos_hotels',
  creditAccountId: 'ap', amountPkr: 112380, partyId: 'party_v1',
  dept: 'hotels',
  description: `AUTO · Makkah Rooms — ${REQ} (Makkah) — SAR 1,500 × 74.92 `
    + 'market rate',
  refNo: REQ, createdBy, createdAt: AT, voided: false, approved: true,
  reconciled: false, attachmentData: null, attachmentName: '' });
const billQuery = (db) => getDocs(query(collection(db, 'finTxns'),
  where('refNo', '==', REQ), where('voucher', '==', 'bill'), limit(1)));
await check('the bill is refused for a desk login that is not Accounts, as today',
  async () => {
    const db = ctx(HOTELS);
    await assertFails(billQuery(db));
    await assertFails(setDoc(doc(db, 'finTxns/auto_bill_r1'), bill(HOTELS)));
  });
await check('an owner login posts the bill (market cost, step-1 description)',
  async () => {
    const db = ctx(OWNER);
    await assertSucceeds(billQuery(db));
    await assertSucceeds(setDoc(doc(db, 'finTxns/auto_bill_r1'), bill(OWNER)));
  });

console.log('\n── The desk\'s old table, kept read only ──');
await check('staff read settings/currencyRates',
  async () => {
    await assertSucceeds(getDoc(doc(ctx(HOTELS), 'settings/currencyRates')));
    await assertSucceeds(getDoc(doc(ctx(SALES), 'settings/currencyRates')));
  });
await check('the internet cannot',
  () => assertFails(getDoc(doc(anon, 'settings/currencyRates'))));
await check('no login but an owner can write it',
  async () => {
    for (const email of [HOTELS, ACCOUNTS, SUPERDEPT, SYSADMIN]) {
      await assertFails(setDoc(doc(ctx(email), 'settings/currencyRates'),
        { SAR: 75 }, { merge: true }));
    }
  });

console.log('\n── Quotations: written by the server only ──');
await check('Sales cannot create a quotation document',
  () => assertFails(setDoc(doc(ctx(SALES), 'quotations/MF-QTN-2'),
    { number: 'MF-QTN-2', preparedBy: 'Sales Person' })));
await check('Sales cannot update one, not even its ROE or a below-agency OK',
  () => assertFails(updateDoc(doc(ctx(SALES), 'quotations/MF-QTN-1'), {
    'quotation.pricing.roe': 76.5,
    'quotation.pricing.belowAgencyOk': { byName: 'CEO', at: AT,
      roes: { SAR: 76 } } })));
await check('the owner cannot update one either',
  () => assertFails(updateDoc(doc(ctx(OWNER), 'quotations/MF-QTN-1'),
    { 'quotation.pricing.roe': 76.5 })));
await check(`Sales opens its own quotation by number (reopen, Duplicate): ${
  HAS_QUOTATIONS_BLOCK ? 'allowed (quotations block)' : 'refused (no quotations block)'}`,
  () => allowedIf(HAS_QUOTATIONS_BLOCK,
    getDoc(doc(ctx(SALES), 'quotations/MF-QTN-1'))));

await env.clearFirestore();
await env.cleanup();
console.log(`\nfxwrites: ${pass} passed, ${fail} failed`);
if (fail > 0) process.exit(1);
