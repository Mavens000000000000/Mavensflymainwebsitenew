// Three thousand made-up invoices, six random steps each: lines edited,
// added, removed and put in another order, the row ids lost, a stay
// marked by the desk, a room changed by the desk, the invoice cancelled
// and put back. What must hold after every step is written out below.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';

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

function play(seed, runs) {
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
      hcn: rnd() < 0.3 ? `H-${uid}` : '', posted: rnd() < 0.3, qty: pick([1, 5, 10]) };
  };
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
          'Rooms': String(x.rooms), 'Room type': x.room, 'Confirmation number': x.hcn }) };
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
      const act = rnd();
      const mine = lines.filter((x) => !x.visa);
      const live = b.components.filter((c) => c.kind === 'hotel' && c.status !== 'cancelled');
      if (act < 0.35 && mine.length) {
        const x = pick(mine);
        x[pick(['from', 'nights', 'room', 'hotel', 'rooms', 'guest', 'hcn', 'qty'])] = undefined;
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
      }
    }
  }
}

for (const seed of [1, 7, 11]) {
  test(`random invoices, seed ${seed}`, () => play(seed, 1000));
}
