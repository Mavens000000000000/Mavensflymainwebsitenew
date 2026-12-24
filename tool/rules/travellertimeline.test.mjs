/**
 * The traveller timeline and Release 3's voided receipts: a receipt whose
 * document is cancelled adds no "Payment received" line, and the invoice's
 * standing comes from the invoice, not from the receipt.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/travellertimeline.test.mjs
 */
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { buildTimeline } = require('../../functions/traveller-timeline.js');
const { keyOf } = require('../../functions/traveller-register.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const INV = 'MF-INV-261201-0002';
const key = keyOf('ZZ1000001', 'Test Traveller One', 'Sample Agency');
const row = {
  state: 'posted', agentName: 'Sample Agency', service: 'umrah',
  importedAt: '2026-12-01T05:00:00.000Z', source: 'group.xlsx',
  fields: { name: 'Test Traveller One', passportNumber: 'ZZ1000001' },
  posting: { invoice: INV, at: '2026-12-01T06:00:00.000Z', account: 'agent', by: 'ops@example.test' },
};
const live = { number: 'MF-RCP-261201-0002-P40000', paidAt: '2026-12-02T05:00:00.000Z',
  paymentMethod: 'Cheque', status: 'paid' };
const voided = { number: 'MF-RCP-261201-0002-P60000', paidAt: '2026-12-03T05:00:00.000Z',
  paymentMethod: 'Cash', status: 'cancelled' };
const timeline = (receipts, inv) => buildTimeline({
  key, rows: [row], invoices: new Map([[INV, inv]]),
  receipts: new Map([[INV, receipts]]), today: '2026-12-10',
});
const payments = (t) => t.events.filter((e) => e.kind === 'payment');

console.log('\n1. a voided receipt adds no payment line (P16)');
{
  const t = timeline([live, voided], { status: 'partial', paidPkr: 40000 });
  check('the live receipt is one payment line', payments(t).length === 1,
    JSON.stringify(payments(t)));
  check('it names the live receipt', payments(t)[0].detail.includes(live.number));
  check('the voided receipt is nowhere in the timeline',
    !JSON.stringify(t).includes(voided.number));
  const inv = t.now.find((n) => n.kind === 'payment');
  check('the invoice stands as the invoice says: Part paid', inv && inv.detail === 'Part paid',
    JSON.stringify(inv));
}

console.log('\n2. every receipt voided: no payment line, the invoice unpaid');
{
  const t = timeline([{ ...live, status: 'cancelled' }, voided], { status: 'unpaid', paidPkr: 0 });
  check('no payment line at all', payments(t).length === 0, JSON.stringify(payments(t)));
  const inv = t.now.find((n) => n.kind === 'payment');
  check('the invoice stands Unpaid', inv && inv.detail === 'Unpaid', JSON.stringify(inv));
  check('the invoice is still listed once', t.invoices.length === 1 && t.invoices[0] === INV);
}

console.log('\n3. a receipt without a status (before Release 3) still counts');
{
  const { status, ...old } = live;
  const t = timeline([old], { status: 'paid', paidPkr: 100000 });
  check('one payment line', payments(t).length === 1);
  check('Paid in full from the invoice',
    t.now.find((n) => n.kind === 'payment')?.detail === 'Paid in full');
  check('a traveller who is not this key sees nothing',
    buildTimeline({ key: 'other', rows: [row], receipts: new Map([[INV, [old]]]) }).events.length === 0);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
