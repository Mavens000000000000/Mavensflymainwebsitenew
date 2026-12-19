/**
 * What a booking cost, as the server serves it: the vendor bills
 * posted on its invoice take the place of the estimates of the
 * services they pay for, once each, and only the bills that count.
 * Made-up bookings and vendors throughout.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/costingcalc.test.mjs
 */
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const bc = require('../../functions/booking-costs.js');
const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const total = (c) => Object.values(c.components).reduce((a, b) => a + b, 0) +
  c.otherCosts.reduce((a, l) => a + l.amountPkr, 0);
const vendors = new Map([['V-SAF', 'Al Safwa Hotels (test)'], ['V-NUR', 'Nur Visa Co (test)'],
  ['V-TCS', 'Quick Courier (test)']]);
const bill = (refNo, amountPkr, extra = {}) => ({ id: refNo, voucher: 'bill', refNo, amountPkr,
  approved: true, debitAccountId: 'cos_hotels', partyId: 'V-SAF', ...extra });
const serve = (stored, booking, bills) => bc.withPosted(
  { [booking.number]: bc.clean(stored) }, [booking], bills, vendors)[booking.number];

console.log('\n1. a bill posted without a line replaces the estimate of its service (COST-01)');
{
  const booking = { number: 'BK-T7', invoiceNumber: 'MF-INV-T7', components: [
    { id: 'h1', kind: 'hotel', supplierId: 'V-SAF' }, { id: 'h2', kind: 'hotel', supplierId: 'V-SAF' }] };
  const stored = { components: { h1: 120000, h2: 70000 }, otherCosts: [] };
  // "Post to Al Safwa" on an invoice with two hotel lines: no line tag.
  const untagged = bill('MF-INV-T7-COST-1', 120000, {
    description: 'Cost of invoice MF-INV-T7 — Hotel — Al Safwa Hotels (test) — Booking BK-T7' });
  let r = serve(stored, booking, [untagged]);
  check('the booking costs 190,000, not 310,000', total(r) === 190000, JSON.stringify(r));
  check('the bill is the Makkah hotel\'s (its estimate, its supplier)',
    r.components.h1 === 120000 && r.components.h2 === 70000 && r.otherCosts.length === 0
      && r.links.h1 && r.links.h1.posted === true && !r.links.h2, JSON.stringify(r));
  // The second hotel's bill, also without a line, goes to the hotel that has none yet.
  r = serve(stored, booking, [untagged, bill('MF-INV-T7-COST-2', 72000, {
    description: 'Cost of invoice MF-INV-T7 — Hotel — Al Safwa Hotels (test) — Booking BK-T7' })]);
  check('a second bill posted from the booking goes to the hotel that has none yet',
    r.components.h1 === 120000 && r.components.h2 === 72000 && total(r) === 192000, JSON.stringify(r));
  // Two equal estimates: either is the same money, counted once.
  const twin = serve({ components: { h1: 50000, h2: 50000 }, otherCosts: [] }, booking,
    [bill('MF-INV-T7-COST-1', 50000, { description: 'Cost of invoice MF-INV-T7 — Hotel — X' })]);
  check('two equal estimates: the bill takes one of them', total(twin) === 100000, JSON.stringify(twin));
  // Typed as "a cost not listed above", of no estimate's amount: an
  // extra from the same vendor, counted beside the estimates as before.
  const extra = serve(stored, booking, [bill('MF-INV-T7-COST-1', 5000, {
    description: 'Cost of invoice MF-INV-T7 — Hotel — Al Safwa Hotels (test) — Extra bed' })]);
  check('an extra from the same vendor, not posted from the booking, stays beside the estimates',
    extra.otherCosts.length === 1 && extra.components.h1 === 120000 && extra.components.h2 === 70000
      && total(extra) === 195000 && !extra.links.h1, JSON.stringify(extra));
  // Posted from the booking, of no estimate's amount, with two hotels
  // from that vendor open: which one cannot be told. It is not guessed
  // (a guess could wipe the other hotel's estimate): it stays beside the
  // estimates, as before, shown as not matched to a service (REV-COST-3).
  const near = serve(stored, booking, [bill('MF-INV-T7-COST-1', 99000, {
    description: 'Cost of invoice MF-INV-T7 — Hotel — Al Safwa Hotels (test) — Booking BK-T7' })]);
  check('posted from the booking, of another amount, two hotels open: not guessed, shown as not matched',
    near.components.h1 === 120000 && near.components.h2 === 70000 && near.otherCosts.length === 1
      && near.otherCosts[0].description === 'Posted to vendor · MF-INV-T7-COST-1 · not matched to a service'
      && !near.links.h1 && !near.links.h2, JSON.stringify(near));
  // The supplier's reference in the note names the hotel.
  const refs = { ...booking, components: [
    { id: 'h1', kind: 'hotel', supplierId: 'V-SAF', supplierRef: 'SAF-101' },
    { id: 'h2', kind: 'hotel', supplierId: 'V-SAF', supplierRef: 'SAF-202' }] };
  const byRef = serve(stored, refs, [bill('MF-INV-T7-COST-1', 118000, {
    description: 'Cost of invoice MF-INV-T7 — Hotel — Al Safwa Hotels (test) — Booking BK-T7 · SAF-202' })]);
  check('the supplier\'s reference in the note names the service',
    byRef.components.h2 === 118000 && byRef.components.h1 === 120000 && total(byRef) === 238000,
    JSON.stringify(byRef));
  // A courier billed by a vendor who supplies no service of the booking.
  const courier = serve(stored, booking, [bill('MF-INV-T7-COST-1', 2000, {
    partyId: 'V-TCS', debitAccountId: 'cos_transport', description: 'Cost of invoice MF-INV-T7 — Transport — Quick Courier' })]);
  check('a cost from a vendor who supplies no service stays on top of the estimates',
    courier.otherCosts.length === 1 && courier.otherCosts[0].amountPkr === 2000
      && courier.otherCosts[0].vendor === 'Quick Courier (test)' && total(courier) === 192000, JSON.stringify(courier));
  // One hotel from the vendor: its bill replaces the estimate whatever the amount.
  const one = serve({ components: { h1: 100000, v1: 30000 }, otherCosts: [] },
    { number: 'BK-T8', invoiceNumber: 'MF-INV-T8', components: [
      { id: 'h1', kind: 'hotel', supplierId: 'V-SAF' }, { id: 'v1', kind: 'visa', supplierId: 'V-NUR' }] },
    [bill('MF-INV-T8-COST-1', 104500, { description: 'Cost of invoice MF-INV-T8 — Hotel — Al Safwa — Booking BK-T8' })]);
  check('posted from the booking, one hotel from that vendor: the bill replaces its estimate',
    one.components.h1 === 104500 && one.components.v1 === 30000 && total(one) === 134500, JSON.stringify(one));
  // A deposit and the balance for one hotel, both from the booking and
  // without a line, two hotels from that vendor: neither bill can be
  // told to be whose, so neither is spread over the hotels (REV-COST-3).
  const parts = serve({ components: { c1: 100000, c2: 80000 }, otherCosts: [] },
    { number: 'BK-T9', invoiceNumber: 'MF-INV-T9', components: [
      { id: 'c1', kind: 'hotel', supplierId: 'V-SAF' }, { id: 'c2', kind: 'hotel', supplierId: 'V-SAF' }] },
    [bill('MF-INV-T9-COST-1', 40000, { description: 'Cost of invoice MF-INV-T9 — Hotel — Al Safwa Hotels (test) — Booking BK-T9' }),
     bill('MF-INV-T9-COST-2', 60000, { description: 'Cost of invoice MF-INV-T9 — Hotel — Al Safwa Hotels (test) — Booking BK-T9' })]);
  check('two bills from one vendor that cannot be told apart keep both estimates, as before',
    parts.components.c1 === 100000 && parts.components.c2 === 80000 && total(parts) === 280000
      && !parts.links.c1 && !parts.links.c2, JSON.stringify(parts));
  check('and both are shown as not matched to a service, for Accounts to post on their line',
    parts.otherCosts.length === 2 && parts.otherCosts.every((l) => / · not matched to a service$/.test(l.description)),
    JSON.stringify(parts.otherCosts));
  // Services with no supplier saved (Costs and vendors filled from the
  // booking, the vendor chosen by hand): a bill from the booking of the
  // estimate's amount is that service's (REV-COST-4).
  const bare = { number: 'BK-T7', invoiceNumber: 'MF-INV-T7', components: [
    { id: 'h1', kind: 'hotel' }, { id: 'h2', kind: 'hotel' }] };
  const noSupplier = serve(stored, bare, [untagged]);
  check('no supplier saved: the bill of the Makkah hotel\'s amount is its, 190,000',
    noSupplier.components.h1 === 120000 && noSupplier.components.h2 === 70000
      && total(noSupplier) === 190000 && noSupplier.links.h1 && !noSupplier.links.h2, JSON.stringify(noSupplier));
  const noAccount = serve(stored, bare, [{ ...untagged, debitAccountId: '' }]);
  check('the same with no cost account on the bill', total(noAccount) === 190000, JSON.stringify(noAccount));
  const oneBare = serve({ components: { h1: 100000, v1: 30000 }, otherCosts: [] },
    { number: 'BK-T8', invoiceNumber: 'MF-INV-T8', components: [{ id: 'h1', kind: 'hotel' }, { id: 'v1', kind: 'visa' }] },
    [bill('MF-INV-T8-COST-1', 104500, { description: 'Cost of invoice MF-INV-T8 — Hotel — Al Safwa — Booking BK-T8' })]);
  check('no supplier saved, one hotel: the hotel bill from the booking replaces its estimate',
    oneBare.components.h1 === 104500 && oneBare.components.v1 === 30000 && total(oneBare) === 134500, JSON.stringify(oneBare));
  const notFromBooking = serve(stored, bare, [bill('MF-INV-T7-COST-1', 120000, {
    description: 'Cost of invoice MF-INV-T7 — Hotel — Al Safwa Hotels (test) — Extra bed' })]);
  check('a bill not posted from the booking is not laid on a service with no supplier saved',
    notFromBooking.otherCosts.length === 1 && total(notFromBooking) === 310000
      && !/not matched/.test(notFromBooking.otherCosts[0].description), JSON.stringify(notFromBooking));
  // "A cost not listed above", chosen by Accounts on the form filled
  // from the booking: an extra, never a service's cost, whatever it is.
  const chosen = serve({ components: { c1: 100000 }, otherCosts: [] },
    { number: 'BK-T6', invoiceNumber: 'MF-INV-T6', components: [{ id: 'c1', kind: 'hotel', supplierId: 'V-SAF' }] },
    [bill('MF-INV-T6-COST-1', 5000, { description: 'Cost of invoice MF-INV-T6 — Hotel — Al Safwa Hotels (test) — '
      + 'Not for a service on the invoice — Booking BK-T6' })]);
  check('a bill posted as "A cost not listed above" stays beside the estimate: 105,000',
    chosen.components.c1 === 100000 && total(chosen) === 105000 && !chosen.links.c1
      && chosen.otherCosts[0].description === 'Posted to vendor · MF-INV-T6-COST-1', JSON.stringify(chosen));
  const chosenSame = serve({ components: { c1: 100000 }, otherCosts: [] },
    { number: 'BK-T6', invoiceNumber: 'MF-INV-T6', components: [{ id: 'c1', kind: 'hotel', supplierId: 'V-SAF' }] },
    [bill('MF-INV-T6-COST-1', 100000, { description: 'Cost of invoice MF-INV-T6 — Hotel — Al Safwa Hotels (test) — '
      + 'Not for a service on the invoice' })]);
  check('even of the estimate\'s amount', total(chosenSame) === 200000 && !chosenSame.links.c1, JSON.stringify(chosenSame));
  // Through the reader the route uses.
  const db = memDb();
  await db.doc('bookingCosts/BK-T7').set(stored);
  await db.doc('confirmedBookings/BK-T7').set(booking);
  await db.doc('finTxns/MF-INV-T7-COST-1').set(untagged);
  await db.doc('parties/V-SAF').set({ name: 'Al Safwa Hotels (test)' });
  const all = await bc.readAll(db);
  check('the booking costs route serves 190,000', total(all['BK-T7']) === 190000, JSON.stringify(all['BK-T7']));
}

console.log('\n2. a bill tagged with its line, as before');
{
  const booking = { number: 'BK-T3', invoiceNumber: 'MF-INV-T3', components: [
    { id: 'inv1', kind: 'hotel' }, { id: 'inv2', kind: 'hotel' }] };
  const r = serve({ components: { inv1: 100000, inv2: 45000 }, otherCosts: [{ description: 'Courier', vendor: 'TCS', amountPkr: 3000 }] },
    booking, [bill('MF-INV-T3-COST-1', 110000, { description: 'Cost of invoice MF-INV-T3 — Hotel — Al Safwa — Line 1: Makkah hotel' })]);
  check('line 1\'s bill replaces line 1\'s estimate; the rest stays',
    r.components.inv1 === 110000 && r.components.inv2 === 45000 && total(r) === 158000, JSON.stringify(r));
  const b2 = { number: 'BK-T4', invoiceNumber: 'MF-INV-T4', components: [
    { id: 'c1', kind: 'hotel' }, { id: 'c2', kind: 'visa' }] };
  const r2 = serve({ components: { c1: 90000, c2: 20000 }, otherCosts: [] }, b2, [
    bill('MF-INV-T4-COST-1', 95000, { description: 'Cost of invoice MF-INV-T4 — Hotel — Al Safwa — Line 1: Hotel' }),
    bill('MF-INV-T4-COST-2', 21000, { debitAccountId: 'cos_visas', partyId: 'V-NUR', description: 'Cost of invoice MF-INV-T4 — Visa — Nur — Line 2: Visa' })]);
  check('a booking raised its invoice: line n is its n-th service',
    r2.components.c1 === 95000 && r2.components.c2 === 21000 && r2.links.c2.vendorName === 'Nur Visa Co (test)', JSON.stringify(r2));
}

console.log('\n3. only approved bills count (COST-10)');
{
  const booking = { number: 'BK-T10', invoiceNumber: 'MF-INV-T10', components: [{ id: 'inv1', kind: 'visa' }] };
  const waiting = bill('MF-INV-T10-COST-1', 125000, { approved: false, debitAccountId: 'cos_visas', partyId: 'V-NUR',
    description: 'Cost of invoice MF-INV-T10 — Visa — Nur — Line 1: Visa' });
  let r = serve({ components: { inv1: 90000 }, otherCosts: [] }, booking, [waiting]);
  check('a bill waiting for a finance approver is not a cost yet',
    r.components.inv1 === 90000 && !(r.links && r.links.inv1), JSON.stringify(r));
  r = serve({ components: { inv1: 90000 }, otherCosts: [] }, booking, [{ ...waiting, approved: true }]);
  check('once approved it is', r.components.inv1 === 125000 && r.links.inv1.posted === true, JSON.stringify(r));
}

console.log('\n4. a voided reversal does not reverse (COST-12)');
{
  const booking = { number: 'BK-T12', invoiceNumber: 'MF-INV-T12', components: [{ id: 'inv1', kind: 'visa' }] };
  const b = bill('MF-INV-T12-COST-1', 111000, { debitAccountId: 'cos_visas', partyId: 'V-NUR',
    description: 'Cost of invoice MF-INV-T12 — Visa — Nur — Line 1: Visa' });
  const rev = { id: 'rev', voucher: 'journal', refNo: 'MF-INV-T12-COST-1-REV', amountPkr: 111000, approved: true };
  let r = serve({ components: { inv1: 90000 }, otherCosts: [] }, booking, [b, { ...rev, voided: true }]);
  check('the bill stands again once its reversal is voided', r.components.inv1 === 111000, JSON.stringify(r));
  r = serve({ components: { inv1: 90000 }, otherCosts: [] }, booking, [b, rev]);
  check('a reversal that stands still takes the bill out', r.components.inv1 === 90000, JSON.stringify(r));
}

console.log('\n5. a cancelled service keeps its own bill (COST-13)');
{
  const b = { number: 'BK-T13', invoiceNumber: 'MF-INV-T13', components: [
    { id: 'c1', kind: 'hotel', status: 'cancelled', supplierId: 'V-SAF' }, { id: 'c2', kind: 'visa', supplierId: 'V-NUR' }] };
  const makkah = bill('MF-INV-T13-COST-1', 88000, { description: 'Cost of invoice MF-INV-T13 — Hotel — Al Safwa — Line 1: Makkah hotel' });
  let r = serve({ components: { c2: 25000 }, otherCosts: [] }, b, [makkah]);
  check('line 1\'s bill stays with the cancelled hotel; the visa keeps its estimate',
    r.components.c1 === 88000 && r.components.c2 === 25000 && total(r) === 113000, JSON.stringify(r));
  const inv = { number: 'BK-T13b', invoiceNumber: 'MF-INV-T13b', components: [
    { id: 'inv1', kind: 'hotel', status: 'cancelled' }, { id: 'inv2', kind: 'visa' }] };
  r = serve({ components: { inv2: 25000 }, otherCosts: [] }, inv, [{ ...makkah, refNo: 'MF-INV-T13b-COST-1' }]);
  check('the same on a booking made from its invoice (inv1, inv2)',
    r.components.inv1 === 88000 && r.components.inv2 === 25000 && total(r) === 113000, JSON.stringify(r));
  // Cancelled before the invoice was raised: line 1 is the first live service.
  const before = { number: 'BK-T14', invoiceNumber: 'MF-INV-T14', components: [
    { id: 'c1', kind: 'hotel', status: 'cancelled', supplierId: 'V-OLD' }, { id: 'c2', kind: 'hotel', supplierId: 'V-SAF' }] };
  r = serve({ components: { c2: 60000 }, otherCosts: [] }, before, [bill('MF-INV-T14-COST-1', 61000, {
    description: 'Cost of invoice MF-INV-T14 — Hotel — Al Safwa — Line 1: Madinah hotel' })]);
  check('cancelled before the invoice: the bill goes to the hotel whose supplier sent it',
    r.components.c2 === 61000 && !r.components.c1, JSON.stringify(r));
  // Two hotels from one supplier, the first cancelled: the line's wording tells them apart.
  const same = { number: 'BK-T16', invoiceNumber: 'MF-INV-T16', components: [
    { id: 'c1', kind: 'hotel', status: 'cancelled', supplierId: 'V-SAF', fields: { hotelName: 'Makkah Grand (test)', city: 'Makkah' } },
    { id: 'c2', kind: 'hotel', supplierId: 'V-SAF', fields: { hotelName: 'Madinah Inn (test)', city: 'Madinah' } }] };
  r = serve({ components: { c2: 60000 }, otherCosts: [] }, same, [bill('MF-INV-T16-COST-1', 88000, {
    description: 'Cost of invoice MF-INV-T16 — Hotel — Al Safwa — Line 1: Hotel · Makkah Grand (test), Makkah · 10 Jan 2027' })]);
  check('the line names the cancelled hotel: the bill stays with it',
    r.components.c1 === 88000 && r.components.c2 === 60000, JSON.stringify(r));
  r = serve({ components: { c2: 60000 }, otherCosts: [] }, same, [bill('MF-INV-T16-COST-1', 61000, {
    description: 'Cost of invoice MF-INV-T16 — Hotel — Al Safwa — Line 1: Hotel · Madinah Inn (test), Madinah' })]);
  check('the line names the live hotel: the bill is its',
    r.components.c2 === 61000 && !r.components.c1, JSON.stringify(r));
  r = serve({ components: { c2: 60000 }, otherCosts: [] }, same, [bill('MF-INV-T16-COST-1', 61000, {
    description: 'Cost of invoice MF-INV-T16 — Hotel — Al Safwa — Line 1: Hotel' })]);
  check('nothing tells them apart: the live hotel, as before',
    r.components.c2 === 61000 && !r.components.c1, JSON.stringify(r));
  // With a cancelled service before it, a transport line costed as a
  // hotel (its route names a hotel): the transport's own supplier and
  // its line's wording tell it from the hotel at that place (REV-COST-1).
  const moved = { number: 'BK-T17', invoiceNumber: 'MF-INV-T17', components: [
    { id: 'h0', kind: 'hotel', status: 'cancelled', supplierId: 'V-OLD' },
    { id: 'c1', kind: 'hotel', supplierId: 'V-SAF', fields: { hotelName: 'Zamzam Tower (test)', city: 'Makkah' } },
    { id: 'c2', kind: 'transport', supplierId: 'V-RID', fields: { vehicle: 'GMC', route: 'Jeddah Airport to Makkah Hotel' } }] };
  const ride = bill('MF-INV-T17-COST-1', 22000, { partyId: 'V-RID', description: 'Cost of invoice MF-INV-T17 — Hotel — '
    + 'Rahat Transport (test) — Line 2: Transport · GMC, Jeddah Airport to Makkah Hotel · 1 Feb 2027' });
  r = serve({ components: { c1: 100000, c2: 20000 }, otherCosts: [] }, moved, [ride]);
  check('a cancelled service before it: the transport\'s supplier names the transport',
    r.components.c1 === 100000 && r.components.c2 === 22000 && total(r) === 122000, JSON.stringify(r));
  r = serve({ components: { c1: 100000, c2: 20000 }, otherCosts: [] },
    { ...moved, components: moved.components.map((c) => ({ ...c, supplierId: 'V-RID' })) }, [ride]);
  check('one supplier for both: the line\'s wording names the transport',
    r.components.c1 === 100000 && r.components.c2 === 22000 && total(r) === 122000, JSON.stringify(r));
}

console.log('\n5b. with no cancelled service, line n is the n-th service whatever the bill was posted as (REV-COST-1)');
{
  // A transport whose route names a hotel: its invoice line reads
  // "Transport · GMC, Jeddah Airport to Makkah Hotel", the cost form
  // offers it as a hotel cost, and the bill is still the transport's.
  const vendorsT = new Map([...vendors, ['V-RID', 'Rahat Transport (test)']]);
  const booking = { number: 'BK-60', invoiceNumber: 'MF-INV-0060', components: [
    { id: 'c1', kind: 'hotel', supplierId: 'V-SAF' }, { id: 'c2', kind: 'transport', supplierId: 'V-RID' }] };
  // The bill exactly as the cost form posts it (test/calc_costing_review_test.dart).
  const ride = bill('MF-INV-0060-COST-1', 22000, { partyId: 'V-RID', description: 'Cost of invoice MF-INV-0060 — '
    + 'Hotel — Rahat Transport (test) — Line 2: Transport · GMC, Jeddah Airport to Makkah Hotel · 1 Feb 2027' });
  const serveT = (b) => bc.withPosted({ [b.number]: bc.clean({ components: { c1: 100000, c2: 20000 }, otherCosts: [] }) },
    [b], [ride], vendorsT)[b.number];
  let r = serveT(booking);
  check('the transport line\'s bill replaces the transport estimate: 122,000, not 142,000',
    r.components.c1 === 100000 && r.components.c2 === 22000 && r.otherCosts.length === 0 && total(r) === 122000,
    JSON.stringify(r));
  check('and the transport has its bill, so "Post to Rahat Transport" goes',
    r.links.c2 && r.links.c2.posted === true && r.links.c2.vendorName === 'Rahat Transport (test)' && !r.links.c1,
    JSON.stringify(r.links));
  r = serveT({ ...booking, components: booking.components.map((c) => ({ ...c, supplierId: 'V-RID' })) });
  check('one vendor for the hotel and the transport: the hotel keeps its estimate, 122,000',
    r.components.c1 === 100000 && r.components.c2 === 22000 && total(r) === 122000 && !r.links.c1, JSON.stringify(r));
  // A flight line costed as a hotel by mistake stays the flight's, as before.
  r = serve({ components: { f1: 70000 }, otherCosts: [] },
    { number: 'BK-40', invoiceNumber: 'MF-INV-0040', components: [{ id: 'f1', kind: 'flight', supplierId: 'V-SAF' }] },
    [bill('MF-INV-0040-COST-1', 72000, { description: 'Cost of invoice MF-INV-0040 — Hotel — X — Line 1: PIA LHE-JED return' })]);
  check('a line\'s bill posted under another account is still that line\'s, as before',
    r.components.f1 === 72000 && r.otherCosts.length === 0 && total(r) === 72000, JSON.stringify(r));
}

console.log('\n6. a foreign amount is kept only while it gives the rupees (COST-08)');
{
  const b = { components: [{ id: 'c1', kind: 'hotel' }] };
  const cur = bc.clean({});
  let r = bc.applyOp(cur, b, { op: 'component', id: 'c1', costPkr: 70000, fx: { currency: 'SAR', amount: '1000', rate: '77' } });
  check('rupees typed over SAR 1,000 at 77: the SAR figure is not kept',
    r.ok && r.next.components.c1 === 70000 && !(r.next.fx && r.next.fx.c1), JSON.stringify(r));
  r = bc.applyOp(cur, b, { op: 'component', id: 'c1', costPkr: 77000, fx: { currency: 'SAR', amount: '1000', rate: '77' } });
  check('SAR 1,000 at 77 with 77,000: kept', r.ok && r.next.fx.c1.amount === '1000', JSON.stringify(r));
  r = bc.applyOp(cur, b, { op: 'component', id: 'c1', costPkr: 92488.74, fx: { currency: 'SAR', amount: '1234.5', rate: '74.92' } });
  check('halalas: SAR 1,234.50 at 74.92 with 92,488.74: kept', r.ok && r.next.fx && r.next.fx.c1.amount === '1234.5', JSON.stringify(r));
  // A linked bill: the foreign amount is worked back from rupees and rounded to the cent.
  const inStep = bc.fxInStep || (() => false);
  check('the cent of rounding on a linked bill is allowed for',
    inStep({ amount: '214.02', rate: '280.35' }, 60001.9) && !inStep({ amount: '214', rate: '280.35' }, 60001.9));
  // A pair already stored that does not agree: shown without the SAR
  // figure, and the stored document is left as it is.
  const stored = { components: { c1: 70000, c2: 77000 }, otherCosts: [],
    fx: { c1: { currency: 'SAR', amount: '1000', rate: '77' }, c2: { currency: 'SAR', amount: '1000', rate: '77' } } };
  const db = memDb();
  await db.doc('bookingCosts/BK-F0').set(stored);
  const all = await bc.readAll(db);
  check('a stored pair that does not agree is served without the SAR figure',
    all['BK-F0'].components.c1 === 70000 && !all['BK-F0'].fx.c1 && all['BK-F0'].fx.c2.amount === '1000',
    JSON.stringify(all['BK-F0']));
  check('and the stored document is not rewritten', bc.clean(stored).fx.c1.amount === '1000'
    && (await db.doc('bookingCosts/BK-F0').get()).data().fx.c1.amount === '1000');
  // Another service edited: the pair stored on the first is saved back as it was.
  const edited = bc.applyOp(bc.clean(stored), { components: [{ id: 'c1' }, { id: 'c2' }] },
    { op: 'component', id: 'c2', costPkr: 80000 });
  check('an edit to another service saves the stored pair back unchanged',
    edited.ok && edited.next.fx.c1.amount === '1000' && !edited.next.fx.c2, JSON.stringify(edited));
  // Two bills for one service: a foreign label that is not the total is not shown.
  const two = serve({ components: { inv1: 50000 }, otherCosts: [] }, { number: 'BK-F2', invoiceNumber: 'MF-INV-F2',
    components: [{ id: 'inv1', kind: 'hotel' }] }, [
    bill('MF-INV-F2-COST-1', 77000, { currency: 'SAR', amountFx: 1000, fxRate: 77, description: 'x — Line 1: Hotel' }),
    bill('MF-INV-F2-COST-2', 7700, { currency: 'SAR', amountFx: 100, fxRate: 77, description: 'x — Line 1: Hotel' })]);
  check('two bills on one service: no SAR label that is only one of them',
    two.components.inv1 === 84700 && !(two.fx && two.fx.inv1), JSON.stringify(two));
  const oneBill = serve({ components: { inv1: 50000 }, otherCosts: [] }, { number: 'BK-F1', invoiceNumber: 'MF-INV-F1',
    components: [{ id: 'inv1', kind: 'hotel' }] }, [
    bill('MF-INV-F1-COST-1', 77000, { currency: 'SAR', amountFx: 1000, fxRate: 77, description: 'x — Line 1: Hotel' })]);
  check('one SAR bill: its SAR figure is shown', oneBill.fx && oneBill.fx.inv1.amount === '1000', JSON.stringify(oneBill));
}

console.log('\n7. a refund is not a negative cost (COST-14)');
{
  const r = bc.applyOp(bc.clean({}), { components: [] },
    { op: 'addOther', line: { description: 'Refund from hotel', vendor: 'X', amountPkr: -12500 } });
  check('a negative cost is refused, as the console now says', !r.ok && /Write the cost/.test(r.error));
  const dialog = readFileSync(`${ROOT}/lib/features/admin/booking_costing.dart`, 'utf8');
  check('the Add a cost dialog no longer invites a negative amount',
    !/negative records a refund/.test(dialog) && !/allowNegative: true/.test(dialog));
  check('and says how a refund from a vendor is recorded', /debit note/i.test(dialog));
}

console.log('\n8. the rupee helpers of fx.js say what they do (COST-15)');
{
  const src = readFileSync(`${ROOT}/functions/fx.js`, 'utf8');
  const head = (name) => {
    const at = src.indexOf(`function ${name}(`);
    return src.slice(src.lastIndexOf('/**', at), at);
  };
  check('toBasePkr says it is for amounts of zero or more and no live path uses it',
    /zero or more/i.test(head('toBasePkr')) && /no live path|not used/i.test(head('toBasePkr')), head('toBasePkr'));
  check('the console converts to the paisa, not to the whole rupee, and fx.js says so',
    /paisa/i.test(head('toBasePkr')), head('toBasePkr'));
  check('the standing-rate fallback is unchanged',
    /\(\(snap\.data\(\) \|\| \{\}\)\.rows \|\| \{\}\)\[code\(currency\)\]/.test(src));
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
