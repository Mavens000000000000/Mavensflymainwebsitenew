/**
 * The basic import of the Posting Center (owner, 22 Dec): a sheet of
 * travellers, tickets, stays or transfers goes in, and nothing on it is
 * lost without a word.
 *
 *  - whose account each agent name on the sheet means, and who said so;
 *  - the columns nobody reads, how its dates were read, and what looks
 *    wrong without being an error;
 *  - which of its rows are stored already, under the identity a row has
 *    now or the one it had until 22 December.
 *
 * It never works out a price and never creates an account, and a name it
 * does not know stops nothing. What was chosen by hand is remembered in
 * `postingSettings/importMap`. No Firestore rule opens that collection:
 * only the API server reads and writes it.
 */
"use strict";

const sp = require("./service-posting.js");
const tw = require("./posting-twins.js");
const { companyToday, datesOf } = require("./visa-travel.js");

const { NOTHING, clip, flat, norm } = sp;
const { clockTime, dayWords, posted, whereOf } = tw;
const cell = (line, i) => (i == null || !Array.isArray(line) ? ""
  : clip(line[i], 200));
/** [list] by what [keyOf] gives for each; "" is no key. */
const grouped = (list, keyOf) => list.reduce((by, x) => {
  const k = keyOf(x);
  return k ? by.set(k, [...(by.get(k) || []), x]) : by;
}, new Map());

// ── The sheet ──────────────────────────────────────────────────────────

/**
 * The headings only the CEO's Full detail sheet has. Two of them on a
 * sheet, and the basic import does not take it: it would read none of its
 * prices, or a price in riyals as rupees.
 */
const CEO_HEADINGS = ["Agent account", "Selling rate", "Selling currency",
  "Selling ROE", "Selling basis", "Selling total (check)", "Vendor account",
  "Cost rate", "Cost currency", "Cost ROE", "Cost basis",
  "Cost total (check)", "ROE reason"];
const CEO_SHEET = "This looks like the CEO's Full detail sheet. The basic " +
  "import reads only the rupee Sale amount. Import it from the CEO's door, " +
  "or remove the money columns.";
const ceoKeys = new Set(CEO_HEADINGS.map(norm));
/** How many of the CEO's own headings stand in the heading row [head]. */
const ceoHeadings = (head) => new Set((Array.isArray(head) ? head : [])
  .map(norm).filter((h) => ceoKeys.has(h))).size;

/** What a column that says the currency of the sale amount is called. */
const CURRENCY = /^(sale|selling|rate|price|amount|fare)?(currency|currencycode|ccy|curr?)(pkr|sar|usd|aed|eur|gbp|or)*$/;

/** The money the cell [raw] says: "" for nothing, "PKR", "SAR", its words. */
function moneySaid(raw) {
  const v = clip(raw, 20);
  // A number is a rate of exchange, not the name of a currency.
  if (NOTHING.test(v) || !Number.isNaN(Number(v))) return "";
  return sp.currencyIn(v) || v;
}

/** A, B, … Z, AA: the column [i] as Excel names it. */
const letters = (i) => (i > 25 ? letters(Math.floor(i / 26) - 1) : "") +
  String.fromCharCode(65 + (i % 26));

/**
 * The headings of [table] that hold something and are read by nobody. One
 * that is there twice is read once, so the other is named with its column.
 */
function unreadColumns(table, used) {
  const holds = [];
  for (const line of table.slice(1)) {
    (Array.isArray(line) ? line : []).forEach((c, i) => {
      if (!holds[i] && clip(c, 5)) holds[i] = true;
    });
  }
  const read = new Set([...used].map((i) => norm(cell(table[0], i))));
  const out = new Set();
  holds.forEach((_, i) => {
    if (used.has(i)) return;
    const h = cell(table[0], i).slice(0, 60);
    out.add(!h ? `Column ${letters(i)} (no heading)`
      : norm(h) && read.has(norm(h)) ? `${h} (column ${letters(i)})` : h);
  });
  const all = [...out];
  return all.length > 30 ? [...all.slice(0, 29), `${all.length - 29} more`]
    : all;
}

/**
 * One line for each date column that says a day as 01/10/2027: which day
 * that was read as. The example is one that can be read two ways, when the
 * column has one.
 */
function dayFirst(service, table, at) {
  const out = [];
  for (const f of sp.serviceOf(service).fields) {
    if (f.type !== "date" || at[f.key] == null) continue;
    let shown = null;
    for (const line of table.slice(1)) {
      const v = cell(line, at[f.key]);
      const m = /^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2}|\d{4})$/.exec(v);
      const day = m && sp.sheetDate(v);
      if (!day) continue;
      const twoWays = +m[1] < 13 && +m[1] !== +m[2];
      if (!shown || twoWays) shown = { v, day };
      if (twoWays) break;
    }
    if (shown) {
      out.push(`${f.label} read day-first: ${shown.v} = ${
        dayWords(shown.day)}. Not right? Cancel and fix the sheet.`);
    }
  }
  return out;
}

/** "Sale amount is 77 on all 16 rows. Is this a price?" */
function oneAmount(rows) {
  const amounts = rows.map((r) => Number(r.fields.salePkr) || 0)
    .filter((n) => n > 0);
  if (amounts.length < 3 || amounts[0] >= 1000 ||
      amounts.some((n) => n !== amounts[0])) return [];
  return [`Sale amount is ${amounts[0]} on ${amounts.length === rows.length
    ? "all" : `${amounts.length} of`} ${rows.length} rows. Is this a price?`];
}

/** Until 22 December "10" under a date was the 9th of January 1900. */
const dayWas = (raw) => sp.sheetDate(raw, 1) ?? raw;

/**
 * Who a row was until 22 December: the `key` it had when it was a good
 * one, and what it was known by when it failed its checks. Read from the
 * cells as they stand, by the columns that were read then (`facts`).
 */
function identityWas(service, at, line, duplicate) {
  const s = sp.serviceOf(service);
  const fields = s.fields.filter((f) => !f.added);
  const cellOf = (f) => (at[f.key] == null ? ""
    : f.type === "date" ? dayWas(line[at[f.key]]) : line[at[f.key]]);
  const read = sp.cleanRow(service, Object.fromEntries(fields.map((f) =>
    [f.key, cellOf(f)])));
  // Until then a count that could not be read was a 0.
  const now = sp.counted(service, read.fields);
  const facts = Object.fromEntries(fields.map((f) => [f.key, now[f.key]]));
  return { facts, key: read.errors.length ? "" : (s.keyWas || s.key)(facts),
    failed: `failed|${duplicate ? "dup|" : ""}${JSON.stringify(facts)}` };
}

/**
 * Reads a sheet for the basic import: the rows as `parseTable` gives them,
 * each with its notes and with who it `was`, and what the check window says
 * about the whole of it: `unread` columns and `notes`. Refused with an
 * `error` in words like any sheet, and when it is the CEO's own.
 */
function readSheet(service, table) {
  const t = Array.isArray(table) ? table : [];
  if (ceoHeadings(t[0]) > 1) return { ok: false, error: CEO_SHEET };
  const s = sp.serviceOf(service);
  const heads = (Array.isArray(t[0]) ? t[0] : []).map(norm);
  const money = heads.indexOf("currency") >= 0 ? heads.indexOf("currency")
    : heads.findIndex((h) => CURRENCY.test(h));
  // A blank cell in a column that says SAR elsewhere is no word for rupees.
  const other = money < 0 ? "" : t.slice(1).map((line) =>
    moneySaid(cell(line, money))).find((c) => c && c !== "PKR") || "";

  const read = sp.parseTable(service, t, (cells, line) => {
    const notes = [];
    if ("time" in cells) cells.time = clockTime(cells.time);
    const sale = clip(cells.salePkr, 30);
    if (other && sale && sp.money(sale) !== 0) {
      const said = moneySaid(cell(line, money));
      if (said !== "PKR") {
        cells.salePkr = "";
        notes.push(`Sale ${sale} not taken: the Currency column ${said
          ? `says ${said}` : `is empty here and says ${other} on other rows`}.`);
      }
    }
    // A column that was not read until 22 December never fails a row that
    // imported until then: what cannot be read of it is left out.
    for (const f of s.fields) {
      const v = f.added ? clip(cells[f.key], 200) : "";
      if (!v) continue;
      const day = sp.sheetDate(v);
      const before = day && f.key === "returnDate" &&
        sp.sheetDate(cells.travelDate) > day;
      if (day && !before) continue;
      cells[f.key] = "";
      notes.push(before
        ? `${f.label} ${dayWords(day)} is before the travel date, so it was ` +
          "not taken; fill in later."
        : `${f.label} "${v}" not read; fill in later.`);
    }
    return notes;
  });
  if (!read.ok) return read;

  const { at } = read;
  const rows = read.rows.map((r) => ({ ...r,
    was: identityWas(service, at, t[r.line - 1], r.duplicate) }));
  const used = new Set([...Object.values(at), money]);
  // Only a number of nights can be held against the dates.
  if (service === "hotel" && at.nights != null &&
      !t.slice(1).some((line) => /\d/.test(cell(line, at.nights)))) {
    used.delete(at.nights);
  }
  const noDates = service !== "hotel" ? []
    : [["checkIn", "Check-in"], ["checkOut", "Check-out"]]
      .filter(([k]) => at[k] == null).map(([, label]) => label);
  return { ok: true, rows, columns: read.columns, unread: unreadColumns(t, used),
    notes: [...dayFirst(service, t, at),
      ...(noDates.length ? [`Your sheet has no ${noDates.join(" or ")} ` +
        "column: these rows can be priced only as a total until the dates " +
        "are filled in."] : []),
      ...oneAmount(rows)] };
}

// ── Rows that are stored already ───────────────────────────────────────

/**
 * The stored rows of a service, [docs] being [{ id, row }], to find the one
 * a row of a sheet is: by who it is, by who it was when it came in, by the
 * identity rows had until 22 December, and, for one that failed its checks,
 * by all it says. A row that was corrected since is still the one its sheet
 * made, so the same sheet never makes it twice; but it does not answer for
 * the person who really holds the number it was typed with. `loose`: only one
 * of the two says the day, and they are taken for one booking.
 */
function storedRows(service, docs) {
  const s = sp.serviceOf(service);
  const day = sp.DAY[service];
  const byId = new Map();
  const by = new Map();
  const file = (kind, key, x) => key &&
    by.set(`${kind}|${key}`, [...(by.get(`${kind}|${key}`) || []), x]);
  const add = (id, row) => {
    const x = { id, row };
    byId.set(id, x);
    for (const c of Array.isArray(row.came) ? row.came : []) {
      file("came", tw.cameKey(service, c), x);
    }
    if (row.state === "imported") file("key", row.key, x);
  };
  for (const d of docs) add(d.id, d.row || {});
  /** The rows of [key] that are the booking [r], now or as it came in. */
  const under = (key, r) => {
    if (!key) return [];
    const x = byId.get(sp.rowId(service, key));
    const corrected = !!x && !!x.row.key && x.row.key !== key;
    const facts = [r.fields, r.was.facts];
    const now = [...(x && !corrected ? [x] : []),
      ...(by.get(`key|${key}`) || [])].filter((y) =>
      facts.some((f) => !sp.isApart(service, y.row, f)));
    // Without `came` its name has to say so, or the name is in the key.
    const name = flat(r.fields.name);
    const his = corrected && !x.row.came &&
      (flat((x.row.fields || {}).name) === name || flat(key).includes(name));
    return [...now, ...(his ? [x] : [])];
  };
  /** The id a row of a sheet is stored under. */
  const idOf = (r) => (r.key && !r.duplicate
    ? sp.freeId(service, r.fields, (id) => byId.has(id))
    : sp.rowId(service, r.was.failed));
  const isLoose = (x, r) => !!s.apart && !r.fields[day] !==
    !(service === "visa" ? datesOf(x.row).departure
      : (x.row.fields || {})[day]);
  const find = (r) => {
    const failed = byId.get(sp.rowId(service, r.was.failed));
    // A row that is in the file twice is not the row it repeats.
    const came = r.duplicate || !r.key ? []
      : by.get(`came|${tw.cameKey(service, r.fields)}`) || [];
    const all = r.duplicate ? [] : [...under(r.key, r),
      ...(r.was.key === r.key ? [] : under(r.was.key, r).filter((x) =>
        !s.sameWas || s.sameWas(x.row.fields || {}, r.fields)))];
    const good = (list) => list.find((x) => posted(x.row)) ||
      list.find((x) => x.row.state === "imported");
    const own = good([...came, ...all.filter((x) => !isLoose(x, r))]);
    const loose = own ? null : good(all);
    return own || (loose && { ...loose, loose: true }) ||
      [...(failed ? [failed] : []), ...came, ...all][0] || null;
  };
  return { add, find, idOf };
}

/**
 * A visa is one trip, so the same passport on another travel date comes in as
 * a second visa. Which one the first is, is said on it: [docs] are the stored
 * rows, and the rows of a sheet are added as they come.
 */
function samePassport(service, docs) {
  const by = new Map(); // passport -> the rows it stands on
  const add = (id, row) => {
    const of = flat((row.fields || {}).passportNumber);
    if (service !== "visa" || row.state !== "imported" || !of) return;
    by.set(of, [...(by.get(of) || []), { id, row, date: datesOf(row).departure }]);
  };
  for (const d of docs) add(d.id, d.row || {});
  /** [own] is the stored row that this one completes: no other visa. */
  return { add, note: ({ fields: f }, own = "") => {
    const [other] = (by.get(flat(f.passportNumber)) || [])
      .filter(({ id }) => id !== own).sort((a, b) =>
        posted(b.row) - posted(a.row) || (a.date < b.date ? 1 : -1));
    if (!other) return [];
    const { row, date } = other;
    const type = sp.visaKind(row.fields.visaType);
    return [`Same passport as ${whereOf(row)}, ${type === sp.visaKind(f.visaType)
      ? "" : `${clip(row.fields.visaType, 40)}, `}${date
      ? `travel ${dayWords(date)}` : "no travel date"}.`];
  } };
}

/**
 * Two trips of one pilgrim are told apart by their travel dates. When one
 * of them has none, only the package is left to go by: another spelling of
 * it, or a date filled in since, makes him two. That may be right, and the
 * check window asks.
 */
function secondTrips(service, docs) {
  const by = new Map(); // passport -> { last, undated }: his rows, in words
  const add = (row) => {
    const f = row.fields || {};
    if (service !== "umrah" || row.state !== "imported" ||
        !f.passportNumber) return;
    const words = `${clip(f.package, 60)}, ${f.travelDate
      ? dayWords(f.travelDate) : "no travel date"}`;
    const { undated } = by.get(f.passportNumber) || {};
    by.set(f.passportNumber, { last: words,
      undated: f.travelDate ? undated : words });
  };
  for (const d of docs) add(d.row || {});
  return { add, note: ({ fields: f }) => {
    const his = by.get(f.passportNumber) || {};
    const other = f.travelDate ? his.undated : his.last;
    return other ? [`This passport is on another row already (${other}). ` +
      "Is this a second trip?"] : [];
  } };
}

/**
 * The guests of a group share one confirmation number, and so does one guest
 * whose name is written another way on the next sheet. Only a person can say
 * which it is: [docs] are the rows stored before this sheet.
 */
function groupGuests(service, docs) {
  const by = new Map(); // confirmation number -> a guest it stands on
  for (const { row } of service === "hotel" ? docs : []) {
    const f = (row || {}).fields || {};
    const code = flat(f.confirmationNumber);
    if (!code || row.state !== "imported") continue;
    by.set(code, `${clip(f.name, 60)}${posted(row)
      ? `, posted on ${row.posting.invoice}` : ""}`);
  }
  return { note: ({ fields: f }) => {
    const other = by.get(flat(f.confirmationNumber));
    return other ? [`Confirmation number ${clip(f.confirmationNumber, 40)} ` +
      `is on another row already (${other}). Is this another guest?`] : [];
  } };
}

// ── Whose account a name means ─────────────────────────────────────────

/** A name as the sheet writes it, as it is asked for and remembered. */
const keyOf = (sheet) => clip(sheet, 200).toLowerCase();

/** An account's code as it is compared: "AG-0007" and "ag 7" are one. */
function codeKey(raw) {
  const m = /^([a-z]{2})[\s-]*0*(\d{1,9})$/i.exec(clip(raw, 40));
  return m ? `${m[1].toUpperCase()}${m[2]}` : flat(raw);
}
const plain = (v) => flat(String(v).replace(/[^\p{L}\p{N}]+/gu, " "));
/** The day in Lahore of the moment [at]; "" when it is none. */
const dayOf = (at) => (Number.isNaN(Date.parse(at)) ? ""
  : companyToday(Date.parse(at)));

/**
 * Finds which of [parties] a name on a sheet means: by its code, else by
 * its exact name, else as somebody chose before ([remembered], from
 * [readMemory]; that may be one of [others] too). Two accounts of one name
 * are never guessed between: they are `several`. Answers { party, how, by,
 * at, several }, `party` null and `how` "" when nobody knows.
 */
function accountFinder(parties, remembered = [], others = []) {
  const byId = new Map([...others, ...parties].map((p) => [p.id, p]));
  const codes = grouped(parties, (p) => codeKey(p.code));
  const names = grouped(parties, (p) => flat(p.name));
  const kept = new Map(remembered.map((m) => [m.key, m]));
  const only = (list) => (list && list.length === 1 ? list[0] : null);
  /** "Test Tours One · AG-0007": the code beside the account's own name. */
  const beside = (sheet) => {
    const m = /(?:^|[^a-z0-9])([a-z]{2}[\s-]*\d{1,9})(?![a-z0-9])/i.exec(sheet);
    const p = m && only(codes.get(codeKey(m[1])));
    return p && plain(sheet.replace(m[1], " ")) === plain(p.name) ? p : null;
  };
  return (raw) => {
    const sheet = clip(raw, 200);
    const is = (party, how) => ({ party, how, by: "", at: "", several: [] });
    const coded = only(codes.get(codeKey(sheet))) || beside(sheet);
    if (coded) return is(coded, "code");
    const named = names.get(flat(sheet)) || [];
    if (named.length === 1) return is(named[0], "name");
    const m = kept.get(keyOf(sheet));
    const party = m && byId.get(m.id);
    return party ? { ...is(party, "remembered"), by: m.byName || m.by || "",
      at: dayOf(m.at) } : { ...is(null, ""), several: named };
  };
}

/** What somebody chose for the names of a sheet: Map of key to account id. */
function choicesOf(raw) {
  const given = raw && typeof raw === "object" && !Array.isArray(raw)
    ? Object.entries(raw) : [];
  return new Map(given.map(([k, id]) => [keyOf(k), clip(id, 80)]));
}

/** True when one of [names] was chosen to mean an account not in [parties]. */
function namesOthers(names, { parties, remembered, choices }) {
  const known = new Set(parties.map((p) => p.id));
  const chosen = new Map([...remembered.map((m) => [m.key, m.id]), ...choices]);
  return names.some((n) => {
    const id = chosen.get(keyOf(n));
    return !!id && !known.has(id);
  });
}

/**
 * Every different name in [names] (one for each row, "" for none) with the
 * account it means: Map of key to { sheet, key, rows, party, how, by, at },
 * in the order of the sheet. A choice ([choices], see [choicesOf]) goes
 * before what [find] says, and is only called one when it says something
 * else.
 */
function accountsNamed(names, { find, parties, choices = new Map() }) {
  const byId = new Map(parties.map((p) => [p.id, p]));
  const out = new Map();
  for (const name of names) {
    const sheet = clip(name, 200);
    const key = keyOf(sheet);
    if (!key) continue;
    if (!out.has(key)) {
      let a = find(sheet);
      const id = choices.get(key);
      if (id === "" || (id && (a.party || {}).id !== id)) {
        a = { party: byId.get(id) || null, how: id ? "chosen" : "none",
          by: "", at: "", several: [] };
      }
      out.set(key, { sheet, key, rows: 0, ...a });
    }
    out.get(key).rows++;
  }
  return out;
}

/** One name of a sheet as the check window is told of it. */
const publicAccount = ({ sheet, key, rows, party, how, by, at }) => ({
  sheet, key, rows, agentId: party ? party.id : "",
  agentName: party ? party.name : "", code: party ? party.code : "", how, by,
  at });

/** Why an account of that very name was not taken: there is another. */
const severalNotes = (accounts) => [...accounts.values()]
  .filter((a) => a.several.length > 1).map((a) =>
    `${a.several.length} accounts are called "${a.sheet}" (${a.several
      .map((p) => p.code || "no code").sort().join(", ")}). Choose the ` +
      "right one.");

// ── What is remembered ─────────────────────────────────────────────────

/** One document holds what is remembered: so many of a kind, so many bytes. */
const MAX_KEPT = 1500;
const MAX_BYTES = 400000;
const importMap = (db) => db.collection("postingSettings").doc("importMap");
const listOf = (v) => (Array.isArray(v) ? v : []);
/** The whole ones among the stored choices [v]; a damaged one is no choice. */
const wholeOf = (v) => listOf(v).filter((m) => m && m.key && m.id);

/** What names were chosen to mean before: { agents, vendors }. */
async function readMemory(db) {
  const d = (await importMap(db).get()).data() || {};
  return { agents: wholeOf(d.agents), vendors: wholeOf(d.vendors) };
}

/** [list] without its oldest that are not the CEO's, until it fits. */
function fitting(list) {
  const bytes = (m) => Buffer.byteLength(JSON.stringify(m)) + 1;
  const all = [...list];
  let size = all.reduce((n, m) => n + bytes(m), 0);
  while (all.length > MAX_KEPT || size > MAX_BYTES) {
    const [gone] = all.splice(Math.max(0, all.findIndex((m) => !m.ceo)), 1);
    size -= bytes(gone);
  }
  return all;
}

/**
 * Remembers what was just chosen by hand: [chosen] is { agents, vendors },
 * each [{ key, sheet, party }]. What the CEO chose is changed by the CEO
 * alone; a later choice of anybody else's replaces it otherwise. Answers
 * how many were written.
 */
function remember(db, who, at, chosen) {
  const given = ["agents", "vendors"].map((k) => [k, listOf(chosen[k])]);
  if (!given.some(([, list]) => list.length)) return Promise.resolve(0);
  return db.runTransaction(async (tx) => {
    const was = (await tx.get(importMap(db))).data() || {};
    const next = { ...was };
    let written = 0;
    for (const [kind, list] of given) {
      const kept = new Map(wholeOf(was[kind]).map((m) => [m.key, m]));
      for (const { key, sheet, party } of list) {
        const old = kept.get(key);
        if (old && ((old.ceo && !who.owner) || old.id === party.id)) continue;
        // Taken out first, so that the newest stands last.
        kept.delete(key);
        kept.set(key, { key, sheet, id: party.id, name: party.name,
          by: who.email, byName: who.name, at, ceo: who.owner === true });
        written++;
      }
      next[kind] = fitting(kept.values());
    }
    if (written) tx.set(importMap(db), next);
    return written;
  });
}

// ── The import ─────────────────────────────────────────────────────────

/**
 * What a traveller is hardly called: every name the [agents] go by, on
 * file, on this sheet ([accounts]) or on an earlier one ([remembered]).
 */
const agencyNames = (agents, accounts, remembered) => new Set([
  ...agents.flatMap((a) => [a.name, a.company, a.code]),
  ...[...accounts.values()].filter((a) => a.party).map((a) => a.sheet),
  ...remembered.map((m) => m.sheet || m.key)].map(flat).filter(Boolean));

/**
 * What becomes of the rows of [sheet] (see [readSheet]) beside the stored
 * rows [docs]: `count` and `rows` for the check window and, for a real
 * import, `writes`: [[id, data]]. [accounts] are the names on the sheet
 * ([accountsNamed]), [agencies] those a traveller is hardly called
 * ([agencyNames]). Nothing is read or written here.
 *
 * A row that may be a booking which is there already, only one of the two
 * saying more, is a question (`like`, see posting-twins.js): it is not stored
 * until [answers] says, by the row's line, that it is "new", or "fill": the
 * stored one gets what it lacks. Those are the `fills`, for `fillRows` after
 * the writes. Two rows of one sheet are two bookings, as whoever wrote it
 * wrote them.
 */
function importRows({ service, sheet, docs, accounts, agencies, who, at,
  batch, source, answers }) {
  const stored = storedRows(service, docs);
  const known = tw.directory(service, tw.LIKE);
  for (const { id, row } of docs) {
    if ((row || {}).state === "imported") known.add({ id, row });
  }
  /** What was said of the row [r] that may be one of [docs]. */
  const said = (r, docs) => {
    const a = answers && typeof answers === "object" &&
      Object.prototype.hasOwnProperty.call(answers, r.line)
      ? answers[r.line] : "";
    return a === docs[0].id ? "fill" : a === "fill" || a === "new" ||
      docs.slice(0, 5).some((d) => d.id === a) ? a : "";
  };
  /** The bookings that are there and may be the good row [r], best first. */
  const likeFor = (r, old) => {
    if (old && !(old.loose && r.fields[sp.DAY[service]])) return [];
    const f = tw.whole(service, r.fields);
    const now = known.alike(f).sort((a, b) =>
      b.n - a.n || posted(b.doc.row) - posted(a.doc.row)).map((x) => x.doc);
    // One that said so when it came in, and was corrected since.
    return [...new Set([...now, ...known.was(f)])];
  };
  const trips = secondTrips(service, docs);
  const group = groupGuests(service, docs);
  const visas = samePassport(service, docs);
  const [nameField] = sp.serviceOf(service).fields;
  const count = { total: sheet.rows.length, valid: 0, invalid: 0,
    duplicates: 0 };
  const also = (what) => { count[what] = (count[what] || 0) + 1; };
  const rows = [];
  const writes = [];
  const fills = [];
  /** What is said of a row whose booking is there. */
  const there = (row) => (posted(row)
    ? `Already imported and posted (${row.posting.invoice}).`
    : row.state === "imported" ? "Already imported."
      : "Already imported, and still failed.");
  for (const r of sheet.rows) {
    const errors = [...r.errors];
    if (r.duplicate) errors.push("This row is in the file twice.");
    const state = errors.length ? "failed" : "imported";
    const { party } = accounts.get(keyOf(r.fields.agent)) || {};
    const old = stored.find(r);
    const others = state === "imported" ? likeFor(r, old) : [];
    const like = others.length
      ? tw.questionOf(others, r.fields, said(r, others)) : null;
    let already = old ? there(old.row) : "";
    if (like && like.answer === "new") already = "";
    else if (like) {
      const doc = others.find((d) => d.id === like.answer) || others[0];
      const done = !like.answer ? {} : tw.fillIn(doc.row, r.fields,
        { who, at, party, from: tw.sheetRow({ line: r.line, source }) });
      if (done.error) {
        like.answer = "";
        like.words += ` It cannot be filled in: ${done.error}`;
      }
      if (!like.answer) {
        already = like.words;
        also("asked");
      } else {
        already = !done.fills ? there(doc.row)
          : `Fills in ${tw.sheetRow(doc.row)}.`;
        also("filled");
        fills.push({ id: doc.id, line: r.line, fields: r.fields,
          fills: done.fills, party: party || null });
        // The next rows of the sheet are held against what it says now.
        doc.row = { ...doc.row, ...done.patch };
        known.add(doc);
        stored.add(doc.id, doc.row);
      }
    }
    // Nothing is done with a row that is stored: nothing is said of it.
    const notes = already ? [] : [...r.notes,
      ...(agencies.has(flat(r.fields.name)) ? [`${nameField.label} is an ` +
        "agent's name. Is this the traveller?"] : []),
      ...(state === "imported" ? [...(like ? [] : trips.note(r)),
        ...group.note(r), ...visas.note(r)] : [])];
    if (already) count.duplicates++;
    else if (errors.length) count.invalid++;
    else count.valid++;
    rows.push({ line: r.line, fields: sp.counted(service, r.fields), errors,
      already, agentName: party ? party.name : "", notes,
      ...(like ? { like } : {}),
      unread: sp.unreadOf({ service, fields: r.fields, notes: r.notes }) });
    if (already) continue;
    const mine = party && state === "imported";
    const row = { service, batch, line: r.line, key: r.key, fields: r.fields,
      errors, notes, state, source,
      ...(state === "imported" ? { came: [tw.cameAs(service, r.fields)] } : {}),
      agentId: mine ? party.id : "", agentName: mine ? party.name : "",
      ...(mine ? { allocatedBy: who.email, allocatedAt: at } : {}),
      importedBy: who.email, importedAt: at, posting: null,
      ...(like ? tw.apartFrom({}, others, who, at) : {}) };
    const id = stored.idOf(r);
    // The next rows of the sheet are held against this one too.
    stored.add(id, row);
    trips.add(row);
    visas.add(id, row);
    writes.push([id, row]);
  }
  return { count, rows, writes, fills };
}

/**
 * What is still worth saying of a row as the board has it: that the
 * sheet's price was not taken is settled once the row has a price.
 */
const notesNow = ({ notes, fields }) => notes.filter((n) =>
  !(Number(fields.salePkr) > 0 && String(n).startsWith("Sale ")));

module.exports = { CEO_HEADINGS, CEO_SHEET, ceoHeadings, readSheet, clockTime,
  unreadColumns, dayFirst, groupGuests, samePassport, whereOf,
  dayWords, storedRows, keyOf, codeKey, accountFinder, choicesOf, namesOthers,
  accountsNamed, publicAccount, severalNotes, readMemory, remember,
  agencyNames, importRows, notesNow };
