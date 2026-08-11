/**
 * Scheduled work, without Cloud Scheduler: node-cron in-process.
 *
 * Same cadences the onSchedule functions declared, and both jobs are
 * idempotent by construction, so a missed tick (deploy, crash, host
 * reboot) costs latency and never correctness:
 *
 *  - every 15 min  pull vendor sheets -> quotes. One quote document per
 *    vendor per request (vendor-pull.js keys them), so re-reading an
 *    already-imported row is a no-op.
 *  - hourly        queue overdue-vendor reminders (thresholds measured
 *    in DAYS, deduped per level in reminders.js) and flush quiet-hours
 *    deferred messages (sent==false marker owns idempotency).
 *
 * The run functions are exported bare so the test rig can call them, and
 * so the owner could move either onto a Coolify Scheduled Task hitting
 * `node -e` later without touching logic.
 */

const cron = require("node-cron");
const { pullQuotes } = require("../functions/vendor-pull");
const { queueReminders } = require("../functions/reminders");
const { flushDeferredMessages } = require("../functions/message-flush");
const { twilioConfig, sendWhatsApp } = require("../functions/twilio");

async function runPullOnce(db, { log, fetchImpl = fetch }) {
  const result = await pullQuotes(db, fetchImpl);
  // Written where the owner can see which supplier answered and which
  // sheet is broken, rather than only into the process log.
  await db
    .collection("vendorPulls")
    .add({ at: new Date().toISOString(), ...result })
    .catch(() => {});
  log.info("vendor pull", {
    vendors: (result.vendors || []).length,
    advanced: (result.advanced || []).length,
  });
  return result;
}

async function runRemindersOnce(db, { log }) {
  const result = await queueReminders(db, Date.now());
  let flushed = { released: 0, internal: 0 };
  try {
    flushed = await flushDeferredMessages(db, { sendWhatsApp, twilioConfig });
  } catch (e) {
    log.error("deferred-message flush failed", { error: String(e).slice(0, 400) });
  }
  if (result.queued || flushed.released || flushed.internal) {
    log.info("reminders", { queued: result.queued, ...flushed });
  }
  return { ...result, ...flushed };
}

function startCrons(db, { log }) {
  const jobs = [
    cron.schedule("*/15 * * * *", () =>
      runPullOnce(db, { log }).catch((e) =>
        log.error("vendor pull failed", { error: String(e).slice(0, 400) }))),
    // Minute 3, not 0: keeps the hourly job off the quarter-hour ticks
    // so the two never contend for the same Firestore documents.
    cron.schedule("3 * * * *", () =>
      runRemindersOnce(db, { log }).catch((e) =>
        log.error("reminders failed", { error: String(e).slice(0, 400) }))),
  ];
  return {
    stop() {
      for (const j of jobs) j.stop();
    },
  };
}

module.exports = { startCrons, runPullOnce, runRemindersOnce };
