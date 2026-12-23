/**
 * Full detail workbooks for the rig of the CEO's import
 * (postingfullimport.test.mjs): the one of the approved picture, and as many
 * made-up ones as one asks for. Of a made-up one every row comes with what it
 * must be worth and where it must stand, worked out here by hand and not by
 * the code under test.
 *
 * Every name, hotel, passport and amount is made up.
 */

const pad = (n, places) => String(n).padStart(places, '0');
/** A day of January 2027, [n] days after the 10th. */
export const day = (n) => new Date(Date.UTC(2027, 0, 10 + n)).toISOString().slice(0, 10);
/** To the paisa. */
export const cents = (n) => Math.round(n * 100) / 100;

/** A tab: a heading row, and under it what each of [rows] ({ heading: cell }) says. */
export const tab = (name, heads, rows) => ({ name, table: [heads, ...rows.map((r) => heads.map((h) => (r[h] === undefined ? '' : String(r[h]))))] });

// ── The approved picture ───────────────────────────────────────────────

/** A stay of the picture: four nights in two rooms for four guests at SAR 470, bought at SAR 400. */
const pictured = (n, name, extra = {}) => ({ 'Guest name': `Test Guest ${name}`, Hotel: 'Sample Tower Makkah', City: 'Makkah', 'Check-in': day(0), 'Check-out': day(4),
  Rooms: 2, Guests: 4, 'Room type': 'Double', 'Confirmation number': `HCN${pad(n, 5)}`, 'Agent account': 'Sample Tours', 'Selling rate': 470, 'Selling currency': 'SAR',
  'Selling basis': 'Per room per night', 'Vendor account': 'Sample Hotels Group', 'Cost rate': 400, 'Cost currency': 'SAR', 'Cost basis': 'Per room per night', 'Bill ref': `B-${117 + n}`, ...extra });
/** What is written differently in some of them. */
const APART = { Two: { 'Selling total (check)': 3800 }, Three: { 'Selling basis': 'room/night' }, Four: { 'Agent account': 'Demo Travels' }, Twelve: { 'Agent account': 'Demo Travels' },
  Five: { 'Selling rate': 125, 'Selling currency': 'USD' } };
const NUMBERS = ['One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve'];

/**
 * The workbook of the picture on the [template] (GET …/template): twelve stays,
 * thirty visas, and the other four tabs with their example row alone.
 */
export function pictureTabs(template) {
  const stays = NUMBERS.map((name, i) => pictured(i + 1, name, APART[name]));
  const visas = Array.from({ length: 30 }, (_, i) => ({ 'Passenger name': `Test Visitor ${i + 1}`, 'Passport number': `ZZ${pad(i + 1, 7)}`, 'Visa type': 'Umrah', Gender: i % 2 ? 'Female' : 'Male',
    'Travel date': day(0), 'Return date': day(14), 'Agent account': i < 20 ? 'Sample Tours' : 'Demo Travels', 'Selling rate': 45000, 'Selling currency': 'PKR',
    'Vendor account': 'Demo Visa Services', 'Cost rate': 35000, 'Cost currency': 'PKR' }));
  const filled = { Hotel: stays, Visa: visas };
  const first = (name) => ['Hotel', 'Visa'].includes(name) ? name : 'Z';
  return template.map(({ name, table }) => (filled[name] ? tab(name, table[0], filled[name]) : { name, table }))
    .sort((a, b) => (first(a.name) < first(b.name) ? -1 : first(a.name) > first(b.name) ? 1 : 0));
}

// ── Made-up workbooks ──────────────────────────────────────────────────

/** The day's rates of exchange of a made-up world; there is none for AED. */
export const RATES = { SAR: '77.35', USD: '281.5' };
export const NO_RATE = 'AED';

/**
 * The accounts of a made-up world and the ways a sheet names them: by code,
 * by name in any case, and by a name somebody chose before.
 */
export const AGENTS = [{ id: 'AG7', as: ['AG-0007', 'Test Tours One', 'TEST TOURS ONE', 'Sample Tours'] }, { id: 'AG9', as: ['ag 9', 'Test Travels Two'] }, { id: 'AG2', as: ['Test Agent Two'] }];
export const VENDORS = [{ id: 'VN3', as: ['VN-0003', 'Test Vendor Three', 'Sample Hotels Group'] }, { id: 'VN9', as: ['VN-0009', 'test vendor nine'] }];
export const REMEMBERED = { agents: [['sample tours', 'AG7', 'Test Tours One']], vendors: [['sample hotels group', 'VN3', 'Test Vendor Three']] };

/**
 * What a sheet says of booking [n] of each service, and `team`: which of it a
 * clerk's own sheet has (the basic import); the rest came to light later.
 */
const BOOKINGS = {
  visa: { tab: 'Visa', facts: (d, n) => ({ 'Passenger name': `Test Visitor ${n}`, 'Passport number': `ZZ${pad(n, 7)}`, 'Visa type': d.of(['Umrah', 'Visit']), Gender: d.of(['Male', 'F', '']),
    'Travel date': day(d.upTo(9)), 'Return date': day(12 + d.upTo(9)) }), team: ['Passenger name', 'Passport number', 'Visa type', 'Gender'] },
  ticket: { tab: 'Ticket', facts: (d, n) => ({ 'Passenger name': `Test Passenger ${n}`, 'Passport number': `ZZ${pad(n, 7)}`, PNR: `P${pad(n, 5)}`, 'Ticket number': `157${pad(n, 10)}`, Airline: 'Sample Air',
    Route: 'LHE-JED', 'Travel date': day(d.upTo(9)) }), team: ['Passenger name', 'Passport number', 'PNR', 'Route', 'Travel date'] },
  hotel: { tab: 'Hotel', facts: (d, n) => { const from = d.upTo(5); return { 'Guest name': `Test Guest ${n}`, Hotel: d.of(['Sample Tower Makkah', 'Sample Plaza Madinah']), City: 'Makkah',
    'Check-in': day(from), 'Check-out': day(from + 1 + d.upTo(8)), Rooms: 1 + d.upTo(4), Guests: 1 + d.upTo(7), 'Room type': d.of(['Double', 'Quad', '']), 'Confirmation number': `HCN${pad(n, 6)}` }; },
  team: ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests'] },
  transport: { tab: 'Transport', facts: (d, n) => ({ 'Passenger name': `Test Rider ${n}`, Date: day(d.upTo(9)), Time: d.of(['14:30', '09:15']), Pickup: 'Jeddah Airport', 'Drop-off': 'Sample Tower Makkah',
    'Vehicle or service': 'Bus', Passengers: 1 + d.upTo(20) }), team: ['Passenger name', 'Date', 'Pickup', 'Drop-off', 'Passengers'] },
  umrah: { tab: 'Umrah & Hajj', facts: (d, n) => ({ 'Pilgrim name': `Test Pilgrim ${n}`, 'Passport number': `ZZ${pad(n, 7)}`, Package: d.of(['Economy Umrah', 'Hajj 2027']), 'Travel date': day(d.upTo(9)),
    'Return date': day(12 + d.upTo(9)) }), team: ['Pilgrim name', 'Passport number', 'Package'] },
  tour: { tab: 'Tour', facts: (d, n) => ({ 'Traveller name': `Test Tourist ${n}`, 'Passport number': `ZZ${pad(n, 7)}`, Destination: 'Sampleland', 'Travel date': day(d.upTo(9)), Travellers: 1 + d.upTo(5) }),
    team: ['Traveller name', 'Destination', 'Travel date'] },
};

/** How a stay is charged: how often its rate is taken, and how a sheet may write it. */
const TIMES = { perRoomNight: (s) => s.rooms * s.nights, perPerson: (s) => s.guests * s.nights, perPersonStay: (s) => s.guests, total: () => 1 };
const WRITTEN = { perRoomNight: ['Per room per night', 'room/night', 'PER ROOM'], perPerson: ['Per person per night', 'pp/night'], perPersonStay: ['Per person for the stay', 'pp/stay'],
  total: ['Total', 'lump sum', 'Total for the stay', ''] };
/** Other rates of exchange than the day's, and what is said for some of them for the whole file. */
const CHANGED = { SAR: [78, 76.125], USD: [280, 283.123456] };
const nightsIn = (f) => Math.round((Date.parse(f['Check-out']) - Date.parse(f['Check-in'])) / 86400000);

/** What a rate comes to: in rupees to the paisa first, then as often as it is charged. */
export const worth = (rate, roe, times) => cents(times * cents(rate * roe));
const amount = (d, currency) => (currency === 'PKR' ? d.of([1500 + d.upTo(90000), cents(5000 + d.upTo(9e6) / 100)]) : d.of([20 + d.upTo(900), cents(20 + d.upTo(90000) / 100)]));
const typed = (d, n) => d.of([String(n), n.toLocaleString('en-US')]);

/**
 * One side of a row, [what] "Selling" or "Cost": the cells of its columns and
 * what comes of them. [stay] is null but for a hotel, [tab] the settings of the
 * tab, [said] whether the row gives a reason for a changed rate, [reasons] what
 * is said for the whole file, [beside] the selling side of a cost.
 *   pkr       the rupees, by hand
 *   wrong     it is an error
 *   noCount   the count it is charged by is missing; noReason: nobody said why
 *             the rate was changed
 *   blank     its currency is not said, and `small` when the figure looks foreign
 */
function side(d, what, { stay, tab: set, said, reasons, beside }) {
  const cells = {};
  const out = { cells, wrong: false, noCount: false, noReason: false, blank: false, small: false, atTotal: false };
  const blank = d.chance(0.12);
  const currency = blank ? set.currency || 'PKR' : d.of(['SAR', 'SAR', 'PKR', 'USD']);
  const rate = amount(d, currency);
  cells[`${what} rate`] = typed(d, rate);
  cells[`${what} currency`] = blank ? '' : d.of([currency, currency.toLowerCase()]);
  Object.assign(out, { blank: blank && !set.currency, small: rate < 5000 });

  // The rate of exchange: the day's, typed or not, or another one.
  let roe = currency === 'PKR' ? 1 : Number(RATES[currency]);
  if (currency !== 'PKR' && d.chance(0.3)) {
    if (d.chance(0.6)) roe = d.of(CHANGED[currency]);
    cells[`${what} ROE`] = String(roe);
    out.noReason = roe !== Number(RATES[currency]) && !said && !reasons[`${currency}|${roe}`];
  }
  let times = 1;
  if (stay) {
    const basis = d.of(Object.keys(TIMES));
    cells[`${what} basis`] = d.of(WRITTEN[basis]);
    // A cost without one is charged as the sale beside it.
    out.basis = what === 'Cost' && !cells['Cost basis'] ? beside.basis : basis;
    times = TIMES[out.basis](stay);
    out.noCount = !times;
  }
  out.pkr = worth(rate, roe, times);

  // The sheet's own total: it agrees, or it is a round figure somebody settled on.
  if (d.chance(0.35)) {
    const rupees = currency !== 'PKR' && d.chance(0.3);
    const gives = rupees ? out.pkr : cents(rate * times);
    const agrees = times > 0 && d.chance(0.5);
    const says = agrees ? rupees ? d.of([gives, Math.round(gives)]) : gives : rupees ? Math.round(gives) + 100 + d.upTo(5000) : cents(gives + d.of([10, 0.5, 40]));
    cells[`${what} total (check)`] = `${rupees ? 'PKR ' : ''}${typed(d, says)}`;
    if (!agrees && set.strictTotals) out.wrong = true;
    else if (!agrees) {
      out.pkr = rupees ? says : worth(says, roe, 1);
      // A total needs no count, and rupees need no rate of exchange.
      Object.assign(out, { atTotal: true, noCount: false, noReason: out.noReason && !rupees });
    }
  }
  return out;
}

/** What is wrong with a row that has an error, and the cells that say it. */
const WRONG = [{ 'Selling rate': '' }, { 'Selling rate': 'forty' }, { 'Selling rate': 'SAR 470' }, { 'Selling currency': 'points' }, { 'Selling currency': NO_RATE, 'Selling ROE': '' },
  { 'Selling currency': 'SAR', 'Selling ROE': 'abc' }, { 'Cost rate': '', 'Vendor account': 'VN-0003', 'Cost total (check)': '' }, { 'Cost rate': '4x', 'Vendor account': 'VN-0003' }];
const WRONG_STAY = [{ 'Selling basis': 'per person' }, { 'Selling basis': 'per bed' }, { 'Check-out': '2027-01-01' }, { Nights: '19' }];
/** What the team may have done with a booking before the CEO's sheet comes. */
const DONE = ['imported', 'imported', 'allocated', 'priced', 'came back', 'set aside', 'posted'];

/** One row of a made-up workbook: see [madeUpBook]. [n] is the number of its booking. */
function madeUpRow(d, n, service, book, set, chosen) {
  const { tab: name, facts, team: columns } = BOOKINGS[service];
  const booking = facts(d, n);
  const cells = { ...booking };
  const row = { tab: name, service, cells, team: null, name: Object.values(booking)[0] };
  if (d.chance(0.4)) {
    const had = Object.fromEntries(columns.map((h) => [h, booking[h]]));
    // A count the CEO corrects, and cells he leaves out: the team wrote them.
    if (had.Rooms && d.chance(0.3)) had.Rooms = 1 + d.upTo(4);
    for (const h of ['Rooms', 'Guests', 'City', 'Gender', 'Passengers', 'Route']) if (had[h] !== undefined && d.chance(0.4)) cells[h] = '';
    row.team = { had, then: d.of(DONE), agent: d.of(AGENTS).id, vendor: d.of(VENDORS).id, sale: 1000 + d.upTo(90000), cost: 500 + d.upTo(80000), nightly: service === 'hotel' && d.chance(0.5) };
  }
  const { team } = row;
  const back = team && team.then === 'came back' ? team : null;
  if (service === 'hotel' && !team && d.chance(0.15)) cells[d.of(['Rooms', 'Guests'])] = '';
  const count = (h) => Number(cells[h] || (team ? team.had[h] : 0)) || 0;
  const stay = service === 'hotel' ? { rooms: count('Rooms'), guests: count('Guests'), nights: nightsIn(booking) } : null;
  if (stay && d.chance(0.3)) cells.Nights = d.of([stay.nights, `${stay.nights} nights`, 'half board']);

  /** An account by one of its names, by a name to be chosen, or by none. */
  const account = (key, list, unknown, choices, otherwise) => {
    const kind = d.upTo(10);
    if (kind > 6) return otherwise;
    const known = kind < 6 ? d.of(list) : null;
    cells[key] = known ? d.of(known.as) : unknown;
    return known ? known.id : choices[unknown.toLowerCase()] || '';
  };
  row.agent = account('Agent account', AGENTS, 'Demo Travels', book.agents, chosen.agent || (back || (team && team.then === 'allocated') ? team.agent : ''));
  const said = d.chance(0.3);
  if (said) cells['ROE reason'] = 'Agreed for this group';
  const about = { stay, tab: set, said, reasons: book.roeReasons };
  const sell = side(d, 'Selling', about);
  const buy = d.chance(0.7) ? side(d, 'Cost', { ...about, beside: sell }) : null;
  Object.assign(cells, sell.cells, buy ? buy.cells : {});
  row.sale = sell.pkr;
  row.costed = Boolean(buy || back);
  if (buy) {
    row.cost = buy.pkr;
    row.vendor = account('Vendor account', VENDORS, 'Demo Hotels', book.vendors, chosen.vendor || (back ? back.vendor : ''));
    if (d.chance(0.5)) cells['Bill ref'] = `B-${n}`;
  } else {
    // The cost it came back with stays, with its vendor; one that is charged
    // per room and night follows the rooms.
    row.cost = !back ? 0 : back.nightly ? worth(400, Number(RATES.SAR), stay.rooms * stay.nights) : back.cost;
    row.vendor = back ? back.vendor : '';
  }
  row.sides = [sell, buy].filter(Boolean);
  if (d.chance(0.5)) cells.Description = `Group ${n}`;
  if (d.chance(0.3)) cells.Mobile = '0300 0000000';
  if (d.chance(0.12)) {
    Object.assign(cells, d.of(stay ? [...WRONG, ...WRONG_STAY] : WRONG));
    row.wrong = true;
  }
  return row;
}

/**
 * A made-up workbook, number [n], on the headings of the [template]: what the
 * console sends (`tabs`, `settings`, `agents`, `vendors`, `tabAgent`,
 * `tabVendor`, `roeReasons`; `answers` is for the rig to fill in, by the
 * `answer` of each row), and `rows`, for each of them
 *   tab, service, line, name, cells
 *   team     what the team did with this booking before, or null: { had: the
 *            cells of its own sheet, then, agent, vendor, sale, cost, nightly }
 *   status   where it must stand
 *   sale, cost, agent, vendor   what it must be worth, and whose it must be;
 *            `costed` when it has a cost at all
 *   storable whether "Import only" may keep it
 *   answer   what the CEO says of a row of the team that may be this booking:
 *            "fill", "id" (the same, by its id), "new", or "" for nothing
 *   open     only a person can say it, and nobody has
 */
export function madeUpBook(d, n, template) {
  const services = Object.keys(BOOKINGS).filter(() => d.chance(0.45));
  if (!services.length) services.push('hotel');
  const book = { tabs: [], settings: {}, agents: {}, vendors: {}, tabAgent: {}, tabVendor: {}, roeReasons: {}, answers: {}, rows: [] };
  for (const [c, list] of Object.entries(CHANGED)) for (const roe of list) if (d.chance(0.5)) book.roeReasons[`${c}|${roe}`] = 'Agreed with the agent';
  // Two names nobody knows; sometimes the CEO has chosen what they mean.
  if (d.chance(0.5)) book.agents['demo travels'] = 'AG9';
  if (d.chance(0.5)) book.vendors['demo hotels'] = 'VN9';

  for (const service of services) {
    const { tab: name } = BOOKINGS[service];
    const heads = template.find((t) => t.service === service).table[0];
    const set = { currency: d.of(['', '', 'SAR', 'PKR']), strictTotals: d.chance(0.25), includeSetAside: d.chance(0.5) };
    const chosen = { agent: d.chance(0.5) ? d.of(AGENTS).id : '', vendor: d.chance(0.5) ? d.of(VENDORS).id : '' };
    book.settings[name] = set;
    book.tabAgent[name] = chosen.agent;
    book.tabVendor[name] = chosen.vendor;
    const rows = [];
    for (let count = 1 + d.upTo(9); count > 0; count--) {
      rows.push(madeUpRow(d, n * 100 + book.rows.length + rows.length + 1, service, book, set, chosen));
      // The same booking once more.
      if (d.chance(0.06)) rows.push({ ...rows[rows.length - 1], again: true });
    }
    // A blank currency beside one that is said is no word for rupees.
    const foreign = rows.some(({ cells }) => ['Selling currency', 'Cost currency'].some((h) => /^(sar|usd|aed)$/i.test(cells[h] || '')));
    rows.forEach((r, i) => {
      const then = r.team && r.team.then;
      const wrong = r.wrong || r.sides.some((x) => x.wrong);
      const asks = r.sides.some((x) => x.blank && (x.small || foreign));
      // The clerk's sheet says less than the CEO's, so whether his row is this
      // booking is a question. While it is on an invoice, or was set aside,
      // nobody guesses. The second of two in the file says the same. A tour is
      // known by its name, place and day, and he has all three.
      const asked = r.team && service !== 'tour';
      const mayBeNew = asked && ['imported', 'priced', 'set aside', 'posted'].includes(then) && Object.entries(r.team.had).every(([h, v]) => v === '' || r.cells[h] !== '');
      r.answer = r.again ? rows[i - 1].answer : mayBeNew && d.chance(0.25) ? 'new' : asked && then === 'posted' && d.chance(0.6) ? d.of(['fill', 'id']) : asked && then === 'set aside' && d.chance(0.25) ? 'fill' : '';
      const ours = wrong ? 'error' : r.again ? 'twice' : !r.agent || (r.costed && !r.vendor) ? 'noAccount' : asks || r.sides.some((x) => x.noCount || x.noReason) ? 'held' : 'ready';
      const status = asked && !r.answer && then === 'posted' ? { error: 'error', twice: 'twice' }[ours] || 'held' : r.answer !== 'new' && then === 'posted' ? 'posted'
        : !r.answer && then === 'set aside' && !set.includeSetAside ? 'setAside' : ours;
      const open = asked && !r.answer && (then === 'posted' || status === 'setAside');
      Object.assign(r, { line: i + 2, asks, open, status, storable: !open && !asks && !r.sides.some((x) => x.noReason) });
    });
    book.rows.push(...rows);
    // The columns in the order of the template or in any other, and one more
    // that nobody reads.
    const mixed = [...heads, 'Mobile'].map((h) => [d.upTo(1e6), h]).sort((a, b) => a[0] - b[0]).map(([, h]) => h);
    book.tabs.push(tab(name, d.chance(0.5) ? mixed : heads, rows.map((r) => r.cells)));
  }
  return book;
}
