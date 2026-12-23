/**
 * Each morning Accounts (and the CEO, who reads every department's
 * notifications) is told which vendor bills are still not allocated
 * to a booking, so no cost is left without one. Nothing is written
 * but the one notification; the day's document id makes it once a day.
 */
const bc = require("./booking-costs.js");
const { copyForDesk } = require("./desk-notices.js");

const PK_OFFSET_MS = 5 * 3600 * 1000;
const REMIND_FROM_HOUR = 9;

/** The words of the reminder, or null when every bill is allocated. */
function reminderText(bills) {
  if (!bills.length) return null;
  const left = bills.reduce((s, b) => s + b.remainingPkr, 0);
  const first = bills.slice(0, 4).map((b) =>
    `${b.refNo || "Bill"} (${b.vendorName || "vendor"}, PKR ${b.remainingPkr})`);
  return {
    title: `${bills.length} vendor bill${bills.length === 1 ? "" : "s"} ` +
      `not fully allocated to a booking · PKR ${left}`,
    body: first.join("; ") +
      (bills.length > first.length ? `; and ${bills.length - first.length} more.` : ".") +
      " Open the list and link each bill to its booking.",
  };
}

async function runVendorBillReminder(db, { now = new Date() } = {}) {
  const pk = new Date(now.getTime() + PK_OFFSET_MS);
  if (pk.getUTCHours() < REMIND_FROM_HOUR) return { sent: false, count: 0 };
  const today = pk.toISOString().slice(0, 10);
  const ref = db.collection("notifications").doc(`vendorbills_${today}`);
  if ((await ref.get()).exists) return { sent: false, count: 0 };
  const bills = (await bc.allBills(db, { open: true }))
    .filter((b) => b.posted);
  const text = reminderText(bills);
  if (!text) return { sent: false, count: 0 };
  const notice = { ...text, type: "general", dept: "accounts", toEmail: "",
    byEmail: "", at: now.toISOString(), readBy: [],
    refPath: "vendor-bills/unallocated" };
  await ref.set(notice);
  await copyForDesk(db, ref.id, notice);
  return { sent: true, count: bills.length };
}

module.exports = { reminderText, runVendorBillReminder };
