"use strict";

/**
 * TEMPORARY — the cutover migration endpoint (apply route B).
 *
 *   POST /admin/migration/quotation-apply
 *
 * Why this exists: the docker-exec apply route
 * (phase-a/CUTOVER-APPLY-ROUTE.md) needs host shell access to the
 * backend container, which is unavailable (SSH blocked). This
 * endpoint receives the sheet export over HTTPS and runs the SAME
 * proven migration the CLIs run (functions/quotation-migrate.js:
 * buildMigration / applyMigration / renderReport) with the
 * server's own Admin SDK handle. No forked logic.
 *
 * Safety mirrors tool/migrate/quotation-migrate-prod.mjs exactly:
 *   - dry-run by default: builds the plan, returns the report +
 *     summary, writes NOTHING;
 *   - a write needs body.apply === true AND
 *     body.confirmProductionCutover === true;
 *   - every numbering gate must PASS (Issued = present + gaps) —
 *     a FAIL (or no gates at all) is a 422 before any write;
 *   - the resolved project must be the production project
 *     "mavensfly" (FIRESTORE_EMULATOR_HOST excepted — a rehearsal);
 *   - applyMigration is idempotent (deterministic ids, counters
 *     merge + never lower, source:"native" docs never clobbered),
 *     so a re-run after a partial failure is safe.
 *
 * Auth is NOT invented here: app.js passes the existing staff gate
 * (requireStaff with the dedicated `migration.apply` permission —
 * super admins and systemAdmin pass; nobody else holds the key).
 * The gate runs BEFORE the body parser, so an unauthenticated
 * 25 MB upload is refused before it is parsed.
 *
 * Body (JSON, route-level limit ~25 MB — the global parser is
 * 64kb, which is why app.js registers this route before it):
 *   { files: { "<TAB NAME>": "<csv text>" | "<json text>" | [rows] },
 *     apply: false, confirmProductionCutover: false }
 *
 * Tab values accept the same two shapes the CLI's readExport
 * accepts: CSV text (csvToRows) or JSON (an array of row objects,
 * or { rows: [...] }) — tonight's shadow exports are JSON files,
 * so the packing command embeds each file's raw text.
 *
 * REMOVAL: this file + its registration in server/app.js come out
 * in the follow-up push right after cutover. See
 * phase-a/CUTOVER-ENDPOINT-NOTE.md.
 */

const express = require("express");
const {
  KNOWN_TABS, csvToRows, buildMigration, applyMigration,
  renderReport, PRODUCTION_PROJECT,
} = require("../functions/quotation-migrate.js");

const ROUTE = "/admin/migration/quotation-apply";
const DEFAULT_BODY_LIMIT = "25mb";

/**
 * The `files` payload -> the `tabs` shape buildMigration wants:
 * { "<TAB NAME>": [row objects keyed by S1 headers] }. Mirrors
 * readExport in tool/migrate/quotation-migrate-prod.mjs: known
 * tabs keep their canonical name (matched case-insensitively),
 * unknown tabs are kept under their upper-cased name so the report
 * can inventory them as present-but-not-imported. Throws a clean
 * Error (tab named) on an unparseable value — the route turns it
 * into a 400.
 */
function tabsFromFiles(files) {
  const tabs = {};
  for (const [rawName, value] of Object.entries(files || {})) {
    const name = String(rawName || "").trim();
    if (!name) continue;
    const canonical = KNOWN_TABS.find(
      (t) => t.toLowerCase() === name.toLowerCase()) || name.toUpperCase();
    tabs[canonical] = rowsFromValue(name, value);
  }
  return tabs;
}

function rowsFromValue(tabName, value) {
  if (Array.isArray(value)) return value;
  if (value && typeof value === "object" && Array.isArray(value.rows)) {
    return value.rows;
  }
  if (typeof value !== "string") {
    throw new Error(`tab "${tabName}": value must be CSV text, JSON ` +
      `text, or an array of rows`);
  }
  const text = value.trim();
  if (text.startsWith("[") || text.startsWith("{")) {
    let parsed;
    try {
      parsed = JSON.parse(text);
    } catch (e) {
      throw new Error(`tab "${tabName}": invalid JSON ` +
        `(${String((e && e.message) || e).slice(0, 120)})`);
    }
    if (Array.isArray(parsed)) return parsed;
    if (parsed && Array.isArray(parsed.rows)) return parsed.rows;
    throw new Error(`tab "${tabName}": JSON value is not a row array`);
  }
  return csvToRows(value).rows;
}

/** The pre-write summary the operator reads. Same shape the prod
 * CLI prints (summarisePlan in quotation-migrate-prod.mjs). */
function summarisePlan(plan, projectId) {
  const perCollection = {};
  for (const d of plan.docs) {
    perCollection[d.collection] = (perCollection[d.collection] || 0) + 1;
  }
  return {
    projectId,
    totalDocs: plan.stats.totalDocs,
    perCollection,
    netPkrSum: plan.stats.quotations.netPkrSum,
    conflicts: plan.conflicts.length,
    gates: plan.gates,
    seeds: plan.seeds,
  };
}

/**
 * The production gate, mirrored from assertProductionGate in
 * tool/migrate/quotation-migrate-prod.mjs. Returns { ok } or
 * { ok:false, reason }. Refuses when: no numbering gates at all
 * (empty/broken export), any gate FAILs, or (outside an emulator
 * rehearsal) the resolved project is not the production project.
 */
function assertEndpointGate(plan, projectId, env = process.env) {
  if (!plan.gates || !plan.gates.length) {
    return { ok: false, reason:
      "no numbering gates in the plan — the export carries no " +
      "readable QUOTATION NUMBER CONTROL rows; refusing" };
  }
  const failed = plan.gates.filter((g) => !g.ok);
  if (failed.length) {
    return { ok: false, reason:
      "numbering gate FAIL: " + failed.map((g) =>
        `${g.series}-${g.year} Issued ${g.issued} != present ` +
        `${g.present} + gaps ${g.gaps}`).join("; ") +
      " — refusing to write" };
  }
  const emulator = !!(env && env.FIRESTORE_EMULATOR_HOST);
  if (!emulator &&
      String(projectId || "").toLowerCase() !== PRODUCTION_PROJECT) {
    return { ok: false, reason:
      `resolved project "${projectId}" is not the production ` +
      `project "${PRODUCTION_PROJECT}" — refusing` };
  }
  return { ok: true };
}

/**
 * Registers POST /admin/migration/quotation-apply on `app`.
 *
 * MUST be called before app.js's global 64kb JSON parser: the
 * route-level 25 MB parser below has to see the export first, or
 * every real payload dies as 413 in the global parser.
 *
 * Options:
 *   db        the server's Firestore admin handle (required)
 *   log       { info, warn, error } (required by convention)
 *   gate      async (req) -> { ok, email } | { ok:false, status,
 *             error } — app.js passes requireStaff("migration.apply")
 *   projectId resolved project; defaults to
 *             env.FIREBASE_PROJECT_ID || "mavensfly" (server/index.js)
 *   env       environment for the emulator check (tests)
 *   bodyLimit route-level JSON limit (default "25mb"; tests shrink it)
 */
function registerMigrationRoutes(app, {
  db, log, gate, projectId, env = process.env,
  bodyLimit = DEFAULT_BODY_LIMIT,
} = {}) {
  const resolvedProject = projectId ||
    (env && env.FIREBASE_PROJECT_ID) || PRODUCTION_PROJECT;
  const say = (level, msg, meta) => {
    try { if (log && typeof log[level] === "function") log[level](msg, meta); }
    catch { /* logging must never break the route */ }
  };
  // One apply at a time. applyMigration is idempotent, but two
  // concurrent applies interleaving get/set pairs would make the
  // "written" counts in each response a lie about the other.
  let applyInFlight = false;

  // Auth BEFORE the parser: the gate reads only headers, so an
  // unauthenticated 25 MB upload is refused before a byte is parsed.
  const authFirst = async (req, res, next) => {
    try {
      const g = await gate(req);
      if (!g || !g.ok) {
        res.status((g && g.status) || 403)
          .json({ error: (g && g.error) || "not authorised" });
        return;
      }
      req.migrationGate = g;
      next();
    } catch (e) {
      next(e);
    }
  };

  app.post(ROUTE, authFirst,
    express.json({ limit: bodyLimit }),
    async (req, res, next) => {
      const by = (req.migrationGate && req.migrationGate.email) || "";
      try {
        const body = req.body || {};
        const files = body.files;
        if (!files || typeof files !== "object" || Array.isArray(files) ||
            !Object.keys(files).length) {
          say("warn", "migration quotation-apply refused: no files",
            { by });
          res.status(400).json({ error:
            "body.files must be a non-empty object of " +
            "{ \"<TAB NAME>\": \"<csv or json text>\" }" });
          return;
        }

        let tabs;
        try {
          tabs = tabsFromFiles(files);
        } catch (e) {
          say("warn", "migration quotation-apply refused: bad tab",
            { by, error: String((e && e.message) || e).slice(0, 200) });
          res.status(400).json({
            error: String((e && e.message) || e).slice(0, 300) });
          return;
        }

        const now = new Date();
        const plan = buildMigration(tabs, { now });
        const summary = summarisePlan(plan, resolvedProject);
        const gatesOk = plan.gates.length > 0 &&
          plan.gates.every((g) => g.ok);

        // A gate FAIL (or no gates at all) is a 422 in EVERY mode —
        // the operator must see the report and fix the export, and
        // nothing is ever written from a failed plan.
        if (!gatesOk) {
          const gateCheck = assertEndpointGate(plan, resolvedProject, env);
          say("warn", "migration quotation-apply refused: gates", {
            by, totalDocs: summary.totalDocs,
            netPkrSum: summary.netPkrSum,
            reason: gateCheck.reason || "gate FAIL",
          });
          res.status(422).json({
            error: gateCheck.reason || "numbering gate FAIL",
            mode: "refused", summary, report: renderReport(plan),
          });
          return;
        }

        const wantsApply = body.apply === true &&
          body.confirmProductionCutover === true;
        if (!wantsApply) {
          say("info", "migration quotation-apply dry-run", {
            by, totalDocs: summary.totalDocs,
            netPkrSum: summary.netPkrSum, gatesOk,
            applyRequested: body.apply === true,
          });
          res.status(200).json({
            mode: "dry-run", summary, report: renderReport(plan),
          });
          return;
        }

        // Both flags present: the project gate is the last refusal
        // before the first write (gates already proven above).
        const gateCheck = assertEndpointGate(plan, resolvedProject, env);
        if (!gateCheck.ok) {
          say("warn", "migration quotation-apply refused: project", {
            by, totalDocs: summary.totalDocs, reason: gateCheck.reason,
          });
          res.status(422).json({
            error: gateCheck.reason, mode: "refused",
            summary, report: renderReport(plan),
          });
          return;
        }

        if (applyInFlight) {
          say("warn", "migration quotation-apply refused: busy", { by });
          res.status(409).json({ error:
            "a migration apply is already running — wait for it, " +
            "then re-run (the apply is idempotent)" });
          return;
        }

        applyInFlight = true;
        let applied;
        try {
          applied = await applyMigration(db, plan, { now });
        } catch (e) {
          say("error", "migration quotation-apply FAILED partway", {
            by, totalDocs: summary.totalDocs,
            error: String((e && e.message) || e).slice(0, 300),
          });
          res.status(500).json({
            error: "apply failed partway — nothing is corrupted: " +
              "re-run the same payload (the apply is idempotent)",
            cause: "apply_failed",
            detail: String((e && e.message) || e).slice(0, 300),
            mode: "failed", summary,
          });
          return;
        } finally {
          applyInFlight = false;
        }

        say("info", "migration quotation-apply APPLIED", {
          by, totalDocs: summary.totalDocs,
          netPkrSum: summary.netPkrSum,
          written: applied.written,
          skippedNative: applied.skippedNative.length,
        });
        res.status(200).json({
          mode: "applied",
          summary,
          applied: {
            written: applied.written,
            skippedNative: applied.skippedNative.length,
            counterNotes: applied.counterNotes,
            rateVersion: applied.rateVersion,
          },
          report: renderReport(plan, { applied }),
        });
      } catch (e) {
        next(e);
      }
    });

  // Body-parser failures on THIS route get clean answers, not the
  // global handler's 500: oversized -> 413, malformed JSON -> 400.
  // eslint-disable-next-line no-unused-vars
  app.use(ROUTE, (err, req, res, next) => {
    if (res.headersSent) return;
    if (err && err.type === "entity.too.large") {
      say("warn", "migration quotation-apply refused: body too large",
        { limit: bodyLimit });
      res.status(413).json({ error:
        `request body exceeds the ${bodyLimit} limit for this route` });
      return;
    }
    if (err instanceof SyntaxError ||
        (err && err.type === "entity.parse.failed")) {
      say("warn", "migration quotation-apply refused: malformed JSON", {});
      res.status(400).json({ error: "request body is not valid JSON" });
      return;
    }
    next(err);
  });
}

module.exports = {
  registerMigrationRoutes, tabsFromFiles, summarisePlan,
  assertEndpointGate, ROUTE,
};
