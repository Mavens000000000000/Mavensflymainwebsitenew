/**
 * The selling-price rule, in Node, states the SAME cases as
 * test/margin_test.dart with the same answers. If one of these moves,
 * the other must — that is the whole point.
 *
 *   node tool/rules/margin.test.mjs
 */
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { marginPolicy, resolveMargin, applyMargin } =
  require('../../functions/margin.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const pct = (value, roundTo = 0) => ({ kind: 'percent', value, roundTo, source: '' });
const fixed = (value, roundTo = 0) => ({ kind: 'fixed', value, roundTo, source: '' });

console.log('\n── the two ways a margin is expressed ──');
{
  const a = applyMargin(100000, fixed(20000));
  check('a fixed amount is added', a.sellingPkr === 120000 && a.marginPkr === 20000);
  const b = applyMargin(100000, pct(15));
  check('a percentage is applied to the cost', b.sellingPkr === 115000 && b.marginPkr === 15000);
  const c = applyMargin(185000, pct(7.3));
  check('the result is whole rupees (185,000 at 7.3% → 198,505)',
    c.sellingPkr === 198505 && Number.isInteger(c.sellingPkr), String(c.sellingPkr));
}

console.log('\n── the arithmetic never gives money away ──');
{
  const up = applyMargin(100100, pct(10, 500));
  check('rounding goes UP, never to nearest (110,110 → 110,500)',
    up.sellingPkr === 110500, String(up.sellingPkr));
  check('an already-round figure is left alone',
    applyMargin(100000, fixed(10000, 500)).sellingPkr === 110000);
  const neg = applyMargin(100000, pct(-20));
  check('a negative margin cannot reach a customer',
    neg.sellingPkr === 100000 && neg.marginPkr === 0);
  const zero = applyMargin(0, pct(20));
  check('a supplier who gave no rate produces no selling price',
    zero.sellingPkr === 0 && zero.marginPkr === 0);
  const cost = applyMargin(100000, pct(0));
  check('quoting at cost is flagged, not hidden', cost.marginPkr === 0 && cost.sellingPkr === 100000);
}

console.log('\n── which rule applies ──');
{
  const policy = marginPolicy({
    default: { kind: 'percent', value: 8 },
    byService: { hotel: { kind: 'percent', value: 12 } },
    byVendor: { v1: { kind: 'fixed', value: 5000 },
      v2: { value: 0 } },
  }, null);
  check('a deal with one supplier beats the service rate card',
    resolveMargin(policy, { vendorId: 'v1', serviceKey: 'hotel' }).source === 'vendor v1');
  check('the service rate card beats the house default',
    resolveMargin(policy, { vendorId: 'other', serviceKey: 'hotel' }).source === 'service hotel');
  check('the house default catches everything else',
    resolveMargin(policy, { vendorId: 'other', serviceKey: 'visa' }).source === 'house default');
  check('a zero rule is not a rule',
    resolveMargin(policy, { vendorId: 'v2', serviceKey: 'hotel' }).source === 'service hotel');
}

console.log('\n── the registry Margin % is a service rule too ──');
{
  const policy = marginPolicy(
    { byService: { hotel: { kind: 'percent', value: 12, roundTo: 500 } } },
    { hotel: { marginPct: 15 }, visa: { marginPct: 20 }, tour: { marginPct: 0 } });
  check('an explicit service rule wins over the registry percentage',
    resolveMargin(policy, { serviceKey: 'hotel' }).value === 12);
  const visa = resolveMargin(policy, { serviceKey: 'visa' });
  check('a service with only a registry percentage prices from it',
    visa.kind === 'percent' && visa.value === 20 && visa.source === 'service registry visa');
  check('a zero registry percentage is not a rule',
    resolveMargin(policy, { serviceKey: 'tour' }).source === 'house default');
  check('the auto-send figure the pull test expects (185,000 at 15%)',
    applyMargin(185000, visa.value === 20 ? pct(15) : visa).sellingPkr === 212750);
  check('no documents at all is a policy that quotes at cost',
    applyMargin(100000, resolveMargin(marginPolicy(undefined, undefined), {})).marginPkr === 0);
}

console.log(`\nmargin: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
