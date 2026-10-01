// A phone number the forms accept is a phone number WhatsApp can reach.
//
// A customer who follows the "+92 3XX XXXXXXX" hint and leaves off the
// prefix types ten digits. The flight, marketing and booking forms said
// that was valid; normalizePhone prepended "+" alone — "+3001234567" —
// and Twilio rejected it (21211). The quotation WhatsApp never arrived
// and every retry failed the same way. The hotel and service forms let
// "+92 300" through (seven characters), which normalised to nothing.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
const require = createRequire(import.meta.url);
const { normalizePhone } = require('../../functions/twilio.js');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

console.log('\n1. every way a Pakistani customer writes their number');
check('local form', normalizePhone('0300 1234567') === '+923001234567');
check('without the leading zero', normalizePhone('300 1234567') === '+923001234567',
  normalizePhone('300 1234567'));
check('international with plus', normalizePhone('+92 300 1234567') === '+923001234567');
check('international with 00', normalizePhone('0092 300 1234567') === '+923001234567');
check('country code, no plus', normalizePhone('92 300 1234567') === '+923001234567');
check('a Saudi number is left as the Saudi number',
  normalizePhone('+966 50 123 4567') === '+966501234567');
check('seven digits is not a number', normalizePhone('+92 300') === null);
check('empty is nothing', normalizePhone('') === null);

console.log('\n2. the public forms ask for a whole number');
{
  const hotel = read('lib/features/hotels/hotel_request.dart');
  const svc = read('lib/features/procurement/service_request.dart');
  const ten = /replaceAll\(RegExp\(r'\[\^0-9\]'\), ''\)\.length < 10/;
  check('the hotel form wants ten digits', ten.test(hotel));
  check('and so does the service form', ten.test(svc));
  check('neither accepts seven characters any more',
    !/_phone\.text\.trim\(\)\.length < 7/.test(hotel) &&
    !/_phone\.text\.trim\(\)\.length < 7/.test(svc));
}

console.log('\n3. the booking confirmation quotes the reference staff use');
{
  const screen = read('lib/features/booking/booking_screen.dart');
  check('the screen keeps the booking\'s requestRef',
    /_confirmedRef = booking\.requestRef;/.test(screen));
  check('and shows THAT, not eight characters of a Firestore id',
    /Text\('Reference: \$reference',/.test(screen) &&
    !/bookingId\.substring\(0, 8\)\.toUpperCase\(\)/.test(screen));
  check('the WhatsApp opener and the PDF carry the same reference',
    /'\$reference for "\$\{package\.title\}"\.'/.test(screen) &&
    /reference: reference,/.test(screen));
}

console.log(`\n  ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
