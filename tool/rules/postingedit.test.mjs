/**
 * Correcting a posted entry (owner, 21 Dec): the money math the route
 * /admin/posting/edit-posted runs inside its one transaction.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingedit.test.mjs
 *
 * Every name, passport and address here is made up.
 */
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

console.log('\n1. the money math of a correction');
{
  // Invoice MF-INV-1: One 45,000 + Two 45,000 + Three 38,000 =
  // 128,000. 50,000 received, so Partially Paid.
  const items = [
    { title: 'Umrah visa — Test Traveller One', qty: 1, unitPkr: 45000,
      postingRowId: 'row-one' },
    { title: 'Umrah visa — Test Traveller Two', qty: 1, unitPkr: 45000,
      postingRowId: 'row-two' },
    { title: 'Umrah visa — Test Traveller Three', qty: 1, unitPkr: 38000 },
  ];
  check('the invoice totals 128,000', sp.invoiceTotal({ items }) === 128000);
  check('50,000 received on it is partial', sp.statusForInvoice(128000, 50000) === 'partial');

  // Rate edit, same account: One 45,000 to 40,000. Total 123,000,
  // balance 73,000. Paid past the new total reads Paid, never negative.
  const edited = items.map((i, n) => (n === 0 ? { ...i, unitPkr: 40000 } : i));
  check('a rate down to 40,000 brings the total to 123,000 and the balance to 73,000',
    sp.invoiceTotal({ items: edited }) === 123000 && 123000 - 50000 === 73000);
  check('paid past the new total reads Paid; nothing paid reads unpaid',
    sp.statusForInvoice(40000, 45000) === 'paid' && sp.statusForInvoice(90000, 0) === 'unpaid');

  // Move Three out: the old invoice keeps 90,000, the new one carries
  // 38,000. Together still 128,000 — nothing duplicated, nothing lost.
  const idx = sp.lineIndexForRow(items, 'row-three', 'Umrah visa — Test Traveller Three', 38000);
  check('a line from before the stamp is found by its title and amount', idx === 2);
  const left = items.filter((_, n) => n !== idx);
  check('the line that leaves takes exactly its own amount with it',
    sp.invoiceTotal({ items: left }) === 90000 && 90000 + 38000 === 128000);

  // The stamped line is found even after its title and rate changed;
  // an unknown line is -1, so the endpoint refuses instead of guessing.
  check('the stamped line is found after its title and rate changed',
    sp.lineIndexForRow(items, 'row-two', 'anything', 1) === 1);
  check('an unknown line is not guessed', sp.lineIndexForRow(items, 'row-x', 'nope', 1) === -1);

  // A rebuilt line carries the row stamp and the new rate.
  const line = sp.invoiceItem('visa', { fields: { name: 'Test Traveller One',
    passportNumber: 'ZZ0000001', visaType: 'Umrah', salePkr: 40000 } }, 'row-one');
  check('a rebuilt line carries the new rate, the row stamp and the title',
    line.unitPkr === 40000 && line.postingRowId === 'row-one'
    && line.title === 'Umrah visa — Test Traveller One');
}

console.log('\n2. what the console is shown of a corrected entry');
{
  // The correction history reaches the console whole.
  const pub = sp.publicRow('row-one', {
    service: 'visa', fields: { name: 'Test Traveller One', salePkr: 40000 },
    state: 'imported', agentId: 'AG2', agentName: 'Test Agent Two',
    posting: { ref: 'MF-PST-1', invoice: 'MF-INV-9', amountPkr: 40000,
      byName: 'Accounts', at: '2026-12-21T10:00:00Z' },
    edits: [{ byName: 'CEO', at: '2026-12-21T16:00:00Z',
      reason: 'wrong agent', changed: ['Account', 'Sale amount (PKR)'],
      from: { agentName: 'Test Agent One', invoice: 'MF-INV-1', amountPkr: 45000 },
      to: { agentName: 'Test Agent Two', invoice: 'MF-INV-9', amountPkr: 40000 } }],
  }, { paidPkr: 0, items: [{ qty: 1, unitPkr: 40000 }] }, 0);
  check('one correction, by whom, from which account, to which amount',
    pub.edits.length === 1 && pub.edits[0].by === 'CEO'
    && pub.edits[0].fromAgent === 'Test Agent One' && pub.edits[0].toAmountPkr === 40000,
    JSON.stringify(pub.edits));
  check('with the invoice total', pub.invoiceTotalPkr === 40000);

  // Old posted row linked through an invoice (owner screenshot 21 Dec):
  // no agentName, no salePkr, no posting ref on the row — account, rate
  // and reference resolve from the invoice, nothing invented.
  const old = sp.publicRow('row-old', {
    service: 'visa', state: 'imported',
    fields: { name: 'Test Traveller Four', passportNumber: 'ZZ0000004',
      visaType: 'Umrah Visa', gender: 'Male' },
    posting: { invoice: 'MF-INV-20261221-0018', via: 'invoice',
      account: 'agent', by: 'accounts@example.test',
      at: '2026-12-21T16:33:00Z' },
  }, { number: 'MF-INV-20261221-0018', customerName: 'Test Agent Two',
    agentId: 'AG9', paidPkr: 0,
    items: [{ title: 'Umrah visa — Test Traveller Four', qty: 1,
      unitPkr: 35420,
      details: [{ l: 'Passport number', v: 'ZZ0000004' }] }] }, 0);
  check('a row linked through its invoice reads the account from it',
    old.agentName === 'Test Agent Two' && old.agentId === 'AG9');
  check('and the rate, the reference and the total',
    old.fields.salePkr === 35420 && old.posting.amountPkr === 35420
    && old.posting.ref === 'Posted via invoice' && old.invoiceTotalPkr === 35420);
  check('what is truly empty stays empty', old.fields.nationality === undefined);

  // A shared invoice: the rate is this traveller's own line, found by
  // passport, not a neighbour's; an unidentifiable line stays blank.
  const shared = sp.publicRow('row-b', {
    service: 'visa', state: 'imported',
    fields: { name: 'Test Traveller Five', passportNumber: 'ZZ0000005' },
    posting: { invoice: 'MF-INV-2', via: 'invoice', by: 'x', at: '' },
  }, { customerName: 'Test Agent One', paidPkr: 0, items: [
    { title: 'Umrah visa', qty: 1, unitPkr: 45000,
      details: [{ l: 'Passport number', v: 'ZZ0000004' }] },
    { title: 'Umrah visa', qty: 1, unitPkr: 38000,
      details: [{ l: 'Passport number', v: 'ZZ0000005' }] }] }, 0);
  check('on a shared invoice the rate is the traveller\'s own line',
    shared.fields.salePkr === 38000 && shared.agentName === 'Test Agent One');
}

console.log(`\npostingedit: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
