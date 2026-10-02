/**
 * Gateway jobs a restart left behind.
 *
 * POST /admin/gateway writes gatewayJobs/{id} with status "running",
 * answers 202, and only then calls the Apps Script — up to five minutes
 * for a tab migration. On SIGTERM the process stops its listeners and
 * crons and exits; with the 202 already answered there is no open
 * connection to wait for, so a deploy mid-job simply ends it. Nothing
 * on boot or in any cron ever touched the document again: the admin
 * polled for six minutes and was told "Still running — it has NOT
 * failed: check again shortly, do not re-click", the Logs screen
 * showed the job running for ever, and the in-memory lock was gone, so
 * a re-click started a second migration on top of an Apps Script that
 * may still have been painting.
 *
 * Run once at boot, after the listeners start. A job still "running"
 * from before the longest action could possibly take is a job this
 * process did not start and cannot finish; it is marked failed with a
 * sentence that tells the operator what to do before re-running.
 */

/** Longer than the longest Gateway policy (syncVendorTabs: 300 s). */
const STALE_AFTER_MS = 10 * 60000;

async function reapStaleGatewayJobs(db, { now = Date.now, log = null,
  maxAgeMs = STALE_AFTER_MS } = {}) {
  let snap;
  try {
    snap = await db.collection("gatewayJobs")
      .where("status", "==", "running").get();
  } catch (e) {
    return { error: String(e).slice(0, 200) };
  }
  const cutoff = now() - maxAgeMs;
  let reaped = 0;
  for (const doc of snap.docs || []) {
    const d = doc.data() || {};
    const at = Date.parse(String(d.at || ""));
    if (Number.isFinite(at) && at > cutoff) continue;
    try {
      await doc.ref.update({
        status: "failed",
        error: "the server restarted during this job — check the sheet " +
          "before re-running it",
        finishedAt: new Date(now()).toISOString(),
        reapedAt: new Date(now()).toISOString(),
      });
      reaped++;
      if (log && log.warn) {
        log.warn("gateway job left running by a restart marked failed",
          { id: doc.id, action: d.action || "", by: d.by || "" });
      }
    } catch (e) {
      if (log && log.error) {
        log.error("could not reap a stale gateway job",
          { id: doc.id, error: String(e).slice(0, 200) });
      }
    }
  }
  return { scanned: (snap.docs || []).length, reaped };
}

module.exports = { reapStaleGatewayJobs, STALE_AFTER_MS };
