// Nine hundred made-up invoices of transfers, hotels and visas, eight
// random steps each: a day, a way, a vehicle or the people changed, lines
// added, taken off, put in another order and stripped of their facts, a
// driver put on a transfer by the board or in the booking form, the invoice
// cancelled and put back. What must hold after every step stands below: it
// is the promise of the board, that a sold transfer is on it once.
//
// Then the same on a booking the staff made and billed in the words of the
// booking: no transfer is added, ended or changed.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { hotelLine, visaLine, tripLine, driving, ride, standing } from './hotel-world.mjs';

const require = createRequire(import.meta.url);
const { planInvoice, workedOn, rollUpDates } = require('../../functions/invoice-stays.js');
const { transfersOfInvoice, sameWay } = require('../../functions/invoice-transfers.js');
const { bookingOf } = require('../../functions/invoice-booking.js');

const N = 'MF-INV-261221-0001';
const iso = (n) => new Date(Date.UTC(2027, 0, 1 + n)).toISOString().slice(0, 10);
const dice = (seed) => { let s = seed;
  return () => { s = (s * 1103515245 + 12345) % 2147483648; return s / 2147483648; }; };
const bare = ({ title, qty, unitPkr, postingRowId }) => ({ title, qty, unitPkr, ...(postingRowId ? { postingRowId } : {}) });

const WAYS = ['Jeddah Airport › Makkah hotel', 'Makkah › Madinah', 'Madinah › Madinah Airport', 'Makkah › Jeddah Airport',
  'Makkah ziyarat', 'Madinah › Makkah'];

function play(seed, runs) {
  const rnd = dice(seed); const pick = (a) => a[Math.floor(rnd() * a.length)];
  for (let run = 0; run < runs; run += 1) {
    let uid = 0;
    const trip = () => { uid += 1;
      return { uid, kind: 'trip', way: pick(WAYS), day: rnd() < 0.2 ? '' : iso(Math.floor(rnd() * 25)), car: pick(['HiAce', 'GMC', 'Coaster']),
        cars: rnd() < 0.2 ? 2 : 1, people: rnd() < 0.2 ? 0 : 1 + Math.floor(rnd() * 14), names: rnd() < 0.3 ? [pick(['Adeel Sample', 'Sana Sample', 'Omar Sample'])] : [],
        posted: rnd() < 0.2, time: pick(['', '14:30', '02:15']), lost: false }; };
    const other = () => { uid += 1; return { uid, kind: pick(['hotel', 'visa']), from: Math.floor(rnd() * 20) }; };
    const item = (x) => {
      if (x.kind === 'visa') return visaLine(100 + x.uid);
      if (x.kind === 'hotel') return hotelLine({ from: iso(x.from), to: iso(x.from + 5), unit: 1000 + x.uid });
      if (x.posted) {
        const [a, b = 'hotel'] = x.way.split(' › ');
        const line = { title: `${x.car} ${a} to ${b}${x.names.length ? ` — ${x.names[0]}` : ''}`, qty: 1, unitPkr: 1000 + x.uid, postingRowId: `r${x.uid}`,
          details: [['Passenger name', x.names[0]], ['Pickup', a], ['Drop-off', b], ['Vehicle or service', x.car], ['Date', x.day], ['Time', x.time],
            ['Passengers', x.people || '']].filter(([, v]) => v).map(([l, v]) => ({ l, v: String(v) })) };
        return line;
      }
      const line = tripLine({ route: x.way, vehicle: x.car, day: x.day, vehicles: x.cars, persons: x.people, names: x.names, unit: 1000 + x.uid });
      return x.lost ? bare(line) : line;
    };
    let lines = Array.from({ length: 1 + Math.floor(rnd() * 5) }, () => (rnd() < 0.7 ? trip() : other())); let status = 'unpaid';
    const inv = () => ({ number: N, kind: 'invoice', status, dept: 'umrah', customerName: 'Sample Agency', items: lines.map(item) });
    const plan = (b) => planInvoice({ booking: b, invoice: inv(), number: N, doc: 'i1', mode: status === 'cancelled' ? 'cancelled' : 'live' });
    const put = (b, p) => ({ ...b, ...p.header, components: p.components, invoiceStays: p.invoiceStays, invoiceTransfers: p.invoiceTransfers });
    let b = bookingOf(inv(), '2026-12-21T06:00:00.000Z'); b = put(b, plan(b));
    const driven = new Map(); // service › the driver, his day and his way
    for (let step = 0; step < 8; step += 1) {
      const act = rnd(); const mine = lines.filter((x) => x.kind === 'trip'); const live = driving(b);
      if (act < 0.3 && mine.length) { const x = pick(mine); Object.assign(x, { lost: false }, pick([{ day: iso(Math.floor(rnd() * 25)) }, { way: pick(WAYS) },
        { car: 'Bus' }, { people: 20 + Math.floor(rnd() * 5) }, { cars: 3 }, { names: ['Zara Sample'] }])); }
      else if (act < 0.45) lines.splice(Math.floor(rnd() * (lines.length + 1)), 0, rnd() < 0.7 ? trip() : other());
      else if (act < 0.6 && lines.length > 1) { const out = pick(lines); lines = lines.filter((x) => x !== out); }
      else if (act < 0.7) lines = [...lines].sort(() => rnd() - 0.5);
      else if (act < 0.78 && mine.length) pick(mine).lost = true;
      else if (act < 0.93 && live.length) {
        const c = pick(live); const name = `Driver ${run}-${step}`;
        c.fields = { ...c.fields, driverName: name, driverContact: '+966 50 0000000' };
        if (rnd() < 0.6) b.ops = { ...(b.ops || {}), [c.id]: { day: c.fields.serviceDate || '', status: 'onTheWay' } };
        driven.set(c.id, [name, c.fields.serviceDate, { ...c.fields }]);
      } else status = status === 'unpaid' ? 'cancelled' : 'unpaid';

      const was = JSON.parse(JSON.stringify(b));
      const p = plan(b); b = put(b, p);
      const why = `seed ${seed} run ${run} step ${step}`;
      assert.equal(plan(b).changed, false, `${why}: the same save again changes nothing`);
      const ids = b.components.map((c) => c.id);
      assert.equal(new Set(ids).size, ids.length, `${why}: no id twice`);
      assert.deepEqual(Object.keys(b.invoiceStays).filter((id) => b.invoiceTransfers[id]), [], `${why}: one trade for each service`);
      for (const old of was.components) assert.ok(b.components.some((c) => c.id === old.id), `${why}: nothing is deleted`);
      for (const [id, [name, day, way]] of driven) {
        const c = b.components.find((x) => x.id === id);
        // A day nobody had entered may come with the invoice; one that stood does not move.
        assert.deepEqual([c.fields.driverName, day && c.fields.serviceDate, c.status !== 'cancelled'], [name, day, true],
          `${why}: ${id} is still driven by ${name} on his day`);
        assert.ok(sameWay(c.fields, way), `${why}: ${id} still goes ${ride(c).way}, his way was ${ride({ fields: way }).way}`);
        driven.set(id, [name, c.fields.serviceDate, way]);
      }
      const link = (id) => b.invoiceTransfers[id] || {};
      const there = driving(b).filter((c) => !link(c.id).gone && !link(c.id).twin);
      const want = status === 'cancelled' ? [] : transfersOfInvoice(inv());
      assert.equal(there.length, want.length, `${why}: one transfer for each line that sells one`);
      for (const x of want) {
        const c = there.find((o) => link(o.id).from === x.from && link(o.id).at === x.at);
        assert.ok(c, `${why}: the transfer of line ${x.at + 1}`);
        const r = ride(c); const says = link(c.id).says || {};
        for (const [k, v] of [['day', r.day], ['time', r.time], ['vehicle', r.car], ['pax', r.people]]) {
          if (x.s[k] && v !== x.s[k]) assert.equal(says[k], x.s[k], `${why}: ${k} differs from the invoice and nothing says so`);
        }
        if (!says.route && !says.pickupPoint && !says.dropPoint) assert.ok(sameWay(x.s, c.fields), `${why}: goes ${r.way}, sold as ${x.s.route}`);
        assert.equal(c.pax, Number(r.people) || 0, `${why}: vehicles are no passengers`);
      }
      const hotels = lines.filter((x) => x.kind === 'hotel').length;
      assert.equal(standing(b).filter((c) => !(b.invoiceStays[c.id] || {}).gone).length, status === 'cancelled' ? 0 : hotels, `${why}: the hotels as well`);
      for (const c of driving(b)) if (link(c.id).gone) assert.ok(workedOn(b, c, link(c.id)), `${why}: kept for a reason`);
      const last = driving(b).map((c) => ride(c).day).sort().pop();
      if (last) assert.ok(rollUpDates(b, 0).travelEndAt >= new Date(`${last}T00:00:00+05:00`).toISOString(), `${why}: the board can ask for it`);
    }
  }
}
for (const seed of [1, 7, 11]) test(`random invoices of transfers, seed ${seed}`, () => play(seed, 300));

test('bookings the staff made, billed again and again in their own words: no transfer is added, ended or changed', () => {
  const rnd = dice(5); const pick = (a) => a[Math.floor(rnd() * a.length)];
  for (let run = 0; run < 500; run += 1) {
    const used = new Set();
    const xs = Array.from({ length: 1 + Math.floor(rnd() * 4) }, (_, i) => ({ id: `c${i + 1}`, way: pick(WAYS), day: iso(Math.floor(rnd() * 25)),
      time: pick(['', '14:30']), car: pick(['HiAce', 'GMC']), ref: rnd() < 0.3 ? `TR-${i}` : '', people: 1 + Math.floor(rnd() * 9) }))
      // Two transfers of the same way on the same day are not told apart by their words.
      .filter((x) => !used.has(x.way + x.day) && used.add(x.way + x.day));
    let b = { number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: xs.map((x) => ({ id: x.id, kind: 'transport', status: 'confirmed',
      supplierRef: x.ref, pax: 0, deadlines: [], startAt: new Date(`${x.day}T${x.time || '00:00'}:00+05:00`).toISOString(),
      fields: { route: x.way, vehicle: x.car, pax: String(x.people), serviceDate: x.day, ...(x.time ? { pickupTime: x.time } : {}) } })) };
    const first = JSON.stringify(b.components);
    const raised = (x, lost) => {
      const on = tripLine({ day: x.day }).details.find((d) => d.l === 'Service date').v;
      const line = { title: `Transport · ${x.car}, ${x.way} · ${on} to ${on}`, qty: 1, unitPkr: 1000,
        details: [['Vehicle', x.car], ['Route', x.way], ['Pick-up', on], ['Travellers', String(x.people)], ['Operator reference', x.ref]]
          .filter(([, v]) => v).map(([l, v]) => ({ l, v })) };
      return lost ? bare(line) : line;
    };
    for (let step = 0; step < 4; step += 1) {
      const items = [...xs.map((x) => raised(x, step > 0 && rnd() < 0.3)), visaLine()];
      if (step === 2) items.reverse();
      const p = planInvoice({ booking: b, invoice: { number: N, kind: 'invoice', items }, number: N, doc: 'i1' });
      assert.equal(JSON.stringify(p.components), first, `run ${run} step ${step}: ${items.map((i) => i.title).join(' | ')}`);
      assert.deepEqual(p.events.filter((e) => step || e.what !== 'linked'), [], `run ${run} step ${step}`);
      b = { ...b, components: p.components, invoiceStays: p.invoiceStays, invoiceTransfers: p.invoiceTransfers };
    }
  }
});
