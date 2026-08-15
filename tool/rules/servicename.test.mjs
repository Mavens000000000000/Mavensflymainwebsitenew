// The Service column must name the SERVICE.
//
// ── THE LIVE DEFECT ────────────────────────────────────────────────────
//
// MF-REQ-20260815-9543 reached its supplier with a Service column
// reading "saudi-promo-tickets". That is a URL slug — the id of a
// campaign landing page — and it got there because a campaign's display
// name defaulted to its own id when the campaign document had no `name`
// field, and the campaign's name then overwrote the service's name on
// the row.
//
// Two facts were being squeezed into one column. A request from a
// promotional page is still an air ticket; which campaign it arrived
// through is a separate thing a supplier may reasonably want to see, and
// it now has a column of its own.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { gatewayRow, serviceDisplayName } =
  require('../../functions/vendor-row.js');
const { COMMON_REQUEST_COLUMNS } = require('../../functions/sheet-model.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const REQ = {
  kind: 'procurement',
  number: 'MF-REQ-20260815-9543',
  campaignId: 'saudi-promo-tickets',
  details: { from: 'Lahore', to: 'Jeddah', tripType: 'Round Trip',
    departDate: '2026-08-25', returnDate: '2026-09-02', adults: 2,
    children: 1, infants: 1, cabin: 'Economy' },
};

console.log('\nservice name — a slug is an address, not a name');

check('a campaign slug is never used as the service name',
  serviceDisplayName('flight', { name: 'saudi-promo-tickets' }) !==
    'saudi-promo-tickets',
  serviceDisplayName('flight', { name: 'saudi-promo-tickets' }));
check('it falls back to the service\'s own label',
  serviceDisplayName('flight', { name: 'saudi-promo-tickets' }) ===
    'Air ticket',
  serviceDisplayName('flight', { name: 'saudi-promo-tickets' }));
check('a real registry name is still honoured',
  serviceDisplayName('flight', { name: 'Air Ticketing' }) ===
    'Air Ticketing');
// A one-word lowercase value is a plausible service name ("flights"),
// and refusing it would be worse than the bug.
check('a single lowercase word is NOT treated as a slug',
  serviceDisplayName('flight', { name: 'flights' }) === 'flights');
check('a column header is still refused, as before',
  serviceDisplayName('flight', { name: 'Service' }) === 'Air ticket');

console.log('\nservice name — on the actual row');

{
  // The shape the fan-out builds for a campaign request: the SERVICE
  // registry entry's name, plus the campaign carried alongside.
  const gr = gatewayRow('flight', REQ,
    { name: 'Air tickets', campaignName: 'SAUDIA Promo 2026', slaHours: 24 });
  check('Service says the service',
    gr.row['Service'] === 'Air tickets', gr.row['Service']);
  check('Campaign says the campaign',
    gr.row['Campaign'] === 'SAUDIA Promo 2026', gr.row['Campaign']);
  check('the slug appears in neither',
    !JSON.stringify(gr.row).includes('saudi-promo-tickets'));
}
{
  // The regression itself: a campaign whose name was never set. This is
  // exactly the state MF-REQ-20260815-9543 was fanned out in.
  const gr = gatewayRow('flight', REQ,
    { name: 'Air tickets', campaignName: '', slaHours: 24 });
  check('an unnamed campaign leaves Service alone',
    gr.row['Service'] === 'Air tickets', gr.row['Service']);
  check('and leaves Campaign empty rather than inventing a name',
    gr.row['Campaign'] === '', JSON.stringify(gr.row['Campaign']));
}
{
  const gr = gatewayRow('flight',
    { ...REQ, campaignId: '', campaign: '' },
    { name: 'Air tickets', slaHours: 24 });
  check('a non-campaign request has an empty Campaign column',
    gr.row['Campaign'] === '');
}

console.log('\nservice name — the columns exist where they should');

check('Campaign is one of the common request columns',
  COMMON_REQUEST_COLUMNS.includes('Campaign'));
check('it sits beside Service, not inside it',
  COMMON_REQUEST_COLUMNS.indexOf('Campaign') ===
    COMMON_REQUEST_COLUMNS.indexOf('Service') + 1,
  COMMON_REQUEST_COLUMNS.join('|'));

console.log('\nservice name — repairing a row must not re-notify');

{
  const src = require('node:fs')
    .readFileSync(new URL('../../functions/request-fanout.js', import.meta.url),
      'utf8');
  const fn = /async function repairRequestRows[\s\S]*?\n\}\n/.exec(src);
  check('repairRequestRows exists', !!fn);
  // The whole reason it is a separate function: a resend would WhatsApp
  // every supplier again to correct a label.
  check('it sends no WhatsApp', fn && !/sendWhatsApp/.test(fn[0]));
  check('it writes no vendor message', fn && !/vendorMessages/.test(fn[0]));
  check('it only ever calls appendRequest',
    fn && (fn[0].match(/action: "(\w+)"/g) || [])
      .every((a) => a === 'action: "appendRequest"'),
    fn && (fn[0].match(/action: "(\w+)"/g) || []).join(','));
  check('it targets only the vendors the request actually went to',
    fn && /requestFanout/.test(fn[0]));
}

console.log(`\nservicename: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
