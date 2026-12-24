/**
 * What a quotation comes to, said once: the figures of its Summary,
 * worked out from the saved quotation for the page behind Copy link.
 *
 * Up to four figures, each for a bar of its own: the total, the total
 * per person, both again in riyals; and the rate they were turned at,
 * once, for the line under the bars.
 *
 * The customer's paper and the console work out the same figures in
 * lib/features/admin/quotation/document/quotation_summary.dart. One
 * table, tool/rules/fixtures/quotation-summary.json, holds the two
 * together: change them together.
 *
 * Nothing is priced here. The total is the one the server stored; it is
 * shared out and turned into riyals, and a figure that may not be given
 * is left out, never guessed:
 *  - per person, when adults, children and infants pay different prices,
 *    and for one traveller, whose share is the total itself. Where the
 *    rooms of one night differ in size it is an average, and says so;
 *  - riyals, when nothing on the quotation is priced in riyals. The
 *    Simple format turns every line into riyals, so there they stay.
 */

/** 1 SAR in PKR when none was saved: QuotationPricing.defaultRoe. */
const DEFAULT_ROE = 77;

const map = (v) => (v && typeof v === "object" && !Array.isArray(v) ? v : {});
const list = (v) => (Array.isArray(v) ? v.map(map) : []);
const text = (v) => (v === null || v === undefined ? "" : String(v));
const blank = (v) => text(v).trim() === "";
const num = (v) => {
  const n = blank(v) ? 0 : Number(v);
  return Number.isFinite(n) ? n : 0;
};
const int = (v) => Math.trunc(num(v));
const inPkr = (line) => text(line.currency).trim().toUpperCase() === "PKR";

/** The labels a line's basis is saved with (RateBasis in the console). */
const BASES = ["Per Person", "Per Adult", "Per Child", "Per Infant",
  "Per Room", "Per Night", "Per Vehicle", "Per Trip", "Per Group",
  "Per Ticket", "Per Service"];
/** The basis of a line; [fallback] when none, or none we know, is saved. */
const basisOf = (line, fallback) =>
  (BASES.includes(text(line.basis)) ? text(line.basis) : fallback);
const hotelBasis = (h) => basisOf(h, "Per Room");

/** A saved day as a day number; null when there is none. */
function dayOf(v) {
  if (v && typeof v.toDate === "function") {
    return Math.floor(v.toDate().getTime() / 86400000);
  }
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(text(v).trim());
  return m ? Date.UTC(+m[1], +m[2] - 1, +m[3]) / 86400000 : null;
}

/** What a line comes to in its own currency; 0 without a name. */
function hotelTotal(h) {
  if (blank(h.hotel)) return 0;
  const from = dayOf(h.checkIn);
  const to = dayOf(h.checkOut);
  const nights = from === null || to === null ? 0 : Math.max(0, to - from);
  // A blank number of rooms on an old sheet line was priced as one room.
  const rooms = !blank(h.rooms) ? int(h.rooms)
    : ["", "Per Room"].includes(text(h.basis)) ? 1 : 0;
  return (num(h.rateSar) *
      (hotelBasis(h) === "Per Room" ? rooms : int(h.pax)) +
    num(h.extraBedRatePerNightSar) * int(h.extraBeds)) * nights;
}
const visaTotal = (v) => (blank(v.visaType) ? 0 : num(v.rateSar) * int(v.pax));
const lineTotal = (l) => (blank(l.service) ? 0 : num(l.rate) * int(l.qty));

/**
 * What each age group pays, from the lines priced by age (visas by
 * category, services per adult, per child, per infant): the people in it,
 * its largest line; the rupees they pay together; and whether every line
 * that costs something covers all of them.
 */
function ageGroups(visas, services, roe) {
  const groups = [];
  for (const [category, basis] of [["Adult", "Per Adult"],
    ["Child", "Per Child"], ["Infant", "Per Infant"]]) {
    const own = [
      ...visas.filter((v) => (text(v.category) || "Adult") === category &&
        int(v.pax) > 0 && !blank(v.visaType))
        .map((v) => [int(v.pax), visaTotal(v) * roe]),
      ...services.filter((s) => text(s.basis) === basis &&
        int(s.qty) > 0 && !blank(s.service))
        .map((s) => [int(s.qty), lineTotal(s) * (inPkr(s) ? 1 : roe)]),
    ];
    if (!own.length) continue;
    const people = Math.max(...own.map(([n]) => n));
    groups.push({
      people,
      pkr: own.reduce((sum, [, pkr]) => sum + pkr, 0),
      uniform: own.every(([n, pkr]) => pkr <= 0 || n === people),
    });
  }
  return groups;
}

/**
 * True when the age groups do not all pay one price, so that there is no
 * one price per person. Two lines are not two prices: when every head of
 * every group that pays, pays the same to the paisa, and those heads are
 * all the travellers who share, there is one after all.
 */
function pricesDifferByAge(groups, travellers) {
  const paying = groups.filter((g) => g.pkr > 0);
  if (groups.length < 2 || !paying.length) return false;
  const each = (g) => g.pkr / g.people;
  return paying.reduce((n, g) => n + g.people, 0) !== travellers ||
    paying.some((g) => !g.uniform ||
      Math.abs(each(g) - each(paying[0])) >= 0.005);
}

/** True when a priced line covers the infants of the trip. */
function infantsPay(others, hotels, visas, transport, services) {
  const perHead = (l, fallback) =>
    ["Per Person", "Per Ticket"].includes(basisOf(l, fallback));
  return visas.some((v) => visaTotal(v) > 0 && (v.category === "Infant" ||
      (!["", "Adult", "Child"].includes(text(v.category)) &&
        int(v.pax) > others))) ||
    services.some((s) => lineTotal(s) > 0 && (s.basis === "Per Infant" ||
      (perHead(s, "Per Person") && int(s.qty) > others))) ||
    transport.some((t) => lineTotal(t) > 0 && perHead(t, "Per Vehicle") &&
      int(t.qty) > others) ||
    hotels.some((h) => hotelTotal(h) > 0 && hotelBasis(h) === "Per Person" &&
      int(h.pax) > others);
}

/**
 * How many people a room of this type is for: 4 for "Quad", "quad room"
 * and "Quad sea view". A type that does not say how many ("Suite") is a
 * size of its own, by its name; null when none is typed.
 */
const ROOM_SIZES = [["sing", 1], ["doub", 2], ["twin", 2], ["trip", 3],
  ["quad", 4], ["quin", 5]];
function roomSize(h) {
  const type = text(h.roomType).trim().toLowerCase();
  if (!type) return null;
  const known = ROOM_SIZES.find(([word]) => type.startsWith(word));
  return known ? known[1] : type.replace(/\s+rooms?$/, "");
}

/**
 * True when the group sleeps in rooms of different sizes on one and the
 * same night: the share of one person is then an average. A quad in
 * Makkah and then two doubles in Madinah is no such thing: everybody
 * moves, and everybody pays the same.
 */
function roomsDifferInSize(hotels) {
  const priced = hotels.filter((h) => hotelTotal(h) > 0 &&
    roomSize(h) !== null);
  const sameNight = (a, b) => dayOf(a.checkIn) < dayOf(b.checkOut) &&
    dayOf(b.checkIn) < dayOf(a.checkOut);
  return priced.some((a) => priced.some((b) =>
    roomSize(a) !== roomSize(b) && sameNight(a, b)));
}

/** 1250000 -> "1,250,000": whole, a half going up. */
const whole = (n) => n.toFixed(0).replace(/\B(?=(\d{3})+(?!\d))/g, ",");

/**
 * {bars, rate} of a saved quotation: `bars` are [label, amount] pairs in
 * the order they stand; `rate` is "1 SAR = PKR 76", or "" when no figure
 * is in riyals.
 */
function quotationSummary(doc) {
  const d = map(doc);
  const q = map(d.quotation);
  const pricing = map(q.pricing);
  const trip = map(q.trip);
  const lines = map(q.lines);
  const hotels = list(lines.hotels);
  const visas = list(lines.visas);
  const transport = list(lines.transport);
  const services = list(lines.services);

  const total = Math.round(num(d.netTotalPkr) || num(pricing.netTotalPkr));
  const bars = [["Total amount", `PKR ${whole(total)}`]];
  if (total <= 0 || !Object.keys(lines).length) return { bars, rate: "" };

  const others = int(trip.adults) + int(trip.children);
  const infants = int(trip.infants);
  const counted = infants > 0 &&
    infantsPay(others, hotels, visas, transport, services);
  const travellers = others + (counted ? infants : 0);

  const roe = blank(pricing.roe) ? DEFAULT_ROE : num(pricing.roe);
  const each = travellers > 1 &&
    !pricesDifferByAge(ageGroups(visas, services, roe), travellers);
  const riyals = roe > 0 && (d.theme === "simple" ||
    hotels.some((h) => !inPkr(h) && hotelTotal(h) > 0) ||
    visas.some((v) => visaTotal(v) > 0) ||
    [...transport, ...services].some((l) => !inPkr(l) && lineTotal(l) > 0));

  const average = each && roomsDifferInSize(hotels);
  if (each) {
    bars.push([`${average ? "Average" : "Total"} per person (${
      travellers} travellers${
      infants > 0 && !counted ? ", infants not counted" : ""})`,
    `PKR ${whole(total / travellers)}`]);
  }
  if (riyals) bars.push(["Total in SAR", `SAR ${whole(total / roe)}`]);
  if (riyals && each) {
    bars.push([average ? "Average per person in SAR" : "Per person in SAR",
      `SAR ${whole(total / travellers / roe)}`]);
  }
  return {
    bars,
    rate: riyals
      ? `1 SAR = PKR ${roe.toFixed(4).replace(/\.?0+$/, "")}` : "",
  };
}

module.exports = { quotationSummary };
