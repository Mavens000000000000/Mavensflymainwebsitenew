/**
 * One booking, one row (decisions of 22 December).
 *
 * Two rows may be one booking although one of them says more, or says it with
 * other commas; raised twice, the agent is charged twice. Which rows those
 * are is worked out here, for both imports and for every save:
 *
 *  - [directory]: the rows of a service by who they are, for the imports;
 *  - [questionOf]: a sheet that knows more of a booking that is there: fill
 *    it in, or a new one? Only a person can say. [fillRows] fills it in;
 *  - [twinsAtSave]: the twin of a row that is saved with the pencil or in
 *    Edit. It is refused in words until somebody says these are two bookings.
 *
 * What a person said of two rows is kept on one of them (`apart`, the ids of
 * the others) and is not asked again. Who said it stands in its `history`.
 */
"use strict";

const { savedCost, savedPrice } = require("./posting-price.js");
const sp = require("./service-posting.js");
const { companyToday, datesOf, saveDates } = require("./visa-travel.js");

const { clip, flat } = sp;
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep",
  "Oct", "Nov", "Dec"];
/** "1 Oct 2027" for 2027-10-01. */
const dayWords = (d) =>
  `${+d.slice(8, 10)} ${MONTHS[+d.slice(5, 7) - 1]} ${d.slice(0, 4)}`;
const isDay = (v) => /^\d{4}-\d\d-\d\d$/.test(v);
const posted = (row) => !!(row && row.posting && row.posting.invoice);
/** "a, b and c", or with "or" for its [word]. */
const listed = (list, word) => (list.length < 3 ? list.join(` ${word} `)
  : `${list.slice(0, -1).join(", ")} ${word} ${list[list.length - 1]}`);

// ── The facts of a booking ─────────────────────────────────────────────

/**
 * The time of day in a cell Excel keeps as a part of a day: "14:30" for
 * 0.604166666666667, with or without the day's number before it. Anything
 * else stays as it was typed: "14.3" is a clerk's half past two.
 */
function clockTime(raw) {
  const v = clip(raw, 40);
  const n = /^\d*\.\d+$/.test(v) ? Number(v) : NaN;
  if (!(n > 0 && n < 1) && !(n > 10000 && n < 110000)) return raw;
  // Written with one or two places it is a time only on a quarter of an
  // hour (0.5 is noon): "0.30" was typed.
  const step = /\.\d{1,2}$/.test(v) ? 900 : 1;
  const exact = (n % 1) * 86400;
  const seconds = Math.round(exact / step) * step;
  if (Math.abs(exact - seconds) > 0.05) return raw;
  const two = (x) => String(Math.floor(x)).padStart(2, "0");
  return `${two((seconds / 3600) % 24)}:${two((seconds / 60) % 60)}`;
}

const squash = (v) => flat(v).replace(/[^\p{L}\p{N}]+/gu, "");
/** A time of day as minutes, however it is typed: 14:30, 14.30, 2:30 pm. */
function minutes(v) {
  const m = /^(\d{1,2})(?:[:.]?(\d{2}))?(?::\d{2})?\s*([ap])?\.?m?\.?$/i
    .exec(String(v).trim());
  if (!m || (m[2] === undefined && !m[3]) || +m[1] > 23 ||
      +m[2] > 59) return "";
  const hour = m[3] ? (+m[1] % 12) + (/p/i.test(m[3]) ? 12 : 0) : +m[1];
  return `${hour * 60 + (+m[2] || 0)}`;
}
/** One fact of a booking as two rows are compared by it. */
const factOf = (fields, key) => {
  const v = clip(fields[key], 200);
  if (key === "time") return minutes(v) || squash(v);
  return squash(key === "visaType" ? sp.visaKind(v) : v);
};

/**
 * What makes two rows one booking although one of them says more, or says it
 * with other commas: the first facts must be the same, and the others must
 * not contradict each other. The team's row has no confirmation number yet
 * and the CEO's has: raised twice, the agent would be charged twice.
 */
const SAME = {
  // The same passport on another day is a second visa.
  visa: [[["passportNumber", "visaType"], ["travelDate"]]],
  ticket: [[["ticketNumber"], []],
    [["name", "pnr"], ["ticketNumber", "travelDate"]]],
  // Ten guests of a group have one confirmation number.
  hotel: [[["confirmationNumber", "name"], ["checkIn"]],
    [["name", "hotel"], ["checkIn", "confirmationNumber"]]],
  transport: [[["name", "pickup", "dropoff"], ["date", "time"]]],
  umrah: [[["passportNumber", "package"], ["travelDate"]]],
  tour: [[["name", "destination"], ["travelDate", "passportNumber"]]],
};
/**
 * What may be one booking, for a person to say. A ticket or a transfer that
 * says hardly more than who and when may be any of his on that day.
 */
const LIKE = { ...SAME,
  ticket: [...SAME.ticket,
    [["name", "travelDate"], ["pnr", "ticketNumber", "sector"]]],
  transport: [...SAME.transport,
    [["name", "date"], ["time", "pickup", "dropoff"]]],
};
/** Every fact those rules go by, and the name. */
const FACTS = Object.fromEntries(Object.entries(LIKE).map(([service, rules]) =>
  [service, [...new Set(["name", ...rules.flat(2)])]]));
/** One person on one day: the same on another row is worth a question. */
const ASKED = { ticket: ["name", "travelDate"], hotel: ["name", "checkIn"],
  transport: ["name", "date", "time"],
  umrah: ["passportNumber"], tour: ["name", "travelDate"] };

/** All fields of [service], the missing ones empty, a time as a time. */
function whole(service, fields) {
  const f = Object.fromEntries(sp.serviceOf(service).fields.map(({ key }) =>
    [key, String((fields || {})[key] == null ? "" : fields[key])]));
  return "time" in f ? { ...f, time: clockTime(f.time) } : f;
}

/** The key of a row, from its facts alone. */
const keyOf = (service, fields) =>
  sp.serviceOf(service).key(whole(service, fields));

/**
 * Who the stored [row] is beside a row with the fields [f]. The day of a visa
 * is the one tracking has or, when [f] still says one it had before, that
 * one: it is the same visa.
 */
function whoIs(service, row, f = {}) {
  const theirs = whole(service, row.fields);
  if (service !== "visa") return theirs;
  const days = sp.travelDates(row);
  return { ...theirs, travelDate: days.includes(f.travelDate) ? f.travelDate
    : days[0] || "" };
}

/**
 * Whether the rows [f] and [theirs] of [service] may be one booking by
 * [rules]: null when they are two, else { n, sure }. [n] is how many facts
 * both say alike; `sure` when neither leaves out one that would tell them
 * apart.
 */
function agree(rules, service, f, theirs) {
  const said = (k) => [factOf(f, k), factOf(theirs, k)];
  const same = (k) => !!said(k)[0] && said(k)[0] === said(k)[1];
  const fits = rules[service].filter(([must, rest]) => must.every(same) &&
    rest.every((k) => same(k) || !said(k).every(Boolean)));
  return !fits.length ? null : {
    n: Math.max(...fits.map(([must, rest]) =>
      must.length + rest.filter(same).length)),
    sure: fits.some(([, rest]) => rest.every((k) =>
      same(k) || !said(k).some(Boolean))) };
}

/**
 * Who a sheet's row with [fields] is: its facts, the empty ones left out. A
 * stored row keeps this of every sheet it was on (`came`). When one of them
 * comes again it is known by it, whatever was corrected in the row since.
 */
const cameAs = (service, fields) => {
  const f = whole(service, fields);
  return Object.fromEntries(FACTS[service].filter((k) => f[k])
    .map((k) => [k, f[k]]));
};
const cameKey = (service, facts) => FACTS[service].map((k) =>
  factOf(facts, k)).join("|");
/** What the [row] keeps of its sheets, with one more of them. */
const cameToo = (row, fields) => {
  const more = cameAs(row.service, fields);
  const came = Array.isArray(row.came) ? row.came : [];
  const key = (c) => cameKey(row.service, c);
  return came.some((c) => key(c) === key(more)) ? came
    : [...came, more].slice(-12);
};

/**
 * Rows of one service by who they are now, whatever they were stored under:
 * `exact` finds the one that is a row [f] of the sheet by its key, `alike`
 * those that are the same booking by [rules], and `asked` those of the same
 * person on the same day. `came` is the one a sheet said the same of, and that
 * was corrected since. `was` are those that would be alike if nobody had
 * corrected them: what was filled in since still tells them apart.
 */
function directory(service, rules = SAME) {
  const byId = new Map();
  const by = new Map();
  const file = (key, doc) => by.set(key, [...(by.get(key) || []), doc]);
  const facts = (f, keys) => {
    const list = keys.map((k) => factOf(f, k));
    return list.every(Boolean) ? list.join("|") : "";
  };
  const under = (kind, f, keys) => {
    const said = facts(f, keys);
    return said && `${kind}|${said}`;
  };
  return {
    has: (id) => byId.has(id),
    add: (doc) => {
      const f = whoIs(service, doc.row);
      byId.set(doc.id, doc);
      file(`key|${keyOf(service, f)}`, doc);
      const came = Array.isArray(doc.row.came) ? doc.row.came : [];
      for (const c of came) file(`came|${cameKey(service, c)}`, doc);
      rules[service].forEach(([must], n) => {
        for (const [kind, x] of [["same", f],
          ...came.map((c) => ["was", { ...f, ...c }])]) {
          const key = under(`${kind}${n}`, x, must);
          if (key) file(key, doc);
        }
      });
      const who = under("asked", f, ASKED[service] || []);
      if (who) file(who, doc);
    },
    exact: (f) => {
      const all = (by.get(`key|${keyOf(service, f)}`) || [])
        .filter((d) => !sp.isApart(service, d.row, f));
      return all.find((d) => posted(d.row)) ||
        all.find((d) => d.row.state === "imported") || all[0] || null;
    },
    came: (f) => {
      const [own] = by.get(`came|${cameKey(service, f)}`) || [];
      if (own) return own;
      // Stored before `came` was: it had this key when it came in. Its name
      // has to say so too, or somebody else really holds the number now.
      const key = keyOf(service, f);
      const old = byId.get(sp.rowId(service, key));
      const name = flat(f.name);
      return old && !old.row.came && (flat(key).includes(name) ||
        flat((old.row.fields || {}).name) === name) ? old : null;
    },
    /** Best first, each with what [agree] says of it. */
    alike: (f) => {
      const found = new Map();
      rules[service].forEach(([must], i) => {
        for (const doc of by.get(under(`same${i}`, f, must)) || []) {
          const both = agree(rules, service, f, whoIs(service, doc.row, f));
          if (both) found.set(doc.id, { doc, ...both });
        }
      });
      return [...found.values()].sort((a, b) => b.n - a.n);
    },
    was: (f) => [...new Set(rules[service].flatMap(([must], i) =>
      by.get(under(`was${i}`, f, must)) || []))].filter((doc) =>
      doc.row.came.some((c) => factOf(c, "name") === factOf(f, "name") &&
        agree(rules, service, f, { ...whoIs(service, doc.row), ...c }))),
    asked: (f) => by.get(under("asked", f, ASKED[service] || [])) || [],
  };
}

const labelOf = (service, key) => sp.serviceOf(service).fields
  .find((f) => f.key === key).label.toLowerCase();
/** The facts that may tell two rows of [service] apart, one left out. */
const telling = (service, a, b) => [...new Set(SAME[service]
  .flatMap(([, rest]) => rest))].filter((k) => !factOf(a, k) !== !factOf(b, k));

// ── A booking in words ─────────────────────────────────────────────────

/** The row of the sheet that [row] came from: "row 4 of visa-dec.xlsx". */
const sheetRow = ({ line, source, fullImport }) => `${line ? `row ${line}`
  : "a row"} of ${fullImport && fullImport.tab
  ? `the ${clip(fullImport.tab, 40)} tab of ` : ""}${clip(source, 80) ||
  "an earlier sheet"}`;
/** Where the stored [row] is found, in words: its invoice, or its sheet. */
const whereOf = (row) => (posted(row) ? row.posting.invoice : sheetRow(row));

/** What is said of a booking beside the name, to tell it from another. */
const TOLD = {
  visa: ["passportNumber", "visaType", "travelDate"],
  ticket: ["pnr", "ticketNumber", "sector", "travelDate"],
  hotel: ["hotel", "checkIn", "confirmationNumber"],
  transport: ["date", "time", "pickup", "dropoff"],
  umrah: ["passportNumber", "package", "travelDate"],
  tour: ["destination", "travelDate"] };
const BEFORE = { pnr: "PNR ", ticketNumber: "ticket ", dropoff: "to ",
  confirmationNumber: "confirmation " };

/** "row 4 of visa-dec.xlsx (Test Traveller One, ZZ1000001, Umrah), posted on
 * MF-INV-…": which row it is, for a person. */
function rowWords(row) {
  const f = whoIs(row.service, row);
  const said = TOLD[row.service].filter((k) => f[k]).map((k) =>
    `${BEFORE[k] || ""}${isDay(f[k]) ? dayWords(f[k]) : clip(f[k], 40)}`);
  return `${sheetRow(row)} (${[clip(f.name, 60), ...said].join(", ")})${
    posted(row) ? `, posted on ${row.posting.invoice}` : ""}`;
}

// ── A fuller sheet of a booking that is there ──────────────────────────

/**
 * The fields the stored [row] lacks and the sheet's [fields] have. A price
 * that waits for a count is no lack, and a row on somebody's account has its
 * agent.
 */
function lackingIn(row, fields) {
  const { service } = row;
  const { departure, return: back } = datesOf(row);
  const theirs = { ...sp.counted(service, row.fields),
    ...(service === "visa" ? { travelDate: departure, returnDate: back } : {}) };
  const said = sp.counted(service, fields);
  const has = { salePkr: row.pricing || row.pricedAt, agent: row.agentId };
  return sp.serviceOf(service).fields.filter(({ key }) =>
    said[key] && !theirs[key] && !has[key]);
}

/** One fact as the check window shows it. */
const shownFact = ({ key, label }, fields) => ({ key, label,
  value: isDay(String(fields[key])) ? dayWords(fields[key])
    : clip(fields[key], 200) });

/** One booking that is there, as the check window is told of it: `adds` is
 * what the sheet would give it, and `more` what it says of one on an invoice,
 * which gets nothing from a sheet. Nor does a row of the same file (`here`). */
function choiceOf({ id, row, here }, fields) {
  const lacks = here ? [] : lackingIn(row, fields).map((f) =>
    shownFact(f, fields));
  return { shown: { id, line: row.line || 0, source: row.source || "",
    name: clip((row.fields || {}).name, 200),
    invoice: posted(row) ? row.posting.invoice : "",
    adds: posted(row) ? [] : lacks }, words: rowWords(row),
  // Its account and its price are the invoice's, whatever the sheet says.
  more: posted(row) ? lacks.filter((f) =>
    !["agent", "salePkr"].includes(f.key)) : [] };
}

/** How many of the bookings a row looks like are named in its question. */
const NAMED = 5;
/**
 * What somebody answered to [questionOf] about [docs], as it is kept there:
 * "fill" (also said by the id of the first), "new", the id of another one that
 * was named, or "" for anything else.
 */
const saidOf = (answer, docs) => {
  const n = docs.slice(0, NAMED).findIndex((d) => d.id === answer);
  return n === 0 ? "fill" : n > 0 || ["fill", "new"].includes(answer)
    ? answer : "";
};

/**
 * The question about a row of a sheet with the [fields] that looks like the
 * stored bookings [docs], the best first: what the check window is told.
 * `answer` is what was said: "" by nobody yet, "fill" (it is the first of
 * them), the id of one of the `others`, or "new". One of several that is asked
 * about alone would be called another booking, and a third row made of one
 * that is there: they are all named.
 */
function questionOf(docs, fields, answer = "") {
  const [first, ...rest] = docs.slice(0, NAMED).map((d) =>
    choiceOf(d, fields));
  const written = first.more.map((f) => `${f.label} ${f.value}`);
  const words = rest.length ? `Looks like the booking of ${listed([first,
    ...rest].map((c) => c.words), "or")}. Which one is it, or is it a new one?`
    : `Looks like the booking of ${first.words}. ${first.shown.adds.length
      ? "Fill it in" : "The same one"}, or a new one?${written.length
      ? ` The sheet also says ${listed(written, "and")}: that is written ` +
        "there with Edit." : ""}`;
  return { ...first.shown, answer, words, ...(rest.length
    ? { others: rest.map((c) => ({ ...c.shown, words: c.words })) } : {}) };
}

/**
 * What the stored [row] becomes when somebody says that a sheet's row with
 * the [fields] is this booking: { patch, fills }, or { error } when it would
 * not be a good row. It gets what it lacks (`fills` is how many facts): what
 * stands in it is never written over, a price that waited is worked out, and a
 * row without an account goes to [party], the sheet's agent. A row on an
 * invoice, and one that lacks nothing, only keeps what was said, so that the
 * same sheet is not asked about again.
 */
function fillIn(row, fields, { who, at, from, party }) {
  const { service } = row;
  const lacks = posted(row) ? [] : lackingIn(row, fields);
  const came = cameToo(row, fields);
  if (!lacks.length) {
    return { fills: 0, patch: { came, history: sp.withHistory(row, who, at,
      `The same booking as ${from}`) } };
  }
  const given = Object.fromEntries(lacks.map(({ key }) => [key, fields[key]]));
  const cleaned = sp.cleanRow(service, sp.typedOver(row, given));
  if (cleaned.errors.length) return { error: cleaned.errors.join(" ") };
  const price = savedPrice(row, cleaned.fields, {}, {});
  const cost = savedCost(row, price.fields);
  const dates = service !== "visa" ? null : saveDates(row,
    { departure: given.travelDate, return: given.returnDate }, datesOf(row),
    who, { at, today: companyToday(Date.parse(at)) });
  const now = { ...price.fields, ...(dates ? dates.fields : {}) };
  const words = `Filled in from ${from}: ${listed(lacks.map((f) =>
    f.label), "and")}`;
  const stays = (k) => row[k] !== undefined || price[k];
  return { fills: lacks.length, patch: { fields: now, came,
    key: sp.serviceOf(service).key(now),
    notes: sp.notesLeft(row, now, cleaned.notes),
    ...(stays("pricing") ? { pricing: price.pricing } : {}),
    ...(stays("pricedAt") ? { pricedAt: price.pricedAt } : {}),
    ...(cost ? { cost } : {}),
    ...(dates && dates.travel ? { travel: dates.travel } : {}),
    ...(party && !row.agentId ? { agentId: party.id, agentName: party.name,
      allocatedBy: who.email, allocatedAt: at } : {}),
    editedBy: who.email, editedAt: at,
    history: sp.withHistory(row, who, at, words) } };
}

/**
 * Fills in the stored rows a person said a sheet's rows are: [fills] as
 * `importRows` gives them, [{ id, line, fields, fills, party }], with `tab`
 * from a workbook of several. Each is read again in its own transaction, so
 * nothing that was typed since is lost.
 * Answers { filled: [id], left: [{ id, line, why }] }.
 */
async function fillRows(db, fills, { who, at, source }) {
  const list = fills || [];
  const whys = [];
  const fill = ({ id, line, tab, fields, fills: some, party }) =>
    db.runTransaction(async (tx) => {
      const ref = db.collection("postingRows").doc(id);
      const snap = await tx.get(ref);
      const row = snap.exists ? snap.data() || {} : null;
      if (!row) return "That row was deleted meanwhile.";
      if (some && posted(row)) {
        return `It was posted meanwhile (${row.posting.invoice}).`;
      }
      if (row.state !== "imported") return "That row is not imported any more.";
      const done = fillIn(row, fields, { who, at, party,
        from: sheetRow({ line, source, fullImport: { tab } }) });
      if (done.patch) tx.update(ref, done.patch);
      return done.error || "";
    });
  // A sheet may fill in hundreds: twenty at a time.
  for (let i = 0; i < list.length; i += 20) {
    whys.push(...await Promise.all(list.slice(i, i + 20).map(fill)));
  }
  return { filled: list.filter((_, i) => !whys[i]).map(({ id }) => id),
    left: list.flatMap(({ id, line }, i) =>
      (whys[i] ? [{ id, line, why: whys[i] }] : [])) };
}

// ── The twin of a row that is saved ────────────────────────────────────

/** Two rows are two bookings because somebody said so, on either of them. */
const saidApart = (id, row, otherId, other) =>
  (row.apart || []).includes(otherId) || (other.apart || []).includes(id);

/**
 * The stored rows that may be the booking [row], by few small questions to
 * the database: by its key, and by a fact each rule goes by. A name or a
 * number is asked for as it is typed, in capitals, in small letters, and
 * "Written Like This".
 */
async function nearby(db, row, get) {
  const { service } = row;
  const f = whoIs(service, row);
  const day = sp.DAY[service];
  const spelled = (k, v) => (k === day ? [v] : [...new Set([v,
    v.toUpperCase(), v.toLowerCase(), v.replace(/\s+/g, ""), v.toLowerCase()
      .replace(/(^|\s)\p{L}/gu, (c) => c.toUpperCase())])]);
  const asked = new Map([["key", [keyOf(service, f)]]]);
  for (const [must, rest] of LIKE[service]) {
    // The rarest fact of the rule: a number, a passport, the day, a name.
    const all = [...must, ...rest];
    const one = ["ticketNumber", "confirmationNumber", "passportNumber", "pnr"]
      .find((k) => must.includes(k)) || (f[day] && all.includes(day) ? day
      : "name");
    if (f[one]) asked.set(`fields.${one}`, spelled(one, f[one]));
    // One that says no day.
    if (one === day) asked.set("fields.name", spelled("name", f.name));
  }
  const found = new Map();
  await Promise.all([...asked].flatMap(([path, values]) => values.map(
    async (v) => {
      const snap = await get(db.collection("postingRows")
        .where("service", "==", service).where(path, "==", v));
      for (const d of snap.docs) found.set(d.id, { id: d.id, row: d.data() });
    })));
  return [...found.values()];
}

/**
 * Looks for the twins of the row [id] as it would be saved, [row] being the
 * whole of it, at every save of a good row, posted or not. Answers
 *   { refusal: { error, twins } } while nobody said that they are two
 *     bookings: the words say which rows they are, and nothing is saved;
 *   { patch } otherwise, to save with the row: {} when there is none, else
 *     `apart` and `history` with the name of [who] said it.
 * [different] are the ids a person was shown and said are different bookings.
 * [get] reads a query: in a transaction, `(q) => tx.get(q)`.
 */
async function twinsAtSave(db, { id, row, different = [], who, at,
  get = (q) => q.get() }) {
  const { service } = row;
  const f = whoIs(service, row);
  const twins = (await nearby(db, row, get)).filter((o) => o.id !== id &&
    o.row.state === "imported" && !saidApart(id, row, o.id, o.row))
    .map((o) => ({ ...o, both: agree(LIKE, service, f,
      whoIs(service, o.row, f)) })).filter((o) => o.both)
    .sort((a, b) => posted(b.row) - posted(a.row) ||
      String(a.row.importedAt).localeCompare(String(b.row.importedAt)) ||
      a.row.line - b.row.line);
  const said = new Set(Array.isArray(different) ? different.map(String) : []);
  const open = twins.filter((o) => !said.has(o.id));
  if (open.length) {
    const sure = open.every((o) => o.both.sure);
    return { refusal: { error: `${sure ? "This is the same booking as"
      : "This looks like the booking of"} ${listed(open.slice(0, 3).map((o) =>
      rowWords(o.row)), "and")}. Nothing was saved.`,
    twins: open.map((o) => ({ id: o.id, line: o.row.line || 0,
      source: o.row.source || "", name: clip((o.row.fields || {}).name, 200),
      invoice: posted(o.row) ? o.row.posting.invoice : "",
      agentName: o.row.agentName || "", words: rowWords(o.row) })) } };
  }
  return { patch: twins.length ? apartFrom(row, twins, who, at) : {} };
}

/** What a row keeps when [who] says it is another booking than [others]. */
const apartFrom = (row, others, who, at) => ({
  apart: [...new Set([...(row.apart || []), ...others.map((o) => o.id)])],
  history: sp.withHistory(row, who, at, `A different booking from ${
    listed(others.slice(0, 3).map((o) => rowWords(o.row)), "and")}`) });

module.exports = { SAME, LIKE, ASKED, dayWords, isDay, posted, listed,
  clockTime, factOf, whole, keyOf, whoIs, cameAs, cameKey, cameToo, agree,
  directory, labelOf, telling, sheetRow, whereOf, rowWords, lackingIn,
  saidOf, questionOf, fillIn, fillRows, twinsAtSave, apartFrom };
