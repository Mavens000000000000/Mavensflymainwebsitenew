/**
 * Sheets as staff have them on their computers, for the proof that what
 * imported until 22 December still imports (postingimport.test.mjs): every
 * template the Posting Center ever gave out, every heading by every name it
 * may have, and as many made-up sheets as one asks for.
 *
 * Every name and passport is made up.
 */

/** Every template there was before 22 December: headings, example row. */
export const OLD_TEMPLATES = [
  // 12 December: every column there is, and an example row without a name.
  ['visa', ['Traveller name', 'Passport number', 'Nationality', 'Date of birth', 'Passport expiry', 'Visa type', 'Visa number', 'Group', 'Agent', 'Sale amount (PKR)', 'Note'],
    ['', 'AB1234567', '', '2027-01-15', '2027-01-15', '', '', '', '', '45000', '']],
  ['ticket', ['Passenger name', 'Passport number', 'PNR', 'Ticket number', 'Airline', 'Route', 'Travel date', 'Return date', 'Flight number', 'Baggage', 'Agent', 'Sale amount (PKR)', 'Note'],
    ['', 'AB1234567', '', '', '', '', '2027-01-15', '2027-01-15', '', '', '', '45000', '']],
  ['hotel', ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests', 'Room type', 'Confirmation number', 'Agent', 'Sale amount (PKR)', 'Note'],
    ['', '', '', '2027-01-15', '2027-01-15', '1', '1', '', '', '', '45000', '']],
  ['transport', ['Passenger name', 'Pickup', 'Drop-off', 'Vehicle or service', 'Date', 'Time', 'Passengers', 'Supplier', 'Agent', 'Sale amount (PKR)', 'Note'],
    ['', '', '', '', '2027-01-15', '', '1', '', '', '45000', '']],
  // 13 December: what identifies the record.
  ['visa', ['Passenger name', 'Passport number', 'Visa type'], ['', 'AB1234567', '']],
  ['ticket', ['Passenger name', 'Passport number', 'PNR', 'Ticket number', 'Route'], ['', 'AB1234567', '', '', '']],
  ['hotel', ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Confirmation number'], ['', '', '2027-01-15', '2027-01-15', '']],
  ['transport', ['Passenger name', 'Pickup', 'Drop-off', 'Date'], ['', '', '', '2027-01-15']],
  ['umrah', ['Pilgrim name', 'Passport number', 'Package'], ['', 'AB1234567', '']],
  ['tour', ['Traveller name', 'Passport number', 'Destination'], ['', 'AB1234567', '']],
  // 16 December.
  ['visa', ['Passenger name', 'Passport number', 'Nationality', 'Passport expiry', 'Visa type', 'Visa country', 'Travel date', 'Return date'],
    ['', 'AB1234567', '', '2027-01-15', '', '', '2027-01-15', '2027-01-15']],
  // 19 December: the owner's visa format, and an example that has a name.
  ['visa', ['Passenger name', 'Passport number', 'Visa type', 'Gender'], ['Muhammad Ali (example)', 'AB1234567', 'Umrah', 'Male']],
  ['ticket', ['Passenger name', 'Passport number', 'PNR', 'Ticket number', 'Route'], ['Muhammad Ali (example)', 'AB1234567', 'ABC123', '1572345678901', 'LHE-JED']],
  ['hotel', ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Confirmation number'], ['Muhammad Ali (example)', 'Hilton Makkah', '2027-01-15', '2027-01-20', 'HCN123456']],
  ['transport', ['Passenger name', 'Pickup', 'Drop-off', 'Date'], ['Muhammad Ali (example)', 'Jeddah Airport', 'Makkah hotel', '2027-01-15']],
  ['umrah', ['Pilgrim name', 'Passport number', 'Package'], ['Muhammad Ali (example)', 'AB1234567', '15 days Umrah']],
  ['tour', ['Traveller name', 'Passport number', 'Destination'], ['Muhammad Ali (example)', 'AB1234567', 'Turkey']],
  // 21 December: the travelling dates of a visa.
  ['visa', ['Passenger name', 'Passport number', 'Visa type', 'Gender', 'Travel date', 'Return date'],
    ['Muhammad Ali (example)', 'AB1234567', 'Umrah', 'Male', '2027-01-15', '2027-01-15']],
];

/** What a cell may say, by the type of its column: good, odd and wrong. */
const CELLS = {
  text: ['Traveller One', 'Traveller Two', 'سارہ خان', '  Two  Spaces ', 'Sample Tower Makkah', 'X', '"A" & B', '-', '0', '12345', 'a'.repeat(260), ''],
  passport: ['ZZ0000001', 'zz 000 0002', 'ZZ-0000003', 'ZZ0000001', '12', 'N/A', 'ZZ00000000000001', ''],
  date: ['2027-01-15', '2027/1/5', '15/01/2027', '01/10/2027', '10-1-27', '1.2.2027', '15-Jan-2027', '15 January 2027', '46397', '46397.625', '46400', '', '',
    '2027-01-15T10:00:00Z', '2027-02-30', '31/12/2026', 'Jan 10 2027', 'open', '00/00/0000'],
  money: ['45000', '45,000', 'Rs 45,000', 'Rs. 45000.50', 'PKR 45000', '77', '77', '0', '', '', 'forty', '-5', 'SAR 470', '470 usd', '1e3'],
  int: ['2', '2.0', ' 3 ', '0', '', '999', '2 adults', '1.5', '-1', '1000'],
  gender: ['M', 'male', 'F', 'FEMALE', 'f.', 'Mr', 'Mrs', 'مرد', 'خاتون', 'ذكر', 'أنثى', 'x', ''],
  time: ['14:30', '3 PM', '0.604166666666667', '0.625', '0.3', '14.3', '', ''],
  other: ['1', 'whatever', '', '0300 0000000', 'PKR', 'SAR', 'Rs', '4', '5 nights', '2027-01-29', 'open', '01/02/2027', '77'],
};
/** Columns nobody read until then, or that nobody reads at all. */
const OTHERS = ['S. No', 'Mobile', 'Cost (SAR)', 'Vendor', 'Nights', 'No. of nights', 'Currency', 'ROE', 'Remarks 2', '', 'سیریل', 'Return date', 'Return', 'Sale currency', 'Time', 'Rooms'];

/** The same made-up sheets every time: mulberry32. */
export function dice(seed) {
  let a = seed >>> 0;
  const next = () => {
    a = (a + 0x6D2B79F5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const upTo = (n) => Math.floor(next() * n);
  return { upTo, of: (list) => list[upTo(list.length)], chance: (p) => next() < p };
}

/** A heading as somebody types it: "PASSPORT NO.", "Passport-no". */
function typed(d, name) {
  const spaced = d.chance(0.3) ? name.replace(/(.{4})/, '$1 ') : name;
  return d.of([(s) => s, (s) => s.toUpperCase(), (s) => ` ${s}. `, (s) => `${s}*`, (s) => s.replace(' ', '-')])(spaced);
}

/** One made-up sheet for a service with [fields] (key, type, aliases, required). */
export function madeUpSheet(d, fields) {
  const cols = fields.filter((f) => d.chance(f.required ? 0.97 : 0.45))
    .map((f) => ({ head: typed(d, d.of([f.label, ...f.aliases])), type: f.key === 'time' ? 'time' : f.type }));
  for (let n = d.upTo(5); n > 0; n--) cols.push({ head: d.of(OTHERS), type: 'other' });
  if (cols.length && d.chance(0.08)) cols.push({ ...d.of(cols) });
  for (let i = cols.length - 1; i > 0; i--) {
    const j = d.upTo(i + 1);
    [cols[i], cols[j]] = [cols[j], cols[i]];
  }
  const table = [cols.map((c) => c.head)];
  // Half of the sheets are tidy: only the first, good cells of each kind.
  const tidy = d.chance(0.5);
  for (let n = d.upTo(8); n > 0; n--) {
    if (table.length > 1 && d.chance(0.15)) table.push([...d.of(table.slice(1))]);
    else if (d.chance(0.04)) table.push(cols.map(() => ''));
    else {
      const line = cols.map((c) => (tidy ? d.of(CELLS[c.type].slice(0, 5)) : d.of(CELLS[c.type])));
      table.push(d.chance(0.05) ? line.slice(0, d.upTo(line.length + 1)) : line);
    }
  }
  return table;
}

/** A good value for each type, to test one heading at a time. */
export const GOOD = { text: 'Sample', passport: 'ZZ0000009', date: '46397', money: '45,000', int: '3', gender: 'خاتون' };
