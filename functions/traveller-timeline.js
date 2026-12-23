/**
 * One traveller's history in date order: imported, allocated, put on an
 * invoice, paid for, taken off, and where the visa and travel stand.
 *
 * Built from the same records the Traveller Register reads; nothing is
 * stored. No amount, cost or vendor is in it.
 */
"use strict";

const { keyOf } = require("./traveller-register.js");
const vt = require("./visa-travel.js");

const text = (v, n = 160) => String(v == null ? "" : v).trim().slice(0, n);
const who = (name, email) => text(name || String(email || "").split("@")[0], 60);

/** How an invoice stands, in words. */
function paymentState(inv) {
  if (!inv) return "";
  if (inv.status === "cancelled") return "Invoice cancelled";
  if (inv.status === "paid") return "Paid in full";
  return Number(inv.paidPkr || 0) > 0 ? "Part paid" : "Unpaid";
}

/**
 * [rows]/[listed]: every postingRows / accountTravellers document the
 * login may see. [invoices]: number -> invoice. [receipts]: invoice
 * number -> its receipt documents.
 */
function buildTimeline({ key, rows = [], listed = [], accounts = {},
  labels = {}, invoices = new Map(), receipts = new Map(), today }) {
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
    const inv = invoices.get(number);
    for (const r of receipts.get(number) || []) {
      // A voided receipt (Release 3) is cancelled: its money never came.
      if (r.status === "cancelled") continue;
      add(r.paidAt || r.createdAt, "payment",
        `Payment received on ${number}`,
        [r.number ? `Receipt ${r.number}` : "",
          r.paymentMethod ? `by ${r.paymentMethod}` : ""]
          .filter(Boolean).join(" · "));
    }
    if (inv) now.push({ kind: "payment", title: `Invoice ${number}`,
      detail: paymentState(inv) });
  };

  for (const r of rows) {
    if (r.state === "failed" || r.state === "rejected") continue;
    const f = r.fields || {};
    const name = text(f.name || f.passenger || f.guest);
    const account = text(r.agentName || r.customer);
    const pp = text(f.passportNumber || f.passport, 40);
    // An account is given on the invoice, after the import: match the
    // name-only key with and without it.
    if (keyOf(pp, name, account) !== key && keyOf(pp, name, "") !== key) {
      continue;
    }
    head.name = head.name || name;
    head.passportNumber = head.passportNumber || pp;
    head.nationality = head.nationality || text(f.nationality, 40);
    const service = labels[r.service] || text(r.service, 40);
    add(r.importedAt, "import", `Imported · ${service}`,
      [r.source ? `File ${text(r.source, 80)}` : "",
        r.importedBy ? `by ${who(r.importedByName, r.importedBy)}` : ""]
        .filter(Boolean).join(" · "));
    if (r.allocatedAt && r.agentName) {
      add(r.allocatedAt, "account", `Allocated to ${text(r.agentName)}`,
        r.allocatedBy ? `by ${who("", r.allocatedBy)}` : "");
    }
    for (const x of Array.isArray(r.reversals) ? r.reversals : []) {
      add(x.at, "released", `Taken off invoice ${text(x.invoice, 60)}`,
        text(x.reason));
      invoiceEvents(text(x.invoice, 60));
    }
    const p = r.posting || {};
    if (p.invoice) {
      add(p.at, "invoice", `Invoiced · ${text(p.invoice, 60)}`,
        [account ? `${p.account === "customer" ? "Customer" : "Agent"} ` +
          `account ${account}` : "",
          p.by ? `by ${who(p.byName, p.by)}` : ""].filter(Boolean).join(" · "));
      invoiceEvents(text(p.invoice, 60));
    } else {
      now.push({ kind: "import", title: service,
        detail: r.agentId ? "Agent linked, not invoiced yet"
          : "Not on any invoice yet" });
    }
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

  for (const t of listed) {
    const acc = accounts[t.accountId] || {};
    const account = text(acc.name || t.accountName);
    if (keyOf(t.passportNumber, text(t.name), account) !== key) continue;
    head.name = head.name || text(t.name);
    head.passportNumber = head.passportNumber || text(t.passportNumber, 40);
    head.nationality = head.nationality || text(t.nationality, 40);
    add(t.addedAt, "import", "Saved in a traveller list",
      [account, t.source ? `File ${text(t.source, 80)}` : ""]
        .filter(Boolean).join(" · "));
    for (const p of Array.isArray(t.posted) ? t.posted : []) {
      add(p.at, p.invoice ? "invoice" : "booking",
        p.invoice ? `Invoiced · ${text(p.invoice, 60)}`
          : `Added to booking ${text(p.booking, 60)}`,
        [text(p.service, 40), p.by ? `by ${who("", p.by)}` : ""]
          .filter(Boolean).join(" · "));
      invoiceEvents(text(p.invoice, 60));
    }
  }

  events.sort((a, b) => String(a.at).localeCompare(String(b.at)));
  return { ...head, now, events,
    invoices: [...seenInvoices] };
}

module.exports = { buildTimeline, paymentState };
