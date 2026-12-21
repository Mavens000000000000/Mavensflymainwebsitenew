/**
 * Scheduled work, without Cloud Scheduler: node-cron in-process.
 *
 * The vendor pull's cadence is the ADMIN'S (§3a "Pull frequency":
 * 2/5/15/30/60 minutes, default 5): a one-minute tick reads the setting
 * and runs when due, so changing it in the admin takes effect within a
 * minute, no redeploy. A vendor filling a fare the desk cannot see for a
 * quarter of an hour is lost turnaround time.
 *
 * Both jobs stay idempotent by construction, so a missed tick (deploy,
 * crash, host reboot) costs latency and never correctness: one quote
 * document per vendor per request; reminders deduped per level; the
 * hourly flush keyed on the sent==false marker; backup escalation
 * guarded by fanout.escalated.
 */

const cron = require("node-cron");
const { pullQuotes } = require("../functions/vendor-pull");
const { queueReminders } = require("../functions/reminders");
const { flushDeferredMessages } = require("../functions/message-flush");
const { escalateToBackups } = require("../functions/request-fanout");
const { twilioConfig, sendWhatsApp } = require("../functions/twilio");
const { runFastReminders } = require("../functions/fast-reminder");
const { count, report } = require("../functions/read-meter");
const { runQuoteFallback } = require("../functions/quote-fallback");
const { notifyCustomerWhatsApp } = require("../functions/customer-email");
const { validateAllTemplates } = require("../functions/wa-validate");

const PULL_CHOICES = [2, 5, 15, 30, 60];

/**
 * The admin's pull cadence, cached.
 *
 * The minute tick read `settings/integrations` sixty times an hour to
 * decide whether it was time to pull — 1,440 document reads a day to
 * answer a question whose answer changes about once a year. Cached for
 * five minutes, so an admin who changes the interval sees it apply
 * within five minutes rather than one. That is the whole cost, and it
 * buys back ~1,150 reads a day.
 */
let pullMinutesCache = { at: 0, value: 5 };
const PULL_TTL_MS = 5 * 60000;

async function pullMinutes(db, now = Date.now()) {
  if (now - pullMinutesCache.at < PULL_TTL_MS) return pullMinutesCache.value;
  const s = count("cron:pull-interval",
    await db.doc("settings/integrations").get()).data() || {};
  const n = Number(s.pullMinutes);
  const value = PULL_CHOICES.includes(n) ? n : 5;
  pullMinutesCache = { at: now, value };
  return value;
}

async function runPullOnce(db, { log, fetchImpl = fetch }) {
  const result = await pullQuotes(db, fetchImpl);
  // Written where the owner can see which supplier answered and which
  // sheet is broken, rather than only into the process log — but ONLY
  // when the pull actually did or found something. At the two-minute
  // cadence the old unconditional add() wrote ~720 identical "nothing
  // happened" documents a day into a collection nothing prunes, which
  // is a slow leak of storage and of every future read over it.
  // pullQuotes returns { vendors: [{result, written, ...}], advanced }.
  // "Something happened" = a quote row was written, a request advanced,
  // or a vendor failed — a clean sweep of "ok, written: 0" is the
  // every-two-minutes heartbeat nobody needs a document for.
  const worthRecording =
    (result.advanced || []).length > 0 ||
    (result.vendors || []).some((v) =>
      (v.written || 0) > 0 || (v.bookings || 0) > 0 ||
      /^(failed|transient)/.test(String(v.result || "")));
  if (worthRecording) {
    await db
      .collection("vendorPulls")
      .add({ at: new Date().toISOString(), ...result })
      .catch(() => {});
  }
  log.info("vendor pull", {
    vendors: (result.vendors || []).length,
    advanced: (result.advanced || []).length,
  });
  return result;
}

/**
 * Web-native quotation crons (Phase A Batch 4): auto-expire — the
 * native successor of the sheet's dailyMaintenance expiry sub-step
 * (Sent/Follow-up past Valid Until -> Expired) — and the nightly
 * integrity report (the reconcile successor). Both live in
 * functions/quotation-native.js and ship DARK behind
 * QUOTATION_ENGINE: with the flag on "sheet" they return
 * { skipped: true } without touching Firestore, so these wrappers
 * stay silent until the Phase C cutover.
 */
async function runQuotationExpireOnce(db, { log }) {
  // eslint-disable-next-line global-require
  const { runQuotationExpire } = require("../functions/quotation-native");
  const r = await runQuotationExpire(db, { log });
  if (r.expired) log.info("quotation expire", r);
  return r;
}

async function runQuotationIntegrityOnce(db, { log }) {
  // eslint-disable-next-line global-require
  const { runQuotationIntegrity } = require("../functions/quotation-native");
  // The job logs its own one-line summary (clean vs findings) and
  // writes the owner-readable report doc; nothing more to say here.
  return runQuotationIntegrity(db, { log });
}

/**
 * Lead follow-up reminders (M16): the server-side twin of the
 * console's sendFollowUpReminders, which only fired when somebody
 * opened the admin console. The sweep claims the same per-day
 * `followupNotified` stamp the console uses, so the two emitters can
 * never both send for one lead on one day — whichever stamps first
 * owns the day. Dark-able via settings/notifications
 * followupRemindersEnabled === false (checked inside the sweep).
 */
async function runFollowupRemindersOnce(db, { log }) {
  // eslint-disable-next-line global-require
  const { runFollowupReminderSweep } =
    require("../functions/lead-followup-alerts");
  // eslint-disable-next-line global-require
  const { queueStaffNotification } =
    require("../functions/notify-outbox.js");
  return runFollowupReminderSweep(db,
    { queue: queueStaffNotification, log });
}

async function runRemindersOnce(db, { log }) {
  const result = await queueReminders(db, Date.now());
  let flushed = { released: 0, internal: 0 };
  try {
    flushed = await flushDeferredMessages(db, { sendWhatsApp, twilioConfig });
  } catch (e) {
    log.error("deferred-message flush failed", { error: String(e).slice(0, 400) });
  }
  let escalation = { escalated: 0 };
  try {
    escalation = await escalateToBackups(db, Date.now());
  } catch (e) {
    log.error("backup escalation failed", { error: String(e).slice(0, 400) });
  }
  if (result.queued || flushed.released || flushed.internal || escalation.escalated) {
    log.info("reminders", { queued: result.queued, ...flushed, ...escalation });
  }
  return { ...result, ...flushed, ...escalation };
}

/** Firestore's "daily free quota spent" error, any wrapping. */
function isQuotaExhausted(e) {
  const s = String(e && e.message ? e.message : e);
  return s.includes("RESOURCE_EXHAUSTED") || s.includes("Quota exceeded");
}

function startCrons(db, { log, messaging = null, driveBackup = null }) {
  let lastPull = 0;
  let fastReminderGate = 0;
  let quoteFallbackGate = 0;
  // Central Leads status refresher: "changed since" watermark, advanced
  // only when the gateway confirmed the update landed.
  let centralRefreshSince = new Date(Date.now() - 3600_000).toISOString();
  let sheetSyncRunning = false;
  // Quota circuit breaker (live outage, 14 Aug 2026): when the Spark
  // plan's daily read quota is spent, EVERY tick fails with
  // RESOURCE_EXHAUSTED — and kept ticking anyway, burning whatever
  // trickle of quota recovered and flooding the container log with an
  // error a minute. One failure now stands the schedulers down for 30
  // minutes; the quota resets at midnight Pacific, so they resume on
  // their own within half an hour of the reset. One log line per hold,
  // not sixty.
  let quotaHoldUntil = 0;
  const quotaHold = (job, e) => {
    quotaHoldUntil = Date.now() + 30 * 60000;
    log.error(`${job}: firestore quota exhausted — crons standing down`, {
      until: new Date(quotaHoldUntil).toISOString(),
      error: String(e).slice(0, 200),
    });
  };
  let outboxSweeping = false;
  let bookingAlertsRunning = false;
  let stayAlertsRunning = false;
  let followupRemindersRunning = false;
  let quotationExpireRunning = false;
  let quotationIntegrityRunning = false;
  const jobs = [
    // The notification queue's second chance.
    //
    // The listener in triggers.js fires on a document CHANGE, which
    // covers a fresh notification and nothing else. A message held for
    // quiet hours or backed off after a Twilio failure changes no more,
    // so without this sweep it would sit in the queue for ever —
    // delivered:false and nobody's job. Every three minutes, bounded,
    // and silent when the queue is empty.
    cron.schedule("*/3 * * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      if (outboxSweeping) return;
      outboxSweeping = true;
      try {
        // eslint-disable-next-line global-require
        const { sweepOutbox } = require("../functions/notify-outbox.js");
        // eslint-disable-next-line global-require
        const { twilioConfig, sendWhatsApp } = require("../functions/twilio");
        const r = await sweepOutbox(db, messaging,
          { sendWhatsApp, twilioConfig });
        if (r.sent || r.failed || r.error) log.info("outbox sweep", r);
      } catch (e) {
        if (isQuotaExhausted(e)) { quotaHold("outbox sweep", e); }
        else {
          log.error("outbox sweep failed",
            { error: String(e).slice(0, 300) });
        }
      } finally {
        outboxSweeping = false;
      }
    }),
    // What a booking owes that nobody edited it into owing.
    //
    // A deadline nine hours away and a task that went overdue at
    // midnight are both news, and neither is a document change — so no
    // listener can see them. Every fifteen minutes, bounded, with
    // derived notification ids so the same deadline is one message a
    // day rather than ninety-six.
    cron.schedule("7-59/15 * * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      if (bookingAlertsRunning) return;
      bookingAlertsRunning = true;
      try {
        // eslint-disable-next-line global-require
        const { runBookingAlertSweep } =
          require("../functions/booking-alerts.js");
        // eslint-disable-next-line global-require
        const { queueStaffNotification } =
          require("../functions/notify-outbox.js");
        await runBookingAlertSweep(db,
          { queue: queueStaffNotification, log });
        // Trips starting within two hours that still have no driver
        // (the Transport dispatch board's bell alert). Its own try, so
        // the sweep above keeps its result and its logging as they were.
        try {
          // eslint-disable-next-line global-require
          const { runTransferNoDriverSweep } =
            require("../functions/board-alerts.js");
          const tr = await runTransferNoDriverSweep(db,
            { queue: queueStaffNotification, log });
          if (tr && tr.error) {
            if (isQuotaExhausted(tr.error)) quotaHold("transfer alerts", tr.error);
            else log.error("transfer alerts failed", { error: tr.error });
          } else if (tr && tr.full) {
            // Stopped at the page cap: some bookings were not checked (C13a).
            log.error("transfer alerts stopped at the page cap", tr);
          } else if (tr && (tr.raised || tr.dropped)) {
            log.info("transfer alerts", tr);
          }
        } catch (e) {
          log.error("transfer alerts failed", { error: String(e).slice(0, 300) });
        }
      } catch (e) {
        if (isQuotaExhausted(e)) { quotaHold("booking alerts", e); }
        else {
          log.error("booking alerts failed",
            { error: String(e).slice(0, 300) });
        }
      } finally {
        bookingAlertsRunning = false;
      }
    }),
    // Stays nobody marked on their check-in day: at 04:23, 05:23, 06:23, 07:23
    // and 08:23 UTC (09:23-13:23 PKT), so a restart or a deploy at 04:23 does
    // not lose the morning; the keys make the later runs harmless. Minute 23
    // is off every other tick (17 4 is the template check; 7/22/37/52 the
    // booking sweep; 11/26/41/56 the follow-ups; 3, */3 and 2-59/5 the others).
    cron.schedule("23 4-8 * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      if (stayAlertsRunning) return;
      stayAlertsRunning = true;
      try {
        // eslint-disable-next-line global-require
        const { runStayUnmarkedSweep } = require("../functions/board-alerts.js");
        // eslint-disable-next-line global-require
        const { queueStaffNotification } = require("../functions/notify-outbox.js");
        const r = await runStayUnmarkedSweep(db, { queue: queueStaffNotification, log });
        if (r && r.error) {
          if (isQuotaExhausted(r.error)) quotaHold("stay alerts", r.error);
          else log.error("stay alerts failed", { error: r.error });
        } else if (r && r.full) {
          log.error("stay alerts stopped at the page cap", r);
        } else if (r && (r.raised || r.dropped)) {
          log.info("stay alerts", r);
        }
      } catch (e) {
        if (isQuotaExhausted(e)) { quotaHold("stay alerts", e); }
        else log.error("stay alerts failed", { error: String(e).slice(0, 300) });
      } finally {
        stayAlertsRunning = false;
      }
    }),
    // Follow-ups fall due on a calendar day, not on a document
    // change — the same reason booking deadlines are swept. Every
    // fifteen minutes, four minutes behind the booking sweep so the
    // two never contend, capped at the console's own 15 per run.
    // The per-day stamp makes a re-sweep a no-op, so a missed tick
    // (deploy, crash) costs latency and never a duplicate.
    cron.schedule("11-59/15 * * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      if (followupRemindersRunning) return;
      followupRemindersRunning = true;
      try {
        await runFollowupRemindersOnce(db, { log });
      } catch (e) {
        if (isQuotaExhausted(e)) { quotaHold("follow-up reminders", e); }
        else {
          log.error("follow-up reminders failed",
            { error: String(e).slice(0, 300) });
        }
      } finally {
        followupRemindersRunning = false;
      }
    }),
    // Minute tick; runs the pull when the admin-configured interval has
    // elapsed. Reading one settings doc a minute costs nothing next to
    // being 10 minutes late on a live fare.
    cron.schedule("* * * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      try {
        const interval = (await pullMinutes(db)) * 60000;
        if (Date.now() - lastPull >= interval) {
          lastPull = Date.now();
          await runPullOnce(db, { log });
        }
      } catch (e) {
        if (isQuotaExhausted(e)) return quotaHold("vendor pull", e);
        log.error("vendor pull failed", { error: String(e).slice(0, 400) });
      }
      // Fast fallback reminders (per-service, admin-armed): minute-level
      // because the configurable delay starts at 5 minutes. One registry
      // read and out when no service has the switch on.
      //
      // The scan gate lives HERE, next to lastPull, because the module
      // that computes it must stay free of hidden state (see
      // functions/fast-reminder.js). Feeding the previous pass's
      // nextScanAt back in is what stops a minute tick from reading the
      // fan-out collection sixty times an hour — the read amplification
      // that exhausted the daily Firestore quota on 14 Aug 2026.
      try {
        const fr = await runFastReminders(db,
          { sendWhatsApp, twilioConfig, scanGateUntil: fastReminderGate });
        if (fr.nextScanAt) fastReminderGate = fr.nextScanAt;
        if (fr.sent || fr.error) log.info("fast reminders", fr);
      } catch (e) {
        if (isQuotaExhausted(e)) return quotaHold("fast reminders", e);
        log.error("fast reminders failed",
          { error: String(e).slice(0, 400) });
      }
      // §11 — the unread-quotation chase. Minute-level because the wait
      // is 15 minutes and rounding it up to the next 5-minute tick would
      // make the admin's number a lie.
      //
      // Cheap by construction: one indexed range query over a
      // collection that is EMPTY whenever no quotation is waiting, and
      // each timer document is deleted the moment it resolves. Nothing
      // here scans a collection that only grows — which is precisely
      // what exhausted the read quota in August.
      try {
        const fb = await runQuoteFallback(db, {
          sendWhatsApp, twilioConfig, notifyCustomerWhatsApp, log,
          scanGateUntil: quoteFallbackGate,
        });
        // The gate lives with the scheduler, not inside the module —
        // same reasoning as fastReminderGate above. Firestore charges a
        // read for a query that matches nothing, and this tick was the
        // single largest read source on live Diagnostics precisely
        // because it asked every minute and almost always found none.
        if (fb.nextScanAt) quoteFallbackGate = fb.nextScanAt;
        if (fb.length) log.info("quote fallback", { checked: fb.length });
      } catch (e) {
        if (isQuotaExhausted(e)) return quotaHold("quote fallback", e);
        log.error("quote fallback failed",
          { error: String(e).slice(0, 400) });
      }
    }),
    // Campaign lead sheets → Leads & CRM, every 5 minutes, HERE — not
    // in the browser. The old importer was a Timer on the admin's
    // Google Sheets screen: close that tab and "auto-sync" silently
    // stopped, which is how a Meta campaign's 3am leads sat unimported
    // until someone opened the console. Minute 2 offset keeps it off
    // the vendor-pull tick. One settings read when idle; the module
    // returns without touching Firestore further when no Gateway URL is
    // configured. Logged only when something happened — an import, or
    // an error — so a quiet night is a quiet log.
    cron.schedule("2-59/5 * * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      // node-cron does not await async callbacks: a pass that outruns
      // five minutes (gateway retries alone can take 90s per call, and
      // the central heal loop appends serially) would overlap the next
      // tick — two concurrent imports racing the same dedupe scan.
      // Same in-flight pattern as healthRefreshing in app.js.
      if (sheetSyncRunning) return;
      sheetSyncRunning = true;
      try {
        // eslint-disable-next-line global-require
        const { runSheetSyncOnce, runCentralStatusRefresh } =
          require("./sheets-import");
        // eslint-disable-next-line global-require
        const { postGateway } = require("../functions/request-fanout");
        // ONE settings read shared by both passes on this tick.
        const settings = count("cron:sheet-sync-settings",
          await db.doc("settings/integrations").get()).data() || {};
        const r = await runSheetSyncOnce(db,
          { postGateway, log, settings });
        if (r.imported || r.errors) log.info("sheet sync", r);
        // Central Leads register: keep Status / Last Updated columns
        // honest. Bounded to what actually changed since the last pass.
        const cr = await runCentralStatusRefresh(db,
          { postGateway, sinceIso: centralRefreshSince, settings });
        centralRefreshSince = cr.nextSince;
        if (cr.updated || cr.error) log.info("central refresh", cr);
        // The booking register's heal pass. The listener in triggers.js
        // covers everything that changes while this process is up; this
        // covers the rest — a booking edited during a deploy, a Gateway
        // outage that has since cleared, or the first sync after the
        // owner connects the sheet. Bounded, and a no-op when every
        // recent booking's mirror is already current.
        // eslint-disable-next-line global-require
        const { runBookingMirrorHeal } =
          require("../functions/booking-mirror.js");
        const bm = await runBookingMirrorHeal(db,
          { postGateway, settings, log });
        if (bm.synced || bm.failed || bm.error) {
          log.info("booking mirror heal", bm);
        }
      } catch (e) {
        if (isQuotaExhausted(e)) { quotaHold("sheet sync", e); }
        else {
          log.error("sheet sync failed",
            { error: String(e).slice(0, 400) });
        }
      } finally {
        sheetSyncRunning = false;
      }
    }),
    // Meta's verdict on a WhatsApp template changes on Meta's clock,
    // not ours: a template approved in June can be rejected in August
    // and the only symptom is that suppliers stop replying. Nobody is
    // going to press Validate every morning, so the machine does — once
    // a day, 04:17 UTC (09:17 PKT, before the desk starts), off every
    // other tick. It writes only when a verdict actually changed.
    cron.schedule("17 4 * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      try {
        const cfg = await twilioConfig(db);
        if (!cfg.sid || !cfg.token) return;
        await validateAllTemplates(db, cfg, { log });
      } catch (e) {
        if (isQuotaExhausted(e)) return quotaHold("wa validation", e);
        log.error("wa template validation failed",
          { error: String(e).slice(0, 400) });
      }
    }),
    // Minute 3, not 0: keeps the hourly job off the pull ticks so the
    // two never contend for the same Firestore documents.
    cron.schedule("3 * * * *", () => {
      if (Date.now() < quotaHoldUntil) return;
      return runRemindersOnce(db, { log }).catch((e) =>
        isQuotaExhausted(e) ? quotaHold("reminders", e)
          : log.error("reminders failed",
            { error: String(e).slice(0, 400) }));
    }),
    // Web-native quotation auto-expire — 01:00 UTC = 06:00 PKT, the
    // sheet trigger's proven 06:00–07:00 Asia/Karachi window
    // (GS-READ #4). Dark until QUOTATION_ENGINE=native: the job
    // returns { skipped: true } and this stays silent.
    cron.schedule("0 1 * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      if (quotationExpireRunning) return;
      quotationExpireRunning = true;
      try {
        await runQuotationExpireOnce(db, { log });
      } catch (e) {
        if (isQuotaExhausted(e)) { quotaHold("quotation expire", e); }
        else {
          log.error("quotation expire failed",
            { error: String(e).slice(0, 400) });
        }
      } finally {
        quotationExpireRunning = false;
      }
    }),
    // Web-native quotation integrity — 21:30 UTC = 02:30 PKT, the
    // nightly reconcile successor: read-only consistency checks
    // (counters vs docs, orphan bookings, audit completeness)
    // written to quotationIntegrityReports for the owner. Dark
    // until the cutover, same as the expire job above.
    cron.schedule("30 21 * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      if (quotationIntegrityRunning) return;
      quotationIntegrityRunning = true;
      try {
        await runQuotationIntegrityOnce(db, { log });
      } catch (e) {
        if (isQuotaExhausted(e)) { quotaHold("quotation integrity", e); }
        else {
          log.error("quotation integrity failed",
            { error: String(e).slice(0, 400) });
        }
      } finally {
        quotationIntegrityRunning = false;
      }
    }),
    // The nightly backup, 02:10 Pakistan time, on the server's own
    // disk (BACKUP_DIR). Silent when no folder is set.
    cron.schedule("10 2 * * *", async () => {
      try {
        // eslint-disable-next-line global-require
        const { backupDir, runBackup } = require("../functions/safeguards.js");
        if (!backupDir()) return;
        const out = await runBackup(db);
        log.info("nightly backup", out);
      } catch (e) {
        log.error("nightly backup failed", { error: String(e) });
      }
    }, { timezone: "Asia/Karachi" }),
    // The copy in the company Google Drive (functions/offsite-backup.js):
    // one good copy a night. A try that failed, or a restart at the
    // wrong moment, is made up for an hour later, before the office
    // opens.
    cron.schedule("20 2-6 * * *", async () => {
      if (!driveBackup || Date.now() < quotaHoldUntil) return;
      try {
        const out = await driveBackup();
        if (out.skipped !== "done") log.info("drive backup", out);
      } catch (e) {
        if (isQuotaExhausted(e)) quotaHold("drive backup", e);
        else log.error("drive backup failed", { error: String(e).slice(0, 400) });
      }
    }, { timezone: "Asia/Karachi" }),
  ];
  return {
    stop() {
      for (const j of jobs) j.stop();
    },
  };
}

module.exports = { startCrons, runPullOnce, runRemindersOnce, pullMinutes,
  runQuotationExpireOnce, runQuotationIntegrityOnce,
  runFollowupRemindersOnce,
  isQuotaExhausted, readReport: report };
