/**
 * The price of a hotel stay in the Posting Center (owner, 22 Dec: "I chose
 * SAR at the top but the rows ask for rupees", "the nights are not
 * calculated"): nights from the two dates, the four ways to charge, and one
 * figure everywhere. Whatever is typed, the invoice total, the sale entry in
 * the ledger, the amount of the row and the total the screen reports are the
 * same to the paisa, and so are the vendor bill and the cost of the row.
 *
 *  1. the money: every way to charge, in SAR and in PKR;
 *  2. the seven places that took a line for one unit;
 *  3. nights;
 *  4. what holds a row back, in words, while the others post;
 *  5. the rate of exchange: the day's, a changed one, one stored earlier;
 *  6. a price corrected before it is posted, with the pencil;
 *  7. a posted stay corrected, moved, reversed, posted again and changed on
 *     its invoice;
 *  8. a console from before 22 December with this server;
 *  9. one transaction as the real database runs it;
 * 10. the sentences, against the file the console is held against too;
 * 11. 320 random stories, seeded, with every figure compared after each step.
 *
 * Everything goes through the real routes. Every transaction runs inside a
 * guard that does what the real database does and the one in memory may not:
 * it refuses a read after a write and the 501st write.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/hotelpricing.test.mjs
 *
 * Every name, hotel and amount here is made up.
 */
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { ACCOUNTS, SALES, VISA_DESK, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');
const hp = require('../../functions/hotel-pricing.js');
const ta = require('../../functions/traveller-allocation.js');
const { totals, postInvoiceSale } = require('../../functions/invoice-ledger.js');
const { companyToday, showDate } = require('../../functions/visa-travel.js');
const { postGroup } = require('../../server/posting-post.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${typeof detail === 'string' ? detail : JSON.stringify(detail)}`}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const near = (a, b) => Math.abs(a - b) < 0.005;
const TODAY = companyToday();
const DAY = 86400000;
const YESTERDAY = companyToday(Date.now() - DAY);

/** What the guard caught in any transaction of this rig: it must stay empty. */
const broken = [];
/**
 * Every transaction of [db] as the real database runs it. `runs` counts the
 * reads and writes of each. `twice`: it is run again from the start, as on a
 * clash with somebody else, and what the first run wrote is thrown away.
 * `before` runs once, ahead of the next transaction that reads a row.
 */
function guard(db) {
  const g = { runs: [], twice: false, before: null };
  const run = db.runTransaction;
  db.runTransaction = (fn) => run((tx) => {
    const go = async (keep) => {
      const t = { reads: 0, writes: 0 };
      const stop = (why) => { broken.push(why); throw new Error(why); };
      const write = (k) => (ref, ...a) => {
        if (++t.writes > 500) stop('more than 500 writes in one transaction');
        return keep ? tx[k](ref, ...a) : undefined;
      };
      const out = await fn({ set: write('set'), create: write('create'), update: write('update'), delete: write('delete'),
        get: async (ref) => {
          if (t.writes) stop(`a read after a write (${ref.path || 'a question'})`);
          if (g.before && String(ref.path || '').startsWith('postingRows/')) { const f = g.before; g.before = null; await f(); }
          t.reads++;
          return tx.get(ref);
        } });
      if (keep) g.runs.push(t);
      return out;
    };
    return g.twice ? go(false).then(() => go(true)) : go(true);
  });
  return g;
}

/** A Posting Center with a Daily ROE of [sar] for today. */
async function world({ sar = '77' } = {}) {
  const w = await postingWorld();
  if (sar) w.put(`fxDailyRates/${TODAY}_SAR_PKR`, { date: TODAY, from: 'SAR', to: 'PKR', rate: sar, status: 'approved' });
  return Object.assign(w, {
    guard: guard(w.db),
    row: (id) => w.get(`postingRows/${id}`),
    inv: (n) => w.get(`invoices/${n}`),
    fin: (id) => w.get(`finTxns/${id}`),
    sale: (n) => w.get(`finTxns/sale_${n}`),
    docs: (col) => [...w.db.store.entries()].filter(([k]) => k.startsWith(`${col}/`)).map(([k, v]) => ({ id: k.slice(col.length + 1), ...v })),
    /** The records of changed rates of exchange. */
    changedRates: () => w.docs('fxOverrides').map((x) => [x.document, x.currency, x.autoRate, x.appliedRate, x.reason, x.byName]),
    shown: async (id, as = ACCOUNTS) => (await w.call(as, '/admin/posting/rows?service=hotel')).body.rows.find((r) => r.id === id),
    post: (ids, body = {}) => w.call(ACCOUNTS, '/admin/posting/post', { ids, agentId: 'AG1', roeReasons: {}, ...body }),
    edit: (id, body) => w.call(ACCOUNTS, '/admin/posting/edit-posted', { id, ...body }),
    update: (id, body) => w.call(ACCOUNTS, '/admin/posting/update', { id, ...body }),
  });
}
/** Four nights in two rooms for four guests, unless said otherwise. */
const stay = (n, fields = {}, extra = {}) => ({ service: 'hotel', state: 'imported', line: 1, key: `test guest ${n}`,
  agentId: '', agentName: '', posting: null, cost: null,
  fields: { name: `Test Guest ${n}`, hotel: 'Sample Tower Makkah', city: 'Makkah', checkIn: '2027-01-10', checkOut: '2027-01-14',
    rooms: 2, guests: 4, roomType: '', confirmationNumber: '', agent: '', salePkr: 0, note: '', ...fields }, ...extra });
const P = (basis, rate, currency = 'SAR', roe = '77', extra = {}) => ({ basis, rate: String(rate), currency,
  roe: currency === 'PKR' ? '' : String(roe), roeReason: '', ...extra });
const facts = (line) => Object.fromEntries(((line || {}).details || []).map((d) => [d.l, d.v]));
/** One stay posted at price [p] (and cost [c] of vendor one). */
async function posted(p, c, fields = {}, opt = {}) {
  const w = await world(opt);
  w.put('postingRows/h1', stay('One', fields));
  const r = await w.post(['h1'], { pricing: { rates: { h1: p }, costs: c ? { h1: c } : {} },
    ...(c ? { costs: { h1: { vendorId: 'V1', costPkr: opt.costPkr } } } : {}), ...(opt.body || {}) });
  if (r.status !== 200 || (r.body.postings || []).length !== 1) throw new Error(`not posted: ${JSON.stringify(r.body)}`);
  w.updates.length = 0;
  return { w, invoice: r.body.postings[0].invoice, told: r.body.postings[0] };
}

console.log('\n1. the money: one figure everywhere');
{
  // [basis, rate, currency, roe] of the sale and of the cost, and by hand:
  // quantity, unit price and amount in rupees of each.
  for (const [what, sale, cost, sold, spent] of [
    ['per room per night, SAR', ['perRoomNight', '470', 'SAR', '77'], ['perRoomNight', '400', 'SAR', '77'], [8, 36190, 289520], [8, 30800, 246400]],
    ['per room per night, PKR', ['perRoomNight', '36,190', 'PKR'], ['perRoomNight', '30800.50', 'PKR'], [8, 36190, 289520], [8, 30800.5, 246404]],
    ['per person per night, SAR', ['perPerson', '470', 'SAR', '77'], ['total', '5000', 'SAR', '77'], [16, 36190, 579040], [1, 385000, 385000]],
    ['per person per night, PKR', ['perPerson', '9000', 'PKR'], ['perPerson', '8000', 'PKR'], [16, 9000, 144000], [16, 8000, 128000]],
    ['per person for the stay, SAR', ['perPersonStay', '470', 'SAR', '77'], ['perPersonStay', '400', 'SAR', '77'], [4, 36190, 144760], [4, 30800, 123200]],
    ['per person for the stay, PKR', ['perPersonStay', '60000', 'PKR'], ['perPersonStay', '50000', 'PKR'], [4, 60000, 240000], [4, 50000, 200000]],
    ['a total, SAR', ['total', '3760', 'SAR', '77'], ['total', '3200', 'SAR', '77'], [1, 289520, 289520], [1, 246400, 246400]],
    ['a total, PKR', ['total', '289,520.75', 'PKR'], ['total', '246400', 'PKR'], [1, 289520.75, 289520.75], [1, 246400, 246400]],
    ['a rate and an exchange rate with decimals', ['perRoomNight', '470.55', 'SAR', '77.355'], ['perPerson', '99.95', 'SAR', '77.355'],
      [8, 36399.4, 291195.2], [16, 7731.63, 123706.08]],
  ]) {
    const { w, invoice, told } = await posted(P(...sale), P(...cost), {}, { sar: sale[3] || cost[3] || '77' });
    const inv = w.inv(invoice), line = inv.items[0], row = w.row('h1'), bill = w.fin(`${invoice}-COST-1`);
    check(`${what}: invoice total = sale entry = row = what the screen is told: ${sold[2]}`,
      [sp.invoiceTotal(inv), totals(inv).total, w.sale(invoice).amountPkr, row.fields.salePkr, row.posting.amountPkr, told.totalPkr,
        (await w.shown('h1')).posting.amountPkr].every((n) => n === sold[2]),
      [sp.invoiceTotal(inv), w.sale(invoice).amountPkr, row.fields.salePkr, row.posting, told.totalPkr, line]);
    check(`  the line is ${sold[0]} x ${sold[1]}, as the invoice editor writes a hotel line`,
      line.qty === sold[0] && line.unitPkr === sold[1] && line.postingRowId === 'h1', line);
    check(`  vendor bill = cost of the row = what the screen is told: ${spent[2]}`,
      [bill.amountPkr, row.cost.costPkr, told.costPkr].every((n) => n === spent[2]), [bill, row.cost, told]);
    w.close();
  }
}

console.log('\n2. the seven places that took a line for one unit');
{
  const NIGHTLY = P('perRoomNight', '470'), COST = P('perRoomNight', '400');
  // 1. the sale entry in the ledger: two rows on one invoice.
  const w = await world();
  w.put('postingRows/a', stay('One'));
  w.put('postingRows/b', stay('Two', { rooms: 1 }));
  const r = await w.post(['a', 'b'], { pricing: { rates: { a: NIGHTLY, b: NIGHTLY } } });
  const no = r.body.postings[0].invoice;
  check('1. the ledger has the whole stays (289,520 + 144,760), not two nights of one room',
    w.sale(no).amountPkr === 434280 && r.body.postings[0].totalPkr === 434280, w.sale(no));
  w.close();
}
{
  // 2. a correction of the row writes its line anew: total with total.
  const { w, invoice } = await posted(P('perRoomNight', '470'));
  const r = await w.edit('h1', { fields: { name: 'Test Guest Nine' } });
  const line = w.inv(invoice).items[0];
  check('2. another name: 8 x 36,190 stays, with its nights and its sum', r.status === 200 && line.qty === 8 && line.unitPkr === 36190
    && line.title.endsWith('Test Guest Nine') && facts(line).Nights === '4' && / = PKR 289,520$/.test(facts(line).Calculation || '')
    && w.sale(invoice).amountPkr === 289520 && w.row('h1').posting.amountPkr === 289520, [r.body, line]);
  // What eight nights came to, typed as the price of one: the new line for
  // one unit is then the old one in all, and it is another line all the same.
  const typo = await w.edit('h1', { fields: {}, pricing: P('perRoomNight', '289520', 'PKR') });
  const now = [w.sale(invoice).amountPkr, w.row('h1').fields.salePkr, w.row('h1').posting.amountPkr, sp.invoiceTotal(w.inv(invoice))];
  check('   the amount of the stay typed as the price of a night is 8 x 289,520 everywhere', typo.status === 200
    && w.inv(invoice).items[0].qty === 8 && now.every((n) => n === 2316160), [typo.body, now, w.inv(invoice).items[0]]);
  w.close();
}
{
  // 3. a line without its stamp is found by its title and its total.
  const items = [{ title: 'A', qty: 8, unitPkr: 36190 }, { title: 'A', qty: 1, unitPkr: 36190 }];
  check('3. a line is found by its title and what it charges in all', sp.lineIndexForRow(items, 'x', 'A', 289520) === 0
    && sp.lineIndexForRow(items, 'x', 'A', 36190) === 1, [sp.lineIndexForRow(items, 'x', 'A', 289520), sp.lineIndexForRow(items, 'x', 'A', 36190)]);
}
{
  // 4. a stay picked into an invoice has its amount on that invoice alone.
  const row = stay('One', {}, { posting: { invoice: 'MF-INV-1', via: 'invoice', account: 'agent' } });
  const inv = (qty, unitPkr, extra = {}) => ({ number: 'MF-INV-1', customerName: 'Test Agent One', items: [{
    title: 'Sample Tower Makkah, Makkah — Test Guest One', qty, unitPkr, details: [], ...extra }] });
  check('4. the console is shown what the line charges in all, not one night of it',
    sp.publicRow('h1', row, inv(8, 36190), 0).fields.salePkr === 289520
    && sp.publicRow('h1', row, inv(8, 36190), 0).posting.amountPkr === 289520, sp.publicRow('h1', row, inv(8, 36190), 0).fields);
  const visa = { service: 'visa', state: 'imported', fields: { name: 'Test Traveller One', visaType: 'Umrah' },
    posting: { invoice: 'MF-INV-1', via: 'invoice', account: 'agent' } };
  const group = { number: 'MF-INV-1', items: [{ title: 'Umrah visa x 3', qty: 3, unitPkr: 45000, details: [
    { l: 'Traveller 1', v: 'Test Traveller One' }, { l: 'Traveller 2', v: 'Test Traveller Two' }, { l: 'Traveller 3', v: 'Test Traveller Three' }] }] };
  check('   and one of three visas on one line still reads the price of one', sp.publicRow('v', visa, group, 0).fields.salePkr === 45000);
}
{
  // 5. the total of the stay typed as the price of a night on the invoice.
  const { w, invoice } = await posted(P('perRoomNight', '470'));
  const inv = w.inv(invoice);
  const { postingRowId, ...line } = inv.items[0];
  w.put(`invoices/${invoice}`, { ...inv, items: [{ ...line, unitPkr: 289520 }] });
  const r = await w.call(SALES, '/admin/posting/sync-invoice', { number: invoice });
  check('5. 8 x 289,520 on the invoice is noticed, and the row says what is charged', r.body.amountSynced?.length === 1
    && w.row('h1').posting.amountPkr === 2316160 && w.row('h1').fields.salePkr === 2316160, [r.body, w.row('h1').posting]);
  w.close();
}
{
  // 6. a priced row picked into an invoice: the editor prices it itself.
  const w = await world();
  w.put('postingRows/h1', stay('One'));
  await w.update('h1', { fields: {}, pricing: P('perRoomNight', '470') });
  const picked = ta.publicRow('h1', w.row('h1'));
  const labels = picked.details.map((d) => d.l);
  check('6. picked into an invoice it brings its facts, never its old sum', picked.salePkr === 289520 && labels.includes('Nights')
    && labels.includes('Rooms') && !['Rate basis', 'Calculation', 'Priced at'].some((l) => labels.includes(l)), picked);
  w.close();
}

/** The reasons of the blocked rows of an answer, by row. */
const blockedOf = (r) => Object.fromEntries((r.body.blocked || []).map((b) => [b.id, b.reason]));
const WAITS = {
  rooms: 'Rooms not stated — needed to price per room per night',
  guests: 'Guests not stated — needed to price per person',
  dates: 'Dates missing — needed to price per night',
  sameDay: 'Same-day stay: 0 nights — price it as a total',
};

console.log('\n3. nights follow from the two dates');
{
  const clean = (f) => sp.cleanRow('hotel', { name: 'Test Guest', hotel: 'Sample Inn', ...f });
  const dates = (checkIn, checkOut, nights) => clean({ checkIn, checkOut, nights });
  check('10 to 14 January is 4 nights, to the 11th 1, to the 10th 0', dates('2027-01-10', '2027-01-14').fields.nights === 4
    && dates('2027-01-10', '2027-01-11').fields.nights === 1 && dates('2027-01-10', '2027-01-10').fields.nights === 0);
  check('over the new year and the 29th of February', dates('30/12/2027', '02/01/2028').fields.nights === 3 && dates('2028-02-28', '2028-03-01').fields.nights === 2);
  check('a date missing: 0 nights, and nothing is wrong', [dates('2027-01-10', ''), dates('', '2027-01-14'), clean({})].every((c) => c.fields.nights === 0 && !c.errors.length && !c.notes.length));
  const soon = dates('2027-01-10', 'soon'), back = dates('2027-01-14', '2027-01-10');
  check('a date that is none, and a check-out before the check-in: 0 nights, and the row says why', soon.fields.nights === 0 && same(soon.errors, ['Check-out "soon" is not a date.'])
    && back.fields.nights === 0 && same(back.errors, ['Check-out is before check-in.']), [soon.errors, back.errors]);
  const agrees = ['4', 4, '4 nights', '5D/4N', '04', 'Nights: 4'].map((n) => dates('2027-01-10', '2027-01-14', n));
  check('the Nights of a sheet that agree say nothing', agrees.every((c) => c.fields.nights === 4 && !c.errors.length && !c.notes.length), agrees);
  const five = dates('10/01/2027', '14/01/2027', '5 nights');
  check('Nights that contradict the dates fail the row, in words', five.fields.nights === 4
    && same(five.errors, ['Nights 5 in the sheet, but 10 Jan 2027 to 14 Jan 2027 is 4 nights. Correct the dates or the nights.']), five);
  const day = dates('2027-01-10', '2027-01-10', '1'), one = dates('2027-01-10', '2027-01-11', '2');
  check('a day use that the sheet calls a night, and one night it calls two', /is 0 nights\./.test(day.errors[0] || '') && /is 1 night\./.test(one.errors[0] || ''), [day.errors, one.errors]);
  const words = dates('2027-01-10', '2027-01-14', 'tbc'), none = dates('', '', '4 nights'), zero = dates('2027-01-10', '2027-01-14', '0');
  check('Nights that are no number are a note, never an error', !words.errors.length && same(words.notes, ['Nights "tbc" not read; they follow from the dates.']), words);
  check('Nights without the dates are a note too, and 0 is a cell that says nothing', !none.errors.length && none.fields.nights === 0
    && same(none.notes, ['Nights 4 in the sheet, but check-in or check-out is missing; fill in the dates.']) && !zero.errors.length && !zero.notes.length, [none, zero]);
  const adults = clean({ guests: '2 adults', rooms: 'two', salePkr: '45000' });
  check('a count that cannot be read is a note: the row is good without it; for rooms the words stay', !adults.errors.length && adults.fields.guests === 0
    && adults.fields.rooms === 'two' && adults.fields.salePkr === 45000
    && same(adults.notes, ['Rooms "two" is not a whole number.', 'Guests "2 adults" not read; fill in later.']), adults);
  const pilgrim = sp.cleanRow('umrah', { name: 'Test Pilgrim', passportNumber: 'ZZ0000001', package: 'Sample package', nights: '14' });
  check('the nights of an Umrah package are typed, as ever', pilgrim.fields.nights === 14 && !('nights' in sp.cleanRow('visa', {}).fields));

  const w = await world();
  const sheet = [['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests'],
    ['Test Guest One', 'Sample Inn', 'Makkah', '10/01/2027', '14/01/2027', '2', '4'],
    ['Test Guest Two', 'Sample Inn', 'Makkah', '10/01/2027', '11/01/2027', '1', '2 adults'],
    ['Test Guest Three', 'Sample Inn', 'Makkah', '10/01/2027', '10/01/2027', '1', '2'],
    ['Test Guest Four', 'Sample Inn', 'Makkah', '', '', '', '']];
  const r = await w.call(VISA_DESK, '/admin/posting/import', { service: 'hotel', source: 'test.xlsx', table: sheet });
  const mine = await w.call(ACCOUNTS, '/admin/posting/import', { service: 'hotel', source: 'test.xlsx', table: sheet });
  const rows = (await w.call(ACCOUNTS, '/admin/posting/rows?service=hotel')).body.rows.sort((a, b) => a.line - b.line);
  check('a sheet comes in with the nights worked out, "2 adults" included', r.status === 403 && mine.body.count?.valid === 4
    && same(rows.map((x) => [x.fields.nights, x.fields.guests, x.state]), [[4, 4, 'imported'], [1, 0, 'imported'], [0, 2, 'imported'], [0, 0, 'imported']]), [mine.body, rows.map((x) => x.fields)]);
  w.put('postingRows/old', stay('Old', { agent: '' }));
  check('a row stored before there were nights has them when it is read', w.row('old').fields.nights === undefined && (await w.shown('old')).fields.nights === 4);
  const moved = await w.update('old', { fields: { checkOut: '2027-01-15', nights: 9 } });
  check('and they follow a corrected date, whatever a window sends', moved.status === 200 && same(moved.body.errors, []) && w.row('old').fields.nights === 5, [moved.body, w.row('old').fields]);
  w.close();
}

console.log('\n4. what holds a row back, in words, while the others post');
{
  const w = await world();
  const SAR = (basis) => P(basis, '470');
  const cases = {
    rooms: [{ rooms: 0 }, SAR('perRoomNight'), WAITS.rooms],
    guests: [{ guests: 0 }, SAR('perPerson'), WAITS.guests],
    stayGuests: [{ guests: 0 }, SAR('perPersonStay'), WAITS.guests],
    roomDates: [{ checkOut: '' }, SAR('perRoomNight'), WAITS.dates],
    guestDates: [{ checkIn: '', checkOut: '' }, SAR('perPerson'), WAITS.dates],
    dayUse: [{ checkOut: '2027-01-10' }, SAR('perRoomNight'), WAITS.sameDay],
    nothing: [{ rooms: 0, checkIn: '', checkOut: '' }, SAR('perRoomNight'), `${WAITS.rooms}. ${WAITS.dates}`],
    // Not one of them stops a total, nor a price that does not need it.
    asTotal: [{ rooms: 0, guests: 0, checkIn: '', checkOut: '' }, SAR('total'), 36190],
    noRooms: [{ rooms: 0 }, SAR('perPerson'), 579040],
    noDates: [{ checkIn: '', checkOut: '' }, SAR('perPersonStay'), 144760],
    fine: [{}, SAR('perRoomNight'), 289520],
  };
  for (const [id, [fields]] of Object.entries(cases)) w.put(`postingRows/${id}`, stay(id, fields));
  const r = await w.post(Object.keys(cases), { pricing: { rates: Object.fromEntries(Object.entries(cases).map(([id, c]) => [id, c[1]])) } });
  const said = blockedOf(r);
  for (const [id, [, p, want]] of Object.entries(cases)) {
    if (typeof want === 'string') check(`${p.basis}, ${id}: ${want}`, said[id] === want && !w.row(id).posting && w.row(id).fields.salePkr === 0, said[id]);
    else check(`${p.basis}, ${id}: posts at ${want}`, !said[id] && w.row(id).posting?.amountPkr === want, [said[id], w.row(id).posting]);
  }
  check('the four that could post are on one invoice', r.body.postings?.length === 1 && r.body.postings[0].rows === 4 && r.body.postings[0].totalPkr === 36190 + 579040 + 144760 + 289520, r.body.postings);
  w.close();
}
{
  // The cost of the same stay, and both sides at once.
  const w = await world();
  w.put('postingRows/a', stay('One', { rooms: 0 }));
  w.put('postingRows/b', stay('Two', { rooms: 0, guests: 0 }));
  w.put('postingRows/c', stay('Three'));
  const V = { vendorId: 'V1', costPkr: '' };
  const r = await w.post(['a', 'b', 'c'], { pricing: { rates: { a: P('total', '3760'), b: P('perRoomNight', '470'), c: P('total', '3760') },
    costs: { a: P('perRoomNight', '400'), b: P('perPerson', '400'), c: P('total', '3200') } }, costs: { a: V, b: V, c: { vendorId: '', costPkr: 246400 } } });
  const said = blockedOf(r);
  check('a cost waits for its count as the price does', said.a === WAITS.rooms, said);
  check('both sides are named, each count once', said.b === `${WAITS.rooms}. ${WAITS.guests}`, said);
  check('a cost without its vendor is held back, not left out', said.c === 'Vendor missing' && r.body.postings.length === 0, said);
  w.close();
}
{
  // A sum that does not add up.
  const w = await world();
  for (const id of ['a', 'b', 'c', 'd', 'e']) w.put(`postingRows/${id}`, stay(id));
  const cost = (costPkr) => ({ vendorId: 'V1', costPkr });
  const r = await w.post(['a', 'b', 'c', 'd', 'e'], {
    rates: { a: 40000, b: '434,280', c: 289520.9, d: 289520, e: '' },
    costs: { d: cost(246401.5), e: cost(246400) },
    pricing: { rates: { a: P('total', '470'), b: P('perRoomNight', '470'), c: P('perRoomNight', '470'), d: P('perRoomNight', '470'), e: P('perRoomNight', '470') },
      costs: { d: P('perRoomNight', '400'), e: P('perRoomNight', '400') } } });
  const said = blockedOf(r);
  check('SAR 470 at 77 beside PKR 40,000 is held back, in the words agreed', said.a === 'Working does not add up: SAR 470 at 77 is PKR 36,190, not PKR 40,000. Open the row again.', said.a);
  check('so is a window that had one room more than the row has now', said.b === 'Working does not add up: SAR 470 × 2 rooms × 4 nights at 77 is PKR 289,520, not PKR 434,280. Open the row again.', said.b);
  check('less than a rupee is the rounding of a window: the sum of the server is posted', !said.c && w.row('c').posting.amountPkr === 289520, [said.c, w.row('c').posting]);
  check('the cost is held to its own sum', said.d === 'Cost working does not add up: SAR 400 × 2 rooms × 4 nights at 77 is PKR 246,400, not PKR 246,401.50. Open the row again.', said.d);
  check('and a window that had no amount for it has shown nobody what would post', said.e === 'Working does not add up: SAR 470 × 2 rooms × 4 nights at 77 is PKR 289,520, not PKR 0. Open the row again.', said.e);
  check('only the one that adds up was posted', r.body.postings.length === 1 && r.body.postings[0].rows === 1 && w.docs('finTxns').length === 1, r.body);
  w.close();
}
{
  // The same for a visa, whose riyals were dropped without a word before.
  const w = await world();
  const visa = (n) => ({ service: 'visa', state: 'imported', line: 1, agentId: '', agentName: '', posting: null, cost: null,
    fields: { name: `Test Traveller ${n}`, passportNumber: `ZZ000000${n}`, visaType: 'Umrah', salePkr: 0 } });
  w.put('postingRows/a', visa(1));
  w.put('postingRows/b', visa(2));
  w.put('postingRows/c', visa(3));
  const r = await w.post(['a', 'b', 'c'], { rates: { a: 40000, b: 36190, c: 36190 },
    fx: { rates: { a: { currency: 'SAR', amount: 470, rate: 77 }, b: { currency: 'SAR', amount: 470, rate: 77 } } }, pricing: { rates: { c: P('total', '470') } } });
  const said = blockedOf(r);
  check('a visa in riyals that do not come to its rupees is held back too, the other posts', said.a === 'Working does not add up: SAR 470 at 77 is PKR 36,190, not PKR 40,000. Open the row again.'
    && facts(w.inv(r.body.postings[0]?.invoice)?.items[0])['Priced at'] === 'SAR 470 at ROE 77', [said, r.body.postings]);
  check('and only a stay is priced per room, night or person', said.c === 'Only a hotel row is priced by room, night or person.', said.c);
  w.close();
}
{
  // What cannot be read as a price is never guessed.
  const w = await world();
  const typed = { a: P('total', '77,5'), b: P('total', 'SAR 470'), c: { ...P('total', '470'), roe: '77,5' }, d: { ...P('total', '470'), roe: '' }, e: { ...P('total', '470'), basis: 'per person' },
    f: { ...P('total', '470'), currency: '' }, g: P('total', ''), h: P('perRoomNight', '99,999,999') };
  for (const id of Object.keys(typed)) w.put(`postingRows/${id}`, stay(id));
  const r = await w.post(Object.keys(typed), { pricing: { rates: typed } });
  const said = blockedOf(r);
  check('77,5 is not an amount, nor is SAR 470', said.a === 'The rate "77,5" is not an amount.' && said.b === 'The rate "SAR 470" is not an amount.', said);
  check('a rate of exchange with a comma, or none', /^Write the rate with a full stop/.test(said.c) && said.d === 'Enter the rate of exchange (ROE) of SAR.', said);
  check('an unknown way to charge, no currency, no rate', /^Say how the rate is charged/.test(said.e) && said.f === 'Choose the currency of the rate.' && said.g === 'Rate required', said);
  check('a sum no booking has', /^PKR [0-9,]+ is not a price\. Check the rate\.$/.test(said.h), said.h);
  check('nothing was posted, and no rate of exchange has a record', r.body.postings.length === 0 && !w.docs('invoices').length && !w.changedRates().length);
  w.close();
}

console.log('\n5. the rate of exchange');
const priced = (p, roe, marks) => { const x = hp.workOut({ ...hp.readPrice(P(...p, 'SAR', roe)).price, ...marks }, hp.stayOf(stay('x').fields)); return { pricing: x, pricedAt: hp.priceNote(x) }; };
{
  const w = await world();
  for (const id of ['a', 'b', 'c', 'd', 'e']) w.put(`postingRows/${id}`, stay(id));
  let r = await w.post(['a'], { pricing: { rates: { a: P('perRoomNight', '470') }, costs: { a: P('perRoomNight', '400') } }, costs: { a: { vendorId: 'V1' } } });
  check('the rate of the day leaves no record', r.body.postings.length === 1 && !w.changedRates().length && w.row('a').pricing.roeSource === 'daily' && w.row('a').pricing.roeDate === TODAY, w.row('a').pricing);
  r = await w.post(['b', 'c'], { pricing: { rates: { b: P('perRoomNight', '470', 'SAR', '78'), c: P('perRoomNight', '470') } } });
  check('a changed one waits for a reason, and says which; the other row posts', same(blockedOf(r), { b: "Say why the rate was changed: SAR 78, today's Daily ROE is 77." }) && r.body.postings[0]?.rows === 1 && !w.changedRates().length, r.body);
  r = await w.post(['b'], { pricing: { rates: { b: P('perRoomNight', '470', 'SAR', '78') } }, roeReasons: { 'SAR|78': 'ok' } });
  check('two letters are no reason', /^Say why/.test(blockedOf(r).b || ''), r.body);
  r = await w.post(['b', 'd', 'e'], { pricing: { rates: { b: P('perRoomNight', '470', 'SAR', '78'), d: P('perRoomNight', '480', 'SAR', '78.0'), e: P('total', '3760') },
    costs: { b: P('perRoomNight', '400', 'SAR', '78'), e: P('total', '3200', 'SAR', '77.5') } }, costs: { b: { vendorId: 'V1' }, e: { vendorId: 'V1' } },
  roeReasons: { 'SAR|78': 'Agreed with the agent', 'SAR|77.5': 'Vendor rate' } });
  const no = r.body.postings[0]?.invoice;
  check('with one it posts, and one reason serves both sides: a record per rate and side, on the invoice', r.body.postings[0]?.rows === 3 && same(w.changedRates(), [
    [no, 'SAR', '77', '78', 'Agreed with the agent', 'Test Accounts'], [`${no} vendor cost`, 'SAR', '77', '78', 'Agreed with the agent', 'Test Accounts'],
    [`${no} vendor cost`, 'SAR', '77', '77.5', 'Vendor rate', 'Test Accounts']]), [r.body, w.changedRates()]);
  check('and it stays with the price', w.row('b').pricing.roeSource === 'typed' && w.row('b').pricing.roeReason === 'Agreed with the agent' && w.row('b').pricedAt.roeReason === 'Agreed with the agent'
    && w.row('b').cost.pricing.roeReason === 'Agreed with the agent' && w.row('b').cost.fx.roeDate === TODAY, w.row('b'));
  w.close();
}
{
  // Saved yesterday at yesterday's rate: it posts as it was saved.
  const w = await world();
  w.put('postingRows/a', stay('One', { salePkr: 285760 }, { ...priced(['perRoomNight', '470'], '76', { roeSource: 'daily', roeDate: YESTERDAY }), agentId: 'AG1', agentName: 'Test Agent One' }));
  w.put('postingRows/b', stay('Two', { salePkr: 285760 }, priced(['perRoomNight', '470'], '76', { roeSource: 'daily', roeDate: YESTERDAY })));
  let r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['a'], roeReasons: {} });
  const no = r.body.postings[0]?.invoice;
  check('"Save posts it": a price saved yesterday posts as it was saved, and no question is asked', w.inv(no)?.items[0].unitPkr === 35720 && w.sale(no).amountPkr === 285760 && w.row('a').posting.amountPkr === 285760, r.body);
  check('its record says by itself which rate it is', same(w.changedRates(), [[no, 'SAR', '77', '76', `Priced on ${showDate(YESTERDAY)} at that day's Daily ROE.`, 'Test Accounts']]), w.changedRates());
  r = await w.post(['b'], { rates: { b: 289560 }, pricing: { rates: { b: P('perRoomNight', '476.25', 'SAR', '76') } } });
  check('the window that opened it sends the stored rate back, with another price: still no question', r.body.postings.length === 1 && w.row('b').pricing.roeDate === YESTERDAY && w.row('b').pricing.rate === 476.25 && w.changedRates().length === 2, [r.body, w.row('b').pricing]);
  w.close();
}
{
  // No rate for the day; a currency that is switched off, and on.
  const w = await world({ sar: '' });
  w.put('postingRows/a', stay('One'));
  w.put('postingRows/b', stay('Two'));
  let r = await w.post(['a', 'b'], { pricing: { rates: { a: P('total', '3760', 'SAR', '78'), b: P('total', '3760', 'AED', '76') } } });
  const no = r.body.postings[0]?.invoice;
  check('without any rate for the day the typed one is the rate, no reason asked, and the record says so', w.row('a').posting?.amountPkr === 293280
    && same(w.changedRates(), [[no, 'SAR', '', '78', 'No daily rate; rate entered on the transaction.', 'Test Accounts']]), [r.body, w.changedRates()]);
  check('a currency that is not switched on is refused in words', blockedOf(r).b === 'AED is not switched on.', r.body.blocked);
  w.put('fxCurrencies/AED', { name: 'Dirham', symbol: 'AED', decimals: 2, active: true });
  w.put('settings/fxRates', { rows: { AED: { agency: '76' } } });
  r = await w.post(['b'], { pricing: { rates: { b: P('total', '3760', 'AED', '76') } } });
  check('switched on, the standing table is its rate, and leaves no record', r.body.postings.length === 1 && w.row('b').pricing.roeSource === 'standing' && w.changedRates().length === 1, w.row('b').pricing);
  w.put('postingRows/c', stay('Three'));
  r = await w.post(['c'], { pricing: { rates: { c: P('total', '3760', 'AED', '75') } } });
  check('another one than that asks as well', blockedOf(r).c === 'Say why the rate was changed: AED 75, the standing rate is 76.', r.body.blocked);
  w.close();
}
{
  // A posting that fails after its record was written.
  const w = await world();
  w.put('postingRows/a', stay('One'));
  const next = `MF-INV-${new Date().toISOString().slice(0, 10).replace(/-/g, '')}-0001`;
  w.put(`finTxns/sale_${next}`, { voucher: 'sale', refNo: next, amountPkr: 5, voided: false });
  const body = { pricing: { rates: { a: P('perRoomNight', '470', 'SAR', '78') } }, roeReasons: { 'SAR|78': 'Agreed with the agent' } };
  let r = await w.post(['a'], body);
  check('a number that is taken: nothing is posted, the row says why', r.body.failed?.length === 1 && /already used by another invoice/.test(r.body.failed[0].reason) && !w.docs('invoices').length
    && w.row('a').posting === null && /already used/.test(w.row('a').postError?.reason || '') && w.row('a').fields.salePkr === 0, [r.body, w.row('a')]);
  check('the record of the rate names a number nobody uses: harmless', same(w.changedRates().map((x) => x[0]), [next]) && w.sale(next).amountPkr === 5);
  r = await w.post(['a'], body);
  check('pressed again it posts under the next number, with its own record', r.body.postings.length === 1 && w.changedRates()[1][0] === r.body.postings[0].invoice && r.body.postings[0].invoice !== next && w.row('a').postError === null, r.body);
  w.close();
}

console.log('\n6. a price corrected before it is posted');
{
  const w = await world();
  w.put('postingRows/a', stay('One', { rooms: 0 }));
  let r = await w.update('a', { fields: { salePkr: 5 }, pricing: P('perRoomNight', '470') });
  let row = w.row('a'), seen = await w.shown('a');
  check('a price per room without the rooms is kept, is worth nothing yet, and the row says what it waits for', r.status === 200 && row.fields.salePkr === 0 && row.pricing.rate === 470
    && same(seen.reasons, ['Agent not selected', WAITS.rooms]) && seen.block === `Agent not selected. ${WAITS.rooms}` && seen.pricing.basis === 'perRoomNight', [r.body, row, seen.reasons]);
  const sum = (await w.call(ACCOUNTS, '/admin/posting/summary')).body.services.hotel;
  check('and it is not counted as ready', sum.ready === 0 && sum.noRate === 0 && sum.unposted === 1, sum);
  r = await w.update('a', { fields: { rooms: 2 } });
  row = w.row('a');
  check('the rooms filled in, it is worked out: rupees, riyals and sum together', row.fields.salePkr === 289520 && same(row.pricedAt, { currency: 'SAR', amount: 3760, rate: 77, roeSource: 'daily', roeDate: TODAY, roeReason: '' }) && row.pricing.qty === 8, row);
  seen = await w.shown('a');
  check('the list shows the sum in words', seen.pricing.words === 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520' && row.pricing.words === undefined && seen.fields.salePkr === 289520, seen.pricing);
  await w.update('a', { fields: { rooms: 3 }, pricing: P('perRoomNight', '470') });
  check('one room more, sent with its price: 12 x 36,190', w.row('a').fields.salePkr === 434280 && w.row('a').pricing.rooms === 3, w.row('a'));
  await w.update('a', { fields: { rooms: 2 } });
  seen = await w.shown('a');
  check('one less from a window that says nothing of a price: the rupees stay, and no sum is printed that does not come to them', w.row('a').fields.salePkr === 434280 && w.row('a').pricing === null && seen.pricing === null
    && same(seen.pricedAt?.amount, 5640), [w.row('a'), seen.pricing]);
  r = await w.update('a', { fields: {}, pricing: P('perRoomNight', '470', 'SAR', '78') });
  check('a changed rate of exchange without a reason is refused, and nothing is saved', r.status === 400 && r.body.error === 'Say why the rate was changed.' && w.row('a').fields.salePkr === 434280, r.body);
  r = await w.update('a', { fields: {}, pricing: P('perRoomNight', '470', 'SAR', '78', { roeReason: 'Agreed with the agent' }) });
  check('with one it is kept with the price, and leaves no record yet', r.status === 200 && w.row('a').fields.salePkr === 293280 && w.row('a').pricing.roeReason === 'Agreed with the agent' && w.row('a').pricing.roeDate === TODAY && !w.changedRates().length, w.row('a').pricing);
  r = await w.update('a', { fields: { city: 'Madinah' }, pricing: P('perRoomNight', '470', 'SAR', '78') });
  check('the same rate sent back later asks nothing again', r.status === 200 && w.row('a').pricing.roeReason === 'Agreed with the agent', r.body);
  r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['a'], agentId: 'AG1', roeReasons: {} });
  check('posted, the record carries that reason', same(w.changedRates(), [[r.body.postings[0]?.invoice, 'SAR', '77', '78', 'Agreed with the agent', 'Test Accounts']]), [r.body, w.changedRates()]);
  w.close();
}
{
  const w = await world();
  const set = async (body) => { const r = await w.update('a', body); return [r.status, w.row('a').fields.salePkr, w.row('a').pricing === undefined ? 'none' : w.row('a').pricing && w.row('a').pricing.basis]; };
  w.put('postingRows/a', stay('One', { salePkr: 5000, guests: 0 }, { notes: ['Guests "2 adults" not read; fill in later.', 'Sale 470 not taken: the Currency column says SAR.'] }));
  check('a price taken off leaves the rupees typed beside it', same(await set({ fields: {}, pricing: P('total', '3760') }), [200, 289520, 'total']) && same(await set({ fields: { salePkr: 250000 }, pricing: null }), [200, 250000, null])
    && w.row('a').pricedAt === null, w.row('a'));
  check('no figure typed is no price', same(await set({ fields: {}, pricing: P('perRoomNight', '') }), [200, 0, null]));
  check('what cannot be read is refused, in words', (await w.update('a', { fields: {}, pricing: P('total', '77,5') })).body.error === 'The rate "77,5" is not an amount.');
  check('a note goes when its field is filled in, and stays while it is not', same(w.row('a').notes, ['Guests "2 adults" not read; fill in later.'])
    && same((await w.update('a', { fields: { guests: 'many', salePkr: 90000 } })).body.notes, ['Guests "many" not read; fill in later.'])
    && same((await w.update('a', { fields: { guests: 4 } })).body.notes, []) && same((await w.shown('a')).notes, []), w.row('a').notes);
  // The cost of an entry that came back follows its counts as the price does.
  w.put('postingRows/b', stay('Two', { salePkr: 289520 }, { ...priced(['perRoomNight', '470'], '77'),
    cost: { vendorId: 'V1', vendorName: 'Test Vendor One', costPkr: 246400, billRef: '', bill: '', fx: { currency: 'SAR', amount: 3200, rate: 77 }, pricing: priced(['perRoomNight', '400'], '77').pricing } }));
  await w.update('b', { fields: { rooms: 3 }, pricing: P('perRoomNight', '470') });
  check('a stored cost per room follows the rooms', w.row('b').fields.salePkr === 434280 && w.row('b').cost.costPkr === 369600 && w.row('b').cost.fx.amount === 4800 && w.row('b').cost.vendorId === 'V1', w.row('b').cost);
  // The selling amount is agreed for the stay and stays; the vendor charges for what is taken all the same.
  w.put('postingRows/c', stay('Three', { salePkr: 300000 }, { cost: { vendorId: 'V1', vendorName: 'Test Vendor One', costPkr: 246400, billRef: '', bill: '', fx: { currency: 'SAR', amount: 3200, rate: 77 }, pricing: priced(['perRoomNight', '400'], '77').pricing } }));
  const steps = [];
  for (const fields of [{ rooms: 3 }, { checkOut: '2027-01-15' }, { rooms: 1, salePkr: 300000 }]) {
    await w.update('c', { fields });
    steps.push([w.row('c').fields.salePkr, w.row('c').cost.costPkr, w.row('c').cost.fx.amount]);
  }
  check('also beside an agreed selling amount: 3 rooms, a night more, one room; 400 x 12, x 15 and x 5 nights at 77', same(steps, [[300000, 369600, 4800], [300000, 462000, 6000], [300000, 154000, 2000]]), steps);
  w.close();
}

/**
 * Every figure of a posting compared: null when they are all one, else what
 * differs. Invoice total = its sale entry = the rows on it, each row = its
 * own line where that is known, each cost = its one standing bill.
 */
function differs(w) {
  const rows = w.docs('postingRows'), entries = w.docs('finTxns');
  for (const inv of w.docs('invoices')) {
    const on = rows.filter((r) => r.posting?.invoice === inv.number);
    const sale = w.sale(inv.number), total = sp.invoiceTotal(inv);
    const bills = entries.filter((t) => t.voucher === 'bill' && !t.voided && t.refNo.startsWith(`${inv.number}-COST-`));
    if (inv.status === 'cancelled') {
      if (on.length || !sale.voided || bills.length) return `${inv.number} is cancelled, but something of it stands`;
      continue;
    }
    if (total !== totals(inv).total) return `${inv.number}: the console adds it up to ${totals(inv).total}, the server to ${total}`;
    if (sale.voided || sale.amountPkr !== total) return `${inv.number}: invoice ${total}, ledger ${sale.amountPkr}`;
    const of = hp.round2(on.reduce((a, r) => a + r.posting.amountPkr, 0));
    if (of !== total) return `${inv.number}: invoice ${total}, its rows ${of}`;
    for (const r of on) {
      if (r.posting.amountPkr !== r.fields.salePkr) return `${r.id}: posted at ${r.posting.amountPkr}, the row says ${r.fields.salePkr}`;
      const line = inv.items.find((i) => i.postingRowId === r.id) || inv.items.find((i) => i.title.endsWith(` — ${r.fields.name}`));
      if (sp.lineTotal(line) !== r.fields.salePkr) return `${r.id}: its line charges ${sp.lineTotal(line)}, the row says ${r.fields.salePkr}`;
      // Whatever the line says of its price is the price it has.
      const { Calculation: sum, 'Priced at': fx } = facts(line);
      if (sum && !sum.includes(`PKR ${hp.amountWords(r.fields.salePkr)}`)) return `${r.id}: its line charges ${r.fields.salePkr} and says "${sum}"`;
      if (fx && (!r.pricedAt || fx !== sp.fxNote(r.pricedAt))) return `${r.id}: its line says "${fx}", the row ${JSON.stringify(r.pricedAt)}`;
      const bill = r.cost ? w.fin(r.cost.bill) : null;
      if (r.cost && (!bill || bill.voided || bill.amountPkr !== r.cost.costPkr || bill.partyId !== r.cost.vendorId)) return `${r.id}: cost ${r.cost.costPkr}, bill ${r.cost.bill} ${bill && bill.amountPkr}`;
      // What the database rules ask of a bill in another currency.
      if (bill && bill.currency !== 'PKR' && Math.abs(bill.amountPkr - bill.amountFx * bill.fxRate) > 1) return `${bill.refNo}: ${bill.amountFx} x ${bill.fxRate} is not ${bill.amountPkr}`;
    }
    if (bills.length !== on.filter((r) => r.cost).length) return `${inv.number}: ${bills.length} bills for ${on.filter((r) => r.cost).length} costs`;
  }
  return null;
}
/**
 * The invoice opened in the console's editor and saved, as the console does
 * it: a line keeps its title, quantity, price and facts, and loses the stamp
 * of its row; then the ledger is posted anew and the Posting Center told.
 * [change] is what somebody did to the lines.
 */
async function saved(w, number, change = () => {}) {
  const inv = w.inv(number);
  const items = inv.items.map(({ title, qty, unitPkr, details }) => ({ title, qty, unitPkr: hp.round2(unitPkr), details }));
  change(items);
  w.put(`invoices/${number}`, { ...inv, items });
  await postInvoiceSale(w.db, number, { email: ACCOUNTS, all: true });
  return w.call(SALES, '/admin/posting/sync-invoice', { number });
}
const words = (bill) => (bill?.description || '').split(' — ')[4] || '';

console.log('\n7. a posted stay: corrected, moved, reversed, posted again, changed on its invoice');
{
  const { w, invoice } = await posted(P('perRoomNight', '470'), P('perRoomNight', '400'));
  const [SELL, BUY] = [P('perRoomNight', '470'), { vendorId: 'V1', costPkr: 246400, pricing: P('perRoomNight', '400') }];
  const line = () => w.inv(invoice).items[0], bill = (n) => w.fin(`${invoice}-COST-${n}`);
  check('the bill says its sum in the words the costing windows read back', words(bill(1)) === 'SAR 400 × 2 rooms × 4 nights = SAR 3,200 at 77 = PKR 246,400' && bill(1).currency === 'SAR' && bill(1).fxRate === 77 && bill(1).amountFx === 3200, bill(1));
  const was = line();
  let r = await w.edit('h1', { fields: { salePkr: 1 }, pricing: SELL, cost: BUY, costFx: { currency: 'SAR', amount: 3200, rate: 77 }, roeReason: '' });
  check('sent back as it is shown, nothing is a change: the line, the ledger and the bill stay', r.status === 200 && same(r.body.changed, []) && r.body.bill === '' && same(line(), was) && !bill(1).voided && !w.changedRates().length && !differs(w), [r.body, differs(w)]);
  r = await w.edit('h1', { fields: { rooms: 3 }, pricing: SELL, cost: BUY, roeReason: '' });
  check('one room more: 12 x 36,190, and a new bill for 12 x 30,800 in its own words', r.status === 200 && line().qty === 12 && line().unitPkr === 36190 && facts(line()).Rooms === '3' && w.sale(invoice).amountPkr === 434280
    && bill(1).voided && bill(2).amountPkr === 369600 && words(bill(2)) === 'SAR 400 × 3 rooms × 4 nights = SAR 4,800 at 77 = PKR 369,600' && !differs(w), [r.body, line(), differs(w)]);
  check('its history says what changed', same(r.body.changed, ['Rooms', 'Sale amount (PKR)', 'Vendor cost']) && r.body.oldTotalPkr === 289520 && r.body.newTotalPkr === 434280, r.body);
  r = await w.edit('h1', { fields: { rooms: 2, checkOut: '2027-01-15' }, pricing: SELL, cost: { ...BUY, pricing: P('total', '4000') }, roeReason: '' });
  check('a day longer: 10 room nights, and a cost for the stay', line().qty === 10 && facts(line()).Nights === '5' && w.row('h1').fields.nights === 5 && bill(3).amountPkr === 308000
    && words(bill(3)) === 'Total for the stay: SAR 4,000 at 77 = PKR 308,000 (5 nights × 2 rooms, 4 persons)' && !differs(w), [r.body, line(), differs(w)]);
  r = await w.edit('h1', { fields: { checkOut: '2027-01-14' }, pricing: P('total', '3760'), roeReason: '' });
  check('the cost not mentioned stays, and its bill with it', r.status === 200 && !bill(3).voided && w.row('h1').cost.costPkr === 308000 && line().qty === 1 && line().unitPkr === 289520 && !differs(w), [r.body, differs(w)]);
  r = await w.edit('h1', { fields: {}, pricing: SELL, roeReason: '' });
  check('the same rupees charged another way is a change of its own: the line is written anew', same(r.body.changed, ['Rate basis']) && line().qty === 8 && line().unitPkr === 36190 && facts(line())['Rate basis'] === 'Per room per night'
    && w.row('h1').posting.qty === 8 && w.sale(invoice).amountPkr === 289520 && !differs(w), [r.body, line()]);
  for (const [what, body, error] of [
    ['a count taken away', { fields: { rooms: 0 }, pricing: SELL }, `${WAITS.rooms}. Nothing was saved.`],
    ['a count that is none', { fields: { rooms: 'two' }, pricing: SELL }, 'Rooms "two" is not a whole number.'],
    ['the dates taken away', { fields: { checkIn: '', checkOut: '' }, pricing: SELL }, `${WAITS.dates}. Nothing was saved.`],
    ['no figure', { fields: {}, pricing: P('total', '') }, 'Write the selling rate.'],
    ['a cost whose count is gone', { fields: { guests: 0 }, cost: { vendorId: 'V1', pricing: P('perPerson', '100') } }, `The vendor cost cannot be worked out. ${WAITS.guests}.`],
    ['a changed rate of exchange without a reason', { fields: {}, pricing: P('perRoomNight', '470', 'SAR', '78') }, 'Say why the rate was changed.'],
    ['the same for the cost', { fields: {}, cost: { vendorId: 'V1', pricing: P('total', '4000', 'SAR', '78') } }, 'Say why the rate was changed.'],
    ['a cost without its vendor', { fields: {}, cost: { vendorId: '', pricing: P('total', '4000') } }, 'Choose the vendor for this cost, or clear the cost.']]) {
    const before = JSON.stringify([...w.db.store.entries()]);
    r = await w.edit('h1', { roeReason: '', ...body });
    check(`refused, and nothing is saved: ${what}`, r.status === 400 && r.body.error === error && JSON.stringify([...w.db.store.entries()]) === before, r.body);
  }
  r = await w.edit('h1', { fields: {}, pricing: P('perRoomNight', '470', 'SAR', '78'), cost: { vendorId: 'V1', pricing: P('total', '4000', 'SAR', '78') }, roeReason: 'Agreed with the agent' });
  check('with a reason both are saved, with a record each on the invoice', r.status === 200 && w.sale(invoice).amountPkr === 293280 && bill(4).fxRate === 78 && w.row('h1').pricing.roeReason === 'Agreed with the agent'
    && same(w.changedRates(), [[invoice, 'SAR', '77', '78', 'Agreed with the agent', 'Test Accounts'], [`${invoice} vendor cost`, 'SAR', '77', '78', 'Agreed with the agent', 'Test Accounts']]) && !('rates' in r.body) && !differs(w), [r.body, w.changedRates()]);
  w.payment('pay1', `${invoice}-COST-4`);
  r = await w.edit('h1', { fields: { name: 'Test Guest Nine' }, pricing: P('perRoomNight', '470', 'SAR', '78'), cost: { vendorId: 'V1', costPkr: 312000, pricing: P('total', '4000', 'SAR', '78') }, roeReason: '' });
  check('a paid bill does not stop another correction, when its cost is sent back as it is', r.status === 200 && same(r.body.changed, ['Guest name']) && !bill(4).voided && w.changedRates().length === 2, r.body);
  r = await w.edit('h1', { fields: {}, cost: { vendorId: 'V1', pricing: P('perRoomNight', '500', 'SAR', '78') }, roeReason: '' });
  check('but its cost cannot be changed, not even to the same rupees another way', r.status === 400 && /is paid/.test(r.body.error) && !differs(w), r.body);
  w.close();
}
{
  // Two guests in two rooms: the same rate for each of them, or for each room,
  // is the same money and yet another price, on the line and on the bill.
  const { w, invoice } = await posted(P('perRoomNight', '470'), P('perRoomNight', '400'), { guests: 2 });
  const EACH = { vendorId: 'V1', costPkr: 246400, pricing: P('perPerson', '400') };
  let r = await w.edit('h1', { fields: {}, pricing: P('perPerson', '470'), cost: EACH, roeReason: '' });
  const line = w.inv(invoice).items[0];
  check('the same rate for a person instead of a room is another price, though it comes to the same', r.status === 200 && same(r.body.changed, ['Rate basis', 'Vendor cost'])
    && facts(line)['Rate basis'] === 'Per person per night' && facts(line).Calculation === 'SAR 470 per person × 2 persons × 4 nights = SAR 3,760 at 77 = PKR 289,520 (2 rooms)'
    && w.fin(`${invoice}-COST-1`).voided && words(w.fin(`${invoice}-COST-2`)) === 'SAR 400 per person × 2 persons × 4 nights = SAR 3,200 at 77 = PKR 246,400 (2 rooms)' && !differs(w), [r.body, line, differs(w)]);
  r = await w.edit('h1', { fields: {}, pricing: P('perPerson', '470'), cost: EACH, roeReason: '' });
  check('and sent back so, nothing changes any more', same(r.body.changed, []) && w.fin(`${invoice}-COST-2`)?.voided === false && !w.fin(`${invoice}-COST-3`), r.body);
  w.close();
}
{
  // A window that knows nothing of ways to charge corrects a posted stay.
  const { w, invoice } = await posted(P('perRoomNight', '470'), P('perRoomNight', '400'));
  const line = () => w.inv(invoice).items[0];
  let r = await w.edit('h1', { fields: { name: 'Test Guest Nine', salePkr: 289520 }, cost: { vendorId: 'V1', costPkr: 246400 }, costFx: { currency: 'SAR', amount: 3200, rate: 77 } });
  check('an older window corrects a name: price, sum and bill stay', r.status === 200 && line().qty === 8 && w.row('h1').pricing.basis === 'perRoomNight' && w.row('h1').cost.pricing.basis === 'perRoomNight' && !w.fin(`${invoice}-COST-1`).voided && !differs(w), [r.body, line()]);
  r = await w.edit('h1', { fields: { rooms: 1, salePkr: 289520 } });
  check('it changes the rooms and not the rupees: they are the price of the stay from now on, with no sum beside them', r.status === 200 && line().qty === 1 && line().unitPkr === 289520 && facts(line()).Rooms === '1'
    && !facts(line()).Calculation && !facts(line())['Rate basis'] && w.row('h1').pricing === null && w.row('h1').posting.qty === 1 && !differs(w), [r.body, line(), w.row('h1')]);
  w.close();
}
{
  // The window corrects the stay and says nothing of the vendor cost; the selling amount is agreed.
  const { w, invoice } = await posted(P('perRoomNight', '470'), P('perRoomNight', '400'));
  const bill = (n) => w.fin(`${invoice}-COST-${n}`);
  let r = await w.edit('h1', { fields: { rooms: 3, salePkr: 289520 } });
  check('a room more at the agreed amount: the sale stays, the vendor bill is for three rooms', r.status === 200 && w.sale(invoice).amountPkr === 289520 && bill(1).voided && bill(2).amountPkr === 369600 && !bill(2).voided
    && words(bill(2)) === 'SAR 400 × 3 rooms × 4 nights = SAR 4,800 at 77 = PKR 369,600' && w.row('h1').cost.bill === `${invoice}-COST-2` && same(r.body.changed, ['Rooms', 'Rate basis', 'Vendor cost']) && !differs(w), [r.body, bill(2), differs(w)]);
  r = await w.edit('h1', { fields: { name: 'Test Guest Nine' } });
  check('a name corrected changes no cost', r.status === 200 && same(r.body.changed, ['Guest name']) && !bill(2).voided && !bill(3), r.body);
  const before = JSON.stringify([...w.db.store.entries()]);
  r = await w.edit('h1', { fields: { rooms: 0, salePkr: 289520 } });
  check('the rooms taken away: the cost cannot be worked out, and nothing is saved', r.status === 400 && r.body.error === `The vendor cost cannot be worked out. ${WAITS.rooms}.` && JSON.stringify([...w.db.store.entries()]) === before, r.body);
  w.payment('pay1', `${invoice}-COST-2`);
  r = await w.edit('h1', { fields: { rooms: 2, salePkr: 289520 } });
  check('with the bill paid it is refused in words, not left untrue without one', r.status === 400 && /is paid/.test(r.body.error) && w.row('h1').fields.rooms === 3 && !differs(w), r.body);
  w.close();
}
{
  // Another account: alone on its invoice, and one of two.
  const { w, invoice } = await posted(P('perRoomNight', '470'), P('perRoomNight', '400'));
  let r = await w.edit('h1', { fields: {}, agentId: 'AG2', roeReason: '' });
  check('alone, the invoice goes to the other account with it', r.status === 200 && r.body.invoice === invoice && w.inv(invoice).agentId === 'AG2' && w.sale(invoice).partyId === 'AG2' && w.inv(invoice).items[0].qty === 8 && !differs(w), [r.body, differs(w)]);
  w.put('postingRows/h2', stay('Two'));
  w.put('postingRows/h3', stay('Three', { rooms: 1 }));
  r = await w.post(['h2', 'h3'], { pricing: { rates: { h2: P('perRoomNight', '470'), h3: P('perPerson', '99.95') }, costs: { h3: P('perPerson', '80') } }, costs: { h3: { vendorId: 'V2' } } });
  const two = r.body.postings[0].invoice;
  r = await w.edit('h3', { fields: {}, agentId: 'AG2', roeReason: '' });
  const alone = r.body.invoice, moved = w.inv(alone);
  check('one of two leaves with its line of nights, its sale and its bill in the same words', r.status === 200 && alone !== two && moved.items[0].qty === 16 && w.sale(alone).amountPkr === w.row('h3').fields.salePkr && w.fin(`${two}-COST-2`).voided
    && words(w.fin(`${alone}-COST-1`)) === 'SAR 80 per person × 4 persons × 4 nights = SAR 1,280 at 77 = PKR 98,560 (1 room)' && w.row('h3').cost.pricing.basis === 'perPerson' && w.sale(two).amountPkr === 289520 && !differs(w), [r.body, moved, differs(w)]);
  w.close();
}
{
  // Reversed, and posted again with one press.
  const { w, invoice } = await posted(P('perPersonStay', '470.55', 'SAR', '77.355'), P('perPerson', '99.95', 'SAR', '77.355'), {}, { sar: '77.355' });
  const [line, bill] = [w.inv(invoice).items[0], w.fin(`${invoice}-COST-1`)];
  let r = await w.call(ACCOUNTS, '/admin/posting/reverse', { invoice, reason: 'wrong agent' });
  const back = await w.shown('h1');
  check('reversed: everything is voided, and the price stays on the entry with its way to charge', r.status === 200 && !differs(w) && back.pricing.words === 'SAR 470.55 per person for the stay × 4 persons = SAR 1,882.20 at 77.355 = PKR 145,597.60 (2 rooms, 4 nights)'
    && back.cost.pricing.basis === 'perPerson' && back.block === '' && back.fields.salePkr === 145597.6, [r.body, back]);
  r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['h1'], agentId: 'AG2', roeReasons: {} });
  const again = r.body.postings[0]?.invoice;
  check('posted again as it stands: the same line, and a bill of the same words', again && again !== invoice && same(w.inv(again).items[0], line) && words(w.fin(`${again}-COST-1`)) === words(bill) && w.fin(`${again}-COST-1`).amountFx === bill.amountFx
    && !differs(w), [r.body, w.inv(again)?.items[0], differs(w)]);
  w.close();
}
{
  // The invoice is opened in Invoices & Receipts.
  const { w, invoice } = await posted(P('perRoomNight', '470'), P('perRoomNight', '400'));
  const [before, row] = [w.inv(invoice).items[0], w.row('h1')];
  let r = await saved(w, invoice);
  const { postingRowId, ...line } = before;
  check('opened and saved, nothing changes: not the line, not the row, not the ledger', same(w.inv(invoice).items[0], line) && r.body.kept === 1 && same(w.row('h1'), row) && w.sale(invoice).amountPkr === 289520 && !differs(w), [r.body, w.inv(invoice).items[0], differs(w)]);
  r = await w.edit('h1', { fields: { roomType: 'Double' }, pricing: P('perRoomNight', '470'), roeReason: '' });
  check('and the entry still finds its line, by its title and its total', r.status === 200 && w.inv(invoice).items[0].postingRowId === 'h1' && w.inv(invoice).items[0].qty === 8 && facts(w.inv(invoice).items[0])['Room type'] === 'Double', r.body);
  r = await saved(w, invoice, (items) => { items[0].unitPkr = 37000; });
  check('a price changed there comes back as the total of the line, and takes the old sum away', r.body.amountSynced?.length === 1 && w.row('h1').fields.salePkr === 296000 && w.row('h1').posting.amountPkr === 296000 && w.row('h1').pricing === null && w.row('h1').pricedAt === null
    && (await w.shown('h1')).pricing === null && w.sale(invoice).amountPkr === 296000 && !differs(w), [r.body, w.row('h1'), differs(w)]);
  let said = facts(w.inv(invoice).items[0]);
  check('from the line too: it prints the sum of its new price, and no riyals of the old one', said.Calculation === 'PKR 37,000 × 2 rooms × 4 nights = PKR 296,000' && said['Rate basis'] === 'Per room per night' && !said['Priced at'] && w.inv(invoice).items[0].unitPkr === 37000, said);
  r = await w.edit('h1', { fields: { name: 'Test Guest Nine', salePkr: 296000 } });
  check('that hand-made price stays on the line when a name is corrected', r.status === 200 && w.inv(invoice).items[0].qty === 8 && w.inv(invoice).items[0].unitPkr === 37000 && !facts(w.inv(invoice).items[0]).Calculation && !differs(w), [r.body, w.inv(invoice).items[0]]);
  r = await saved(w, invoice, (items) => { items[0].qty = 9; });
  said = facts(w.inv(invoice).items[0]);
  check('so does a quantity: 9 is not 2 rooms for 4 nights, and no sum says so', w.row('h1').fields.salePkr === 333000 && !said.Calculation && !said['Rate basis'] && said.Nights === '4' && !differs(w), [r.body, w.row('h1').fields, said]);
  // Saved from a window whose list is older than the change.
  w.put(`invoices/${invoice}`, { ...w.inv(invoice), items: [{ ...w.inv(invoice).items[0], postingRowId: 'h1', unitPkr: 40000 }] });
  r = await w.edit('h1', { fields: { name: 'Test Guest Ten', salePkr: 333000 } });
  check('a price nobody has seen yet is never changed without a word', r.status === 400 && /charges PKR 360,000, but the entry has PKR 333,000/.test(r.body.error), r.body);
  r = await w.edit('h1', { fields: {}, pricing: P('perRoomNight', '480'), roeReason: '' });
  check('until somebody types the right one', r.status === 200 && w.inv(invoice).items[0].qty === 8 && w.inv(invoice).items[0].unitPkr === 36960 && w.row('h1').posting.amountPkr === 295680, [r.body, w.inv(invoice).items[0]]);
  w.close();
}

console.log('\n8. a console from before 22 December with this server');
{
  const w = await world();
  for (const id of ['a', 'b', 'c', 'd', 'e']) w.put(`postingRows/${id}`, stay(id));
  const old = (ids, body) => w.call(ACCOUNTS, '/admin/posting/post', { ids, agentId: 'AG1', ...body });
  const fx = (amount, rate) => ({ currency: 'SAR', amount, rate });
  let r = await old(['a'], { rates: { a: 289520 }, costs: { a: { vendorId: 'V1', costPkr: 246400 } }, fx: { rates: { a: fx(3760, 77) }, costs: { a: fx(3200, 77) } } });
  let no = r.body.postings[0]?.invoice, line = w.inv(no)?.items[0];
  check('its rupees post as the price of the stay: 1 x 289,520, now with the nights', line?.qty === 1 && line.unitPkr === 289520 && facts(line).Nights === '4' && !facts(line)['Rate basis'] && facts(line)['Priced at'] === 'SAR 3760 at ROE 77' && !differs(w), [r.body, line]);
  check('the row is stored as it always was', same(w.row('a').pricedAt, fx(3760, 77)) && same(w.row('a').cost.fx, fx(3200, 77)) && w.row('a').pricing === undefined && w.row('a').cost.pricing === undefined, w.row('a'));
  await saved(w, no, (items) => { items[0].qty = 8; });
  check('and its total typed as the price of eight nights on the invoice is noticed too', w.row('a').fields.salePkr === 2316160 && !differs(w), w.row('a').fields);
  check('its bill says what it is: a total for the stay', words(w.fin(`${no}-COST-1`)) === 'Total for the stay: SAR 3,200 at 77 = PKR 246,400 (4 nights × 2 rooms, 4 persons)', w.fin(`${no}-COST-1`));
  r = await old(['b'], { rates: { b: 293280 }, costs: { b: { vendorId: 'V1', costPkr: 249600 } }, fx: { rates: { b: fx(3760, 78) }, costs: { b: fx(3200, 78) } } });
  no = r.body.postings[0]?.invoice;
  check('a changed rate of exchange holds nothing back there, and the record says that nobody was asked', !!no && same(w.changedRates().map((x) => [x[0], x[3], x[4]]), [[no, '78', 'No reason given (older console window).'], [`${no} vendor cost`, '78', 'No reason given (older console window).']]), [r.body, w.changedRates()]);
  for (const id of ['c', 'd', 'e']) await w.update(id, { fields: {}, pricing: P('perRoomNight', '470') });
  r = await old(['c'], { rates: { c: '289520' }, fx: { rates: { c: fx(3760, 77) } } });
  check('a price stored per night, sent back by it as rupees, posts per night', w.inv(r.body.postings[0]?.invoice)?.items[0].qty === 8 && w.row('c').pricing.basis === 'perRoomNight' && w.row('c').pricing.roeSource === 'daily' && !differs(w), r.body);
  r = await old(['d'], { rates: { d: 250000 } });
  line = w.inv(r.body.postings[0]?.invoice)?.items[0];
  check('another amount typed there is the price of the stay, and the old sum is gone', line?.qty === 1 && line.unitPkr === 250000 && !facts(line).Calculation && !facts(line)['Priced at'] && w.row('d').pricing === null && !differs(w), [r.body, line]);
  r = await old(['e'], { rates: { e: '' } });
  check('an emptied box is a rate that is missing', same(blockedOf(r), { e: 'Rate required' }), r.body);
  w.close();
}

console.log('\n9. one transaction, as the real database runs it');
{
  // 200 stays with a price and a cost each: the most one posting takes.
  const w = await world();
  const ids = Array.from({ length: 200 }, (_, n) => `r${n}`);
  const [rates, costs, prices, costPrices] = [{}, {}, {}, {}];
  const bases = ['perRoomNight', 'perPerson', 'perPersonStay', 'total'];
  for (const [n, id] of ids.entries()) {
    w.put(`postingRows/${id}`, stay(`No ${n}`, { rooms: 1 + n % 3, guests: 1 + n % 5, checkOut: `2027-01-${11 + n % 9}` }));
    prices[id] = P(bases[n % 4], 100 + n + 0.35, n % 3 ? 'SAR' : 'PKR', '77.355');
    costPrices[id] = P(bases[(n >> 2) % 4], 90 + n + 0.15, n % 2 ? 'SAR' : 'PKR', '77.355');
    costs[id] = { vendorId: n % 2 ? 'V1' : 'V2' };
  }
  w.put(`fxDailyRates/${TODAY}_SAR_PKR`, { date: TODAY, from: 'SAR', to: 'PKR', rate: '77.355', status: 'approved' });
  const r = await w.post(ids, { rates, costs, pricing: { rates: prices, costs: costPrices } });
  const most = w.guard.runs.reduce((a, t) => (t.writes > a.writes ? t : a), { writes: 0 });
  check('200 stays with their costs are posted at once, on one invoice', r.body.postings?.length === 1 && r.body.postings[0].rows === 200 && r.body.postings[0].costRows === 200, [r.body.blocked, r.body.failed]);
  check(`with ${most.writes} writes, two for each row and three for the whole, after ${most.reads} reads`, most.writes === 403 && most.reads === 204, most);
  check('every line, the ledger, every row and every bill agree to the paisa', !differs(w), differs(w));
  const reversed = await w.call(ACCOUNTS, '/admin/posting/reverse', { invoice: r.body.postings[0].invoice, reason: 'test of size' });
  check('and all of it can be taken back at once', reversed.status === 200 && reversed.body.rows === 200 && !differs(w) && w.guard.runs.every((t) => t.writes <= 500), [reversed.body, differs(w)]);
  w.close();
}
{
  // Firestore runs a transaction again when somebody else wrote in between.
  const w = await world();
  w.guard.twice = true;
  w.put('postingRows/a', stay('One'));
  w.put('postingRows/b', stay('Two'));
  let r = await w.post(['a', 'b'], { pricing: { rates: { a: P('perRoomNight', '470'), b: P('total', '3760') }, costs: { a: P('perPerson', '80') } }, costs: { a: { vendorId: 'V1' } } });
  const no = r.body.postings[0].invoice;
  check('run a second time, a posting is still one invoice with its rows once', r.body.postings.length === 1 && r.body.postings[0].rows === 2 && r.body.already === 0 && !r.body.blocked.length && r.body.postings[0].totalPkr === 579040 && w.docs('invoices').length === 1 && !differs(w), r.body);
  r = await w.edit('a', { fields: { rooms: 3 }, pricing: P('perRoomNight', '470'), cost: { vendorId: 'V1', pricing: P('perPerson', '81') }, agentId: 'AG2', roeReason: '' });
  check('so is a correction that moves a line', r.status === 200 && w.row('a').edits.length === 1 && w.docs('invoices').length === 2 && !differs(w), [r.body, differs(w)]);
  await saved(w, no, (items) => { items[0].unitPkr = 300000; });
  check('and a price that comes back from an invoice', w.row('b').edits.length === 1 && w.row('b').fields.salePkr === 300000 && !differs(w), [w.row('b').edits, differs(w)]);
  w.close();
}
{
  // Somebody else is quicker.
  const w = await world();
  for (const id of ['a', 'b', 'c', 'd', 'e']) w.put(`postingRows/${id}`, stay(id, {}, { agentId: 'AG1', agentName: 'Test Agent One' }));
  w.guard.before = () => {
    w.put('postingRows/a', { ...w.row('a'), posting: { invoice: 'MF-INV-OTHER', amountPkr: 5 } });
    w.put('postingRows/b', { ...w.row('b'), fields: { ...w.row('b').fields, rooms: 3 } });
    w.put('postingRows/c', { ...w.row('c'), agentId: 'AG2', agentName: 'Test Agent Two' });
    w.db.store.delete('postingRows/d');
  };
  const ids = ['a', 'b', 'c', 'd', 'e'];
  const r = await w.call(ACCOUNTS, '/admin/posting/post', { ids, roeReasons: {}, rates: Object.fromEntries(ids.map((id) => [id, 289520])),
    pricing: { rates: Object.fromEntries(ids.map((id) => [id, P('perRoomNight', '470')])) } });
  check('a row somebody posted a moment ago is left alone and counted', r.body.already === 1 && w.row('a').posting.invoice === 'MF-INV-OTHER', r.body);
  check('a row that was changed or taken away is named with the reason, not skipped in silence', same(blockedOf(r), {
    b: 'Working does not add up: SAR 470 × 3 rooms × 4 nights at 77 is PKR 434,280, not PKR 289,520. Open the row again.',
    c: 'The account of this row was changed a moment ago. Look again', d: 'This row no longer exists' }), blockedOf(r));
  check('and what is left is posted', r.body.postings.length === 1 && r.body.postings[0].rows === 1 && w.row('e').posting.amountPkr === 289520 && w.sale(r.body.postings[0].invoice).amountPkr === 289520, r.body);
  w.close();
}
{
  // The door the CEO's import comes in by: rows stored with their prices.
  const w = await world();
  const at = (p, c) => ({ ...priced(p, '77', { roeSource: 'daily', roeDate: TODAY }), agentId: 'AG1', agentName: 'Test Agent One',
    cost: c ? { vendorId: 'V1', vendorName: 'Test Vendor One', costPkr: priced(c, '77').pricing.amountPkr, billRef: 'B-7', fx: priced(c, '77').pricedAt, pricing: priced(c, '77').pricing } : null });
  w.put('postingRows/a', stay('One', { salePkr: 289520 }, { ...at(['perRoomNight', '470'], ['total', '3200']), description: 'Two rooms side by side' }));
  w.put('postingRows/b', stay('Two', { salePkr: 144760 }, at(['perPersonStay', '470'])));
  w.put('postingRows/c', stay('Three', { salePkr: 5, rooms: 0 }, at(['perRoomNight', '470'])));
  const rows = ['a', 'b', 'c'].map((id) => ({ id, row: w.row(id) }));
  const group = { service: 'hotel', account: { id: 'AG1', name: 'Test Agent One', company: 'Sample Tours', phone: '', email: '' }, rows,
    who: { email: 'ceo@example.test', name: 'CEO' }, notes: (ref, n) => `Full detail import B1: ${n} bookings.`, description: (row) => row.description || '', day: { SAR: { rate: '77', source: 'daily' } }, today: TODAY };
  let r = await postGroup(w.db, group);
  const inv = w.inv(r.posting?.invoice);
  check('postGroup by itself: rows stored with their prices post as they stand', r.posting?.rows === 3 && r.posting.totalPkr === 289520 + 144760 + 5 && r.posting.costPkr === 246400 && !differs(w), [r, differs(w)]);
  check('the note of the invoice is the import\'s, and a description stands on its own line alone', inv.notes === 'Full detail import B1: 3 bookings.' && facts(inv.items[0]).Description === 'Two rooms side by side' && !facts(inv.items[1]).Description
    && w.row('a').posting.description === 'Two rooms side by side' && w.row('b').posting.description === undefined && inv.createdBy === 'ceo@example.test', inv);
  check('a stored price that no longer comes to its rupees is only rupees', inv.items[2].qty === 1 && inv.items[2].unitPkr === 5 && !facts(inv.items[2]).Calculation && w.row('c').pricing === null, inv.items[2]);
  r = await postGroup(w.db, group);
  check('the same rows again: nothing is posted, and they are counted as posted already', r.posting === null && r.already === 3 && !r.failed.length && w.docs('invoices').length === 1, r);
  const { day, today, ...bare } = group;
  w.put('postingRows/d', stay('Four', { salePkr: 293280 }, { agentId: 'AG1', agentName: 'Test Agent One',
    ...priced(['perRoomNight', '470'], '78', { roeSource: 'typed', roeDate: TODAY, roeReason: 'Agreed with the agent' }) }));
  r = await postGroup(w.db, { ...bare, rows: [{ id: 'd', row: w.row('d') }] });
  check('without the rates of the day it reads them itself: a changed one leaves its record', r.posting?.totalPkr === 293280
    && same(w.changedRates(), [[r.posting.invoice, 'SAR', '77', '78', 'Agreed with the agent', 'CEO']]) && !differs(w), [r, w.changedRates()]);
  w.close();
}
{
  // The guard itself: it does catch what it is there for.
  const w = await world();
  const kept = broken.length;
  w.put('postingRows/a', stay('One'));
  const ref = w.db.collection('postingRows').doc('a');
  const late = await w.db.runTransaction(async (tx) => { tx.update(ref, { line: 2 }); await tx.get(ref); }).catch((e) => e.message);
  const many = await w.db.runTransaction(async (tx) => { await tx.get(ref); for (let n = 0; n <= 500; n++) tx.update(ref, { line: n }); }).catch((e) => e.message);
  check('the guard refuses a read after a write, and the 501st write', /a read after a write/.test(late) && /more than 500 writes/.test(many) && broken.length === kept + 2, [late, many]);
  broken.length = kept;
  w.close();
}

console.log('\n10. the sentences, as the console writes them');
{
  const file = JSON.parse(readFileSync(new URL('./fixtures/hotel-working-words.json', import.meta.url), 'utf8'));
  const wrong = file.cases.filter((c) => {
    const p = hp.workOut(c, c);
    return hp.hotelWorking(p) !== c.words || hp.BASES[c.basis] !== c.label || ['qty', 'unitPkr', 'amountFx', 'amountPkr'].some((k) => p[k] !== c[k]);
  });
  check(`${file.cases.length} sums and sentences, to the letter`, file.cases.length > 25 && !wrong.length, wrong.map((c) => [c.name, hp.workOut(c, c)]));
  const waits = file.waits.filter((c) => !same(hp.lacking(c.basis, hp.stayOf(c.fields)), c.words));
  check(`and what a price waits for, in ${file.waits.length} stays`, file.waits.length > 12 && !waits.length, waits.map((c) => [c.name, hp.lacking(c.basis, hp.stayOf(c.fields))]));
  check('every way to charge is in it, in riyals and in rupees', Object.keys(hp.BASES).every((b) => ['SAR', 'PKR'].every((cur) => file.cases.some((c) => c.basis === b && c.currency === cur))));
  // On a line, the facts by the names the invoice editor gives them.
  const day = (n) => new Date(Date.UTC(2027, 0, 10 + n)).toISOString().slice(0, 10);
  const off = file.cases.filter((c) => c.qty).filter((c) => {
    const row = { service: 'hotel', fields: { name: 'Test Guest One', hotel: 'Sample Tower Makkah', city: 'Makkah', checkIn: day(0), checkOut: day(c.nights), rooms: c.rooms, guests: c.persons, salePkr: c.amountPkr }, pricing: hp.workOut(c, c) };
    const line = sp.invoiceItem('hotel', row, 'x', 'Two rooms side by side');
    const want = [['Nights', c.nights], ['Rooms', c.rooms], ['Guests', c.persons], ['Rate basis', c.label], ['Calculation', c.words]].filter(([, v]) => v).map(([l, v]) => [l, String(v)]);
    return !same(line.details.filter((d) => file.facts.includes(d.l)).map((d) => [d.l, d.v]), want) || line.qty !== c.qty || line.unitPkr !== c.unitPkr || line.details.at(-1).l !== 'Description';
  });
  check('on an invoice line: Nights, Rooms, Guests, Rate basis, Calculation, and Description last', !off.length, off.map((c) => c.name));
  const seven = sp.invoiceItem('hotel', { service: 'hotel', fields: { name: 'Test Guest One', hotel: 'Sample Tower Makkah', city: 'Makkah', checkIn: day(0), checkOut: day(4), rooms: 2, guests: 4, salePkr: 289520 }, pricing: hp.workOut(file.cases[0], file.cases[0]) }, 'x', 'By the lift');
  check('the whole line of a stay, as it is stored', same(seven, { title: 'Sample Tower Makkah, Makkah — Test Guest One', qty: 8, unitPkr: 36190, details: [
    { l: 'Guest name', v: 'Test Guest One' }, { l: 'Hotel', v: 'Sample Tower Makkah' }, { l: 'City', v: 'Makkah' }, { l: 'Check-in', v: '2027-01-10' }, { l: 'Check-out', v: '2027-01-14' },
    { l: 'Nights', v: '4' }, { l: 'Rooms', v: '2' }, { l: 'Guests', v: '4' }, { l: 'Rate basis', v: 'Per room per night' },
    { l: 'Calculation', v: 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520' }, { l: 'Priced at', v: 'SAR 3760 at ROE 77' }, { l: 'Description', v: 'By the lift' }], postingRowId: 'x' }), seven);
}
{
  // A big stay: the paisas of every night add up to more than a rupee.
  const { w, invoice } = await posted(P('perPerson', '99.95', 'SAR', '77.355'), P('perPerson', '99.95', 'SAR', '77.355'), { guests: 45, checkOut: '2027-01-24', rooms: 12 }, { sar: '77.355' });
  const [row, bill] = [w.row('h1'), w.fin(`${invoice}-COST-1`)];
  check('45 guests for 14 nights: the price note comes from the price, the bill stays one the books accept', row.fields.salePkr === 4870926.9 && row.pricedAt.amount === 62968.5 && facts(w.inv(invoice).items[0])['Priced at'] === 'SAR 62968.5 at ROE 77.355'
    && Math.abs(row.pricedAt.amount * 77.355 - row.fields.salePkr) > 1 && Math.abs(bill.amountFx * bill.fxRate - bill.amountPkr) <= 1 && words(bill).endsWith('at 77.355 = PKR 4,870,926.90 (12 rooms)') && !differs(w), [row.fields.salePkr, row.pricedAt, bill, differs(w)]);
  let r = await w.edit('h1', { fields: { name: 'Test Guest Nine', salePkr: 4870926.9 }, cost: { vendorId: 'V1', costPkr: 4870926.9 }, costFx: { currency: 'SAR', amount: 62968.5, rate: 77.355 } });
  check('and its cost, sent back in riyals that are more than a rupee off, is no change', r.status === 200 && r.body.bill === '' && !w.fin(bill.refNo).voided && !differs(w), r.body);
  await w.call(ACCOUNTS, '/admin/posting/reverse', { invoice, reason: 'test of size' });
  r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['h1'], agentId: 'AG1', rates: { h1: 4870926.9 }, costs: { h1: { vendorId: 'V1', costPkr: 4870926.9 } },
    fx: { rates: { h1: { currency: 'SAR', amount: 62968.5, rate: 77.355 } }, costs: { h1: { currency: 'SAR', amount: 62968.5, rate: 77.355 } } }, roeReasons: {} });
  check('nor is it held back when a window sends its riyals back to post it again', r.body.postings.length === 1 && w.row('h1').pricing.basis === 'perPerson' && w.row('h1').cost.pricing.basis === 'perPerson' && !differs(w), [r.body, differs(w)]);
  w.close();
}

console.log('\n11. random stories: import, price, post, edit, move, change on the invoice, reverse, post again');
{
  const SEED = Number(process.env.SEED) || 20261222, STORIES = Number(process.env.STORIES) || 320;
  let seed = SEED;
  /** mulberry32: the same stories every time, for the same seed. */
  const random = () => {
    seed = (seed + 0x6D2B79F5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const pick = (list) => list[Math.floor(random() * list.length)];
  const chance = (p) => random() < p;
  const from = (least, most, places = 0) => (least + random() * (most - least)).toFixed(places);
  const day = (n) => new Date(Date.UTC(2027, 0, 10 + n)).toISOString().slice(0, 10);

  const typed = () => {
    const [basis, currency] = [pick(['perRoomNight', 'perPerson', 'perPersonStay', 'total']), pick(['SAR', 'PKR'])];
    return P(basis, currency === 'SAR' ? from(20, 900, pick([0, 1, 2])) : from(1500, 90000, pick([0, 0, 2])), currency, pick(['77.35', '77.35', '78', '76.125']));
  };
  const counts = () => { const start = Math.floor(random() * 5); return { rooms: 1 + Math.floor(random() * 4), guests: 1 + Math.floor(random() * 6), checkIn: day(start), checkOut: day(start + 1 + Math.floor(random() * 9)) }; };
  /** What a price comes to by hand: the rate in rupees to the paisa, times what it is charged for. */
  const due = (p, f) => {
    const nights = (Date.parse(f.checkOut) - Date.parse(f.checkIn)) / DAY;
    const times = { perRoomNight: f.rooms * nights, perPerson: f.guests * nights, perPersonStay: f.guests, total: 1 }[p.basis];
    const each = Math.round(Number(p.rate) * (p.currency === 'PKR' ? 1 : Number(p.roe)) * 100) / 100;
    return Math.round(times * each * 100) / 100;
  };
  const REASONS = { 'SAR|78': 'Agreed with the agent', 'SAR|76.125': 'Vendor rate' };
  /** A price as a window has it when it opens: what the server showed. */
  const asShown = (pricing, rupees, note) => (pricing ? P(pricing.basis, pricing.rate, pricing.currency, pricing.roe)
    : note ? P('total', note.amount, note.currency, note.rate) : P('total', rupees, 'PKR'));

  const tally = {};
  let steps = 0, wrong = null, w;
  for (let story = 0; story < STORIES && !wrong; story++) {
    if (story % 10 === 0) { if (w) w.close(); w = await world({ sar: '77.35' }); }
    const told = [];
    // 1. A sheet of one to three stays.
    const guests = Array.from({ length: 1 + Math.floor(random() * 3) }, (_, n) => ({ name: `Guest ${story}-${n + 1}`, ...counts() }));
    await w.call(ACCOUNTS, '/admin/posting/import', { service: 'hotel', source: `story ${story}.xlsx`, table: [['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests'],
      ...guests.map((g) => [g.name, 'Sample Tower', 'Makkah', g.checkIn, g.checkOut, g.rooms, g.guests])] });
    const stored = w.docs('postingRows');
    /** What each row must be worth: `sale` and `cost`, by hand. */
    const rows = guests.map((g) => ({ id: stored.find((x) => x.fields.name === g.name)?.id, f: g, sale: 0, cost: null }));
    const shown = async (x) => (await w.call(ACCOUNTS, '/admin/posting/rows?service=hotel')).body.rows.find((r) => r.id === x.id);
    const isPosted = (x) => !!w.row(x.id).posting;
    const step = (what, r, apply) => {
      steps++;
      const ok = r.status === 200;
      tally[what] = tally[what] || { done: 0, refused: 0 };
      tally[what][ok ? 'done' : 'refused']++;
      told.push(`${what}: ${ok ? 'done' : r.body.error}`);
      if (ok && apply) apply(r);
      const bad = differs(w) || rows.map((x) => {
        const row = w.row(x.id);
        if (!near(row.fields.salePkr, x.sale)) return `${x.id} is worth ${x.sale} by hand, the row says ${row.fields.salePkr}`;
        if (!near(row.cost ? row.cost.costPkr : 0, x.cost || 0)) return `${x.id} costs ${x.cost} by hand, the row says ${row.cost && row.cost.costPkr}`;
        return null;
      }).find(Boolean);
      if (bad && !wrong) wrong = { story, bad, told };
      return ok;
    };
    /** Posts [list] with what a window has typed, or with what is stored. */
    const post = async (list, bare) => {
      const agentId = pick(['AG1', 'AG2', 'CU1']);
      const sell = {}, buy = {}, costs = {}, rates = {};
      if (!bare) {
        for (const x of list) {
          sell[x.id] = typed();
          rates[x.id] = due(sell[x.id], x.f);
          if (chance(0.7)) { buy[x.id] = typed(); costs[x.id] = { vendorId: pick(['V1', 'V2']), costPkr: due(buy[x.id], x.f) }; } else costs[x.id] = { vendorId: '', costPkr: '' };
        }
      }
      const r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: list.map((x) => x.id), agentId, roeReasons: REASONS, ...(bare ? {} : { rates, costs, pricing: { rates: sell, costs: buy } }) });
      step(bare ? 'posted as saved' : 'posted', r.body.postings?.length === 1 && r.body.postings[0].rows === list.length ? r : { status: 400, body: { error: JSON.stringify(r.body).slice(0, 300) } }, () => {
        if (bare) return;
        for (const x of list) { x.sale = due(sell[x.id], x.f); x.cost = buy[x.id] ? due(buy[x.id], x.f) : null; }
      });
      if (r.body.postings?.length !== 1 && !wrong) wrong = { story, bad: `not posted: ${JSON.stringify(r.body).slice(0, 400)}`, told };
    };
    // 2. Priced with the pencil, or not. 3. Posted.
    const saves = chance(0.5);
    for (const x of saves ? rows : []) {
      const p = typed();
      step('priced', await w.update(x.id, { fields: { name: x.f.name }, pricing: { ...p, roeReason: 'Agreed' } }), () => { x.sale = due(p, x.f); });
    }
    await post(rows, saves && chance(0.6));
    // 4. What happens to a posting in a month.
    for (let n = 3 + Math.floor(random() * 5); n > 0 && !wrong; n--) {
      const x = pick(rows);
      if (!isPosted(x)) {
        // Came back: corrected first, or not, and posted again.
        if (chance(0.4)) {
          const f = { ...x.f, ...counts() }, now = await shown(x);
          const [p, c] = [asShown(now.pricing, now.fields.salePkr, now.pricedAt), now.cost && now.cost.pricing];
          step('corrected with the pencil', await w.update(x.id, { fields: { rooms: f.rooms, guests: f.guests, checkIn: f.checkIn, checkOut: f.checkOut }, pricing: { ...p, roeReason: 'Agreed' } }), () => {
            Object.assign(x, { f, sale: due(p, f), cost: c ? due(c, f) : x.cost });
          });
        }
        await post(rows.filter((y) => !isPosted(y) && (y === x || chance(0.5))), chance(0.6));
        continue;
      }
      const number = w.row(x.id).posting.invoice, now = await shown(x);
      const sell = asShown(now.pricing, now.fields.salePkr, now.pricedAt);
      const buy = now.cost && { vendorId: now.cost.vendorId, costPkr: now.cost.costPkr, pricing: asShown(now.cost.pricing, now.cost.costPkr, now.cost.fx) };
      const edit = (body) => w.edit(x.id, { fields: {}, roeReason: 'Agreed with the agent', ...body });
      const what = pick(['price', 'cost', 'cost off', 'counts', 'name', 'older window', 'account', 'opened', 'changed there', 'changed there', 'reversed', 'reversed']);
      if (what === 'price') { const p = typed(); step('another price', await edit({ pricing: p }), () => { x.sale = due(p, x.f); }); }
      if (what === 'cost') { const p = typed(); step('another cost', await edit({ cost: { vendorId: pick(['V1', 'V2']), pricing: p } }), () => { x.cost = due(p, x.f); }); }
      if (what === 'cost off') step('cost taken off', await edit({ cost: null }), () => { x.cost = null; });
      if (what === 'counts') {
        const f = { ...x.f, ...counts() };
        step('rooms, guests and dates', await edit({ fields: { rooms: f.rooms, guests: f.guests, checkIn: f.checkIn, checkOut: f.checkOut }, pricing: sell, ...(buy ? { cost: buy } : {}) }), () => {
          Object.assign(x, { f, sale: due(sell, f), cost: buy ? due(buy.pricing, f) : null });
        });
      }
      if (what === 'name') step('a name', await edit({ fields: { roomType: pick(['Double', 'Triple', 'Quad']) }, pricing: sell, ...(buy ? { cost: buy } : {}) }));
      if (what === 'older window') step('a name in an older window', await w.edit(x.id, { fields: { city: pick(['Makkah', 'Madinah']), salePkr: now.fields.salePkr }, ...(now.cost ? { cost: { vendorId: now.cost.vendorId, costPkr: now.cost.costPkr }, costFx: now.cost.fx } : {}) }));
      if (what === 'account') step('another account', await edit({ agentId: pick(['AG1', 'AG2', 'CU1']) }));
      if (what === 'opened') step('opened and saved in the editor', await saved(w, number));
      if (what === 'changed there') {
        // One line of the invoice gets another price or quantity by hand.
        const at = w.inv(number).items.findIndex((i) => i.title.endsWith(x.f.name));
        const change = pick([(i) => { i.unitPkr = Number(from(500, 60000, pick([0, 2]))); }, (i) => { i.qty = 1 + Math.floor(random() * 20); }, (i) => { i.unitPkr = x.sale; i.qty = 2 + Math.floor(random() * 8); }]);
        step('changed on the invoice', await saved(w, number, (items) => change(items[at])), () => { const i = w.inv(number).items[at]; x.sale = Math.round(i.qty * i.unitPkr * 100) / 100; });
      }
      if (what === 'reversed') step('reversed', await w.call(ACCOUNTS, '/admin/posting/reverse', { invoice: number, reason: 'wrong agent' }));
    }
  }
  if (w) w.close();
  check(`${STORIES} stories of ${steps} steps: after every one, invoice = ledger = rows and bills = costs, to the paisa, and each is what a hand calculation says`, !wrong && steps > STORIES * 5, wrong);
  console.log(`        ${Object.entries(tally).map(([k, t]) => `${k} ${t.done}${t.refused ? ` (${t.refused} refused)` : ''}`).join(', ')}`);
  const often = Object.values(tally).every((t) => t.done >= Math.min(20, STORIES / 16));
  check('and every kind of step really happened, many times', often && Object.keys(tally).length === 14, tally);
}

check('in no transaction of this rig was anything read after a write, or more than 500 written', !broken.length, broken);

console.log(`\nhotelpricing: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
