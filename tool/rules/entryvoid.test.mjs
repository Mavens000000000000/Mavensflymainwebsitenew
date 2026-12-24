/**
 * Release 3's one write against the rules as they are (no rule changed):
 * what lib/data/ledger_entry_writer.dart sends in one transaction, sent
 * here by hand with the logins the Finance Users screen can make.
 *
 *  (a) a login with only `void` voids a 2-line journal in one transaction;
 *  (b) a poster is refused, and neither line changes;
 *  (c) a Finance Manager's correction (void the old line, create `corr_`,
 *      its `blob/main`) passes as one write;
 *  (d) the copy dated in a closed month fails as a whole;
 *  (e) a SAR copy with amountPkr = amountFx x fxRate passes; off by 10 fails;
 *  (f) Un-void by an approver passes; in a closed month it fails;
 *  (g) a 12-line, a 24-line and a 490-line journal (the most the journal
 *      screen posts), each with ONE activity write: the size guard
 *      kEntryVoidMaxLines is what this proves;
 *  (h) an in-place date + description change by the department's admin
 *      passes, and so does amountPkr (the rules do not stop it: P18);
 *  (i) a login with `void` but without `invoices.edit`: the void of a
 *      receipt with its document and the invoice's Paid is refused as a
 *      whole (firestore.rules :821, :1061);
 *  (j) one payment over three invoices and on account is voided, and comes
 *      back, in one write; where the rules refuse one part of it, no part
 *      is void. One over twenty-five invoices needs more look-ups than the
 *      database answers in one write: it goes in steps of
 *      kEntryInvoicesPerStep, which this proves for every login that may
 *      void.
 *
 *   java -jar <cloud-firestore-emulator.jar> --host=127.0.0.1 --port=8321 &
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8321 node tool/rules/entryvoid.test.mjs
 */
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import {
  collection, doc, getDoc, getDocs, runTransaction, setDoc, setLogLevel,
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
const same = (a, b, what) => {
  if (JSON.stringify(a) !== JSON.stringify(b)) {
    throw new Error(`${what}: ${JSON.stringify(a)} is not ${JSON.stringify(b)}`);
  }
};

const env = await initializeTestEnvironment({
  projectId: projectFor(import.meta.url),
  firestore: { rules: RULES, host: HOST, port: Number(PORT) },
});

// The logins the Finance Users screen can make. Never printed.
const VOIDER = 'accounts.voider@example.test';     // void only
const POSTER = 'accounts.poster@example.test';     // post only
const FM = 'finance.manager@example.test';         // the department's admin
const APPROVER = 'accounts.approver@example.test'; // approve
const NOEDIT = 'accounts.noedit@example.test';     // void, no invoices.edit
const NEWCOMER = 'accounts.first@example.test';    // no finance record yet

const JV = 'JV-261215-000001';
const BILL = 'MF-VCH-261210-000031';
const INV = 'MF-INV-261201-0002';
const RCP = `MF-RCP-261201-0002-P40000`;
const OPEN = '2026-12-15T05:00:00.000Z';

const staff = (email, perms) => ({
  email, name: email.split('@')[0], department: 'accounts', enabled: true,
  role: 'staff', permsConfigured: true,
  perms: Object.fromEntries(perms.map((p) => [p, true])),
});
const EDIT = ['invoices.view', 'invoices.create', 'invoices.edit'];
const line = (extra = {}) => ({
  voucher: 'journal', date: OPEN, createdAt: OPEN, refNo: JV,
  debitAccountId: 'rent', creditAccountId: 'jclear', amountPkr: 50000,
  description: 'December rent', createdBy: FM, voided: false, approved: true,
  invoiceAllocations: [], ...extra,
});
/** A journal of [n] lines through one clearing account. */
const journal = (n) => Object.fromEntries(Array.from({ length: n }, (_, i) => [
  `finTxns/jv_${i + 1}`,
  line(i % 2 === 0 ? {} : { debitAccountId: 'jclear', creditAccountId: 'bank' }),
]));

const seed = async ({ books, ...docs } = {}) => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    const all = {
      [`staff/${VOIDER}`]: staff(VOIDER, EDIT),
      [`financeUsers/${VOIDER}`]: { enabled: true, perms: { void: true } },
      [`staff/${POSTER}`]: staff(POSTER, EDIT),
      [`financeUsers/${POSTER}`]: { enabled: true, perms: { post: true } },
      [`staff/${FM}`]: staff(FM, EDIT),
      [`financeUsers/${FM}`]: { enabled: true, admin: true },
      [`staff/${APPROVER}`]: staff(APPROVER, EDIT),
      [`financeUsers/${APPROVER}`]: { enabled: true, perms: { approve: true } },
      [`staff/${NOEDIT}`]: staff(NOEDIT, ['invoices.view', 'invoices.create']),
      [`financeUsers/${NOEDIT}`]: { enabled: true, perms: { void: true } },
      [`staff/${NEWCOMER}`]: staff(NEWCOMER, EDIT),
      ...journal(2),
      'finTxns/bill1': line({
        voucher: 'bill', refNo: BILL, date: '2026-12-10T05:00:00.000Z',
        debitAccountId: 'cos_hotels', creditAccountId: 'ap', amountPkr: 7315,
        partyId: 'v1', description: 'Hotel deposit',
      }),
      'finTxns/rcp1': line({
        voucher: 'receipt', refNo: RCP, date: '2026-12-02T05:00:00.000Z',
        debitAccountId: 'bank', creditAccountId: 'ar', amountPkr: 40000,
        partyId: 'c1', invoiceId: 'inv1', dept: 'umrah',
        description: `Payment ${INV}`,
      }),
      'invoices/inv1': {
        number: INV, kind: 'invoice', partyType: 'b2c',
        customerName: 'Test Traveller One', phone: '', dept: 'umrah',
        status: 'partial', paidPkr: 40000,
        items: [{ title: 'Umrah package', unitPkr: 100000 }],
        createdBy: 'umrah.desk@example.test',
      },
      [`invoices/${RCP}`]: {
        number: RCP, kind: 'receipt', dept: 'umrah', relatedNumber: INV,
        paidPkr: 40000, status: 'paid', createdBy: FM,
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
const activities = async () => {
  let n = 0;
  await env.withSecurityRulesDisabled(async (c) => {
    n = (await getDocs(collection(c.firestore(), 'activity'))).size;
  });
  return n;
};
const stamp = () => new Date().toISOString();
const log = (d, tx, email, summary) => tx.set(doc(collection(d, 'activity')), {
  action: 'finance', summary, byEmail: email, dept: 'accounts', at: stamp(),
});

// ── What the writer sends ──────────────────────────────────────────────

/** setVoided(voided: true) of [ids]: every line read, then written. */
const voidLines = (d, email, ids) => runTransaction(d, async (tx) => {
  for (const id of ids) await tx.get(doc(d, `finTxns/${id}`));
  await tx.get(doc(d, 'settings/books'));
  const voidedAt = stamp();
  for (const id of ids) {
    tx.update(doc(d, `finTxns/${id}`),
      { voided: true, voidedBy: email, voidedAt });
  }
  log(d, tx, email, `Journal ${JV} voided (${ids.length} lines)`);
});
/** setVoided(voided: false): the void fields back to none, with nulls. */
const unvoidLines = (d, email, ids) => runTransaction(d, async (tx) => {
  for (const id of ids) await tx.get(doc(d, `finTxns/${id}`));
  await tx.get(doc(d, 'settings/books'));
  for (const id of ids) {
    tx.update(doc(d, `finTxns/${id}`),
      { voided: false, voidedBy: null, voidedAt: null, paidLoweredPkr: null });
  }
  log(d, tx, email, `Journal ${JV} un-voided`);
});
/** correct(): the old line voided with the reason, the copy and its paper. */
const correct = (d, email, copyExtra = {}) => runTransaction(d, async (tx) => {
  const oldRef = doc(d, 'finTxns/bill1');
  const copyRef = doc(d, 'finTxns/corr_bill1');
  const old = (await tx.get(oldRef)).data();
  if ((await tx.get(copyRef)).exists()) throw new Error('corrected already');
  await tx.get(doc(oldRef, 'blob/main'));
  await tx.get(doc(d, 'settings/books'));
  const newRef = `${BILL}-C1`;
  tx.update(oldRef, {
    voided: true, voidedBy: email, voidedAt: stamp(),
    voidReason: `Corrected by ${newRef}`, invoiceAllocations: [],
  });
  tx.set(copyRef, {
    ...old, refNo: newRef, amountPkr: 7513, description: 'Hotel deposit, digits',
    voided: false, approved: true, reconciled: false, createdBy: email,
    createdAt: stamp(), ...copyExtra,
  });
  tx.set(doc(copyRef, 'blob/main'), { name: 'deposit.pdf', data: 'JVBERi0x' });
  log(d, tx, email, `Voucher ${BILL} corrected: ${newRef}`);
});
/** setDetails(): date and narration in place; and the amount, which the
 * rules allow and the screens must not send (P18). */
const details = (d, email, change) => runTransaction(d, async (tx) => {
  await tx.get(doc(d, 'finTxns/bill1'));
  await tx.get(doc(d, 'settings/books'));
  tx.update(doc(d, 'finTxns/bill1'), change);
  log(d, tx, email, `Voucher ${BILL} edited`);
});
/** setVoided() of a receipt: the line with its mark, the document, Paid. */
const voidReceipt = (d, email) => runTransaction(d, async (tx) => {
  await tx.get(doc(d, 'finTxns/rcp1'));
  await tx.get(doc(d, `invoices/${RCP}`));
  await tx.get(doc(d, 'invoices/inv1'));
  await tx.get(doc(d, 'settings/books'));
  tx.update(doc(d, 'finTxns/rcp1'),
    { voided: true, voidedBy: email, voidedAt: stamp(), paidLoweredPkr: 40000 });
  tx.update(doc(d, `invoices/${RCP}`), { status: 'cancelled' });
  tx.update(doc(d, 'invoices/inv1'), { paidPkr: 0, status: 'unpaid' });
  log(d, tx, email, `Receipt ${RCP} voided; Paid on ${INV} lowered`);
});

const bothLive = async (what) => {
  for (const id of ['jv_1', 'jv_2']) {
    const l = await now(`finTxns/${id}`);
    same([l.voided, l.voidedBy ?? null], [false, null], `${what}: ${id}`);
  }
};

console.log('\nentryvoid (a)(b) — a 2-line journal, one transaction');
await check('(a) a login with only `void` voids both lines, who and when on '
  + 'each, one activity line', async () => {
  await seed();
  await assertSucceeds(voidLines(db(VOIDER), VOIDER, ['jv_1', 'jv_2']));
  for (const id of ['jv_1', 'jv_2']) {
    const l = await now(`finTxns/${id}`);
    same([l.voided, l.voidedBy, typeof l.voidedAt], [true, VOIDER, 'string'],
      id);
  }
  same(await activities(), 1, 'activity lines');
});
await check('(b) a poster is refused; neither line changes, nothing logged',
  async () => {
    await seed();
    await assertFails(voidLines(db(POSTER), POSTER, ['jv_1', 'jv_2']));
    await bothLive('after the refusal');
    same(await activities(), 0, 'activity lines');
  });

console.log('\nentryvoid (c)(d)(e) — a correction as one write');
await check('(c) the Finance Manager: old line voided with the reason, the '
  + 'copy and its paper created', async () => {
  await seed();
  await assertSucceeds(correct(db(FM), FM));
  const old = await now('finTxns/bill1');
  same([old.voided, old.voidReason, old.invoiceAllocations],
    [true, `Corrected by ${BILL}-C1`, []], 'the old line');
  const copy = await now('finTxns/corr_bill1');
  same([copy.refNo, copy.amountPkr, copy.voided, copy.approved],
    [`${BILL}-C1`, 7513, false, true], 'the copy');
  same((await now('finTxns/corr_bill1/blob/main')).name, 'deposit.pdf',
    'the paper');
  same(await activities(), 1, 'activity lines');
});
await check('(c) a voider may not correct: the copy needs approve, nothing '
  + 'changes', async () => {
  await seed();
  await assertFails(correct(db(VOIDER), VOIDER));
  same((await now('finTxns/bill1')).voided, false, 'the old line');
  same(await now('finTxns/corr_bill1'), undefined, 'the copy');
});
await check('(d) the copy dated in a closed month fails as a whole: the old '
  + 'line stays live, no copy, no paper', async () => {
  await seed({ books: { closedUntilIso: '2026-12-01T00:00:00.000Z' } });
  await assertFails(correct(db(FM), FM, { date: '2026-11-20T05:00:00.000Z' }));
  same((await now('finTxns/bill1')).voided, false, 'the old line');
  same(await now('finTxns/corr_bill1'), undefined, 'the copy');
  same(await now('finTxns/corr_bill1/blob/main'), undefined, 'the paper');
  same(await activities(), 0, 'activity lines');
});
await check('(e) a SAR copy at amountFx x fxRate passes; off by Rs 10 fails',
  async () => {
    await seed();
    await assertFails(correct(db(FM), FM,
      { currency: 'SAR', amountFx: 1000, fxRate: 75, amountPkr: 75010 }));
    same((await now('finTxns/bill1')).voided, false, 'the old line');
    await assertSucceeds(correct(db(FM), FM,
      { currency: 'SAR', amountFx: 1000, fxRate: 75, amountPkr: 75000 }));
    same((await now('finTxns/corr_bill1')).amountPkr, 75000, 'the copy');
  });

console.log('\nentryvoid (f) — Un-void');
await check('(f) an approver brings a voided journal back; who, when and the '
  + 'mark go', async () => {
  await seed();
  await assertSucceeds(voidLines(db(VOIDER), VOIDER, ['jv_1', 'jv_2']));
  await assertSucceeds(unvoidLines(db(APPROVER), APPROVER, ['jv_1', 'jv_2']));
  await bothLive('after the un-void');
  same((await now('finTxns/jv_1')).paidLoweredPkr ?? null, null, 'the mark');
  same(await activities(), 2, 'activity lines');
});
await check('(f) un-void in a closed month is refused as a whole', async () => {
  await seed();
  await assertSucceeds(voidLines(db(VOIDER), VOIDER, ['jv_1', 'jv_2']));
  await env.withSecurityRulesDisabled(async (c) => {
    await setDoc(doc(c.firestore(), 'settings/books'),
      { closedUntilIso: '2026-12-31T19:00:00.000Z' });
  });
  await assertFails(unvoidLines(db(APPROVER), APPROVER, ['jv_1', 'jv_2']));
  for (const id of ['jv_1', 'jv_2']) {
    same((await now(`finTxns/${id}`)).voided, true, id);
  }
  // A poster may not un-void either.
  await env.withSecurityRulesDisabled(async (c) => {
    await setDoc(doc(c.firestore(), 'settings/books'), {});
  });
  await assertFails(unvoidLines(db(POSTER), POSTER, ['jv_1', 'jv_2']));
});

console.log('\nentryvoid (g) — the size of one write');
const largest = { ok: 0 };
for (const n of [12, 24, 490]) {
  await check(`(g) a ${n}-line journal is voided in one transaction with one `
    + 'activity write', async () => {
    await seed(journal(n));
    const ids = Array.from({ length: n }, (_, i) => `jv_${i + 1}`);
    await assertSucceeds(voidLines(db(VOIDER), VOIDER, ids));
    for (const id of ids) same((await now(`finTxns/${id}`)).voided, true, id);
    same(await activities(), 1, 'activity lines');
    largest.ok = n;
  });
}
// Information, not a check: a 500-line journal is 501 writes with the
// activity line, one over what a transaction takes; does this emulator stop
// it? (The rules themselves read only documents every line shares, so the
// rule-read budget does not grow with the lines: see kEntryVoidMaxLines.)
try {
  await seed(journal(500));
  const ids = Array.from({ length: 500 }, (_, i) => `jv_${i + 1}`);
  await voidLines(db(VOIDER), VOIDER, ids);
  console.log('  info  a 500-line journal (501 writes) also passes here: the '
    + 'emulator does not model the 500 writes one transaction takes');
} catch (e) {
  console.log(`  info  a 500-line journal (501 writes) is refused here: ${String(e)
    .split('\n')[0].slice(0, 160)}`);
}
console.log(`  info  largest size proven: ${largest.ok} lines`);
{
  const dart = readFileSync(`${ROOT}/lib/data/ledger_entry.dart`, 'utf8');
  const m = /const int kEntryVoidMaxLines = (\d+);/.exec(dart);
  await check('(g) kEntryVoidMaxLines is the size this rig proves', async () => {
    if (!m) throw new Error('kEntryVoidMaxLines not found');
    same(Number(m[1]), largest.ok, 'kEntryVoidMaxLines');
  });
}

console.log('\nentryvoid (h) — in place');
await check('(h) date and narration in place by the department admin pass; '
  + 'so does amountPkr (the rules do not stop it: P18 keeps it to correct)',
async () => {
  await seed();
  await assertSucceeds(details(db(FM), FM,
    { date: '2026-12-11T05:00:00.000Z', description: 'Hotel deposit, Makkah' }));
  const l = await now('finTxns/bill1');
  same([l.date, l.description, l.amountPkr],
    ['2026-12-11T05:00:00.000Z', 'Hotel deposit, Makkah', 7315], 'the line');
  await assertSucceeds(details(db(FM), FM, { amountPkr: 7513 }));
  same((await now('finTxns/bill1')).amountPkr, 7513, 'amountPkr');
});
await check('(h) a new date in a closed month is refused in place', async () => {
  await seed({ books: { closedUntilIso: '2026-12-01T00:00:00.000Z' } });
  await assertFails(details(db(FM), FM, { date: '2026-11-20T05:00:00.000Z' }));
  same((await now('finTxns/bill1')).date, '2026-12-10T05:00:00.000Z', 'date');
});

console.log('\nentryvoid (i) — a receipt: line, document and Paid together');
await check('(i) a login with `void` and invoices.edit voids the receipt, its '
  + 'document and lowers Paid in one write, the mark on the line', async () => {
  await seed();
  await assertSucceeds(voidReceipt(db(VOIDER), VOIDER));
  const l = await now('finTxns/rcp1');
  same([l.voided, l.paidLoweredPkr], [true, 40000], 'the line');
  same((await now(`invoices/${RCP}`)).status, 'cancelled', 'the document');
  const inv = await now('invoices/inv1');
  same([inv.paidPkr, inv.status], [0, 'unpaid'], 'the invoice');
  same(await activities(), 1, 'activity lines');
});
await check('(i) a login with `void` but without invoices.edit: refused as a '
  + 'whole; line live, document paid, Paid Rs 40,000', async () => {
  await seed();
  await assertFails(voidReceipt(db(NOEDIT), NOEDIT));
  const l = await now('finTxns/rcp1');
  same([l.voided, l.paidLoweredPkr ?? null], [false, null], 'the line');
  same((await now(`invoices/${RCP}`)).status, 'paid', 'the document');
  same((await now('invoices/inv1')).paidPkr, 40000, 'Paid');
  same(await activities(), 0, 'activity lines');
});

console.log('\nentryvoid (j) — one payment over several invoices and on account');
const CRV = 'MF-CRV-261215-050000';
/** A payment with a share of Rs 1,000 on each of [n] invoices, and Rs 500 that
 * stay on the account: a line and a receipt document for each part. */
const payment = (n) => {
  const docs = {
    'finTxns/onacc': line({
      voucher: 'receipt', refNo: CRV, debitAccountId: 'bank',
      creditAccountId: 'ar', amountPkr: 500, partyId: 'a1', onAccount: true,
      description: `Payment on account · Receipt ${CRV}`,
    }),
    [`invoices/${CRV}`]: {
      number: CRV, kind: 'receipt', dept: 'accounts', receiptGroup: CRV,
      onAccount: true, paidPkr: 500, status: 'paid', createdBy: FM,
    },
  };
  for (let i = 1; i <= n; i++) {
    const rcp = `MF-RCP-261214-${i}-P1000`;
    docs[`finTxns/share_${i}`] = line({
      voucher: 'receipt', refNo: rcp, debitAccountId: 'bank',
      creditAccountId: 'ar', amountPkr: 1000, partyId: 'a1',
      invoiceId: `bill_${i}`, dept: 'umrah',
      description: `Payment MF-INV-261214-${i} · Receipt ${CRV}`,
    });
    docs[`invoices/${rcp}`] = {
      number: rcp, kind: 'receipt', dept: 'umrah', receiptGroup: CRV,
      relatedNumber: `MF-INV-261214-${i}`, paidPkr: 1000, status: 'paid',
      createdBy: FM,
    };
    docs[`invoices/bill_${i}`] = {
      number: `MF-INV-261214-${i}`, kind: 'invoice', partyType: 'b2b',
      customerName: 'Sample Agency', phone: '', dept: 'umrah',
      status: 'paid', paidPkr: 1000,
      items: [{ title: 'Umrah package', unitPkr: 1000 }],
      createdBy: 'umrah.desk@example.test',
    };
  }
  return docs;
};
const upTo = (n) => Array.from({ length: n }, (_, i) => i + 1);
/** setVoided() of the shares on [invoices], there ([voided]) and back, and of
 * what is on the account with them: every line, every receipt document and
 * every invoice's Paid in one transaction. */
const setShares = (d, email, invoices, voided, account = true) =>
  runTransaction(d, async (tx) => {
  const shares = invoices;
  const papers = [...(account ? [CRV] : []),
    ...shares.map((i) => `MF-RCP-261214-${i}-P1000`)];
  for (const id of [...(account ? ['onacc'] : []),
    ...shares.map((i) => `share_${i}`)]) {
    await tx.get(doc(d, `finTxns/${id}`));
  }
  await tx.get(doc(d, 'settings/books'));
  for (const i of shares) await tx.get(doc(d, `invoices/bill_${i}`));
  for (const p of papers) await tx.get(doc(d, `invoices/${p}`));
  const who = voided
    ? { voided: true, voidedBy: email, voidedAt: stamp() }
    : { voided: false, voidedBy: null, voidedAt: null };
  if (account) tx.update(doc(d, 'finTxns/onacc'), who);
  for (const i of shares) {
    tx.update(doc(d, `finTxns/share_${i}`),
      { ...who, paidLoweredPkr: voided ? 1000 : null });
    tx.update(doc(d, `invoices/bill_${i}`), voided
      ? { paidPkr: 0, status: 'unpaid' } : { paidPkr: 1000, status: 'paid' });
  }
  for (const p of papers) {
    tx.update(doc(d, `invoices/${p}`), { status: voided ? 'cancelled' : 'paid' });
  }
  log(d, tx, email, `Voucher ${CRV} ${voided ? '' : 'un-'}voided`);
});
const setPayment = (d, email, n, voided) => setShares(d, email, upTo(n), voided);
/** What the books hold of it: lines void, papers cancelled, Paid in all. */
const held = async (n) => {
  let lines = 0; let papers = 0; let paid = 0;
  for (const [path] of Object.entries(payment(n))) {
    const it = await now(path);
    if (path.startsWith('finTxns/')) lines += it.voided ? 1 : 0;
    else if (it.kind === 'receipt') papers += it.status === 'cancelled' ? 1 : 0;
    else paid += it.paidPkr;
  }
  return [lines, papers, paid];
};
await check('(j) three invoices and the account: four lines, four receipts and '
  + 'three Paid in one write, one activity line; and all of it back', async () => {
  await seed(payment(3));
  await assertSucceeds(setPayment(db(VOIDER), VOIDER, 3, true));
  same(await held(3), [4, 4, 0], 'voided: lines, receipts, Paid');
  same(await activities(), 1, 'activity lines');
  await assertSucceeds(setPayment(db(VOIDER), VOIDER, 3, false));
  same(await held(3), [0, 0, 3000], 'back: lines, receipts, Paid');
});
await check('(j) a login without invoices.edit: refused as a whole, no part of '
  + 'the payment is void', async () => {
  await seed(payment(3));
  await assertFails(setPayment(db(NOEDIT), NOEDIT, 3, true));
  same(await held(3), [0, 0, 3000], 'lines, receipts, Paid');
  same(await activities(), 0, 'activity lines');
});
await check('(j) one share the rules refuse (its line and its invoice name two '
  + 'departments): no part of the payment is void', async () => {
  const docs = payment(3);
  docs['finTxns/share_2'].dept = 'visas';
  await seed(docs);
  await assertFails(setPayment(db(FM), FM, 3, true));
  same(await held(3), [0, 0, 3000], 'lines, receipts, Paid');
});
// The rules look up the invoice of every share, and the database answers
// twenty look-ups in one transaction, the closed month among them.
const CLOSED = { closedUntilIso: '2026-12-01T00:00:00.000Z' };
const STEP = Number(/const int kEntryInvoicesPerStep = (\d+);/.exec(
  readFileSync(`${ROOT}/lib/data/ledger_entry.dart`, 'utf8'))?.[1]);
for (const [who, email] of [['only `void`', VOIDER], ['`approve`', APPROVER],
  ['the department admin', FM], ['no finance record yet', NEWCOMER]]) {
  await check(`(j) a login with ${who}: kEntryInvoicesPerStep (${STEP}) `
    + 'invoices and the account in one write, there and back', async () => {
    await seed({ ...payment(STEP), books: CLOSED });
    await assertSucceeds(setPayment(db(email), email, STEP, true));
    same(await held(STEP), [STEP + 1, STEP + 1, 0], 'voided');
    await assertSucceeds(setPayment(db(email), email, STEP, false));
    same(await held(STEP), [0, 0, STEP * 1000], 'back');
  });
}
await check('(j) twenty-five invoices: refused in one write with nothing '
  + 'changed, voided and brought back in steps', async () => {
  await seed({ ...payment(25), books: CLOSED });
  const d = db(VOIDER);
  await assertFails(setPayment(d, VOIDER, 25, true));
  same(await held(25), [0, 0, 25000], 'after the refusal');
  for (const [voided, all] of [[true, [26, 26, 0]], [false, [0, 0, 25000]]]) {
    for (let i = 0; i < 25; i += STEP) {
      await assertSucceeds(
        setShares(d, VOIDER, upTo(25).slice(i, i + STEP), voided, i === 0));
    }
    same(await held(25), all, voided ? 'voided' : 'back');
  }
});
// Information, not a check: where one write ends here.
for (const n of [6, 7, 8, 9]) {
  await seed({ ...payment(n), books: CLOSED });
  let how = 'passes here';
  try {
    await setPayment(db(VOIDER), VOIDER, n, true);
  } catch (e) {
    how = `is refused here: ${String(e).split('\n')[0].slice(0, 160)}`;
  }
  console.log(`  info  a payment over ${n} invoices and on account ${how}`);
}

await env.cleanup();
console.log(`\nentryvoid: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
