/**
 * Once a day from 09:00 in Pakistan, each Operations manager is told
 * how many lines of confirmed quotations still have no supplier and
 * cost entered. One notification a manager a day; tapping it opens
 * the confirmed-quotations work list where the costs are entered.
 */
"use strict";

const ql = require("./quotation-link.js");
const qn = require("./quotation-native.js");

const PK_OFFSET_MS = 5 * 3600 * 1000;
const CONFIRMED = ["Confirmed", "Partially Paid", "Fully Paid", "Paid Closed"];

/** Lines of confirmed quotations with no cost standing against them. */
function waitingLines(quotations, costs) {
  const have = new Set(costs.filter((c) => c.status !== "withdrawn")
    .map((c) => `${c.quotation}|${c.lineKey}`));
  const rows = [];
  for (const q of quotations) {
    if (q.isTest === true || !CONFIRMED.includes(String(q.status || ""))) {
      continue;
    }
    const lines = ql.quotationLines(qn.explodeServices(
      (q.quotation && typeof q.quotation === "object") ? q.quotation : {}));
    const missing = lines.filter((l) => !have.has(`${q.number}|${l.key}`));
    if (missing.length) {
      rows.push({ number: q.number, customer: String(q.customer || ""),
        date: String(q.confirmedAt || q.date || "").slice(0, 10),
        lines: missing.length });
    }
  }
  return rows;
}

function reminderText(rows) {
  if (!rows.length) return null;
  const lines = rows.reduce((a, r) => a + r.lines, 0);
  const oldest = [...rows].sort((a, b) => a.date.localeCompare(b.date))
    .slice(0, 3).map((r) => `${r.number}${r.customer ? ` ${r.customer}` : ""}` +
      ` (${r.lines})`);
  return {
    title: `${lines} confirmed line${lines === 1 ? "" : "s"} waiting for ` +
      "a supplier and cost",
    body: `${rows.length} confirmed quotation${rows.length === 1 ? "" : "s"}` +
      ` still to cost. Oldest: ${oldest.join(", ")}.`,
  };
}

async function runQuotationCostReminder(db, { now = new Date() } = {}) {
  const pk = new Date(now.getTime() + PK_OFFSET_MS);
  if (pk.getUTCHours() < 9) return { sent: 0, lines: 0 };
  const today = pk.toISOString().slice(0, 10);
  const managers = (await db.collection("staff")
    .where("department", "==", "operations").get()).docs
    .filter((d) => (d.data() || {}).role === "deptAdmin" &&
      (d.data() || {}).disabled !== true).map((d) => d.id);
  if (!managers.length) return { sent: 0, lines: 0 };
  const id = (m) => `quotecost_${today}_${m.replace(/[^a-z0-9]/gi, "_")}`;
  const due = [];
  for (const m of managers) {
    // eslint-disable-next-line no-await-in-loop
    if (!(await db.collection("notifications").doc(id(m)).get()).exists) {
      due.push(m);
    }
  }
  if (!due.length) return { sent: 0, lines: 0 };
  const [qs, cs] = await Promise.all([
    db.collection("quotations").where("status", "in", CONFIRMED).get(),
    db.collection("quotationCosts").get()]);
  const rows = waitingLines(
    qs.docs.map((d) => ({ number: d.id, ...(d.data() || {}) })),
    cs.docs.map((d) => d.data() || {}));
  const text = reminderText(rows);
  if (!text) return { sent: 0, lines: 0 };
  for (const m of due) {
    // eslint-disable-next-line no-await-in-loop
    await db.collection("notifications").doc(id(m)).set({ ...text,
      type: "general", dept: "operations", toEmail: m, byEmail: "",
      at: now.toISOString(), readBy: [], refPath: "quotations/work" });
  }
  return { sent: due.length, lines: rows.reduce((a, r) => a + r.lines, 0) };
}

module.exports = { waitingLines, reminderText, runQuotationCostReminder };
