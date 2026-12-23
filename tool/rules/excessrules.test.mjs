/**
 * Every Firestore read and write of Excess Amount and of what changes an
 * invoice's Paid, against the rules (Release 2; no rule is changed).
 *
 * The console writes each in one transaction: "Apply" and "Take off"
 * change the voucher and the invoice together; a payment, its correction
 * and a cancellation write the ledger, the receipt and the invoice
 * together. A login that may do one half and not the other must be refused
 * as a whole: half of it would leave an invoice that shows money no voucher
 * gives it, or the other way round. The writes here are the ones
 * lib/features/admin/admin_providers.dart makes (allocateExcessAmount,
 * _takeOff, _planPayment, _heldUnder, _postPayment, _numberOfPayment,
 * unpaidInvoicesOf, unpaidInvoicesStandingOn, _standsOn, _postOnAccount,
 * _voidWithItsPaper, editReceipt, _cancelInvoiceDoc, _deleteReceipt,
 * _writeOver, _postAdvance).
 *
 *   firebase emulators:exec --only firestore --project mavensfly-rules-test \
 *     "node tool/rules/excessrules.test.mjs"
 */
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import {
  collection, doc, getDoc, getDocs, query, runTransaction, setDoc,
  setLogLevel, updateDoc, where, writeBatch,
} from 'firebase/firestore';
import { projectFor } from './fresh.mjs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const RULES = readFileSync(`${ROOT}/firestore.rules`, 'utf8');
const [HOST, PORT] = (process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080')
  .split(':');
setLogLevel('silent');

let pass = 0; let fail = 0;
const check = async (name, fn) => {
  try {
    await fn();
    console.log(`  ok    ${name}`);
    pass++;
  } catch (e) {
    const said = String(e).split('\n')[0]
      .replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+/g, '<address>');
    console.log(`  FAIL  ${name}\n        ${said}`);
    fail++;
  }
};

const env = await initializeTestEnvironment({
  projectId: projectFor(import.meta.url),
  firestore: { rules: RULES, host: HOST, port: Number(PORT) },
});

const ACCOUNTS = 'accounts.manager@example.test';
const POSTER = 'accounts.poster@example.test';
const DESK = 'sales.withdesk@example.test';
const NOEDIT = 'accounts.noedit@example.test';
const NOMAKE = 'accounts.nomake@example.test';
const SALES = 'sales.person@example.test';
// The owner's login is the one the rules name. It is never printed.
const CEO = (/function isSuperAdmin\(\)[\s\S]*?\[([\s\S]*?)\]/.exec(RULES)
  ?.[1].match(/'([^']+)'/) || [])[1] || '';

const INV = 'MF-INV-261219-0001';
const RCP = 'MF-RCP-261219-0001';
const REF = 'MF-VCH-261220-000077';

const staff = (email, department, perms) => ({
  email, name: email.split('@')[0], department, enabled: true, role: 'staff',
  permsConfigured: true,
  perms: Object.fromEntries(perms.map((p) => [p, true])),
});

/** The books of the audit's sequence, with Rs 150,000 applied. */
const voucher = (extra = {}) => ({
  voucher: 'receipt', date: '2026-12-20T00:00:00.000Z',
  debitAccountId: 'bank', creditAccountId: 'ar_agents', amountPkr: 150000,
  partyId: 'AG1', description: 'Gill Travel deposit', refNo: REF,
  createdBy: ACCOUNTS, voided: false, approved: true,
  invoiceAllocations: [{ invoiceNumber: INV, amountPkr: 150000 }], ...extra,
});
const invoice = (extra = {}) => ({
  number: INV, kind: 'invoice', partyType: 'b2b', customerName: 'Gill Travel',
  agentId: 'AG1', phone: '0300-7777777', dept: 'umrah', status: 'partial',
  items: [{ title: 'Umrah package x 2', unitPkr: 300000 }], paidPkr: 250000,
  createdBy: 'umrah.desk@example.test', ...extra,
});
const seed = async ({ books, ...docs } = {}) => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    const all = {
      [`staff/${ACCOUNTS}`]: staff(ACCOUNTS, 'accounts',
        ['invoices.view', 'invoices.create', 'invoices.edit']),
      [`staff/${POSTER}`]: staff(POSTER, 'accounts',
        ['invoices.view', 'invoices.create', 'invoices.edit']),
      // A finance user who may post, and neither approve nor void.
      [`financeUsers/${POSTER}`]: { enabled: true, perms: { post: true } },
      [`staff/${DESK}`]: staff(DESK, 'sales',
        ['accounts.desk', 'invoices.view', 'invoices.create',
          'invoices.edit']),
      [`staff/${NOEDIT}`]: staff(NOEDIT, 'accounts',
        ['invoices.view', 'invoices.create']),
      [`staff/${NOMAKE}`]: staff(NOMAKE, 'accounts',
        ['invoices.view', 'invoices.edit']),
      [`staff/${SALES}`]: staff(SALES, 'sales',
        ['invoices.view', 'invoices.create', 'invoices.edit']),
      'parties/AG1': { name: 'Gill Travel', type: 'agent' },
      'finTxns/onacc1': voucher(),
      'finTxns/rcp1': voucher({
        refNo: `${RCP}-P100000`, amountPkr: 100000, invoiceId: 'inv1',
        dept: 'umrah', invoiceAllocations: [],
      }),
      'invoices/inv1': invoice(),
      [`invoices/${RCP}-P100000`]: {
        number: `${RCP}-P100000`, kind: 'receipt', dept: 'umrah',
        relatedNumber: INV, paidPkr: 100000, createdBy: ACCOUNTS,
      },
      ...(books ? { 'settings/books': books } : {}),
      ...docs,
    };
    for (const [path, data] of Object.entries(all)) {
      await setDoc(doc(db, path), data);
    }
  });
};
const db = (email) => env.authenticatedContext(email.split('@')[0],
  { email, email_verified: true }).firestore();
/** The document as it stands, read past the rules. */
const now = async (path) => {
  let data;
  await env.withSecurityRulesDisabled(async (c) => {
    data = (await getDoc(doc(c.firestore(), path))).data();
  });
  return data;
};
const same = (a, b, what) => {
  if (JSON.stringify(a) !== JSON.stringify(b)) {
    throw new Error(`${what}: ${JSON.stringify(a)} is not ${JSON.stringify(b)}`);
  }
};

const takeOff = (d) => runTransaction(d, async (tx) => {
  const v = doc(d, 'finTxns/onacc1'); const i = doc(d, 'invoices/inv1');
  await tx.get(v); await tx.get(i);
  tx.update(v, { invoiceAllocations: [] });
  tx.update(i, { paidPkr: 100000, status: 'partial' });
});
const apply = (d) => runTransaction(d, async (tx) => {
  const v = doc(d, 'finTxns/onacc1'); const i = doc(d, 'invoices/inv1');
  await tx.get(v); await tx.get(i);
  tx.update(v, { invoiceAllocations: [{ invoiceNumber: INV, amountPkr: 50000 }] });
  tx.update(i, { paidPkr: 150000, status: 'partial' });
});
/** An entry of the invoice itself, as autoPost writes it. */
const own = (email, extra) => voucher({
  invoiceId: 'inv1', dept: 'umrah', invoiceAllocations: [], createdBy: email,
  description: `AUTO · ${INV}`, ...extra,
});
/** A payment: its entry under a number nobody has, the receipt and Paid. */
const NUMBER = `${RCP}-P300000`;
const receive = (d, email, extra = {}) => runTransaction(d, async (tx) => {
  const e = doc(d, `finTxns/receipt_${NUMBER}`);
  const r = doc(d, `invoices/${NUMBER}`); const i = doc(d, 'invoices/inv1');
  if ((await tx.get(e)).exists()) throw new Error('it is there already');
  await tx.get(r); await tx.get(i);
  tx.set(e, own(email, { refNo: NUMBER, amountPkr: 50000, ...extra }));
  tx.set(r, {
    number: NUMBER, kind: 'receipt', dept: 'umrah', relatedNumber: INV,
    paidPkr: 50000, createdBy: email, receiptGroup: 'MF-CRV-1',
  }, { merge: true });
  tx.update(i, {
    paidPkr: 300000, status: 'paid', paidAt: '2026-12-21T00:00:00.000Z',
    paymentMethod: 'Bank Transfer',
  });
});
/** Money on account: its entry, its receipt and, when nobody has it yet, the
 * account, under a number nobody has. No invoice is touched. */
const CRV = 'MF-CRV-261222-101500';
const keep = (d, email, { entry = {}, party = 'AG1', opens } = {}) =>
  runTransaction(d, async (tx) => {
    const e = doc(d, `finTxns/receipt_${CRV}`);
    const r = doc(d, `invoices/${CRV}`); const p = doc(d, `parties/${party}`);
    if ((await tx.get(e)).exists()) throw new Error('it is there already');
    await tx.get(r); await tx.get(p);
    tx.set(e, voucher({
      refNo: CRV, partyId: party, amountPkr: 80000, dept: null,
      creditAccountId: 'ar_agents', invoiceAllocations: [], onAccount: true,
      createdBy: email, description: 'AUTO · Payment on account — Gill Travel '
        + `via Bank Transfer · Receipt ${CRV} · Ref: HBL-9`, ...entry,
    }));
    if (opens) tx.set(p, opens);
    tx.set(r, {
      number: CRV, kind: 'receipt', onAccount: true, partyType: 'b2b',
      agentId: party, customerName: 'Gill Travel', dept: 'accounts',
      items: [{ title: 'Payment on account (advance)', unitPkr: 80000 }],
      paidPkr: 80000, status: 'paid', receiptGroup: CRV, createdBy: email,
    });
  });
/** The receipt of Rs 100,000 corrected to Rs 80,000. */
const correct = (d) => runTransaction(d, async (tx) => {
  const e = doc(d, 'finTxns/rcp1'); const i = doc(d, 'invoices/inv1');
  await tx.get(e); await tx.get(i);
  tx.update(e, { amountPkr: 80000, description: `AUTO · Payment ${INV}` });
  tx.update(doc(d, `invoices/${RCP}-P100000`), { paidPkr: 80000, notes: '' });
  tx.update(i, { paidPkr: 230000, status: 'partial', paymentMethod: 'Cash' });
});
/** The invoice cancelled with a refund: its own vouchers are voided. */
const OWN = ['sale1', 'tax1', 'adv1', 'cost1', 'cogs1'];
const cancel = (d, email, extra = {}) => runTransaction(d, async (tx) => {
  const e = doc(d, `finTxns/payment_${INV}-REFUND`);
  const i = doc(d, 'invoices/inv1');
  await tx.get(e); await tx.get(i);
  tx.set(e, own(email, {
    voucher: 'payment', refNo: `${INV}-REFUND`, amountPkr: 250000,
    debitAccountId: 'ar', creditAccountId: 'bank', ...extra,
  }));
  for (const id of OWN) tx.update(doc(d, `finTxns/${id}`), { voided: true });
  tx.update(i, { status: 'cancelled' });
});
/** The invoice saved again: read, checked and written over. */
const save = (d, change) => runTransaction(d, async (tx) => {
  const i = doc(d, 'invoices/inv1');
  const as = (await tx.get(i)).data();
  tx.set(i, { ...as, ...change });
});
/** Its advance entry, written while Paid is what it was worked out from. */
const advance = (d, email, change) => runTransaction(d, async (tx) => {
  const e = doc(d, 'finTxns/adv1');
  await tx.get(e); await tx.get(doc(d, 'invoices/inv1'));
  tx.update(e, change);
});

console.log('\nexcessrules — Take off and Apply');
for (const [who, email] of [
  ['Accounts', ACCOUNTS],
  ['a finance user who may post, not approve or void', POSTER],
  ['a Sales login the CEO gave the accounts desk', DESK],
]) {
  await check(`${who}: money is taken off, and applied`, async () => {
    await seed();
    await assertSucceeds(takeOff(db(email)));
    same((await now('finTxns/onacc1')).invoiceAllocations, [], 'the voucher');
    same((await now('invoices/inv1')).paidPkr, 100000, 'Paid');
    await assertSucceeds(apply(db(email)));
    same((await now('invoices/inv1')).paidPkr, 150000, 'Paid');
  });
}
const untouched = async () => {
  same((await now('finTxns/onacc1')).invoiceAllocations.length, 1,
    'the voucher');
  same((await now('invoices/inv1')).paidPkr, 250000, 'Paid');
};
await check('Accounts without "edit invoices": refused as a whole', async () => {
  await seed();
  await assertFails(takeOff(db(NOEDIT)));
  await untouched();
  await assertFails(apply(db(NOEDIT)));
  await untouched();
});
await check('Sales, who may edit the invoice: refused as a whole', async () => {
  await seed();
  await assertFails(takeOff(db(SALES)));
  await untouched();
});
await check('a voucher of a closed month: refused as a whole', async () => {
  await seed({ books: { closedUntilIso: '2026-12-31T19:00:00.000Z' } });
  await assertFails(takeOff(db(ACCOUNTS)));
  await untouched();
});
await check('a voucher of a month that is still open: passes', async () => {
  await seed({ books: { closedUntilIso: '2026-11-30T19:00:00.000Z' } });
  await assertSucceeds(takeOff(db(ACCOUNTS)));
});
await check('a voucher voided before this release: its money comes off, by '
  + 'one who may not void', async () => {
  await seed({ 'finTxns/onacc1': voucher({ voided: true }) });
  await assertSucceeds(takeOff(db(POSTER)));
  same((await now('finTxns/onacc1')).voided, true, 'still void');
});

console.log('\nexcessrules — what is read before');
for (const [who, email] of [['Accounts', ACCOUNTS], ['the accounts desk', DESK],
  ['Accounts without "edit invoices"', NOEDIT]]) {
  await check(`${who}: the receipts of an invoice, its advance and the `
    + 'vouchers of its account', async () => {
    await seed();
    const d = db(email);
    const t = collection(d, 'finTxns');
    const receipts = await assertSucceeds(getDocs(query(t,
      where('refNo', '>=', RCP), where('refNo', '<', `${RCP}\uf8ff`))));
    same(receipts.size, 1, 'entries');
    const papers = await assertSucceeds(getDocs(query(collection(d, 'invoices'),
      where('number', '>=', RCP), where('number', '<', `${RCP}\uf8ff`))));
    same(papers.size, 1, 'receipt documents');
    await assertSucceeds(getDocs(query(t, where('refNo', '==', `${INV}-ADV`),
      where('voucher', '==', 'receipt'))));
    await assertSucceeds(getDocs(query(t, where('partyId', '==', 'AG1'))));
    await assertSucceeds(getDocs(query(collection(d, 'invoices'),
      where('number', '==', INV))));
    // What is posted under a combined receipt already.
    const group = await assertSucceeds(getDocs(query(collection(d, 'invoices'),
      where('receiptGroup', '==', 'MF-CRV-1'))));
    same(group.size, 0, 'receipts of the group');
    await assertSucceeds(getDocs(query(t, where('refNo', '==', `${RCP}-P100000`),
      where('voucher', '==', 'receipt'))));
    await assertSucceeds(getDocs(query(collection(d, 'parties'),
      where('nameKey', '==', 'gill travel'))));
  });
}

console.log('\nexcessrules — receiving a payment: the entry, the receipt and '
  + 'Paid in one step');
const paid = async () => (await now('invoices/inv1')).paidPkr;
for (const [who, email, extra] of [
  ['Accounts', ACCOUNTS, {}],
  ['a finance user who may not approve', POSTER, { approved: false }],
  ['the accounts desk', DESK, {}],
]) {
  await check(`${who}: all three`, async () => {
    await seed();
    await assertSucceeds(receive(db(email), email, extra));
    same((await now(`finTxns/receipt_${NUMBER}`)).amountPkr, 50000,
      'the entry');
    same((await now(`invoices/${NUMBER}`)).paidPkr, 50000, 'the receipt');
    same(await paid(), 300000, 'Paid');
  });
}
for (const [who, email] of [
  ['Accounts without "edit invoices"', NOEDIT], ['Sales', SALES],
]) {
  await check(`${who}: refused as a whole, no money in the ledger without `
    + 'Paid', async () => {
    await seed();
    await assertFails(receive(db(email), email));
    same(await now(`finTxns/receipt_${NUMBER}`), undefined, 'the entry');
    same(await now(`invoices/${NUMBER}`), undefined, 'the receipt');
    same(await paid(), 250000, 'Paid');
  });
}

console.log('\nexcessrules — money on account: the entry, its receipt and a new '
  + 'account in one step');
const kept = async () => [await now(`finTxns/receipt_${CRV}`),
  await now(`invoices/${CRV}`)];
for (const [who, email, entry] of [
  ['Accounts', ACCOUNTS, {}],
  ['a finance user who may not approve: it waits', POSTER, { approved: false }],
  ['the accounts desk', DESK, {}],
  ['Accounts without "edit invoices"', NOEDIT, {}],
  ['riyals at their rate', ACCOUNTS,
    { currency: 'SAR', fxRate: 76, amountFx: 1052.63, amountPkr: 80000 }],
]) {
  await check(`${who}: both`, async () => {
    await seed();
    await assertSucceeds(keep(db(email), email, { entry }));
    const [e, r] = await kept();
    same([e.amountPkr, e.onAccount, e.approved],
      [80000, true, entry.approved ?? true], 'the entry');
    same([r.paidPkr, r.onAccount], [80000, true], 'the receipt');
    same((await now('invoices/inv1')).paidPkr, 250000, 'Paid');
  });
}
const NEW = {
  name: 'Ahmed Khan', type: 'customer', phone: '0301-5550101',
  phoneKey: '923015550101', nameKey: 'ahmed khan', email: '', openingPkr: 0,
  enabled: true,
};
await check('an account nobody has saved yet is opened with it', async () => {
  await seed();
  await assertSucceeds(keep(db(ACCOUNTS), ACCOUNTS,
    { party: 'NEW1', opens: NEW }));
  same((await now('parties/NEW1')).name, 'Ahmed Khan', 'the account');
  same((await kept()).filter(Boolean).length, 2, 'the entry and the receipt');
});
for (const [who, email, entry, books] of [
  ['Accounts without "create invoices"', NOMAKE, {}, null],
  ['Sales', SALES, {}, null],
  ['a finance user who approves his own', POSTER, { approved: true }, null],
  ['riyals that do not come to the rupees', ACCOUNTS,
    { currency: 'SAR', fxRate: 76, amountFx: 500 }, null],
  ['a day of a closed month', ACCOUNTS, {},
    { closedUntilIso: '2026-12-31T19:00:00.000Z' }],
]) {
  await check(`${who}: refused as a whole, no account and no money`,
    async () => {
      await seed(books ? { books } : {});
      await assertFails(keep(db(email), email,
        { entry, party: 'NEW1', opens: NEW }));
      same(await kept(), [undefined, undefined], 'the entry and the receipt');
      same(await now('parties/NEW1'), undefined, 'the account');
    });
}
for (const [who, email] of [['Accounts', ACCOUNTS], ['the accounts desk', DESK],
  ['Accounts without "edit invoices"', NOEDIT]]) {
  await check(`${who}: the unpaid invoices of an account, and who has the `
    + 'number of a payment', async () => {
    await seed();
    const d = db(email);
    const papers = collection(d, 'invoices');
    for (const [field, value] of [['agentId', 'AG1'],
      ['customerName', 'Gill Travel'], ['phone', '0300-7777777']]) {
      const open = await assertSucceeds(getDocs(query(papers,
        where(field, '==', value), where('status', '==', 'partial'))));
      same(open.docs.map((x) => x.id), ['inv1'], `by ${field}`);
    }
    for (const [col, field] of [['invoices', 'receiptGroup'],
      ['invoices', 'number'], ['finTxns', 'refNo']]) {
      await assertSucceeds(getDocs(query(collection(d, col),
        where(field, '>=', CRV), where(field, '<', `${CRV}\uf8ff`))));
    }
    // The account an invoice stands on, by its sale; and the invoices of an
    // account by its sales, for the ones that are spelled another way.
    const t = collection(d, 'finTxns');
    await assertSucceeds(getDocs(query(t, where('refNo', '==', INV),
      where('voucher', '==', 'sale'))));
    await assertSucceeds(getDocs(query(t, where('partyId', '==', 'AG1'),
      where('voucher', '==', 'sale'))));
    const its = await assertSucceeds(getDocs(query(papers,
      where('number', 'in', [INV, 'MF-INV-261220-0002']))));
    same(its.docs.map((x) => x.id), ['inv1'], 'by its sales');
  });
}

console.log('\nexcessrules — money on account voided, and brought back: the '
  + 'entry and its receipt in one step');
/** What Void entry writes for money on account ([_voidWithItsPaper]). */
const voidBoth = (d, voided) => {
  const b = writeBatch(d);
  b.set(doc(d, `finTxns/receipt_${CRV}`), { voided }, { merge: true });
  b.update(doc(d, `invoices/${CRV}`), { status: voided ? 'cancelled' : 'paid' });
  return b.commit();
};
/** The entry alone, for a login that may not change receipts. */
const voidEntry = (d, voided) =>
  updateDoc(doc(d, `finTxns/receipt_${CRV}`), { voided });
const stands = async () => {
  const [e, r] = await kept();
  return [e.voided, r.status];
};
const VOIDER = 'accounts.voider@example.test';
const canVoid = {
  [`staff/${VOIDER}`]: staff(VOIDER, 'accounts',
    ['invoices.view', 'invoices.create', 'invoices.edit']),
  [`financeUsers/${VOIDER}`]: {
    enabled: true, perms: { post: true, void: true },
  },
};
for (const [who, email] of [
  ['Accounts', ACCOUNTS], ['a finance user who may void', VOIDER],
  ['the accounts desk', DESK],
]) {
  await check(`${who}: both, there and back`, async () => {
    await seed(canVoid);
    await assertSucceeds(keep(db(ACCOUNTS), ACCOUNTS));
    await assertSucceeds(voidBoth(db(email), true));
    same(await stands(), [true, 'cancelled'], 'voided');
    await assertSucceeds(voidBoth(db(email), false));
    same(await stands(), [false, 'paid'], 'brought back');
  });
}
await check('Accounts without "edit invoices": both are refused as a whole, '
  + 'and the entry alone goes', async () => {
  await seed();
  await assertSucceeds(keep(db(ACCOUNTS), ACCOUNTS));
  await assertFails(voidBoth(db(NOEDIT), true));
  same(await stands(), [false, 'paid'], 'nothing');
  await assertSucceeds(voidEntry(db(NOEDIT), true));
  same(await stands(), [true, 'paid'], 'the entry');
});
for (const [who, email, books] of [
  ['a finance user who may not void', POSTER, null], ['Sales', SALES, null],
  ['an entry of a closed month', ACCOUNTS,
    { closedUntilIso: '2026-12-31T19:00:00.000Z' }],
]) {
  await check(`${who}: refused as a whole, the receipt stays good`,
    async () => {
      await seed();
      await assertSucceeds(keep(db(ACCOUNTS), ACCOUNTS));
      if (books) {
        await env.withSecurityRulesDisabled((c) =>
          setDoc(doc(c.firestore(), 'settings/books'), books));
      }
      await assertFails(voidBoth(db(email), true));
      same(await stands(), [false, 'paid'], 'nothing');
    });
}

console.log('\nexcessrules — correcting a receipt');
await check('Accounts: the entry, the receipt and Paid', async () => {
  await seed();
  await assertSucceeds(correct(db(ACCOUNTS)));
  same((await now('finTxns/rcp1')).amountPkr, 80000, 'the entry');
  same(await paid(), 230000, 'Paid');
});
for (const [who, email, books] of [
  ['Accounts without "edit invoices"', NOEDIT, null],
  ['a month that is closed', ACCOUNTS,
    { closedUntilIso: '2026-12-31T19:00:00.000Z' }],
]) {
  await check(`${who}: refused as a whole`, async () => {
    await seed(books ? { books } : {});
    await assertFails(correct(db(email)));
    same((await now('finTxns/rcp1')).amountPkr, 100000, 'the entry');
    same((await now(`invoices/${RCP}-P100000`)).paidPkr, 100000,
      'the receipt');
    same(await paid(), 250000, 'Paid');
  });
}

// Rs 100,000 that came in as riyals (at 80). The rules hold the rupees and
// the riyals of an entry against each other, so a correction of the amount
// that leaves the riyals as they were is refused; the console's writes both.
const riyals = { 'finTxns/rcp1': own(ACCOUNTS, {
  refNo: `${RCP}-P100000`, amountPkr: 100000, currency: 'SAR', fxRate: 80,
  amountFx: 1250 }) };
const correctTo = (d, change) => runTransaction(d, async (tx) => {
  const e = doc(d, 'finTxns/rcp1'); const i = doc(d, 'invoices/inv1');
  await tx.get(e); await tx.get(doc(d, `invoices/${RCP}-P100000`));
  await tx.get(doc(d, 'settings/books')); await tx.get(i);
  tx.update(e, change);
  tx.update(doc(d, `invoices/${RCP}-P100000`), { paidPkr: 80000 });
  tx.update(i, { paidPkr: 230000, status: 'partial' });
});
await check('a payment that came in riyals: corrected with its riyals, not '
  + 'without', async () => {
  await seed(riyals);
  await assertFails(correctTo(db(ACCOUNTS), { amountPkr: 80000 }));
  same(await paid(), 250000, 'Paid');
  await assertSucceeds(correctTo(db(ACCOUNTS),
    { amountPkr: 80000, currency: 'SAR', fxRate: 80, amountFx: 1000 }));
  same((await now('finTxns/rcp1')).amountFx, 1000, 'the riyals');
  same(await paid(), 230000, 'Paid');
});
/** Method and date of a receipt cleared at the invoice's rate: its entry and
 * the exchange difference beside it, [difference] being what is written
 * there. */
const settled = {
  'finTxns/rcp1': own(ACCOUNTS, { refNo: `${RCP}-F1`, amountPkr: 100000,
    currency: 'SAR', fxRate: 80, amountFx: 1250, rateSource: 'invoice' }),
  'finTxns/fxd1': own(ACCOUNTS, { refNo: `FXD-${RCP}-F1`, amountPkr: 1250,
    voucher: 'journal', creditAccountId: 'fx_gain', partyId: null }),
  'invoices/inv1': invoice({ dept: 'visas' }),
};
const moveSettled = (d, difference) => runTransaction(d, async (tx) => {
  await tx.get(doc(d, 'finTxns/rcp1')); await tx.get(doc(d, 'invoices/inv1'));
  await tx.get(doc(d, 'settings/books'));
  const at = { date: '2026-12-21T05:00:00.000Z', debitAccountId: 'cash' };
  tx.update(doc(d, 'finTxns/rcp1'), { ...at, dept: 'visas' });
  tx.update(doc(d, 'finTxns/fxd1'), { ...at, ...difference });
  tx.update(doc(d, 'invoices/inv1'), { paymentMethod: 'Cash' });
});
await check('a riyal receipt and its exchange difference move together, with '
  + 'the department the invoice has now', async () => {
  await seed(settled);
  await assertFails(moveSettled(db(ACCOUNTS), {}));
  same((await now('finTxns/rcp1')).debitAccountId, 'bank', 'the entry');
  await assertSucceeds(moveSettled(db(ACCOUNTS), { dept: 'visas' }));
  same((await now('finTxns/fxd1')).debitAccountId, 'cash', 'the difference');
});

console.log('\nexcessrules — cancelling with a refund');
/** The invoice's own vouchers: the sale, its tax, an advance, costs. */
const vouchers = Object.fromEntries(OWN.map((id, n) => [`finTxns/${id}`,
  own(ACCOUNTS, { refNo: `${INV}-${id}`, amountPkr: 10000 * (n + 1) })]));
await check('Accounts: the refund, five vouchers voided and the status',
  async () => {
    await seed(vouchers);
    await assertSucceeds(cancel(db(ACCOUNTS), ACCOUNTS));
    same((await now('invoices/inv1')).status, 'cancelled', 'the status');
    for (const id of OWN) {
      same((await now(`finTxns/${id}`)).voided, true, id);
    }
  });
for (const [who, email, extra, books] of [
  ['a finance user who may not void', POSTER, { approved: false }, null],
  ['Accounts without "edit invoices"', NOEDIT, {}, null],
  ['a month that is closed', ACCOUNTS, { date: '2027-01-04T00:00:00.000Z' },
    { closedUntilIso: '2026-12-31T19:00:00.000Z' }],
]) {
  await check(`${who}: refused as a whole, nothing is paid out`, async () => {
    await seed({ ...vouchers, ...(books ? { books } : {}) });
    await assertFails(cancel(db(email), email, extra));
    same(await now(`finTxns/payment_${INV}-REFUND`), undefined, 'the refund');
    same((await now('invoices/inv1')).status, 'partial', 'the status');
    same((await now('finTxns/sale1')).voided, false, 'the sale');
  });
}

// The sale of an invoice in riyals with tax, as the server posts it: the
// rupees without the tax, beside the riyals of all of it. The rules hold the
// two against each other on every change, so a plain void of it is refused;
// the console's writes the riyals of the sale with it.
const inRiyals = { 'finTxns/sale1': own(SALES, {
  refNo: INV, voucher: 'sale', amountPkr: 300000, currency: 'SAR', fxRate: 75,
  amountFx: 4160 }) };
const voidSale = (d, change) => runTransaction(d, async (tx) => {
  await tx.get(doc(d, 'invoices/inv1'));
  await tx.get(doc(d, 'settings/books'));
  tx.update(doc(d, 'finTxns/sale1'), change);
  tx.update(doc(d, 'invoices/inv1'), { status: 'cancelled' });
});
await check('the server\'s sale of a riyal invoice with tax: voided with the '
  + 'riyals of the sale, not without', async () => {
  await seed(inRiyals);
  await assertFails(voidSale(db(ACCOUNTS), { voided: true }));
  await assertSucceeds(voidSale(db(ACCOUNTS),
    { voided: true, amountFx: 300000 / 75 }));
  same((await now('finTxns/sale1')).voided, true, 'the sale');
});
await check('the same after the invoice went to another department: the void '
  + 'carries the department', async () => {
  await seed({ ...vouchers, 'invoices/inv1': invoice({ dept: 'visas' }) });
  await assertFails(voidSale(db(ACCOUNTS), { voided: true }));
  await assertSucceeds(voidSale(db(ACCOUNTS), { voided: true, dept: 'visas' }));
});

console.log('\nexcessrules — deleting a receipt');
/** The receipt, its entry and its amount on the invoice, in one step. */
const remove = (d) => runTransaction(d, async (tx) => {
  const paper = doc(d, `invoices/${RCP}-P100000`);
  const entry = doc(d, 'finTxns/rcp1');
  const i = doc(d, 'invoices/inv1');
  await tx.get(paper); await tx.get(entry); await tx.get(i);
  tx.delete(entry);
  tx.delete(paper);
  tx.update(i, { paidPkr: 150000, status: 'partial' });
});
await check('the CEO: all three', async () => {
  await seed();
  await assertSucceeds(remove(db(CEO)));
  same((await now('invoices/inv1')).paidPkr, 150000, 'Paid');
  same(await now('finTxns/rcp1'), undefined, 'the entry');
});
await check('Accounts: refused as a whole, Paid stays', async () => {
  await seed();
  await assertFails(remove(db(ACCOUNTS)));
  same((await now('invoices/inv1')).paidPkr, 250000, 'Paid');
  same((await now('finTxns/rcp1')).amountPkr, 100000, 'the entry');
});

console.log('\nexcessrules — saving an invoice');
await check('Accounts, and the desk that raised it: read and written in one '
  + 'step', async () => {
  await seed();
  await assertSucceeds(save(db(ACCOUNTS), { phone: '0300-7777778' }));
  await seed({ 'invoices/inv1': invoice({ dept: 'sales', createdBy: SALES }) });
  await assertSucceeds(save(db(SALES), { phone: '0300-7777778' }));
  same((await now('invoices/inv1')).phone, '0300-7777778', 'the phone');
});
await check('the advance entry is written with the invoice read beside it',
  async () => {
    await seed(vouchers);
    await assertSucceeds(advance(db(ACCOUNTS), ACCOUNTS, { amountPkr: 5000 }));
    await assertSucceeds(advance(db(POSTER), POSTER, { amountPkr: 6000 }));
    await assertFails(advance(db(POSTER), POSTER, { voided: true }));
    await assertSucceeds(advance(db(ACCOUNTS), ACCOUNTS, { voided: true }));
    same((await now('finTxns/adv1')).amountPkr, 6000, 'the entry');
  });

console.log('\nexcessrules — riyals and dollars against the rupees');
// Rs 77,777.50 received in dollars at 281.35: 276.44 dollars are 1.11
// rupees off, which the rules refuse; the four decimals the console keeps
// (lib/data/invoice_payment.dart, amountInCurrency; FinTxn.toMap) pass.
await check('a dollar payment with the rupees typed: four decimals pass, two '
  + 'are refused', async () => {
  await seed();
  const d = db(ACCOUNTS);
  const dollars = (amountFx) => own(ACCOUNTS, { refNo: `${RCP}-P77777.5`,
    amountPkr: 77777.5, currency: 'USD', fxRate: 281.35, amountFx });
  await assertFails(setDoc(doc(d, 'finTxns/usd2'), dollars(276.44)));
  await assertSucceeds(setDoc(doc(d, 'finTxns/usd4'), dollars(276.4439)));
  same((await now('finTxns/usd4')).amountFx, 276.4439, 'the dollars');
});

console.log('\nexcessrules — a closed month: the rules refuse, so the console '
  + 'says it first');
// What the console checks before it writes (recordInvoicePayment, Excess
// Amount, the CEO\'s delete): the database refuses a payment dated in a
// closed month and Apply on a voucher of one as a whole, with the words of
// a missing permission. The console names the month instead.
await check('a payment dated in a closed month, and Apply on a voucher of '
  + 'one: refused as a whole, nothing posted', async () => {
  await seed({ books: { closedUntilIso: '2026-12-31T19:00:00.000Z' } });
  await assertFails(receive(db(ACCOUNTS), ACCOUNTS));
  same(await now(`finTxns/receipt_${NUMBER}`), undefined, 'the entry');
  same(await now(`invoices/${NUMBER}`), undefined, 'the receipt');
  same(await paid(), 250000, 'Paid');
  await assertFails(apply(db(ACCOUNTS)));
  await untouched();
});

await env.cleanup();
console.log(`\nexcessrules: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
