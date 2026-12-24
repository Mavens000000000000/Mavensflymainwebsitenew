/**
 * Once a day, Accounts is told which sales still have no vendor cost:
 * a notification for the Accounts department with the count, the
 * rupees not costed and the oldest few, which opens the full list
 * ("Services with no vendor cost").
 *
 * The list itself is worked out exactly as the console does
 * (uncostedInvoices in lib/features/admin/uncosted_report.dart): which
 * line a standing cost is for is one rule, cost-places.js.
 * Nothing is written but the one notification, and the day's document
 * id makes it once a day however often this runs.
 */
const { costsByInvoice, invoiceCosts, mayCover } =
  require("./cost-places.js");

const PK_OFFSET_MS = 5 * 3600 * 1000;
/** Not before 09:00 in Pakistan. */
const REMIND_FROM_HOUR = 9;

/**
 * Invoice number to the lines (from 0) whose cost is a vendor bill linked
 * to the service on the booking: costed, though no bill names the invoice.
 * The console's linkedInvoiceLinesProvider. [costs] are the documents of
 * bookingCosts by booking number.
 */
function linkedLines(bookings, costs) {
  const out = new Map();
  for (const b of bookings) {
    const links = (costs.get(String(b.number || "")) || {}).links || {};
    const number = String(b.invoiceNumber || "");
    if (!number) continue;
    (Array.isArray(b.components) ? b.components : [])
      .filter((c) => c && c.status !== "cancelled").forEach((c, i) => {
        if (!links[String(c.id)]) return;
        const line = /^inv(\d+)$/.exec(String(c.id));
        if (!out.has(number)) out.set(number, new Set());
        out.get(number).add(line ? Number(line[1]) - 1 : i);
      });
  }
  return out;
}

/**
 * Live invoices with at least one line no standing cost is for, nor one of
 * [linked] (linkedLines). One where each such line can have a cost of the
 * whole invoice (mayCover) is not among them: its costs are entered, they
 * only do not say for which service, and the console shows it under a
 * heading of its own.
 */
function uncostedInvoices(invoices, txns, linked = new Map()) {
  const costs = costsByInvoice(txns);
  const out = [];
  for (const d of invoices) {
    const items = Array.isArray(d.items) ? d.items : [];
    if ((d.kind || "invoice") !== "invoice" || d.status === "cancelled" ||
        !items.length) continue;
    const number = String(d.number || d.id || "");
    const { noCost, whole } = invoiceCosts(d, costs.get(number));
    const open = noCost
      .filter((i) => !(linked.get(number) || new Set()).has(i));
    if (!open.length || mayCover(d, open, whole)) continue;
    const missing = open.map((i) => items[i]);
    out.push({ number, customer: String(d.customerName || ""),
      createdAt: String(d.createdAt || ""), lines: missing.length,
      missingSalePkr: missing.reduce((s, i) =>
        s + (Number(i.qty === undefined ? 1 : i.qty) || 0) *
          (Number(i.unitPkr) || 0), 0) });
  }
  return out;
}

const rs = (n) => `Rs ${(Math.round(n * 100) / 100).toLocaleString("en-US")}`;

/** The words of the day's reminder, or null when there is nothing. */
function reminderText(rows, today) {
  if (!rows.length) return null;
  const total = rows.reduce((s, r) => s + r.missingSalePkr, 0);
  const oldest = [...rows]
    .sort((a, b) => a.createdAt.localeCompare(b.createdAt)).slice(0, 3)
    .map((r) => {
      const days = r.createdAt ? Math.max(0, Math.round(
        (Date.parse(`${today}T00:00:00Z`) -
          Date.parse(`${r.createdAt.slice(0, 10)}T00:00:00Z`)) / 86400000)) : null;
      return `${r.number}${r.customer ? ` ${r.customer}` : ""}` +
        `${days === null || Number.isNaN(days) ? "" : ` (${days} day${days === 1 ? "" : "s"})`}`;
    });
  return {
    title: `${rows.length} sale${rows.length === 1 ? "" : "s"} with no ` +
      "vendor cost entered",
    body: `${rs(total)} sold with no cost against it, so the profit is ` +
      `not known. Oldest: ${oldest.join(", ")}.`,
  };
}

/**
 * Writes today's reminder if it is due and not written yet. Returns
 * `{ sent, count }`; `sent` is false before 09:00, when already sent
 * today, or when every sale is costed.
 */
async function runUncostedReminder(db, { now = new Date() } = {}) {
  const pk = new Date(now.getTime() + PK_OFFSET_MS);
  if (pk.getUTCHours() < REMIND_FROM_HOUR) return { sent: false, count: 0 };
  const today = pk.toISOString().slice(0, 10);
  const ref = db.collection("notifications").doc(`uncosted_${today}`);
  if ((await ref.get()).exists) return { sent: false, count: 0 };
  const [inv, tx, bookings, costs] = await Promise.all([
    db.collection("invoices").get(), db.collection("finTxns").get(),
    db.collection("confirmedBookings").get(),
    db.collection("bookingCosts").get()]);
  const rows = uncostedInvoices(
    inv.docs.map((d) => ({ id: d.id, ...(d.data() || {}) })),
    tx.docs.map((d) => d.data() || {}),
    linkedLines(
      bookings.docs.map((d) => ({ number: d.id, ...(d.data() || {}) })),
      new Map(costs.docs.map((d) => [d.id, d.data() || {}]))));
  const text = reminderText(rows, today);
  if (!text) return { sent: false, count: 0 };
  await ref.set({ ...text, type: "general", dept: "accounts", toEmail: "",
    byEmail: "", at: now.toISOString(), readBy: [],
    refPath: "reports/uncosted" });
  return { sent: true, count: rows.length };
}

module.exports = { uncostedInvoices, reminderText, runUncostedReminder };
