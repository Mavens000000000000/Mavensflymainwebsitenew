// Google Sheet → Leads & CRM import, SERVER-SIDE.
//
// ── WHY THIS LIVES ON THE SERVER ───────────────────────────────────────
//
// The importer used to run only in the admin's BROWSER: a Timer on the
// Google Sheets screen synced every five minutes — while that screen
// was open, in that one tab, on that one device. Close the laptop and
// "auto-sync" silently stopped; the subtitle promising five-minute
// imports was true only in the narrow sense a lawyer would accept.
// A Meta campaign generates leads at 3am. The importer has to be where
// the uptime is.
//
// The read itself goes through the Gateway (readLeadsSheet, v19+): the
// Apps Script runs as the owner's Google account, so the campaign sheet
// stays PRIVATE. No API key, no link-sharing, no CSV endpoint.
//
// ── FIELD MAPPING ──────────────────────────────────────────────────────
//
// A Meta Lead Ads CSV export names its columns full_name, phone_number,
// created_time, platform … — none of which the CRM's mapping dialog
// defaults guessed, so an unconfigured connection imported every lead
// as "Sheet lead" with the real name buried in form answers. The
// synonym table below resolves each CRM field against the actual
// header row; an explicit mapping saved by the admin always wins, and
// every unmapped column still lands as a custom form answer. A synonym
// change here must be mirrored in guessSheetMapping in
// lib/data/sheets/sheets_sync.dart (the browser fallback importer) —
// tool/rules/leadsync.test.mjs pins the two tables against each other.
"use strict";

const FIELD_SYNONYMS = {
  name: ["full_name", "full name", "name", "customer name", "your name"],
  phone: ["phone_number", "phone number", "phone", "whatsapp", "mobile",
    "contact number", "contact"],
  email: ["email", "e-mail", "email_address", "mail"],
  city: ["city", "city_name", "your city", "location"],
  service: ["service", "package", "which_service", "interested in",
    "destination"],
  message: ["message", "details", "requirement", "comments", "notes"],
  createdAt: ["created_time", "created time", "timestamp", "created",
    "submitted at", "date"],
};

// Meta exports carry the leadgen id — stable per lead, unlike a content
// hash, which turns into a "new lead" the moment someone edits a cell.
const ID_COLUMNS = ["id", "lead_id", "leadgen_id", "lead id", "leadgen id"];

// Meta's platform column says where the form was filled. The CRM shows
// this as the lead's source instead of a generic "google-sheet".
const PLATFORM_COLUMNS = ["platform", "source"];

function sourceFromPlatform(value) {
  const v = String(value || "").toLowerCase();
  if (v.includes("ig") || v.includes("insta")) return "instagram";
  if (v.includes("fb") || v.includes("face")) return "facebook";
  return "";
}

/** Column index per CRM field: the saved mapping wins, synonyms fill
 *  the gaps, and no column serves two fields. */
function resolveColumns(headers, savedMapping) {
  const lower = headers.map((h) => String(h || "").trim().toLowerCase());
  const used = new Set();
  const cols = {};
  const saved = savedMapping || {};
  for (const field of Object.keys(FIELD_SYNONYMS)) {
    const savedHeader = String(saved[field] || "").toLowerCase();
    if (savedHeader) {
      const i = lower.indexOf(savedHeader);
      if (i !== -1 && !used.has(i)) { cols[field] = i; used.add(i); }
      continue; // an explicit mapping is never overridden by a guess
    }
    let hit = -1;
    for (const syn of FIELD_SYNONYMS[field]) {
      // exact beats contains: "email" must not grab "email_opt_in"
      const exact = lower.findIndex((h, i) => !used.has(i) && h === syn);
      if (exact !== -1) { hit = exact; break; }
    }
    if (hit === -1) {
      for (const syn of FIELD_SYNONYMS[field]) {
        const part = lower.findIndex(
          (h, i) => !used.has(i) && h !== "" && h.includes(syn));
        if (part !== -1) { hit = part; break; }
      }
    }
    if (hit !== -1) { cols[field] = hit; used.add(hit); }
  }
  const idCol = lower.findIndex((h) => ID_COLUMNS.includes(h));
  const platformCol = lower.findIndex((h) => PLATFORM_COLUMNS.includes(h));
  return { cols, used, idCol, platformCol };
}

/** The browser importer's row fingerprint, ported verbatim so re-syncing
 *  a sheet the OLD client already imported does not duplicate its rows.
 *  (Dart-on-web ran this exact arithmetic in JS doubles; running the
 *  same expressions here reproduces the same keys.) */
function fingerprint(s) {
  let h1 = 0x811c9dc5;
  let h2 = 0x01000193;
  for (let i = 0; i < s.length; i++) {
    const code = s.charCodeAt(i);
    h1 = ((h1 ^ code) * 16777619) & 0x7FFFFFFF;
    h2 = ((h2 + code) * 31 + code) & 0x7FFFFFFF;
  }
  return `${h1.toString(36)}-${h2.toString(36)}`;
}

/**
 * Sync one connection: read the sheet through the Gateway, import every
 * row the CRM has not seen, and record the truth (counts, error, time)
 * on the connection document. With dryRun, everything is computed and
 * NOTHING is written — the "Test connection" answer.
 */
async function syncLeadSheet(db, settings, conn,
  { postGateway, dryRun = false, now = () => new Date() } = {}) {
  const payload = {
    token: settings.sheetToken || "",
    action: "readLeadsSheet",
    sheetId: conn.sheetId,
  };
  if (conn.tabName) payload.tab = conn.tabName;
  else if (conn.gid) payload.gid = conn.gid;

  const stamp = (patch) => dryRun ? Promise.resolve() :
    db.collection("sheetConnections").doc(conn.id)
      .set(patch, { merge: true });

  let parsed;
  try {
    const r = await postGateway(settings.gatewayUrl, payload);
    parsed = r.parsed;
    if (!r.ok || !parsed || parsed.ok !== true) {
      throw new Error((parsed && parsed.error) || r.body ||
        "gateway unreachable");
    }
  } catch (e) {
    const msg = String(e.message || e);
    const friendly = msg.includes("unknown action")
      ? "the live Gateway is older than v19 and cannot read lead " +
        "sheets — open the Apps Script, Manage deployments, edit the " +
        "ACTIVE deployment, Version: New version, Deploy"
      : msg.slice(0, 300);
    await stamp({
      lastSyncAt: now().toISOString(), lastError: friendly,
      status: "error",
    });
    return { ok: false, error: friendly, imported: 0, skipped: 0 };
  }

  const rows = parsed.rows || [];
  if (rows.length === 0) {
    await stamp({
      lastSyncAt: now().toISOString(), lastError: "",
      status: "connected", headers: [], lastImported: 0, lastSkipped: 0,
    });
    return { ok: true, imported: 0, skipped: 0, unusable: 0,
      totalRows: 0, headers: [], tab: parsed.tab || "" };
  }

  const headers = rows[0].map((h) => String(h || "").trim());
  const dataRows = rows.slice(1);
  const { cols, used, idCol, platformCol } =
    resolveColumns(headers, conn.mapping);
  const cell = (row, i) =>
    i >= 0 && i < row.length ? String(row[i] ?? "").trim() : "";

  // ── Unchanged-sheet fast path ────────────────────────────────────────
  // The cron calls this every 5 minutes for every connection, and the
  // dedupe scan below reads EVERY imported inquiry each time — a cost
  // that grew with campaign lifetime while, most ticks, the sheet had
  // not changed at all. Row count + a fingerprint of the last data row
  // detects "nothing new" without a single Firestore read; any append,
  // edit or reorder changes the mark and the full pass runs as before.
  // A recorded central-register failure also forces the full pass, so
  // the healing sweep still gets its retry.
  const lastDataRow = [...dataRows].reverse()
    .find((r) => r.some((v) => String(v ?? "").trim() !== ""));
  const sheetMark = `${dataRows.length}:` +
    (lastDataRow ? fingerprint(lastDataRow.join("\u0001")) : "empty");
  if (!dryRun && conn.sheetMark === sheetMark &&
      !(conn.lastCentralError || "")) {
    return { ok: true, imported: 0, skipped: 0, unusable: 0,
      totalRows: dataRows.length, headers, mappedFields: {},
      tab: parsed.tab || "", truncated: parsed.truncated === true,
      unchanged: true };
  }

  // Keys of rows already imported for this connection. Both key
  // namespaces are honoured: `id:` (stable Meta lead id, this importer)
  // and the bare content fingerprint (the legacy browser importer) — so
  // switching importers never re-imports a lead.
  // eslint-disable-next-line global-require
  const { count } = require("../functions/read-meter.js");
  const existing = count("sheetsync:dedupe",
    await db.collection("inquiries")
      .where("sheetConnectionId", "==", conn.id).get());
  const seen = new Set();
  for (const d of existing.docs) {
    const k = d.data().sheetRowKey;
    if (typeof k === "string") seen.add(k);
  }

  let imported = 0, skipped = 0, unusable = 0;
  // Non-empty when the Central Leads append failed this pass. It must
  // outlive the success stamp below, which used to blank every trace.
  let centralFailed = "";
  const duplicateCounter = new Map();
  const preview = [];
  const centralQueue = [];
  let batch = dryRun ? null : db.batch();
  let pending = 0;

  for (const row of dataRows) {
    if (row.every((v) => String(v ?? "").trim() === "")) continue;
    const metaId = cell(row, idCol);
    // U+0001 as the join separator, exactly like the browser importer:
    // it is what stops ["ab","c"] and ["a","bc"] hashing identically,
    // and every legacy key was minted with it.
    const base = fingerprint(row.join("\u0001"));
    const n = (duplicateCounter.get(base) || 0) + 1;
    duplicateCounter.set(base, n);
    const legacyKey = n === 1 ? base : `${base}#${n}`;
    const key = metaId ? `id:${metaId}` : legacyKey;
    if (seen.has(key) || (metaId && seen.has(legacyKey))) {
      skipped++;
      continue;
    }
    seen.add(key);

    const name = cell(row, cols.name ?? -1);
    const phone = cell(row, cols.phone ?? -1);
    if (name === "" && phone === "") {
      unusable++; // nothing to contact — counted, never silently eaten
      continue;
    }
    const answers = {};
    for (let i = 0; i < headers.length; i++) {
      if (!used.has(i) && i !== idCol && i !== platformCol &&
          headers[i] !== "" && cell(row, i) !== "") {
        answers[headers[i]] = cell(row, i);
      }
    }
    const createdRaw = cell(row, cols.createdAt ?? -1);
    const createdMs = Date.parse(createdRaw);
    const createdAt = Number.isFinite(createdMs)
      ? new Date(createdMs).toISOString() : now().toISOString();
    const doc = {
      // Bulk-written: the vendor fan-out's onCreate trigger must skip
      // these — 300 historical Meta rows are a backfill, not 300 new
      // procurement requests (see the browser importer for the full
      // incident description).
      fanout: { done: true, skipped: "bulk import" },
      name: name === "" ? "Sheet lead" : name,
      phone,
      email: cell(row, cols.email ?? -1),
      city: cell(row, cols.city ?? -1),
      service: cell(row, cols.service ?? -1),
      message: cell(row, cols.message ?? -1),
      campaign: conn.campaign || conn.name || "",
      source: sourceFromPlatform(cell(row, platformCol)) || "google-sheet",
      sheetSource: conn.name || "",
      sheetConnectionId: conn.id,
      sheetRowKey: key,
      formAnswers: answers,
      dept: conn.dept || "sales",
      status: "new",
      handled: false,
      paymentStatus: "pending",
      docsStatus: "pending",
      createdAt,
      importedAt: now().toISOString(),
    };
    if (dryRun) {
      if (preview.length < 3) preview.push({ name: doc.name,
        phone: doc.phone, source: doc.source, createdAt });
    } else {
      const ref = db.collection("inquiries").doc();
      // Available to claim (functions/lead-ownership.js).
      if (typeof doc.handledBy !== "string") {
        doc.handledBy = "";
        doc.handledByName = "";
      }
      batch.set(ref, doc);
      centralQueue.push({ id: ref.id, doc });
      pending++;
      if (pending >= 400) {
        await batch.commit();
        batch = db.batch();
        pending = 0;
      }
    }
    imported++;
  }
  if (!dryRun && pending > 0) await batch.commit();

  // ── The master register (§8): imported leads land there too ─────────
  // These docs carry fanout.done, so the vendor fan-out (where website
  // leads pick up their central row) never sees them. Appended here
  // instead — idempotent on the register's Request Number, best-effort,
  // and never allowed to fail the import that already committed.
  if (!dryRun &&
      settings.centralLeadsSheetId && settings.centralLeadsEnabled !== false) {
    // Heal earlier register failures too: `existing` was already read
    // for dedupe, so docs that never got their centralLead stamp cost
    // nothing extra to find. Bounded, and the append is idempotent.
    let retries = 0;
    for (const d of existing.docs) {
      const data = d.data();
      if ((data.centralLead || {}).ok === true) continue;
      if (retries >= 50) break;
      retries++;
      centralQueue.push({ id: d.id, doc: data });
    }
  }
  if (!dryRun && centralQueue.length &&
      settings.centralLeadsSheetId && settings.centralLeadsEnabled !== false) {
    // eslint-disable-next-line global-require
    const { appendCentralLead } = require("../functions/central-leads");
    for (const { id, doc } of centralQueue) {
      const req = {
        // An imported lead has no MF-REQ number; its CRM document id is
        // its stable register identity.
        number: `CRM-${id}`,
        at: doc.importedAt,
        customer: { name: doc.name, phone: doc.phone, email: doc.email,
          city: doc.city },
        service: doc.service || "campaign lead",
        title: doc.campaign, source: doc.source, campaign: doc.campaign,
        campaignId: "", details: doc,
      };
      const r = await appendCentralLead(settings, req, { documents: 0 },
        { postGateway });
      if (r.error) {
        // One warning per pass is enough; the cron retries next tick
        // and the append is idempotent.
        await stamp({ lastCentralError: r.error });
        centralFailed = r.error;
        break;
      }
      await db.collection("inquiries").doc(id).set({
        centralLead: { ok: true, at: now().toISOString() },
      }, { merge: true });
    }
  }

  const mappedFields = {};
  for (const [f, i] of Object.entries(cols)) mappedFields[f] = headers[i];

  if (!dryRun) {
    // ── A FAILURE THAT BLANKED ITS OWN EVIDENCE ────────────────────
    //
    // When appendCentralLead fails, that lead and every one queued
    // behind it never reach the owner's master register. The failure
    // was recorded in `lastCentralError` — a field NOTHING reads but
    // the fast-path guard above — and then this very stamp set
    // `lastError: ""` and `status: "connected"` a few lines later.
    //
    // The Google Sheets screen derives its health pill from exactly
    // those two fields, so it went green and said "last run: N new,
    // M known"; the cron logged `errors: 0`; and the leads were
    // simply not in the register. Nobody had anything to notice.
    //
    // The CRM import genuinely did succeed, so `status` stays
    // "connected" — but `lastError` carries the real problem, which is
    // what turns the pill and puts the sentence in front of a person.
    await stamp({
      lastSyncAt: now().toISOString(),
      lastError: centralFailed
        ? `imported ${imported} lead(s) to the CRM, but the Central ` +
          `Leads register did not accept them: ${centralFailed}`
        : "",
      status: "connected", headers,
      lastImported: imported, lastSkipped: skipped,
      lastUnusable: unusable,
      importedCount: (conn.importedCount || 0) + imported,
      // The unchanged-sheet mark for the next tick's fast path.
      sheetMark,
    });
    if (imported > 0) {
      // This reached the in-app bell and NOTHING else: it wrote only
      // `notifications`, never the outbox, so a campaign's overnight
      // leads were visible to whoever next opened the console and to
      // nobody's phone.
      // eslint-disable-next-line global-require
      const { queueStaffNotification } =
        require("../functions/notify-outbox.js");
      await queueStaffNotification(db, {
        title: `${imported} new lead(s) from "${conn.name}"`,
        body: conn.campaign ? `Campaign: ${conn.campaign}`
          : "Google Sheet sync",
        type: "sheet",
        dept: conn.dept || "sales",
        byEmail: "server",
        at: now().toISOString(),
      }).catch(() => {});
    }
  }

  return { ok: true, imported, skipped, unusable,
    // Surfaced so the cron counts this pass as an error rather than
    // logging `errors: 0` over leads that never reached the register.
    ...(centralFailed ? { centralError: centralFailed } : {}),
    totalRows: dataRows.length, headers, mappedFields,
    tab: parsed.tab || "", truncated: parsed.truncated === true,
    ...(dryRun ? { dryRun: true, preview } : {}) };
}

/** One pass over every enabled auto-sync connection. Per-connection
 *  errors are recorded on that connection and never stop the others. */
async function runSheetSyncOnce(db, { postGateway, log,
  settings: settingsIn = null }) {
  // The cron passes one settings snapshot into both this and
  // runCentralStatusRefresh — the tick used to read the same document
  // twice, 576 reads a day to hold one unchanged configuration.
  const settings = settingsIn ||
    (await db.doc("settings/integrations").get()).data() || {};
  if (!settings.gatewayUrl) return { ran: 0, imported: 0, errors: 0 };
  const snap = await db.collection("sheetConnections").get();
  let ran = 0, imported = 0, errors = 0;
  for (const d of snap.docs) {
    const conn = { id: d.id, ...d.data() };
    if (conn.enabled === false || conn.autoSync === false) continue;
    ran++;
    try {
      const r = await syncLeadSheet(db, settings, conn, { postGateway });
      if (r.ok) imported += r.imported;
      if (!r.ok || r.centralError) {
        errors++;
        if (r.centralError) {
          log.error("central register did not accept leads", {
            connection: conn.id, imported: r.imported,
            error: String(r.centralError).slice(0, 300) });
        }
      }
    } catch (e) {
      errors++;
      log.error("sheet sync failed", { connection: conn.id,
        error: String(e).slice(0, 300) });
    }
  }
  return { ran, imported, errors };
}

/**
 * Refresh the register's status columns from the public status mirror.
 *
 * hotelRequestStatus/{number} is written on every status transition, so
 * a bounded "changed since the last pass" query keeps the Central Leads
 * sheet's Status and Last Updated columns honest without ever scanning
 * a collection that only grows (the read-amplification lesson of
 * 14 Aug). The update touches ONLY the status columns — the gateway
 * enforces that — so the team's Internal Remarks are never overwritten.
 */
async function runCentralStatusRefresh(db, { postGateway, sinceIso,
  settings: settingsIn = null }) {
  const settings = settingsIn ||
    (await db.doc("settings/integrations").get()).data() || {};
  if (!settings.gatewayUrl || !settings.centralLeadsSheetId ||
      settings.centralLeadsEnabled === false) {
    return { updated: 0, nextSince: sinceIso };
  }
  const since = sinceIso || new Date(Date.now() - 3600_000).toISOString();
  const snap = await db.collection("hotelRequestStatus")
    .where("updatedAt", ">", since).limit(100).get();
  if (snap.empty) return { updated: 0, nextSince: since };
  const { pktDisplay } = require("../functions/central-leads");
  let newest = since;
  const updates = [];
  for (const d of snap.docs) {
    const m = d.data();
    if (String(m.updatedAt || "") > newest) newest = String(m.updatedAt);
    updates.push({ number: d.id, values: {
      "Status": String(m.status || ""),
      "Last Updated": pktDisplay(m.updatedAt || new Date().toISOString()),
    } });
  }
  const r = await postGateway(settings.gatewayUrl, {
    token: settings.sheetToken || "", action: "updateCentralLeads",
    sheetId: settings.centralLeadsSheetId, updates,
  });
  const ok = r.ok && r.parsed && r.parsed.ok === true;
  // On failure the gate does NOT advance — the same rows retry next
  // tick rather than silently falling out of the window.
  return { updated: ok ? (r.parsed.updated || 0) : 0,
    nextSince: ok ? newest : since,
    ...(ok ? {} : { error: String((r.parsed && r.parsed.error) ||
      r.body || "gateway unreachable").slice(0, 200) }) };
}

module.exports = { syncLeadSheet, runSheetSyncOnce, resolveColumns,
  fingerprint, sourceFromPlatform, FIELD_SYNONYMS,
  runCentralStatusRefresh };
