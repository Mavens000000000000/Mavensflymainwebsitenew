// The Summary of a quotation, as the page behind Copy link says it.
//
// functions/quotation-summary.js works out the figures of the bars from the
// saved quotation; lib/features/admin/quotation/document/quotation_summary.dart
// does the same for the customer's paper and the console. Both are held to one
// table, tool/rules/fixtures/quotation-summary.json (the console's side:
// test/quotation_summary_test.dart).
//
// Then the page itself: every figure stands once, each in a bar of its own,
// and the rate once under them.
//
// No network, no token anywhere. Made-up people and hotels only.

import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { quotationSummary } = require('../../functions/quotation-summary.js');
const { buildShareModel, renderShareHtml } = require('../../functions/quotation-share.js');

let pass = 0;
let fail = 0;
function check(name, cond, extra = '') {
  if (cond) {
    pass++;
    console.log(`  ok — ${name}`);
  } else {
    fail++;
    console.log(`  FAIL — ${name} ${extra}`);
  }
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const count = (text, part) => text.split(part).length - 1;

const { cases } = JSON.parse(readFileSync(
  fileURLToPath(new URL('./fixtures/quotation-summary.json', import.meta.url)), 'utf8'));
check('the table is there', cases.length >= 26, String(cases.length));

/** The bars of a page: [label, figure] each, in the order they stand. */
const barsOf = (html) => [...html.matchAll(/<div class="bar"><span>(.*?)<\/span><strong>(.*?)<\/strong><\/div>/g)]
  .map((m) => [m[1].replaceAll('&nbsp;', ' '), m[2]]);

for (const c of cases) {
  const s = quotationSummary(c.doc);
  check(`${c.about}: the figures`, same(s.bars, c.bars), JSON.stringify(s.bars));
  check(`${c.about}: the rate`, s.rate === c.rate, s.rate);
  const html = renderShareHtml(buildShareModel(c.doc, c.doc.number));
  check(`${c.about}: the page has these bars and no other`, same(barsOf(html), c.bars), JSON.stringify(barsOf(html)));
  check(`${c.about}: every amount stands once`, c.bars.every(([, v]) => count(html, `>${v}<`) === c.bars.filter(([, x]) => x === v).length));
  check(`${c.about}: the rate is said once, or not at all`,
    count(html, '1 SAR = ') === (c.rate ? 1 : 0) && (!c.rate || html.includes(`Exchange rate: ${c.rate}<`)));
}

// What the table cannot hold, because the console cannot save it.
const bare = { netTotalPkr: 90000, totalsSource: 'client', totalPax: 3 };
check('only a total saved, no lines: the total and nothing guessed',
  same(quotationSummary(bare), { bars: [['Total amount', 'PKR 90,000']], rate: '' }));
check('a rate of nought: rupees only',
  same(quotationSummary({ ...cases[0].doc, quotation: { ...cases[0].doc.quotation, pricing: { roe: 0 } } }).bars,
    cases[0].bars.slice(0, 2)));
check('nothing at all does not throw', same(quotationSummary(undefined).bars, [['Total amount', 'PKR 0']]));
check('dates of the database are read as days too',
  same(quotationSummary({ netTotalPkr: 76000, quotation: { trip: { adults: 2 }, pricing: { roe: 76 }, lines: { hotels: [
    { hotel: 'Imaginary Inn Makkah', rooms: 1, basis: 'Per Room', rateSar: 500,
      checkIn: { toDate: () => new Date(Date.UTC(2027, 1, 10)) }, checkOut: { toDate: () => new Date(Date.UTC(2027, 1, 12)) } }] } } }).bars[2],
  ['Total in SAR', 'SAR 1,000']));

// The page around the bars.
const paid = { ...cases[0].doc, paymentReceivedPkr: 300000, remainingPkr: 950000, status: 'Sent', date: '2026-12-23' };
const html = renderShareHtml(buildShareModel(paid, paid.number));
check('received and remaining still stand, in the same money words',
  html.includes('<span>Received</span><strong>PKR 300,000</strong>') &&
  html.includes('<span>Remaining</span><strong>PKR 950,000</strong>'), html);
check('one money word on the page: PKR, never Rs beside it', !/>Rs /.test(html));
check('the heading of the block', html.includes('<h2>Summary</h2>'));
check('a quotation without a total says so, with no bar of nought',
  (() => {
    const h = renderShareHtml(buildShareModel({ number: 'Q', quotation: { pricing: {}, lines: {} } }, 'Q'));
    return h.includes('To be confirmed') && !h.includes('PKR 0');
  })());
const flat = JSON.stringify(buildShareModel(paid, paid.number));
check('no line rate, no contact and no saved pricing travels to the page',
  !flat.includes('rateSar') && !flat.includes('"roe"') && !flat.includes('discount'), flat);

console.log(`\nquotationsummary: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
