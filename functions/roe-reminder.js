/**
 * Each morning the CEO and Accounts are told which currencies have no
 * Daily ROE for today: one notification for the Accounts department
 * (the CEO reads every department's), which opens Daily ROE
 * Management. Until a rate is entered, a foreign amount is worked out
 * at an older day's rate, or cannot be saved at all.
 *
 * Nothing is written but the one notification; the day's document id
 * makes it once a day however often this runs.
 */
const fx = require("./fx.js");
const { copyForDesk } = require("./desk-notices.js");

const PK_OFFSET_MS = 5 * 3600 * 1000;
/** Not before 09:00 in Pakistan. */
const REMIND_FROM_HOUR = 9;

/** Active foreign currencies with no live rate dated [today]. */
function missingToday(currencies, rates, today) {
  const have = new Set();
  for (const r of rates) {
    if (r.status === "withdrawn" || r.date !== today) continue;
    have.add(String(r.from));
    have.add(String(r.to));
  }
  return currencies
    .filter((c) => c.active && c.code !== fx.BASE && !have.has(c.code))
    .map((c) => c.code);
}

/** The words of the reminder, or null when every rate is in. */
function reminderText(missing) {
  if (!missing.length) return null;
  return {
    title: `Today's ROE is not entered for ${missing.join(", ")}`,
    body: "Enter today's rate in Daily ROE Management. Until then a " +
      "price or cost in " +
      (missing.length === 1 ? "this currency" : "these currencies") +
      " uses the last day's rate, or has to be typed by hand.",
  };
}

/** Writes today's reminder if it is due and not written yet. */
async function runRoeReminder(db, { now = new Date() } = {}) {
  const pk = new Date(now.getTime() + PK_OFFSET_MS);
  if (pk.getUTCHours() < REMIND_FROM_HOUR) return { sent: false, missing: [] };
  const today = pk.toISOString().slice(0, 10);
  const ref = db.collection("notifications").doc(`roe_${today}`);
  if ((await ref.get()).exists) return { sent: false, missing: [] };
  const [currencies, snap] = await Promise.all([
    fx.listCurrencies(db),
    db.collection("fxDailyRates").where("date", "==", today).get()]);
  const missing = missingToday(currencies,
    snap.docs.map((d) => d.data() || {}), today);
  const text = reminderText(missing);
  if (!text) return { sent: false, missing };
  const notice = { ...text, type: "general", dept: "accounts", toEmail: "",
    byEmail: "", at: now.toISOString(), readBy: [], refPath: "fx/daily-roe" };
  await ref.set(notice);
  await copyForDesk(db, ref.id, notice);
  return { sent: true, missing };
}

module.exports = { missingToday, reminderText, runRoeReminder };
