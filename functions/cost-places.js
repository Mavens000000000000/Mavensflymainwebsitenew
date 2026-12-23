/**
 * Which service of an invoice each of its vendor costs paid for: the one
 * rule of the server, the same as the console's
 * (lib/data/cost_places.dart). Both are held to one table,
 * tool/rules/fixtures/cost-line-of-bill.json: change the two together.
 *
 * A cost bill (`<invoice>-COST-<n>`) says it in its own text,
 * ` — Line 3: <title>`: by the number the line had that day, and by its
 * title. A bill the Posting Center wrote for a changed cost
 * (`…-COST-E…`) before 22 December 2026, 18:28 in Pakistan, has the title
 * and no number. What stands in the books stays as it is, so it is read:
 *
 *  1. by the title, the longest that fits, for a line taken off the
 *     invoice since moves the later ones up;
 *  2. by the number, where titles are alike or none fits, unless another
 *     standing cost of the same service has that line by its title;
 *  3. without a number, by the bill whose place it took, which still says
 *     its line; of two lines alike else the one that has no cost yet;
 *  4. on an invoice of one service: that service, when it takes such a
 *     cost and has none yet.
 *
 * What cannot be told is a cost of the whole invoice. So is one that says
 * so itself: Costs and vendors, "A cost not listed above".
 */
"use strict";

const SERVICES = ["ticketing", "hotels", "transport", "visas", "umrah",
  "tours"];
/** The services a package is bought in, each from its own vendor. */
const PARTS = ["hotels", "visas", "transport", "ticketing"];
/** Said on a cost entered as belonging to no service of its invoice. */
const WHOLE_INVOICE = "For the whole invoice";

const MARK = "-COST-";
const TAG = / — Line (\d+): /g;
const refOf = (t) => String((t || {}).refNo || "");
const wordsOf = (t) => String((t || {}).description || "");

/** The invoice cost bill [t] is posted against, or "". */
const invoiceOf = (t) => {
  const at = refOf(t).lastIndexOf(MARK);
  return at > 0 ? refOf(t).slice(0, at) : "";
};

/** What stands after `-COST-`: a number, or E and the moment for a cost
 * that was changed in the Posting Center. */
const suffixOf = (t) => refOf(t).slice(refOf(t).lastIndexOf(MARK) +
  MARK.length);
const fromPostingCenter = (t) => suffixOf(t).startsWith("E");
/** Bills in the order they were posted, the changed ones last. */
const inOrder = (a, b) => {
  const n = (t) => (fromPostingCenter(t) ? 2 ** 30
    : /^\d+$/.test(suffixOf(t)) ? Number(suffixOf(t)) : 0);
  return n(a) - n(b) || (refOf(a) < refOf(b) ? -1 : 1);
};

/** The service a cost was entered as, from its cost account, or "". */
const serviceOf = (t) => SERVICES.find((s) =>
  `cos_${s}` === (t || {}).debitAccountId ||
  `cos_${s}` === (t || {}).creditAccountId) || "";

/** The one service a line names in its wording, or "". */
function namedService(title) {
  const t = title.toLowerCase();
  if (t.includes("hotel")) return "hotels";
  if (t.includes("visa")) return "visas";
  if (/transport|ziyarat|transfer/.test(t)) return "transport";
  if (/ticket|flight|airline/.test(t)) return "ticketing";
  return "";
}

/** True when a line of this [title] can take a cost of [service], as the
 * window offers it (costChoicesForLine in the console): the service it
 * names and no other; a package its parts; a line that names nothing its
 * invoice's department [dept], or any. */
function takes(title, dept, service) {
  const named = namedService(title);
  if (named) return service === named;
  const t = title.toLowerCase();
  const tour = t.includes("tour") || dept === "tours";
  if (tour || dept === "umrah" || /package|umrah|hajj/.test(t)) {
    return PARTS.includes(service) || service === (tour ? "tours" : "umrah");
  }
  return SERVICES.includes(dept) ? service === dept
    : SERVICES.includes(service);
}

/** The lines of [titles] that [words] begin with: the longest that fit,
 * for "Umrah visa" also begins "Umrah visa — <name>". */
function titled(titles, words) {
  const said = `${words} — `;
  const fits = titles.map((x) => {
    const t = String(x || "").trim();
    return t && said.startsWith(`${t} — `) ? t.length : 0;
  });
  const most = Math.max(0, ...fits);
  return most ? fits.flatMap((n, i) => (n === most ? [i] : [])) : [];
}

/** True when cost bill [t] says by its own words alone which of the lines
 * [titles] it is for: no other bill of the invoice can change that. */
const namesItsLine = (titles, t) => {
  const tags = [...wordsOf(t).matchAll(TAG)];
  return tags.length > 0 && tags.every((m) =>
    titled(titles, wordsOf(t).slice(m.index + m[0].length)).length === 1);
};

/** Every cost bill of each invoice, by its number, with whether it stands:
 * not voided, and not cancelled by its reversal (one that waits for
 * approval counts as done, a voided one brings the bill back). The bills
 * that are out stay in the list: they say where the one that took their
 * place belongs. */
function costsByInvoice(txns) {
  const out = new Set();
  for (const t of txns) {
    if (t.voucher === "journal" && t.voided !== true &&
        refOf(t).endsWith("-REV")) out.add(refOf(t));
  }
  const by = new Map();
  for (const t of txns) {
    const number = t.voucher === "bill" ? invoiceOf(t) : "";
    if (!number) continue;
    if (!by.has(number)) by.set(number, []);
    by.get(number).push({ t,
      stands: t.voided !== true && !out.has(`${refOf(t)}-REV`) });
  }
  return by;
}

/**
 * The lines (from 0) each of [costs] is for, by its reference; an empty
 * list for a cost of the whole invoice. [titles] are the lines of the
 * invoice as they stand now, [dept] its department, and [costs] all its
 * cost bills as costsByInvoice gives them.
 */
function costPlaces(titles, dept, costs) {
  const list = [...costs].sort((a, b) => inOrder(a.t, b.t));

  /** The bill whose place [t], which names no line, took, or null. */
  const before = (t) => {
    if (fromPostingCenter(t)) {
      // The Posting Center voids the old bill and writes the new one at
      // one moment.
      const at = String(t.createdAt || "");
      const gone = list.filter(({ t: o }) => at && o !== t &&
        o.voided === true && String(o.voidedAt || "") === at);
      return gone.length === 1 ? gone[0].t : null;
    }
    // Corrected in Costs and vendors, which writes the bill it replaces. A
    // cost it showed on a service was put on none on purpose.
    const ref = String(t.replacesRef || "");
    const old = ref && (list.find(({ t: o }) => refOf(o) === ref) || {}).t;
    return old && old !== t && !wordsOf(old).match(TAG) &&
      !wordsOf(old).includes(` — ${WHOLE_INVOICE}`) ? old : null;
  };

  /** What [t] says: lines it names by their [title], [alike] ones among
   * which nothing tells it, and lines it names by the [number] alone. */
  const says = (t, asked = []) => {
    const said = { title: [], alike: [], number: [] };
    const words = wordsOf(t);
    const tags = [...words.matchAll(TAG)];
    for (const m of tags) {
      const n = Number(m[1]) - 1;
      const fit = titled(titles, words.slice(m.index + m[0].length));
      if (fit.length === 1) said.title.push(fit[0]);
      else if (fit.includes(n)) said.title.push(n);
      else if (fit.length) said.alike.push(fit);
      else if (n >= 0 && n < titles.length) said.number.push(n);
    }
    if (tags.length || words.includes(` — ${WHOLE_INVOICE}`)) return said;
    // `Cost of invoice <number> — <title> — <vendor> — …`
    const at = words.indexOf(" — ");
    const fit = fromPostingCenter(t) && at >= 0
      ? titled(titles, words.slice(at + 3)) : [];
    if (fit.length === 1) return { ...said, title: fit };
    const old = asked.includes(t) ? null : before(t);
    const was = old ? says(old, [...asked, t]) : said;
    if (!fit.length) return was;
    const same = [...was.title, ...was.number].filter((i) => fit.includes(i));
    return same.length ? { ...said, title: same.slice(0, 1) }
      : { ...said, alike: [fit] };
  };

  const bills = list.map(({ t, stands }) => ({ t, stands,
    service: serviceOf(t), said: says(t), on: new Set() }));
  /** Another standing cost of the kind of [b] is on [line]. */
  const taken = (line, b) => bills.some((x) => x !== b && x.stands &&
    x.service === b.service && x.on.has(line));

  for (const b of bills) b.said.title.forEach((i) => b.on.add(i));
  for (const b of bills) {
    for (const fit of b.said.alike) {
      const free = fit.find((i) => !b.on.has(i) &&
        !(b.stands && taken(i, b)));
      if (free !== undefined) b.on.add(free);
    }
  }
  const byNumber = bills.map((b) => b.said.number
    .filter((i) => !(b.stands && taken(i, b))));
  bills.forEach((b, k) => byNumber[k].forEach((i) => b.on.add(i)));
  if (titles.length === 1) {
    for (const b of bills) {
      if (b.on.size || wordsOf(b.t).includes(` — ${WHOLE_INVOICE}`)) continue;
      // What the Posting Center posts is always the cost of a service.
      if (!fromPostingCenter(b.t) &&
          !takes(String(titles[0] || ""), dept, b.service)) continue;
      if (!(b.stands && taken(0, b))) b.on.add(0);
    }
  }
  return new Map(bills.map((b) =>
    [refOf(b.t), [...b.on].sort((x, y) => x - y)]));
}

/**
 * How [invoice] stands with its [costs] (costsByInvoice): the lines each
 * bill is for ([on]), the lines (from 0) no standing cost is for
 * ([noCost]) and the standing costs of the whole invoice ([whole]).
 */
function invoiceCosts(invoice, costs = []) {
  const items = Array.isArray((invoice || {}).items) ? invoice.items : [];
  const on = costPlaces(items.map((x) => (x || {}).title),
    String((invoice || {}).dept || ""), costs);
  const done = new Set();
  const whole = [];
  for (const { t, stands } of costs) {
    if (!stands) continue;
    const at = on.get(refOf(t));
    if (at.length) at.forEach((i) => done.add(i)); else whole.push(t);
  }
  return { on, whole,
    noCost: items.map((_, i) => i).filter((i) => !done.has(i)) };
}

module.exports = { WHOLE_INVOICE, costsByInvoice, costPlaces, invoiceCosts,
  invoiceOf, namesItsLine };
