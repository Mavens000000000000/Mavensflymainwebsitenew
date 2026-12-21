/**
 * The Posting Center follows the invoice (owner, 21 Dec): what the sync
 * decides for every row of an invoice. The routes
 * /admin/posting/sync-invoice, /stuck-rows and /reconcile apply these
 * decisions.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingsync.test.mjs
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
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const ONE = ['Test Traveller One', 'ZZ0000001'];
const TWO = ['Test Traveller Two', 'ZZ0000002'];
const THREE = ['Test Traveller Three', 'ZZ0000003'];
const row = ([name, passport], amount, extra = {}) => ({
  service: 'visa', state: 'imported', agentId: 'AG1',
  agentName: 'Wrong Test Agent',
  fields: { name, passportNumber: passport, visaType: 'Umrah',
    salePkr: amount },
  posting: { ref: 'MF-PST-1', invoice: 'MF-INV-1', amountPkr: amount,
    by: 'accounts@example.test', at: '2026-12-21T10:00:00Z' },
  ...extra,
});
const line = ([name, passport], amount, stamp) => ({
  title: `Umrah visa — ${name}`, qty: 1, unitPkr: amount,
  details: [{ l: 'Passport number', v: passport }],
  ...(stamp ? { postingRowId: stamp } : {}),
});

console.log('\n1. what the sync decides');
{
  // Owner's case, by hand: One 45,000 + Two 45,000 + Three 38,000 were
  // posted to the wrong agent (invoice 128,000). One and Two were taken
  // off the invoice, leaving Three 38,000. One and Two come back
  // Unposted with their 45,000 retained; Three stays posted at 38,000.
  // 45,000 + 45,000 + 38,000 = 128,000 — nothing duplicated, none lost.
  const rows = [
    { id: 'row-one', row: row(ONE, 45000) },
    { id: 'row-two', row: row(TWO, 45000) },
    { id: 'row-three', row: row(THREE, 38000) },
  ];
  let d = sp.syncDecisions(rows, { number: 'MF-INV-1', status: 'unpaid',
    paidPkr: 0, items: [line(THREE, 38000, 'row-three')] });
  check('the two taken off come back with their amount; the third stays',
    same(d.map((x) => [x.id, x.action, x.amountPkr]), [
      ['row-one', 'unpost', 45000], ['row-two', 'unpost', 45000],
      ['row-three', 'keep', 38000]]) && 45000 + 45000 + 38000 === 128000, JSON.stringify(d));

  // Old rows without stamps: passport identifies the line that remains,
  // the removed traveller is still certainly removed (every line left
  // is another row's, proven by passport).
  d = sp.syncDecisions(rows.slice(0, 2), { status: 'unpaid', paidPkr: 0,
    items: [line(TWO, 45000)] });
  check('without stamps the passport proves whose line is left',
    same(d.map((x) => x.action), ['unpost', 'keep']), JSON.stringify(d));

  // Amount changed on the invoice: the row amount follows the line.
  // 40,000 + 45,000 = 85,000, the invoice's new total.
  d = sp.syncDecisions(rows.slice(0, 2), { status: 'partial', paidPkr: 50000,
    items: [line(ONE, 40000, 'row-one'), line(TWO, 45000, 'row-two')] });
  check('a changed line amount is followed',
    same(d.map((x) => [x.action, x.amountPkr, x.paidPkr]),
      [['amount', 40000, 50000], ['keep', 45000, 50000]])
    && sp.invoiceTotal({ items: [{ qty: 1, unitPkr: 40000 },
      { qty: 1, unitPkr: 45000 }] }) === 85000, JSON.stringify(d));

  // An unclaimed line that could be this traveller renamed: manual,
  // never guessed. The other row is certain by stamp and stays.
  d = sp.syncDecisions(rows.slice(0, 2), { status: 'unpaid', paidPkr: 0,
    items: [line(TWO, 45000, 'row-two'),
      { title: 'Umrah visa — T. One', qty: 1, unitPkr: 45000, details: [] }] });
  check('a line that could be this traveller renamed is left to a person',
    same(d.map((x) => x.action), ['manual', 'keep']), JSON.stringify(d));

  // Same name twice, no passports on the lines: neither is guessed.
  const twins = [
    { id: 'row-a', row: row(['Test Traveller Same', 'ZZ0000004'], 45000) },
    { id: 'row-b', row: row(['Test Traveller Same', 'ZZ0000005'], 45000) },
  ];
  d = sp.syncDecisions(twins, { status: 'unpaid', paidPkr: 0, items: [
    { title: 'Umrah visa — Test Traveller Same', qty: 1, unitPkr: 45000,
      details: [] }] });
  check('two travellers of one name are never told apart by the name',
    same(d.map((x) => x.action), ['manual', 'manual']), JSON.stringify(d));

  // Cancelled invoice: every row unposts, amount retained, and the
  // paid amount rides along so the history can warn.
  d = sp.syncDecisions(rows, { status: 'cancelled', paidPkr: 128000,
    items: [line(ONE, 45000, 'row-one')] });
  check('a cancelled invoice gives every row back, with what had been paid',
    same(d.map((x) => [x.action, x.amountPkr, x.paidPkr]), [
      ['unpost', 45000, 128000], ['unpost', 45000, 128000],
      ['unpost', 38000, 128000]]), JSON.stringify(d));

  // Invoice gone entirely: manual, nothing touched.
  d = sp.syncDecisions(rows, null);
  check('an invoice that is simply not there touches nothing',
    same(d.map((x) => x.action), ['manual', 'manual', 'manual']), JSON.stringify(d));

  // But a delete path that knows it deleted the invoice says so:
  // every row comes back Unposted at once, amount retained, no click.
  d = sp.syncDecisions(rows, null, { deleted: true });
  check('an invoice known to be deleted gives every row back',
    same(d.map((x) => [x.action, x.amountPkr]),
      [['unpost', 45000], ['unpost', 45000], ['unpost', 38000]]), JSON.stringify(d));

  // A reserved row (discount approval waiting) is left alone.
  d = sp.syncDecisions([{ id: 'row-r', row: row(['Test Traveller Six', 'ZZ0000006'], 45000,
    { posting: { invoice: 'MF-INV-1', via: 'invoice', reserved: true,
      amountPkr: 45000 } }) }], { status: 'cancelled', paidPkr: 0, items: [] });
  check('a reserved row is left alone', d[0].action === 'keep');

  // A line with qty other than 1 is not a posting row's shape: manual.
  d = sp.syncDecisions(rows.slice(0, 1), { status: 'unpaid', paidPkr: 0,
    items: [{ ...line(ONE, 45000, 'row-one'), qty: 2 }] });
  check('a line of two is not a posting row', d[0].action === 'manual');

  // Mixed invoice (visa + hotel lines): deciding with every service's
  // rows, the hotel row claims the hotel line, so a visa taken off is
  // certainly unpost — not "manual" because a hotel line was left
  // unclaimed. The stuck-rows preview decides this way too.
  const hotel = { id: 'row-hotel', row: { service: 'hotel',
    fields: { name: 'Test Hotel Guest', salePkr: 90000 },
    posting: { invoice: 'MF-INV-1', amountPkr: 90000 } } };
  d = sp.syncDecisions([rows[0], hotel], { status: 'unpaid', paidPkr: 0,
    items: [{ title: 'Hotel — Test Hotel Guest, Makkah',
      details: [{ l: 'Hotel', v: 'Test Hotel' }], qty: 1,
      unitPkr: 90000, postingRowId: 'row-hotel' }] });
  check('on a mixed invoice the hotel row claims the hotel line, so the visa taken off is certain',
    same(d.map((x) => [x.id, x.action]), [['row-one', 'unpost'], ['row-hotel', 'keep']]),
    JSON.stringify(d));
}

console.log(`\npostingsync: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
