/**
 * Visa travelling dates (owner, 21 Dec): the template carries the
 * dates, a missing travel date is a fill-later reminder, the console is
 * shown the dates tracking reads, and the report counts dated visas and
 * names the ones without.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/visatraveldates.test.mjs
 *
 * Every name, passport and address here is made up.
 */
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');
const vt = require('../../functions/visa-travel.js');
const tl = require('../../functions/traveller-lists.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

console.log('\n1. the dates of a visa, from the sheet to the report');
{
  const t = sp.template('visa');
  check('the visa template carries the travelling date columns',
    t[0].includes('Travel date') && t[0].includes('Return date'), t[0].join());
  check('a missing travel date is a fill-later reminder',
    sp.serviceOf('visa').need.includes('travelDate'));

  const dated = { service: 'visa', agentName: 'Test Agent One',
    fields: { name: 'Test Traveller One', passportNumber: 'ZZ0000001',
      visaType: 'Umrah', travelDate: '2026-12-24', returnDate: '2027-01-08',
      salePkr: 45000 },
    posting: { invoice: 'MF-INV-1', ref: 'MF-PST-1', amountPkr: 45000 } };
  const pub = sp.publicRow('1', dated, {}, 0);
  check('the console is shown the sheet\'s dates',
    pub.travel.departure === '2026-12-24' && pub.travel.return === '2027-01-08');
  // Typed-at-posting dates win over the row's own.
  const typed = sp.publicRow('1',
    { ...dated, travel: { departure: '2026-12-26', return: '2027-01-10' } }, {}, 0);
  check('dates typed at posting win over the sheet\'s', typed.travel.departure === '2026-12-26');

  const today = '2026-12-21';
  const r1 = vt.reportRow('1', dated, today);
  check('the report reads the same dates and counts the stay',
    r1.departure === '2026-12-24' && r1.return === '2027-01-08' && r1.plannedDays === 15);
  const undated = { ...dated,
    fields: { ...dated.fields, travelDate: '', returnDate: '' } };
  const r2 = vt.reportRow('2', undated, today);
  check('a visa without dates says so', r2.status === 'none');
  const sum = vt.summarise([r1, r2]);
  check('the report counts two visas: one upcoming, one missing its dates',
    sum.total === 2 && sum.missing === 1 && sum.upcoming === 1, JSON.stringify(sum));

  const checked = tl.validatePostUse({ invoice: 'MF-INV-1', service: 'Visa',
    travellers: [{ name: 'Test Traveller One', passportNumber: 'ZZ0000001',
      flightDate: '2026-12-24', returnDate: '2027-01-08' }] });
  check('a traveller used on a document may carry the dates', checked.ok
    && checked.value.travellers[0].travelDate === '2026-12-24'
    && checked.value.travellers[0].returnDate === '2027-01-08');

  // Description written at posting rides on the invoice line; an empty
  // description changes nothing.
  const note = 'Group of 3, hotel near Haram';
  check('the Description written at posting is on the invoice line',
    sp.invoiceItem('visa', dated, '1', note).details
      .some((d) => d.l === 'Description' && d.v === note));
  check('an empty one changes nothing',
    !sp.invoiceItem('visa', dated, '1', '').details.some((d) => d.l === 'Description'));
  check('and the console is shown it',
    sp.publicRow('1', { ...dated, posting: { ...dated.posting, description: note } }, {}, 0)
      .posting.description === note);
}

console.log(`\nvisatraveldates: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
