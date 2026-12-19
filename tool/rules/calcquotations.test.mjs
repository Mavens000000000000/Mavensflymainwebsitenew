/**
 * Quotation calculations (QA-01, QA-02, QA-15, QA-16), through the real
 * routes on an in-memory database. Made-up people only.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/calcquotations.test.mjs
 *
 * QA-01  amending a confirmed SAR quotation re-stamps the invoice at the
 *        amended quotation's ROE: paying the quoted SAR posts no exchange
 *        gain or loss and leaves nothing owed.
 * QA-02  a quotation with a line priced in rupees is invoiced in rupees;
 *        an all-riyal one in SAR at its own ROE.
 * QA-15  "Conversion" is one figure: confirmed out of made.
 * QA-16  a same-day or reversed stay is 0 nights with a note, never 1.
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const native = require('../../functions/quotation-native.js');
const confirmMod = require('../../functions/quotation-confirm.js');
const quotationInvoiceCurrency = (p) => (typeof confirmMod.quotationInvoiceCurrency === 'function'
  ? confirmMod.quotationInvoiceCurrency(p) : 'missing');
const { performance, conversionBy } = require('../../functions/quotation-link.js');
const { buildDocModel } = require('../../functions/quote-doc-model.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const db = memDb();
{ const ob = db.batch.bind(db); db.batch = () => { const b = ob(); if (!b.create) b.create = (ref, d) => b.set(ref, d); return b; }; }
const log = { info() {}, warn() {}, error() {} };
let who = '';
const app = createApp(db, { log, auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const base = `http://127.0.0.1:${srv.address().port}`;
const call = async (as, path, body) => {
  who = as;
  const r = await fetch(`${base}${path}`, { method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer x' }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const all = (col) => [...db.store.entries()].filter(([k]) => k.startsWith(`${col}/`))
  .map(([k, v]) => ({ id: k.slice(col.length + 1), ...v }));
const SALES = 'sana.sales@example.test', ACC = 'nida.accounts@example.test';
const staff = (email, name, department, role, perms) => db.doc(`staff/${email}`).set({ name, department, role,
  enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])) });
await staff(SALES, 'Sana Khalid', 'sales', 'staff', ['quotations.view', 'quotations.manage', 'invoices.view', 'invoices.create']);
await staff(ACC, 'Nida Akram', 'accounts', 'deptAdmin', ['accounts.view', 'accounts.post', 'invoices.view', 'invoices.create', 'quotations.view']);

const r2 = (v) => Math.round(v * 100) / 100;
// The builder's own pricing grammar for these lines (no discount):
// riyal lines as they are, rupee lines at the ROE; PKR rounded to 0dp,
// SAR to 2dp, as the Dart client sends them.
function totals(lines, roe) {
  const nights = (h) => Math.max(0, Math.round((Date.parse(h.checkOut) - Date.parse(h.checkIn)) / 864e5));
  const hotelSar = (lines.hotels || []).reduce((a, h) => {
    const own = h.rateSar * (h.basis === 'Per Room' ? h.rooms : h.pax) * nights(h);
    return a + (h.currency === 'PKR' ? own / roe : own);
  }, 0);
  const visa = (lines.visas || []).reduce((a, v) => a + v.rateSar * v.pax, 0);
  const conv = (arr) => (arr || []).reduce((a, l) => a + (l.currency === 'PKR' ? l.rate * l.qty / roe : l.rate * l.qty), 0);
  const grossSar = hotelSar + visa + conv(lines.transport) + conv(lines.services);
  const grossPkr = grossSar * roe;
  return { grossTotalSar: r2(grossSar), grossTotalPkr: Math.round(grossPkr),
    netTotalSar: r2(grossPkr / roe), netTotalPkr: Math.round(grossPkr) };
}
async function saveQ(number, { typeCode, lines, roe, status = 'Sent' }) {
  const t = totals(lines, roe);
  const quotation = { typeCode, clientType: 'B2C', customer: { name: 'Imaginary Traveller' },
    trip: { adults: 2, children: 0, infants: 0, preparedBy: 'Sana Khalid' },
    lines: { hotels: [], visas: [], transport: [], services: [], ...lines },
    pricing: { roe, discountType: 'None', discountValue: null, discBlank: true, ...t }, payments: [], status };
  await native.writeQuotation(db, { number, quotation, by: SALES });
  await db.doc(`quotations/${number}`).set({ createdBy: SALES }, { merge: true });
  return t;
}
const pkDay = new Date(Date.now() + 5 * 3600e3).toISOString().slice(0, 10);
const setRate = (rate) => db.doc(`fxDailyRates/${pkDay}_SAR_PKR`)
  .set({ date: pkDay, from: 'SAR', to: 'PKR', rate: String(rate), status: 'live' });
const invOf = (q) => all('invoices').find((i) => i.quotationNumber === q && i.kind === 'invoice') || {};
const fxJournals = (id) => all('finTxns').filter((t) => t.invoiceId === id && /Exchange/i.test(String(t.description || '')));
const body = (items, extra = {}) => ({ customerName: 'Imaginary Traveller', phone: '03001112223', dept: 'umrah',
  discountPkr: 0, items, ...extra });

console.log('\nQA-02  the invoice currency follows the lines');
{
  check('no rupee line: SAR', quotationInvoiceCurrency({ lines: { visas: [{ visaType: 'Umrah', pax: 2, rateSar: 500 }] } }) === 'SAR');
  check('a priced rupee service line: PKR', quotationInvoiceCurrency({ lines: { services: [{ service: 'Air LHE-JED', qty: 2, rate: 85000, currency: 'PKR' }] } }) === 'PKR');
  check('a rupee line with a blank name counts for nothing',
    quotationInvoiceCurrency({ lines: { services: [{ service: '', qty: 2, rate: 85000, currency: 'PKR' }] } }) === 'SAR');
  check('a hotel priced in rupees: PKR', quotationInvoiceCurrency({ lines: { hotels: [{ hotel: 'Imaginary Lodge',
    currency: 'PKR', basis: 'Per Room', rooms: 1, pax: 2, rateSar: 15000, checkIn: '2027-01-10', checkOut: '2027-01-12' }] } }) === 'PKR');

  // An air-ticket quotation priced in rupees only.
  await setRate(76);
  const Q = 'MFLY-TKT-2026-9101';
  const lines = { services: [{ service: 'Imaginary Air LHE-MED', route: 'LHE-MED', qty: 3, rate: 62500, currency: 'PKR', basis: 'Per Person' }] };
  const t = await saveQ(Q, { typeCode: 'TKT', roe: 76, lines });
  const c = await call(SALES, '/admin/quotation-confirm', { number: Q,
    invoice: body([{ title: 'Service: Imaginary Air LHE-MED x 3 @ PKR 62500', qty: 1, unitPkr: t.netTotalPkr }], { dept: 'ticketing' }) });
  const inv = invOf(Q);
  check('a rupee quotation is confirmed', c.status === 200, JSON.stringify(c.body));
  check('...as a rupee invoice: no SAR, no rate, no riyal total',
    !inv.currency && inv.fxRate === undefined && inv.totalFx === undefined, JSON.stringify(inv));
  const sale = all('finTxns').find((x) => x.invoiceId === inv.id && x.voucher === 'sale') || {};
  check('...and a rupee sale in the ledger', sale.amountPkr === 187500 && !sale.currency && sale.amountFx === undefined, JSON.stringify(sale));
  await setRate(76.8);
  const s = await call(ACC, '/admin/fx/settle', { invoiceId: inv.id, receivedFx: 2467.11, method: 'Cash' });
  check('no SAR receipt can be taken on it, so no false exchange gain', s.status === 400 && fxJournals(inv.id).length === 0, JSON.stringify(s));

  // A mixed quotation: a SAR visa and a rupee ticket.
  const M = 'MFLY-UMR-2026-9102';
  const mixed = { visas: [{ visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500 }],
    services: [{ service: 'Imaginary Air LHE-JED', qty: 2, rate: 85000, currency: 'PKR', basis: 'Per Person' }] };
  const tm = await saveQ(M, { typeCode: 'UMR', roe: 77, lines: mixed });
  const cm = await call(SALES, '/admin/quotation-confirm', { number: M, invoice: body([
    { title: 'Visa: Umrah Visa - Adult x 2 @ SAR 500', qty: 1, unitPkr: 77000,
      details: [{ l: 'Priced in SAR', v: 'SAR 1,000 at ROE 77' }] },
    { title: 'Service: Imaginary Air LHE-JED x 2 @ PKR 85000', qty: 1, unitPkr: 170000 }]) });
  const im = invOf(M);
  check('a mixed quotation is invoiced in rupees, for the quoted total', cm.status === 200 && !im.currency
    && im.items.reduce((a, i) => a + i.unitPkr, 0) === tm.netTotalPkr, JSON.stringify(im));
  check('...its riyal line says SAR x at ROE y', (im.items[0].details || []).some((d) => d.v === 'SAR 1,000 at ROE 77'));

  // An all-riyal quotation stays a SAR invoice at its own ROE.
  await setRate(78);
  const S = 'MFLY-HTL-2026-9103';
  const sarLines = { hotels: [{ hotel: 'Imaginary Hotel Madinah', city: 'Madinah', rooms: 2, pax: 4, basis: 'Per Room',
    checkIn: '2027-02-01', checkOut: '2027-02-04', rateSar: 450, extraBeds: 0, extraBedRatePerNightSar: 0 }] };
  const ts = await saveQ(S, { typeCode: 'HTL', roe: 75.5, lines: sarLines });
  await call(SALES, '/admin/quotation-confirm', { number: S,
    invoice: body([{ title: 'Hotel: Imaginary Hotel Madinah - 3 nights x 2 rooms @ SAR 450', qty: 1, unitPkr: ts.netTotalPkr }], { dept: 'hotels' }) });
  const is = invOf(S);
  check('an all-riyal quotation: SAR invoice at the quotation\'s ROE, not today\'s',
    is.currency === 'SAR' && is.fxRate === '75.5' && is.totalFx === 2700 && is.rateSource === 'quotation', JSON.stringify(is));
}

console.log('\nQA-01  amending re-stamps the invoice at the amended ROE');
{
  const Q = 'MFLY-HTL-2026-9201';
  const lines = { hotels: [{ hotel: 'Imaginary Hotel Makkah', city: 'Makkah', rooms: 1, pax: 2, basis: 'Per Room',
    checkIn: '2027-03-01', checkOut: '2027-03-06', rateSar: 200, extraBeds: 0, extraBedRatePerNightSar: 0 }] };
  const item = (pkr) => ({ title: 'Hotel: Imaginary Hotel Makkah - 5 nights x 1 rooms @ SAR 200', qty: 1, unitPkr: pkr });
  const t1 = await saveQ(Q, { typeCode: 'HTL', roe: 77, lines });
  await call(SALES, '/admin/quotation-confirm', { number: Q, invoice: body([item(t1.netTotalPkr)], { dept: 'hotels' }) });
  check('confirmed at 77: SAR 1,000', invOf(Q).fxRate === '77' && invOf(Q).totalFx === 1000);
  const t2 = await saveQ(Q, { typeCode: 'HTL', roe: 78, lines, status: 'Confirmed' });
  const a = await call(SALES, '/admin/quotation-amend', { number: Q, reason: 'ROE corrected to 78',
    invoice: body([item(t2.netTotalPkr)], { dept: 'hotels' }) });
  const inv = invOf(Q);
  check('the amend is taken', a.status === 200 && a.body.unchanged === false, JSON.stringify(a));
  check('the invoice now reads SAR 1,000 at 78 = Rs 78,000', inv.fxRate === '78' && inv.totalFx === 1000
    && inv.rateSource === 'quotation' && inv.items.reduce((s, i) => s + i.unitPkr, 0) === 78000, JSON.stringify(inv));
  const sale = all('finTxns').find((x) => x.invoiceId === inv.id && x.voucher === 'sale') || {};
  check('the ledger sale follows: Rs 78,000 = SAR 1,000 at 78', sale.amountPkr === 78000 && sale.amountFx === 1000
    && Number(sale.fxRate) === 78, JSON.stringify(sale));
  await setRate(78);
  const s = await call(ACC, '/admin/fx/settle', { invoiceId: inv.id, receivedFx: 1000, method: 'Bank Transfer' });
  const after = invOf(Q);
  check('receiving the quoted SAR 1,000 at 78 clears it', s.status === 200 && after.status === 'paid'
    && after.paidPkr === 78000, JSON.stringify([s, after.status, after.paidPkr]));
  check('...with no exchange gain or loss posted', fxJournals(inv.id).length === 0, JSON.stringify(fxJournals(inv.id)));

  // The rate going down: the customer can pay the SAR they were quoted.
  const V = 'MFLY-VSA-2026-9202';
  const vl = { visas: [{ visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 617 }] };
  const vi = (pkr) => ({ title: 'Visa: Umrah Visa - Adult x 2 @ SAR 617', qty: 1, unitPkr: pkr });
  const v1 = await saveQ(V, { typeCode: 'VSA', roe: 78, lines: vl });
  await call(SALES, '/admin/quotation-confirm', { number: V, invoice: body([vi(v1.netTotalPkr)], { dept: 'visas' }) });
  const v2 = await saveQ(V, { typeCode: 'VSA', roe: 76.5, lines: vl, status: 'Confirmed' });
  await call(SALES, '/admin/quotation-amend', { number: V, reason: 'ROE corrected to 76.5', invoice: body([vi(v2.netTotalPkr)], { dept: 'visas' }) });
  await setRate(76.5);
  const sv = await call(ACC, '/admin/fx/settle', { invoiceId: invOf(V).id, receivedFx: 1234, method: 'Cash' });
  check('ROE lowered: the quoted SAR 1,234 is taken and clears the invoice', sv.status === 200
    && invOf(V).status === 'paid' && fxJournals(invOf(V).id).length === 0, JSON.stringify(sv));

  // Part-paid at one rate: the rate cannot move under the money received.
  const P = 'MFLY-VSA-2026-9203';
  const p1 = await saveQ(P, { typeCode: 'VSA', roe: 77, lines: vl });
  await call(SALES, '/admin/quotation-confirm', { number: P, invoice: body([vi(p1.netTotalPkr)], { dept: 'visas' }) });
  await setRate(77);
  await call(ACC, '/admin/fx/settle', { invoiceId: invOf(P).id, receivedFx: 500, method: 'Cash' });
  const p2 = await saveQ(P, { typeCode: 'VSA', roe: 78, lines: vl, status: 'Confirmed' });
  const ap = await call(SALES, '/admin/quotation-amend', { number: P, reason: 'ROE corrected to 78', invoice: body([vi(p2.netTotalPkr)], { dept: 'visas' }) });
  check('part-paid at 77: a new ROE is refused in plain words, the invoice is untouched',
    ap.status === 409 && /cannot change now/.test(ap.body.error) && invOf(P).fxRate === '77', JSON.stringify(ap));

  // A SAR invoice whose quotation gains a rupee line is not re-billed in riyals.
  const R = 'MFLY-UMR-2026-9204';
  const r1 = await saveQ(R, { typeCode: 'UMR', roe: 77, lines: vl });
  await call(SALES, '/admin/quotation-confirm', { number: R, invoice: body([vi(r1.netTotalPkr)]) });
  const withTicket = { ...vl, services: [{ service: 'Imaginary Air LHE-JED', qty: 2, rate: 85000, currency: 'PKR' }] };
  const r2t = await saveQ(R, { typeCode: 'UMR', roe: 77, lines: withTicket, status: 'Confirmed' });
  const ar = await call(SALES, '/admin/quotation-amend', { number: R, reason: 'Tickets added',
    invoice: body([vi(95018), { title: 'Service: Imaginary Air LHE-JED x 2 @ PKR 85000', qty: 1, unitPkr: r2t.netTotalPkr - 95018 }]) });
  check('a rupee line added to a SAR invoice is refused, nothing written', ar.status === 409
    && /never billed as riyals/.test(ar.body.error) && invOf(R).items.length === 1, JSON.stringify(ar));

  // An invoice raised in SAR before the rule, for a quotation with a
  // rupee line, is left as it stands when Update is pressed with no change.
  const L = 'MFLY-UMR-2026-9205';
  const legacyLines = { ...vl, services: [{ service: 'Imaginary Air LHE-JED', qty: 2, rate: 85000, currency: 'PKR' }] };
  const lt = await saveQ(L, { typeCode: 'UMR', roe: 77, lines: legacyLines });
  const legacyItems = [vi(95018), { title: 'Service: Imaginary Air LHE-JED x 2 @ PKR 85000', qty: 1, unitPkr: lt.netTotalPkr - 95018 }];
  await db.doc('invoices/qtn_legacy').set({ number: 'MF-INV-LEGACY-1', kind: 'invoice', status: 'unpaid', quotationNumber: L,
    customerName: 'Imaginary Traveller', items: legacyItems.map((i) => ({ ...i, details: [] })), discountPkr: 0, paidPkr: 0, currency: 'SAR', fxRate: '77',
    totalFx: lt.netTotalSar, rateSource: 'quotation', createdBy: SALES, createdAt: '2026-12-01T05:00:00.000Z' });
  const before = JSON.stringify(db.store.get('invoices/qtn_legacy'));
  const al = await call(SALES, '/admin/quotation-amend', { number: L, reason: 'Pressed again', invoice: body(legacyItems) });
  check('an old SAR invoice is left exactly as it stands', al.status === 200 && al.body.unchanged === true
    && JSON.stringify(db.store.get('invoices/qtn_legacy')) === before, JSON.stringify(al));

  // An unchanged amend stays unchanged.
  const u = await call(SALES, '/admin/quotation-amend', { number: Q, reason: 'Pressed again',
    invoice: body([item(t2.netTotalPkr)], { dept: 'hotels' }) });
  check('amending again with nothing changed writes nothing', u.status === 200 && u.body.unchanged === true, JSON.stringify(u));
}

console.log('\nQR-2  an old SAR invoice of a quotation with a rupee line');
{
  // Before QA-02 every quotation was invoiced in SAR, so an invoice like
  // this one stands for every confirmed quotation with an air ticket.
  // It is written as the live code wrote it: SAR at the quotation's ROE,
  // the old client's wording in the details.
  await setRate(77);
  const M = 'MFLY-UMR-2026-9301';
  const mixed = (tickets) => ({ visas: [{ visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500, duration: '30 days' }],
    services: [{ service: 'Imaginary Air LHE-JED', route: 'LHE-JED', qty: tickets, rate: 85000, currency: 'PKR', basis: 'Per Ticket' }] });
  const oldVisa = { title: 'Visa: Umrah Visa - Adult x 2 @ SAR 500 (30 days)', qty: 1, unitPkr: 77000, details: [
    { l: 'Visa type', v: 'Umrah Visa' }, { l: 'Category', v: 'Adult' }, { l: 'Duration', v: '30 days' },
    { l: 'Travellers', v: '2' }, { l: 'Calculation', v: '2 × PKR 38,500 per adult = PKR 77,000' }] };
  const ticket = (n) => ({ title: `Service: Imaginary Air LHE-JED - LHE-JED x ${n} @ PKR 85000`, qty: 1, unitPkr: n * 85000,
    details: [{ l: 'Service', v: 'Imaginary Air LHE-JED' }, { l: 'Quantity', v: String(n) },
      { l: 'Calculation', v: `${n} × PKR 85,000 (per ticket) = PKR ${(n * 85000).toLocaleString('en-US')}` }] });
  const t = await saveQ(M, { typeCode: 'UMR', roe: 77, lines: mixed(2), status: 'Confirmed' });
  await db.doc('invoices/qtn_old_mixed').set({ number: 'MF-INV-OLD-2', kind: 'invoice', status: 'unpaid', quotationNumber: M,
    customerName: 'Imaginary Traveller', items: [oldVisa, ticket(2)], discountPkr: 0, discountPct: 0, paidPkr: 0,
    currency: 'SAR', fxRate: '77', totalFx: t.netTotalSar, rateSource: 'quotation', createdBy: SALES,
    createdAt: '2026-12-01T05:00:00.000Z' });
  const before = JSON.stringify(db.store.get('invoices/qtn_old_mixed'));
  const ledgerBefore = all('finTxns').length;
  // Update pressed with NOTHING changed in the lines: the new client
  // words the riyal line differently (QA-02 "Priced in SAR", QA-12).
  const newVisa = { ...oldVisa, details: [
    { l: 'Visa type', v: 'Umrah Visa' }, { l: 'Category', v: 'Adult' }, { l: 'Duration', v: '30 days' },
    { l: 'Travellers', v: '2' }, { l: 'Priced in SAR', v: 'SAR 1,000 at ROE 77' },
    { l: 'Calculation', v: '2 × PKR 38,500 per adult = PKR 77,000' }] };
  const same = await call(SALES, '/admin/quotation-amend', { number: M, reason: 'Pressed again', invoice: body([newVisa, ticket(2)]) });
  check('same amounts, new wording: taken, nothing changed', same.status === 200 && same.body.unchanged === true, JSON.stringify(same));
  check('...staff are told why it was left as it stands', /left exactly as it stands/.test(same.body.note || ''), String(same.body.note));
  check('...the old invoice and the ledger are untouched', JSON.stringify(db.store.get('invoices/qtn_old_mixed')) === before
    && all('finTxns').length === ledgerBefore);
  // A real change: one more ticket. Never billed as riyals.
  const t3 = await saveQ(M, { typeCode: 'UMR', roe: 77, lines: mixed(3), status: 'Confirmed' });
  const more = await call(SALES, '/admin/quotation-amend', { number: M, reason: 'One more ticket',
    invoice: body([newVisa, ticket(3)]) });
  check('a change of amount is refused, the invoice untouched', more.status === 409
    && JSON.stringify(db.store.get('invoices/qtn_old_mixed')) === before && t3.netTotalPkr === 332000, JSON.stringify(more));
  check('...in words true for an old record: cancel and confirm again, never "take the rupee line off"',
    /Ask Accounts to cancel invoice MF-INV-OLD-2, then confirm the quotation again: it will be invoiced in rupees/.test(more.body.error)
    && !/Take the rupee line off|now has/.test(more.body.error), more.body.error);

  // An old air-ticket-only SAR invoice: the same rule.
  const T = 'MFLY-TKT-2026-9302';
  const tl = (n) => ({ services: [{ service: 'Imaginary Air LHE-JED', route: 'LHE-JED', qty: n, rate: 85000, currency: 'PKR', basis: 'Per Ticket' }] });
  const tt = await saveQ(T, { typeCode: 'TKT', roe: 77, lines: tl(2), status: 'Confirmed' });
  await db.doc('invoices/qtn_old_ticket').set({ number: 'MF-INV-OLD-3', kind: 'invoice', status: 'unpaid', quotationNumber: T,
    customerName: 'Imaginary Traveller', items: [ticket(2)], discountPkr: 0, discountPct: 0, paidPkr: 0,
    currency: 'SAR', fxRate: '77', totalFx: tt.netTotalSar, rateSource: 'quotation', createdBy: SALES,
    createdAt: '2026-12-01T05:00:00.000Z' });
  const tBefore = JSON.stringify(db.store.get('invoices/qtn_old_ticket'));
  const tSame = await call(SALES, '/admin/quotation-amend', { number: T, reason: 'Pressed again',
    invoice: body([{ ...ticket(2), details: [{ l: 'Service', v: 'Imaginary Air LHE-JED' }] }], { dept: 'ticketing' }) });
  check('old ticket invoice, same amounts: left as it stands', tSame.status === 200 && tSame.body.unchanged === true
    && JSON.stringify(db.store.get('invoices/qtn_old_ticket')) === tBefore, JSON.stringify(tSame));
  await saveQ(T, { typeCode: 'TKT', roe: 77, lines: tl(3), status: 'Confirmed' });
  const tMore = await call(SALES, '/admin/quotation-amend', { number: T, reason: 'One more ticket',
    invoice: body([ticket(3)], { dept: 'ticketing' }) });
  check('old ticket invoice, a third ticket: refused, untouched', tMore.status === 409
    && /Ask Accounts to cancel invoice MF-INV-OLD-3/.test(tMore.body.error)
    && JSON.stringify(db.store.get('invoices/qtn_old_ticket')) === tBefore, JSON.stringify(tMore));
}

console.log('\nQR-3  a saved line in dollars or dirhams is never invoiced as riyals');
{
  const { quotationOtherCurrencyLine } = confirmMod;
  check('SAR, PKR, blank and unpriced lines pass', quotationOtherCurrencyLine({ lines: {
    transport: [{ service: 'Bus', qty: 1, rate: 300, currency: 'SAR' }, { service: 'Van', qty: 0, rate: 100, currency: 'USD' }],
    services: [{ service: 'Tour', qty: 1, rate: 50, currency: '' }, { service: 'Air', qty: 1, rate: 9000, currency: 'pkr' },
      { service: '', qty: 1, rate: 75, currency: 'USD' }] } }) === null);
  await setRate(76);
  const U = 'MFLY-TRN-2026-9401';
  const lines = { services: [{ service: 'Imaginary Desert Tour', qty: 2, rate: 75, currency: 'USD', basis: 'Per Person' }] };
  await saveQ(U, { typeCode: 'TRN', roe: 76, lines });
  const c = await call(SALES, '/admin/quotation-confirm', { number: U,
    invoice: body([{ title: 'Service: Imaginary Desert Tour x 2 @ USD 75', qty: 1, unitPkr: 11400 }]) });
  check('confirm of a saved USD line is refused in plain words, no invoice', c.status === 409
    && /The line "Imaginary Desert Tour" is in USD\. A quotation is priced in SAR or PKR/.test(c.body.error)
    && !invOf(U).id, JSON.stringify(c));
  // Confirmed in riyals, then an AED line saved on it: Update is refused.
  const A = 'MFLY-UMR-2026-9402';
  const vl = { visas: [{ visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500 }] };
  const ta = await saveQ(A, { typeCode: 'UMR', roe: 76, lines: vl });
  await call(SALES, '/admin/quotation-confirm', { number: A,
    invoice: body([{ title: 'Visa: Umrah Visa - Adult x 2 @ SAR 500', qty: 1, unitPkr: ta.netTotalPkr }]) });
  const aBefore = JSON.stringify(invOf(A));
  await saveQ(A, { typeCode: 'UMR', roe: 76, lines: { ...vl,
    transport: [{ service: 'Imaginary Coach', qty: 3, rate: 180, currency: 'AED' }] }, status: 'Confirmed' });
  const a = await call(SALES, '/admin/quotation-amend', { number: A, reason: 'Coach added',
    invoice: body([{ title: 'Visa: Umrah Visa - Adult x 2 @ SAR 500', qty: 1, unitPkr: ta.netTotalPkr },
      { title: 'Transport: Imaginary Coach x 3 @ AED 180', qty: 1, unitPkr: 41040 }]) });
  check('Update invoice with an AED line is refused, the invoice untouched', a.status === 409
    && /is in AED/.test(a.body.error) && JSON.stringify(invOf(A)) === aBefore, JSON.stringify(a));
}

console.log('\nQA-15  one conversion figure');
{
  const qs = [
    { number: 'Q1', preparedBy: 'Bilal Aziz', type: 'UMR', clientType: 'B2C', status: 'Confirmed', netTotalPkr: 100 },
    { number: 'Q2', preparedBy: 'Bilal Aziz', type: 'UMR', clientType: 'B2C', status: 'Confirmed', netTotalPkr: 100 },
    { number: 'Q3', preparedBy: 'Bilal Aziz', type: 'UMR', clientType: 'B2C', status: 'Sent', netTotalPkr: 100 },
  ];
  const invs = [
    { quotationNumber: 'Q1', kind: 'invoice', status: 'cancelled', totalPkr: 100, paidPkr: 0 },
    { quotationNumber: 'Q2', kind: 'invoice', status: 'unpaid', totalPkr: 100, paidPkr: 0 },
  ];
  const perf = performance(qs, invs)[0];
  const byType = conversionBy(qs, 'type', invs)[0];
  check('by employee and by type agree: 2 of 3 confirmed = 67%', perf.conversionPct === 67
    && byType.conversionPct === 67, JSON.stringify([perf.conversionPct, byType.conversionPct]));
  check('invoiced stays its own column', perf.invoiced === 1 && perf.confirmed === 2);
}

console.log('\nQA-16  nights of a stay on the customer document');
{
  const nightsRow = (checkIn, checkOut) => {
    const m = buildDocModel({ service: 'Hotel', city: 'Madinah', checkIn, checkOut, adults: 3 }, 42000);
    const rows = m.sections.flatMap((s) => s.rows || []);
    const r = rows.find((x) => (x.label || x.l || x[0]) === 'Nights');
    return r ? (r.value || r.v || r[1]) : null;
  };
  check('a 3-night stay reads 3', nightsRow('2027-03-05', '2027-03-08') === '3', String(nightsRow('2027-03-05', '2027-03-08')));
  check('a same-day stay reads 0 with a note, not 1', /^0 /.test(String(nightsRow('2027-03-05', '2027-03-05'))),
    String(nightsRow('2027-03-05', '2027-03-05')));
  check('a reversed stay reads 0 with a note, not 1', /^0 /.test(String(nightsRow('2027-03-08', '2027-03-02'))),
    String(nightsRow('2027-03-08', '2027-03-02')));
}

console.log(`\ncalcquotations: ${pass} passed, ${fail} failed`);
srv.close();
process.exit(fail ? 1 : 0);
