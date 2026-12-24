/**
 * Which service of an invoice each of its vendor costs paid for: the one
 * rule of the server, the same as the console's
 * (lib/data/cost_places.dart). Both are held to one table,
 * tool/rules/fixtures/cost-line-of-bill.json: change the two together.
 *
 * A cost bill (`<invoice>-COST-<n>`) says it in its own text,
 * ` — Line 3: <title>`: by the number and by the title the line had that
 * day. A bill the Posting Center wrote for a changed cost (`…-COST-E…`)
 * before 22 December 2026, 18:28 in Pakistan, has the title alone; the
 * bill whose place it took still says the number. What stands in the books
 * stays as it is, so it is read, on an invoice that may have changed since:
 * a title is typed over (the name of a traveller, another room), and a line
 * taken off moves the later ones up. A cost is for the first of these that
 * no other standing cost of its service has:
 *
 *  1. the line with its number and its title;
 *  2. a line with its title, unless the line with its number says the same
 *     title and more: then a name was typed into that one;
 *  3. the line with its number, when that takes such a cost;
 *  4. a line with its title after all.
 *
 * When another cost has each of them, two costs stand on one line. A title
 * that is nowhere, and a number whose line takes no such cost or has its
 * own by its title: that service is not on the invoice any more.
 *
 * A cost that names no line is, on an invoice of one service, for that
 * service, when it takes such a cost and has none yet. Every other is a
 * cost of the whole invoice: it says so itself (Costs and vendors, "A cost
 * not listed above"), or nothing tells its service.
 */
"use strict";

const SERVICES = ["ticketing", "hotels", "transport", "visas", "umrah",
  "tours"];
/** The services a package is bought in, each from its own vendor. */
const PARTS = ["hotels", "visas", "transport", "ticketing"];
/** Those of a complete package. */
const PACKAGES = ["umrah", "tours"];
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
 * [titles] it is for: by the number of the one line that has its title. No
 * other bill of the invoice can change that. */
const namesItsLine = (titles, t) => {
  const tags = [...wordsOf(t).matchAll(TAG)];
  return tags.length > 0 && tags.every((m) => {
    const fit = titled(titles, wordsOf(t).slice(m.index + m[0].length));
    return fit.length === 1 && fit[0] === Number(m[1]) - 1;
  });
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

  /** The lines [t] names, each by its number ([n], from 0; -1 when that is
   * not known) and by the [words] its title begins. */
  const says = (t, asked = []) => {
    const words = wordsOf(t);
    const tags = [...words.matchAll(TAG)];
    if (tags.length) {
      return tags.map((m) => ({ n: Number(m[1]) - 1,
        words: words.slice(m.index + m[0].length) }));
    }
    if (words.includes(` — ${WHOLE_INVOICE}`)) return [];
    const old = asked.includes(t) ? null : before(t);
    const was = old ? says(old, [...asked, t]) : [];
    // `Cost of invoice <number> — <title> — <vendor> — …`
    const at = words.indexOf(" — ");
    const own = fromPostingCenter(t) && at >= 0 ? words.slice(at + 3) : "";
    const fit = titled(titles, own);
    if (!fit.length) return was;
    const same = was.find((c) => fit.includes(c.n)) ||
      (was.length === 1 ? was[0] : { n: -1 });
    return [{ n: same.n, words: own }];
  };

  const title = (i) => String(titles[i] || "").trim();
  /** The line with the number of [c], or -1 when there is none or it takes
   * no such cost: neither one of the cost account of its bill nor of the
   * service its words name. A bill that tells neither says the number. */
  const ownLine = ({ b, n, words }) => {
    if (n < 0 || n >= titles.length) return -1;
    const kinds = [b.service, namedService(words.split(" — ")[0])]
      .filter(Boolean);
    return !kinds.length || kinds.some((s) => takes(title(n), dept, s))
      ? n : -1;
  };

  // What every bill names, and the line it is for; one that names none
  // stands here once.
  const named = list.flatMap(({ t, stands }) => {
    const b = { t, stands, service: serviceOf(t),
      mute: !wordsOf(t).match(TAG) };
    const all = says(t);
    return (all.length ? all : [{ n: -1, words: "" }]).map((c) => {
      const fit = titled(titles, c.words);
      const own = ownLine({ ...c, b });
      return { b, n: c.n, fit, own, line: -1, byTitle: false,
        // A name was typed into its line: that says its title and more.
        typedOn: own >= 0 && fit.length > 0 && !fit.includes(own) &&
          title(own).includes(title(fit[0])) };
    });
  });
  /** The other standing costs of the service of [c] on [line]. One that
   * says the same number is no other: it took the place of [c], which was
   * cancelled; or one of the two does not say it itself, and Costs and
   * vendors, which did not show that one, asked for the cost again. */
  const others = (line, c) => named.filter((x) => x !== c &&
    x.line === line && (x.b === c.b || (x.b.stands &&
      x.b.service === c.b.service && !(x.n >= 0 && x.n === c.n &&
        (!c.b.stands || x.b.mute || c.b.mute)))));
  /** No other standing cost of the service of [c] has [line]. */
  const free = (line, c) => !others(line, c).length;
  /** Gives every cost that has no line yet the one [of] says, if any. */
  const give = (of, byTitle = true) => {
    for (const c of named) {
      if (c.line >= 0) continue;
      const line = of(c);
      if (line >= 0) Object.assign(c, { line, byTitle });
    }
  };
  const alike = (c) => {
    const i = c.fit.find((x) => free(x, c));
    return i === undefined ? -1 : i;
  };
  give((c) => (c.fit.includes(c.n) && free(c.n, c) ? c.n : -1));
  give((c) => (c.typedOn ? -1 : alike(c)));
  give((c) => (c.own >= 0 && free(c.own, c) ? c.own : -1), false);
  give(alike);
  // Another cost has each of them.
  give((c) => (c.typedOn || c.fit.includes(c.n) ? c.n
    : c.fit.length ? c.fit[0]
      : others(c.own, c).some((x) => x.byTitle) ? -1 : c.own), false);
  if (titles.length === 1) {
    for (const c of named) {
      if (c.line >= 0 || c.n >= 0 ||
          wordsOf(c.b.t).includes(` — ${WHOLE_INVOICE}`)) continue;
      // What the Posting Center posts is always the cost of a service.
      if (!fromPostingCenter(c.b.t) &&
          !takes(title(0), dept, c.b.service)) continue;
      if (free(0, c)) c.line = 0;
    }
  }
  const on = new Map(list.map(({ t }) => [refOf(t), new Set()]));
  for (const c of named) if (c.line >= 0) on.get(refOf(c.b.t)).add(c.line);
  return new Map([...on].map(([ref, at]) =>
    [ref, [...at].sort((x, y) => x - y)]));
}

const titlesOf = (invoice) => (Array.isArray((invoice || {}).items)
  ? invoice.items : []).map((x) => (x || {}).title);

/**
 * How [invoice] stands with its [costs] (costsByInvoice): the lines each
 * bill is for ([on]), the lines (from 0) no standing cost is for
 * ([noCost]) and the standing costs of the whole invoice ([whole]).
 */
function invoiceCosts(invoice, costs = []) {
  const titles = titlesOf(invoice);
  const on = costPlaces(titles, String((invoice || {}).dept || ""), costs);
  const done = new Set();
  const whole = [];
  for (const { t, stands } of costs) {
    if (!stands) continue;
    const at = on.get(refOf(t));
    if (at.length) at.forEach((i) => done.add(i)); else whole.push(t);
  }
  return { on, whole,
    noCost: titles.map((_, i) => i).filter((i) => !done.has(i)) };
}

/**
 * Whether [whole], the standing costs of the whole [invoice], can be the
 * costs of all its [lines] (from 0) that have none, one for each. Only a
 * cost that says nothing of its service can be that of any: not one that
 * names another, nor one entered as belonging to none. A complete package is
 * the cost of all when the invoice sells its parts one by one, a hotel and
 * visas, and none of them has a cost of its own.
 */
function mayCover(invoice, lines, whole) {
  const dept = String((invoice || {}).dept || "");
  const titles = titlesOf(invoice);
  const of = (t) => (s) => takes(String(t || ""), dept, s);
  const kinds = new Set(titles.map((t) => namedService(String(t || ""))));
  if (whole.some((t) => PACKAGES.includes(serviceOf(t))) &&
      lines.length === titles.length && kinds.size > 1 &&
      !titles.some((t) => PACKAGES.some(of(t)))) return true;
  const costs = whole.filter((t) => !wordsOf(t).match(TAG) &&
    !fromPostingCenter(t) && !wordsOf(t).includes(` — ${WHOLE_INVOICE}`));
  // One cost for each line: a line that finds its cost given to another
  // takes it when that one can have a different cost.
  const has = new Map();
  const give = (line, asked) => costs.some((t) => {
    if (asked.has(t) || !of(titles[line])(serviceOf(t))) return false;
    asked.add(t);
    if (has.has(t) && !give(has.get(t), asked)) return false;
    has.set(t, line);
    return true;
  });
  return lines.every((i) => give(i, new Set()));
}

module.exports = { WHOLE_INVOICE, costsByInvoice, costPlaces, invoiceCosts,
  invoiceOf, mayCover, namesItsLine };
