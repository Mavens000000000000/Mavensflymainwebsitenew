/**
 * A message to Accounts, in the bell of whoever works as Accounts from
 * another department.
 *
 * The bell reads `notifications`, and the database shows a login only
 * what is addressed to it by name, to its own main department or to
 * everybody. So a message to the department "accounts" never reached a
 * login that the CEO gave the Accounts desk (`accounts.desk`). That
 * login gets a copy of its own, addressed by name. Whoever reads the
 * original already gets none: Accounts itself, the CEO, an Admin
 * (Manager).
 */
"use strict";

const { isAccounts } = require("./access.js");

const copyId = (id, email) =>
  `${id}_desk_${String(email).toLowerCase().replace(/[^a-z0-9]/g, "_")}`;

/**
 * Copies one notice, known by [id], for the desk outside Accounts. Safe to
 * repeat: a copy that is there is left as it is, read or unread. Returns
 * how many were written.
 */
async function copyForDesk(db, id, notice) {
  const n = notice || {};
  if (String(n.dept || "") !== "accounts" || n.toEmail) return 0;
  const staff = (await db.collection("staff")
    .where("enabled", "==", true).get()).docs;
  const desk = staff.filter((d) => {
    const s = d.data() || {};
    return isAccounts(s) && s.isTestAccount !== true &&
      !["accounts", "super"].includes(String(s.department || "")) &&
      s.role !== "systemAdmin";
  });
  let written = 0;
  for (const d of desk) {
    const ref = db.collection("notifications").doc(copyId(id, d.id));
    // eslint-disable-next-line no-await-in-loop
    if ((await ref.get()).exists) continue;
    // eslint-disable-next-line no-await-in-loop
    await ref.set({ title: String(n.title || ""), body: String(n.body || ""),
      type: String(n.type || "general"), event: String(n.event || ""),
      priority: String(n.priority || ""), dept: "accounts", toEmail: d.id,
      byEmail: String(n.byEmail || ""), refPath: String(n.refPath || ""),
      at: String(n.at || new Date().toISOString()), readBy: [] });
    written += 1;
  }
  return written;
}

/**
 * The notice of payment [sub] handed in, in the words the route that took
 * it in rings the department with (/admin/payments/submit).
 */
const paymentNotice = (sub) => ({ title: "Payment waiting to verify",
  body: `PKR ${Number(sub.amountPkr).toLocaleString("en-PK")} on ` +
    `${sub.invoice} (${String(sub.customer || "")}), submitted by ` +
    `${sub.submittedByName}.`,
  type: "payment", event: "payment.submitted", priority: "high",
  dept: "accounts", byEmail: String(sub.submittedBy || ""),
  at: String(sub.submittedAt || ""), refPath: `invoices/${sub.invoice}` });

/** Rings the desk for submission [id], unless it was handed in long ago. */
async function ringForPayment(db, id, sub, now = Date.now()) {
  const age = now - Date.parse(String((sub || {}).submittedAt || ""));
  return age < 24 * 3600 * 1000
    ? copyForDesk(db, `pay_${id}`, paymentNotice(sub)) : 0;
}

module.exports = { copyForDesk, paymentNotice, ringForPayment };
