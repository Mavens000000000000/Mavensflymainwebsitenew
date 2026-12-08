// "MavensFLY Confirmed Booking Data" — one row per booking, forever.
//
// The brief puts one requirement in capitals and everything else is
// downstream of it: NO DUPLICATE ROWS. So most of what follows is that
// one property attacked from every direction a duplicate has ever
// actually arrived from in this codebase — a retry, a re-sync, a
// process restart, a second desk pressing save, and a mirror that
// triggers itself.
//
// The rest is the contract between the two engines: the column list in
// functions/booking-mirror.js and the one in the Gateway are pinned
// against each other byte for byte, because a mirror whose two halves
// disagree writes every value one cell to the left.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { loadGateway } from './gs-sandbox.mjs';

const require = createRequire(import.meta.url);
const bm = require('../../functions/booking-mirror.js');
const {
  BOOKING_COLUMNS, SERVICE_COLUMNS, bookingRow, serviceRows,
  mirrorBooking, needsMirror, syncBookingToSheet, runBookingMirrorHeal,
  SERVICE_LABELS, bookingServiceViews,
} = bm;

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

let pass = 0; let fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const NOW = new Date('2026-08-22T09:00:00Z');

const booking = (over = {}) => ({
  number: 'MF-BKG-260822-0001',
  stage: 'confirmed',
  customerName: 'Ayesha Khan',
  phone: '+923001234567',
  email: 'ayesha@example.com',
  dept: 'umrah',
  assignedTo: 'zeeshan@mavensfly.dev',
  requestRef: 'MF-REQ-260822-0044',
  invoiceNumber: 'MF-INV-260822-0007',
  createdAt: '2026-08-22T04:00:00.000Z',
  updatedAt: '2026-08-22T08:00:00.000Z',
  travelStartAt: '2026-10-01T22:00:00.000Z',
  travelEndAt: '2026-10-15T06:00:00.000Z',
  components: [
    { id: 'f1', kind: 'flight', status: 'confirmed', supplierRef: 'XKPQ7Z',
      supplierName: 'Saudia', pax: 4, costPkr: 900000, sellPkr: 1080000,
      startAt: '2026-10-01T22:00:00.000Z',
      endAt: '2026-10-15T06:00:00.000Z',
      deadlines: [{ kind: 'ticketing', at: '2026-08-25T18:00:00.000Z' }],
      fields: { airline: 'Saudia', flightNo: 'SV-733' } },
    { id: 'h1', kind: 'hotel', status: 'requested', pax: 4,
      costPkr: 320000, sellPkr: 400000,
      startAt: '2026-10-02T00:00:00.000Z',
      endAt: '2026-10-07T00:00:00.000Z',
      fields: { hotelName: 'Swissotel Al Maqam', city: 'Makkah' } },
  ],
  tasks: [
    { code: 'issue', state: 'pending', blocking: true,
      dueAt: '2026-09-28T00:00:00.000Z' },
  ],
  ...over,
});

console.log('\nA. the two engines agree on the columns');
{
  const rig = loadGateway({ drive: {} });
  check('BOOKING_COLUMNS matches the Gateway byte for byte',
    rig.gw.BOOKING_SHEET_COLUMNS.join('|') === BOOKING_COLUMNS.join('|'),
    'a mismatch writes every value one cell to the left');
  check('SERVICE_COLUMNS matches too',
    rig.gw.BOOKING_SERVICE_COLUMNS.join('|') === SERVICE_COLUMNS.join('|'));
  check('every column the row builder emits exists in the contract',
    Object.keys(bookingRow(booking(), { now: NOW }))
      .every((k) => BOOKING_COLUMNS.includes(k)));
  check('and every service column too',
    serviceRows(booking(), { now: NOW })
      .every((r) => Object.keys(r)
        .every((k) => SERVICE_COLUMNS.includes(k))));
  check('Internal Remarks is in the contract and never emitted',
    BOOKING_COLUMNS.includes('Internal Remarks') &&
    !('Internal Remarks' in bookingRow(booking(), { now: NOW })),
    'the team owns that column');
}

console.log('\nB. the row says what the owner needs to sort by');
{
  const row = bookingRow(booking(), { now: NOW });
  check('the booking id is the key', row['Booking ID'] ===
    'MF-BKG-260822-0001');
  check('status is the human label, not the enum id',
    row.Status === 'Confirmed');
  check('services are summarised, not listed twice',
    row.Services === 'Air ticket, Hotel');
  check('money adds the legs up',
    row['Selling (PKR)'] === '1480000' &&
    row['Cost (PKR)'] === '1220000' &&
    row['Margin (PKR)'] === '260000' && row['Margin %'] === '18%');
  // A cost that belongs to no leg — a courier, a bank charge, the
  // correction when a supplier's final invoice disagreed with its quote.
  // Dart's ConfirmedBooking.costPkr counts these; if the mirror did not,
  // the register's Margin column would quietly disagree with the console
  // and there would be no error to catch it.
  const withExtras = bookingRow(booking({
    otherCosts: [
      { description: 'Courier', vendor: 'TCS', amountPkr: 2000 },
      { description: 'Supplier correction', amountPkr: -500 },
      { description: 'Not a number', amountPkr: 'oops' },
    ],
  }), { now: NOW });
  check('costs that belong to no leg still reach the register',
    withExtras['Cost (PKR)'] === '1221500' &&
    withExtras['Margin (PKR)'] === '258500',
    `${withExtras['Cost (PKR)']} / ${withExtras['Margin (PKR)']}`);
  check('a cost line with no number is ignored, not counted as NaN',
    withExtras['Margin %'] === '17%', withExtras['Margin %']);

  check('dates are ISO days — sortable text no locale can re-render',
    // 22:00Z is 03:00 PKT on the 2nd — the owner's calendar, not UTC's.
    row['Travel Start'] === '2026-10-02' &&
    row['Travel End'] === '2026-10-15',
    'the "17 aug." lesson');
  check('derived month columns are there to pivot on',
    row['Travel Month'] === '2026-10' && row['Booked Month'] === '2026-08');
  // 22 Aug 14:00 PKT to 2 Oct 03:00 PKT: 41 days on the calendar Travel
  // Start is written on. The UTC calendar said 40.
  check('days to travel counts down', row['Days To Travel'] === '41',
    row['Days To Travel']);
  check('the unconfirmed hotel is counted, and readiness says No',
    row['Awaiting Supplier'] === '1' && row['Travel Ready'] === 'No');
  check('the next deadline is a PKT display string',
    /25 Aug 2026/.test(row['Next Deadline']), row['Next Deadline']);
  check('a live booking has no cancellation columns filled',
    row['Cancelled On'] === '' && row['Refund Due (PKR)'] === '');
}

console.log('\nB2. days to travel is counted on the Pakistan calendar');
{
  // The console stores a date picked without an hour as LOCAL midnight:
  // "10 Dec" on a Lahore computer is 2026-12-09T19:00Z. Travel Start
  // already reads that as 10 Dec. The count beside it cut both ends on
  // the UTC calendar, so the owner read "1 day" for a departure two
  // days off — from 05:00 Lahore time until midnight, every day.
  const lahore = (day, clock) => new Date(`${day}T${clock}:00+05:00`);
  const days = (travelStartAt, now) =>
    bookingRow(booking({ travelStartAt }), { now })['Days To Travel'];
  const DEC_10 = '2026-12-09T19:00:00.000Z';

  const afternoon = bookingRow(booking({ travelStartAt: DEC_10 }),
    { now: lahore('2026-12-08', '14:00') });
  check('a bare date two days off reads 2 in the afternoon',
    afternoon['Travel Start'] === '2026-12-10' &&
    afternoon['Days To Travel'] === '2', afternoon['Days To Travel']);
  check('and the same at 01:30 and at 23:59 — one Lahore day, one count',
    days(DEC_10, lahore('2026-12-08', '01:30')) === '2' &&
    days(DEC_10, lahore('2026-12-08', '23:59')) === '2',
    `${days(DEC_10, lahore('2026-12-08', '01:30'))} / ` +
    `${days(DEC_10, lahore('2026-12-08', '23:59'))}`);
  check('on the day itself it reads 0, not -1',
    days(DEC_10, lahore('2026-12-10', '09:00')) === '0',
    days(DEC_10, lahore('2026-12-10', '09:00')));
  // 02:30 on the 10th in Lahore is 21:30Z on the 9th.
  check('a 02:30 night flight counts from its Lahore day',
    days('2026-12-09T21:30:00.000Z', lahore('2026-12-08', '14:00')) === '2',
    days('2026-12-09T21:30:00.000Z', lahore('2026-12-08', '14:00')));
  // The other direction: before 05:00 it was "now" that sat a day back.
  check('a 15:30 flight read at 01:30 is not a day long',
    days('2026-12-10T10:30:00.000Z', lahore('2026-12-08', '01:30')) === '2',
    days('2026-12-10T10:30:00.000Z', lahore('2026-12-08', '01:30')));
  check('the last day of the year is 23 days from 8 December',
    days('2026-12-30T19:00:00.000Z', lahore('2026-12-08', '14:00')) === '23',
    days('2026-12-30T19:00:00.000Z', lahore('2026-12-08', '14:00')));
  check('and 1 January is tomorrow on 31 December',
    days('2026-12-31T19:00:00.000Z', lahore('2026-12-31', '14:00')) === '1',
    days('2026-12-31T19:00:00.000Z', lahore('2026-12-31', '14:00')));
  check('negative once it is past, blank when there is no date',
    days('2026-12-06T19:00:00.000Z', lahore('2026-12-08', '14:00')) === '-1' &&
    days('', lahore('2026-12-08', '14:00')) === '',
    days('2026-12-06T19:00:00.000Z', lahore('2026-12-08', '14:00')));
}

console.log('\nC. a cancelled booking stops counting down and starts owing');
{
  const row = bookingRow(booking({
    stage: 'cancelled',
    cancellation: { at: '2026-08-22T06:00:00.000Z', by: 'z@m.dev',
      reason: 'Visa refused', penaltyPkr: 140000, refundDuePkr: 460000 },
  }), { now: NOW });
  check('the status colours it', row.Status === 'Cancelled');
  check('days to travel is blank — nobody is going',
    row['Days To Travel'] === '' && row['Next Deadline'] === '');
  check('the refund position is explicit',
    row['Refund Due (PKR)'] === '460000' &&
    row['Refund Paid'] === 'OUTSTANDING',
    'a cancellation without refund tracking is a loss nobody notices');
  const settled = bookingRow(booking({
    stage: 'cancelled',
    cancellation: { at: '2026-08-22T06:00:00.000Z', refundDuePkr: 460000,
      refundPaidAt: '2026-08-24T06:00:00.000Z' },
  }), { now: NOW });
  check('and closes when it is paid',
    settled['Refund Paid'] === '2026-08-24');
}

console.log('\nD. one row per SERVICE on the second tab');
{
  const rows = serviceRows(booking(), { now: NOW });
  check('two components, two rows', rows.length === 2);
  check('each key is booking + component, so two hotels are two rows',
    rows[0]['Row Key'] === 'MF-BKG-260822-0001#f1' &&
    rows[1]['Row Key'] === 'MF-BKG-260822-0001#h1');
  check('the hotel row carries its own nights',
    rows[1]['Nights/Days'] === '5');
  check('service-specific fields ride in Details',
    /hotelName: Swissotel Al Maqam/.test(rows[1].Details));
  check('and the flight row is a flight', rows[0].Service === 'Air ticket');
}

console.log('\nE. the Gateway upserts and CANNOT duplicate');
{
  const rig = loadGateway({ drive: {} });
  const made = rig.gw.createBookingSheet_({});
  check('the factory creates the register',
    made.ok === true && !!made.sheetId);
  const again = rig.gw.createBookingSheet_({});
  check('running it twice ADOPTS, never mints a second spreadsheet',
    again.sheetId === made.sheetId && again.adopted === true,
    'the createVendorSheet orphan lesson');

  const tabs = rig.tabNames(made.sheetId);
  for (const want of ['Bookings', 'Services', 'Dashboard', 'Air Tickets',
    'Hotels', 'Visas', 'Umrah', 'Tours', 'Transport', 'Other Services']) {
    check(`the "${want}" tab exists`, tabs.includes(want), tabs.join(','));
  }

  const payload = {
    sheetId: made.sheetId,
    row: bookingRow(booking(), { now: NOW }),
    services: serviceRows(booking(), { now: NOW }),
  };
  const first = rig.gw.upsertBooking_(payload);
  check('the first write creates the row', first.created === true);
  const second = rig.gw.upsertBooking_(payload);
  check('the SAME booking written again UPDATES, never appends',
    second.created === false && second.updated === true);
  for (let i = 0; i < 8; i++) rig.gw.upsertBooking_(payload);
  const grid = rig.read(made.sheetId, 'Bookings');
  check('ten writes, one data row', grid.length === 2, `${grid.length} rows`);
  check('the header row IS the column contract',
    grid[0].join('|') === BOOKING_COLUMNS.join('|'));

  const services = rig.read(made.sheetId, 'Services');
  check('two service rows, and re-writing did not double them',
    services.length === 3, `${services.length}`);

  console.log('\nF. an edit in the CRM rewrites the row in place');
  const changed = booking({
    stage: 'ready',
    updatedAt: '2026-08-22T11:00:00.000Z',
    components: booking().components.map((c) => (c.id === 'h1'
      ? { ...c, status: 'confirmed', supplierRef: 'SW-88213' } : c)),
    // Readiness is BOTH halves — every supplier confirmed AND no
    // blocking work open. Confirming the hotel alone leaves it "No",
    // which is the rule the console applies and the sheet must not
    // soften.
    tasks: [{ code: 'issue', state: 'done', blocking: true,
      dueAt: '2026-09-28T00:00:00.000Z' }],
  });
  rig.gw.upsertBooking_({
    sheetId: made.sheetId,
    row: bookingRow(changed, { now: NOW }),
    services: serviceRows(changed, { now: NOW }),
  });
  const after = rig.read(made.sheetId, 'Bookings');
  const col = (name) => after[1][after[0].indexOf(name)];
  check('still one row', after.length === 2);
  check('the status followed the CRM', col('Status') === 'Ready for travel');
  check('and so did the supplier count and the readiness',
    col('Awaiting Supplier') === '0' && col('Travel Ready') === 'Yes' &&
    col('Open Tasks') === '0');

  const halfWay = bookingRow(booking({
    components: booking().components.map((c) => (c.id === 'h1'
      ? { ...c, status: 'confirmed', supplierRef: 'SW-88213' } : c)),
  }), { now: NOW });
  check('but confirming every supplier is NOT readiness on its own',
    halfWay['Awaiting Supplier'] === '0' &&
    halfWay['Travel Ready'] === 'No',
    'blocking work still open — the console says No and so must the sheet');

  console.log('\nG. the sheet is a mirror, and says so');
  // A person typing into a machine column is overwritten on the next
  // change. Their own column is not.
  const statusCol = after[0].indexOf('Status') + 1;
  const remarksCol = after[0].indexOf('Internal Remarks') + 1;
  const sheet = rig.ss(made.sheetId).getSheetByName('Bookings');
  sheet.getRange(2, statusCol).setValue('TYPED BY A HUMAN');
  sheet.getRange(2, remarksCol).setValue('called the customer Tuesday');
  rig.gw.upsertBooking_({
    sheetId: made.sheetId,
    row: bookingRow(changed, { now: NOW }),
    services: serviceRows(changed, { now: NOW }),
  });
  const final = rig.read(made.sheetId, 'Bookings');
  check('a typed machine cell is overwritten by the next sync',
    final[1][statusCol - 1] === 'Ready for travel');
  check('the team’s Internal Remarks SURVIVES',
    final[1][remarksCol - 1] === 'called the customer Tuesday',
    'the one column no machine may write');

  console.log('\nH. a removed service is marked, never deleted');
  const trimmed = booking({
    updatedAt: '2026-08-22T12:00:00.000Z',
    components: [booking().components[0]],
  });
  const r = rig.gw.upsertBooking_({
    sheetId: made.sheetId,
    row: bookingRow(trimmed, { now: NOW }),
    services: serviceRows(trimmed, { now: NOW }),
  });
  check('the dropped leg is reported', r.removed === 1);
  const srv = rig.read(made.sheetId, 'Services');
  const statusIdx = srv[0].indexOf('Service Status');
  const keyIdx = srv[0].indexOf('Row Key');
  const hotel = srv.find((line) =>
    String(line[keyIdx]).endsWith('#h1'));
  check('its row is still there', !!hotel);
  check('marked removed rather than deleted',
    hotel && /^removed$/i.test(String(hotel[statusIdx])),
    'a row that vanishes takes its history with it');

  console.log('\nI. it refuses to write anywhere else');
  let refused = '';
  try {
    rig.gw.upsertBooking_({ sheetId: 'SOME-VENDOR-SHEET',
      row: bookingRow(booking(), { now: NOW }) });
  } catch (e) { refused = String(e); }
  check('an unregistered sheet id is refused',
    /not the registered Confirmed Booking Data sheet/.test(refused),
    'this sheet carries the customer — it must be impossible to mis-aim');

  let noId = '';
  try {
    rig.gw.upsertBooking_({ sheetId: made.sheetId, row: { Status: 'x' } });
  } catch (e) { noId = String(e); }
  check('a row with no Booking ID is refused',
    /no Booking ID/.test(noId),
    'the key IS the no-duplicates guarantee');
}

console.log('\nJ. the caller never blocks and never throws');
{
  const settings = { gatewayUrl: 'https://gw', sheetToken: 't',
    bookingSheetId: 'SHEET' };
  const boom = await mirrorBooking(settings, booking(), {
    postGateway: async () => { throw new Error('network is down'); },
  });
  check('a thrown Gateway is returned, not raised',
    boom.error === 'Error: network is down');
  const bad = await mirrorBooking(settings, booking(), {
    postGateway: async () => ({ ok: true, parsed: { error: 'no sheet' } }),
  });
  check('a refusal is returned too', bad.error === 'no sheet');
  const off = await mirrorBooking({ bookingSheetId: '' }, booking(), {
    postGateway: async () => ({ ok: true, parsed: { ok: true } }),
  });
  check('an unconfigured sheet is skipped, not an error',
    off.skipped === 'not configured');
  const nameless = await mirrorBooking(settings, { number: '' }, {
    postGateway: async () => ({ ok: true, parsed: { ok: true } }),
  });
  check('a booking with no number never reaches the sheet',
    nameless.error === 'booking has no number');

  let sent = null;
  const good = await mirrorBooking(settings, booking(), {
    postGateway: async (url, p) => { sent = p; return {
      ok: true, parsed: { ok: true, created: true, services: 2 } }; },
    now: NOW,
  });
  check('a success reports what happened',
    good.ok === true && good.created === true && good.services === 2);
  check('the action is the UPSERT, and there is no append action',
    sent.action === 'upsertBooking' &&
    !read('functions/booking-mirror.js').includes('appendBooking') &&
    !read('tool/sheets/mavensfly-gateway.gs').includes('appendBooking_'),
    'an append action is how a retry becomes a duplicate row');
  check('no customer document rides along',
    !JSON.stringify(sent).includes('data:'));
}

console.log('\nK. the mirror does not trigger itself forever');
{
  check('a booking never mirrored needs one',
    needsMirror({ updatedAt: '2026-08-22T08:00:00Z' }) === true);
  check('one whose stamp matches does NOT',
    needsMirror({ updatedAt: '2026-08-22T08:00:00Z',
      bookingMirror: { for: '2026-08-22T08:00:00Z' } }) === false,
    'the stamp write fires the listener again — this is what stops it');
  check('an older stamp does',
    needsMirror({ updatedAt: '2026-08-22T09:00:00Z',
      bookingMirror: { for: '2026-08-22T08:00:00Z' } }) === true);
  check('a failed attempt did NOT stamp `for`, so it is retried',
    !read('functions/booking-mirror.js')
      .match(/status: "error",[\s\S]{0,200}for:/),
    'stamping a version that never reached the sheet loses it silently');
}

console.log('\nL. the outcome is recorded where somebody sees it');
{
  const writes = [];
  const logged = [];
  const ref = {
    id: 'MF-BKG-1',
    set: async (v) => { writes.push(v); },
  };
  const db = {
    collection: () => ({ add: async (v) => { logged.push(v); } }),
  };
  const settings = { gatewayUrl: 'g', bookingSheetId: 'S' };
  await syncBookingToSheet(db, ref, booking(), {
    postGateway: async () => ({ ok: true, parsed: { ok: true } }),
    settings, now: NOW,
  });
  check('a success stamps the version that reached the sheet',
    writes[0].bookingMirror.status === 'ok' &&
    writes[0].bookingMirror.for === '2026-08-22T08:00:00.000Z');
  check('and logs nothing — a quiet sync is a quiet log',
    logged.length === 0);

  await syncBookingToSheet(db, ref,
    booking({ bookingMirror: { attempts: 2 } }), {
      postGateway: async () => ({ ok: false, body: 'gateway 500' }),
      settings, now: NOW,
    });
  const failure = writes[1].bookingMirror;
  check('a failure counts the attempt', failure.attempts === 3 &&
    failure.status === 'error');
  check('it does NOT claim the version reached the sheet',
    failure.for === undefined);
  check('and it writes an audit row somebody can query',
    logged.length === 1 && logged[0].booking === 'MF-BKG-260822-0001' &&
    /gateway 500/.test(logged[0].error));
}

console.log('\nM. the heal pass catches what the listener missed');
{
  const docs = [
    { ref: { id: 'a', set: async () => {} },
      data: () => booking({ updatedAt: 'u1' }) },
    // Already mirrored: must not be written again.
    { ref: { id: 'b', set: async () => {} },
      data: () => booking({ number: 'MF-BKG-2', updatedAt: 'u2',
        bookingMirror: { for: 'u2', status: 'ok' } }) },
    // Failed a minute ago, three times: backing off (20 min after the
    // third failure), so this pass leaves it alone.
    { ref: { id: 'c', set: async () => {} },
      data: () => booking({ number: 'MF-BKG-3',
        updatedAt: '2026-08-20T08:00:00.000Z',
        bookingMirror: { status: 'error', attempts: 3,
          at: new Date(NOW.getTime() - 60000).toISOString(),
          error: 'gateway 500' } }) },
    // Failed three times, two hours ago: due again.
    { ref: { id: 'd', set: async () => {} },
      data: () => booking({ number: 'MF-BKG-4',
        updatedAt: '2026-08-20T08:00:00.000Z',
        bookingMirror: { status: 'error', attempts: 3,
          at: new Date(NOW.getTime() - 2 * 3600000).toISOString(),
          error: 'gateway 500' } }) },
    // Failed twelve times: left alone until the booking changes.
    { ref: { id: 'e', set: async () => {} },
      data: () => booking({ number: 'MF-BKG-5',
        updatedAt: '2026-08-20T08:00:00.000Z',
        bookingMirror: { status: 'error', attempts: 12,
          at: '2026-08-20T09:00:00.000Z', error: 'gateway 500' } }) },
    // Failed twelve times but EDITED since: retried at once.
    { ref: { id: 'f', set: async () => {} },
      data: () => booking({ number: 'MF-BKG-6',
        updatedAt: '2026-08-22T08:30:00.000Z',
        bookingMirror: { status: 'error', attempts: 12,
          at: '2026-08-22T08:00:00.000Z', error: 'gateway 500' } }) },
  ];
  let posts = 0;
  const db = {
    collection: (name) => (name === 'bookingMirrorLog'
      ? { add: async () => {} }
      : {
        // The paged scan the heal pass makes: ordered, limited, from
        // after the last document of the previous page.
        orderBy: () => {
          let after = null; let lim = docs.length;
          const q = {
            limit(n) { lim = n; return q; },
            startAfter(d) { after = d; return q; },
            get: async () => {
              const from = after ? docs.indexOf(after) + 1 : 0;
              const pageDocs = docs.slice(from, from + lim);
              return { docs: pageDocs, size: pageDocs.length };
            },
          };
          return q;
        },
      }),
  };
  const r = await runBookingMirrorHeal(db, {
    postGateway: async () => { posts++; return {
      ok: true, parsed: { ok: true } }; },
    settings: { gatewayUrl: 'g', bookingSheetId: 'S' },
    now: () => NOW,
  });
  check('it scans a bounded window', r.scanned === 6);
  check('and writes only what is behind and DUE',
    r.synced === 3 && posts === 3,
    `synced ${r.synced}, posted ${posts} — a (never tried), d (due), f (edited)`);
  check('a booking inside its back-off is left alone, and counted',
    r.backedOff === 2, `backedOff=${r.backedOff}`);
  // The gateway refusing everything: three identical failures stop the
  // pass rather than stamping every booking with the same sentence.
  posts = 0;
  const dead = await runBookingMirrorHeal(db, {
    postGateway: async () => { posts++; return {
      ok: false, status: 200, parsed: { error: 'unauthorized' },
      body: '{"error":"unauthorized"}' }; },
    settings: { gatewayUrl: 'g', bookingSheetId: 'S' },
    now: () => NOW,
  });
  check('a Gateway refusing every upsert halts the pass after three',
    /unauthorized/.test(dead.halted || '') && posts === 3,
    JSON.stringify({ halted: dead.halted, posts }));
  const off = await runBookingMirrorHeal(db, {
    postGateway: async () => { throw new Error('should not be called'); },
    settings: {},
  });
  check('unconfigured is a skip, not an error',
    off.skipped === 'not configured');
}

console.log('\nN. the wiring is where it says it is');
{
  const triggers = read('server/triggers.js');
  check('the listener watches confirmedBookings',
    /collection\("confirmedBookings"\)/.test(triggers));
  check('bounded by updatedAt, so a restart replays nothing',
    /confirmedBookings[\s\S]{0,200}where\("updatedAt", ">"/.test(triggers));
  check('and it goes through needsMirror',
    /needsMirror\(data\)/.test(triggers));
  const crons = read('server/crons.js');
  check('the heal pass runs on the sheet-sync tick',
    /runBookingMirrorHeal/.test(crons));
  const fanout = read('functions/request-fanout.js');
  check('upsertBooking has a retry policy — safe because it upserts',
    /upsertBooking: \{ timeoutMs/.test(fanout));
  const gw = read('tool/sheets/mavensfly-gateway.gs');
  // Not `version: 25` literally. That pinned a number this suite has no
  // opinion about and tripped on the next unrelated bump, which teaches
  // whoever hits it to edit the assertion rather than read it.
  // gatewayversion.test.mjs already owns "the log names the version
  // served"; what THIS suite needs is that the registry-driven tab
  // change shipped and carries a version at least as new as the one it
  // landed in.
  const served = Number((gw.match(/version:\s*(\d+)\s*\}/) || [])[1]);
  check('the Gateway ships the registry-driven service tabs, at v25 or '
    + 'later',
  served >= 25 &&
    /v25 = the service tabs come from the registry/.test(gw),
  'the health version is how anyone tells which code answers the URL');
}

console.log('\nN2. one service registry, and a register that heals itself');
{
  // ── WHAT WENT WRONG ──────────────────────────────────────────────────
  //
  // On 23 August 2026 the live register had nine tabs and no `Tours`.
  // `tour` had been a service for weeks; its rows were landing on the
  // Services tab and nothing filtered them. Two things were wrong and
  // only one of them was the missing tab:
  //
  //   1. The tab list lived in the Apps Script, hand-written, so it
  //      could disagree with the service registry and no test could
  //      see it — both halves agreed with themselves.
  //   2. `createBookingSheet` on an EXISTING register touched two tabs
  //      and returned. The one button that looked like it would repair
  //      the sheet was the one button that could not.
  const views = bookingServiceViews();
  const labels = [];
  for (const l of Object.values(SERVICE_LABELS)) {
    if (!labels.includes(l)) labels.push(l);
  }
  check('every service label in the registry has a tab',
    labels.every((l) => views.some((v) => v[1] === l)),
    labels.filter((l) => !views.some((v) => v[1] === l)).join(', '));
  check('and no tab filters a label the registry does not have',
    views.every((v) => labels.includes(v[1])));
  check('two kinds sharing a label share ONE tab — hajj files under '
    + 'Umrah, groupTicket under Air ticket',
    views.length === labels.length && views.length === 7,
    `${views.length} tabs for ${labels.length} labels`);
  check('a Tours tab exists, from the registry and not from a list',
    views.some((v) => v[0] === 'Tours' && v[1] === 'Tour'));
  check('every tab name is distinct — two tabs cannot claim one name',
    new Set(views.map((v) => v[0])).size === views.length);

  // The property the whole change exists for. A new service must not
  // need a second edit anywhere, least of all in a file that is pasted
  // into the Apps Script editor by hand.
  const before = bookingServiceViews().length;
  SERVICE_LABELS.cruise = 'Cruise';
  try {
    const after = bookingServiceViews();
    check('ADDING A SERVICE ADDS ITS TAB, with no second code change',
      after.length === before + 1 &&
      after.some((v) => v[0] === 'Cruises' && v[1] === 'Cruise'),
      after.map((v) => v[0]).join(','));
  } finally {
    delete SERVICE_LABELS.cruise;
  }
  check('and removing it again takes the tab with it',
    bookingServiceViews().length === before);

  // The Gateway's own copy is a FALLBACK for an older caller. It must
  // not be allowed to drift from what the server sends.
  const gwSrc = read('tool/sheets/mavensfly-gateway.gs');
  const block = /var BOOKING_SERVICE_VIEWS = \[([\s\S]*?)\];/.exec(gwSrc);
  check('the Gateway still carries a fallback list', !!block);
  if (block) {
    const fallback = [...block[1].matchAll(/\["([^"]+)", "([^"]+)"\]/g)]
      .map((m) => [m[1], m[2]]);
    check('and it is byte for byte the registry\'s list',
      JSON.stringify(fallback) === JSON.stringify(views),
      `${JSON.stringify(fallback)} vs ${JSON.stringify(views)}`);
  }
  check('the server sends the list with every booking-sheet action',
    /serviceViews: require\("\.\.\/functions\/booking-mirror"\)/
      .test(read('server/app.js')));

  // ── SELF-HEAL, against a register that is genuinely missing a tab ────
  const rig = loadGateway({ drive: {} });
  const made = rig.gw.createBookingSheet_({});
  check('a fresh register is created', made.ok === true);
  // Reproduce the live sheet: delete the Tours view behind the
  // Gateway's back, the way a sheet built by an older deployment looks.
  const ss = rig.ss(made.sheetId);
  ss.deleteSheet(ss.getSheetByName('Tours'));
  check('the register is now missing its Tours tab, exactly as found',
    !rig.tabNames(made.sheetId).includes('Tours'));

  // Put a row on the Services tab and a mark on a tab that IS present,
  // so we can prove the repair adds without disturbing.
  rig.gw.upsertBooking_({
    sheetId: made.sheetId,
    row: bookingRow(booking(), { now: NOW }),
    services: serviceRows(booking(), { now: NOW }),
  });
  const servicesBefore = rig.read(made.sheetId, 'Services');
  const bookingsBefore = rig.read(made.sheetId, 'Bookings');

  const healed = rig.gw.createBookingSheet_({ serviceViews: views });
  check('pressing "Create booking sheet" ADOPTS the existing register',
    healed.adopted === true && healed.sheetId === made.sheetId);
  check('and it REPAIRS it — the missing tab is added',
    rig.tabNames(made.sheetId).includes('Tours'),
    rig.tabNames(made.sheetId).join(','));
  check('it says which tab it added, rather than "done"',
    JSON.stringify(healed.tabsAdded) === JSON.stringify(['Tours']),
    JSON.stringify(healed.tabsAdded));
  check('the new tab has the same column model as the others',
    rig.read(made.sheetId, 'Tours')[0].join('|') ===
      SERVICE_COLUMNS.join('|'));
  check('and it FILTERS Services rather than copying it',
    /FILTER\(Services!A2:Q,Services!C2:C="Tour"\)/.test(
      String(ss.getSheetByName('Tours').getRange(2, 1)
        .getFormulas()[0][0])));
  check('no booking data was touched',
    JSON.stringify(rig.read(made.sheetId, 'Bookings')) ===
      JSON.stringify(bookingsBefore) &&
    JSON.stringify(rig.read(made.sheetId, 'Services')) ===
      JSON.stringify(servicesBefore));

  const again = rig.gw.refreshBookingSheet_(
    { sheetId: made.sheetId, serviceViews: views });
  check('running it a second time adds nothing — it is idempotent',
    JSON.stringify(again.tabsAdded) === JSON.stringify([]),
    JSON.stringify(again.tabsAdded));
  check('and mints no duplicate tabs',
    rig.tabNames(made.sheetId).filter((n) => n === 'Tours').length === 1);

  // A tab for a service that is no longer offered stays. It costs
  // nothing and its formula simply returns nothing; deleting a tab
  // somebody has linked to is not this system's decision to make.
  const kept = views.filter((v) => v[0] !== 'Visas');
  rig.gw.refreshBookingSheet_({ sheetId: made.sheetId, serviceViews: kept });
  check('a tab is never deleted, even for a service that is gone',
    rig.tabNames(made.sheetId).includes('Visas'));

  // A malformed list must not produce a tab called "undefined" — a tab
  // that looks like it works and filters nothing is worse than a gap.
  const before2 = rig.tabNames(made.sheetId).length;
  rig.gw.refreshBookingSheet_({
    sheetId: made.sheetId,
    serviceViews: [['', 'Tour'], ['Cruises'], null, ['Cruises', '']],
  });
  check('garbage in the list is dropped, never guessed at',
    rig.tabNames(made.sheetId).length === before2,
    rig.tabNames(made.sheetId).join(','));

  // An older server that sends nothing still gets a complete register
  // from the Gateway's own fallback.
  const rig2 = loadGateway({ drive: {} });
  const old = rig2.gw.createBookingSheet_({});
  check('a caller that sends no list still gets every tab',
    views.every((v) => rig2.tabNames(old.sheetId).includes(v[0])),
    rig2.tabNames(old.sheetId).join(','));
}

console.log('\nO. the register\'s columns stay OUT of the vendor sheets');
{
  // The Gateway already had a BOOKING_COLUMNS — the vendor tab's
  // booking block — and the register's list shadowed it, appending all
  // 37 columns to every supplier's tab on the next migration. Both
  // names now exist and they are different lists.
  const rig = loadGateway({ drive: {} });
  const vendorHeaders = rig.gw.headersForTab_('Air Tickets');
  for (const col of ['Booking ID', 'Travel Month', 'Internal Remarks',
    'Vouchers Issued', 'Margin %']) {
    check(`a vendor tab has no "${col}" column`,
      !vendorHeaders.includes(col),
      'the register carries the customer; a vendor tab must not');
  }
  check('and the vendor tab keeps its OWN booking columns',
    vendorHeaders.some((h) => /booking/i.test(h)),
    vendorHeaders.filter((h) => /booking/i.test(h)).join(', '));
}

console.log('\nP. the operations boards\' ops map never reaches the register');
{
  // The Transport dispatch and Hotel check-ins boards keep their state in
  // a top-level `ops` map, keyed by line. The register reads named keys
  // only, so a booking with that map must mirror exactly as one without
  // it — and an ops-only press, which does not move `updatedAt`, must not
  // make a mirrored booking look stale.
  const ops = {
    f1: { status: 'onTheWay', day: '2026-10-02',
      statusAt: '2026-10-02T09:15:02.120Z',
      statusBy: 'sana.khalid@example.test', statusByName: 'Sana Khalid',
      history: [{ action: 'advance', from: 'driverAssigned', to: 'onTheWay',
        at: '2026-10-02T09:15:02.120Z', by: 'sana.khalid@example.test',
        byName: 'Sana Khalid' }],
      notes: [{ at: '2026-10-02T08:50:11.000Z',
        by: 'sana.khalid@example.test', byName: 'Sana Khalid',
        headline: 'Flight delayed', text: 'Now arrives 15:35.' }] },
    h1: { status: 'checkedIn', day: '2026-10-02',
      checkedInAt: '2026-10-02T12:10:44.300Z', reason: 'Arrived late' },
  };
  const plain = booking();
  const marked = booking({ ops });
  check('the booking row is the same with an ops map as without',
    JSON.stringify(bookingRow(marked, { now: NOW })) ===
      JSON.stringify(bookingRow(plain, { now: NOW })));
  check('and so is every service row',
    JSON.stringify(serviceRows(marked, { now: NOW })) ===
      JSON.stringify(serviceRows(plain, { now: NOW })));
  const printed = JSON.stringify([bookingRow(marked, { now: NOW }),
    serviceRows(marked, { now: NOW })]);
  check('no board word, note or name reaches a cell',
    !['Flight delayed', 'Sana Khalid', 'onTheWay', 'checkedIn',
      'Arrived late'].some((w) => printed.includes(w)));
  const mirrored = { bookingMirror: { for: plain.updatedAt } };
  check('an ops-only press does not make a mirrored booking stale',
    needsMirror({ ...plain, ...mirrored }) === false &&
    needsMirror({ ...marked, ...mirrored }) === false);
}

console.log(`\n${pass} passed, ${fail} failed`);
if (fail > 0) process.exit(1);
