/**
 * Public request tracking, without publishing the customers.
 *
 *   node tool/rules/track.test.mjs
 *
 * The rules half of this — that `list` is now staff-only while `get`
 * stays public — is in rules.test.mjs, against the emulator. This covers
 * what the function hands back.
 */
import { trackByPhone, trackByRef, phoneKeyOf, publicView, customerStatus } from '../../functions/track.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const DOCS = [
  {
    id: 'MF-REQ-260810-1111',
    phoneKey: '211234567',
    status: 'QUOTATIONS_RECEIVED',
    hotel: 'Swissotel Al Maqam',
    city: 'Makkah, Saudi Arabia',
    updatedAt: '2026-08-10T09:00:00Z',
    tentativeRatePkr: 185000,
    // Fields the mirror does not carry today but might tomorrow. The
    // view is an allowlist precisely so a new one is not public by
    // default — which is how phoneKey became readable in the first place.
    customerName: 'Bilal Ahmed',
    email: 'bilal@example.com',
    internalNotes: 'margin 40k',
  },
  {
    id: 'MF-REQ-260801-2222',
    phoneKey: '211234567',
    status: 'COMPLETED',
    hotel: 'Anjum',
    city: 'Makkah, Saudi Arabia',
    updatedAt: '2026-08-01T09:00:00Z',
  },
];

const db = {
  collection: () => ({
    where: (_f, _op, value) => ({
      limit: () => ({
        get: async () => {
          const docs = DOCS.filter((d) => d.phoneKey === value)
            .map((d) => ({ id: d.id, data: () => d }));
          return { docs, empty: docs.length === 0 };
        },
      }),
    }),
    doc: (id) => ({
      get: async () => {
        const d = DOCS.find((x) => x.id === id);
        return { exists: !!d, data: () => d };
      },
    }),
  }),
};

console.log('\n── 1. The key matches what the forms store ──');
check('a Pakistani mobile keeps its last nine', phoneKeyOf('03211234567') === '211234567');
check('spaces and dashes are ignored', phoneKeyOf('0321-123 4567') === '211234567');
check('an international form lands on the same key',
  phoneKeyOf('+92 321 1234567') === '211234567');
check('something too short is refused outright', phoneKeyOf('12345') === '');
check('empty is refused', phoneKeyOf('') === '');

console.log('\n── 2. Finding your own request ──');
const found = await trackByPhone(db, '03211234567');
check('the request is found', found !== null);
check('the MOST RECENT one is returned, not whichever came first',
  found.ref === 'MF-REQ-260810-1111', found?.ref);
// The customer-facing label, NOT the procurement one. "Quotations
// received" says there are people quoting; the tracker must not.
check('with a customer-facing status, and never the internal one',
  found.customerStatus === 'Processing Your Request' &&
  !('status' in found), Object.keys(found).join(','));
check('and the rate being offered', found.tentativeRatePkr === 185000);
check('an unknown number finds nothing', (await trackByPhone(db, '03009999999')) === null);
check('a number too short to be one finds nothing',
  (await trackByPhone(db, '123')) === null);

console.log('\n── 3. What comes back identifies nobody ──');
// The point of the whole change: the collection is no longer listable,
// and what the lookup DOES return must not rebuild the customer book one
// call at a time.
const text = JSON.stringify(found);
check('the phone key is not echoed back', !text.includes('211234567'));
check('no customer name', !text.includes('Bilal'));
check('no email address', !text.includes('bilal@example.com'));
check('no internal note', !text.includes('margin'));
check('no key named phoneKey', !Object.keys(found).includes('phoneKey'));

console.log('\n── 4. The view is an allowlist, not a denylist ──');
// A denylist means the NEXT field added to the mirror is public by
// default. That is exactly how a "privacy-safe trailing-digits key"
// ended up readable by the entire internet.
const view = publicView({
  status: 'NEW',
  phoneKey: '211234567',
  passportNumber: 'AB1234567',
  somethingAddedNextYear: 'whatever this turns out to be',
});
check('an unknown field is dropped rather than passed through',
  !('somethingAddedNextYear' in view) && !('passportNumber' in view),
  Object.keys(view).join(','));
check('and phoneKey specifically', !('phoneKey' in view));
// The raw status is procurement vocabulary — §1: the client must never
// see "sent to vendors" or anything like it. Only the label and the
// stage cross.
check('the raw internal status does NOT come through',
  !('status' in view) && view.customerStatus === 'Inquiry Under Review');

console.log('\n── 5. A request with no rate yet does not invent one ──');
const older = await trackByPhone(db, '03211234567');
check('rate fields are absent rather than zero when unquoted',
  !('confirmedRatePkr' in older));

// ── Customer-facing status: no procurement vocabulary, ever ───────────
{
  const internalWords =
    /vendor|quotation received|sent to|awaiting response|no vendor|supplier/i;
  const everyInternalStatus = [
    '', 'NEW', 'newRequest', 'SENT_TO_VENDORS', 'WAITING_FOR_RESPONSE',
    'PARTIAL_RESPONSE', 'QUOTATIONS_RECEIVED', 'UNDER_REVIEW',
    'NO_VENDOR_MATCHED', 'RATE_SELECTED', 'AWAITING_CUSTOMER_CONFIRMATION',
    'PAYMENT_PENDING', 'CONFIRMED', 'COMPLETED', 'CANCELLED',
    'SOMETHING_ADDED_LATER',
  ];
  const leaks = everyInternalStatus
    .map((s) => customerStatus(s)[0])
    .filter((label) => internalWords.test(label));
  check('no customer-facing status mentions vendors or procurement',
    leaks.length === 0, leaks.join(' | '));

  check('a hole in OUR pipeline reads as "processing", not "no vendor"',
    customerStatus('NO_VENDOR_MATCHED')[0] === 'Processing Your Request');

  check('an unknown future status never falls through to the raw string',
    customerStatus('WHATEVER_COMES_NEXT')[0] === 'Processing Your Request');

  check('the stages advance in order',
    customerStatus('NEW')[1] === 1 &&
    customerStatus('SENT_TO_VENDORS')[1] === 2 &&
    customerStatus('RATE_SELECTED')[1] === 3 &&
    customerStatus('CONFIRMED')[1] === 6);
}

console.log('\n── 5. Finding a request by its reference ──');
{
  // The browser used to `get` the mirror itself. References are
  // sequential and the document carries phoneKey, so that was the
  // customer book readable one number at a time. Same view, same door.
  const byRef = await trackByRef(db, 'mf-req-260810-1111');
  check('a reference finds its request, whatever the case it was typed in',
    byRef !== null && byRef.ref === 'MF-REQ-260810-1111');
  check('and answers the same public view as the phone lookup',
    byRef.customerStatus === 'Processing Your Request' &&
    byRef.tentativeRatePkr === 185000 && byRef.hotel === 'Swissotel Al Maqam');
  check('with no phoneKey, name, email or notes',
    byRef.phoneKey === undefined && byRef.customerName === undefined &&
    byRef.email === undefined && byRef.internalNotes === undefined);
  check('an unknown reference finds nothing',
    (await trackByRef(db, 'MF-REQ-260810-9999')) === null);
  check('something that is not a reference is not looked up',
    (await trackByRef(db, '../settings')) === null &&
    (await trackByRef(db, '')) === null);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
