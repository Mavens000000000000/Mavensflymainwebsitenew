/**
 * A vendor cost is several entries (the bill, the entry that cancels it,
 * the bill that takes its place), and the ledger's rules take no change to
 * an entry dated in a closed month, nor to one whose department is no
 * longer the invoice's. The Vouchers register and the costs window decide
 * from these rules what they may send, and refuse the rest in words before
 * asking (lib/data/cost_steps.dart, cost_register.dart,
 * invoice_costs_dialog.dart; test/cost_closed_month_test.dart). This rig
 * holds the real firestore.rules to the same line in the emulator:
 *
 *   1. the new bill of a correction is approved alone, while the pair of
 *      the closed month waits: taken
 *   2. the step the old register sent, the pair of November included:
 *      refused, which is why the register leaves that pair out
 *   3. the cancellation dated in the closed month, on its own: refused,
 *      which is why the window refuses before it asks
 *   4. a cost entry of the department the invoice had before it moved:
 *      refused; the same entry with the department put back: taken
 *   5. a desk that may void but not approve: an un-void that approves the
 *      bill along is refused, an un-void alone is taken
 *   6. the month reopened: the cancellation of 30 November is taken
 *   7. the invoice itself: an accounts approver whose permission map lacks
 *      invoices.view may not read it, while the rules judge its writes by
 *      it; a member with the department's default permissions may. So the
 *      register takes the department from elsewhere when the read is
 *      refused (cost_register.dart, _lockFor)
 *
 * Made-up names only. Run under the emulator like the other rigs.
 */
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import { deleteDoc, doc, getDoc, runTransaction, setDoc, updateDoc } from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'mavensfly-rules-costclosed',
  firestore: {
    rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    host: '127.0.0.1',
    port: Number(process.env.RULES_EMULATOR_PORT || 8080),
  },
});
await env.clearFirestore();

let pass = 0, fail = 0;
const check = async (name, fn) => {
  try { await fn(); console.log(`  ok    ${name}`); pass++; }
  catch (e) { console.log(`  FAIL  ${name}\n        ${String(e).split('\n')[0]}`); fail++; }
};

const as = (email) =>
  env.authenticatedContext(email, { email, email_verified: true }).firestore();
const bare = (db) => doc(db, 'settings/books'); // read inside a transaction, as the register does

const n = 'MF-INV-261222-0001';
const entry = (ref, more) => ({
  voucher: ref.endsWith('-REV') ? 'journal' : 'bill',
  refNo: `${n}-${ref}`,
  amountPkr: 240000,
  partyId: 'VE-A',
  dept: 'visas',
  invoiceId: 'id-1',
  approved: true,
  voided: false,
  ...more,
});

// ── Seed, rules bypassed ───────────────────────────────────────────────
await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  // An approver in Accounts & Finance, and a department head who may void
  // and edit entries but not approve.
  for (const [who, role, perms] of [
    ['approver', 'staff', { view: true, post: true, approve: true }],
    ['head', 'deptAdmin', { view: true, post: true, void: true }],
  ]) {
    await setDoc(doc(db, `staff/${who}@example.test`), {
      email: `${who}@example.test`, name: who, department: 'accounts', enabled: true,
      role, permsConfigured: true,
      perms: { 'accounts.view': true, 'accounts.post': true, 'accounts.costing': true },
    });
    await setDoc(doc(db, `financeUsers/${who}@example.test`), {
      admin: false, enabled: true, role: 'custom', perms,
    });
  }
  // An accounts member with the department's default permissions, which
  // hold invoices.view.
  await setDoc(doc(db, 'staff/viewer@example.test'), {
    email: 'viewer@example.test', name: 'viewer', department: 'accounts', enabled: true,
    role: 'staff', permsConfigured: true,
    perms: { 'accounts.view': true, 'accounts.post': true, 'accounts.costing': true, 'invoices.view': true },
  });
  await setDoc(doc(db, 'financeUsers/viewer@example.test'), {
    admin: false, enabled: true, role: 'custom', perms: { view: true, post: true, approve: true },
  });
  // Accounts closed November on 1 December.
  await setDoc(doc(db, 'settings/books'), {
    closedThrough: '2026-11', closedUntilIso: '2026-11-30T19:00:00.000Z',
  });
  await setDoc(doc(db, 'invoices/id-1'), { number: n, dept: 'visas' });
  // 20 Nov: a cost of 240,000 counts. 30 Nov: a clerk corrects it to
  // 250,000; the cancellation and the new bill wait. The new bill is
  // dated in December, the cancellation in the closed month.
  await setDoc(doc(db, `finTxns/${n}-COST-1`), entry('COST-1', { date: '2026-11-20T07:00:00.000Z' }));
  await setDoc(doc(db, `finTxns/${n}-COST-1-REV`), entry('COST-1-REV', { date: '2026-11-30T07:00:00.000Z', approved: false }));
  await setDoc(doc(db, `finTxns/${n}-COST-2`), entry('COST-2', {
    date: '2026-12-01T07:00:00.000Z', amountPkr: 250000, approved: false, replacesRef: `${n}-COST-1`,
  }));
  // Another invoice that moved from Visas to Umrah after its cost was
  // entered: the entries keep the department they were entered under.
  await setDoc(doc(db, 'invoices/id-2'), { number: 'MF-INV-261222-0002', dept: 'umrah' });
  await setDoc(doc(db, 'finTxns/MF-INV-261222-0002-COST-1-REV'), entry('COST-1-REV', {
    refNo: 'MF-INV-261222-0002-COST-1-REV', invoiceId: 'id-2', date: '2026-12-10T07:00:00.000Z', approved: false,
  }));
  // A voided bill that had waited, beside its voided cancellation that counts.
  await setDoc(doc(db, 'finTxns/MF-INV-261222-0003-COST-1'), entry('COST-1', {
    refNo: 'MF-INV-261222-0003-COST-1', invoiceId: '', date: '2026-12-10T07:00:00.000Z', approved: false, voided: true,
  }));
  await setDoc(doc(db, 'finTxns/MF-INV-261222-0003-COST-1-REV'), entry('COST-1-REV', {
    refNo: 'MF-INV-261222-0003-COST-1-REV', invoiceId: '', date: '2026-12-11T07:00:00.000Z', voided: true,
  }));
});

const approver = as('approver@example.test');
const head = as('head@example.test');

// What the register writes: every entry of the step in one transaction,
// after a read of the books.
const step = (db, changes) => runTransaction(db, async (tx) => {
  await tx.get(bare(db));
  for (const [path, change] of changes) tx.update(doc(db, path), change);
}, { maxAttempts: 1 });

// A void carries who and when (the VOID box of an entry reads them); what
// comes back carries neither.
const gone = (by) => ({ voided: true, voidedBy: by, voidedAt: '2026-12-23T09:00:00.000Z' });
const back = { voided: false, voidedBy: null, voidedAt: null };

console.log('\n1. the new bill alone, while the pair of November waits');
await check('COST-2 (December) approved on its own: taken', () =>
  assertSucceeds(step(approver, [[`finTxns/${n}-COST-2`, { approved: true }]])));

console.log('\n2. the step the old register sent');
await check('COST-2 with COST-1-REV (30 November) in one write: refused', () =>
  assertFails(step(approver, [
    [`finTxns/${n}-COST-2`, { approved: true }],
    [`finTxns/${n}-COST-1-REV`, { approved: true }],
  ])));

console.log('\n3. the cancellation of the closed month on its own');
await check('COST-1-REV (30 November) approved: refused while November is closed', () =>
  assertFails(updateDoc(doc(approver, `finTxns/${n}-COST-1-REV`), { approved: true })));
await check('COST-1 (20 November) voided: refused as well', () =>
  assertFails(updateDoc(doc(approver, `finTxns/${n}-COST-1`), gone('approver@example.test'))));

console.log('\n4. the department the invoice had before it moved');
await check('the cancellation of a Visas cost on an Umrah invoice: refused', () =>
  assertFails(updateDoc(doc(approver, 'finTxns/MF-INV-261222-0002-COST-1-REV'), { approved: true })));
await env.withSecurityRulesDisabled((ctx) =>
  setDoc(doc(ctx.firestore(), 'invoices/id-2'), { number: 'MF-INV-261222-0002', dept: 'visas' }));
await check('the same entry once the department is put back: taken', () =>
  assertSucceeds(updateDoc(doc(approver, 'finTxns/MF-INV-261222-0002-COST-1-REV'), { approved: true })));

console.log('\n5. a desk that may void but not approve');
await check('un-void of the bill, approved along: refused', () =>
  assertFails(step(head, [
    ['finTxns/MF-INV-261222-0003-COST-1', { ...back, approved: true }],
    ['finTxns/MF-INV-261222-0003-COST-1-REV', back],
  ])));
await check('un-void of the cancellation alone: taken', () =>
  assertSucceeds(updateDoc(doc(head, 'finTxns/MF-INV-261222-0003-COST-1-REV'), back)));
await check('and voided again by the same desk, with who and when: taken', () =>
  assertSucceeds(updateDoc(doc(head, 'finTxns/MF-INV-261222-0003-COST-1-REV'), gone('head@example.test'))));
await check('the same un-void, approved along, by an approver: taken', () =>
  assertSucceeds(updateDoc(doc(approver, 'finTxns/MF-INV-261222-0003-COST-1'), { ...back, approved: true })));

console.log('\n6. the month reopened');
await env.withSecurityRulesDisabled((ctx) => deleteDoc(doc(ctx.firestore(), 'settings/books')));
await check('COST-1-REV (30 November) approved once November is open again: taken', () =>
  assertSucceeds(updateDoc(doc(approver, `finTxns/${n}-COST-1-REV`), { approved: true })));

console.log('\n7. the invoice itself: who may read it');
await check('an accounts approver whose permission map lacks invoices.view: refused', () =>
  assertFails(getDoc(doc(approver, 'invoices/id-1'))));
await check('an accounts member with the department\'s default permissions: taken', () =>
  assertSucceeds(getDoc(doc(as('viewer@example.test'), 'invoices/id-1'))));
await check('the books, which every staff member reads: taken', () =>
  assertSucceeds(getDoc(doc(approver, 'settings/books'))));

await env.cleanup();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
