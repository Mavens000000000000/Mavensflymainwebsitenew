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
check('the table is there', cases.length >= 40, String(cases.length));

/** The bars of a page: [label, figure] each, in the order they stand. */
const barsOf = (html) => [...html.matchAll(/<div class="bar"><span(?: class="long")?>(.*?)<\/span><strong>(.*?)<\/strong><\/div>/g)]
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
check('"(9 travellers)" and "in SAR" are never torn apart where a line ends',
  (() => {
    const c = cases.find(({ bars }) => bars.some(([name]) => name === 'Average per person in SAR'));
    const h = renderShareHtml(buildShareModel(c.doc, c.doc.number));
    return h.includes('(9&nbsp;travellers)') && h.includes('Average per person in&nbsp;SAR<') && h.includes('>Total in&nbsp;SAR<');
  })());
// How the bars look, read from the page's own style: what the owner asked for
// (his blue, white and bold, every figure of one size), and that no digit is
// ever lost. On a phone held narrow or enlarged the figure used to run out of
// its bar, white on white; now it takes a line of its own under its name.
const css = (/<style>(.*?)<\/style>/s.exec(html) || ['', ''])[1].replace(/@media[^{]*\{(?:[^{}]*\{[^{}]*\})*\}/g, '');
/** Everything the page says of `selector`, the last word winning. */
const styleOf = (selector) => Object.fromEntries([...css.matchAll(/([^{}]+)\{([^{}]*)\}/g)]
  .filter(([, who]) => who.split(',').some((w) => w.trim() === selector))
  .flatMap(([, , said]) => said.split(';').filter(Boolean).map((d) => {
    const at = d.indexOf(':');
    return [d.slice(0, at).trim(), d.slice(at + 1).trim()];
  })));
const look = styleOf('.bar'), name = styleOf('.bar span'), figure = styleOf('.bar strong');
check('a bar is the blue of the logo, its letters white and bold',
  look.background === '#102748' && look.color === '#fff' && Number(look['font-weight']) >= 700, JSON.stringify(look));
check('the name and the figure are one letter and one size, and not a small one',
  figure.font === 'inherit' && parseFloat(look['font-size']) >= 1 && !('font-size' in name) && !('font' in name) &&
  !('font-size' in figure) && !('color' in name) && !('color' in figure) && !/class="bar"[^>]* style=/.test(html),
  JSON.stringify([look, name, figure]));
check('a figure too wide for the place beside its name goes under it, whole',
  look.display === 'flex' && look['flex-wrap'] === 'wrap' && figure.flex === 'none' && figure['max-width'] === '100%',
  JSON.stringify([look, figure]));
check('the figures end at one edge, beside the name and under it', figure['margin-left'] === 'auto', JSON.stringify(figure));
check('the name gives way, and is not pushed out of the bar', /^1 1 /.test(name.flex || '') && !('white-space' in name) &&
  !('min-width' in name && name['min-width'] !== '0'), JSON.stringify(name));
const flat = JSON.stringify(buildShareModel(paid, paid.number));
check('no line rate, no contact and no saved pricing travels to the page',
  !flat.includes('rateSar') && !flat.includes('"roe"') && !flat.includes('discount'), flat);

console.log(`\nquotationsummary: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
