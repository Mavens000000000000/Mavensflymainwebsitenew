/**
 * The hotel stays of an invoice, kept on its booking (Hotel check-ins).
 *
 * A stay IS a hotel service of a booking: kind "hotel" with a check-in.
 * The board reads nothing else. This module reads the stays out of an
 * invoice (its hotel lines and the hotel rows of the Umrah travel box),
 * finds the booking the sale is on, and brings the two together: once,
 * with the same service id for ever.
 *
 * It writes booking documents and their timeline, nothing else. It never
 * writes `ops` (the desk's marks), a stage, an invoice or the ledger, and
 * it never deletes: a stay that is over has the status "cancelled".
 *
 * In this order: days, reading an invoice, a stay on a booking, the plan,
 * the dates of the booking, the words of the history, the writer.
 */
"use strict";

const HOUR = 3600000;
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug",
  "Sep", "Oct", "Nov", "Dec"];
/** Services an invoice made. Any other id is a service the staff made. */
const OWNED = /^(inv|trvH)\d+$/;
/** How many guests: one fact, told by age or as a bare count. */
const PEOPLE = ["adults", "children", "infants", "pax"];
const FIELDS = ["hotelName", "city", "country", "roomType", "mealPlan",
  "checkIn", "checkOut", "rooms", ...PEOPLE, "hcn", "travellers"];
/** What was booked with the hotel: never changed under a stay in work. */
const BOOKED = new Set(["hotelName", "city", "roomType", "mealPlan",
  "checkIn", "checkOut", "rooms"]);

const text = (v, n = 200) => String(v == null ? "" : v).trim().slice(0, n);
const money = (v) => Math.round((Number(v) || 0) * 100) / 100;
const isMap = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const maps = (v) => (Array.isArray(v) ? v.filter(isMap) : []);
const copy = (v) => JSON.parse(JSON.stringify(v));
/**
 * Whether two values are equal whatever the order of their keys: Firestore
 * gives a map back in an order of its own, so two equal maps may read
 * differently, and every save would look like a change.
 */
const stable = (v) => JSON.stringify(v, (_, x) => (isMap(x)
  ? Object.fromEntries(Object.keys(x).sort().map((k) => [k, x[k]])) : x));
const same = (a, b) => stable(a) === stable(b);

// ── Days ───────────────────────────────────────────────────────────────

/** "10 Jan 2027" or "2027-01-10" as "2027-01-10"; "" for anything else. */
function dayOf(v) {
  const s = text(v, 40);
  let m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  let y; let month; let d;
  if (m) [y, month, d] = [Number(m[1]), Number(m[2]) - 1, Number(m[3])];
  else {
    m = /^(\d{1,2}) ([A-Za-z]{3})[a-z]* (\d{4})$/.exec(s);
    if (!m) return "";
    const name = m[2].toLowerCase();
    [y, month, d] = [Number(m[3]),
      MONTHS.findIndex((x) => x.toLowerCase() === name), Number(m[1])];
  }
  const t = new Date(Date.UTC(y, month, d));
  // 30 February and an unknown month are no days.
  return t.getUTCMonth() === month && t.getUTCDate() === d
    ? t.toISOString().slice(0, 10) : "";
}

/** A day as Lahore's midnight, the way the booking form stores one. */
const isoOfDay = (day) => new Date(`${day}T00:00:00+05:00`).toISOString();

const time = (v) => {
  const t = Date.parse(String(v || ""));
  return Number.isFinite(t) ? t : null;
};

/** The Pakistan day of a stored moment. */
const pkDay = (v) => {
  const t = time(v);
  return t === null ? "" : new Date(t + 5 * HOUR).toISOString().slice(0, 10);
};

/** The same day or one day either side: old papers print a day early. */
const near = (a, b) => !!a && !!b &&
  Math.abs(Date.parse(a) - Date.parse(b)) <= 24 * HOUR;

// ── Reading a stay out of an invoice ───────────────────────────────────

/** Every label a writer of invoice lines uses for a fact of a stay. */
const LABELS = {
  "hotel": "hotelName", "city": "city", "country": "country",
  "room type": "roomType", "room category": "roomType",
  "meal plan": "mealPlan", "check-in": "checkIn", "check-out": "checkOut",
  "rooms": "rooms", "guests": "guests", "adults": "adults",
  "children": "children", "infants": "infants",
  "hotel confirmation no. (hcn)": "hcn", "hotel confirmation number": "hcn",
  "confirmation number": "hcn", "booking reference": "hcn",
};
/** The four meal plans of the booking form; other words are kept. */
const MEALS = { "ro": "Room only", "room only": "Room only",
  "bb": "Breakfast", "breakfast": "Breakfast", "hb": "Half board",
  "half board": "Half board", "fb": "Full board", "full board": "Full board" };
/** "10 Jan 2027 › 15 Jan 2027", "… to …", "… - …", and an older arrow. */
const RANGE = /(\d{1,2} [A-Z][a-z]{2} \d{4})\s*(?:›|\u2192|to|-)\s*(\d{1,2} [A-Z][a-z]{2} \d{4})/;
/** " · 1 child (per child)": a price by age, one line for each group. */
const BY_AGE = / · (\d+) (adult|child|infant)(?:s|ren)? \(per [a-z]+\)$/;
const AGES = { adult: "adults", child: "children", infant: "infants" };
/** "2 rooms × 5 nights", "5 persons (per person)": counts and nothing else. */
const COUNTS = /^\d{1,3} [a-z]+( × \d{1,3} [a-z]+)*( \([^)]*\))?$/;

const titleOf = (item) => text((item || {}).title, 400);
/**
 * A title for finding its service again. Since the rooms (22 December) a
 * quotation's says the other count too, "x 2 rooms (5 pax) @ SAR 400": the
 * same line as "x 2 rooms @ SAR 400", which older bookings hold.
 */
const wordsOf = (title) => text(title)
  .replace(/( x \d+ (?:rooms|pax)) \(\d+ (?:pax|rooms)\)(?= @ )/, "$1").trim();
const isTransfer = (title) => /^hotel\s+(transfer|to)\b/i.test(title);
/** "Visa · …", "Air ticket …": it names another service, and no hotel. */
const isOther = (title) => !/\bhotels?\b/i.test(title) &&
  /^(air tickets?|flights?|tickets?|(umrah |hajj )?visas?|transport)\b/i.test(title);
/** "Hotel · …", "Hotel: …" or "Hotel — …", and not "Hotel Makkah …". */
const isHotelHead = (title) =>
  title.split(/[·:—]/)[0].trim().toLowerCase() === "hotel";

/** A whole number above zero as text, "" for anything else. */
const count = (v) => {
  const m = /^\d{1,3}$/.exec(text(v));
  return m && Number(m[0]) > 0 ? String(Number(m[0])) : "";
};

/** "2" and "2 rooms" are 2; other words ("2 + 1") are kept as typed. */
const roomsOf = (v) => {
  const m = /^(\d{1,3})( rooms?)?$/i.exec(text(v, 20));
  return m ? count(m[1]) : text(v, 20);
};

/**
 * A guest's name only. What follows " · ", a passport number, anything that
 * looks like one, and a gender are cut before the name reaches a booking.
 */
const nameOnly = (v) => text(v, 120).split(" · ")[0]
  .replace(/\bpassport\b.*$/i, "").replace(/\b(?=\w*\d)\w{6,}\b/g, "")
  .split(",").map((p) => p.replace(/^[\s;:-]+|[\s;:-]+$/g, ""))
  .filter((p) => p && !/^(m|f|male|female)$/i.test(p)).join(", ");
const namesOf = (v) => [...new Set(text(v, 4000).split("\n").map(nameOnly)
  .filter(Boolean))].join("\n").slice(0, 2000);

/** The facts of a line: {s, names, person}. */
function factsOf(details) {
  const s = {}; const names = []; let person = false;
  for (const d of details) {
    const l = text(d.l, 60).toLowerCase(); const v = text(d.v, 400);
    if (l === "traveller" || l === "passport no.") person = true;
    if (l === "guest name" || /^traveller( \d+)?$/.test(l)) names.push(v);
    else if (l === "names") names.push(...v.split(","));
    else if (LABELS[l] && v && !s[LABELS[l]]) s[LABELS[l]] = v;
  }
  return { s, person, names: namesOf(names.join("\n")) };
}

/**
 * Whether a line bills one person ("Hotel · ADEEL SAMPLE · Passport …"),
 * which is no stay. An imported hotel row picked into an invoice names its
 * guest the same way, and is one: it says which hotel and from which day.
 */
const isPerson = (title, f) => (f.person && !(f.s.hotelName && f.s.checkIn)) ||
  (/ · Passport /i.test(title) && !f.s.hotelName && !f.s.checkIn);

/**
 * A price by age that continues the line before it: with the same words, or
 * with the same hotel when somebody typed that line anew (it has no facts).
 */
const continues = (title, details, prev) => {
  const [, , age] = BY_AGE.exec(title) || [];
  if (details.length || !prev || !age) return false;
  // The adults come first in every room: a second line of them is another room.
  if (age === "adult" && Number(prev.adults) > 0) return false;
  return prev.stem === title.replace(BY_AGE, "") || (!!prev.lost &&
    age !== "adult" && sameHotel(prev.hotelName, factsOfTitle(title).hotelName));
};

/**
 * What only the title says, when a retyped line lost its facts. The console
 * writes two shapes. The invoice form counts the adults, before the dates:
 *
 *   Hotel · Name, City · Room · Meal · 4 guests · D › D · 5 nights × 2 rooms
 *     [· (per person sharing) | (per person for the stay) | (total for the stay)]
 *
 * A line raised from a booking counts everybody, behind them. Before the
 * rooms (22 December) it ended with its dates or with "5 travellers":
 *
 *   Hotel · Name, City, Room · D to D [· 2 rooms × 5 nights] [· 5 guests]
 *     [· 2 rooms · 5 persons × 5 nights (per person per night)]
 *     [· 4 adults (per adult)]
 *
 * `counts`: whom the number of guests counts, when that is not everybody:
 * "adults", or "ages". A price by age says one group on each line and begins
 * with the adults: the children's line alone does not tell who stays.
 */
function factsOfTitle(title) {
  const s = {}; const parts = title.split(" · ").slice(1);
  const at = parts.findIndex((p) => RANGE.test(p));
  if (at !== 0) {
    // Which comma is a name's own, only a stay that is known already tells
    // (planInvoiceStays, [named]). The form writes the room apart, so there
    // the last comma stands before the city.
    s.named = parts[0] || ""; s.roomToo = !/›|\u2192/.test(parts[at] || "");
    const names = s.named.split(", ");
    if (s.roomToo) [s.hotelName, s.city, s.roomType] = names;
    else {
      s.city = names.length > 1 ? names.pop() : "";
      s.hotelName = names.join(", ");
    }
  }
  for (const p of parts.slice(1, Math.max(at, 1))) {
    if (/^\d+ guests?$/.test(p)) { s.guests = p.replace(/\D/g, ""); s.counts = "adults"; }
    else if (MEALS[p.toLowerCase()]) s.mealPlan = p;
    else if (!s.roomType) s.roomType = p;
  }
  // Behind the dates the last count is the newest: the desk may have priced
  // an invoice's stay anew on its booking.
  for (const p of at < 0 ? [] : parts.slice(at + 1).filter((x) => COUNTS.test(x))) {
    const [, rooms] = /(\d+) rooms?\b/.exec(p) || [];
    const [, heads] = /(\d+) (?:guest|traveller|person)s?\b/.exec(p) || [];
    if (rooms) s.rooms = rooms;
    if (heads) { s.guests = heads; s.counts = ""; }
  }
  const [, n, age] = BY_AGE.exec(title) || [];
  if (age === "adult") { s.adults = n; s.counts = "ages"; delete s.guests; }
  if (!s.rooms) [, s.rooms] = /\d+ nights? × (\d+) rooms?/.exec(title) || [];
  return s;
}

/**
 * The stay an invoice line tells of, or null when it tells of none.
 *
 * `bare`: a hotel, but no facts and no dates. `weak`: a line that says
 * nothing about a hotel or another service and has no facts; it only holds
 * its place. `lost`: its facts are gone, only its title speaks; `counts`:
 * whom its number of guests counts; `named`: the words that say the hotel and
 * the city, `roomToo` when the room is among them (factsOfTitle).
 * [prev] is the stay of the line before it (a price by age continues it).
 */
function stayOfItem(item, prev) {
  const title = titleOf(item); const details = maps((item || {}).details);
  const facts = factsOf(details);
  if (isPerson(title, facts)) return null;
  let { s } = facts; let lost = false;
  const range = RANGE.exec(title);
  if (!s.hotelName && !s.checkIn) {
    if (isTransfer(title) || continues(title, details, prev)) return null;
    if (!/^hotel\b/i.test(title)) {
      return details.length || isOther(title) ? null
        : { bare: true, weak: true, title };
    }
    if (!range || !isHotelHead(title)) return { bare: true, title };
    // Only the title speaks here: "Guests" beside it may be the quantity.
    s = { country: s.country, hcn: s.hcn, ...factsOfTitle(title) }; lost = true;
  }
  if (!s.checkIn && range) {
    s = { ...s, checkIn: range[1], checkOut: s.checkOut || range[2] };
  }
  const meal = text(s.mealPlan, 60);
  const out = { title, stem: title.replace(BY_AGE, ""),
    hotelName: text(s.hotelName, 120), city: text(s.city, 60),
    country: text(s.country, 60), roomType: text(s.roomType, 60),
    mealPlan: MEALS[meal.toLowerCase()] || meal,
    checkIn: dayOf(s.checkIn), checkOut: dayOf(s.checkOut),
    rooms: roomsOf(s.rooms), adults: count(s.adults),
    children: count(s.children), infants: count(s.infants), pax: "",
    hcn: text(s.hcn, 60), travellers: facts.names, lost, counts: s.counts || "",
    named: s.named || "", roomToo: !!s.roomToo };
  // A check-out before the check-in is a typing slip: the board would hide
  // the whole stay.
  if (out.checkIn && out.checkOut < out.checkIn) out.checkOut = "";
  const by = (re) => { const m = re.exec(s.guests || ""); return m ? String(Number(m[1])) : ""; };
  if (/adult|child|infant/.test(s.guests || "")) {
    out.adults = by(/(\d+) adult/); out.children = by(/(\d+) child/);
    out.infants = by(/(\d+) infant/);
  } else out.pax = count(s.guests);
  // Who is counted by age is counted whole: a group not named is none.
  if (out.adults || out.children || out.infants) {
    for (const k of ["adults", "children", "infants"]) out[k] = out[k] || "0";
  }
  return out;
}

/**
 * The kind of the service a line becomes. [byTitle] is the answer of
 * kindOfItem (invoice-booking.js), which calls everything a hotel that a
 * hotels invoice does not name: billed people, prices by age, transfers.
 */
function kindOfLine(item, prev, byTitle) {
  const s = stayOfItem(item, prev);
  if (s && !s.weak) return "hotel";
  if (byTitle !== "hotel") return byTitle;
  const title = titleOf(item); const details = maps((item || {}).details);
  if (isTransfer(title)) return "transport";
  return isPerson(title, factsOf(details)) || continues(title, details, prev)
    ? "other" : "hotel";
}

/** A hotel's name for comparing: without "hotel", "the", "al" and the city. */
const plain = (v) => text(v).toLowerCase()
  .replace(/[^a-z0-9\u0600-\u06ff]+/g, " ")
  .replace(/\b(hotel|the|al|makkah|madinah)\b/g, " ")
  .replace(/\s+/g, " ").trim();
const sameWords = (a, b) => text(a) !== "" &&
  text(a).toLowerCase() === text(b).toLowerCase();
const sameHotel = (a, b) => sameWords(a, b) ||
  (plain(a) !== "" && plain(a) === plain(b));
/**
 * Whether two names are surely two hotels: "Swissotel" and "Swissotel Al
 * Maqam" may be one, "Swissotel" and "Pullman" are not.
 */
const otherHotel = (a, b) => {
  if (!text(a) || !text(b) || sameHotel(a, b)) return false;
  const [p, q] = [plain(a).split(" "), plain(b).split(" ")];
  return !p[0] || !q[0] ||
    !(p.every((w) => q.includes(w)) || q.every((w) => p.includes(w)));
};

/** The hotel rows of the Umrah travel box, read as lines are. */
const boxStays = (inv) => maps(((inv || {}).travel || {}).hotels)
  .map((h, i) => {
    const s = stayOfItem({ title: "Hotel", details: [["Hotel", h.hotel],
      ["City", h.city], ["Room type", h.roomType], ["Meal plan", h.mealPlan],
      ["Check-in", h.checkIn], ["Check-out", h.checkOut], ["Rooms", h.rooms],
      ["Hotel confirmation number", h.confirmNo],
    ].map(([l, v]) => ({ l, v: v || "" })) });
    return s && !s.bare ? { from: "box", at: i, row: "", sell: 0, s } : null;
  }).filter(Boolean);

/**
 * Every stay of an invoice: [{from, at, row, sell, s}], its lines first,
 * then what only the travel box holds.
 *
 * A line and a box row that tell of one stay are one stay: the line's words
 * win, the row fills what the line leaves out. They are one when they carry
 * the same confirmation number, or the same hotel within a day.
 */
function staysOfInvoice(inv) {
  const out = []; let prev = null;
  (Array.isArray((inv || {}).items) ? inv.items : []).forEach((it, i) => {
    const s = stayOfItem(it, prev);
    if (!s) {
      // The children of a price by age whose first line lost its facts: its
      // title names only the adults.
      const [, n, age] = prev && prev.counts === "ages" &&
        continues(titleOf(it), maps((it || {}).details), prev) ? BY_AGE.exec(titleOf(it)) : [];
      if (n) prev[AGES[age]] = count(Number(prev[AGES[age]]) + Number(n));
      return;
    }
    if (!s.bare) prev = s;
    const line = it || {};
    out.push({ from: "line", at: i, s,
      row: text(line.postingRowId || line.rowId, 60).replace(/^row:/, ""),
      sell: money((Number(line.unitPkr) || 0) * Math.max(1, Number(line.qty) || 1)) });
  });
  const lines = out.filter((x) => !x.s.bare); const told = new Map();
  const fill = (x, r) => {
    for (const k of FIELDS) if (!x.s[k]) x.s[k] = r.s[k];
    told.set(x, r);
  };
  const spare = [];
  for (const r of boxStays(inv)) {
    const hotel = (x) => sameHotel(x.s.hotelName, r.s.hotelName);
    const exact = lines.filter((x) => (x.s.hcn && x.s.hcn === r.s.hcn) ||
      (hotel(x) && x.s.checkIn === r.s.checkIn));
    const fits = exact.length ? exact
      : lines.filter((x) => hotel(x) && near(x.s.checkIn, r.s.checkIn));
    const room = (x) => sameWords(x.s.roomType, r.s.roomType);
    const free = fits.filter((x) => !told.has(x));
    // Between two lines that fit, only the room type may decide.
    const mine = free.filter(room).length === 1 ? free.find(room)
      : fits.length === 1 ? free[0] : null;
    if (mine) fill(mine, r);
    // A second row of the same hotel and day with another room is a stay.
    else if (!free.length && r.s.roomType && !fits.some(room)) spare.push(r);
    else if (!fits.length) spare.push(r);
  }
  // One line and one row left over on exactly the same days: one stay, with
  // the hotel's name typed in two ways.
  const alone = lines.filter((x) => !told.has(x));
  if (spare.length === 1 && alone.length === 1 && spare[0].s.checkIn &&
      spare[0].s.checkIn === alone[0].s.checkIn &&
      spare[0].s.checkOut === alone[0].s.checkOut) {
    fill(alone[0], spare.pop());
  }
  return [...out, ...spare];
}

// ── The stay on the booking ────────────────────────────────────────────

/** One fact of a stay as text: a day as "2027-01-10", "" when not set. */
const readStay = (c, k) => {
  if (k === "checkIn") return pkDay(c.startAt);
  if (k === "checkOut") return pkDay(c.endAt);
  if (k === "hcn") return text(c.supplierRef);
  if (k === "pax") return Number(c.pax) > 0 ? String(c.pax) : "";
  // The desk may have typed a passport beside a name: only names compare.
  if (k === "travellers") return namesOf((c.fields || {}).travellers);
  return text((c.fields || {})[k], 2000);
};

const putStay = (c, k, v) => {
  if (k === "checkIn") c.startAt = isoOfDay(v);
  else if (k === "checkOut") c.endAt = isoOfDay(v);
  else if (k === "hcn") c.supplierRef = v;
  else if (k === "pax") c.pax = Number(v) || 0;
  else if (k === "travellers") {
    // Whoever stays keeps what the desk typed beside the name.
    const typed = text((c.fields || {}).travellers, 4000).split("\n");
    c.fields = { ...(c.fields || {}), travellers: v.split("\n")
      .map((n) => typed.find((l) => nameOnly(l) === n) || n).join("\n") };
  } else c.fields = { ...(c.fields || {}), [k]: v };
};

/** What the invoice says about a service, empty words left out. */
const said = (s, fields) => Object.fromEntries(fields.filter((k) => s[k])
  .map((k) => [k, s[k]]));

/**
 * The last word the invoice said on each fact: what it says now, and what
 * it said before where it is silent now. The booking keeps such a fact, so
 * it must still be known whose word it was. The guests are one fact, and so
 * is the way of a transfer: a new way leaves nothing of the old one.
 */
const lastSaid = (before, s, T) => {
  const now = said(s, T.fields); const counted = PEOPLE.some((k) => now[k]);
  const left = newWay(T, now, before);
  return { ...Object.fromEntries(Object.entries(before)
    .filter(([k]) => !(counted && PEOPLE.includes(k)) && !(left && T.way.includes(k)))), ...now };
};
/** Whether [now] tells of another way than [before], for a trade that has one. */
const newWay = (T, now, before) => !!T.way && T.way.some((k) => now[k]) && !T.same(now, before);

/** The number of guests as one value: "4/1/0/0", or "0/0/0/5" for a count. */
const people = (get) => {
  const n = PEOPLE.map((k) => Number(get(k)) || 0);
  if (n[0] || n[1] || n[2]) n[3] = 0;
  return n.join("/");
};
const NOBODY = "0/0/0/0";
/** Whether both count the same number of guests, by age or together. */
const asMany = (a, b) => {
  const heads = (s) => people((k) => s[k]).split("/").reduce((n, v) => n + Number(v), 0);
  return heads(a) > 0 && heads(a) === heads(b);
};

/**
 * Whether the guests a line counts are the ones already known by age. "5"
 * after "4 adults, 1 child" says nothing new, and a title gives only their
 * number, or the groups that still have a price: no words take a child off
 * a stay whose number is the same.
 */
const sameNumber = (s, get) => {
  const known = PEOPLE.map((k) => Number(get(k)) || 0); const [a, c, i] = known;
  if (s.counts === "ages") {
    return Number(s.adults) === a && ["children", "infants"].every((k, at) =>
      !Number(s[k]) || Number(s[k]) === known[at + 1]);
  }
  return a + c + i > 0 && Number(s.pax) === (s.counts === "adults" ? a : a + c + i);
};

/**
 * Whether somebody has worked on a service: "desk", "bill" or "". A machine
 * never cancels or moves such a one.
 */
function workedOn(b, c, link, billed) {
  const has = (m) => isMap(m) && isMap(m[c.id]) && Object.keys(m[c.id]).length > 0;
  const supplier = text(c.supplierName);
  if (has(b.ops) || has(b.vouchers) || maps(c.deadlines).length ||
      !["", "draft", "requested"].includes(text(c.status)) ||
      text(c.supplierId) || (supplier && supplier !== (link || {}).supplier) ||
      // A driver typed on the booking is ordered as much as one the board named.
      text((c.fields || {}).driverName) || text((c.fields || {}).driverContact) ||
      maps(b.tasks).some((t) => t.componentId === c.id &&
        ["done", "waived"].includes(t.state))) return "desk";
  return billed && billed.has(c.id) ? "bill" : "";
}

/**
 * How alike two lists of guests are: the same people, somebody in common,
 * or strangers; 0 when one of them names nobody. "Adeel" and "Adeel Khan"
 * are one guest, and so is "KHAN/ADEEL MR". A shared family name is not: it
 * is no evidence here.
 */
const guestsAlike = (a, b) => {
  if (!a || !b) return 0;
  const list = (v) => v.toLowerCase().split("\n")
    .map((n) => n.split(/[\s/]+/).filter(Boolean));
  const within = (p, q) => p.every((w) => q.includes(w));
  const one = (p, q) => within(p, q) || within(q, p);
  const [x, y] = [list(a), list(b)];
  if (x.length === y.length && x.every((p) => y.some((q) => one(p, q)))) return 40;
  return x.some((p) => y.some((q) => one(p, q))) ? 30 : -40;
};

/** How many letters must be changed, added or left out to make [a] of [b]. */
const lettersApart = (a, b) => {
  let row = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i += 1) {
    const next = [i];
    for (let j = 1; j <= b.length; j += 1) {
      next[j] = Math.min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    }
    row = next;
  }
  return row[b.length];
};
/**
 * Whether two lists name the same guests, spelled in two ways: "Adil Khan"
 * and "Adeel Khan", "Kahn" and "Khan", "Khan." and "Khan". At most two
 * letters differ and the consonants are the same: "Sana Khan" and "Hina
 * Khan", "Ali Khan" and "Adil Khan" are two people.
 */
const respelt = (a, b) => {
  const [x, y] = [a, b].map((v) => text(v, 2000).toLowerCase().split("\n")
    .map((n) => n.replace(/[^a-z0-9\u0600-\u06ff]+/g, "")).filter(Boolean));
  const bones = (n) => n.replace(/[aeiouy]/g, "").replace(/(.)\1+/g, "$1");
  const near = (p, q) => bones(p) === bones(q) && lettersApart(p, q) <= 2;
  return x.length > 0 && x.length === y.length && x.every((p, i) => near(p, y[i]));
};

const headerOf = (inv) => ({
  customerName: text(inv.agencyName, 120) || text(inv.customerName, 120),
  partyType: inv.partyType === "b2b" ? "b2b" : "b2c",
  agentId: text(inv.agentId, 80), phone: text(inv.phone, 40),
  email: text(inv.email, 120) });

// ── The trades ─────────────────────────────────────────────────────────

/**
 * The invoice's own copy was given the quantity of its line as the number
 * of guests (bookingOf): nights × rooms, persons × nights, persons or 1.
 * It never is one, and it stands there until somebody saves the service in
 * the booking form, which asks for the hotel's name. After that a number is
 * the desk's, unless it is still the quantity: of the [line] as it is now,
 * or as it was when the copy was priced.
 */
const uncountGuests = (c, line, b) => {
  const n = Number(c.pax) || 0; const unit = money((line || {}).unitPkr);
  const saved = text((c.fields || {}).hotelName) !== "" ||
    (c.kind !== "hotel" && text(b.updatedAt) !== text(b.createdAt));
  if (n > 0 && (!saved || (line && (n === Math.max(1, money(line.qty)) ||
      (unit > 0 && money(unit * n) === money(c.sellPkr)))))) c.pax = 0;
};

/**
 * What the plan below asks of a trade. The stays are one, the transfers the
 * other (invoice-transfers.js): both are services of a booking an invoice
 * lists, and both follow it by the same rules.
 *
 * `kind` of the service; `map`, where the booking keeps the links, and
 * `beside`, where the other trade keeps its own; `box`, the ids of what only
 * the travel box holds, and `owned`, every id an invoice made. `fields`,
 * the facts, and `booked`, those never changed under a service in work.
 * `place`, `day`, `sort` and `ref` name the four that tell one from another:
 * the hotel, the check-in, the room type, the confirmation number. `where`
 * reads the place on the booking, `same` compares two, `moved` says that one
 * was left for another, and `names` are the facts a title says with commas
 * between them. `uncount` takes the quantity of a line off the
 * number of people, `uncountOld` when no line claims the service. A trade
 * may know more: `way`, the facts that together say where it goes; `alone`,
 * how two that are left over meet; `inBox`, whether a line only says that the
 * travel box tells it.
 */
const STAY = { kind: "hotel", map: "invoiceStays", beside: "invoiceTransfers",
  box: "trvH", owned: OWNED, fields: FIELDS, booked: BOOKED, place: "hotelName",
  day: "checkIn", sort: "roomType", ref: "hcn", header: true,
  names: (s) => ["hotelName", "city", ...(s.roomToo ? ["roomType"] : [])],
  sources: staysOfInvoice, read: readStay, put: putStay,
  where: (c) => ({ hotelName: readStay(c, "hotelName") || c.supplierName }),
  same: (a, b) => sameHotel(a.hotelName, b.hotelName),
  moved: (was, is, lost) => was.hotelName !== "" && (lost
    ? otherHotel(was.hotelName, is.hotelName) : !sameHotel(was.hotelName, is.hotelName)),
  uncount: uncountGuests,
  uncountOld: (c, item, b) => {
    if (!BY_AGE.test(titleOf(item)) && kindOfLine(item, null, "hotel") === "hotel") {
      uncountGuests(c, undefined, b);
    }
  } };

// ── The plan ───────────────────────────────────────────────────────────

/** What a sync would change on the stays of one booking (planServices). */
const planInvoiceStays = (args) => planServices(STAY, args);

/**
 * What a sync would change on one booking, for one trade [T]. Pure: it
 * reads nothing and changes no argument.
 *
 * [mode]: "live", or why the invoice no longer stands: "cancelled",
 * "deleted", or "moved" (the sale is on another booking).
 * [billed]: the services a standing bill or a typed cost names.
 * [vendors]: posting row › the supplier's name.
 * [over]: an invoice this booking was billed on before and that no longer
 * stands: its stays are free, also when its own sync was missed.
 */
function planServices(T, { booking, invoice, number, doc = "", mode = "live",
  billed = null, vendors = null, over = "" }) {
  const b = booking; const inv = invoice || {};
  const { read, put } = T;
  const factsOn = (c) => Object.fromEntries(T.fields.map((k) => [k, read(c, k)]));
  const comps = maps(b.components).map(copy);
  const links = copy(isMap(b[T.map]) ? b[T.map] : {});
  /** Services the other trade keeps: never this one's, whatever they say. */
  const elsewhere = isMap(b[T.beside]) ? b[T.beside] : {};
  const own = b.fromInvoice === true && text(b.invoiceNumber) === number;
  const byId = new Map(comps.map((c) => [c.id, c]));
  const comp = (id) => byId.get(id);
  const busy = new Map();
  /**
   * "desk", "bill" or "": looked at once, before anything is changed. A
   * stay the sync itself cancelled is judged by the status it had: its
   * cancel is no work of the desk's, so a line that brings it back is
   * followed whole, hotel and room type too.
   */
  const work = (id) => {
    if (!busy.has(id)) {
      const c = comp(id); const l = links[id];
      const as = isMap(l) && l.by === "sync" && c.status === "cancelled"
        ? { ...c, status: l.prev || "draft" } : c;
      busy.set(id, workedOn(b, as, l, billed));
    }
    return busy.get(id);
  };
  const seen = (id) => (links[id] || {}).seen || {};
  const events = []; const changes = [];
  const event = (id, what, why) => events.push({ id, what, ...(why ? { why } : {}) });
  const change = (c, k, v) => {
    changes.push({ componentId: c.id, field: k, from: read(c, k), to: v });
    put(c, k, v);
  };

  // 1. Meet: which line is which stay.
  const sources = mode === "live" ? T.sources(inv) : [];
  // A title says hotel, city and room with commas between them, and a name may
  // have one of its own: a stay that reads the same tells which is which.
  for (const { s } of sources.filter((x) => x.s.named)) {
    const names = T.names(s);
    const k = comps.flatMap((c) => [seen(c.id), factsOn(c)]).find((f) => f[T.place] &&
      sameWords(s.named, names.map((n) => f[n]).filter(Boolean).join(", ")));
    if (k) for (const n of names) s[n] = k[n] || "";
  }
  const pair = new Map(); const given = new Set();
  const waiting = () => sources.filter((x) => !pair.has(x));
  const full = (x) => !x.s.bare;

  /**
   * How much a line and a stay it may be have in common. Each point outweighs
   * all behind it: the names of the guests, the confirmation number, how many
   * they are, whether somebody works on the stay (between two equals that one
   * is never the odd one out), the day, the price, the place.
   */
  const likeness = (x, id) => {
    const c = comp(id); const l = links[id]; const was = l ? seen(id) : factsOn(c);
    const place = l ? (l.from || "line") === x.from && l.at === x.at
      : id === `${x.from === "line" ? "inv" : T.box}${x.at + 1}`;
    return 5 * guestsAlike(x.s.travellers, was.travellers) +
      (x.s[T.ref] && was[T.ref] ? (x.s[T.ref] === was[T.ref] ? 64 : -64) : 0) +
      (asMany(x.s, was) ? 32 : 0) + (work(id) ? 16 : 0) +
      (x.s[T.day] && x.s[T.day] === was[T.day] ? 8 : 0) +
      (x.sell > 0 && x.sell === (l ? l.sell : money(c.sellPkr)) ? 4 : 0) +
      (place ? 2 : 0);
  };
  /** Gives each waiting line the stay of [ids] that fits it best, once. */
  const meet = (ids, fits, which = full) => {
    const pairs = [];
    for (const x of waiting().filter(which)) {
      for (const id of ids()) {
        if (fits(x, id)) pairs.push({ x, id, n: likeness(x, id) });
      }
    }
    pairs.sort((p, q) => q.n - p.n);
    for (const { x, id } of pairs) {
      if (!pair.has(x) && !given.has(id)) { pair.set(x, id); given.add(id); }
    }
  };

  // First the stays this invoice already has here, in the order of its lines.
  const mine = Object.keys(links).filter((id) => id !== "header" &&
    links[id].invoice === number && !links[id].gone && !links[id].twin && comp(id))
    .sort((p, q) => (links[p].at || 0) - (links[q].at || 0));
  const left = () => mine.filter((id) => !given.has(id));
  /** Two different rows of the Posting Center are never one stay. */
  const known = (fits, which) => meet(left, (x, id) =>
    !(x.row && links[id].row && x.row !== links[id].row) && fits(x, id), which);
  const kin = (x, id) => (links[id].from || "line") === x.from;
  const place = (x, id) => T.same(x.s, seen(id));
  const arrival = (x, id) => x.s[T.day] === (seen(id)[T.day] || "");
  /**
   * The line still stands in its place, and only the spelling of its guests'
   * names was corrected. Not for a stay whose line was taken off before.
   */
  const corrected = (x, id) => isMap(links[id]) && !links[id].gone && kin(x, id) &&
    links[id].at === x.at && respelt(x.s.travellers, seen(id).travellers);
  /**
   * The line of another guest than the one somebody works for: his mark, his
   * voucher and his bill never go to it. It is the same guest when the
   * booking names him too (the desk changed the guest there), and the same
   * stay when the confirmation number is.
   */
  const another = (x, id) => !!work(id) && !corrected(x, id) &&
    guestsAlike(x.s.travellers, seen(id).travellers) < 0 &&
    guestsAlike(x.s.travellers, read(comp(id), "travellers")) < 0 &&
    !(x.s[T.ref] && [seen(id)[T.ref], read(comp(id), T.ref)].includes(x.s[T.ref]));
  const wordsNow = new Map(sources.map((x) => [x, stable(said(x.s, T.fields))]));
  const wordsThen = new Map(mine.map((id) => [id, stable(seen(id))]));
  known((x, id) => x.row && links[id].row === x.row);
  known((x, id) => kin(x, id) && wordsNow.get(x) === wordsThen.get(id));
  known((x, id) => kin(x, id) && place(x, id) && T.fields.every((k) =>
    !x.s[k] || x.s[k] === (seen(id)[k] || "") ||
    (PEOPLE.includes(k) && sameNumber(x.s, (g) => seen(id)[g]))));
  known((x, id) => place(x, id) && arrival(x, id) && !another(x, id) &&
    x.s[T.sort] === (seen(id)[T.sort] || ""));
  known((x, id) => place(x, id) && arrival(x, id) && !another(x, id));
  known((x, id) => place(x, id) && !another(x, id));
  known((x, id) => kin(x, id) && links[id].at === x.at && links[id].sell === x.sell,
    (x) => x.s.bare);
  // What is left over is taken for an edited line. Not for a stay in work
  // that has another day or other guests: that one stays with its mark, and
  // the line is a new stay. A driver goes one way on a day, and another
  // transfer may go another way on the same one: his is never taken for it.
  known((x, id) => !work(id) ||
    (!T.way && x.s[T.day] === read(comp(id), T.day) && !another(x, id)));
  known((x, id) => !T.inBox || kin(x, id), (x) => x.s.bare && !x.s.weak);

  // Then services of the booking that no live invoice holds.
  const held = (id) => isMap(links[id]) && !links[id].gone &&
    !(over && links[id].invoice === over) && !(T.inBox && links[id].twin);
  const bySync = (id) => isMap(links[id]) && links[id].by === "sync" &&
    !links[id].twin && links[id].invoice === number;
  const kindFits = (c) => !isMap(elsewhere[c.id]) &&
    (c.kind === T.kind || (own && /^inv\d+$/.test(c.id)));
  const open = () => comps.filter((c) => !held(c.id) && !given.has(c.id) &&
    kindFits(c) && (c.status !== "cancelled" || bySync(c.id))).map((c) => c.id);
  const first = (fits, which) =>
    meet(open, (x, id) => !another(x, id) && fits(x, comp(id)), which);
  const day = (c) => read(c, T.day);
  const here = (x, c) => c.kind === T.kind && T.same(x.s, T.where(c));
  const marked = (c) => isMap(b.ops) && isMap(b.ops[c.id]) &&
    Object.keys(b.ops[c.id]).length > 0;
  const titled = (x, c) => x.from === "line" && wordsOf(x.s.title) !== "" &&
    wordsOf((c.fields || {}).title) === wordsOf(x.s.title);
  const numbered = (x, c) => !!x.s[T.ref] && x.s[T.ref] === read(c, T.ref);
  const sameDay = (x, c) => here(x, c) && !!x.s[T.day] && x.s[T.day] === day(c);
  // A stay an older booking has twice is its marked record. Of two stays the
  // desk made in one hotel the mark does not choose: the day, the room and
  // the number of guests do.
  const fit = (x, c) => (sameDay(x, c) ? 4 : 0) + (asMany(x.s, factsOn(c)) ? 1 : 0) +
    (sameWords(x.s[T.sort], read(c, T.sort)) ? 2 : 0);
  const better = (x, c) => !OWNED.test(c.id) && open().some((id) =>
    !OWNED.test(id) && here(x, comp(id)) && fit(x, comp(id)) > fit(x, c));
  first((x, c) => marked(c) && here(x, c) && near(x.s[T.day], day(c)) && !better(x, c));
  first((x, c) => titled(x, c) && (!x.s.weak || bySync(c.id)), () => true);
  first(numbered);
  first((x, c) => sameDay(x, c) && x.s[T.sort] === read(c, T.sort));
  first(sameDay);
  first((x, c) => here(x, c) && near(x.s[T.day], day(c)));
  const one = waiting().filter(full);
  const only = open().filter((id) => comp(id).kind === T.kind && day(comp(id)));
  if (one.length === 1 && only.length === 1) {
    first((x, c) => near(x.s[T.day], day(c)));
  }
  if (T.alone) T.alone({ first, here, day, waiting: () => waiting().filter(full),
    open: () => open().map(comp).filter((c) => c.kind === T.kind) });
  // Last, a service the desk itself cancelled: its cancel stands, and no
  // new stay is made beside it. Also when the whole invoice was cancelled
  // and stands again; a line taken off and put on again is a new stay.
  const again = (l) => l.invoice === number && ["cancelled", "deleted"].includes(l.gone);
  meet(() => comps.filter((c) => c.status === "cancelled" && !given.has(c.id) &&
    kindFits(c) && (!isMap(links[c.id]) || again(links[c.id]))).map((c) => c.id),
  (x, id) => !another(x, id) &&
    (titled(x, comp(id)) || numbered(x, comp(id)) || sameDay(x, comp(id))));

  const placeOf = (x) => ({ invoice: number, ...(doc ? { doc } : {}), from: x.from,
    at: x.at, sell: x.sell, ...(x.row ? { row: x.row } : {}) });
  /** The supplier a posted row was bought from, when nobody chose one. */
  const supply = (c, x) => {
    const v = vendors && x.row && !text(c.supplierName)
      ? text(vendors.get(x.row), 120) : "";
    if (v) c.supplierName = v;
    return v ? { supplier: v } : {};
  };

  /**
   * What the invoice says now, against what it said last time and what the
   * booking says. Answers what is only said: changed on both sides, or
   * booked with the hotel on a stay in work.
   */
  const follow = (c, x, old) => {
    const says = {}; const now = said(x.s, T.fields); const base = seen(c.id);
    const inWork = !!work(c.id); const before = (links[c.id] || {}).says || {};
    const placeWas = factsOn(c); const guestsWas = read(c, "travellers");
    const left = !inWork && newWay(T, now, placeWas);
    for (const k of T.fields) {
      const v = now[k] || ""; const cur = read(c, k);
      if (PEOPLE.includes(k) || v === cur) continue;
      if (!v && left && T.way.includes(k) && cur === (base[k] || "")) {
        change(c, k, ""); // the old way goes whole
      } else if (!v) { // empty never erases: no fact, and no word that still differs
        if (before[k] && before[k] !== cur && k !== T.ref) says[k] = before[k];
      } else if (!cur) change(c, k, v);
      else if (!old) continue; // at the first meeting the booking's word stands
      else if (v === (base[k] || "")) { if (before[k]) says[k] = v; }
      else if (cur === (base[k] || "") && !(inWork && T.booked.has(k))) change(c, k, v);
      else says[k] = v;
    }
    // A confirmation number is one hotel's, and one party's: it goes when the
    // stay becomes another hotel's or other guests'. A title alone never says a
    // number, so there only a name that is surely another hotel's counts. A
    // posted row stays the same sale, whoever's name is corrected on it.
    const moved = T.moved(placeWas, factsOn(c), x.s.lost);
    const others = guestsAlike(x.s.travellers, base.travellers) < 0 &&
      guestsAlike(x.s.travellers, guestsWas) < 0 && !(x.row && x.row === old.row) &&
      !respelt(x.s.travellers, base.travellers);
    if (!now[T.ref] && read(c, T.ref) && (moved || others)) change(c, T.ref, "");
    // The guests are counted as one fact: "3" after "4 adults, 1 child"
    // takes the child away as well.
    const [want, have, was] = [people((k) => now[k]), people((k) => read(c, k)),
      people((k) => base[k])];
    if (want !== NOBODY && want !== have) {
      const differ = PEOPLE.filter((k) => (Number(now[k]) || 0) !== (Number(read(c, k)) || 0));
      if (have === NOBODY || (old && want !== was && have === was)) {
        for (const k of differ) change(c, k, now[k] || "");
      } else if (old && (want !== was || PEOPLE.some((k) => before[k]))) {
        for (const k of differ) says[k] = now[k] || "0";
      }
    } else if (want === NOBODY && PEOPLE.some((k) => before[k]) &&
        people((k) => before[k]) !== have) {
      for (const k of PEOPLE) if (before[k]) says[k] = before[k];
    }
    return says;
  };

  // 2. Write what the invoice says onto the stays it met.
  for (const [x, id] of pair) {
    const c = comp(id); const old = isMap(links[id]) ? links[id] : null;
    const was = old || {}; const back = !!was.gone;
    if (own && !old && /^inv\d+$/.test(id) && (x.from === "line" || T !== STAY) &&
        c.status !== "cancelled") {
      T.uncount(c, (inv.items || [])[x.at] || {}, b);
    }
    // The same number as is known by age: the line's word is those ages.
    const known = [(k) => seen(id)[k], (k) => read(c, k)].find((get) => sameNumber(x.s, get));
    if (known) for (const k of PEOPLE) x.s[k] = k === "pax" ? "" : known(k) || "0";
    if (back && was.by === "sync" && c.status === "cancelled") {
      c.status = was.prev || "draft"; event(id, "back");
    }
    const link = { ...placeOf(x), seen: x.s.bare ? seen(id) : lastSaid(seen(id), x.s, T),
      ...(was.supplier ? { supplier: was.supplier } : {}) };
    if (x.s.bare) { // no facts to compare: the stay keeps its own
      if (was.says) link.says = was.says;
      if (own) c.kind = T.kind;
      links[id] = link;
      continue;
    }
    if (c.status === "cancelled") { // the desk's own cancel stands
      if (!old) event(id, "linked");
      links[id] = link;
      continue;
    }
    c.kind = T.kind;
    const says = follow(c, x, old);
    if (!read(c, T.ref) && !x.s[T.ref]) delete link.seen[T.ref];
    if (Object.keys(says).length) {
      link.says = says;
      if (!same(says, was.says || {})) event(id, "says");
    }
    if (T.owned.test(id)) {
      if (x.from === "line") c.fields = { ...(c.fields || {}), title: text(x.s.title) };
      if (!old) Object.assign(link, supply(c, x));
    }
    links[id] = link;
    if (!old) event(id, "linked");
    else if (back && was.by !== "sync") event(id, was.invoice === number ? "back" : "linked");
  }

  // 3. New stays: inv<line number>, or the next free number. An id is never
  // used twice, not even when the desk deleted its service: a new stay
  // would come with the old one's check-in mark or voucher.
  const marks = [b.ops, b.vouchers, elsewhere].filter(isMap).flatMap((m) => Object.keys(m));
  const born = new Map();
  for (const x of waiting()) {
    if (x.s.weak || (x.s.bare && !own)) continue;
    const p = x.from === "line" ? "inv" : T.box;
    const used = [...comps.map((c) => String(c.id)), ...Object.keys(links), ...marks]
      .filter((i) => i.startsWith(p)).map((i) => Number(i.slice(p.length)) || 0);
    const id = `${p}${used.includes(x.at + 1) ? Math.max(...used) + 1 : x.at + 1}`;
    const c = { id, kind: T.kind, status: "draft", supplierId: "", supplierName: "",
      supplierRef: "", tzLabel: "PKT", pax: 0, sellPkr: x.sell, deadlines: [],
      fields: x.from === "line" ? { title: text(x.s.title) } : {} };
    for (const k of T.fields) if (x.s[k] && x.s[k] !== "0") put(c, k, x.s[k]);
    comps.push(c); byId.set(id, c); born.set(x, id);
    links[id] = { ...placeOf(x), seen: x.s.bare ? {} : said(x.s, T.fields), ...supply(c, x) };
    event(id, "added");
  }

  // 4. Stays the invoice no longer has.
  const why = mode === "live" ? "removed" : mode;
  const end = (id, link, reason, twin) => {
    const c = comp(id); const kept = work(id);
    if (c.status === "cancelled") links[id] = { ...link, gone: why };
    else if (T.owned.test(id) && !kept) {
      links[id] = { ...link, gone: why, by: "sync", prev: text(c.status) || "draft", ...twin };
      c.status = "cancelled"; event(id, "cancelled", reason);
    } else {
      links[id] = { ...link, gone: why, kept: kept || "desk" }; event(id, "kept", why);
    }
  };
  // A stay kept only for a supplier's bill is looked at again: it ends when no
  // bill stands any more.
  const owed = Object.keys(links).filter((id) => id !== "header" && comp(id) &&
    links[id].invoice === number && links[id].kept === "bill" && links[id].gone);
  for (const id of left()) {
    // What the invoice said stays on record, should its line come back.
    const { kept, ...link } = links[id];
    end(id, link, why);
  }
  for (const id of owed) {
    const { kept, ...link } = links[id];
    if (!work(id)) end(id, link, why);
    else if (work(id) === "desk") links[id] = { ...link, kept: "desk" };
  }

  // 5. Older bookings: a service an invoice once made that no line claims.
  const titles = new Map(maps(inv.items).map((i) => [wordsOf(i.title), i]));
  for (const c of comps) {
    if (isMap(links[c.id]) || c.kind !== T.kind || c.status === "cancelled" ||
        !T.owned.test(c.id)) continue;
    const line = c.id.startsWith("inv");
    if (line && !own) continue;
    const title = wordsOf((c.fields || {}).title);
    // Its line names neither a hotel nor a day (Service Rates), or is gone.
    // A person, a transfer and the children's price are counted as they are.
    if (line) T.uncountOld(c, titles.get(title) || { title }, b);
    const twin = [...pair].find(([x, id]) => id !== c.id && (line
      ? wordsOf(x.s.title) === title
      : T.same(factsOn(comp(id)), factsOn(c)) && near(day(comp(id)), day(c)))) ||
      // A line that says nothing itself is told by the rows of the travel box.
      (line && T.inBox && T.inBox(title) &&
        [...pair, ...born].find(([x]) => x.from === "box"));
    const link = { invoice: number, seen: {} };
    if (line && mode === "live" && titles.has(title)) {
      // Its line is there, its stay is the marked record beside it: it keeps
      // the price and the posted costs, and is no second stay.
      if (twin) links[c.id] = { ...link, twin: twin[1] };
      continue;
    }
    end(c.id, link, twin ? "twin" : why, twin ? { twin: twin[1] } : {});
  }

  // 6. The customer of the invoice's own copy follows as every other fact
  // does. When the sale moves to another account, the first one's phone,
  // address and agent leave with it.
  const header = {};
  if (T.header && own && mode === "live") {
    const now = headerOf(inv); const base = isMap(links.header) ? links.header : null;
    const untouched = text(b.createdAt) !== "" && text(b.updatedAt) === text(b.createdAt);
    const another = ["customerName", "agentId", "partyType"]
      .some((k) => now[k] !== text((base || b)[k]));
    for (const [k, v] of Object.entries(now)) {
      const cur = text(b[k]);
      if (v === cur || (!v && (k === "customerName" || !another))) continue;
      if (!cur || (base ? cur === text(base[k]) : untouched)) {
        header[k] = v; changes.push({ componentId: "", field: k, from: cur, to: v });
      }
    }
    links.header = { ...(another ? {} : base || {}),
      ...Object.fromEntries(Object.entries(now).filter(([, v]) => v)) };
  }

  return { components: comps, [T.map]: links, header, changes, events,
    cancelled: events.filter((e) => e.what === "cancelled").map((e) => e.id),
    changed: !same(comps, maps(b.components)) ||
      !same(links, isMap(b[T.map]) ? b[T.map] : {}) ||
      Object.keys(header).length > 0 };
}

/**
 * What a sync would change on one booking: its stays, then its transfers,
 * as one plan. The transfers see the services the stays left, so that no id
 * is given twice.
 */
function planInvoice(args) {
  // eslint-disable-next-line global-require
  const { planInvoiceTransfers } = require("./invoice-transfers.js");
  const stays = planInvoiceStays(args);
  const trips = planInvoiceTransfers({ ...args, booking: { ...args.booking,
    components: stays.components, invoiceStays: stays.invoiceStays } });
  return { ...stays, components: trips.components, invoiceTransfers: trips.invoiceTransfers,
    changes: [...stays.changes, ...trips.changes], events: [...stays.events, ...trips.events],
    cancelled: [...stays.cancelled, ...trips.cancelled],
    changed: stays.changed || trips.changed };
}

/** The link of a service, whichever trade keeps it. */
const linkOf = (of, id) => [of.invoiceStays, of.invoiceTransfers].filter(isMap)
  .map((m) => m[id]).find(isMap) || {};
/** Whether an invoice's services are kept on this booking already. */
const isLinked = (b) => isMap(b.invoiceStays) || isMap(b.invoiceTransfers);

// ── The dates of the booking ───────────────────────────────────────────

/** Tasks counted from a stay's check-in or check-out move with it. */
function moveTasks(tasks, components, moved) {
  const by = new Map(maps(components).map((c) => [c.id, c]));
  return maps(tasks).map((t) => {
    const c = by.get(t.componentId);
    if (!c || t.dueOverridden === true || (moved && !moved.has(c.id))) return t;
    const base = t.anchor === "serviceStart" ? time(c.startAt)
      : t.anchor === "serviceEnd" ? time(c.endAt) : null;
    return base === null ? t : { ...t,
      dueAt: new Date(base + (Number(t.offsetHours) || 0) * HOUR).toISOString() };
  });
}

/**
 * The cached dates of a booking, as the console works them out on every
 * save: the server's twin of ConfirmedBooking.rollUp(). Both answer
 * tool/rules/rollup.fixtures.json. A date that is gone is left out, and
 * the old one stays, as in the console.
 */
function rollUpDates(b, nowMs) {
  const live = maps(b.components).filter((c) => c.status !== "cancelled");
  const travel = live.filter((c) => c.kind !== "visa");
  const real = (xs) => xs.filter((x) => x !== null);
  const iso = (t) => new Date(t).toISOString();
  const starts = real(travel.map((c) => time(c.startAt)));
  const ends = real(travel.map((c) => time(c.endAt) ?? time(c.startAt)));
  const coming = real(live.flatMap((c) => maps(c.deadlines).map((d) => time(d.at))))
    .filter((t) => t >= nowMs);
  const undone = real(maps(b.tasks)
    .filter((t) => !["done", "waived"].includes(t.state)).map((t) => time(t.dueAt)));
  const due = [...coming, ...undone];
  return { ...(starts.length ? { travelStartAt: iso(Math.min(...starts)) } : {}),
    ...(ends.length ? { travelEndAt: iso(Math.max(...ends)) } : {}),
    ...(due.length ? { nextDeadlineAt: iso(Math.min(...due)) } : {}) };
}

// ── The words of the history ───────────────────────────────────────────

const WORDS = { hotelName: "Hotel", city: "City", country: "Country",
  roomType: "Room type", mealPlan: "Meal plan", checkIn: "Check-in",
  checkOut: "Check-out", rooms: "Rooms", adults: "Adults",
  children: "Children", infants: "Infants", pax: "Guests",
  hcn: "Confirmation no.", travellers: "Guest names", customerName: "Customer",
  route: "Route", pickupPoint: "From", dropPoint: "To", vehicle: "Vehicle",
  day: "Day", time: "Time", flightNo: "Flight", ref: "Company reference" };
/** Who is a guest in a hotel is a passenger on a transfer. */
const wordFor = (k, trip) => (trip && k === "pax" ? "Passengers"
  : trip && k === "travellers" ? "Passenger names" : WORDS[k]);
/** Never copied into a history: a phone, an address, an account's id. */
const PRIVATE = ["email", "phone", "agentId", "partyType"];
const GONE = {
  removed: (n) => `taken off invoice ${n}`,
  cancelled: (n) => `invoice ${n} was cancelled`,
  deleted: (n) => `invoice ${n} was deleted`,
  moved: () => "this sale is on another booking",
  twin: () => "a second record of the same stay" };

const paperDay = (d) => {
  const [y, m, n] = d.split("-").map(Number);
  return `${n} ${MONTHS[m - 1]} ${y}`;
};
const wordOf = (k, v) => {
  if (k === "checkIn" || k === "checkOut" || k === "day") return v ? paperDay(v) : "not set";
  if (k === "travellers") return v.split("\n").filter(Boolean).join(", ") || "none";
  return v || "none";
};

/** "Check-out 17 Jan 2027 · Rooms 3": what an invoice says of a service. */
const inWords = (facts, trip = false) => Object.entries(facts)
  .map(([k, v]) => `${wordFor(k, trip)} ${wordOf(k, v)}`).join(" · ");

/** One timeline entry for one sync, or null when there is nothing to tell. */
function timelineEntry({ number, plan, by, at, created }) {
  const { events, components } = plan;
  const changes = plan.changes.filter((c) => !PRIVATE.includes(c.field));
  const trip = (id) => isMap((plan.invoiceTransfers || {})[id]);
  const noun = (id) => (trip(id) ? "Transfer" : "Hotel stay");
  const gone = (e) => (e.why === "twin" && trip(e.id) ? "a second record of the same transfer"
    : (GONE[e.why] || GONE.removed)(number));
  const say = (e) => ({
    added: `${noun(e.id)} added from invoice ${number}`,
    linked: `${noun(e.id)} linked to invoice ${number}`,
    back: `${noun(e.id)} is back on invoice ${number}`,
    cancelled: `${noun(e.id)} cancelled: ${gone(e)}`,
    kept: `${noun(e.id)} kept, although ${gone(e)}`,
    says: `Invoice ${number} says something else` })[e.what];
  const told = (id) => changes.filter((c) => c.componentId === id)
    .map((c) => `${wordFor(c.field, trip(id))} ${wordOf(c.field, c.from)} › ${wordOf(c.field, c.to)}`)
    .join(" · ");
  const extra = (e) => (e.what === "says" ? inWords(linkOf(plan, e.id).says, trip(e.id)) : told(e.id));
  const about = new Set([...events.map((e) => e.id), ...changes.map((c) => c.componentId)]);
  const ids = components.map((c) => c.id).filter((id) => about.has(id));
  const base = { by, at, invoice: number, componentIds: ids };
  // A new booking's facts are on the booking: nothing changed yet.
  if (created) {
    return { what: "Booking created", detail: `From invoice ${number}`, ...base, changes: [] };
  }
  if (!ids.length && !told("")) return null;
  const name = (id) => {
    const f = (components.find((c) => c.id === id) || {}).fields || {};
    return trip(id) ? text(f.route) || [f.pickupPoint, f.dropPoint].map((p) => text(p))
      .filter(Boolean).join(" › ") || "Transfer" : text(f.hotelName) || "Hotel";
  };
  const parts = ids.map((id) => {
    const e = events.find((x) => x.id === id);
    return { id, what: e ? say(e) : `${noun(id)} changed from invoice ${number}`,
      detail: e ? extra(e) : told(id) };
  });
  const one = parts.length === 1 && !told("");
  const all = ids.every(trip) ? "Transfers" : ids.some(trip) ? "Stays and transfers" : "Hotel stays";
  const what = one ? parts[0].what
    : ids.length ? `${all} updated from invoice ${number}`
      : `Booking updated from invoice ${number}`;
  const detail = one ? parts[0].detail : [told(""), ...parts.map((p) =>
    `${name(p.id)}: ${p.what.replace(/^(?:Hotel stay|Transfer) (is )?/, "")}` +
    `${p.detail ? ` (${p.detail})` : ""}`)].filter(Boolean).join("; ");
  return { what, detail: text(detail, 500), ...base, changes };
}

// ── The writer ─────────────────────────────────────────────────────────

const isInvoice = (d) => ((d.data() || {}).kind || "invoice") === "invoice";
const stands = (d) => isInvoice(d) && (d.data() || {}).status !== "cancelled";

/**
 * The services of a booking that a standing supplier's bill or a typed
 * cost names: they may still be owed, so a machine does not cancel them.
 */
function billedStays(cost, bills, components, number) {
  const out = new Set(); const c = isMap(cost) ? cost : {};
  for (const [id, v] of Object.entries(isMap(c.components) ? c.components : {})) {
    if (Number(v) > 0) out.add(id);
  }
  for (const [id, v] of Object.entries(isMap(c.links) ? c.links : {})) if (v) out.add(id);
  const reversed = new Set(bills.filter((t) => t.voided !== true)
    .map((t) => text(t.refNo)).filter((r) => r.endsWith("-REV")));
  for (const t of bills) {
    if (t.voucher !== "bill" || t.voided === true ||
        reversed.has(`${text(t.refNo)}-REV`)) continue;
    // A posted entry that moved to another account took its bill along.
    if (/^MF-INV-/.test(text(t.invoiceId)) && text(t.invoiceId) !== number) continue;
    // "Cost of invoice X — Hotel — <supplier> — Line 2: <the line> — …" is
    // the console's, "Cost of invoice X — Line 2: <the line> — <supplier> — …"
    // the server's. The line's words find its stay; the number only when they
    // are said of several services, or of none. One bill may name more lines.
    const said2 = String(t.description || "").replace(/^Cost of invoice \S+ — /, "");
    const tags = [...said2.matchAll(/(?:^| — )Line (\d+): /g)];
    for (const m of tags.length ? tags : [null]) {
      const words = m ? said2.slice(m.index + m[0].length) : said2;
      const fits = components.filter((x) => text((x.fields || {}).title) &&
        words.startsWith(text((x.fields || {}).title)));
      const byNumber = m ? `inv${m[1]}` : "";
      if (fits.some((x) => x.id === byNumber)) out.add(byNumber);
      else if (fits.length) for (const x of fits) out.add(x.id);
      else if (byNumber) out.add(byNumber);
      else for (const x of components) out.add(x.id);
    }
  }
  return out;
}

/**
 * What the writer asks the database. The one-time repair passes its own
 * (stay-repair.js), made from the two lists it has read, so that its plan
 * and a save decide with the same code.
 */
const lookups = (tx, db) => {
  const all = async (query) => (await tx.get(query)).docs;
  return {
    invoice: (id) => tx.get(db.collection("invoices").doc(id)),
    invoicesOf: (n) => all(db.collection("invoices").where("number", "==", n).limit(5)),
    booking: (n) => tx.get(db.collection("confirmedBookings").doc(n)),
    bookingsOf: (n) => all(db.collection("confirmedBookings")
      .where("invoiceNumber", "==", n).limit(5)),
    bookingsOfQuotation: (q) => all(db.collection("confirmedBookings")
      .where("quotationNumber", "==", q).limit(5)),
    cost: (n) => tx.get(db.collection("bookingCosts").doc(n)),
    bills: (n) => all(db.collection("finTxns").where("refNo", ">=", `${n}-COST-`)
      .where("refNo", "<", `${n}-COST-\uf8ff`)),
    rows: (n) => all(db.collection("postingRows").where("posting.invoice", "==", n)),
  };
};

/**
 * Finds the booking the sale is on and works out what would change there.
 * Reads only, through [look].
 *
 * -> {number, invoice, mode, target, booking, created, adopt, plan, others},
 * or {number, note, invoice, mode} when nothing is to be done: [note] says
 * why, [number] is the booking it is about, or "".
 */
async function decide(look, { id = "", number = "", deleted = false,
  now = new Date(), repair = null }) {
  // eslint-disable-next-line global-require
  const { bookingOf, bookingNumberOf } = require("./invoice-booking.js");
  // eslint-disable-next-line global-require
  const { transfersOfInvoice } = require("./invoice-transfers.js");
  let inv = {}; let mode = "deleted";
  const nothing = (note, n = "") => ({ number: n, note, invoice: inv, mode });

  // The invoice as it is now, and any other one with its number.
  let N = text(number, 60);
  if (id) {
    const s = await look.invoice(id);
    if (!s.exists || !isInvoice(s)) return nothing("no such invoice");
    N = text((s.data() || {}).number, 60);
  }
  if (!N) return nothing("no number");
  const found = (await look.invoicesOf(N)).filter(isInvoice);
  const doc = found.find(stands) || found[0];
  if (doc) { inv = doc.data() || {}; mode = stands(doc) ? "live" : "cancelled"; }
  if (found.filter(stands).length > 1) return nothing("two live invoices share this number");
  if (!doc && !deleted) return nothing("no such invoice");

  // The booking the sale is on: the first that fits.
  const linked = (s) => [s.data().invoiceStays, s.data().invoiceTransfers].filter(isMap)
    .flatMap((m) => Object.values(m)).some((l) => l.invoice === N);
  let target = null; let copies = []; let adopt = false; let over = "";
  const from = text(inv.bookingNumber, 60);
  if (from && !from.includes("/")) {
    const s = await look.booking(from);
    const other = s.exists ? text(s.data().invoiceNumber) : "";
    if (other && other !== N) {
      // One booking is billed on one invoice: one of the two will be cancelled.
      if ((await look.invoicesOf(other)).some(stands)) {
        return nothing("its booking is billed on another live invoice", from);
      }
      over = other;
    }
    if (s.exists) target = s;
  }
  if (!target || !linked(target)) {
    const q = await look.bookingsOf(N);
    target = target || q.find((d) => d.data().fromInvoice !== true) || q[0] || null;
    copies = q.filter((d) => target && d.id !== target.id && d.data().fromInvoice === true);
  }
  const Q = text(inv.quotationNumber, 60);
  if (!target && Q && mode === "live") {
    const q = (await look.bookingsOfQuotation(Q)).filter((d) =>
      d.data().fromInvoice !== true && !text(d.data().invoiceNumber) &&
      !["cancelled", "completed"].includes(d.data().stage));
    if (q.length === 1) { [target] = q; adopt = true; }
  }
  let booking = target ? target.data() : null; let created = false;
  if (!target) {
    booking = mode === "live" ? bookingOf(inv, now.toISOString()) : null;
    if (!booking) return nothing("no booking");
    if (repair) {
      // A booking is made of an older invoice only when a board can show it.
      const days = [...staysOfInvoice(inv).map((x) => (x.s.checkIn ? x.s.checkOut || x.s.checkIn : "")),
        ...transfersOfInvoice(inv).map((x) => x.s.day)].filter(Boolean);
      if (!days.length) {
        return nothing(staysOfInvoice(inv).length ? "no check-in date on the invoice"
          : "no day on the invoice");
      }
      if (days.every((d) => d < repair.oldest)) return nothing("its stays are over");
    }
    target = await look.booking(bookingNumberOf(N));
    if (target.exists) return nothing("the number is taken", target.id);
    created = true;
    if (repair) booking = { ...booking, createdAt: booking.confirmedAt, updatedAt: booking.confirmedAt };
  }
  if (["cancelled", "completed"].includes(booking.stage)) return nothing("closed by the desk", target.id);
  const skip = repair && repair.skip ? repair.skip(target.id, booking, inv) : "";
  if (skip) return nothing(skip, target.id);

  // The plan. Costs and bills are read only when it would cancel a service,
  // the supplier of a posted row once, when its service is made.
  let args = { booking, invoice: inv, number: N, doc: doc ? doc.id : "", mode, over };
  let plan = planInvoice(args);
  if (plan.cancelled.length) {
    const cost = await look.cost(target.id);
    const bills = (await look.bills(N)).map((d) => d.data() || {});
    const billed = billedStays(cost.exists ? cost.data() : null, bills, plan.components, N);
    if (billed.size) { args = { ...args, billed }; plan = planInvoice(args); }
  }
  if (plan.events.some((e) => ["added", "linked"].includes(e.what) &&
      OWNED.test(e.id) && linkOf(plan, e.id).row)) {
    const rows = await look.rows(N);
    if (rows.length) {
      plan = planInvoice({ ...args, vendors: new Map(rows.map((d) =>
        [d.id, ((d.data() || {}).cost || {}).vendorName])) });
    }
  }
  // The invoice's old copy beside a staff booking: its services end there.
  const others = copies.filter((c) => !["cancelled", "completed"].includes(c.data().stage))
    .map((c) => ({ copy: c, plan: planInvoice({ booking: c.data(), number: N, mode: "moved" }) }))
    .filter((x) => x.plan.changed);
  return { number: N, invoice: inv, mode, target, booking, created, adopt, plan, others };
}

/**
 * Brings the booking of one invoice in step with it, in ONE transaction on
 * fresh data: two saves at the same moment end with the later one.
 *
 * Give the invoice's document [id] or its [number]. [deleted] is what the
 * caller says; it only counts when no such invoice is left. [repair] is set
 * by the one-time repair of older bookings (stay-repair.js).
 *
 * -> {ok, number, created, changed, stays, note?}
 */
async function syncInvoiceStays(db, { id = "", number = "", by = "", deleted = false,
  now = new Date(), repair = null } = {}) {
  return db.runTransaction(async (tx) => {
    const d = await decide(lookups(tx, db), { id, number, deleted, now, repair });
    if (d.note) return { ok: true, number: d.number, created: false, changed: false, note: d.note };
    const { number: N, target, booking, created, adopt, plan } = d;
    const changed = created || adopt || plan.changed;

    // Every read is done: write.
    const at = now.toISOString(); const who = by || text(d.invoice.createdBy, 120);
    const save = (ref, b, p, entry, { make = false, more = {}, still = false } = {}) => {
      const moved = new Set(p.changes.filter((c) => /^(check|day$|time$)/.test(c.field))
        .map((c) => c.componentId));
      const tasks = moveTasks(b.tasks, p.components, moved);
      const trips = p.invoiceTransfers;
      const next = { ...p.header, components: p.components, invoiceStays: p.invoiceStays,
        ...(isMap(b.invoiceTransfers) || Object.keys(trips).length ? { invoiceTransfers: trips } : {}),
        ...(moved.size && tasks.length ? { tasks } : {}),
        ...rollUpDates({ ...b, components: p.components, tasks }, now.getTime()), ...more };
      if (make) tx.create(ref, { ...b, ...next });
      else tx.update(ref, { ...next, ...(still ? {} : { updatedAt: at }) });
      if (!entry) return;
      if (!repair) { tx.set(ref.collection("timeline").doc(), entry); return; }
      // The repair keeps the booking as it was beside what it did, so that
      // one booking can be put back by hand.
      const before = Object.fromEntries(["components", "travelStartAt", "travelEndAt",
        "nextDeadlineAt", ...Object.keys(p.header).filter((k) => !["email", "phone"].includes(k))]
        .filter((k) => b[k] !== undefined).map((k) => [k, b[k]]));
      tx.set(ref.collection("timeline").doc(), { ...entry, what: "Older booking put right",
        ...(make ? {} : { before }),
        detail: text([entry.what, entry.detail].filter(Boolean).join(": "), 500) });
    };
    if (changed) {
      const entry = timelineEntry({ number: N, plan, by: who, at, created });
      const ref = db.collection("confirmedBookings").doc(target.id);
      save(ref, booking, plan, !adopt ? entry : {
        ...(entry || { by: who, at, invoice: N, componentIds: [], changes: [] }),
        what: "Invoice raised", detail: `Invoice ${N}` },
      { make: created, still: !!repair, more: adopt ? { invoiceNumber: N } : {} });
    }
    for (const x of d.others) {
      const b = x.copy.data();
      // A copy nobody touched stays recognisable as one (updatedAt equal to
      // createdAt), so the daily clean-up can still take it away.
      save(x.copy.ref, b, x.plan, timelineEntry({ number: N, plan: x.plan, by: who, at }),
        { still: !!repair || text(b.updatedAt) === text(b.createdAt) });
    }
    return { ok: true, number: target.id, created, changed: changed || d.others.length > 0,
      stays: plan.events };
  });
}

module.exports = { dayOf, isoOfDay, pkDay, near, count, nameOnly, namesOf,
  stayOfItem, kindOfLine, staysOfInvoice, otherHotel, read: readStay, workedOn,
  planServices, planInvoiceStays, planInvoice, linkOf, isLinked, moveTasks,
  rollUpDates, inWords, timelineEntry, billedStays, decide, syncInvoiceStays,
  OWNED, FIELDS };
