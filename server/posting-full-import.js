/**
 * The two doors of the CEO's Full detail import (owner, 22 Dec). Everything
 * about the workbook itself is in functions/posting-full-import.js.
 *
 *   GET  /admin/posting/full-import/template
 *        the six tabs to fill in, each with its headings and an example row
 *   POST /admin/posting/full-import
 *        { mode, source, size, tabs, settings, agents, vendors, tabAgent,
 *          tabVendor, roeReasons, answers, digest }
 *        "check"   works everything out and writes nothing at all;
 *        "import"  keeps the rows with their prices, for the team to post;
 *        "post"    keeps the rows that are ready and posts them. `digest` is
 *                  that of the check the CEO saw: when it would no longer come
 *                  to the same, nothing is done, and 409 brings a fresh check.
 *
 * Only the CEO, on both: the listed owner logins, as for every CEO-only route.
 * No permission tick and no Admin login passes.
 *
 * A press works everything out again, from what stands in the books at that
 * moment. The rows are kept first and posted then, one invoice after the
 * other, by the same code as the posting window (posting-post.js). A run that
 * breaks off in between is finished by the same file: a row that stands on an
 * invoice is named with it, a kept one is completed and posted. Every row is
 * read once more in the transaction that writes it, so what somebody posted or
 * changed in the meantime is left alone, and said.
 *
 * What stays: on each row the import that priced it (`fullImport`); the record
 * of the import in `postingBatches/B…` (who, when, which file, what was
 * chosen, every invoice, every row left out and why), written before the first
 * row and again at the end; for the import history of each service one small
 * entry beside it, without any money, since every login that opens the list
 * reads those; a changed rate of exchange in `fxOverrides`, by the posting;
 * and one line in the activity list. No Firestore rule opens `postingRows` or
 * `postingBatches`: only this server reads and writes them.
 */
"use strict";

const fx = require("../functions/fx.js");
const { round2 } = require("../functions/hotel-pricing.js");
const fi = require("../functions/posting-full-import.js");
const pi = require("../functions/posting-import.js");
const roe = require("../functions/posting-roe.js");
const sp = require("../functions/service-posting.js");
const ta = require("../functions/traveller-allocation.js");
const tw = require("../functions/posting-twins.js");
const { companyToday } = require("../functions/visa-travel.js");
const { postGroup } = require("./posting-post.js");

const MODES = ["check", "import", "post"];
/** Rows in one transaction: each is read and written once. */
const SLICE = 200;
const CHANGED = "Something changed since the check. Look again.";
const MOVED = "Somebody changed this row a moment ago. Import the file again.";
const STOPPED = "The import stopped halfway, and nothing was posted. Import " +
  "the same file again: no row comes in twice.";
const onInvoice = (row) => ((row || {}).posting || {}).invoice || "";
const postedWords = (invoice) => `Already imported and posted (${invoice}).`;
const many = (n, what) => `${n} ${what}${n === 1 ? "" : "s"}`;

// ── Looking ────────────────────────────────────────────────────────────

/**
 * Reads the workbook in [body] and works it out beside what is stored now:
 * { book, planned, day, today }, or { error } in words. Reads only.
 * [lists] are the accounts to choose from: { agents, customers, vendors }.
 */
async function look(db, who, body, { lists, isOwner }) {
  const book = fi.readWorkbook(body.tabs);
  if (book.error) return book;
  const services = [...new Set(book.tabs.map((t) => t.service))];
  const today = companyToday();
  const [stored, agents, customers, vendors, memory, day] = await Promise.all([
    Promise.all(services.map(async (service) => [service, (await db
      .collection("postingRows").where("service", "==", service).get()).docs
      .map((d) => ({ id: d.id, row: d.data() || {} }))])),
    lists.agents(), lists.customers(), lists.vendors(), pi.readMemory(db),
    roe.ratesOn(db, fi.currenciesIn(book, body.settings), today)]);
  // Where there is no rate for the day, in the words every form uses.
  const noRate = Object.fromEntries(await Promise.all(Object.keys(day)
    .filter((c) => !day[c].rate && !day[c].error).map(async (currency) =>
      [currency, (await fx.resolve(db, { currency, date: today })).error])));
  const rows = stored.flatMap(([, list]) => list.map((d) => d.row));
  const emails = [...new Set(rows.flatMap((r) => [r.importedBy, r.rejectedBy]))]
    .filter(Boolean);
  const names = new Map(await Promise.all(emails.map(async (email) =>
    [email, isOwner(email) ? "CEO" : String(((await db.collection("staff")
      .doc(email).get()).data() || {}).name || email)])));
  const invoices = await ta.invoicesByNumber(db, rows.filter((r) =>
    r.linkCheck && !onInvoice(r)).map((r) => r.linkCheck.invoice));

  const planned = fi.plan(book, { settings: body.settings,
    agents: { list: agents, others: customers, remembered: memory.agents,
      choices: pi.choicesOf(body.agents), tabs: body.tabAgent },
    vendors: { list: vendors, remembered: memory.vendors,
      choices: pi.choicesOf(body.vendors), tabs: body.tabVendor },
    reasons: body.roeReasons, answers: body.answers,
    stored: new Map(stored), invoices, day, noRate,
    today, at: new Date().toISOString(), who, source: sp.clip(body.source, 120),
    nameOf: (email) => names.get(email) || email || "" });
  return planned.error ? planned : { book, planned, day, today };
}

// ── Keeping ────────────────────────────────────────────────────────────

/** Keeps [some] rows in one transaction: { kept: [[id, row]], lost }. */
function keepSome(db, some) {
  const col = db.collection("postingRows");
  // Firestore may run this more than once: it answers, and changes nothing
  // outside.
  return db.runTransaction(async (tx) => {
    const out = { kept: [], lost: [] };
    const snaps = await Promise.all(some.map(({ id }) =>
      tx.get(col.doc(id))));
    some.forEach(({ r, id, old, data }, n) => {
      const now = snaps[n].exists ? snaps[n].data() || {} : null;
      const invoice = onInvoice(now);
      const asSeen = old ? !!now && fi.stable(now) === fi.stable(old.row)
        : !now;
      if (invoice || !asSeen) {
        out.lost.push(invoice
          ? fi.leftRow(r, "posted", postedWords(invoice))
          : fi.leftRow(r, "held", MOVED));
        return;
      }
      if (old) tx.update(col.doc(id), data);
      else tx.create(col.doc(id), data);
      out.kept.push([id, { ...(now || {}), ...data }]);
    });
    return out;
  });
}

/**
 * Keeps [rows] of the plan: a new one is created, one of the team is
 * completed. Each is read again first, and only one that is as the plan saw it
 * is written. Answers `kept`, Map of id to the row as it stands now, and
 * `lost`, the others with what became of them; `stopped` is the fault it
 * broke off with, and what was kept until then stays.
 */
async function keepRows(db, rows, stamp) {
  const kept = new Map();
  const lost = [];
  for (let i = 0; i < rows.length; i += SLICE) {
    const some = rows.slice(i, i + SLICE)
      .map((r) => ({ r, ...fi.toStore(r, stamp) }));
    try {
      // eslint-disable-next-line no-await-in-loop
      const done = await keepSome(db, some);
      done.kept.forEach(([id, row]) => kept.set(id, row));
      lost.push(...done.lost);
    } catch (stopped) {
      return { kept, lost, stopped };
    }
  }
  return { kept, lost };
}

// ── Posting ────────────────────────────────────────────────────────────

/** What of a row decides what is posted. */
const saleOf = (r) => fi.stable([r.state, r.agentId, r.fields, r.pricing,
  r.pricedAt, r.cost, r.description, r.linkCheck].map((v) => v || null));

/**
 * Posts the [groups] of the plan, one invoice each, as they were [kept].
 * Answers { postings, failed, left }.
 */
async function postRows(db, groups, kept, { who, batch, day, today }) {
  const out = { postings: [], failed: [], left: [] };
  const col = db.collection("postingRows");
  for (const { service, account, rows } of groups) {
    const s = sp.serviceOf(service);
    const mine = rows.filter((r) => kept.has(r.id));
    if (!mine.length) continue;
    const asKept = (row) =>
      ({ ...row, fields: sp.withNights(service, row.fields) });
    // eslint-disable-next-line no-await-in-loop
    const done = await postGroup(db, { service, account, day, today,
      who: { email: who.email, name: who.name },
      rows: mine.map(({ id }) => ({ id, row: asKept(kept.get(id)) })),
      asPosted: (id, now) => ({ row: asKept(now),
        block: saleOf(now) === saleOf(kept.get(id)) ? sp.postBlock(now)
          : MOVED }),
      description: (row) => row.description || "",
      notes: (ref, n) => `Full detail import ${batch}: ${many(n, s.noun)}.` });
    if (done.posting) {
      const { ref, invoice, agent, totalPkr, costPkr, costRows } = done.posting;
      out.postings.push({ ref, invoice, agent, service, label: s.label,
        rows: done.posting.rows, totalPkr, bills: costRows, costPkr });
    }
    if (done.failed.length) {
      out.failed.push({ service, agent: account.name,
        rows: done.failed.length, reason: done.failed[0].reason });
    }
    for (const b of done.blocked) {
      out.left.push(fi.leftRow(mine.find((r) => r.id === b.id), "held",
        b.reason));
    }
    if (done.already) {
      // Posted by somebody else between keeping it and this. Invoices are
      // raised by now: no fault in here may keep their numbers from the CEO.
      // eslint-disable-next-line no-await-in-loop
      const snaps = await Promise.all(mine.map((r) => col.doc(r.id).get()
        .catch(() => null)));
      snaps.forEach((snap, n) => {
        const invoice = onInvoice(snap && snap.exists ? snap.data() : null);
        if (invoice && invoice !== (done.posting || {}).invoice) {
          out.left.push(fi.leftRow(mine[n], "posted", postedWords(invoice)));
        }
      });
    }
  }
  return out;
}

// ── The record ─────────────────────────────────────────────────────────

/** Firestore holds one mebibyte in a document, and a tenth of it is spare. */
const ROOM = 900000;
const bytes = (v) => Buffer.byteLength(JSON.stringify(v)) + 1;
/**
 * [rest] with the [lists] beside it, the first ones first, each as far as
 * there is room: `notListed` counts what is not there.
 */
function fitting(rest, lists) {
  const out = { ...rest };
  const notListed = {};
  let room = ROOM - bytes(rest);
  for (const [name, list] of Object.entries(lists)) {
    const fits = list.findIndex((x) => (room -= bytes(x)) < 0);
    out[name] = fits < 0 ? list : list.slice(0, fits);
    if (fits >= 0) notListed[name] = list.length - fits;
  }
  return { ...out, notListed };
}

/**
 * Writes the record of an import: before its first row (`running`), and once
 * more when it is over, with what came of it.
 */
async function keepRecord(db, { state, who, at, batch, body, seen, stored,
  result }) {
  const { book, planned, day, source, size } = seen;
  const { rows } = planned;
  const priced = stored.filter((r) => Object.keys(r.sums).length);
  const said = (accounts) => [...accounts.values()].map((a) => ({
    sheet: a.sheet, rows: a.rows, how: a.how, id: a.party ? a.party.id : "",
    name: a.party ? a.party.name : "" }));
  const forTabs = (chosen) => Object.fromEntries(book.tabs.map(({ name }) =>
    [name, sp.clip((chosen || {})[name], 80)]).filter(([, id]) => id));
  const totals = fi.totalsOf(planned);
  const rest = { service: "all", kind: "fullImport", state, mode: body.mode,
    source, size, by: who.email, byName: who.name, at,
    endedAt: state === "running" ? "" : new Date().toISOString(),
    fingerprint: fi.sha(fi.stable(body.tabs)),
    tabs: book.tabs.map(({ name, service, heads, rows: list }) =>
      ({ name, service, rows: list.length, heads })),
    skipped: book.skipped,
    counts: { ...totals.left, rows: rows.length, ready: totals.rows,
      imported: result.imported, completed: result.completed,
      posted: result.postings.reduce((n, p) => n + p.rows, 0),
      postedBefore: totals.left.posted,
      atSheetTotal: priced.length },
    // Of the rows that were ready.
    totals: { sellingPkr: totals.sellingPkr, costPkr: totals.costPkr,
      sellingFx: totals.services.flatMap((s) => s.sellingFx.map((x) =>
        ({ service: s.service, ...x }))),
      costFx: totals.services.flatMap((s) => s.costFx.map((x) =>
        ({ service: s.service, ...x }))) },
    rates: Object.entries(day).map(([currency, d]) => ({ currency,
      rate: d.rate, source: d.source || "" })),
    tabAgent: forTabs(body.tabAgent), tabVendor: forTabs(body.tabVendor) };
  const b = db.batch();
  const col = db.collection("postingBatches");
  b.set(col.doc(batch), fitting(rest, { postings: result.postings,
    failed: result.failed, changedRates: planned.reasons,
    agents: said(planned.agents), vendors: said(planned.vendors),
    left: result.left,
    // Priced at the sheet's own total: the sum it took the place of.
    sums: priced.map((r) => ({ tab: r.tab, line: r.line, ...r.sums })),
    unread: book.unread }));
  for (const service of new Set(book.tabs.map((t) => t.service))) {
    const mine = rows.filter((r) => r.service === service);
    const kept = stored.filter((r) => r.service === service).length;
    const twice = mine.filter((r) =>
      ["posted", "twice", "setAside"].includes(r.status)).length;
    b.set(col.doc(`${batch}-${service}`), { id: batch, service, source,
      kind: "fullImport", by: who.email, byName: who.name, at,
      total: mine.length, valid: kept, duplicates: twice,
      invalid: Math.max(0, mine.length - kept - twice) });
  }
  if (state === "done") {
    const sum = (k) => round2(result.postings.reduce((n, p) => n + p[k], 0));
    const words = [`${many(result.imported, "row")} imported, ` +
      `${result.completed} completed`,
    ...(body.mode !== "post" ? ["nothing posted"] : [`${sum("rows")} posted ` +
      `on ${many(result.postings.length, "invoice")}, PKR ${sum("totalPkr")}`,
    `${many(sum("bills"), "vendor bill")}, PKR ${sum("costPkr")}`]),
    ...(result.failed.length
      ? [`${many(result.failed.length, "posting")} failed`] : []),
    `${result.left.length} left out`];
    b.set(db.collection("activity").doc(), { user: who.email, at,
      module: "posting", action: "Full detail import",
      detail: `${source || "file"}: ${words.join("; ")} (${batch})` });
  }
  await b.commit();
}

// ── The press ──────────────────────────────────────────────────────────

/** Keeps what was [seen], and posts it when [body] says so. */
async function run(db, who, body, seen, log) {
  const { planned, day, today } = seen;
  const posting = body.mode === "post";
  const at = new Date().toISOString();
  const batch = `B${at.replace(/\D/g, "").slice(0, 14)}${
    Math.random().toString(36).slice(2, 6).toUpperCase()}`;
  const goes = (r) => (posting ? r.status === "ready" : fi.storable(r));
  const rows = planned.rows.filter(goes);
  const result = { ok: true, mode: body.mode, batch, imported: 0, completed: 0,
    postings: [], failed: [],
    left: planned.rows.filter((r) => !goes(r)).map((r) => fi.leftRow(r)) };
  const record = (state, stored) => keepRecord(db, { state, who, at, batch,
    body, seen, stored, result });
  const said = (e) => ({ batch, error: String((e && e.message) || e)
    .slice(0, 200) });
  // What cannot be written down once the rows are in is logged, and the CEO
  // is still told what was posted.
  const orLog = (what, promise) => promise.catch((e) =>
    log.warn(`full detail import: ${what}`, said(e)));

  await record("running", []);
  const { kept, lost, stopped } = await keepRows(db, rows,
    { who, at, batch, source: seen.source });
  const stored = rows.filter((r) => kept.has(r.id));
  result.completed = stored.filter((r) => r.old).length;
  result.imported = stored.length - result.completed;
  result.left.push(...lost);
  if (stopped) {
    log.error("full detail import stopped", said(stopped));
    await orLog("the record was not finished", record("stopped", stored));
    return { status: 500, error: STOPPED };
  }
  // What was chosen by hand is not asked again, whatever happens next.
  const chosen = (accounts) => [...accounts.values()]
    .filter((a) => a.how === "chosen");
  await orLog("the chosen accounts were not remembered",
    pi.remember(db, who, at, { agents: chosen(planned.agents),
      vendors: chosen(planned.vendors) }));
  // So is which booking on an invoice a row of the file is.
  await orLog("what was said of posted rows was not kept", tw.fillRows(db,
    fi.saidSame(planned), { who, at, source: seen.source }));
  if (posting) {
    const { postings, failed, left } = await postRows(db, planned.groups, kept,
      { who, batch, day, today });
    Object.assign(result, { postings, failed });
    result.left.push(...left);
  }
  await orLog("the record was not finished", record("done", stored));
  return result;
}

/**
 * Mounts both doors. [caller] says who is asking (`postingCaller` of the api:
 * null when it has answered already), [lists] reads the accounts, [isOwner]
 * knows the CEO's logins.
 */
function mountPostingFullImport(app, { db, log, caller, lists, isOwner }) {
  const door = (answer) => async (req, res, next) => {
    try {
      const who = await caller(req, res);
      if (!who) return;
      if (who.owner !== true) {
        res.status(403).json({ error:
          "Only the CEO can use the Full detail import." });
        return;
      }
      const { status = 200, ...out } = await answer(who, req.body || {});
      res.status(status).json(out);
    } catch (e) {
      next(e);
    }
  };
  const refuse = (error, status = 400) => ({ status, error });

  // A file above the limit of the api (3 MB) is stopped before it gets here.
  app.use("/admin/posting/full-import", (err, req, res, next) => {
    if (err.type !== "entity.too.large") return next(err);
    return res.status(413).json({ error:
      "The file is too large. Split it and import each part." });
  });

  app.get("/admin/posting/full-import/template",
    door(async () => ({ ok: true, tabs: fi.template() })));

  app.post("/admin/posting/full-import", door(async (who, body) => {
    if (!MODES.includes(body.mode)) {
      return refuse("Say whether this is a check, an import or a posting.");
    }
    const seen = await look(db, who, body, { lists, isOwner });
    if (seen.error) return refuse(seen.error);
    const { book, planned } = seen;
    seen.source = sp.clip(body.source, 120);
    seen.size = Math.max(0, Math.round(Number(body.size)) || 0);
    const check = () => fi.answerOf(book, planned, { source: seen.source,
      size: seen.size, settings: body.settings });
    if (body.mode === "check") return check();
    if (body.mode === "post") {
      if (body.digest !== fi.digestOf(planned)) {
        return { ...refuse(CHANGED, 409), check: check() };
      }
      if (!planned.groups.length) return refuse("No row is ready to post.");
    } else if (!planned.rows.some(fi.storable)) {
      return refuse("There is no row to import. Every row is left out, with " +
        "its reason beside it.");
    }
    return run(db, who, body, seen, log);
  }));
}

module.exports = { mountPostingFullImport };
