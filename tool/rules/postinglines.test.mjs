/**
 * Whose line an invoice line is, and what it charges him (owner, 22 Dec):
 * the one question behind the invoice sync, Review and the manual check.
 * syncDecisions answers it; nothing is stored here.
 *
 *  1. the cases the audit of 22 December worked out, one by one;
 *  2. two travellers of one name;
 *  3. what an answer carries for the card;
 *  4. thousands of made-up invoices whose truth is known: nobody who
 *     stands on his invoice is put back, nobody who was taken off stays
 *     posted without a word, no wrong amount is written.
 *
 *   node tool/rules/postinglines.test.mjs
 *
 * Every name and passport here is made up.
 */
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
// SERVICE_POSTING: another copy of the rules, to see this rig fail on it.
const sp = require(process.env.SERVICE_POSTING || '../../functions/service-posting.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${typeof detail === 'string' ? detail : JSON.stringify(detail)}`}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const row = (id, service, name, amount, fields = {}, extra = {}) => ({ id, row: {
  service, agentId: 'AG1', agentName: 'Test Agent One', fields: { name, salePkr: amount, ...fields },
  posting: { ref: 'MF-PST-1', invoice: 'MF-INV-1', amountPkr: amount }, ...extra } });
const visa = (id, name, passportNumber, amount = 45000, fields = {}) =>
  row(id, 'visa', name, amount, { passportNumber, visaType: 'Umrah', ...fields });
const ticket = (id, name, amount = 45000, fields = {}) => row(id, 'ticket', name, amount, { sector: 'LHE-JED', ...fields });
const hotel = (id, name, amount) => row(id, 'hotel', name, amount, { hotel: 'Test Hotel', city: 'Makkah' });
const facts = (d) => Object.entries(d).map(([l, v]) => ({ l, v }));
const inv = (items, extra = {}) => ({ number: 'MF-INV-1', status: 'unpaid', paidPkr: 0, agentId: 'AG1', items, ...extra });
/** The line the Posting Center writes for a row. */
const own = (x, more = []) => { const l = sp.invoiceItem(x.row.service, x.row); return { ...l, details: [...l.details, ...more] }; };
/** The travellers as the service forms list them. */
const listed = (rows) => rows.map((x, i) => ({ l: `Traveller ${i + 1}`,
  v: `${x.row.fields.name}, Passport ${x.row.fields.passportNumber || '-'}` }));
const stay = (nights, unit, who) => ({ title: `Hotel · Second Test Hotel, Madinah · ${nights} nights × 1 room`,
  qty: nights, unitPkr: unit, details: [...facts({ Hotel: 'Second Test Hotel', Nights: nights }), ...listed(who)] });
const answers = (rows, items, extra) => sp.syncDecisions(rows, inv(items, extra))
  .map((d) => (d.action === 'amount' ? `amount ${d.amountPkr}` : d.action));

const ONE = visa('one', 'Test Traveller One', 'ZZ0000001');
const TWO = visa('two', 'Test Traveller Two', 'ZZ0000002', 47000);
const THREE = visa('three', 'Test Traveller Three', 'ZZ0000003');
const FOUR = visa('four', 'Test Traveller Four', 'ZZ0000004');
const FIVE = visa('five', 'Test Traveller Five', 'ZZ0000005');

console.log('\n1. the cases of the audit');
{
  const group = (rows, qty, unitPkr = 45000) => ({ title: `Umrah visa x ${qty}`, qty, unitPkr, details: listed(rows) });
  const family = [{ l: 'Description', v: 'Test Traveller One and family' }];
  const G = hotel('h', 'Test Guest One', 30000);
  const part = ticket('part', 'Test Traveller'), whole = ticket('whole', 'Test Traveller One', 47000);
  const short = visa('short', 'Ali', 'ZZ0000009');
  const CAR = row('c', 'transport', 'Test Traveller One', 9000, { vehicle: 'GMC', pickup: 'Jeddah', dropoff: 'Makkah' });
  const ride = (route, unitPkr) => ({ title: `Transport · ${route} · GMC`, qty: 1, unitPkr, details: facts({ Route: route, Passengers: 'Test Traveller One' }) });
  for (const [name, rows, items, want] of [
    ['nothing changed, two visas', [ONE, TWO], [own(ONE), own(TWO)], ['keep', 'keep']],
    ['a hotel line that names both guests was added: the owner\'s everyday invoice', [ONE, TWO],
      [own(ONE), own(TWO), stay(4, 12000, [ONE, TWO])], ['keep', 'keep']],
    ['One\'s visa taken off, the hotel still names him', [ONE, TWO], [own(TWO), stay(4, 12000, [ONE, TWO])], ['unpost', 'keep']],
    ['both visas taken off, the hotel stays', [ONE, TWO], [stay(4, 12000, [ONE, TWO])], ['unpost', 'unpost']],
    ['a line of 3 naming three', [ONE, THREE, FOUR], [group([ONE, THREE, FOUR], 3)], ['keep', 'keep', 'keep']],
    ['a line of 3, two of them are posted here', [ONE, THREE], [group([ONE, THREE, FOUR], 3)], ['keep', 'keep']],
    ['a line of 3, one of them is posted here', [ONE], [group([ONE, THREE, FOUR], 3)], ['keep']],
    ['a line of 3 naming four, all posted here', [ONE, THREE, FOUR, FIVE], [group([ONE, THREE, FOUR, FIVE], 3)],
      ['keep', 'keep', 'keep', 'keep']],
    ['a group at one price: 1 x 137,000 naming three', [ONE, TWO, THREE], [group([ONE, TWO, THREE], 1, 137000)], ['keep', 'keep', 'keep']],
    ['a line of 3 made by hand, with no names', [ONE, THREE, FOUR], [{ title: 'Umrah visas (group)', qty: 3, unitPkr: 45000 }],
      ['manual', 'manual', 'manual']],
    ['3 nights x 10,000 posted at 30,000, stamped', [G], [{ title: 'Hotel — Test Guest One', qty: 3, unitPkr: 10000, rowId: 'row:h' }], ['keep']],
    ['the same, now 3 x 11,000', [G], [{ title: 'Hotel — Test Guest One', qty: 3, unitPkr: 11000, rowId: 'row:h' }], ['amount 33000']],
    ['2 rooms x 3 nights as 6 x 10,000, found by guest and hotel', [hotel('h', 'Test Guest One', 60000)],
      [{ title: 'Hotel · Test Hotel, Makkah · 3 nights × 2 rooms', qty: 6, unitPkr: 10000, details: facts({ Traveller: 'Test Guest One' }) }], ['keep']],
    ['One\'s visa taken off beside a hotel of 3 nights with its own row', [ONE, G],
      [{ title: 'Hotel — Test Guest One', qty: 3, unitPkr: 10000, rowId: 'row:h' }], ['unpost', 'keep']],
    ['tickets whose Description names One on every line; One taken off', [ticket('a', 'Test Traveller One'), ticket('b', 'Test Traveller Two', 47000)],
      [own(ticket('b', 'Test Traveller Two', 47000), family)], ['unpost', 'keep']],
    ['"Test Traveller" taken off, "Test Traveller One" stays', [part, whole], [own(whole)], ['unpost', 'keep']],
    ['"Ali" taken off, another line has the label "Nationality"', [short, TWO],
      [own(TWO), { title: 'Umrah visa — Test Traveller Nine', qty: 1, unitPkr: 52000, details: facts({ Nationality: 'Pakistani' }) }], ['manual', 'keep']],
    ['the passport typed with spaces, the name gone from the line', [ONE],
      [{ title: 'Umrah visa', qty: 1, unitPkr: 45000, details: facts({ 'Passport number': 'ZZ 000 0001' }) }], ['keep']],
    ['only a line "Discount — Test Traveller One" of -5,000 names him', [ONE, TWO],
      [own(TWO), { title: 'Discount — Test Traveller One', qty: 1, unitPkr: -5000 }], ['manual', 'keep']],
    ['a quantity of 0', [ONE], [{ ...own(ONE), qty: 0 }], ['manual']],
    ['a quantity of 1.5', [ONE], [{ ...own(ONE), qty: 1.5 }], ['manual']],
    ['his own line now 50,000', [ONE, TWO], [{ ...own(ONE), unitPkr: 50000 }, own(TWO)], ['amount 50000', 'keep']],
    ['a line of 2 now 50,000 each', [ONE, THREE], [group([ONE, THREE], 2, 50000)], ['amount 50000', 'amount 50000']],
    ['one traveller\'s visa and ticket, both lines there', [ONE, ticket('t', 'Test Traveller One', 120000)],
      [own(ONE), own(ticket('t', 'Test Traveller One', 120000))], ['keep', 'keep']],
    ['his line typed over to "Umrah visa — T. One"', [ONE, TWO], [{ title: 'Umrah visa — T. One', qty: 1, unitPkr: 45000 }, own(TWO)], ['manual', 'keep']],
    ['his row waits for a discount approval', [{ id: 'one', row: { ...ONE.row, posting: { ...ONE.row.posting, reserved: true } } }], [own(TWO)], ['keep']],
    // Found while this was written into the release: another line of his
    // stands there, and his own was taken off.
    ['One\'s Umrah visa taken off, a Dubai visa of his stays', [ONE], [{ title: 'Dubai visa — Test Traveller One', qty: 1,
      unitPkr: 60000, details: facts({ 'Passport number': 'ZZ0000001' }) }], ['manual']],
    ['"Service fee — Test Traveller One" is not his visa', [ONE], [{ title: 'Service fee — Test Traveller One', qty: 1, unitPkr: 2000 }], ['manual']],
    ['one ticket taken off, his ticket back stays', [ticket('t', 'Test Traveller One', 45000, { pnr: 'PNR001' })],
      [{ title: 'Air ticket JED-LHE — Test Traveller One', qty: 1, unitPkr: 60000, details: facts({ PNR: 'PNR002' }) }], ['manual']],
    ['one stay taken off, a hotel whose name has the other in it stays', [G], [{ title: 'Second Test Hotel, Makkah — Test Guest One', qty: 1, unitPkr: 60000 }], ['manual']],
    ['the ticket back at the same price', [ticket('t', 'Test Traveller One', 45000, { pnr: 'PNR001' })],
      [{ title: 'Air ticket JED-LHE — Test Traveller One', qty: 1, unitPkr: 45000, details: facts({ PNR: 'PNR002' }) }], ['manual']],
    ['a Dubai visa at the same price', [ONE], [{ title: 'Dubai visa — Test Traveller One', qty: 1, unitPkr: 45000 }], ['manual']],
    ['typed over to "Visa — Test Traveller One" at his price: his', [ONE], [{ title: 'Visa — Test Traveller One', qty: 1, unitPkr: 45000 }], ['keep']],
    ['one transfer taken off, another of his stays, at another price or the same', [CAR], [ride('Makkah › Jeddah', 12000)], ['manual']],
    ['the same, at the same price', [CAR], [ride('Makkah › Madinah', 9000)], ['manual']],
    ['his own transfer as the service form writes it, at a new price', [CAR], [ride('Jeddah › Makkah', 9500)], ['amount 9500']],
    ['his line typed over by a service form, at a new price: his visa type is on it', [ONE],
      [{ title: 'Visa · Umrah · Saudi Arabia', qty: 1, unitPkr: 50000, details: listed([ONE]) }], ['amount 50000']],
    ['typed over with other words at his price: his', [ONE], [{ title: 'Visa service for Test Traveller One', qty: 1, unitPkr: 45000 }], ['keep']],
    ['a group at one price of which only one is posted here: his amount stays, a person looks', [ONE],
      [group([ONE, THREE, FOUR], 1, 137000)], ['manual']],
    ['names listed on a line of 3 apart from its text', [ONE, THREE, FOUR], [{ title: 'Umrah visas', qty: 3, unitPkr: 45000,
      travellers: ['Test Traveller One', { name: 'Test Traveller Three' }, { passport: 'ZZ0000004' }] }], ['keep', 'keep', 'keep']],
    ['a line whose note names another who has his own line follows its price', [ONE, TWO],
      [{ ...own(ONE), unitPkr: 50000, note: 'travels with Test Traveller Two' }, own(TWO)], ['amount 50000', 'keep']],
    ['a line without a quantity is for one', [ONE], [{ title: 'Umrah visa — Test Traveller One', unitPkr: 40000 }], ['amount 40000']],
    ['a passport typed "N/A" is no passport', [visa('na', 'Test Traveller Six', 'N/A'), TWO],
      [own(TWO), { title: 'Umrah visa', qty: 1, unitPkr: 45000, details: facts({ Nationality: 'China' }) }], ['manual', 'keep']],
    // The words of the sheet and of the invoice form need not be the same (review of 22 December, money 9).
    ['the sheet says "Umrah Visa", the form "Umrah"', [visa('v', 'Test Traveller One', 'ZZ1000001', 0, { visaType: 'Umrah Visa' })],
      [{ title: 'Visa · Umrah · Saudi Arabia', qty: 1, unitPkr: 45000, details: listed([visa('v', 'Test Traveller One', 'ZZ1000001')]) }], ['amount 45000']],
    ['the sheet says "Umrah", the form "Umrah visa", and there is no passport on it', [visa('v', 'Test Traveller One', '', 0)],
      [{ title: 'Umrah visa · Saudi Arabia', qty: 1, unitPkr: 45000, details: listed([visa('v', 'Test Traveller One', '')]) }], ['amount 45000']],
    ['"Visit" on the sheet, "Tourist" on the form: his passport stands on that one visa line', [visa('v', 'Test Traveller One', 'ZZ1000001', 0, { visaType: 'Visit' })],
      [{ title: 'Visa · Tourist · Testland', qty: 1, unitPkr: 45000, details: listed([visa('v', 'Test Traveller One', 'ZZ1000001')]) }, stay(4, 12000, [visa('v', 'Test Traveller One', 'ZZ1000001')])], ['amount 45000']],
    ['the same without a passport: a person looks', [visa('v', 'Test Traveller One', '', 0, { visaType: 'Visit' })],
      [{ title: 'Visa · Tourist · Testland', qty: 1, unitPkr: 45000, details: listed([visa('v', 'Test Traveller One', '')]) }], ['manual']],
    ['his passport on two visa lines, neither of the type of his sheet: a person looks', [visa('v', 'Test Traveller One', 'ZZ1000001', 0, { visaType: 'Visit' })],
      ['Tourist', 'Work'].map((type) => ({ title: `Visa · ${type} · Testland`, qty: 1, unitPkr: 45000, details: listed([visa('v', 'Test Traveller One', 'ZZ1000001')]) })), ['manual']],
    ...[['the PNR was not typed on the form', {}, 'amount 145000'], ['the PNR on the form is another one', { PNR: 'PNRBBB' }, 'manual'], ['the PNR is his, in small letters', { PNR: 'pnraaa' }, 'amount 145000'],
      ['the form has a ticket number, the sheet has none', { 'Ticket no.': '157 0000000001' }, 'amount 145000']].map(([what, more, want]) => [`a ticket found by its passport: ${what}`,
      [ticket('t', 'Test Traveller One', 0, { passportNumber: 'ZZ1000001', pnr: 'PNRAAA', sector: '' })],
      [{ title: `Air ticket · Test Traveller One · Test Air · LHE › JED${more.PNR ? ` · PNR ${more.PNR.toUpperCase()}` : ''}`, qty: 1, unitPkr: 145000, details: facts({ Passenger: 'Test Traveller One', 'Passport no.': 'ZZ1000001', ...more }) }], [want]]),
    ['a ticket whose number on the line is another one\'s', [ticket('t', 'Test Traveller One', 0, { passportNumber: 'ZZ1000001', ticketNumber: '1570000000001', sector: '' })],
      [{ title: 'Air ticket · Test Traveller One · Test Air', qty: 1, unitPkr: 145000, details: facts({ 'Passport no.': 'ZZ1000001', 'Ticket no.': '1570000000002' }) }], ['manual']],
    ['his passport on the line of another hotel: his own stay was taken off', [row('h', 'hotel', 'Test Guest One', 0, { hotel: 'Second Test Hotel', city: 'Makkah', passport: 'ZZ1000001' })],
      [{ title: 'Hotel · Test Hotel, Makkah · 3 nights × 1 room', qty: 3, unitPkr: 27000, details: [...facts({ Hotel: 'Test Hotel' }), { l: 'Traveller 1', v: 'Test Guest One, Passport ZZ1000001' }] }], ['manual']],
    ['his passport on the line of another entry of his, now for two: his own was taken off', [visa('gone', 'Test Traveller One', 'ZZ1000001', 67000, { visaType: 'Tourist' }), visa('v', 'Test Traveller One', 'ZZ1000001', 44000)],
      [{ title: 'Umrah visa · Test Traveller One · Passport ZZ1000001', qty: 2, unitPkr: 44000, postingRowId: 'v' }], ['manual', 'keep']],
    // Two trips of one passport, posted on one invoice and saved again in the invoice form.
    ...[['both lines are there, one of them dearer now', [0, 1], ['keep', 'amount 48000']], ['the first trip was taken off', [1], ['manual', 'amount 48000']]].map(([what, left, want]) => {
      const trip = (id, travelDate) => visa(id, 'Test Traveller One', 'ZZ1000001', 45000, { travelDate });
      const both = [trip('jan', '2027-01-10'), trip('jun', '2027-06-10')];
      return [`two visas of one passport for two dates: ${what}`, both, left.map((i) => ({ ...own(both[i]), unitPkr: i ? 48000 : 45000 })), want];
    }),
    ['names in Urdu', [visa('u1', 'علی رضا', ''), visa('u2', 'سارہ خان', '')],
      [{ title: 'ویزا — سارہ خان', qty: 1, unitPkr: 45000 }, { title: 'ویزا — بلال احمد', qty: 1, unitPkr: 45000, postingRowId: 'x' }], ['manual', 'keep']],
  ]) {
    const got = answers(rows, items);
    check(name, same(got, want), `${got.join(', ')}; should be ${want.join(', ')}`);
  }
  check('the order of the rows changes nothing', same(answers([TWO, ONE], [own(TWO), stay(4, 12000, [ONE, TWO])]), ['keep', 'unpost'])
    && same(answers([whole, part], [own(whole)]), ['keep', 'unpost']));
  check('an answer that changes nothing carries the amount the row has',
    sp.syncDecisions([G], inv([{ title: 'Hotel — Test Guest One', qty: 3, unitPkr: 10000, rowId: 'row:h' }]))[0].amountPkr === 30000);
}

console.log('\n2. two travellers of one name');
{
  const A = visa('a', 'Test Traveller Same', 'ZZ0000011'), B = visa('b', 'Test Traveller Same', 'ZZ0000012');
  const bare = { title: 'Umrah visa — Test Traveller Same', qty: 1, unitPkr: 45000 };
  check('the passport on the line tells them apart, and the other is not taken for him',
    same(answers([A, B], [own(A)]), ['keep', 'manual']) && same(answers([A, B], [own(B)]), ['manual', 'keep']),
    [answers([A, B], [own(A)]), answers([A, B], [own(B)])]);
  check('without it neither is guessed', same(answers([A, B], [bare]), ['manual', 'manual']));
  const said = sp.syncDecisions([A, B], inv([{ ...bare, postingRowId: 'a' }]))[1];
  check('once the line is A\'s nothing on it can be B\'s, and the card says so',
    said.action === 'manual' && same(said.open, []) && sp.manualReason(said, { account: 'Test Agent One', invoice: 'MF-INV-1' })
      === 'Posted to Test Agent One on invoice MF-INV-1. One line there carries this traveller\'s name or passport '
        + '("Umrah visa — Test Traveller Same", PKR 45,000), but it is another entry\'s.', said);
  check('nor can it be a third one\'s, who was taken off', answers([A, B, ONE], [{ ...bare, postingRowId: 'a' }])[2] === 'unpost',
    answers([A, B, ONE], [{ ...bare, postingRowId: 'a' }]));
}

console.log('\n3. what an answer carries for the card');
{
  const renamed = { title: 'Umrah visas, second group', qty: 1, unitPkr: 52000 };
  const group = { title: 'Umrah visas, third group', qty: 3, unitPkr: 45000 };
  let d = sp.syncDecisions([ONE, TWO], inv([own(TWO), renamed, group, { title: 'Discount', qty: 1, unitPkr: -500 }]))[0];
  check('the lines nobody is matched to, with what each charges, and which of them is for one entry',
    d.reason === 'no-line-match' && same(d.named, []) && same(d.open.map((l) => [l.line, l.title, l.amountPkr, l.room, l.single]), [
      [1, 'Umrah visas, second group', 52000, 1, true], [2, 'Umrah visas, third group', 135000, 3, false],
      [3, 'Discount', -500, 1, false]]), d);
  d = sp.syncDecisions([ONE], inv([{ ...own(ONE), title: 'Umrah visa for One' }, { ...own(ONE), title: 'Second visa for One' }]))[0];
  const why = (x) => sp.manualReason(x, { account: 'Test Agent One', invoice: 'MF-INV-1' }).replace('Posted to Test Agent One on invoice MF-INV-1', '');
  check('two lines that name him: the card says two', d.reason === 'named-not-certain' && same(d.named.map((l) => l.line), [0, 1])
    && why(d) === '. More than one line there carries this traveller\'s name or passport, so which one is this entry\'s is not certain.', [why(d), d]);
  check('one that names him but is something else: the card names it', why(sp.syncDecisions([ONE], inv([{ title: 'Service fee — Test Traveller One',
    qty: 1, unitPkr: 2000 }]))[0]) === '. One line there carries this traveller\'s name or passport ("Service fee — Test Traveller One", PKR 2,000), '
      + 'but it may be for something else.');
  check('none: the card says none', why(sp.syncDecisions([ONE], inv([renamed]))[0])
    === ', but no line on that invoice carries this traveller\'s name or passport — the line may be grouped or renamed.');
  const priced = (i) => { const items = [{ ...own(ONE), ...i }]; const x = sp.syncDecisions([ONE], inv(items))[0];
    return sp.manualReason(x, { account: 'Test Agent One', invoice: 'MF-INV-1', line: items[x.line] }); };
  check('a line with no price for one, or one price for several: the card says which', priced({ qty: 1.5 }).endsWith(
    'but its line there ("Umrah visa — Test Traveller One", 1.5 at PKR 45,000) has no price for one entry.')
    && priced({ unitPkr: 137000, details: listed([ONE, TWO, THREE]) }).endsWith(
      'and its line there ("Umrah visa — Test Traveller One", PKR 137,000) has one price for several travellers.'));
  const kept = { id: 'one', row: { ...ONE.row, posting: { ...ONE.row.posting, lineTitle: renamed.title } } };
  check('a line a person said is his is found by its title when the stamp is gone',
    same(answers([kept, TWO], [own(TWO), renamed]), ['amount 52000', 'keep'])
    && same(answers([kept, TWO], [own(TWO), { ...renamed, title: 'Umrah visas, last group' }]), ['manual', 'keep'])
    && same(answers([kept, TWO], [own(TWO), renamed, renamed]), ['manual', 'keep']));

  // How many may be confirmed on what is left.
  const open = (id, reason, ...lines) => ({ id, reason, open: lines.map(([line, room]) => ({ line, room })) });
  check('one line for one: the first is confirmed, the second is not',
    sp.roomToConfirm([open('a', 'no-line-match', [1, 1]), open('b', 'no-line-match', [1, 1])], 'a')
    && !sp.roomToConfirm([open('a', 'confirmed', [1, 1]), open('b', 'no-line-match', [1, 1])], 'b'));
  check('a line of three takes three, not four', sp.roomToConfirm([open('a', 'confirmed', [1, 3]), open('b', 'confirmed', [1, 3]),
    open('c', 'no-line-match', [1, 3])], 'c') && !sp.roomToConfirm([open('a', 'confirmed', [1, 3]), open('b', 'confirmed', [1, 3]),
    open('d', 'confirmed', [1, 3]), open('c', 'no-line-match', [1, 3])], 'c'));
  check('one who can be on another line makes room', sp.roomToConfirm([open('a', 'confirmed', [0, 1], [1, 1]),
    open('b', 'no-line-match', [0, 1])], 'b'));
  check('two confirmed on one line before today do not stand in the way of a third with a line of his own',
    sp.roomToConfirm([open('a', 'confirmed', [0, 1]), open('b', 'confirmed', [0, 1]), open('c', 'no-line-match', [1, 1])], 'c'));
}

console.log('\n4. made-up invoices whose truth is known');
{
  let seed = 22;
  const rnd = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff; };
  const pick = (a) => a[Math.floor(rnd() * a.length)], chance = (p) => rnd() < p;
  const NAMES = ['Test Traveller', 'Test Traveller One', 'Test Traveller Two', 'Test One', 'Ali', 'Test Ali', 'Test Ali Khan', 'Alina Test'];
  const score = { rows: 0, right: 0, manual: 0, putBackAlthoughHeStands: 0, staysAlthoughTakenOff: 0, wrongAmount: 0 };
  const wrong = [];
  for (let it = 0; it < 6000; it++) {
    // One to four travellers, two of them with one name now and then.
    const T = [];
    if (chance(0.3)) { const name = pick(NAMES); T.push({ name, pp: 'ZZ7000001' }, { name, pp: 'ZZ7000002' }); }
    while (T.length < 1 + Math.floor(rnd() * 4)) {
      const name = pick(NAMES);
      if (!T.some((t) => t.name === name)) T.push({ name, pp: `ZZ${1000000 + NAMES.indexOf(name) * 111}` });
    }
    const rows = [], items = [], truth = new Map();
    const post = (x, line) => { rows.push(x); truth.set(x.id, x.row.posting.amountPkr); items.push({ ...line, of: x.id }); };
    const words = chance(0.2) ? [{ l: 'Description', v: `${T[0].name} and family` }] : [];
    T.forEach((t, i) => {
      if (chance(0.8)) { const x = visa(`v${i}`, t.name, t.pp, pick([42000, 45000, 47000])); post(x, own(x, words)); }
      if (chance(0.35)) { const x = ticket(`k${i}`, t.name, pick([110000, 120000])); post(x, own(x, words)); }
    });
    if (chance(0.35)) {
      const nights = pick([1, 3, 4, 5]), unit = pick([9000, 12000]), x = hotel('h', T[0].name, nights * unit);
      post(x, chance(0.5) ? own(x) : { title: `Hotel · Test Hotel, Makkah · ${nights} nights × 1 room`, qty: nights, unitPkr: unit,
        details: facts({ Hotel: 'Test Hotel', Nights: nights, Traveller: `${T[0].name}, Passport ${T[0].pp}` }) });
    }
    if (!rows.length) continue;
    // What the desk adds with the service forms: nothing posted behind it.
    const all = T.map((t, i) => ({ l: `Traveller ${i + 1}`, v: `${t.name}, Passport ${t.pp}` }));
    if (chance(0.35)) items.push({ ...stay(pick([2, 4, 6]), 11000, []), details: [...facts({ Hotel: 'Second Test Hotel' }), ...all] });
    if (chance(0.25)) items.push({ title: 'Transport · Jeddah Airport › Makkah · Hiace', qty: pick([1, 2]), unitPkr: 8000,
      details: facts({ Passengers: T.map((t) => t.name).join(', ') }) });
    if (chance(0.15)) items.push({ title: chance(0.5) ? 'Service fee' : `Service fee — ${T[0].name}`, qty: 1, unitPkr: 2000 });
    // Other things of the first traveller, now and then at the same price.
    if (chance(0.1)) items.push({ title: `Dubai visa — ${T[0].name}`, qty: 1, unitPkr: pick([45000, 60000]), details: facts({ 'Passport number': T[0].pp }) });
    if (chance(0.1)) items.push({ title: `Air ticket JED-LHE — ${T[0].name}`, qty: 1, unitPkr: pick([90000, 110000, 120000]), details: facts({ Route: 'JED-LHE' }) });
    // What the desk changes.
    const takeOff = (id) => { items.splice(items.findIndex((i) => i.of === id), 1); truth.set(id, null); };
    const visas = rows.filter((x) => x.row.service === 'visa'), what = rnd();
    if (what < 0.35) takeOff(pick(rows).id);
    else if (what < 0.45) visas.forEach((x) => takeOff(x.id));
    else if (what < 0.62 && visas.length > 1) {
      // The visas become one line: a price each, or one for the group.
      const each = visas.every((x) => x.row.fields.salePkr === visas[0].row.fields.salePkr);
      const total = visas.reduce((a, x) => a + x.row.fields.salePkr, 0);
      visas.forEach((x) => items.splice(items.findIndex((i) => i.of === x.id), 1));
      items.push({ title: 'Visa · Umrah · Saudi Arabia', qty: each ? visas.length : 1,
        unitPkr: each ? visas[0].row.fields.salePkr : total, details: listed(visas) });
    } else if (what < 0.72) {
      const x = pick(rows), i = items.find((y) => y.of === x.id);
      i.unitPkr += 1000;
      truth.set(x.id, i.qty * i.unitPkr);
    }
    if (!items.length) continue;
    const stamps = chance(0.3), noPassports = chance(0.3);
    const lines = items.map(({ of, ...i }) => ({ ...i, ...(stamps && of ? { rowId: `row:${of}` } : {}),
      ...(noPassports ? { details: (i.details || []).filter((d) => d.l !== 'Passport number')
        .map((d) => ({ ...d, v: String(d.v).replace(/, Passport ZZ\d+/, '') })) } : {}) }));
    for (const d of sp.syncDecisions(rows, inv(lines))) {
      const should = truth.get(d.id), was = rows.find((x) => x.id === d.id).row.posting.amountPkr;
      score.rows++;
      const verdict = d.action === 'manual' ? 'manual'
        : d.action === 'unpost' ? (should === null ? 'right' : 'putBackAlthoughHeStands')
          : should === null ? 'staysAlthoughTakenOff'
            : d.action === 'amount' && Math.abs(d.amountPkr - should) > 0.005 ? 'wrongAmount'
              : d.action === 'keep' && Math.abs(was - should) > 0.005 ? 'manual' : 'right';
      score[verdict]++;
      if (!['right', 'manual'].includes(verdict) && wrong.length < 2) wrong.push({ verdict, d, rows: rows.map((x) => x.row.fields), lines });
    }
  }
  console.log(`        ${JSON.stringify(score)}`);
  check('nobody who stands on his invoice is put back', score.putBackAlthoughHeStands === 0, wrong);
  check('nobody who was taken off stays posted without a word', score.staysAlthoughTakenOff === 0, wrong);
  check('no wrong amount is written', score.wrongAmount === 0, wrong);
  check('and at most one row in six is left to a person', score.rows > 15000 && score.manual * 6 <= score.rows, score);

  const many = Array.from({ length: 200 }, (_, i) => visa(`m${i}`, `Test Traveller Number ${i}`, `ZZ${1000000 + i}`));
  const from = performance.now();
  const big = answers(many, many.map((x) => ({ ...own(x), title: `30 days, ${x.row.fields.name}` })));
  const ms = Math.round(performance.now() - from);
  check(`two hundred travellers whose titles were typed over: ${ms} ms`, big.every((a) => a === 'keep') && ms < 5000);
}

console.log(`\npostinglines: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
