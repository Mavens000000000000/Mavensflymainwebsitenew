// Three thousand made-up invoices, six random steps each: lines edited,
// added, removed and put in another order, the row ids lost, a stay
// marked by the desk, a room changed by the desk, the invoice cancelled
// and put back. What must hold after every step is written out below.
//
// Then three thousand more in the words the console writes since the rooms
// (22 December) and wrote before them, priced in each of the four ways, by
// the form or raised from a booking: a save that only changes such words,
// or loses a line's facts, changes no stay, and no quantity is ever a
// number of guests.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { hotelLine } from './hotel-world.mjs';

const require = createRequire(import.meta.url);
const stays = require('../../functions/invoice-stays.js');
const { bookingOf } = require('../../functions/invoice-booking.js');

const N = 'MF-INV-261221-0001';
const MONTHS = ['Jan', 'Feb', 'Mar'];
const iso = (n) => new Date(Date.UTC(2027, 0, 1 + n)).toISOString().slice(0, 10);
const paper = (n) => {
  const d = new Date(Date.UTC(2027, 0, 1 + n));
  return `${d.getUTCDate()} ${MONTHS[d.getUTCMonth()]} ${d.getUTCFullYear()}`;
};
const facts = (o) => Object.entries(o).filter(([, v]) => v).map(([l, v]) => ({ l, v }));
const dayOf = (v) => (v
  ? new Date(Date.parse(v) + 5 * 3600000).toISOString().slice(0, 10) : '');
const read = (c, k) => {
  if (k === 'checkIn') return dayOf(c.startAt);
  if (k === 'checkOut') return dayOf(c.endAt);
  return String((c.fields || {})[k] || '');
};

/** The line raised from a booking: everybody counted, behind the days; before the rooms only the days. */
const raised = (o) => {
  const { title, details } = hotelLine(o);
  const [, , , days, size] = title.split(' · ').filter((p) => !/ guests?$/.test(p)); const all = o.adults + o.children;
  const [nights, rooms] = size.split(' × ');
  return { title: `Hotel · ${o.hotel}, ${o.city}, ${o.room} · ${days.replace('›', 'to')}${o.old ? ''
    : ` · ${rooms} × ${nights} · ${all} guest${all === 1 ? '' : 's'}`}`, qty: 1, unitPkr: o.unit,
  details: details.filter((d) => !/^(Rate basis|Calculation)$/.test(d.l)).map((d) => (d.l === 'Guests'
    ? { l: 'Guests', v: `${/[a-z]/.test(d.v) ? d.v : `${d.v} adults`} (${all} in all)` } : d))
    .concat(o.old ? [] : [{ l: 'Rate basis', v: 'Total' }]) };
};
/** How many guests a stay has. */
const guests = (c) => ['adults', 'children', 'infants']
  .reduce((n, k) => n + (Number((c.fields || {})[k]) || 0), 0) || Number(c.pax) || 0;

function play(seed, runs, words = false) {
  let s = seed;
  const rnd = () => { s = (s * 1103515245 + 12345) % 2147483648; return s / 2147483648; };
  const pick = (a) => a[Math.floor(rnd() * a.length)];
  let uid = 0;
  const hotel = () => {
    uid += 1;
    return { uid, hotel: pick(['Sample Towers', 'Sample Garden', 'Sample Plaza', 'Sample Inn']),
      city: pick(['Makkah', 'Madinah']), room: pick(['Quad', 'Triple', 'Double']),
      from: Math.floor(rnd() * 40), nights: 1 + Math.floor(rnd() * 6),
      rooms: 1 + Math.floor(rnd() * 3), guest: pick(['Adeel Sample', 'Sana Sample', 'Omar Sample']),
      hcn: rnd() < 0.3 ? `H-${uid}` : '', posted: rnd() < 0.3, qty: pick([1, 5, 10]),
      ...(words ? { adults: 1 + Math.floor(rnd() * 60), children: rnd() < 0.3 ? 1 + Math.floor(rnd() * 2) : 0,
        lost: false, ...anew() } : {}) };
  };
  /** Which words a line is written in: the way to price, the console before or now, the form or a booking. */
  const anew = () => ({ basis: pick(['room', 'person', 'stay', 'total']), old: rnd() < 0.5, raised: rnd() < 0.3 });
  const visa = () => { uid += 1; return { uid, visa: true }; };
  const item = (x) => {
    if (x.visa) {
      return { title: 'Visa · Umrah · Saudi Arabia', qty: 1, unitPkr: 100 + x.uid,
        details: facts({ 'Visa type': 'Umrah' }) };
    }
    if (x.posted) {
      return { title: `${x.hotel}, ${x.city} — ${x.guest}`, qty: 1, unitPkr: 1000 + x.uid,
        ...(x.noRow ? {} : { postingRowId: `r${x.uid}` }),
        details: facts({ 'Guest name': x.guest, 'Hotel': x.hotel, 'City': x.city,
          'Check-in': iso(x.from), 'Check-out': iso(x.from + x.nights),
          'Rooms': String(x.rooms), 'Room type': x.room, 'Confirmation number': x.hcn,
          'Guests': words ? String(x.adults + x.children) : '' }) };
    }
    if (words) {
      const line = (x.raised ? raised : hotelLine)({ ...x, from: iso(x.from), to: iso(x.from + x.nights),
        unit: 1000 + x.uid, guests: [`${x.guest} · Passport ZZ0000001 · Male`] });
      // A description typed anew: the console drops the facts of its line.
      return x.lost ? { title: line.title, qty: line.qty, unitPkr: line.unitPkr } : line;
    }
    return { title: `Hotel · ${x.hotel}, ${x.city} · ${x.room} · ${paper(x.from)} › ` +
        `${paper(x.from + x.nights)}`, qty: x.qty, unitPkr: 1000 + x.uid,
    details: facts({ 'Hotel': x.hotel, 'City': x.city, 'Room type': x.room,
      'Check-in': paper(x.from), 'Check-out': paper(x.from + x.nights),
      'Rooms': String(x.rooms), 'Hotel confirmation no. (HCN)': x.hcn,
      'Traveller 1': `${x.guest} · Passport ZZ0000001 · Male` }) };
  };
  const invoice = (lines, status) => ({ number: N, kind: 'invoice', status, dept: 'umrah',
    customerName: 'Adeel Sample', items: lines.map(item) });
  const sync = (b, inv) => stays.planInvoiceStays({ booking: b, invoice: inv, number: N,
    doc: 'i1', mode: inv.status === 'cancelled' ? 'cancelled' : 'live' });
  const applied = (b, p) => ({ ...b, ...p.header, components: p.components,
    invoiceStays: p.invoiceStays });

  for (let run = 0; run < runs; run += 1) {
    let lines = Array.from({ length: 1 + Math.floor(rnd() * 5) },
      () => (rnd() < 0.25 ? visa() : hotel()));
    let status = 'unpaid';
    let b = bookingOf(invoice(lines, status), '2026-12-21T06:00:00.000Z');
    b = applied(b, sync(b, invoice(lines, status)));
    for (let step = 0; step < 6; step += 1) {
      const said = words ? rnd() : 1; // under 0.3: only words change
      const act = said < 0.3 ? 2 : rnd();
      const mine = lines.filter((x) => !x.visa);
      const live = b.components.filter((c) => c.kind === 'hotel' && c.status !== 'cancelled');
      let known = true; // no line that had lost its facts has them again
      if (said < 0.3) {
        for (const x of mine.filter((o) => !o.posted && rnd() < 0.7)) {
          const was = x.lost;
          Object.assign(x, anew(), { lost: rnd() < 0.3 });
          if (was && !x.lost) known = false;
        }
      } else if (act < 0.35 && mine.length) {
        const x = pick(mine);
        x[pick(['from', 'nights', 'room', 'hotel', 'rooms', 'guest', 'hcn', 'qty',
          ...(words ? ['adults', 'children'] : [])])] = undefined;
        for (const [k, v] of Object.entries(hotel())) if (x[k] === undefined) x[k] = v;
      } else if (act < 0.5) lines = [...lines, hotel()];
      else if (act < 0.65 && lines.length > 1) {
        const out = Math.floor(rnd() * lines.length);
        lines = lines.filter((_, i) => i !== out);
      } else if (act < 0.75) lines = [...lines].sort(() => rnd() - 0.5);
      else if (act < 0.82) for (const x of lines) x.noRow = true;
      else if (act < 0.92 && live.length) {
        b.ops = { ...(b.ops || {}), [pick(live).id]: { status: 'checkedIn' } };
      } else if (act < 0.96 && live.length) {
        const c = pick(live); c.fields = { ...c.fields, roomType: 'Desk room' };
      } else status = status === 'unpaid' ? 'cancelled' : 'unpaid';

      const inv = invoice(lines, status);
      const was = JSON.parse(JSON.stringify(b));
      const worked = new Set(b.components.filter((c) =>
        stays.workedOn(b, c, (b.invoiceStays || {})[c.id], null)).map((c) => c.id));
      const plan = sync(b, inv);
      b = applied(b, plan);
      const why = `seed ${seed} run ${run} step ${step}`;

      assert.equal(sync(b, inv).changed, false, `${why}: the same save again changes nothing`);
      if (said < 0.3) {
        assert.deepEqual(plan.events, [], `${why}: other words add, end and say nothing`);
        const bare = (c) => JSON.stringify({ ...c, pax: 0, fields: { ...c.fields, title: '', adults: '', children: '' } });
        for (const [i, c] of (known ? b.components : []).entries()) {
          const old = was.components[i];
          assert.equal(bare(c), bare(old), `${why}: other words change no stay`);
          assert.equal(guests(c), guests(old), `${why}: nor its number of guests`);
          if (old.fields.adults) {
            assert.deepEqual([c.fields.adults, c.fields.children], [old.fields.adults, old.fields.children], `${why}: nor who they are`);
          }
        }
      }
      const ids = b.components.map((c) => c.id);
      assert.equal(new Set(ids).size, ids.length, `${why}: no id twice`);
      assert.ok(!JSON.stringify([b.components.map((c) => ({ ...c, fields: { ...c.fields, title: '' } })),
        b.invoiceStays]).includes('ZZ0000001'), `${why}: no passport on the booking`);
      for (const old of was.components) {
        const c = b.components.find((x) => x.id === old.id);
        assert.ok(c, `${why}: a service is never deleted`);
        if (worked.has(old.id) && old.status !== 'cancelled') {
          assert.notEqual(c.status, 'cancelled', `${why}: a stay in work is never cancelled`);
        }
        if (b.ops && b.ops[old.id]) {
          assert.deepEqual([c.startAt, c.endAt], [old.startAt, old.endAt],
            `${why}: a marked stay is never moved`);
        }
      }
      const link = (id) => (b.invoiceStays || {})[id] || {};
      const there = b.components.filter((c) => c.kind === 'hotel' && c.startAt &&
        c.status !== 'cancelled' && !link(c.id).gone);
      const wanted = status === 'cancelled' ? [] : lines.filter((x) => !x.visa);
      assert.equal(there.length, wanted.length, `${why}: one stay for each hotel line`);
      for (const x of wanted) {
        const at = lines.indexOf(x);
        const c = there.find((o) => link(o.id).from === 'line' && link(o.id).at === at);
        assert.ok(c, `${why}: the stay of line ${at + 1}`);
        const says = stays.stayOfItem(item(x), null);
        for (const k of ['hotelName', 'checkIn', 'checkOut', 'rooms', 'travellers']) {
          if (!says[k] || read(c, k) === says[k]) continue;
          assert.equal((link(c.id).says || {})[k], says[k],
            `${why}: ${k} differs from the invoice and nothing says so`);
        }
        if (!words) continue;
        const [n, all] = [guests(c), x.adults + x.children];
        const before = was.components.find((o) => o.id === c.id);
        if (!x.lost) assert.equal(n, all, `${why}: the guests of line ${at + 1}`);
        else {
          assert.ok([0, x.adults, all].includes(n) || (before && n === guests(before)),
            `${why}: ${n} guests on a line of ${all}`);
        }
      }
    }
  }
}

for (const seed of [1, 7, 11]) {
  test(`random invoices, seed ${seed}`, () => play(seed, 1000));
  test(`random invoices in the words of the rooms and before them, seed ${seed}`, () => play(seed, 1000, true));
}
