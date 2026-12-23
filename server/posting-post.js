/**
 * Posting rows of the Posting Center to their accounts: the one code that
 * raises the invoice, its sale entry in the ledger and the vendor bills. The
 * posting window comes in by [postFromWindow]. Anything else that posts (the
 * CEO's import) prepares its rows itself and calls [postGroup], so that two
 * doors never post differently.
 *
 * ── postGroup(db, group) ────────────────────────────────────────────────
 *
 * Posts rows of ONE service to ONE account as ONE invoice, in one
 * transaction: all of them, or none.
 *
 * What goes in:
 *   service      "hotel": one of SERVICES in functions/service-posting.js.
 *   account      { id, name, company, phone, email, b2c, salesAgent }, as
 *                postingAgents() and postingCustomers() of the API list them.
 *   rows         [{ id, row }], at most MAX_POST (200), for one invoice: each
 *                stored row as it is to be posted. Of a row count `service`,
 *                `state` ("imported"), `agentId` (= account.id), `fields`
 *                (`salePkr`: the rupees of the whole row), `pricedAt`,
 *                `pricing` (hotel), and `cost`: { vendorId, vendorName,
 *                costPkr, billRef, fx, pricing } or null.
 *   asPosted     (id, stored) => ({ row, block }): the same row worked out
 *                again from what is stored at the moment of writing; `block`
 *                says in words why it cannot be posted. It runs inside the
 *                transaction, perhaps more than once, so it changes nothing.
 *                Left out, the stored row is posted as it stands.
 *   who          { email, name } of whoever posts.
 *   description  a text for the whole posting: on the invoice, on every line
 *                and in the statement. Or (row) => a text for that row's own
 *                line alone.
 *   notes        (ref, n) => what the invoice's note says. Left out: "Bulk
 *                hotel posting MF-PST-20261222-0007: 12 bookings."
 *   dates        for visas: (row) => ({ sent: { departure, return }, over })
 *                as `sharedDates` in functions/visa-travel.js takes them.
 *                Left out, the dates of a row stay as they are.
 *   day, today   the rates of exchange of the day (`ratesOn` in
 *                functions/posting-roe.js) and its date, "2026-12-22". Left
 *                out, they are read here.
 *
 * What comes out: { posting, already, blocked, failed }
 *   posting      { ref, invoice, agent, service, rows, totalPkr, costPkr,
 *                costRows, datesRefused: [{ name, reason }] }, or null when
 *                there was no row left to post.
 *   already      how many rows somebody had posted in the meantime. They are
 *                left alone.
 *   blocked      [{ id, line, name, reason }]: rows that something else
 *                stopped since they were prepared. The others are posted.
 *   failed       [{ id, reason }]: every row, when the posting failed. Nothing
 *                of it was written; the rows are unposted and say why
 *                (`postError`). It does not throw.
 *
 * What it reads: each row once more, whether the invoice number is free (two
 * documents, two questions), the counters of the two numbers, and the rates of
 * the day when they are left out.
 * What it writes in the transaction: per row its update and, with a vendor
 * cost, one bill; and three for the whole, the invoice, the sale entry and
 * the activity line. 200 rows with costs are 403 writes, and Firestore takes
 * 500. Nobody may add another write per row in here.
 * What it writes outside: the counters, and before the transaction one record
 * for each rate of exchange that is not the day's, per currency and side
 * (`fxOverrides`). When the posting fails after that, the record names an
 * invoice number nobody uses, which harms nothing. When there was no row left
 * to post, the number goes back to the counter and the next invoice gets it,
 * unless such a record names it or a later one has been drawn.
 *
 * One figure everywhere: the amount of a row is the total of its line, and
 * their sum is the invoice, its sale entry and `totalPkr`. The cost of a row
 * is its bill. Should that ever not be so, nothing is posted.
 */
"use strict";

const { nextDocNumber, nextInvoiceNumber, returnInvoiceNumber } =
  require("../functions/doc-number.js");
const hp = require("../functions/hotel-pricing.js");
const { asTyped, currenciesOf } = require("../functions/posting-price.js");
const roe = require("../functions/posting-roe.js");
const sp = require("../functions/service-posting.js");
const vt = require("../functions/visa-travel.js");

const near = (a, b) => Math.abs(a - b) < 0.005;
const sum = (list) => hp.round2(list.reduce((a, n) => a + n, 0));
const nameOf = (row) => String(((row || {}).fields || {}).name || "");
const held = (id, row, reason) =>
  ({ id, line: (row || {}).line || 0, name: nameOf(row), reason });

// ── One invoice ─────────────────────────────────────────────────────────

/**
 * The records of the rates that are not the day's: one per currency, rate
 * and side of these [rows]. Answers whether there is any: each names
 * [number].
 */
async function recordRates(db, rows, { number, day, today, who }) {
  const notes = rows.flatMap(({ row }) => {
    const cost = row.cost && row.cost.vendorId ? row.cost : {};
    return [[number, sp.pricedAt(row)], [`${number} vendor cost`,
      hp.priceNote(hp.costPricingFor(row)) || cost.fx]];
  }).filter(([, note]) => note);
  const found = new Map();
  for (const [document, note] of notes) {
    const key = `${document}|${note.currency}|${note.rate}`;
    const one = found.get(key) || { currency: note.currency, roe: note.rate,
      marks: [], document };
    one.marks.push(roe.marksOf(note));
    found.set(key, one);
  }
  const rates = day || await roe.ratesOn(db,
    currenciesOf(...notes.map(([, note]) => note)), today);
  for (const one of found.values()) {
    // eslint-disable-next-line no-await-in-loop
    await roe.record(db, { ...one, day: rates, today, who });
  }
  return [...found.values()].some((one) =>
    roe.isRecorded(rates, one.currency, one.roe));
}

const asStored = (id, stored) =>
  ({ row: { ...stored, fields: sp.withNights(stored.service, stored.fields) },
    block: sp.postBlock(stored) });

/** See the head of this file. */
async function postGroup(db, { service, account, rows, asPosted = asStored,
  who, description = "", notes, dates, day, today = vt.companyToday() }) {
  const s = sp.serviceOf(service);
  const at = new Date().toISOString();
  const col = db.collection("postingRows");
  const invoices = db.collection("invoices");
  const fin = db.collection("finTxns");
  const textOf = typeof description === "function" ? description
    : () => description;
  const forAll = typeof description === "function" ? "" : description;
  try {
    if (rows.length > sp.MAX_POST) {
      throw new Error(`at most ${sp.MAX_POST} rows go on one invoice.`);
    }
    const [number, ref] = await Promise.all([nextInvoiceNumber(db),
      nextDocNumber(db, { prefix: "MF-PST", counter: "postings" })]);
    const named = await recordRates(db, rows, { number, day, today, who });
    const done = await db.runTransaction(async (tx) => {
      // Everything is worked out in here, from the rows as they are now:
      // Firestore may run this more than once.
      const out = { posting: null, already: 0, blocked: [], failed: [] };
      const fresh = [];
      const snaps = await Promise.all(rows.map(({ id }) =>
        tx.get(col.doc(id))));
      for (const [n, snap] of snaps.entries()) {
        const { id } = rows[n];
        const stored = snap.exists ? snap.data() || {} : null;
        if (stored && stored.posting && stored.posting.invoice) {
          out.already++;
          continue;
        }
        const { row, block } = stored ? asPosted(id, stored)
          : { row: rows[n].row, block: "This row no longer exists" };
        const why = block || (row.service === service &&
          row.agentId === account.id ? ""
          : "The account of this row was changed a moment ago. Look again");
        if (why) out.blocked.push(held(id, row, why));
        else fresh.push({ id, row });
      }
      if (!fresh.length) return out;

      // The number must be free: no invoice and no sale entry may carry it.
      // Nothing is ever written over.
      const invRef = invoices.doc(number);
      const saleRef = fin.doc(`sale_${number}`);
      const [i1, s1, i2, s2] = await Promise.all([tx.get(invRef),
        tx.get(saleRef),
        tx.get(invoices.where("number", "==", number).limit(1)),
        tx.get(fin.where("refNo", "==", number).limit(1))]);
      if (i1.exists || s1.exists || !i2.empty || !s2.empty) {
        throw new Error(`invoice number ${number} is already used ` +
          "by another invoice. Nothing was posted. Press Post " +
          "again to take the next number.");
      }

      const items = fresh.map(({ id, row }) =>
        sp.invoiceItem(service, row, id, textOf(row)));
      const invoice = {
        number, kind: "invoice", partyType: account.b2c ? "b2c" : "b2b",
        customerName: account.name, agencyName: account.company || "",
        agentId: account.b2c ? "" : account.id,
        phone: account.phone || "", email: account.email || "", dept: s.dept,
        serviceCategory: s.category, items, discountPkr: 0,
        discountPct: 0, marginPkr: 0, taxPkr: 0, paidPkr: 0,
        status: "unpaid",
        notes: notes ? notes(ref, fresh.length)
          : `Bulk ${s.label.toLowerCase()} posting ${ref}: ${fresh.length} ` +
            `${s.noun}${fresh.length === 1 ? "" : "s"}.` +
            `${forAll ? ` ${forAll}` : ""}`,
        // Counts for the sales agent the CEO linked to this agent.
        terms: "", createdBy: String(account.salesAgent || "") || who.email,
        createdAt: at, paidAt: null,
        paymentMethod: null, relatedNumber: null, postingRef: ref,
        // Whoever posted it sees it in their own invoice list.
        postedBy: who.email };
      const total = sp.invoiceTotal(invoice);
      const amounts = items.map(sp.lineTotal);
      if (!near(sum(amounts), total) || fresh.some(({ row }, n) =>
        !near(amounts[n], hp.round2(Number(row.fields.salePkr) || 0)))) {
        throw new Error("the lines do not come to the amounts of the rows. " +
          "Nothing was posted.");
      }
      tx.create(invRef, invoice);
      // Keyed on the invoice's id (a posting's invoice id is its number),
      // create-only, and for the invoice's own total: a line may be for
      // eight nights.
      tx.create(saleRef, {
        voucher: "sale", date: at, debitAccountId: "ar",
        creditAccountId: `sales_${s.dept}`, amountPkr: total,
        partyId: account.id, dept: s.dept, invoiceId: number,
        description: `Invoice ${number} — ${account.name} (${ref})` +
          `${forAll ? ` — ${forAll}` : ""}`,
        refNo: number, createdBy: who.email, createdAt: at,
        voided: false, approved: true, reconciled: false,
        attachmentData: "", attachmentName: "" });

      const costs = [];
      const datesRefused = [];
      for (const [n, { id, row }] of fresh.entries()) {
        const given = service === "visa" && dates ? dates(row) : null;
        const dated = given ? vt.sharedDates(row, given.sent, given.over || [],
          who, { at, today: vt.companyToday() }) : null;
        if (dated && dated.error) {
          datesRefused.push({ name: nameOf(row), reason: dated.error });
        }
        const c = row.cost && row.cost.vendorId ? row.cost : null;
        const bill = c ? `${number}-COST-${n + 1}` : "";
        if (c) {
          // The vendor's bill for this line.
          tx.create(fin.doc(bill), sp.costBill({
            invoice: number, n: n + 1, line: n + 1,
            title: items[n].title, dept: s.dept, cost: c,
            pricing: sp.costPricing(row), by: who.email, at }));
          costs.push(c.costPkr);
        }
        const pricing = hp.pricingFor(row);
        const words = sp.clip(textOf(row), 500);
        tx.update(col.doc(id), {
          agentId: row.agentId, agentName: row.agentName,
          ...(row.allocatedAt ? {} : { allocatedBy: who.email,
            allocatedAt: at }),
          fields: row.fields,
          // In the travel record, as at every posting; a date the sheet
          // gave follows, or it would come back from there.
          ...(dated && !dated.error && dated.travel ? { travel: dated.travel,
            fields: { ...row.fields, ...Object.fromEntries(
              Object.entries(dated.fields)
                .filter(([field]) => row.fields[field])) } } : {}),
          // Kept with the entry, not on this invoice alone; the Description
          // is the posting's from here on.
          pricedAt: sp.pricedAt(row),
          ...(row.pricing === undefined ? {} : { pricing }),
          ...(row.description ? { description: "" } : {}),
          // Posted: a person has said that it is somebody else.
          ...(row.linkCheck ? { linkCheck: null } : {}),
          cost: c ? { ...c, ...(c.pricing === undefined ? {}
            : { pricing: hp.costPricingFor(row) }), bill } : null,
          postError: null,
          posting: { ref, invoice: number, txn: `sale_${number}`,
            ...(words ? { description: words } : {}),
            // How many units a stay's line is for, one included: the sync
            // then goes by what the whole line charges.
            ...(service === "hotel" ? { qty: items[n].qty } : {}),
            amountPkr: amounts[n],
            by: who.email, byName: who.name, at } });
      }
      const costPkr = sum(costs);
      tx.set(db.collection("activity").doc(), { user: who.email,
        action: `${s.label} rows posted to agent account`,
        detail: `${fresh.length} to ${account.name}, PKR ${total}, invoice ` +
          `${number} (${ref})${costs.length
            ? `; ${costs.length} vendor cost(s), PKR ${costPkr}` : ""}`,
        at, module: "posting" });
      return { ...out, posting: { ref, invoice: number, agent: account.name,
        service, rows: fresh.length, totalPkr: total, costPkr,
        costRows: costs.length, datesRefused } };
    });
    if (!done.posting && !named) {
      // Somebody else was there first. What was drawn for nothing is no
      // reason to say that the posting failed.
      await returnInvoiceNumber(db, number).catch(() => {});
    }
    return done;
  } catch (e) {
    // Nothing of this group was written (one transaction). The rows stay
    // unposted and say why.
    const reason = `Posting failed: ${String((e && e.message) || e).slice(0, 160)}`;
    const failed = [];
    for (const { id } of rows) {
      failed.push({ id, reason });
      // eslint-disable-next-line no-await-in-loop
      await col.doc(id).update({ postError: { reason, at,
        by: who.email } }).catch(() => {});
    }
    return { posting: null, already: 0, blocked: [], failed };
  }
}

// ── The posting window ──────────────────────────────────────────────────

const mapIn = (o, k) => (o && o[k] && typeof o[k] === "object" ? o[k] : {});

/**
 * Posts what the posting window sent ([body] of POST /admin/posting/post):
 * one agent for the ticked rows, or the one each was allocated to, a rate per
 * row and, where there is one, a vendor and cost per row. They are saved on
 * the row in the same transaction that posts it, so a row never carries a
 * rate it was not posted at. One invoice per service and account.
 *
 * [who] is the caller (postingCaller of the API) and may post; [accounts] and
 * [vendors] read the lists to choose from. Answers { status, error }, or
 * { postings, already, blocked, failed } in the words above.
 */
async function postFromWindow(db, who, body, { accounts, vendors }) {
  const refuse = (error, status = 400) => ({ status, error });
  const ids = Array.isArray(body.ids)
    ? [...new Set(body.ids.map((i) => sp.clip(i, 40)).filter(Boolean))] : [];
  if (!ids.length) return refuse("Tick at least one row.");
  if (ids.length > sp.MAX_POST) {
    return refuse(`At most ${sp.MAX_POST} rows in one posting. ` +
      "Post them in parts.");
  }
  // A posting is raised for a travel agent (B2B) or for a direct customer
  // (B2C / cash sale); both are accounts of the same book.
  const agents = new Map((await accounts()).map((a) => [a.id, a]));
  const agent = body.agentId ? agents.get(sp.clip(body.agentId, 80)) : null;
  if (body.agentId && !agent) {
    return refuse("Choose a travel agent or customer from the list.");
  }
  // Optional going and coming-back dates for the ticked visas
  // (functions/visa-travel.js). Posting never waits on them. They fill what
  // is empty; `over` names those that go on every visa.
  const travel = mapIn(body, "travel");
  const over = Array.isArray(travel.over) ? travel.over.map(String) : null;
  const picked = vt.checkDates(travel);
  if (!picked.ok) return refuse(picked.error);

  const [rates, costs] = [mapIn(body, "rates"), mapIn(body, "costs")];
  const [notes, costNotes] = [mapIn(body.fx, "rates"), mapIn(body.fx, "costs")];
  const [prices, costPrices] = [mapIn(body.pricing, "rates"),
    mapIn(body.pricing, "costs")];
  const saidOf = (id) => ({ agent, rate: rates[id], fx: notes[id],
    price: prices[id], cost: costs[id], costFx: costNotes[id],
    costPrice: costPrices[id] });

  const col = db.collection("postingRows");
  const [list, snaps] = await Promise.all([vendors(),
    Promise.all(ids.map((id) => col.doc(id).get()))]);
  const found = snaps.filter((snap) => snap.exists)
    .map((snap) => ({ id: snap.id, stored: snap.data() || {} }))
    .filter(({ stored }) => who.services.includes(stored.service));
  const today = vt.companyToday();
  const currencies = found.flatMap(({ id, stored }) => {
    const said = saidOf(id);
    return currenciesOf(stored.pricing, stored.pricedAt,
      (stored.cost || {}).fx, said.fx, said.price, said.costFx,
      said.costPrice);
  });
  const ctx = { today, day: await roe.ratesOn(db, currencies, today),
    vendors: new Map(list.map((v) => [v.id, v])),
    // Without the key it is a console from before anybody was asked why.
    reasons: body.roeReasons === undefined ? undefined
      : mapIn(body, "roeReasons") };

  const out = { postings: [], already: 0, blocked: [], failed: [] };
  const groups = new Map();
  for (const { id, stored } of found) {
    if (stored.posting && stored.posting.invoice) {
      out.already++;
      continue;
    }
    const { row, block } = asTyped(stored, saidOf(id), ctx);
    const account = agents.get(row.agentId);
    if (block || !account) {
      // Named, never skipped in silence; the rest still post.
      out.blocked.push(held(id, row, block ||
        "The allocated agent no longer exists. Choose the agent again."));
      continue;
    }
    const key = `${row.service}|${row.agentId}`;
    if (!groups.has(key)) {
      groups.set(key, { service: row.service, account, rows: [] });
    }
    groups.get(key).rows.push({ id, row });
  }

  // A console from before it named them had a date in its box only when the
  // sheet gave every ticked visa that one. When it sends another, or none,
  // that is for all of them; the same one sent back is no change.
  const changedOnAll = ([k, field]) => {
    const own = new Set(snaps.map((snap) =>
      ((snap.exists && snap.data().fields) || {})[field] || ""));
    return own.size === 1 && !own.has("") && !own.has(picked[k] || "");
  };
  const onEvery = over || (picked.departure || picked.return
    ? [["departure", "travelDate"], ["return", "returnDate"]]
      .filter(changedOnAll).map(([k]) => k) : []);

  // Optional description for the whole posting (owner, 21 Dec): extra
  // information about the invoice, shown on the invoice, its lines and the
  // statement. Empty changes nothing.
  const typed = sp.clip(body.description, 500);
  // Entries that came back still have the one of their old invoice. The one
  // box of the window shows what they all say, and is empty when they
  // differ: then nobody has taken them off, and each keeps its own.
  const own = ({ description }) => sp.clip(description, 500);
  const differ = new Set(found.filter(({ stored }) =>
    !(stored.posting && stored.posting.invoice))
    .map(({ stored }) => own(stored))).size > 1;
  const describe = (rows) => {
    if (typed || !differ) return typed;
    const said = new Set(rows.map(({ row }) => own(row)));
    return said.size === 1 ? [...said][0] : own;
  };

  for (const group of groups.values()) {
    // eslint-disable-next-line no-await-in-loop
    const done = await postGroup(db, { ...group, who, day: ctx.day, today,
      asPosted: (id, stored) => asTyped(stored, saidOf(id), ctx),
      description: describe(group.rows),
      dates: () => ({ sent: picked, over: onEvery }) });
    if (done.posting) out.postings.push(done.posting);
    out.already += done.already;
    out.blocked.push(...done.blocked);
    out.failed.push(...done.failed);
  }
  return out;
}

module.exports = { postGroup, postFromWindow };
