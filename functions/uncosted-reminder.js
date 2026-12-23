/**
 * Once a day, Accounts is told which sales still have no vendor cost:
 * a notification for the Accounts department with the count, the
 * rupees not costed and the oldest few, which opens the full list
 * ("Services with no vendor cost").
 *
 * The list itself is worked out exactly as the console does
 * (uncostedInvoices in lib/features/admin/uncosted_report.dart): a
 * live invoice line is costed when a standing cost bill names it.
 * Nothing is written but the one notification, and the day's document
 * id makes it once a day however often this runs.
 */
const { copyForDesk } = require("./desk-notices.js");
const PK_OFFSET_MS = 5 * 3600 * 1000;
/** Not before 09:00 in Pakistan. */
const REMIND_FROM_HOUR = 9;

const lineIndexOf = (description) => {
  const m = / — Line (\d+): /.exec(String(description || ""));
  const n = m ? parseInt(m[1], 10) : NaN;
  return Number.isInteger(n) && n >= 1 ? n - 1 : null;
};

/** Live invoices with at least one line no standing cost bill names. */
function uncostedInvoices(invoices, txns) {
  const reversed = new Set(txns
    .filter((t) => t.voucher === "journal" && t.voided !== true &&
      String(t.refNo || "").endsWith("-REV"))
    .map((t) => String(t.refNo)));
  const costed = new Map();
  for (const t of txns) {
    if (t.voucher !== "bill" || t.voided === true) continue;
    const ref = String(t.refNo || "");
    const at = ref.lastIndexOf("-COST-");
    if (at <= 0 || reversed.has(`${ref}-REV`)) continue;
    const i = lineIndexOf(t.description);
    if (i === null) continue;
    const number = ref.slice(0, at);
    if (!costed.has(number)) costed.set(number, new Set());
    costed.get(number).add(i);
  }
  const out = [];
  for (const d of invoices) {
    const items = Array.isArray(d.items) ? d.items : [];
    if ((d.kind || "invoice") !== "invoice" || d.status === "cancelled" ||
        !items.length) continue;
    const number = String(d.number || d.id || "");
    const done = costed.get(number) || new Set();
    const missing = items.filter((_, i) => !done.has(i));
    if (!missing.length) continue;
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
  const [inv, tx] = await Promise.all([
    db.collection("invoices").get(), db.collection("finTxns").get()]);
  const rows = uncostedInvoices(
    inv.docs.map((d) => ({ id: d.id, ...(d.data() || {}) })),
    tx.docs.map((d) => d.data() || {}));
  const text = reminderText(rows, today);
  if (!text) return { sent: false, count: 0 };
  const notice = { ...text, type: "general", dept: "accounts", toEmail: "",
    byEmail: "", at: now.toISOString(), readBy: [],
    refPath: "reports/uncosted" };
  await ref.set(notice);
  await copyForDesk(db, ref.id, notice);
  return { sent: true, count: rows.length };
}

module.exports = { uncostedInvoices, reminderText, runUncostedReminder,
  lineIndexOf };
