/**
 * MavensFLY Sheet Gateway — ONE Apps Script Web App for the whole company.
 *
 * Deployed ONCE by mavensflytravelandtours@gmail.com:
 *   Deploy → New deployment → Web app
 *   Execute as: Me
 *   Who has access: Anyone
 *
 * Because it executes as the owner account, it can read and write every
 * vendor sheet in the MavensFLY Drive without any per-vendor script, any
 * per-vendor deployment, or any per-vendor OAuth consent. The backend
 * addresses a sheet by `sheetId` in the payload; vendors never see this
 * URL, the token, each other's sheets, or any customer's identity.
 *
 * ── SETUP (one time, ~2 minutes) ───────────────────────────────────────
 * 1. script.new → paste this file → Project Settings → Script Properties:
 *      SHARED_TOKEN   the same token as Admin → Integrations
 *      TEMPLATE_ID    (optional) file id of the master TEMPLATE sheet
 *    (VENDORS_FOLDER_ID is created and stored automatically on first use.)
 * 2. Deploy as Web app (Execute as Me / access Anyone). Paste the /exec
 *    URL into Admin → Integrations as the Gateway URL.
 *
 * ── SECURITY (do not weaken) ───────────────────────────────────────────
 * With one token and a sheetId parameter, anyone holding the token could
 * otherwise write to an arbitrary spreadsheet the owner account can
 * reach. Every sheet-touching action therefore verifies the target lives
 * inside the `MavensFLY Procurement/Vendors` Drive folder (or the
 * ALLOWED_SHEETS Script Property), and refuses the TEMPLATE, answering
 * {"error":"forbidden_sheet"} otherwise.
 *
 * ── COLUMN MODEL ───────────────────────────────────────────────────────
 * Mirrors functions/sheet-model.js — that file is the JS source of
 * truth; edit both together. Headers are matched BY NAME, never index.
 */

// "Last updated" is stamped ONLY when an existing row is refreshed in
// place — "Sent On" keeps the original send time (DEFECT 3).
var COMMON_REQUEST_COLUMNS = ["Request ID", "Sent On", "Reply By", "Service",
  "Last updated"];

var SERVICE_TABS = {
  "Hotels": ["City", "Area / Hotel name", "Check-in", "Check-out", "Nights",
    "Rooms", "Room type", "Adults", "Children", "Meal plan", "Star rating",
    "Distance from Haram", "Special requests"],
  "Air Tickets": ["Route (From → To)", "Trip type", "Depart date",
    "Return date", "Adults", "Children", "Infants", "Cabin",
    "Preferred airline", "Baggage", "Refundable?"],
  "Transport": ["City / Sector", "Route", "Vehicle type", "Pax",
    "Pickup date", "Pickup time", "Days", "Ziyarat included?"],
  "Umrah": ["Departure city", "Travel dates", "Nights Makkah",
    "Nights Madinah", "Hotel category", "Adults", "Children",
    "Visa needed?", "Transport needed?", "Meal plan"],
  "Hajj": ["Season / Year", "Package tier", "Pax", "Nights Makkah",
    "Nights Madinah", "Mina/Arafat category", "Hotel category",
    "Maktab preference"],
  "Visas": ["Country", "Visa type", "Applicant nationality", "Pax",
    "Entry type", "Stay duration", "Processing speed", "Documents ready?"],
  "Tours": ["Destination(s)", "Package or custom", "Nights",
    "Travel dates", "Adults",
    "Children", "Hotel category", "Meals", "Transfers", "Sightseeing",
    "Visa included?"],
  "Group Tickets": ["Route", "Airline", "Depart date", "Return date",
    "Seats", "Cabin", "Fare type", "Baggage", "Deposit terms",
    "Name-change policy",
    "Names deadline"],
};

var QUOTE_COLUMNS = ["Available", "Rate", "Currency", "Rate basis",
  "Valid until", "Inclusions", "Exclusions", "Notes", "Attachment link",
  "Submitted"];

// Block B2 — THE BOOKING (§6). Vendor-editable, like Block B. A supplier
// asked to hold a reservation had nowhere to put the thing that proves
// they did: the reference went into Notes if anywhere, and the
// confirmation PDF arrived on WhatsApp, outside the record.
var BOOKING_COLUMNS = ["Booking ref", "Booking document", "Booking notes",
  "Booking submitted"];

var SYSTEM_COLUMNS = ["Status", "Pulled at", "Row hash", "Booking pulled at"];

var START_HERE = [
  ["MavensFLY — how this sheet works"],
  [""],
  ["1. Each tab is one service you supply. Every new request from MavensFLY appears as a new row."],
  ["2. The grey columns on the left are the request — they are locked; you cannot edit them."],
  ["3. The PALE YELLOW columns are yours: Available, Rate, Currency, Rate basis, Valid until, Inclusions, Exclusions, Notes, Attachment link."],
  ["4. Fill the yellow cells, then tick the Submitted box. That sends your quote — nothing else to do."],
  ["5. The row turns green when we have received it (Status shows RECEIVED). Amber means the reply-by time is near; red means it has passed."],
  ["6. Rates are compared on landed cost. Filling 'Valid until' honestly is what gets you more requests."],
  ["7. To attach a fare screenshot: click the row's 'Attachment link' cell, then Insert > Image > Insert image in cell, and paste or upload it. (A plain Ctrl+V floats the image over the grid where our system cannot see it - it must be IN the cell.) A web link pasted as text works too."],
  [""],
  ["AFTER YOUR QUOTE IS SELECTED"],
  ["8. If the Status column says NEED BOOKING, the client has accepted your price and wants the reservation HELD. Do not issue or charge anything yet."],
  ["9. Fill the PALE BLUE columns: Booking ref (PNR / voucher / confirmation number), Booking document, Booking notes - then tick 'Booking submitted'."],
  ["10. 'Booking document' takes the confirmation PDF or screenshot the same way as above (Insert > Image > Insert image in cell), or a link to it, or a hyperlink on text. You do not need to retype what the document already says - our system reads it."],
  ["11. When payment clears, the Status column moves to PAYMENT RECEIVED - PLEASE ISSUE. That is your signal to issue, and only then."],
  [""],
  ["Questions? WhatsApp us: +92 325 7359610"],
];

// ── plumbing ─────────────────────────────────────────────────────────────

function props_() { return PropertiesService.getScriptProperties(); }

function reply_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}

function tokenOk_(t) {
  var stored = props_().getProperty("SHARED_TOKEN") || "";
  return stored !== "" && String(t || "") === stored;
}

/** The MavensFLY Procurement/Vendors folder — created once, id cached. */
function vendorsFolder_() {
  var id = props_().getProperty("VENDORS_FOLDER_ID");
  if (id) {
    try { return DriveApp.getFolderById(id); } catch (err) { /* recreate */ }
  }
  var root = DriveApp.getRootFolder();
  var proc = root.getFoldersByName("MavensFLY Procurement");
  var procFolder = proc.hasNext() ? proc.next()
    : root.createFolder("MavensFLY Procurement");
  var ven = procFolder.getFoldersByName("Vendors");
  var venFolder = ven.hasNext() ? ven.next() : procFolder.createFolder("Vendors");
  props_().setProperty("VENDORS_FOLDER_ID", venFolder.getId());
  return venFolder;
}

/**
 * The forbidden_sheet guard. A sheetId is writable only when the file
 * sits inside the Vendors folder (any depth) or is explicitly listed in
 * the ALLOWED_SHEETS Script Property (comma-separated ids). The TEMPLATE
 * is never writable, wherever it lives.
 */
function assertAllowedSheet_(sheetId) {
  if (!sheetId) throw "forbidden_sheet";
  if (sheetId === props_().getProperty("TEMPLATE_ID")) throw "forbidden_sheet";
  var allow = (props_().getProperty("ALLOWED_SHEETS") || "")
    .split(",").map(function (s) { return s.trim(); }).filter(String);
  if (allow.indexOf(sheetId) !== -1) return;
  var folderId = vendorsFolder_().getId();
  var file;
  try { file = DriveApp.getFileById(sheetId); } catch (err) { throw "forbidden_sheet"; }
  // Walk every parent chain; a file moved out of the tree loses access.
  var frontier = [file];
  var seen = {};
  while (frontier.length) {
    var parents = frontier.pop().getParents();
    while (parents.hasNext()) {
      var p = parents.next();
      if (p.getId() === folderId) return;
      if (!seen[p.getId()]) { seen[p.getId()] = true; frontier.push(p); }
    }
  }
  throw "forbidden_sheet";
}

function headersForTab_(tabName) {
  var svc = SERVICE_TABS[tabName];
  if (!svc) return null;
  return COMMON_REQUEST_COLUMNS.concat(svc, QUOTE_COLUMNS, BOOKING_COLUMNS,
    SYSTEM_COLUMNS);
}

/** Live header map of a sheet tab: name -> 1-based column. */
function headerMap_(sheet) {
  var lastCol = Math.max(sheet.getLastColumn(), 1);
  var names = sheet.getRange(1, 1, 1, lastCol).getValues()[0];
  var map = {};
  for (var i = 0; i < names.length; i++) {
    var n = String(names[i]).trim();
    if (n) map[n] = i + 1;
  }
  return map;
}

/**
 * The last grid row that actually holds a request, by scanning the
 * Request ID column. NEVER getLastRow(): checkbox data validation
 * writes FALSE into every painted cell, so a freshly formatted 1000-row
 * grid reports getLastRow()=1000 and the first request lands at 1001 —
 * behind a thousand blank rows the vendor has to scroll past.
 * Returns 1 (the header row) when no request exists yet.
 */
function lastRequestRow_(sheet, idCol) {
  var maxRows = sheet.getMaxRows();
  if (!idCol || maxRows < 2) return 1;
  var ids = sheet.getRange(2, idCol, maxRows - 1, 1).getValues();
  var last = 1;
  for (var i = 0; i < ids.length; i++) {
    if (String(ids[i][0]).trim() !== "") last = i + 2;
  }
  return last;
}

/**
 * Ensures a service tab exists with headers, dropdowns, protections,
 * conditional formatting and frozen panes. Safe to re-run.
 */
function ensureTab_(ss, tabName) {
  var headers = headersForTab_(tabName);
  if (!headers) throw "unknown_tab";
  var sheet = ss.getSheetByName(tabName);
  if (!sheet) sheet = ss.insertSheet(tabName);
  var map = headerMap_(sheet);
  // Migration (2026-08-12): "Last updated" belongs in the request block,
  // right after Service. Appending it far right (the general rule below)
  // would land it BEHIND the hidden system block, where a vendor could
  // never see that a request changed. A real column insert keeps the
  // blocks contiguous; existing rows keep meaning because every write is
  // matched by header name.
  if (Object.keys(map).length > 0 && !map["Last updated"] && map["Service"]) {
    sheet.insertColumnAfter(map["Service"]);
    sheet.getRange(1, map["Service"] + 1).setValue("Last updated");
    map = headerMap_(sheet);
  }
  // Migration (§6): the booking block belongs BETWEEN the vendor's quote
  // block and the hidden system block. Appended far right — the general
  // rule below — it would land behind "Status"/"Pulled at", inside the
  // range this function hides and locks, so the vendor could neither see
  // nor fill it. Real column inserts keep the three blocks contiguous;
  // existing rows keep meaning because every read and write is matched
  // by header name, never by index.
  if (Object.keys(map).length > 0 && map["Status"] &&
      !map[BOOKING_COLUMNS[0]]) {
    var at = map["Status"];
    for (var b = 0; b < BOOKING_COLUMNS.length; b++) {
      sheet.insertColumnBefore(at + b);
      sheet.getRange(1, at + b).setValue(BOOKING_COLUMNS[b]);
    }
    map = headerMap_(sheet);
  }

  // Append any missing headers to the right — never reorder, never
  // remove: rows written under older headers must keep meaning.
  var nextCol = Math.max(sheet.getLastColumn(), 0) + 1;
  if (Object.keys(map).length === 0) nextCol = 1;
  headers.forEach(function (h) {
    if (!map[h]) { sheet.getRange(1, nextCol).setValue(h); map[h] = nextCol; nextCol++; }
  });

  // Trim the default 1000-row grid to a ~50-row working buffer past the
  // last real request (BUG 1 safeguard 2). Painting a thousand rows up
  // front is what buried row 2 under row 1001 — and made every dedupe
  // scan read 1000 rows. The grid grows again as requests arrive
  // (appendRequest_ inserts more rows near the end).
  var keep = lastRequestRow_(sheet, map["Request ID"]) + 50;
  if (sheet.getMaxRows() > keep) {
    sheet.deleteRows(keep + 1, sheet.getMaxRows() - keep);
  }

  var maxRows = sheet.getMaxRows();
  var quoteStart = map[QUOTE_COLUMNS[0]];
  var quoteEnd = map[QUOTE_COLUMNS[QUOTE_COLUMNS.length - 1]];
  var sysStart = map[SYSTEM_COLUMNS[0]];

  // Block A grey + Block B pale yellow.
  sheet.getRange(1, 1, 1, sheet.getLastColumn())
    .setBackground("#f3f3f3").setFontWeight("bold");
  if (quoteStart) {
    sheet.getRange(2, quoteStart, maxRows - 1, quoteEnd - quoteStart + 1)
      .setBackground("#fff9c4");
  }
  if (quoteStart > 1) {
    sheet.getRange(2, 1, maxRows - 1, quoteStart - 1).setBackground("#f3f3f3");
  }
  // Block B2 pale blue — a different colour from the quote block on
  // purpose. It is a SECOND ask, made days later, and a vendor scanning
  // for "what do I still owe MavensFLY" should be able to see which of
  // the two it is without reading a header.
  var bookStart = map[BOOKING_COLUMNS[0]];
  var bookEnd = map[BOOKING_COLUMNS[BOOKING_COLUMNS.length - 1]];
  if (bookStart && bookEnd >= bookStart) {
    sheet.getRange(2, bookStart, maxRows - 1, bookEnd - bookStart + 1)
      .setBackground("#e3f2fd");
  }

  // Dropdowns.
  var dv = function (values) {
    return SpreadsheetApp.newDataValidation()
      .requireValueInList(values, true).setAllowInvalid(false).build();
  };
  if (map["Available"]) {
    sheet.getRange(2, map["Available"], maxRows - 1, 1)
      .setDataValidation(dv(["Yes", "No", "Partial"]));
  }
  if (map["Currency"]) {
    sheet.getRange(2, map["Currency"], maxRows - 1, 1)
      .setDataValidation(dv(["PKR", "SAR", "USD", "AED"]));
  }
  if (map["Rate basis"]) {
    sheet.getRange(2, map["Rate basis"], maxRows - 1, 1)
      .setDataValidation(dv(["per person", "per room per night", "per vehicle",
        "per group", "total"]));
  }
  if (map["Submitted"]) {
    sheet.getRange(2, map["Submitted"], maxRows - 1, 1)
      .setDataValidation(SpreadsheetApp.newDataValidation()
        .requireCheckbox().build());
  }
  if (map["Booking submitted"]) {
    sheet.getRange(2, map["Booking submitted"], maxRows - 1, 1)
      .setDataValidation(SpreadsheetApp.newDataValidation()
        .requireCheckbox().build());
  }

  // Protections: Block A + Block C locked to the owner. The vendor can
  // only touch the yellow block.
  sheet.getProtections(SpreadsheetApp.ProtectionType.RANGE)
    .forEach(function (p) { p.remove(); });
  var lockA = sheet.getRange(1, 1, maxRows, quoteStart - 1)
    .protect().setDescription("MavensFLY request block (locked)");
  lockA.removeEditors(lockA.getEditors());
  if (lockA.canDomainEdit()) lockA.setDomainEdit(false);
  var lockC = sheet.getRange(1, sysStart, maxRows,
    sheet.getLastColumn() - sysStart + 1)
    .protect().setDescription("MavensFLY system block (locked)");
  lockC.removeEditors(lockC.getEditors());
  if (lockC.canDomainEdit()) lockC.setDomainEdit(false);
  // Header row of the yellow block too.
  var lockHdr = sheet.getRange(1, quoteStart, 1, sysStart - quoteStart)
    .protect().setDescription("Headers (locked)");
  lockHdr.removeEditors(lockHdr.getEditors());

  // Hide the system block from the vendor.
  sheet.hideColumns(sysStart, sheet.getLastColumn() - sysStart + 1);

  // Conditional formatting: green on Submitted; amber when Reply By is
  // within 6 hours and not submitted; red when Reply By has passed.
  var subA1 = sheet.getRange(2, map["Submitted"]).getA1Notation()
    .replace(/\d+$/, "");
  var replyA1 = sheet.getRange(2, map["Reply By"]).getA1Notation()
    .replace(/\d+$/, "");
  var dataRange = sheet.getRange(2, 1, maxRows - 1, sheet.getLastColumn());
  var rules = [
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied("=$" + subA1 + "2=TRUE")
      .setBackground("#d9ead3").setRanges([dataRange]).build(),
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied("=AND($" + subA1 + "2<>TRUE,$" + replyA1 +
        "2<>\"\",NOW()>$" + replyA1 + "2)")
      .setBackground("#f4cccc").setRanges([dataRange]).build(),
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied("=AND($" + subA1 + "2<>TRUE,$" + replyA1 +
        "2<>\"\",NOW()>$" + replyA1 + "2-0.25,NOW()<=$" + replyA1 + "2)")
      .setBackground("#fce5cd").setRanges([dataRange]).build(),
  ];
  sheet.setConditionalFormatRules(rules);

  sheet.setFrozenRows(1);
  sheet.setFrozenColumns(map["Request ID"] || 1);
  return sheet;
}

function ensureStartHere_(ss) {
  var sheet = ss.getSheetByName("START HERE");
  if (!sheet) sheet = ss.insertSheet("START HERE", 0);
  sheet.clear();
  sheet.getRange(1, 1, START_HERE.length, 1).setValues(START_HERE);
  sheet.getRange(1, 1).setFontWeight("bold").setFontSize(14);
  sheet.setColumnWidth(1, 720);
  var lock = sheet.protect().setDescription("Instructions (read-only)");
  lock.removeEditors(lock.getEditors());
  ss.setActiveSheet(sheet);
  ss.moveActiveSheet(1);
  return sheet;
}

// ── actions ──────────────────────────────────────────────────────────────

/**
 * Append or update one request row. Idempotent on Request ID: if the id
 * already exists on the tab the row is UPDATED IN PLACE, never appended
 * again — and that holds even when the existing row was written by
 * something other than the backend.
 */
function appendRequest_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var sheet = ensureTab_(ss, String(p.tab));
  var map = headerMap_(sheet);
  var row = p.row || {};
  var reqId = String(row["Request ID"] || "").trim();
  if (!reqId) return { error: "row needs a Request ID" };

  // ONE pass over the Request ID column answers both questions: is this
  // id already here (dedupe), and where does the next request go. Never
  // getLastRow() — see lastRequestRow_ for why it lies on a formatted
  // grid (BUG 1 safeguard 1: correct even on an untrimmed old sheet).
  var idCol = map["Request ID"];
  var maxRows = sheet.getMaxRows();
  var target = 0;
  var lastData = 1;
  if (maxRows >= 2) {
    var ids = sheet.getRange(2, idCol, maxRows - 1, 1).getValues();
    for (var i = 0; i < ids.length; i++) {
      var cell = String(ids[i][0]).trim();
      if (cell === "") continue;
      lastData = i + 2;
      if (cell === reqId) target = i + 2;
    }
  }
  var updated = target !== 0;
  if (!target) target = lastData + 1;
  // Grow the trimmed grid before it runs out, and repaint the new rows'
  // dropdowns/formatting by re-running ensureTab_.
  if (target > sheet.getMaxRows() - 5) {
    sheet.insertRowsAfter(sheet.getMaxRows(), 50);
    sheet = ensureTab_(ss, sheet.getName());
    map = headerMap_(sheet);
  }

  // Only the REQUEST block is reachable from a payload, ever: common
  // columns + this tab's service columns. The vendor's yellow columns,
  // the Submitted checkbox and the system block cannot be addressed by
  // any payload key — a re-sync must never cost a supplier their typed
  // quote (DEFECT 3).
  var requestCols = {};
  COMMON_REQUEST_COLUMNS.concat(SERVICE_TABS[sheet.getName()] || [])
    .forEach(function (n) { requestCols[n] = true; });

  // Dates land as real Date VALUES with a Karachi-readable format, not
  // ISO strings (DEFECT 5): sorting stays chronological and the
  // reply-by conditional formatting can actually compare against NOW()
  // — text never could.
  var isoDateTime = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/;
  var isoDateOnly = /^\d{4}-\d{2}-\d{2}$/;
  // ONE formatter for every timestamp cell (Sent On, Reply By, Last
  // updated) so they can never diverge again — DEFECT B was exactly
  // that divergence: Reply By got the PKT treatment, Sent On stayed a
  // raw ISO string.
  var DATETIME_FORMAT = 'dd mmm yyyy", "hh:mm" PKT"';
  var writeCell = function (col, v) {
    var range = sheet.getRange(target, col);
    if (isoDateTime.test(v)) {
      range.setValue(new Date(v));
      range.setNumberFormat(DATETIME_FORMAT);
    } else if (isoDateOnly.test(v)) {
      range.setValue(new Date(v + "T00:00:00"));
      range.setNumberFormat("dd mmm yyyy");
    } else {
      range.setValue(v);
    }
  };
  // PII belt-and-braces (DEFECT D): no request payload has any business
  // carrying an email address or a phone-length digit run — customer
  // identity must never reach a supplier, and the server strips it
  // before it gets here. If a value looks like contact details anyway,
  // refuse the WHOLE write with a named error rather than land it.
  var looksLikePii = function (v) {
    var s = String(v);
    if (/@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/.test(s)) return true;
    // Dates, times and REQUEST REFERENCES are digit-heavy but are not
    // phone numbers: strip every such token first, then look for a
    // phone-length digit run in what remains. The reference pattern is
    // load-bearing — MF-REQ-20260812-0002 carries a twelve-digit run,
    // and the first version of this guard refused every single request
    // because of it (caught live, same day).
    var stripped = s
      .replace(/\b[A-Z]{2,}(?:-[A-Z]+)*-\d{6,8}-\d{3,5}\b/g, "")
      .replace(/\d{4}-\d{2}-\d{2}(T[\d:.]+Z?)?/g, "")
      .replace(/\b\d{8}-\d{3,5}\b/g, "")
      .replace(/\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}/g, "")
      .replace(/\d{1,2}:\d{2}/g, "");
    var run = stripped.match(/\+?\d[\d\s().-]*\d/g) || [];
    for (var i = 0; i < run.length; i++) {
      if (run[i].replace(/[^0-9]/g, "").length >= 10) return true;
    }
    return false;
  };
  var piiHit = "";
  Object.keys(row).forEach(function (name) {
    if (!requestCols[String(name)]) return;
    var v = row[name] === null || row[name] === undefined
      ? "" : String(row[name]);
    if (looksLikePii(v)) piiHit = String(name);
  });
  if (piiHit) {
    return { error: "pii_in_payload", column: piiHit };
  }
  var sameAsCurrent = function (col, v) {
    var before = sheet.getRange(target, col).getValue();
    if (before instanceof Date && (isoDateTime.test(v) || isoDateOnly.test(v))) {
      var after = new Date(isoDateOnly.test(v) ? v + "T00:00:00" : v);
      return Math.abs(before.getTime() - after.getTime()) < 60000;
    }
    return String(before).trim() === v.trim();
  };

  var fieldsChanged = [];
  Object.keys(row).forEach(function (name) {
    var col = map[String(name)];
    if (!col) return; // by-name only; unknown keys are dropped, not shifted
    if (!requestCols[String(name)]) return; // vendor/system cols unreachable
    // A refresh corrects the request but never rewrites history: the
    // original send time stands, and the vendor sees the change through
    // "Last updated" instead (DEFECT 3).
    if (updated && name === "Sent On") {
      // Preserve the original send INSTANT but normalise its
      // presentation: rows written before the shared formatter existed
      // still hold raw ISO strings. Re-render in PKT without changing
      // the moment (DEFECT B, refresh path).
      var curSent = sheet.getRange(target, col).getValue();
      if (typeof curSent === "string" && isoDateTime.test(curSent)) {
        writeCell(col, curSent);
      }
      return;
    }
    var v = row[name] === null || row[name] === undefined
      ? "" : String(row[name]).slice(0, 2000);
    if (updated) {
      if (sameAsCurrent(col, v)) return;
      fieldsChanged.push(String(name));
    }
    writeCell(col, v);
  });
  // Normalise a legacy ISO "Sent On" cell on ANY refresh, whether or
  // not the payload carries the key — backends may omit it on resend.
  // The INSTANT is untouched; only the presentation becomes PKT.
  // (Subsumes the in-loop branch above; both stay so the two paths can
  // never diverge again. Matches the LIVE script — deployment Version 8,
  // patched directly by the owner on 2026-08-12.)
  if (updated && map["Sent On"]) {
    var sentCell = sheet.getRange(target, map["Sent On"]);
    var sentCur = sentCell.getValue();
    if (typeof sentCur === "string" && isoDateTime.test(sentCur)) {
      sentCell.setValue(new Date(sentCur));
      sentCell.setNumberFormat(DATETIME_FORMAT);
    }
  }
  if (updated && fieldsChanged.length && map["Last updated"]) {
    writeCell(map["Last updated"], new Date().toISOString());
  }
  if (!updated && map["Status"] && !row["Status"]) {
    sheet.getRange(target, map["Status"]).setValue("AWAITING VENDOR RESPONSE");
  }
  return { ok: true, row: target, updated: updated, tab: sheet.getName(),
    fieldsChanged: fieldsChanged };
}

/**
 * Read one request row back, verbatim, as the vendor sees it (display
 * values). Read-only and token-gated like everything else — this is the
 * desk's proof of what a supplier is actually looking at, and the
 * acceptance check for every fix that touches a row.
 */
function readRequest_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var sheet = ss.getSheetByName(String(p.tab));
  if (!sheet) return { error: "unknown_tab" };
  var map = headerMap_(sheet);
  var idCol = map["Request ID"];
  if (!idCol) return { error: "no Request ID column" };
  var reqId = String(p.requestId || "").trim();
  var maxRows = sheet.getMaxRows();
  if (maxRows < 2) return { ok: true, found: false };
  var ids = sheet.getRange(2, idCol, maxRows - 1, 1).getValues();
  for (var i = 0; i < ids.length; i++) {
    if (String(ids[i][0]).trim() !== reqId) continue;
    var rowIdx = i + 2;
    var values = {};
    Object.keys(map).forEach(function (n) {
      values[n] = String(sheet.getRange(rowIdx, map[n]).getDisplayValue());
    });
    return { ok: true, found: true, row: rowIdx, values: values };
  }
  return { ok: true, found: false };
}

/**
 * Every quote ready for collection: rows on any service tab where
 * Submitted is ticked and Pulled at is still empty.
 */
/** The Drive folder screenshots are filed into. */
function attachmentsFolder_() {
  var proc = DriveApp.getFolderById(vendorsFolder_().getId()).getParents();
  var procFolder = proc.hasNext() ? proc.next() : DriveApp.getRootFolder();
  var it = procFolder.getFoldersByName("Attachments");
  return it.hasNext() ? it.next() : procFolder.createFolder("Attachments");
}

/**
 * A vendor pasted a screenshot IN the Attachment cell (Insert > Image >
 * in cell): getValues() sees "", but getValue() returns a CellImage.
 * File a copy in MavensFLY Procurement/Attachments and return a durable
 * Drive link, so the desk gets a URL instead of nothing.
 */
function extractCellImage_(sheet, row, col, requestId, tabName) {
  try {
    var v = sheet.getRange(row, col).getValue();
    if (!v || typeof v.getContentUrl !== "function") return "";
    var blob = UrlFetchApp.fetch(v.getContentUrl()).getBlob();
    var file = attachmentsFolder_().createFile(blob)
      .setName(requestId + " - " + tabName + " screenshot.png");
    file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW);
    return file.getUrl();
  } catch (err) {
    return ""; // an unreadable image must not sink the whole quote
  }
}

function readQuotes_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var out = [];
  Object.keys(SERVICE_TABS).forEach(function (tabName) {
    var sheet = ss.getSheetByName(tabName);
    if (!sheet) return;
    var map = headerMap_(sheet);
    if (!map["Submitted"] || !map["Request ID"]) return;
    var last = sheet.getLastRow();
    if (last < 2) return;
    var width = sheet.getLastColumn();
    var values = sheet.getRange(2, 1, last - 1, width).getValues();
    var names = Object.keys(map);
    for (var r = 0; r < values.length; r++) {
      var get = function (name) {
        return map[name] ? values[r][map[name] - 1] : "";
      };
      if (get("Submitted") !== true) continue;
      if (String(get("Pulled at")).trim() !== "") continue;
      var rowObj = { tab: tabName };
      names.forEach(function (n) { rowObj[n] = String(get(n)); });
      // Screenshot pasted in-cell? Only checked on rows being collected
      // (submitted + unpulled), so this stays a handful of reads.
      if (map["Attachment link"] && rowObj["Attachment link"] === "") {
        rowObj["Attachment link"] = extractCellImage_(
          sheet, r + 2, map["Attachment link"],
          rowObj["Request ID"], tabName);
      }
      out.push(rowObj);
    }
  });
  return { ok: true, quotes: out };
}

/**
 * §6 — the booking documents a vendor has filed, not yet collected.
 *
 * Same shape as readQuotes_, and separate from it on purpose: the
 * booking arrives DAYS after the quote, on a row whose "Pulled at" was
 * stamped long ago, so folding it into the quote pull would either
 * re-collect every old quote or never see the booking at all. Its own
 * unpulled marker ("Booking pulled at") is what makes the two
 * independent.
 *
 * The document cell is read three ways because vendors use all three: a
 * typed/pasted URL, a hyperlink over text, and a screenshot pasted
 * straight into the cell.
 */
function readBookings_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var out = [];
  Object.keys(SERVICE_TABS).forEach(function (tabName) {
    var sheet = ss.getSheetByName(tabName);
    if (!sheet) return;
    var map = headerMap_(sheet);
    if (!map["Booking submitted"] || !map["Request ID"]) return;
    var last = sheet.getLastRow();
    if (last < 2) return;
    var width = sheet.getLastColumn();
    var values = sheet.getRange(2, 1, last - 1, width).getValues();
    for (var r = 0; r < values.length; r++) {
      var get = function (name) {
        return map[name] ? values[r][map[name] - 1] : "";
      };
      if (get("Booking submitted") !== true) continue;
      if (String(get("Booking pulled at")).trim() !== "") continue;
      var doc = String(get("Booking document") || "").trim();
      if (!doc && map["Booking document"]) {
        // A hyperlink over text ("confirmation") carries the URL in the
        // rich text, not the value — the vendor sees a link and we saw
        // an empty cell.
        try {
          var rt = sheet.getRange(r + 2, map["Booking document"])
            .getRichTextValue();
          if (rt && rt.getLinkUrl()) doc = String(rt.getLinkUrl());
        } catch (err) { /* older runtime: fall through to the image */ }
      }
      if (!doc && map["Booking document"]) {
        doc = extractCellImage_(sheet, r + 2, map["Booking document"],
          String(get("Request ID")), tabName);
      }
      out.push({
        tab: tabName,
        requestId: String(get("Request ID")).trim(),
        bookingRef: String(get("Booking ref") || "").trim(),
        document: doc,
        notes: String(get("Booking notes") || "").trim(),
      });
    }
  });
  return { ok: true, bookings: out };
}

/** Stamp collected bookings, so the vendor can SEE the document landed. */
function markBookingPulled_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var stamped = 0;
  (p.items || []).forEach(function (item) {
    var sheet = ss.getSheetByName(String(item.tab));
    if (!sheet) return;
    var map = headerMap_(sheet);
    var last = sheet.getLastRow();
    if (last < 2 || !map["Request ID"] || !map["Booking pulled at"]) return;
    var ids = sheet.getRange(2, map["Request ID"], last - 1, 1).getValues();
    for (var i = 0; i < ids.length; i++) {
      if (String(ids[i][0]).trim() !== String(item.requestId).trim()) continue;
      sheet.getRange(i + 2, map["Booking pulled at"])
        .setValue(new Date().toISOString());
      stamped++;
    }
  });
  return { ok: true, stamped: stamped };
}

/** Stamp collected quotes so the vendor can SEE we received them. */
/**
 * Write the procurement outcome into a vendor's row.
 *
 * Until this existed the Status column only ever moved between
 * AWAITING VENDOR RESPONSE and RECEIVED, so a supplier who quoted had
 * no way of learning what happened next — whether their price won, lost
 * or was still being compared. They had to ring the desk to find out,
 * which is the phone call this whole system exists to remove.
 *
 * Deliberately generic: the caller owns the vocabulary (see
 * functions/vendor-status.js), because the sheet must never disagree
 * with what our own records say happened.
 */
function setRequestStatus_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var sheet = ss.getSheetByName(String(p.tab));
  if (!sheet) return { ok: false, error: "no such tab: " + p.tab };
  var map = headerMap_(sheet);
  var last = sheet.getLastRow();
  if (last < 2 || !map["Request ID"] || !map["Status"]) {
    return { ok: false, error: "sheet has no Request ID/Status column" };
  }
  var ids = sheet.getRange(2, map["Request ID"], last - 1, 1).getValues();
  var updated = 0;
  for (var i = 0; i < ids.length; i++) {
    if (String(ids[i][0]).trim() !== String(p.requestId).trim()) continue;
    sheet.getRange(i + 2, map["Status"]).setValue(String(p.status));
    if (p.note && map["Notes"]) {
      // Appended, never overwritten: the vendor's own note is theirs.
      var cell = sheet.getRange(i + 2, map["Notes"]);
      var existing = String(cell.getValue() || "").trim();
      cell.setValue(existing ? existing + "\n" + p.note : String(p.note));
    }
    // §9: hand the booking block back to the vendor for the SECOND ask.
    // They filed a reservation there and we stamped it collected; now
    // they must file the issued document into the same block, and a
    // stamped row is one readBookings_ will never return. Only the tick
    // and the pulled marker are cleared — their reference and their
    // document stay on the row, where they can see what they filed.
    if (p.clearBooking) {
      if (map["Booking submitted"]) {
        sheet.getRange(i + 2, map["Booking submitted"]).setValue(false);
      }
      if (map["Booking pulled at"]) {
        sheet.getRange(i + 2, map["Booking pulled at"]).setValue("");
      }
    }
    updated++;
  }
  return { ok: true, updated: updated, found: updated > 0 };
}

function markPulled_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var stamped = 0;
  (p.items || []).forEach(function (item) {
    var sheet = ss.getSheetByName(String(item.tab));
    if (!sheet) return;
    var map = headerMap_(sheet);
    var last = sheet.getLastRow();
    if (last < 2 || !map["Request ID"]) return;
    var ids = sheet.getRange(2, map["Request ID"], last - 1, 1).getValues();
    for (var i = 0; i < ids.length; i++) {
      if (String(ids[i][0]).trim() !== String(item.requestId).trim()) continue;
      if (map["Pulled at"]) {
        sheet.getRange(i + 2, map["Pulled at"]).setValue(new Date().toISOString());
      }
      if (map["Status"]) {
        sheet.getRange(i + 2, map["Status"]).setValue("RECEIVED");
      }
      stamped++;
    }
  });
  return { ok: true, stamped: stamped };
}

/**
 * The Sheet Factory: one admin click creates a vendor's whole sheet.
 * Blocks without a vendor email — link-sharing is not access control.
 */
function createVendorSheet_(p) {
  var name = String(p.vendorName || "").trim();
  var services = p.services || [];
  var email = String(p.email || "").trim();
  if (!name) return { error: "vendorName required" };
  if (!email) return { error: "vendor email required — add one to the vendor record first" };
  if (!services.length) return { error: "tick at least one service first" };

  var title = "MavensFLY — " + name + " — Vendor Sheet";
  var folder = vendorsFolder_();
  var templateId = props_().getProperty("TEMPLATE_ID");
  var ss;
  if (templateId) {
    var copy = DriveApp.getFileById(templateId).makeCopy(title, folder);
    ss = SpreadsheetApp.openById(copy.getId());
  } else {
    ss = SpreadsheetApp.create(title);
    DriveApp.getFileById(ss.getId()).moveTo(folder);
  }

  // The sheet is Pakistan's shop window: every date a vendor reads
  // renders in their own timezone (DEFECT 5).
  ss.setSpreadsheetTimeZone("Asia/Karachi");
  ensureStartHere_(ss);
  // Only the ticked services get tabs — an empty tab reads as "nothing
  // to do" and trains the vendor to ignore the sheet. Built BEFORE the
  // template cleanup so the sheet always has a surviving tab to keep.
  services.forEach(function (tabName) { ensureTab_(ss, String(tabName)); });
  // Delete every non-service, non-START-HERE tab the template brought.
  // Collected first, deleted second: removing entries while forEach
  // iterates the same collection skips their neighbours, and a vendor
  // ends up with template tabs that are not theirs (BUG 2).
  var doomed = [];
  ss.getSheets().forEach(function (sheet) {
    var n = sheet.getName();
    if (n === "START HERE") return;
    if (services.indexOf(n) !== -1) return;
    doomed.push(sheet);
  });
  doomed.forEach(function (sheet) {
    if (ss.getSheets().length > 1) ss.deleteSheet(sheet);
  });

  DriveApp.getFileById(ss.getId()).addEditor(email);

  return { ok: true, sheetId: ss.getId(), sheetUrl: ss.getUrl() };
}

/** Re-run tab setup when the vendor's services change. Never deletes data. */
function syncVendorTabs_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var services = p.services || [];
  ss.setSpreadsheetTimeZone("Asia/Karachi");
  ensureStartHere_(ss);
  services.forEach(function (tabName) { ensureTab_(ss, String(tabName)); });
  // Collect first, mutate second (the BUG 2 pattern), and judge
  // emptiness by the Request ID column, not getLastRow() — a painted
  // grid reports content it does not have.
  var unticked = [];
  ss.getSheets().forEach(function (sheet) {
    var n = sheet.getName();
    if (n === "START HERE" || services.indexOf(n) !== -1) return;
    if (!SERVICE_TABS[n]) return; // not ours to touch
    unticked.push(sheet);
  });
  unticked.forEach(function (sheet) {
    var idCol = headerMap_(sheet)["Request ID"];
    if (lastRequestRow_(sheet, idCol) > 1) {
      // rows exist: archive, never delete
      sheet.setName(sheet.getName() + " (archived)");
    } else {
      ss.deleteSheet(sheet);
    }
  });
  // The pre-Gateway "Requests" tab (one tab for every service) is
  // retired: nothing reads it any more, and a vendor who keeps quoting
  // into a stale tab is answering into the void. Empty → deleted;
  // carrying rows → renamed loudly and coloured red so nobody mistakes
  // it for a live tab. Data is never deleted.
  var legacy = ss.getSheetByName("Requests");
  if (legacy) {
    var lmap = headerMap_(legacy);
    var lidCol = lmap["Request ID"] || lmap["Request No"] || 1;
    if (lastRequestRow_(legacy, lidCol) > 1) {
      legacy.setName("OLD Requests — do not use");
      legacy.setTabColor("#cc0000");
    } else if (ss.getSheets().length > 1) {
      ss.deleteSheet(legacy);
    }
  }
  return { ok: true };
}

/**
 * Send an email from the MavensFLY Google account (MailApp — no API
 * key, no third-party sender). Token-gated like every action; the
 * SERVER composes every message and validates the recipient against
 * the request's own customer record before calling this, so the
 * Gateway cannot be used as an open relay. Quota is Google's own
 * (~100/day for consumer accounts) — quote emails, not campaigns.
 */
function sendEmail_(p) {
  var e = p.email || {};
  var to = String(e.to || "").trim();
  var subject = String(e.subject || "").slice(0, 200);
  var body = String(e.body || "").slice(0, 10000);
  if (!to || to.indexOf("@") < 1) return { error: "valid 'to' required" };
  if (!subject || !body) return { error: "subject and body required" };
  MailApp.sendEmail({
    to: to,
    subject: subject,
    body: body,
    name: "MavensFly Travel & Tours",
  });
  return { ok: true, sent: true, remainingQuota: MailApp.getRemainingDailyQuota() };
}

function reshareVendorSheet_(p) {
  assertAllowedSheet_(p.sheetId);
  var email = String(p.email || "").trim();
  if (!email) return { error: "email required" };
  DriveApp.getFileById(p.sheetId).addEditor(email);
  return { ok: true };
}

/** Instant offboarding. The sheet and its history stay with MavensFLY. */
function revokeVendorAccess_(p) {
  assertAllowedSheet_(p.sheetId);
  var email = String(p.email || "").trim();
  if (!email) return { error: "email required" };
  try { DriveApp.getFileById(p.sheetId).removeEditor(email); }
  catch (err) { return { error: "not an editor: " + email }; }
  return { ok: true };
}

/**
 * Legacy migration (§0 backward compatibility): a sheet created before
 * the Gateway lives outside the Vendors folder, so the folder guard
 * would refuse it. This adds one specific sheet id to the allowlist —
 * after checking the owner account can actually open it.
 */
function allowSheet_(p) {
  var id = String(p.sheetId || "").trim();
  if (!id) return { error: "sheetId required" };
  try { SpreadsheetApp.openById(id); }
  catch (err) {
    return { error: "cannot open that sheet — share it with the owner account first" };
  }
  var cur = (props_().getProperty("ALLOWED_SHEETS") || "")
    .split(",").map(function (s) { return s.trim(); }).filter(String);
  if (cur.indexOf(id) === -1) cur.push(id);
  props_().setProperty("ALLOWED_SHEETS", cur.join(","));
  return { ok: true, allowed: cur.length };
}

/**
 * Token rotation, atomically with the admin side: the admin sends the
 * OLD token for auth plus the new one, and this stores the new one in
 * the same call — the two ends can never be left out of sync.
 */
function rotateToken_(p) {
  var next = String(p.newToken || "").trim();
  if (next.length < 16) return { error: "new token too short (16+ chars)" };
  props_().setProperty("SHARED_TOKEN", next);
  return { ok: true, rotated: true };
}

// ── entry points ─────────────────────────────────────────────────────────

function doPost(e) {
  var payload;
  try { payload = JSON.parse((e && e.postData && e.postData.contents) || "{}"); }
  catch (err) { return reply_({ error: "invalid JSON" }); }
  if (!tokenOk_(payload.token)) return reply_({ error: "unauthorized" });

  var action = String(payload.action || "");
  try {
    switch (action) {
      case "appendRequest": return reply_(appendRequest_(payload));
      case "readRequest": return reply_(readRequest_(payload));
      case "sendEmail": return reply_(sendEmail_(payload));
      case "readQuotes": return reply_(readQuotes_(payload));
      case "markPulled": return reply_(markPulled_(payload));
      case "readBookings": return reply_(readBookings_(payload));
      case "markBookingPulled": return reply_(markBookingPulled_(payload));
      case "setRequestStatus": return reply_(setRequestStatus_(payload));
      case "createVendorSheet": return reply_(createVendorSheet_(payload));
      case "syncVendorTabs": return reply_(syncVendorTabs_(payload));
      case "reshareVendorSheet": return reply_(reshareVendorSheet_(payload));
      case "revokeVendorAccess": return reply_(revokeVendorAccess_(payload));
      case "allowSheet": return reply_(allowSheet_(payload));
      case "rotateToken": return reply_(rotateToken_(payload));
      default: return reply_({ error: "unknown action: " + action });
    }
  } catch (err) {
    if (String(err) === "forbidden_sheet" || String(err).indexOf("forbidden_sheet") !== -1) {
      return reply_({ error: "forbidden_sheet" });
    }
    return reply_({ error: String(err).slice(0, 300) });
  }
}

function doGet(e) {
  var params = (e && e.parameter) || {};
  // Bump on every behavioural change: the health check's version is how
  // anyone can tell WHICH code answers the live URL without opening the
  // Apps Script editor. It is also the only way an owner can confirm
  // that a re-deploy actually took — Apps Script will happily keep
  // serving the previous version if the deployment step is missed.
  //
  // v9 = the BOOKING block (2026-08-14): Booking ref / Booking document
  //      / Booking notes / Booking submitted inserted before the hidden
  //      system block, plus readBookings, markBookingPulled, and the
  //      clearBooking flag on setRequestStatus. §6/§9/§10 do not work
  //      against anything older.
  // v8 = sendEmail action (customer quote emails go through the
  //      Gateway's own Google account instead of the retired legacy
  //      master-sheet script) (2026-08-12).
  var health = { ok: true, service: "MavensFLY sheet gateway", version: 10 };
  // Diagnostic for us, uninformative to a stranger (BUG 3): a wrong
  // token and a missing token used to return the same cheerful ok:true,
  // which kept the health check green while every write was being
  // rejected unauthorized. `auth` says which — and nothing about the
  // sheets, the folder or the token is revealed either way.
  var supplied = String(params.token || "") !== "";
  if (supplied) health.auth = tokenOk_(params.token) ? "valid" : "invalid";
  if (tokenOk_(params.token) &&
      String(params.action || "") === "readQuotes" && params.sheetId) {
    try { return reply_(readQuotes_({ sheetId: params.sheetId })); }
    catch (err) { return reply_({ error: String(err).slice(0, 200) }); }
  }
  return reply_(health);
}
