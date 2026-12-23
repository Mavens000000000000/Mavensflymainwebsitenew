// Three thousand made-up invoices, six random steps each: lines edited,
// added, removed and put in another order, the row ids lost, a stay
// marked by the desk, a room changed by the desk, the invoice cancelled
// and put back. What must hold after every step is written out below.
//
// Then three thousand more in the words the console writes since the rooms
// (22 December) and wrote before them, priced in each of the four ways, by
// the form or raised from a booking: a save that only changes such words,
// or loses a line's facts, changes no stay, and no quantity is ever a
// number of guests. The same for a thousand bookings the desk made itself.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { hotelLine, visaLine, paper as printed } from './hotel-world.mjs';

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

const words = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;
/**
 * The lines of a stay raised from its booking: everybody counted, behind
 * the days. [way]: how the booking priced it. Before the rooms ([old]) a
 * total said the days only, and no price by person said the rooms.
 */
const raised = (o, way = 'total') => {
  const all = o.adults + o.children;
  const [rooms, nights, people] = [words(o.rooms, 'room'), words(o.nights, 'night'), words(all, 'person')];
  const head = `Hotel · ${o.hotel}, ${o.city}, ${o.room} · ${printed(o.from)} to ${printed(o.to)}`;
  const before = o.old ? '' : `${rooms} · `;
  const [tail, qty, basis] = {
    total: [o.old ? '' : ` · ${rooms} × ${nights} · ${words(all, 'guest')}`, 1, 'Total'],
    roomNight: [` · ${rooms} × ${nights} (per room per night)`, o.rooms * o.nights, ''],
    personNight: [` · ${before}${people} × ${nights} (per person per night)`, all * o.nights, 'Per person per night'],
    person: [` · ${before}${people} (per person)`, all, 'Per person for the stay'],
    age: [` · ${words(o.adults, 'adult')} (per adult)`, o.adults, ''] }[way];
  const facts = hotelLine(o).details.filter((d) => !/^(Rate basis|Calculation)$/.test(d.l)).map((d) => (d.l === 'Guests'
    ? { l: 'Guests', v: `${/[a-z]/.test(d.v) ? d.v : words(o.adults, 'adult')} (${all} in all)` } : d));
  return [{ title: head + tail, qty, unitPkr: o.unit, details: facts.concat(o.old || !basis ? [] : [{ l: 'Rate basis', v: basis }]) },
    ...(way === 'age' && o.children ? [{ title: `${head} · ${words(o.children, 'child', 'children')} (per child)`,
      qty: o.children, unitPkr: o.unit }] : [])];
};
/** A description typed anew: the console drops the facts of its line. */
const typed = ({ title, qty, unitPkr }) => ({ title, qty, unitPkr });
/** How many guests a stay has. */
const guests = (c) => ['adults', 'children', 'infants']
  .reduce((n, k) => n + (Number((c.fields || {})[k]) || 0), 0) || Number(c.pax) || 0;

const dice = (seed) => { let s = seed;
  return () => { s = (s * 1103515245 + 12345) % 2147483648; return s / 2147483648; }; };

function play(seed, runs, inWords = false) {
  const rnd = dice(seed);
  const pick = (a) => a[Math.floor(rnd() * a.length)];
  let uid = 0;
  const hotel = () => {
    uid += 1;
    return { uid, hotel: pick(['Sample Towers', 'Sample Garden', 'Sample Plaza', 'Sample Inn']),
      city: pick(['Makkah', 'Madinah']), room: pick(['Quad', 'Triple', 'Double']),
      from: Math.floor(rnd() * 40), nights: 1 + Math.floor(rnd() * 6),
      rooms: 1 + Math.floor(rnd() * 3), guest: pick(['Adeel Sample', 'Sana Sample', 'Omar Sample']),
      hcn: rnd() < 0.3 ? `H-${uid}` : '', posted: rnd() < 0.3, qty: pick([1, 5, 10]),
      ...(inWords ? { adults: 1 + Math.floor(rnd() * 60), children: rnd() < 0.3 ? 1 + Math.floor(rnd() * 2) : 0,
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
          'Guests': inWords ? String(x.adults + x.children) : '' }) };
    }
    if (inWords) {
      const o = { ...x, from: iso(x.from), to: iso(x.from + x.nights), unit: 1000 + x.uid,
        guests: [`${x.guest} · Passport ZZ0000001 · Male`] };
      const line = x.raised ? raised(o)[0] : hotelLine(o);
      return x.lost ? typed(line) : line;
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
      const said = inWords ? rnd() : 1; // under 0.3: only words change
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
          ...(inWords ? ['adults', 'children'] : [])])] = undefined;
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
        if (!inWords) continue;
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

test('bookings the desk made, billed again and again in other words: no stay is added, ended or changed', () => {
  const rnd = dice(3); const pick = (a) => a[Math.floor(rnd() * a.length)]; const upTo = (n) => 1 + Math.floor(rnd() * n);
  const midnight = (day) => new Date(`${day}T00:00:00+05:00`).toISOString();
  const lines = (x) => { const all = x.form ? [hotelLine(x)] : raised(x, x.way); return x.lost ? all.map(typed) : all; };
  const anew = (x) => Object.assign(x, { form: rnd() < 0.2, basis: pick(['room', 'person', 'stay', 'total']),
    way: pick(['total', 'roomNight', 'personNight', 'person', 'age']), old: rnd() < 0.5, lost: rnd() < 0.25 });
  for (let run = 0; run < 1000; run += 1) {
    const stay = (_, i) => { const from = upTo(12); const nights = upTo(6);
      return { id: `c${i + 1}`, hotel: pick(['Sample Towers', 'Sample Garden']), city: 'Makkah', room: pick(['Quad', 'Triple']),
        from: iso(from), to: iso(from + nights), nights, rooms: upTo(4), adults: upTo(8), children: rnd() < 0.3 ? upTo(2) : 0,
        hcn: rnd() < 0.5 ? `H-${i}` : '', guests: rnd() < 0.5 ? [pick(['Adeel Sample', 'Sana Sample'])] : [], unit: 100 + i }; };
    const xs = Array.from({ length: upTo(4) }, stay);
    let b = { number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: xs.map((x) => ({ id: x.id, kind: 'hotel', status: 'draft',
      supplierRef: x.hcn, pax: 0, deadlines: [], startAt: midnight(x.from), endAt: midnight(x.to), fields: { hotelName: x.hotel,
        city: x.city, roomType: x.room, rooms: String(x.rooms), adults: String(x.adults), children: String(x.children || ''),
        travellers: x.guests.join('\n') } })) };
    for (const x of xs) Object.assign(anew(x), { form: false, lost: false });
    const first = JSON.stringify(b.components);
    for (let step = 0; step < 6; step += 1) {
      const items = [...xs.flatMap(lines), visaLine()];
      const p = stays.planInvoiceStays({ booking: b, invoice: { number: N, kind: 'invoice', items }, number: N, doc: 'i1' });
      const why = `run ${run} step ${step}: ${items.map((l) => l.title + (l.details ? '' : ' [no facts]')).join(' | ')}`;
      assert.deepEqual([p.events.filter((e) => step || e.what !== 'linked'), p.changes], [[], []], why);
      assert.equal(JSON.stringify(p.components), first, why);
      b = { ...b, components: p.components, invoiceStays: p.invoiceStays };
      if (!step && rnd() < 0.3) b.ops = { [pick(xs).id]: { status: 'checkedIn' } };
      for (const x of xs) if (rnd() < 0.7) anew(x);
    }
  }
});

/**
 * An agent's group: guests with names in two hotels on two days, taken off,
 * added, moved, given other rooms and other hotels, checked in, billed.
 * Whoever is checked in keeps his stay, his number stays his, and every line
 * has a stay of its own.
 */
function group(seed, runs) {
  const rnd = dice(seed); const pick = (a) => a[Math.floor(rnd() * a.length)];
  const FIRST = ['Adeel', 'Bilal', 'Hina', 'Omar', 'Sana', 'Zara', 'Imran', 'Kiran', 'Nadia', 'Yasir', 'Asma', 'Faisal'];
  const LAST = ['Sample', 'Tester', 'Example', 'Fiction'];
  for (let run = 0; run < runs; run += 1) {
    let uid = 0; const own = new Map(); // guest › every number his line ever had
    const place = () => ({ hotel: pick(['Sample Towers', 'Sample Towers', 'Pullman Example']), from: pick([10, 10, 11]), room: pick(['Quad', 'Quad', 'Double']) });
    const guest = () => { uid += 1; const g = { uid, name: `${FIRST[uid % 12]} ${LAST[Math.floor(uid / 12)]}`, hcn: rnd() < 0.5 ? `H-${uid}` : '', posted: rnd() < 0.2, ...place() };
      own.set(g.name, new Set([g.hcn])); return g; };
    const line = (g) => (g.posted ? { title: `${g.hotel}, Makkah — ${g.name}`, qty: 1, unitPkr: 1000 + g.uid, postingRowId: `r${g.uid}`,
      details: facts({ 'Guest name': g.name, 'Hotel': g.hotel, 'City': 'Makkah', 'Check-in': iso(g.from), 'Check-out': iso(g.from + 5), 'Room type': g.room, 'Confirmation number': g.hcn }) }
      : hotelLine({ hotel: g.hotel, room: g.room, from: iso(g.from), to: iso(g.from + 5), unit: 1000 + g.uid, guests: [g.name], hcn: g.hcn }));
    let lines = Array.from({ length: 1 + Math.floor(rnd() * 4) }, guest); let status = 'unpaid';
    const inv = () => ({ number: N, kind: 'invoice', status, dept: 'umrah', customerName: 'Sample Agency', items: lines.map(line) });
    let b = bookingOf(inv(), '2026-12-21T06:00:00.000Z'); const billed = new Set(); const marked = new Map();
    const sync = (names) => stays.planInvoiceStays({ booking: b, invoice: inv(), number: N, doc: 'i1',
      mode: status === 'cancelled' ? 'cancelled' : 'live', billed: names });
    const save = () => { let p = sync(null); // as decide() does: bills are read when a stay would end
      if (p.cancelled.length && billed.size) p = sync(billed);
      return p; };
    const put = (p) => { b = { ...b, ...p.header, components: p.components, invoiceStays: p.invoiceStays }; };
    put(save());
    for (let step = 0; step < 8; step += 1) {
      const act = rnd(); const live = b.components.filter((c) => c.status !== 'cancelled' && !(b.invoiceStays[c.id] || {}).gone);
      if (act < 0.3) lines.splice(Math.floor(rnd() * (lines.length + 1)), 0, guest());
      else if (act < 0.55 && lines.length) lines = lines.filter((g) => g !== lines[Math.floor(rnd() * lines.length)]);
      else if (act < 0.65) lines = [...lines].sort(() => rnd() - 0.5);
      else if (act < 0.8 && live.length) { const c = pick(live); marked.set(c.id, c.fields.travellers); b.ops = { ...(b.ops || {}), [c.id]: { status: 'checkedIn' } }; }
      else if (act < 0.85 && live.length) billed.add(pick(live).id);
      else if (act < 0.88) billed.clear();
      else if (act < 0.92) status = status === 'unpaid' ? 'cancelled' : 'unpaid';
      else if (lines.length) { const g = pick(lines); Object.assign(g, place()); if (rnd() < 0.5) { g.hcn = `H-${g.uid}-${step}`; own.get(g.name).add(g.hcn); } }
      if (act < 0.55 && rnd() < 0.3) lines.push(guest()); // two changes in one save
      put(save());
      const why = `seed ${seed} run ${run} step ${step}`;
      assert.equal(save().changed, false, `${why}: the same save again changes nothing`);
      const name = (c) => c.fields.travellers;
      for (const [id, who] of marked) {
        const c = b.components.find((x) => x.id === id);
        assert.deepEqual([name(c), c.status !== 'cancelled'], [who, true], `${why}: ${id} is still ${who}'s`);
      }
      const there = b.components.filter((c) => c.status !== 'cancelled' && !(b.invoiceStays[c.id] || {}).gone);
      assert.deepEqual(there.map(name).sort(), (status === 'cancelled' ? [] : lines).map((g) => g.name).sort(), `${why}: one stay for each line`);
      for (const c of there) {
        const g = lines.find((x) => x.name === name(c));
        assert.ok(g.hcn ? c.supplierRef === g.hcn || (b.invoiceStays[c.id].says || {}).hcn === g.hcn : own.get(g.name).has(c.supplierRef),
          `${why}: ${c.id}, ${g.name}: number "${c.supplierRef}", his line says "${g.hcn}"`);
      }
      for (const c of b.components.filter((x) => x.status !== 'cancelled' && !there.includes(x))) {
        const { gone, kept } = b.invoiceStays[c.id];
        assert.ok(gone && (marked.has(c.id) ? kept === 'desk' : kept === 'bill' && billed.has(c.id)), `${why}: ${c.id} is flagged, and for a reason`);
      }
    }
  }
}
for (const seed of [2, 5]) test(`an agent’s group, whoever is in the house keeps his stay, seed ${seed}`, () => group(seed, 1000));
