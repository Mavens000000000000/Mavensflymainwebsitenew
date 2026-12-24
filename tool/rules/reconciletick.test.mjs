/**
 * The tick of the bank reconciliation against the rules as they are (no rule
 * changed): what `setReconciled` in lib/data/ledger_entry_writer.dart sends,
 * sent here by hand with the logins of Accounts, on the owner's own payment of
 * 23 December 2026: Rs 200,000 = 15,252 + 110,880 + 73,868, one deposit on the
 * bank's paper, three entries in the ledger.
 *
 *  (a) every login of Accounts ticks the whole deposit in one plain write, and
 *      takes the tick off; a selling desk is refused;
 *  (b) one invoice went to another department after it was paid: the plain
 *      write is refused and nothing is ticked, for the CEO's department too;
 *      with the department written along all of it is ticked;
 *  (c) the entries of an invoice follow it to its new department when it is
 *      saved (AdminRepo._entriesFollow): in one write for every login of
 *      Accounts, never for a selling desk, never in a closed month;
 *  (d) twenty-five invoices: refused in one write with nothing ticked, ticked
 *      in steps of kEntryInvoicesPerStep by every login of Accounts;
 *  (e) an entry of a closed month is not ticked.
 *
 *   java -jar <cloud-firestore-emulator.jar> --host=127.0.0.1 --port=8321 &
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8321 node tool/rules/reconciletick.test.mjs
 */
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import {
  collection, doc, getDoc, getDocs, query, runTransaction, setDoc, setLogLevel,
  where, writeBatch,
} from 'firebase/firestore';
import { projectFor } from './fresh.mjs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const RULES = readFileSync(`${ROOT}/firestore.rules`, 'utf8');
const STEP = Number(/const int kEntryInvoicesPerStep = (\d+);/.exec(
  readFileSync(`${ROOT}/lib/data/ledger_entry.dart`, 'utf8'))?.[1]);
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

// The logins of Accounts, as Staff and Finance Users make them, and a selling
// desk beside them. The addresses are never printed.
const accounts = { department: 'accounts', enabled: true, role: 'staff', perms: {} };
const LOGINS = {
  'the department admin': [{ ...accounts, role: 'deptAdmin' }, { admin: true }],
  'an Accountant (post, no approve)': [accounts, { perms: { view: true, post: true } }],
  'no finance record yet': [accounts, null],
  'Sales, ticked "work as Accounts"': [{ ...accounts, department: 'sales',
    permsConfigured: true, perms: { 'accounts.desk': true } }, null],
};
const mail = (n) => `login${n}@example.test`;
const NAMES = Object.keys(LOGINS);
const SALES = 'sales@example.test';
const db = (email) => env.authenticatedContext(email.replace(/\W/g, ''),
  { email, email_verified: true }).firestore();
const now = async (path) => {
  let data;
  await env.withSecurityRulesDisabled(async (c) => {
    data = (await getDoc(doc(c.firestore(), path))).data();
  });
  return data;
};

const HIS = [15252, 110880, 73868];
/** A payment with [amounts] on as many invoices; [dept] of the n-th invoice. */
const payment = (amounts, { dept = () => 'umrah', date = '2026-12-23T00:00:00.000Z' } = {}) =>
  Object.fromEntries(amounts.flatMap((amountPkr, n) => [
    [`invoices/i${n}`, { number: `MF-INV-261220-${n}`, kind: 'invoice', dept: dept(n) }],
    [`finTxns/p${n}`, { voucher: 'receipt', date, debitAccountId: 'bank',
      creditAccountId: 'ar', amountPkr, dept: 'umrah', invoiceId: `i${n}`,
      refNo: `MF-RCP-261220-${n}-P${amountPkr}`, approved: true, voided: false,
      reconciled: false }],
    // Its sale follows the invoice at every save.
    [`finTxns/s${n}`, { voucher: 'sale', date, debitAccountId: 'ar',
      creditAccountId: 'sales_umrah', amountPkr, dept: dept(n), invoiceId: `i${n}`,
      refNo: `MF-INV-261220-${n}`, approved: true, voided: false, reconciled: false }],
  ]));
const seed = async (docs) => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const d = c.firestore();
    for (const [n, name] of NAMES.entries()) {
      const [staff, finance] = LOGINS[name];
      await setDoc(doc(d, `staff/${mail(n)}`), { ...staff, email: mail(n) });
      if (finance) await setDoc(doc(d, `financeUsers/${mail(n)}`), { enabled: true, ...finance });
    }
    await setDoc(doc(d, `staff/${SALES}`), { ...accounts, email: SALES, department: 'sales' });
    await Promise.all(Object.entries(docs).map(([p, data]) => setDoc(doc(d, p), data)));
  });
};
/** What the bank has cleared, of [n] parts. */
const cleared = async (n) => {
  const parts = await Promise.all(Array.from({ length: n }, (_, i) => now(`finTxns/p${i}`)));
  return parts.reduce((s, p) => s + (p.reconciled ? p.amountPkr : 0), 0);
};

/** The plain write of setReconciled(). */
const plain = (d, parts, on) => {
  const b = writeBatch(d);
  for (const i of parts) b.update(doc(d, `finTxns/p${i}`), { reconciled: on });
  return b.commit();
};
/** _departmentsOf(): from the invoice, or from its sale where this login may
 * not see the invoice. */
const deptOf = async (d, i) => {
  try {
    return (await getDoc(doc(d, `invoices/i${i}`))).data()?.dept;
  } catch {
    const own = await getDocs(query(collection(d, 'finTxns'), where('invoiceId', '==', `i${i}`)));
    return own.docs.map((e) => e.data()).find((e) => e.voucher === 'sale' && !e.voided)?.dept;
  }
};
/** One transaction of _setReconciled(). */
const careful = async (d, parts, on) => {
  const depts = await Promise.all(parts.map((i) => deptOf(d, i)));
  return runTransaction(d, async (tx) => {
    const held = await Promise.all(parts.map((i) => tx.get(doc(d, `finTxns/p${i}`))));
    await tx.get(doc(d, 'settings/books'));
    held.forEach((e, k) => tx.update(e.ref, { reconciled: on,
      ...(depts[k] !== undefined && depts[k] !== e.data().dept ? { dept: depts[k] } : {}) }));
  });
};
const upTo = (n) => Array.from({ length: n }, (_, i) => i);

console.log('\nreconciletick (a) — one deposit, one tick');
for (const [n, who] of NAMES.entries()) {
  await check(`(a) ${who}: all of the Rs 200,000 in one write, and off again`, async () => {
    await seed(payment(HIS));
    await assertSucceeds(plain(db(mail(n)), upTo(3), true));
    same(await cleared(3), 200000, 'cleared');
    await assertSucceeds(plain(db(mail(n)), upTo(3), false));
    same(await cleared(3), 0, 'cleared');
  });
}
await check('(a) a selling desk is refused', async () => {
  await seed(payment(HIS));
  await assertFails(plain(db(SALES), upTo(3), true));
  await assertFails(careful(db(SALES), upTo(3), true));
  same(await cleared(3), 0, 'cleared');
});

console.log('\nreconciletick (b) — an invoice that went to another department');
const moved = { dept: (n) => (n === 1 ? 'visas' : 'umrah') };
for (const [n, who] of NAMES.entries()) {
  await check(`(b) ${who}: the plain write is refused as a whole; with the `
    + 'department along all of it is ticked', async () => {
    await seed(payment(HIS, moved));
    await assertFails(plain(db(mail(n)), upTo(3), true));
    same(await cleared(3), 0, 'cleared after the refusal');
    await assertSucceeds(careful(db(mail(n)), upTo(3), true));
    same(await cleared(3), 200000, 'cleared');
    same((await now('finTxns/p1')).dept, 'visas', 'the receipt stands with its invoice');
    same((await now('finTxns/p0')).dept, 'umrah', 'the others as they were');
    // From here on it is as every other payment.
    await assertSucceeds(plain(db(mail(n)), upTo(3), false));
  });
}

console.log('\nreconciletick (c) — the entries follow the invoice when it is saved');
/** An invoice on Visas with ten entries left on Umrah. */
const left = (date) => ({ 'invoices/inv': { kind: 'invoice', dept: 'visas' },
  ...Object.fromEntries(upTo(10).map((i) => [`finTxns/e${i}`, {
    voucher: i < 7 ? 'receipt' : 'bill', date, debitAccountId: 'bank',
    creditAccountId: 'ar', amountPkr: 100 + i, dept: 'umrah', invoiceId: 'inv',
    approved: i % 2 === 0, voided: i === 3, reconciled: false }])) });
const follow = (d) => {
  const b = writeBatch(d);
  for (const i of upTo(10)) b.update(doc(d, `finTxns/e${i}`), { dept: 'visas' });
  return b.commit();
};
for (const [n, who] of NAMES.entries()) {
  await check(`(c) ${who}: ten entries of one invoice in one write`, async () => {
    await seed(left('2026-12-23T00:00:00.000Z'));
    await assertSucceeds(follow(db(mail(n))));
    same((await now('finTxns/e9')).dept, 'visas', 'the last of them');
  });
}
await check('(c) not by a selling desk, and not in a closed month', async () => {
  await seed({ ...left('2026-11-23T00:00:00.000Z'),
    'settings/books': { closedUntilIso: '2026-12-01T00:00:00.000Z' } });
  await assertFails(follow(db(SALES)));
  await assertFails(follow(db(mail(0))));
  same((await now('finTxns/e0')).dept, 'umrah', 'as it was');
});

console.log('\nreconciletick (d) — a payment over twenty-five invoices');
const books = { 'settings/books': { closedUntilIso: '2026-12-01T00:00:00.000Z' } };
for (const [n, who] of NAMES.entries()) {
  await check(`(d) ${who}: refused in one write with nothing ticked; in steps `
    + `of ${STEP} all of it, one of them on another department`, async () => {
    await seed({ ...payment(upTo(25).map(() => 1000),
      { dept: (i) => (i === 20 ? 'visas' : 'umrah') }), ...books });
    const d = db(mail(n));
    await assertFails(plain(d, upTo(25), true));
    await assertFails(careful(d, upTo(25), true));
    same(await cleared(25), 0, 'cleared after the refusals');
    for (let i = 0; i < 25; i += STEP) {
      await assertSucceeds(careful(d, upTo(25).slice(i, i + STEP), true));
    }
    same(await cleared(25), 25000, 'cleared');
  });
}

console.log('\nreconciletick (e) — a closed month');
await check('(e) an entry of a closed month is not ticked', async () => {
  await seed({ ...payment(HIS, { date: '2026-11-23T00:00:00.000Z' }), ...books });
  await assertFails(plain(db(mail(0)), upTo(3), true));
  await assertFails(careful(db(mail(0)), upTo(3), true));
  same(await cleared(3), 0, 'cleared');
});

await env.cleanup();
console.log(`\nreconciletick: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
