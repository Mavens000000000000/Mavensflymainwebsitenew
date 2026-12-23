/**
 * One traveller's history in date order: imported, allocated, put on an
 * invoice, posted, paid for, taken off, and where the visa and travel
 * stand.
 *
 * Built from the same records and the same status rule as the Traveller
 * Register (traveller-register.js), so a step reads in the owner's seven
 * words here as it does there; nothing is stored. No amount, cost or
 * vendor is in it.
 */
"use strict";

const tr = require("./traveller-register.js");
const vt = require("./visa-travel.js");

const text = (v, n = 160) => String(v == null ? "" : v).trim().slice(0, n);
const who = (name, email) => text(name || String(email || "").split("@")[0], 60);
const get = (m, k) => (m == null || !k ? undefined
  : m instanceof Map ? m.get(k) : m[k]);
const day = (iso) => text(iso, 10);

/** How an invoice stands, in words. */
function paymentState(inv) {
  if (!inv) return "";
  if (inv.status === "cancelled") return "Invoice cancelled";
  if (inv.status === "paid") return "Paid in full";
  return Number(inv.paidPkr || 0) > 0 ? "Part paid" : "Unpaid";
}

/**
 * The records of register key [key] among [rows]/[listed] (documents
 * with their `id`). New keys (`P:`, `R:`, `L:`) and the old name keys
 * (`N:<name>|<account>`) of a console opened before the change.
 */
function recordsOf({ key, rows = [], listed = [], accounts = {} }) {
  return {
    rows: rows.filter((r) => r.state !== "failed" && r.state !== "rejected" &&
      tr.matchesKey(key, "row", r, text(r.agentName || r.customer))),
    listed: listed.filter((t) => tr.matchesKey(key, "list", t,
      text((get(accounts, t.accountId) || {}).name || t.accountName))),
  };
}

/** Every invoice number the records name, held or released. */
function numbersOf({ rows = [], listed = [] }) {
  const out = new Set();
  for (const r of rows) {
    if (r.posting && r.posting.invoice) out.add(text(r.posting.invoice, 80));
    for (const x of Array.isArray(r.reversals) ? r.reversals : []) {
      out.add(text(x.invoice, 80));
    }
  }
  for (const t of listed) {
    for (const p of Array.isArray(t.posted) ? t.posted : []) {
      out.add(text(p.invoice, 80));
    }
    for (const x of Array.isArray(t.released) ? t.released : []) {
      out.add(text(x.invoice, 80));
    }
  }
  out.delete("");
  return [...out];
}

const KIND = { "Imported": "import", "Unposted": "account",
  "Cancelled or Reversed": "released", "Selected in Draft": "booking",
  "Allocated to Invoice": "invoice", "Posted to Agent": "invoice",
  "Posted to B2C Customer": "invoice" };

/**
 * [rows]/[listed]: the postingRows / accountTravellers documents the
 * login may see, each with its `id`. [invoices]: number -> invoice;
 * [sales]: number -> its sale entry (left out: the stored facts stand
 * in); [bookings]: booking id -> booking; [receipts]: invoice number ->
 * its receipt documents.
 */
function buildTimeline({ key, rows = [], listed = [], accounts = {},
  labels = {}, invoices = new Map(), sales, bookings,
  receipts = new Map(), today, now: at, held }) {
  const mine = recordsOf({ key, rows, listed, accounts });
  const events = [];
  const now = [];
  const head = { name: "", passportNumber: "", nationality: "" };
  const seenInvoices = new Set();
  const add = (at, kind, title, detail = "") => {
    if (title) events.push({ at: text(at, 30), kind, title, detail });
  };
  const invoiceEvents = (number) => {
    if (!number || seenInvoices.has(number)) return;
    seenInvoices.add(number);
    const inv = get(invoices, number);
    for (const r of receipts.get(number) || []) {
      add(r.paidAt || r.createdAt, "payment",
        `Payment received on ${number}`,
        [r.number ? `Receipt ${r.number}` : "",
          r.paymentMethod ? `by ${r.paymentMethod}` : ""]
          .filter(Boolean).join(" · "));
    }
    if (inv) now.push({ kind: "payment", title: `Invoice ${number}`,
      detail: paymentState(inv) });
  };
  // The register's own reading of each record: one status rule.
  const line = tr.buildRegister({ rows: mine.rows, listed: mine.listed,
    accounts, labels, invoices, sales, bookings, now: at, held });
  const records = line.flatMap((t) => t.records);
  const recOf = (ref, invoice) => records.find((x) => x.ref === ref &&
    (invoice === undefined || x.invoice === invoice)) || null;
  // A link: put on the invoice (or held for it), then posted when its
  // sale is in the ledger; a cancelled invoice ends it.
  const linkEvents = (p, rec, service) => {
    const number = text(p.invoice, 80);
    const party = rec && rec.partyName ? rec.partyName : "";
    const by = p.by ? `by ${who(p.byName, p.by)}` : "";
    if (p.via === "invoice") {
      add(p.at, "invoice", p.reserved
        ? `Selected in Draft · ${number}` : `Allocated to Invoice · ${number}`,
      [service, party, by].filter(Boolean).join(" · "));
    }
    if (rec && /^Posted to /.test(rec.state)) {
      add(rec.postedAt || p.at, "invoice", `${rec.state} · ${number}`,
        [party, rec.postingRef, p.via === "invoice" ? "" : by]
          .filter(Boolean).join(" · "));
    } else if (p.via !== "invoice") {
      add(p.at, "invoice", `Put on invoice ${number}`,
        [service, by].filter(Boolean).join(" · "));
    }
    if (rec && rec.state === "Cancelled or Reversed" && rec.invoice === number) {
      add(rec.at, "released", `Invoice ${number} cancelled`,
        [rec.reason, rec.by ? `by ${who("", rec.by)}` : ""]
          .filter(Boolean).join(" · "));
    }
    invoiceEvents(number);
  };

  for (const r of mine.rows) {
    const f = r.fields || {};
    const name = text(f.name || f.passenger || f.guest);
    const pp = text(f.passportNumber || f.passport, 40);
    head.name = head.name || name;
    head.passportNumber = head.passportNumber || pp;
    head.nationality = head.nationality || text(f.nationality, 40);
    const service = get(labels, r.service) || text(r.service, 40);
    const ref = `row:${r.id}`;
    add(r.importedAt, "import", `Imported · ${service}`,
      [r.source ? `File ${text(r.source, 80)}` : "",
        r.batch ? `Import ${text(r.batch, 60)}` : "",
        r.importedBy ? `by ${who(r.importedByName, r.importedBy)}` : ""]
        .filter(Boolean).join(" · "));
    if (r.allocatedAt && r.agentName) {
      add(r.allocatedAt, "account", `Allocated to ${text(r.agentName)}`,
        r.allocatedBy ? `by ${who("", r.allocatedBy)}` : "");
    }
    for (const x of Array.isArray(r.reversals) ? r.reversals : []) {
      // A Posting Center reversal keeps when the posting was made.
      if (x.postedAt) {
        const inv = get(invoices, text(x.invoice, 80)) || {};
        add(x.postedAt, "invoice", `${inv.partyType === "b2c"
          ? "Posted to B2C Customer" : "Posted to Agent"} · ${text(x.invoice, 60)}`,
        [text(inv.customerName), text(x.ref, 60),
          x.postedBy ? `by ${who("", x.postedBy)}` : ""]
          .filter(Boolean).join(" · "));
      }
      add(x.at, "released", `Taken off invoice ${text(x.invoice, 60)}`,
        [text(x.reason), x.by ? `by ${who(x.byName, x.by)}` : ""]
          .filter(Boolean).join(" · "));
      invoiceEvents(text(x.invoice, 60));
    }
    const p = r.posting || {};
    if (p.invoice) linkEvents(p, recOf(ref), service);
    if (r.service === "visa") {
      if (f.applicationDate) add(f.applicationDate, "visa", "Visa applied");
      if (f.issueDate) {
        add(f.issueDate, "visa", "Visa issued",
          [f.visaNumber ? `No. ${text(f.visaNumber, 40)}` : "",
            f.visaExpiry ? `valid to ${text(f.visaExpiry, 20)}` : ""]
            .filter(Boolean).join(" · "));
      }
      const typed = r.travel || {};
      const t = { ...typed, departure: typed.departure || f.travelDate || "",
        return: typed.return || f.returnDate || "" };
      for (const h of Array.isArray(typed.history) ? typed.history : []) {
        add(h.at, "visa", text(h.text) || "Travel record changed",
          h.by ? `by ${who(h.byName, h.by)}` : "");
      }
      const s = vt.travelStatus(t, today, { posted: !!p.invoice });
      now.push({ kind: "visa",
        title: `Visa${f.visaType ? ` · ${text(f.visaType, 40)}` : ""}` +
          `${f.country ? ` · ${text(f.country, 40)}` : ""}`,
        detail: [f.issueDate ? "Issued" : f.applicationDate ? "Applied"
          : "Not applied yet",
        s.status === "reversed" ? "" : s.statusLabel,
        s.departure ? `departs ${s.departure}` : "",
        s.return ? `returns ${s.return}` : "", s.remaining]
          .filter(Boolean).join(" · ") });
    }
  }

  for (const t of mine.listed) {
    const account = text((get(accounts, t.accountId) || {}).name ||
      t.accountName);
    const ref = `list:${t.id}`;
    head.name = head.name || text(t.name);
    head.passportNumber = head.passportNumber || text(t.passportNumber, 40);
    head.nationality = head.nationality || text(t.nationality, 40);
    add(t.addedAt, "import", "Saved in a traveller list",
      [account, t.source ? `File ${text(t.source, 80)}` : ""]
        .filter(Boolean).join(" · "));
    for (const p of Array.isArray(t.posted) ? t.posted : []) {
      if (p.via === "invoice") {
        linkEvents(p, recOf(ref, text(p.invoice, 80)), text(p.service, 40));
        continue;
      }
      add(p.at, "booking", `Added to booking ${text(p.booking, 60)}`,
        [text(p.service, 40), p.by ? `by ${who(p.byName, p.by)}` : ""]
          .filter(Boolean).join(" · "));
      const b = get(bookings, text(p.booking, 80));
      if (b && String(b.stage || "") === "cancelled") {
        add(b.cancelledAt || b.updatedAt || p.at, "released",
          `Booking ${text(p.booking, 60)} cancelled`, "Traveller free again");
      }
      invoiceEvents(text(p.invoice, 60));
    }
    for (const x of Array.isArray(t.released) ? t.released : []) {
      add(x.at, "released", x.invoice
        ? `Taken off invoice ${text(x.invoice, 60)}`
        : `Taken off booking ${text(x.booking, 60)}`,
      [text(x.reason), x.by ? `by ${who(x.byName, x.by)}` : ""]
        .filter(Boolean).join(" · "));
      invoiceEvents(text(x.invoice, 60));
    }
  }

  // Where each record stands now, in the register's words.
  for (const x of records) {
    now.push({ kind: KIND[x.state] || "import",
      title: x.service || (x.source === "list" ? "Saved list" : "Imported"),
      detail: [x.state, x.invoice || (x.booking ? `booking ${x.booking}` : ""),
        x.partyName || x.account, day(x.postedAt), x.postingRef, x.reason]
        .filter(Boolean).join(" · ") });
  }

  events.sort((a, b) => String(a.at).localeCompare(String(b.at)));
  return { ...head, status: line.length ? line[0].status : "", now, events,
    invoices: [...seenInvoices] };
}

module.exports = { buildTimeline, paymentState, recordsOf, numbersOf };
