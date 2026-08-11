/**
 * Quiet hours and the notify-on-quote default chain.
 *
 *   node tool/rules/notifypolicy.test.mjs
 *
 * The window that matters crosses midnight (22 → 8, Pakistan time), and
 * that is exactly the case `from <= h && h < to` gets wrong — so it is
 * the case pinned here, on both sides of both boundaries.
 */
import { inQuietHours, quietHoursEndMs, shouldNotifyOnQuote, pktHour }
  from '../../functions/notify-policy.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

/** UTC timestamp whose Pakistan hour is `h`. */
const atPkt = (h) => Date.UTC(2026, 7, 11, (h - 5 + 24) % 24, 30);

console.log('\n── quiet hours across midnight (22 → 8 PKT) ──');
const night = { quietFrom: 22, quietTo: 8 };
check('02:30 is quiet', inQuietHours(night, atPkt(2)));
check('23:30 is quiet', inQuietHours(night, atPkt(23)));
check('22:30 is quiet — from-boundary inclusive', inQuietHours(night, atPkt(22)));
check('07:30 is quiet', inQuietHours(night, atPkt(7)));
check('08:30 is NOT — to-boundary exclusive', !inQuietHours(night, atPkt(8)));
check('14:30 is NOT', !inQuietHours(night, atPkt(14)));
check('21:30 is NOT', !inQuietHours(night, atPkt(21)));

console.log('\n── a daytime window (13 → 17) does not wrap ──');
const siesta = { quietFrom: 13, quietTo: 17 };
check('14:30 is quiet', inQuietHours(siesta, atPkt(14)));
check('12:30 is not', !inQuietHours(siesta, atPkt(12)));
check('18:30 is not', !inQuietHours(siesta, atPkt(18)));

console.log('\n── off means off ──');
check('no settings → never quiet', !inQuietHours({}, atPkt(3)));
check('equal from/to → never quiet',
  !inQuietHours({ quietFrom: 8, quietTo: 8 }, atPkt(8)));
check('non-numeric junk → never quiet',
  !inQuietHours({ quietFrom: 'ten', quietTo: 'six' }, atPkt(3)));

console.log('\n── the release time ──');
const held = quietHoursEndMs(night, atPkt(2));
check('a 02:30 message releases at 08:00 PKT the same day',
  pktHour(held) === 8 && held > atPkt(2),
  new Date(held).toISOString());
const held2 = quietHoursEndMs(night, atPkt(23));
check('a 23:30 message releases at 08:00 PKT the NEXT day',
  pktHour(held2) === 8 && held2 - atPkt(23) < 10 * 3600000
    && held2 - atPkt(23) > 7 * 3600000,
  new Date(held2).toISOString());
check('outside quiet hours the release time is now',
  quietHoursEndMs(night, atPkt(14)) === atPkt(14));

console.log('\n── who gets told when a vendor quotes ──');
check('vendor override ON beats global off',
  shouldNotifyOnQuote({ notifyOnQuote: true }, { notifyOnQuote: false }));
check('vendor override OFF beats global on',
  !shouldNotifyOnQuote({ notifyOnQuote: false }, { notifyOnQuote: true }));
check('no override → global on applies',
  shouldNotifyOnQuote({}, { notifyOnQuote: true }));
check('no override, no global → silence',
  !shouldNotifyOnQuote({}, {}));

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
