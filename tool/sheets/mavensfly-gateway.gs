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
// "Campaign" is separate from "Service" on purpose. A request from a
// promotional landing page is still an air ticket, and a supplier
// reading the Service column needs the service — the campaign it came
// from is a different fact and gets a different column. Merging them is
// how a supplier was told the service was "saudi-promo-tickets".
var COMMON_REQUEST_COLUMNS = ["Request ID", "Sent On", "Reply By", "Service",
  "Campaign", "Last updated"];

var SERVICE_TABS = {
  "Hotels": ["City", "Area / Hotel name", "Check-in", "Check-out", "Nights",
    "Rooms", "Room type", "Adults", "Children", "Meal plan", "Star rating",
    "Distance from Haram", "Special requests"],
  "Air Tickets": ["Route (From → To)", "Trip type", "Depart date",
    "Return date", "Adults", "Children", "Infants", "Cabin",
    "Preferred airline", "Baggage", "Refundable?", "Special requests"],
  "Transport": ["City / Sector", "Route", "Vehicle type", "Pax",
    "Pickup date", "Pickup time", "Days", "Ziyarat included?",
    "Special requests"],
  "Umrah": ["Departure city", "Travel dates", "Package tier",
    "Nights Makkah",
    "Nights Madinah", "Hotel category", "Adults", "Children", "Infants",
    "Visa needed?", "Transport needed?", "Meal plan", "Special requests"],
  // "Travel dates" / "Travel date" added Aug 2026. Hajj carried a YEAR
  // and no date; a visa carried an URGENCY and no date. Both reached the
  // supplier with no departure at all — the hole Umrah had before its
  // travelDate field. Existing sheets need the migration action to widen
  // these two tabs. A sheet that has not been migrated keeps working and
  // simply drops the new cell: appendRequest_ places values BY HEADER
  // NAME ("by-name only; unknown keys are dropped, not shifted"), so a
  // missing column costs one value and never slides the rest of the row
  // one place left — which is the failure that would matter.
  // "Special requests" added Sep 2026, to EVERY tab — Hotels was the
  // only one that had it. All eight public forms ask the customer
  // "anything else we should know", and no tab but Hotels could carry
  // the answer, so the one field where a customer says what they
  // actually want reached no supplier on the Gateway at all. Existing
  // sheets widen on the next Verify layout / Sync tabs; until then the
  // cell is dropped by name, never shifted.
  "Hajj": ["Season / Year", "Travel dates", "Package tier", "Pax",
    "Nights Makkah", "Nights Madinah", "Mina/Arafat category",
    "Hotel category", "Maktab preference", "Special requests"],
  "Visas": ["Country", "Travel date", "Visa type",
    "Applicant nationality", "Pax", "Entry type", "Stay duration",
    "Processing speed", "Documents ready?", "Special requests"],
  "Tours": ["Destination(s)", "Package or custom", "Nights",
    "Travel dates", "Adults",
    "Children", "Hotel category", "Meals", "Transfers", "Sightseeing",
    "Visa included?", "Special requests"],
  "Group Tickets": ["Route", "Airline", "Depart date", "Return date",
    "Seats", "Cabin", "Fare type", "Baggage", "Deposit terms",
    "Name-change policy",
    "Names deadline", "Special requests"],
};

// Block B — THE QUOTE. Vendor-editable, pale yellow.
//
// ── WHY THREE RATES AND NOT ONE ────────────────────────────────────────
//
// Every request carries Adults, Children and Infants as separate counts,
// and airlines price all three differently — an infant is usually a
// fraction of an adult fare and a child sits somewhere between. The
// sheet asked for a single "Rate". A supplier quoting a family of four
// therefore had one cell and three prices, and did what anyone would:
// picked one, or invented a blend, or wrote a total. The desk then
// compared those against each other as though they meant the same thing.
//
// A wrong child or infant fare is the most common reason a quotation
// comes back rejected, and it is invisible until the customer sees the
// invoice. So the cell count now matches the price count.
//
// "Total quoted" is written by the Gateway, never by the vendor: it is
// the number the desk compares on and applies margin to, and a figure
// two parties can both edit is a figure neither can trust.
var QUOTE_COLUMNS = ["Available", "Adult rate", "Child rate", "Infant rate",
  "Currency", "Rate basis", "Total quoted",
  "Valid until", "Inclusions", "Exclusions", "Notes", "Attachment link",
  "Submitted"];

// The rate cells, in passenger order — the order they are read, written
// and totalled in. Named because four places depend on it.
var RATE_COLUMNS = ["Adult rate", "Child rate", "Infant rate"];

/**
 * Columns the registry renamed, old name → new.
 *
 * Renaming in place is what keeps a legacy sheet's history intact: the
 * 150000 and 199000 fares stay in the cell they were typed into and
 * simply acquire the right heading. Copying to a new column and blanking
 * the old one would mean deciding what a single old figure MEANT for a
 * family of four, and any answer to that is invented.
 */
var HEADER_RENAMES = { "Rate": "Adult rate" };

/**
 * Which request column holds each passenger count, per tab.
 *
 * A total is only meaningful where the rates are genuinely per person.
 * Hotels are quoted per room per night and Transport per vehicle, so
 * multiplying either by a head count produces a confident wrong number —
 * those tabs get no total and the desk compares them exactly as before.
 */
var PAX_COLUMNS = {
  "Air Tickets": { adults: "Adults", children: "Children",
    infants: "Infants" },
  "Umrah": { adults: "Adults", children: "Children" },
  "Hajj": { adults: "Pax" },
  "Visas": { adults: "Pax" },
  "Tours": { adults: "Adults", children: "Children" },
  "Group Tickets": { adults: "Seats" },
};

// Block B2 — THE BOOKING (§6). Vendor-editable, like Block B. A supplier
// asked to hold a reservation had nowhere to put the thing that proves
// they did: the reference went into Notes if anywhere, and the
// confirmation PDF arrived on WhatsApp, outside the record.
var BOOKING_COLUMNS = ["Booking ref", "Booking document", "Booking notes",
  "Booking submitted"];

// Hidden, locked, ours.
//
// "Rate model" says which pricing contract a ROW was written under, and
// exists so the reader never has to guess. After the per-passenger split
// a blank "Total quoted" means two opposite things: on a row written
// under the new model it means the supplier has not finished quoting, and
// on a row written under the old one it means the column simply did not
// exist yet. Pricing the first as if it were the second charges a family
// of four for one adult. Nothing in the visible sheet distinguishes them,
// so the row records it itself.
var SYSTEM_COLUMNS = ["Status", "Pulled at", "Row hash", "Booking pulled at",
  "Rate model"];

var START_HERE = [
  ["MavensFLY — how this sheet works"],
  [""],
  ["1. Each tab is one service you supply. Every new request from MavensFLY appears as a new row."],
  ["2. The grey columns on the left are the request — they are locked; you cannot edit them."],
  ["3. The PALE YELLOW columns are yours: Available, Adult rate, Child rate, Infant rate, Currency, Rate basis, Valid until, Inclusions, Exclusions, Notes, Attachment link."],
  ["3a. Quote each passenger type separately — we compare on the total, and a wrong child or infant fare is the most common reason a quote is rejected."],
  ["3b. A greyed rate cell means this request has nobody of that type travelling. Leave it blank; the sheet will not let you type in it."],
  ["3c. 'Total quoted' is calculated for you and cannot be edited. It stays blank until every rate the request needs is filled — that is how you can tell your quote is complete."],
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
 * Bring a tab's headers into the order the registry declares, without
 * ever losing a value.
 *
 * ── THE BUG THIS REPLACES ──────────────────────────────────────────────
 *
 * The old rule was "append any missing header to the right, never
 * reorder". Sound reasoning — a column that moves under existing rows is
 * how data gets silently reattributed — but wrong in one case that kept
 * happening: the sheet ends with a HIDDEN, LOCKED system block. A new
 * column appended to the right of it is invisible to the vendor and
 * un-editable by them. "Fare type" was added to Group Tickets and landed
 * there. It looked fine from our side; the supplier simply never saw it,
 * and nobody could tell the difference between a column they ignored and
 * a column they could not reach.
 *
 * Two hand-written migrations already existed to work around exactly
 * this, one for "Last updated" and one for the booking block, each
 * naming a specific column. This is the general rule they were both
 * special cases of, so they are gone.
 *
 * ── WHY THIS IS STILL SAFE ─────────────────────────────────────────────
 *
 * Inserting a column shifts the ones after it, but every read and write
 * in this file resolves a column BY HEADER NAME, so a shifted column
 * carries its meaning with it. The two things that would be unsafe are
 * not done: a column is never deleted, and an existing column with data
 * is never moved. Only NEW columns are placed, and a new column has no
 * data to misplace.
 *
 * The one exception, argued: a canonical column stranded BEHIND the
 * system block is relocated. That column is invisible and locked, so it
 * has no vendor data to lose, and leaving it there is the whole defect.
 */
/**
 * A plan to turn `live` headers into `want`, without losing anything.
 *
 * PURE — no Sheet, no side effects — so the interesting cases can be
 * asserted directly instead of only ever being exercised against a live
 * spreadsheet. See tool/rules/headerplan.test.mjs.
 *
 * ── WHY A PLAN AND NOT JUST WRITES ─────────────────────────────────────
 *
 * The old routine appended anything missing to the far right. On a
 * legacy Group Tickets tab that produced:
 *
 *   … Adult rate(18) … Booking submitted(31) | Fare type | Child rate(32)
 *   | Infant rate(33) | Total quoted | Status …
 *
 * Adult rate at 18 and Child rate at 32 — thirteen columns apart, on the
 * far side of the booking block. A supplier fills the adult fare, sees
 * no child field anywhere near it, and ticks Submitted. The desk gets a
 * quote that looks complete and is not, which our own START HERE text
 * names as the commonest reason a quote is rejected. The layout
 * manufactured the error.
 *
 * Three operations, in this order:
 *   rename  a column the registry renamed (legacy "Rate" → "Adult rate").
 *           In place, so every historical value stays exactly where and
 *           what it was.
 *   move    a column that exists but is in the wrong place. Carries its
 *           data with it.
 *   insert  a column that does not exist yet, AT its registry position —
 *           never at the end.
 *
 * Columns the sheet has and the registry does not are never touched and
 * never deleted; they end up after the canonical block.
 */
function planHeaderOps_(live, want, renames) {
  var ops = [];
  var cur = live.slice();
  var i, j;

  // 1. Renames first, so the rest of the plan sees the new names.
  var ren = renames || {};
  for (i = 0; i < cur.length; i++) {
    var to = ren[cur[i]];
    if (to && cur.indexOf(to) === -1) {
      ops.push({ op: "rename", at: i + 1, from: cur[i], to: to });
      cur[i] = to;
    }
  }

  // 2. Walk the registry order, fixing position by position. At step i
  //    everything before i is already correct, so only cur[i] onwards
  //    can move — which is what makes this terminate and be idempotent.
  for (i = 0; i < want.length; i++) {
    if (cur[i] === want[i]) continue;
    j = cur.indexOf(want[i], i);
    if (j === -1) {
      ops.push({ op: "insert", at: i + 1, name: want[i] });
      cur.splice(i, 0, want[i]);
    } else {
      ops.push({ op: "move", from: j + 1, to: i + 1, name: want[i] });
      cur.splice(i, 0, cur.splice(j, 1)[0]);
    }
  }
  return { ops: ops, result: cur };
}

/**
 * The complete new grid, computed in memory.
 *
 * PURE — no Sheet, no API calls. Given every value the tab currently
 * holds and the header the registry wants, this returns the finished
 * grid ready to be written in ONE call.
 *
 * ── WHY THIS REPLACED PER-COLUMN MUTATION ──────────────────────────────
 *
 * The previous version applied the plan to the LIVE tab one operation at
 * a time: insertColumnBefore, moveColumns, setValue, each a round trip.
 * On a real sheet that ran past two minutes, the caller's fetch aborted,
 * and the tab was left in whatever half-written state it had reached —
 * on Qasim's Air Tickets tab, a correct new header above three empty
 * rows where three real requests used to be, including quoted fares of
 * 150000 and 199000.
 *
 * Two things were wrong and only one of them was speed. Mutating the
 * live tab as you go means an interruption is a corruption. Computing
 * the answer first and writing it once means an interruption is a
 * no-op: `setValues` either lands whole or does not land.
 *
 * Every source value follows its column. A column the registry has and
 * the sheet does not gets a blank; a column the sheet has and the
 * registry does not is kept, after the canonical block, with its data.
 */
function remapGrid_(values, want, renames) {
  var ren = renames || {};
  var live = [];
  var i, r, c;
  var head = (values && values[0]) || [];
  for (c = 0; c < head.length; c++) live.push(String(head[c]).trim());
  while (live.length && live[live.length - 1] === "") live.pop();

  // Apply renames to the live names first, so lookups below find them.
  for (i = 0; i < live.length; i++) {
    if (ren[live[i]] && live.indexOf(ren[live[i]]) === -1) {
      live[i] = ren[live[i]];
    }
  }

  // Final column order: the registry, then anything the sheet has that
  // the registry does not know about. Nothing is ever dropped.
  var order = want.slice();
  for (i = 0; i < live.length; i++) {
    if (order.indexOf(live[i]) === -1 && live[i] !== "") order.push(live[i]);
  }

  // Where each output column reads from. -1 = new, so blank.
  var from = [];
  for (i = 0; i < order.length; i++) from.push(live.indexOf(order[i]));

  var out = [order.slice()];
  for (r = 1; r < values.length; r++) {
    var row = [];
    for (c = 0; c < order.length; c++) {
      row.push(from[c] === -1 ? "" : (values[r][from[c]] ?? ""));
    }
    out.push(row);
  }
  return { grid: out, order: order, live: live };
}

/**
 * Make the grid wide enough BEFORE writing a single header.
 *
 * This is the whole of DEFECT 1. A legacy sheet is 33 columns wide; the
 * registry now needs 38. Writing header 34 threw
 * "Kolumnerna är utanför marginalerna" — the Apps Script project locale
 * is Swedish, so Google's own exception came back in Swedish, and the
 * operator saw an untranslated sentence with no tab name, no column
 * number and no width. Two failures in one: the grid was never grown,
 * and the error could not be acted on.
 */
function ensureWidth_(sheet, needed) {
  var have = sheet.getMaxColumns();
  if (have >= needed) return have;
  sheet.insertColumnsAfter(have, needed - have);
  return sheet.getMaxColumns();
}

/**
 * Sheets errors, with the facts an operator needs.
 *
 * Google's exception text arrives in a language we do not control and
 * cannot predict.
 *
 * It was first attributed to the owning Google account's language
 * setting. That is DISPROVEN: the account was already English (United
 * States) when the Swedish text appeared. The runtime is resolving a
 * locale from somewhere else — most likely the request — and chasing it
 * is not worth the time, because the fix does not depend on knowing. Whatever it says,
 * the tab, the column being written and the sheet's actual width are
 * ours to add — and they are the three things that identify the
 * problem.
 */
function sheetError_(err, tab, col, sheet) {
  var width = "?";
  try { width = String(sheet.getMaxColumns()); } catch (e) { /* keep ? */ }
  return "tab \"" + tab + "\", column " + col + " of a sheet " + width +
    " columns wide: " + String(err && err.message ? err.message : err);
}

/**
 * Bring a tab into registry order, atomically, with a restorable backup.
 *
 * ── THE FAILURE THIS IS BUILT AROUND ───────────────────────────────────
 *
 * The previous version walked the plan against the LIVE tab — insert a
 * column, move a column, write a header — each one a round trip. On a
 * real sheet it ran past two minutes, the caller aborted, and the tab
 * was left half-written: on Qasim's Air Tickets tab, a correct new
 * header above three empty rows where three real requests had been.
 * That is the worst thing this codebase has done.
 *
 * The shape that cannot do it again:
 *
 *   read    the whole tab, once
 *   compute the finished grid in memory (remapGrid_, pure)
 *   back up the tab under a timestamped name
 *   write   the grid in a SINGLE setValues
 *   verify  the header landed
 *   drop    the backup only then
 *
 * An interruption anywhere before the write is a no-op. `setValues`
 * either lands whole or does not land. And if the write lands but the
 * verify disagrees, the backup is KEPT and named in the error, so the
 * operator restores from a tab in the same spreadsheet rather than
 * hunting through Drive version history.
 *
 * `dryRun` computes and reports everything and writes nothing.
 */
function migrateTab_(ss, sheet, headers, dryRun) {
  var tab = sheet.getName();
  var lastRow = Math.max(sheet.getLastRow(), 1);
  var lastCol = Math.max(sheet.getLastColumn(), 1);

  // ONE read. Everything below works from this.
  var values = sheet.getRange(1, 1, lastRow, lastCol).getValues();
  var remap = remapGrid_(values, headers, HEADER_RENAMES);
  var plan = planHeaderOps_(remap.live, headers, {});

  if (dryRun) {
    return { tab: tab, before: remap.live, after: remap.order,
      ops: plan.ops, rows: Math.max(lastRow - 1, 0),
      widthNow: sheet.getMaxColumns(), widthNeeded: remap.order.length };
  }

  // Already correct. Idempotence is the normal outcome of a second run,
  // not a special case — and it must cost nothing.
  if (remap.order.join("\u0000") === remap.live.join("\u0000")) {
    return { tab: tab, ok: true, ops: [], unchanged: true,
      rows: Math.max(lastRow - 1, 0) };
  }

  var stamp = Utilities.formatDate(new Date(),
    ss.getSpreadsheetTimeZone() || "Asia/Karachi", "yyyy-MM-dd HH.mm.ss");
  var backupName = tab + " — backup " + stamp;
  var backup = null;
  try {
    backup = sheet.copyTo(ss).setName(backupName);
    // Out of the way, and obviously not a live tab.
    backup.hideSheet();
  } catch (err) {
    return { tab: tab, ok: false,
      error: "could not create a backup before migrating, so nothing was " +
        "changed: " + String(err && err.message ? err.message : err) };
  }

  try {
    ensureWidth_(sheet, remap.order.length);
    if (sheet.getMaxRows() < remap.grid.length) {
      sheet.insertRowsAfter(sheet.getMaxRows(),
        remap.grid.length - sheet.getMaxRows());
    }
    // THE write. One call, whole grid.
    sheet.getRange(1, 1, remap.grid.length, remap.order.length)
      .setValues(remap.grid);

    // Verify from the sheet, not from our own variables.
    var wrote = sheet.getRange(1, 1, 1, remap.order.length).getValues()[0];
    for (var i = 0; i < remap.order.length; i++) {
      if (String(wrote[i]).trim() !== remap.order[i]) {
        return { tab: tab, ok: false, backup: backupName,
          error: "the header did not land as computed (column " + (i + 1) +
            " reads \"" + wrote[i] + "\", expected \"" + remap.order[i] +
            "\"). The tab BEFORE this ran is kept as \"" + backupName +
            "\" — restore from it." };
      }
    }
  } catch (err) {
    return { tab: tab, ok: false, backup: backupName,
      error: sheetError_(err, tab, remap.order.length, sheet) +
        ". The tab BEFORE this ran is kept as \"" + backupName +
        "\" — restore from it." };
  }

  // Verified. The backup has done its job.
  try { ss.deleteSheet(backup); } catch (err) { /* harmless if it stays */ }
  return { tab: tab, ok: true, ops: plan.ops,
    rows: Math.max(lastRow - 1, 0) };
}

/**
 * What the sheet's headers look like next to what they should be.
 *
 * Read-only, and deliberately reports position as well as presence: a
 * column that exists but sits behind the hidden system block is
 * unreachable by the vendor, which from their side is identical to a
 * column that does not exist. "Every header is present" was true of the
 * Group Tickets tab the whole time "Fare type" was invisible.
 */
function verifyLayout_(ss) {
  var out = [];
  var names = Object.keys(SERVICE_TABS);
  for (var i = 0; i < names.length; i++) {
    var tab = names[i];
    var sheet = ss.getSheetByName(tab);
    if (!sheet) continue;
    var want = headersForTab_(tab);
    var map = headerMap_(sheet);
    var live = [];
    var lastCol = Math.max(sheet.getLastColumn(), 1);
    var row = sheet.getRange(1, 1, 1, lastCol).getValues()[0];
    for (var c = 0; c < row.length; c++) live.push(String(row[c]).trim());

    var missing = [], stranded = [], misordered = [], extra = [];
    var sysStart = map[SYSTEM_COLUMNS[0]] || 0;
    var prev = 0;
    for (var w = 0; w < want.length; w++) {
      var h = want[w];
      if (!map[h]) { missing.push(h); continue; }
      if (sysStart && map[h] > sysStart &&
          SYSTEM_COLUMNS.indexOf(h) === -1) {
        stranded.push(h);
      } else if (map[h] < prev) {
        misordered.push(h);
      }
      if (map[h] > prev) prev = map[h];
    }
    for (var l = 0; l < live.length; l++) {
      if (live[l] && want.indexOf(live[l]) === -1) extra.push(live[l]);
    }
    out.push({ tab: tab, columns: lastCol, missing: missing,
      stranded: stranded, misordered: misordered, extra: extra,
      ok: !missing.length && !stranded.length && !misordered.length });
  }
  return out;
}

/**
 * Bump when anything in the cosmetic block of ensureTab_ changes —
 * colours, dropdowns, protections, conditional rules, frozen panes.
 *
 * A tab records the version it was last painted with, and a tab already
 * painted with the current one is left alone. See ensureTab_.
 */
var FORMAT_VERSION = 2;

/**
 * Ensures a service tab exists with headers, dropdowns, protections,
 * conditional formatting and frozen panes. Safe to re-run.
 */
function ensureTab_(ss, tabName, force) {
  var headers = headersForTab_(tabName);
  if (!headers) throw "unknown_tab";
  var sheet = ss.getSheetByName(tabName);
  if (!sheet) sheet = ss.insertSheet(tabName);
  var map = headerMap_(sheet);
  // Renames, inserts and moves are all one plan now — see
  // planHeaderOps_. The legacy "Rate" → "Adult rate" rename used to be
  // done by hand here, before a separate routine appended the missing
  // columns to the far right; that split is what let Adult rate sit
  // thirteen columns from Child rate.
  var recon = migrateTab_(ss, sheet, headers, false);
  if (recon.ok === false) {
    // Carry the backup name with the failure. Throwing the bare message
    // dropped it, so the caller reported "Umrah: <error>" without the
    // one thing the operator needs to act — the name of the tab holding
    // their data as it was a second earlier.
    var failed = new Error(recon.error);
    failed.backup = recon.backup;
    throw failed;
  }
  map = headerMap_(sheet);

  // ── WHY A TAB THAT NEEDS NOTHING COSTS NOTHING ─────────────────────
  //
  // Everything below this point is APPEARANCE: block colours, the
  // dropdowns, the protected ranges, the conditional rules, the frozen
  // panes. It is roughly thirty round trips to Google per tab, so eight
  // tabs is around 240 — which is why a sync over eight EMPTY tabs took
  // longer than eighty seconds and looked, to the operator, like a dead
  // button.
  //
  // None of it changes between runs. A tab records the format version
  // it was last painted with, and a tab whose layout the migration left
  // alone and whose paint is current is skipped entirely. The first run
  // after a format change still does the full pass; every run after
  // that is nearly free, which is what makes "press it again and see it
  // report no changes" a reasonable thing to ask of anyone.
  var stampKey = "FMT:" + ss.getId() + ":" + tabName;
  if (!force && recon.unchanged &&
      props_().getProperty(stampKey) === String(FORMAT_VERSION)) {
    sheet.__migration = recon;
    return sheet;
  }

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
  // "Total quoted" sits inside the yellow block but is NOT the vendor's
  // to write: it is the number the desk compares on and applies margin
  // to. Shaded apart so it reads as an answer rather than a question,
  // and protected below.
  if (map["Total quoted"]) {
    sheet.getRange(2, map["Total quoted"], maxRows - 1, 1)
      .setBackground("#eceff1").setFontWeight("bold");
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
  // Thousands separators on every money column.
  //
  // `150000` and `1500000` are one keystroke apart and look almost
  // identical in a narrow cell — a PKR 1.35 million error on one quote
  // with nothing on screen to catch it. `150,000` against `1,500,000`
  // is unmissable. No currency prefix: `Currency` is its own column, and
  // a hardcoded "PKR" would be wrong for the SAR and AED quotes that
  // arrive every week.
  //
  // Also clears any data validation these columns inherited. A dropdown
  // chevron on a free-numeric cell invites a click that does nothing,
  // and on "Total quoted" — which is computed and locked — it actively
  // implies the vendor is supposed to pick something.
  var moneyCols = RATE_COLUMNS.concat(["Total quoted"]);
  for (var rc = 0; rc < moneyCols.length; rc++) {
    if (!map[moneyCols[rc]]) continue;
    sheet.getRange(2, map[moneyCols[rc]], maxRows - 1, 1)
      .setNumberFormat("#,##0")
      .setDataValidation(null);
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
  // The computed total. A figure both sides can edit is a figure neither
  // can trust, and this one decides the selling price.
  if (map["Total quoted"]) {
    var lockTotal = sheet.getRange(1, map["Total quoted"], maxRows, 1)
      .protect().setDescription("Total quoted — calculated (locked)");
    lockTotal.removeEditors(lockTotal.getEditors());
    if (lockTotal.canDomainEdit()) lockTotal.setDomainEdit(false);
  }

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

  backfillRateCells_(sheet, map);

  sheet.setFrozenRows(1);
  sheet.setFrozenColumns(map["Request ID"] || 1);
  // Painted, and recorded as painted. Written LAST: a stamp set before
  // the work would let a run that died halfway be skipped forever.
  props_().setProperty(stampKey, String(FORMAT_VERSION));
  // The migration's own account of what it did travels back up, so the
  // caller can say "nothing to do" instead of "done" — see
  // syncVendorTabs_.
  sheet.__migration = recon;
  return sheet;
}

/**
 * Give every request still awaiting a quote the new rate cells.
 *
 * Without this the split only reaches requests sent AFTER the upgrade,
 * and every request already sitting on a supplier's sheet keeps a single
 * open rate cell and no total — the exact ambiguity the split exists to
 * remove, preserved on precisely the rows that are live right now.
 *
 * Skips rows already pulled: a quote that has been collected is history,
 * and rewriting its cells would change what the supplier is recorded as
 * having said.
 */
function backfillRateCells_(sheet, map) {
  var pax = PAX_COLUMNS[sheet.getName()];
  if (!pax || !map["Adult rate"] || !map["Total quoted"]) return;
  if (!map["Request ID"] || !map["Rate model"]) return;
  var last = lastRequestRow_(sheet, map["Request ID"]);
  if (last < 2) return;
  var n = last - 1;

  // ── BATCHED, BECAUSE THE PER-ROW VERSION WAS THE TWO MINUTES ────────
  //
  // This used to call applyRateCells_ per row, and that function makes
  // roughly eight Sheets round trips each — getRange/setDataValidation/
  // setBackground/setFormula, one cell at a time. Fifty rows was four
  // hundred round trips, which is how a header migration came to take
  // longer than the caller was willing to wait, abort mid-flight, and
  // leave a tab half-written.
  //
  // Everything below is read as whole columns and written as whole
  // columns: a fixed handful of calls whatever the row count.
  var col = function (name) {
    return map[name]
      ? sheet.getRange(2, map[name], n, 1).getValues() : null;
  };
  var models = col("Rate model");
  var pulled = col("Pulled at");
  var counts = {
    adults: pax.adults ? col(pax.adults) : null,
    children: pax.children ? col(pax.children) : null,
    infants: pax.infants ? col(pax.infants) : null,
  };
  var num = function (v) {
    var x = parseInt(String(v == null ? "" : v).replace(/[^0-9]/g, ""), 10);
    return isNaN(x) ? 0 : x;
  };

  var block = SpreadsheetApp.newDataValidation()
    .requireFormulaSatisfied("=FALSE")
    .setAllowInvalid(false)
    .setHelpText("This request has no passengers of this type — leave " +
      "it blank. Quote each passenger type that IS travelling in its " +
      "own cell.")
    .build();

  var rateCols = [["Adult rate", "adults"], ["Child rate", "children"],
    ["Infant rate", "infants"]];

  // A batched write covers EVERY row in the range, including the ones
  // this is supposed to leave alone. So the current state is read first
  // and written back unchanged for those rows — otherwise a whole-column
  // write would strip the formatting off, and blank the computed total
  // of, every quote that has already been pulled.
  var existing = {};
  for (var e = 0; e < rateCols.length; e++) {
    var en = rateCols[e][0];
    if (!map[en]) continue;
    var er = sheet.getRange(2, map[en], n, 1);
    existing[en] = { bg: er.getBackgrounds(), dv: er.getDataValidations() };
  }
  var existingTotals =
    sheet.getRange(2, map["Total quoted"], n, 1).getFormulas();

  var validations = { "Adult rate": [], "Child rate": [], "Infant rate": [] };
  var colours = { "Adult rate": [], "Child rate": [], "Infant rate": [] };
  var totals = [];
  var stamps = [];
  var touched = false;

  for (var i = 0; i < n; i++) {
    var row = i + 2;
    var skip = (models && String(models[i][0]).trim() !== "") ||
      (pulled && String(pulled[i][0]).trim() !== "");
    var c = {
      adults: counts.adults ? num(counts.adults[i][0]) : 0,
      children: counts.children ? num(counts.children[i][0]) : 0,
      infants: counts.infants ? num(counts.infants[i][0]) : 0,
    };
    var needed = [], terms = [];
    for (var k = 0; k < rateCols.length; k++) {
      var name = rateCols[k][0];
      var count = c[rateCols[k][1]];
      var open = !skip && count > 0;
      var keep = existing[name];
      validations[name].push([
        skip && keep ? keep.dv[i][0] : (open ? null : block)]);
      colours[name].push([
        skip && keep ? keep.bg[i][0] : (open ? "#fff9c4" : "#e0e0e0")]);
      if (open && map[name]) {
        var a1 = sheet.getRange(row, map[name]).getA1Notation();
        needed.push(a1);
        terms.push(count + "*" + a1);
      }
    }
    if (skip || !needed.length) {
      // Whatever is there stays there. A pulled quote's total is a
      // record of what a supplier was shown.
      totals.push([existingTotals[i][0]]);
      stamps.push([models ? models[i][0] : ""]);
      continue;
    }
    touched = true;
    var basis = map["Rate basis"]
      ? sheet.getRange(row, map["Rate basis"]).getA1Notation() : "";
    var guard = "COUNT(" + needed.join(",") + ")<" + needed.length;
    if (basis) guard = "OR(" + guard + "," + basis + "<>\"per person\")";
    // Same outer IFERROR as the per-row path — a supplier must never
    // open their sheet to "#ERROR!" in a column they do not own.
    totals.push(["=IFERROR(IF(" + guard + ",\"\"," +
      terms.join("+") + "),\"\")"]);
    stamps.push(["per-pax"]);
  }
  if (!touched) return;

  for (var m = 0; m < rateCols.length; m++) {
    var cname = rateCols[m][0];
    if (!map[cname]) continue;
    var range = sheet.getRange(2, map[cname], n, 1);
    range.setDataValidations(validations[cname]);
    range.setBackgrounds(colours[cname]);
  }
  sheet.getRange(2, map["Total quoted"], n, 1).setFormulas(totals);
  sheet.getRange(2, map["Rate model"], n, 1).setValues(stamps);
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
  // Cheap, and this is the path that writes the dates a supplier reads.
  // A sheet that has never been through syncVendorTabs would otherwise
  // render every one of them in whatever locale it was created under.
  pinSheetLocale_(ss);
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
      .replace(/\d{1,2}:\d{2}/g, "")
      // An attribution token — utm_campaign=120210987654321,
      // gclid=…, fbclid=… — is an ad platform's id, not a phone
      // number. Meta and Google both use 15-17 digit campaign ids, and
      // this guard read one as contact details and refused the WHOLE
      // row. A request accepted by the public page then reached no
      // supplier at all, with a success message on the customer's
      // screen. The value is still stripped rather than trusted: what
      // is removed here is a `key=value` pair, so a bare phone number
      // sitting in the same cell is still caught.
      .replace(/\b[a-z_]{2,}=[^\s|&,;]+/gi, "");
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
  applyRateCells_(sheet, map, target, row);

  // ── READ THE ROW BACK, AND NEVER LEAVE AN ERROR IN IT ───────────────
  //
  // A supplier's sheet was found carrying "#ERROR!" in Total quoted on
  // the first row of a brand-new request, before the vendor had typed
  // anything. Nobody found out from the system; a human opened the
  // sheet and saw it. Writing a cell and never looking at it again is
  // how that survives.
  //
  // So the row is read back after it is written. An error value in a
  // cell WE wrote is blanked — a supplier seeing nothing is recoverable,
  // a supplier seeing #ERROR! on day one is not — and the fact is
  // returned to the caller, which records it against the request rather
  // than reporting a clean delivery.
  var cellErrors = scrubRowErrors_(sheet, target, map);
  return { ok: true, row: target, updated: updated, tab: sheet.getName(),
    fieldsChanged: fieldsChanged,
    cellErrors: cellErrors.length ? cellErrors : undefined };
}

/**
 * Blank any error value in a row we just wrote, and name the columns.
 *
 * Only OUR columns are touched: a vendor who types "=1/0" into their own
 * notes cell is their business. The four values below are every error a
 * Sheets formula can produce, in the locale-independent forms Sheets
 * returns them as.
 */
var CELL_ERRORS = ["#ERROR!", "#REF!", "#VALUE!", "#N/A", "#DIV/0!",
  "#NAME?", "#NUM!", "#NULL!"];

function scrubRowErrors_(sheet, rowIdx, map) {
  var width = sheet.getLastColumn();
  if (!width) return [];
  var range = sheet.getRange(rowIdx, 1, 1, width);
  var values = range.getValues()[0];
  var header = sheet.getRange(1, 1, 1, width).getValues()[0];
  var hit = [];
  for (var c = 0; c < values.length; c++) {
    var v = String(values[c]).trim();
    if (CELL_ERRORS.indexOf(v) === -1) continue;
    var name = String(header[c]).trim();
    hit.push({ column: name || ("column " + (c + 1)), value: v });
    // Clear the formula AND the value: leaving the formula means the
    // error returns the moment anything recalculates.
    sheet.getRange(rowIdx, c + 1).setFormula("");
  }
  return hit;
}

/**
 * Set up one row's rate cells for the passengers it actually carries.
 *
 * ── LOCK WHAT DOES NOT APPLY ───────────────────────────────────────────
 *
 * A request for two adults still shows a Child rate and an Infant rate
 * cell. Left open they are an invitation: some suppliers fill them with
 * the adult fare "to be safe", others with a zero, and both land in a
 * total. Cells for a passenger type nobody is travelling are greyed and
 * refuse input, with a message saying why. The vendor is told, not
 * silently corrected.
 *
 * ── THE TOTAL IS BLANK OR RIGHT, NEVER NEARLY RIGHT ────────────────────
 *
 * The formula stays empty until every rate the request NEEDS is filled.
 * A supplier who quotes the adult fare and leaves the child fare for
 * later would otherwise produce a total that looks complete and
 * understates the booking by a child's fare — the exact error that gets
 * a quotation rejected at the invoice.
 *
 * It is also gated on "per person": these three columns mean per
 * passenger, and a supplier who marks the row "total" or "per room per
 * night" is telling us the multiplication does not apply. Blank is the
 * honest answer there, and the desk falls back to reading the rate
 * itself, exactly as it did before this column existed.
 */
function applyRateCells_(sheet, map, rowIdx, row) {
  var pax = PAX_COLUMNS[sheet.getName()];
  // With no passenger model for this tab there is nothing to lock and
  // nothing to total — Hotels and Transport land here by design.
  if (!pax || !map["Adult rate"]) return;
  var counts = { adults: 0, children: 0, infants: 0 };
  ["adults", "children", "infants"].forEach(function (k) {
    if (!pax[k]) return;
    // From the payload when appending, from the row itself when
    // backfilling an existing request.
    var raw = row && row[pax[k]] !== undefined && row[pax[k]] !== null
      ? row[pax[k]]
      : (map[pax[k]] ? sheet.getRange(rowIdx, map[pax[k]]).getValue() : "");
    var n = parseInt(String(raw).replace(/[^0-9]/g, ""), 10);
    counts[k] = isNaN(n) ? 0 : n;
  });

  var block = SpreadsheetApp.newDataValidation()
    .requireFormulaSatisfied("=FALSE")
    .setAllowInvalid(false)
    .setHelpText("This request has no passengers of this type — leave " +
      "it blank. Quote each passenger type that IS travelling in its " +
      "own cell.")
    .build();

  var pairs = [["Adult rate", counts.adults], ["Child rate", counts.children],
    ["Infant rate", counts.infants]];
  var needed = [];
  for (var i = 0; i < pairs.length; i++) {
    var col = map[pairs[i][0]];
    if (!col) continue;
    var cell = sheet.getRange(rowIdx, col);
    if (pairs[i][1] > 0) {
      cell.setDataValidation(null).setBackground("#fff9c4");
      needed.push(cell.getA1Notation());
    } else {
      cell.setDataValidation(block).setBackground("#e0e0e0");
    }
  }

  if (!map["Total quoted"]) return;
  var totalCell = sheet.getRange(rowIdx, map["Total quoted"]);
  if (!needed.length) { totalCell.setFormula(""); return; }
  // The row now carries the per-passenger contract. Stamped BEFORE the
  // formula so a script that dies halfway leaves a row the reader treats
  // conservatively rather than one it prices wrongly.
  if (map["Rate model"]) {
    sheet.getRange(rowIdx, map["Rate model"]).setValue("per-pax");
  }
  var terms = [];
  for (var j = 0; j < pairs.length; j++) {
    var c2 = map[pairs[j][0]];
    if (!c2 || pairs[j][1] <= 0) continue;
    terms.push(pairs[j][1] + "*" +
      sheet.getRange(rowIdx, c2).getA1Notation());
  }
  var basis = map["Rate basis"]
    ? sheet.getRange(rowIdx, map["Rate basis"]).getA1Notation() : "";
  var guard = "COUNT(" + needed.join(",") + ")<" + needed.length;
  if (basis) guard = "OR(" + guard + "," + basis + "<>\"per person\")";
  // ── WHY IFERROR, EVEN THOUGH THE GUARD ALREADY EXISTS ──────────────
  //
  // A live supplier sheet was observed carrying "#ERROR!" in Total
  // quoted on the very first row, before the vendor had typed anything.
  // Whatever produced it — a locale that expects ";" between arguments,
  // a rate cell holding text, a column that moved under the formula —
  // the answer a supplier should see is a BLANK, never an error. They
  // did not write it, they cannot fix it, and it makes the sheet look
  // broken on the day they open it.
  //
  // The guard stays: it is what keeps the total blank until the quote is
  // complete. IFERROR is the outer layer for everything the guard cannot
  // anticipate.
  totalCell.setFormula("=IFERROR(IF(" + guard + ",\"\"," +
    terms.join("+") + "),\"\")");
  // These three columns ARE per person; say so, so the total appears
  // without the vendor having to know that it depends on this cell.
  if (map["Rate basis"] &&
      String(sheet.getRange(rowIdx, map["Rate basis"]).getValue()).trim()
        === "") {
    sheet.getRange(rowIdx, map["Rate basis"]).setValue("per person");
  }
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
    var name = requestId + " - " + tabName + " screenshot.png";
    var folder = attachmentsFolder_();
    // Filed on an earlier pass? Reuse it. The attachment backfill
    // re-visits already-pulled rows, and without this every visit
    // would mint another copy of the same screenshot into Drive.
    var existing = folder.getFilesByName(name);
    if (existing.hasNext()) return existing.next().getUrl();
    var blob = UrlFetchApp.fetch(v.getContentUrl()).getBlob();
    var file = folder.createFile(blob).setName(name);
    file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW);
    return file.getUrl();
  } catch (err) {
    return ""; // an unreadable image must not sink the whole quote
  }
}

/** Is a floating (over-grid) image anchored on exactly this row?
 *  Apps Script exposes no way to read a floating image's bytes — this
 *  only DETECTS one, so the desk can tell the supplier exactly what to
 *  fix instead of showing "no attachment". Exact-row only: with data
 *  rows packed together, any tolerance would blame the neighbour. */
function floatingImageNear_(sheet, row) {
  try {
    var imgs = sheet.getImages();
    for (var i = 0; i < imgs.length; i++) {
      var a = imgs[i].getAnchorCell();
      if (a && a.getRow() === row) return true;
    }
  } catch (err) { /* older runtime without getImages */ }
  return false;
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
        // Still nothing? If a screenshot is FLOATING over this row
        // (plain Ctrl+V instead of Insert > Image in cell), no API can
        // read its bytes — but detecting it turns the desk's mystery
        // "no attachment" into an instruction the supplier can follow.
        if (rowObj["Attachment link"] === "" &&
            floatingImageNear_(sheet, r + 2)) {
          rowObj["Attachment link"] = "floating-image";
        }
      }
      out.push(rowObj);
    }
  });
  return { ok: true, quotes: out };
}

/**
 * Late attachments. "Pulled at" gates readQuotes_ — deliberately, so a
 * row is collected once — but a vendor who fills the fares, ticks
 * Submitted, and only THEN pastes the screenshot leaves a quote on the
 * desk with no attachment forever ("Supplier attachment — not filed
 * yet"). This action re-reads JUST the attachment cell of the specific
 * rows the server still holds empty, regardless of the pulled stamp:
 * typed URL, hyperlink over text, in-cell image (filed to Drive,
 * reused by name on repeat visits), or the floating-image marker.
 */
function readQuoteAttachments_(p) {
  assertAllowedSheet_(p.sheetId);
  var wanted = {};
  (p.requestIds || []).slice(0, 50).forEach(function (id) {
    var k = String(id || "").trim().toUpperCase();
    if (k) wanted[k] = true;
  });
  var ss = SpreadsheetApp.openById(p.sheetId);
  var out = [];
  Object.keys(SERVICE_TABS).forEach(function (tabName) {
    var sheet = ss.getSheetByName(tabName);
    if (!sheet) return;
    var map = headerMap_(sheet);
    if (!map["Request ID"] || !map["Attachment link"]) return;
    var last = sheet.getLastRow();
    if (last < 2) return;
    var values = sheet.getRange(2, 1, last - 1, sheet.getLastColumn())
      .getValues();
    for (var r = 0; r < values.length; r++) {
      var id = String(values[r][map["Request ID"] - 1] || "")
        .trim().toUpperCase();
      if (!wanted[id]) continue;
      var url = String(values[r][map["Attachment link"] - 1] || "").trim();
      if (!url) {
        try {
          var rt = sheet.getRange(r + 2, map["Attachment link"])
            .getRichTextValue();
          if (rt && rt.getLinkUrl()) url = String(rt.getLinkUrl());
        } catch (err) { /* older runtime: fall through to the image */ }
      }
      if (!url) {
        url = extractCellImage_(
          sheet, r + 2, map["Attachment link"], id, tabName);
      }
      if (!url && floatingImageNear_(sheet, r + 2)) url = "floating-image";
      if (url) out.push({ requestId: id, tab: tabName, url: url });
    }
  });
  return { ok: true, attachments: out };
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
 *
 * ── THE EMAIL CHECK THAT USED TO BE HERE ───────────────────────────────
 *
 * This refused to run without a vendor email, on the reasoning that
 * link-sharing is not access control. That reasoning is still right —
 * but the sharing it guarded no longer happens here. It was moved out
 * deliberately (see the comment above the return): create-then-share was
 * inverted so the most irreversible step, granting a third party Editor
 * access to a file of supplier rates, comes after the caller has stored
 * the id. `reshareVendorSheet_` does the sharing and requires the email
 * itself, which is where the check belongs and where it now lives alone.
 *
 * So the check here guarded nothing, and it was not harmless. The
 * campaign panel calls this action to create a campaign's own quoting
 * book — an INTERNAL sheet with no external vendor and therefore no
 * email to send — so "Create campaign sheet" could never succeed. It
 * returned an error, the id came back empty, and the panel threw "the
 * Gateway returned no sheet id" every time it was pressed.
 *
 * Creating an unshared spreadsheet in the company's own Drive folder is
 * not a disclosure. Sharing one is, and that is still gated.
 */
function createVendorSheet_(p) {
  var name = String(p.vendorName || "").trim();
  var services = p.services || [];
  if (!name) return { error: "vendorName required" };
  if (!services.length) return { error: "tick at least one service first" };

  var title = "MavensFLY — " + name + " — Vendor Sheet";
  var folder = vendorsFolder_();

  // ── ADOPT BEFORE CREATING ──────────────────────────────────────────
  //
  // A press that appears to do nothing gets pressed again. This one
  // created a spreadsheet, shared it to the vendor's email as Editor and
  // sent them a Google invite — and then failed to tell the caller the
  // id, so the dialog still read "No sheet yet". Five presses in four
  // minutes produced five identically-named spreadsheets in the company
  // Drive and five share invites to a third party, four of them orphans
  // that nobody can see and nobody will ever clean up, still granting
  // Editor access to a file that will hold supplier rates.
  //
  // So the first thing this does is look for the sheet it is about to
  // create. Idempotent by title within the Vendors folder: pressing
  // twice adopts, never mints.
  var existing = folder.getFilesByName(title);
  if (existing.hasNext()) {
    var found = existing.next();
    var extra = 0;
    while (existing.hasNext()) { existing.next(); extra++; }
    var adopted = SpreadsheetApp.openById(found.getId());
    pinSheetLocale_(adopted);
    ensureStartHere_(adopted);
    services.forEach(function (t) { ensureTab_(adopted, String(t)); });
    return { ok: true, adopted: true, sheetId: adopted.getId(),
      sheetUrl: adopted.getUrl(),
      // Named so the admin can show it: duplicates already in the folder
      // are a mess somebody has to clear up by hand, and silence about
      // them is how they went unnoticed in the first place.
      duplicatesInFolder: extra,
      shared: false };
  }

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
  // renders in their own timezone (DEFECT 5) — and in English, which is
  // a separate setting and the one that was wrong. See pinSheetLocale_.
  pinSheetLocale_(ss);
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

  // Sharing is NOT done here any more.
  //
  // The old order was: create, share, email a third party, then return
  // an id the caller failed to store. The most irreversible step —
  // granting a vendor Editor access to a file of supplier rates and
  // notifying them — happened before the cheapest one. Inverted: this
  // returns the id, the caller persists it against the vendor record,
  // and only then calls `reshareVendorSheet` to grant access. A create
  // that the caller cannot record is now a create that nobody was told
  // about, which is recoverable; the other way round was not.
  return { ok: true, sheetId: ss.getId(), sheetUrl: ss.getUrl(),
    shared: false };
}

/**
 * Every spreadsheet sitting in the Vendors folder.
 *
 * The caller knows which ids its vendor records point at; this knows
 * what is actually on the Drive. The difference is the orphans — files
 * still shared as Editor to somebody's email, holding supplier rates,
 * that no record references and therefore nobody monitors. They are
 * invisible by construction until something goes looking.
 *
 * Read-only. Listing them is safe; deleting them is a human decision
 * about a file that may contain a supplier's typed work.
 */
function listVendorSheets_() {
  var folder = vendorsFolder_();
  var files = folder.getFiles();
  var out = [];
  var guard = 0;
  while (files.hasNext() && guard < 200) {
    guard++;
    var f = files.next();
    if (f.getMimeType() !== MimeType.GOOGLE_SHEETS) continue;
    var editors = [];
    try {
      f.getEditors().forEach(function (e) { editors.push(e.getEmail()); });
    } catch (err) { /* permission to list editors is not guaranteed */ }
    out.push({ id: f.getId(), name: f.getName(),
      createdAt: f.getDateCreated().toISOString(),
      editors: editors,
      exposure: exposure_(f) });
  }
  return { ok: true, sheets: out, truncated: files.hasNext() };
}

/**
 * Who can reach this file WITHOUT being named on it.
 *
 * A vendor sheet holds one supplier's confidential rates. It is meant to
 * be private, with each vendor added by email. Link sharing is a
 * different thing entirely: it makes the file readable — or, worse,
 * editable — by anyone who ever receives the URL, including every other
 * supplier we send a link to.
 *
 * It is easy to turn on by accident while chasing an unrelated failure,
 * and nothing on the sheet says it happened. So the Gateway reports it
 * on every listing, and the admin shows it in red.
 *
 * Read-only. Changing a file's sharing is `makeSheetPrivate`, which a
 * human presses.
 */
function exposure_(file) {
  try {
    var access = String(file.getSharingAccess());
    if (access === "PRIVATE") return { public: false, access: access };
    return { public: true, access: access,
      permission: String(file.getSharingPermission()) };
  } catch (err) {
    // Not knowing is not the same as being safe, and must not read as
    // safe.
    return { public: null, access: "unknown",
      error: String(err && err.message ? err.message : err).slice(0, 120) };
  }
}

/**
 * Audit the sheets the VENDOR RECORDS point at — not a folder listing.
 *
 * ── WHY THE SCOPE CHANGED ──────────────────────────────────────────────
 *
 * The privacy audit walked MavensFLY Procurement/Vendors and reported
 * "10 sheets, every one private". True, and beside the point: the two
 * sheets that actually carry live suppliers — Qasim's and Zeeshan's —
 * are not in that folder. The audit was never looking at them. A check
 * scoped to a folder answers a question about the folder; the question
 * being asked is about the suppliers.
 *
 * Per sheet this reports whether the Gateway can reach it at all and
 * WHY (inside the folder, or pinned by id in ALLOWED_SHEETS), its
 * sharing, and its named editors. That last one matters on its own: a
 * sheet with no editor but the owner is a sheet the supplier cannot
 * open, and one live vendor was in exactly that state while the admin
 * showed him active, healthy and receiving WhatsApp.
 */
function auditVendorSheets_(p) {
  var ids = p.sheetIds || [];
  var folderId = "";
  try { folderId = vendorsFolder_().getId(); } catch (err) { /* reported below */ }
  var allow = (props_().getProperty("ALLOWED_SHEETS") || "")
    .split(",").map(function (x) { return x.trim(); }).filter(String);

  var out = [];
  for (var i = 0; i < ids.length && i < 100; i++) {
    var id = String(ids[i] || "").trim();
    if (!id) continue;
    var row = { id: id, reachable: false, inFolder: false,
      allowListed: allow.indexOf(id) !== -1 };
    var file;
    try {
      file = DriveApp.getFileById(id);
    } catch (err) {
      row.error = "the Gateway account cannot open this sheet";
      out.push(row);
      continue;
    }
    row.name = file.getName();
    // The same parent walk assertAllowedSheet_ performs, so this reports
    // the guard's real answer rather than a second opinion.
    try {
      var frontier = [file];
      var seen = {};
      while (frontier.length && !row.inFolder) {
        var parents = frontier.pop().getParents();
        while (parents.hasNext()) {
          var par = parents.next();
          if (par.getId() === folderId) { row.inFolder = true; break; }
          if (!seen[par.getId()]) {
            seen[par.getId()] = true;
            frontier.push(par);
          }
        }
      }
    } catch (err) { /* an unreadable parent chain is simply not in it */ }
    row.reachable = row.inFolder || row.allowListed;
    row.exposure = exposure_(file);
    var editors = [];
    try {
      file.getEditors().forEach(function (e) { editors.push(e.getEmail()); });
    } catch (err) { row.editorsUnknown = true; }
    row.editors = editors;
    // The owner is not an editor for this purpose: a sheet only the
    // owner can open is a sheet the supplier cannot quote in.
    row.hasVendorEditor = editors.length > 0;
    out.push(row);
  }
  return { ok: true, sheets: out, folderId: folderId,
    allowListed: allow.length };
}

/**
 * Put a vendor sheet back to private, keeping every named editor.
 *
 * `setSharing(PRIVATE, NONE)` closes the link only: the vendors added by
 * email keep exactly the access they had, so this cannot lock a supplier
 * out of work in progress. It is the one-press undo for a sheet that was
 * opened up to "anyone with the link".
 */
function makeSheetPrivate_(p) {
  assertAllowedSheet_(p.sheetId);
  var file = DriveApp.getFileById(p.sheetId);
  var before = exposure_(file);
  if (before.public === false) {
    return { ok: true, changed: false, exposure: before };
  }
  file.setSharing(DriveApp.Access.PRIVATE, DriveApp.Permission.NONE);
  var editors = [];
  try {
    file.getEditors().forEach(function (e) { editors.push(e.getEmail()); });
  } catch (err) { /* listing editors is not guaranteed */ }
  return { ok: true, changed: true, before: before,
    exposure: exposure_(file), editors: editors };
}

/**
 * Pin the SPREADSHEET's own locale and time zone.
 *
 * ── THE "SWEDISH" BUG, FINALLY NAMED ───────────────────────────────────
 *
 * Dates were landing in supplier sheets as "17 aug. 2026, 01:29 PKT" and
 * "12 sep. 2026" — lowercase month, trailing full stop. That is Dutch /
 * Swedish / Norwegian rendering, and the earlier investigation cleared
 * the code because every date IS written with an explicit locale and an
 * explicit Karachi time zone. That investigation was right about the
 * code and wrong about the cause.
 *
 * A date column is written as a real Date VALUE with the number format
 * `dd mmm yyyy", "hh:mm" PKT"`. `mmm` is not a literal — Google Sheets
 * renders the month name using THE SPREADSHEET'S locale, which is a
 * property of the file, not of the account, not of the script, and not
 * of anything the earlier check looked at. A sheet created under a
 * non-English locale renders every one of our dates in that language
 * however carefully the value was computed.
 *
 * The same property explains "Kolumnerna är utanför marginalerna": Apps
 * Script localises SpreadsheetApp's own error messages by the
 * spreadsheet's locale. One setting, both symptoms.
 *
 * So it is pinned, on every path that opens a vendor sheet, and it is
 * cheap to re-assert. en_GB gives "17 Aug 2026" — day-first, which is
 * how Pakistan writes and reads a date.
 */
var SHEET_LOCALE = "en_GB";
var SHEET_TIMEZONE = "Asia/Karachi";

function pinSheetLocale_(ss) {
  try {
    if (ss.getSpreadsheetLocale() !== SHEET_LOCALE) {
      ss.setSpreadsheetLocale(SHEET_LOCALE);
    }
  } catch (err) { /* an older sheet that refuses is not worth failing for */ }
  try {
    if (ss.getSpreadsheetTimeZone() !== SHEET_TIMEZONE) {
      ss.setSpreadsheetTimeZone(SHEET_TIMEZONE);
    }
  } catch (err) { /* same */ }
}

/** Re-run tab setup when the vendor's services change. Never deletes data. */
function syncVendorTabs_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var services = p.services || [];
  pinSheetLocale_(ss);
  ensureStartHere_(ss);
  // Per-tab outcomes, and one tab's failure never stops the next.
  //
  // This used to be a bare forEach: the first tab that threw took the
  // whole sync down, so every tab after it silently kept its old layout
  // while the admin was told only that "syncVendorTabs failed" — in a
  // snackbar that rendered behind the dialog. That is how a Group
  // Tickets tab kept a vendor-facing column stranded behind the hidden
  // system block through repeated Sync tabs presses.
  // ── PER TAB: commit, report, move on ───────────────────────────────
  //
  // A failure on tab five must leave tabs one to four correctly migrated
  // and tabs five to eight untouched. Each tab is its own transaction
  // (see migrateTab_), so "the whole sheet in limbo" is not a state this
  // can reach.
  //
  // `apply:false` runs exactly the same code and writes nothing — one
  // path, so the dry run cannot describe a migration different from the
  // one that would run. The safe button and the destructive button
  // disagreeing about what will happen is worse than having no safe
  // button.
  var apply = p.apply !== false;
  var tabResults = [];
  services.forEach(function (tabName) {
    var n = String(tabName);
    try {
      if (!apply) {
        var sh = ss.getSheetByName(n);
        tabResults.push(sh
          ? migrateTab_(ss, sh, headersForTab_(n), true)
          : { tab: n, ok: true, missing: true,
            ops: [{ op: "create", name: n }] });
        return;
      }
      // Report what the migration actually DID, not merely that the
      // call returned. "Synced 8 tabs" was true of a run that changed
      // nothing and of a run that rewrote every one of them, and the
      // owner's way of checking a migration is to run it twice and see
      // the second run say there was nothing left to do.
      var done = ensureTab_(ss, n, p.force === true);
      var m = (done && done.__migration) || {};
      tabResults.push({ tab: n, ok: true, unchanged: !!m.unchanged,
        ops: m.ops || [], rows: m.rows || 0 });
    } catch (err) {
      tabResults.push({ tab: n, ok: false,
        backup: (err && err.backup) || "",
        error: String(err && err.message ? err.message : err).slice(0, 300) });
    }
  });
  if (!apply) {
    return { ok: true, dryRun: true, tabs: tabResults,
      layout: verifyLayout_(ss) };
  }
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
  // What actually happened, per tab, plus the layout as it now stands.
  // "Tabs synced" told the admin a call returned; it never told them
  // whether a tab was repaired, skipped or broken.
  var failed = [];
  for (var i = 0; i < tabResults.length; i++) {
    if (!tabResults[i].ok) failed.push(tabResults[i].tab);
  }
  return { ok: failed.length === 0, tabs: tabResults, failedTabs: failed,
    layout: verifyLayout_(ss) };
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

/**
 * Reads a CAMPAIGN LEADS sheet (Meta ads → Google Sheet → Leads & CRM).
 *
 * Deliberately NOT behind assertAllowedSheet_: campaign sheets are
 * created by Meta's integration in the owner's Drive, nowhere near the
 * Vendors folder — the folder guard exists to stop WRITES to sheets the
 * Gateway does not manage, and this action writes nothing. It is the
 * replacement for the browser's legacy CSV fetch, which required the
 * sheet to be link-shared: a lead sheet is a list of customer names and
 * phone numbers, and publishing it to silence a sync error is exactly
 * the mistake the CSV path's error message warns about. The Gateway
 * runs as the deploying owner, so a private sheet stays private.
 *
 * READ-ONLY BY CONTRACT: no setValues, no locale pin, no formatting —
 * Meta manages this file and a mutation from our side could break its
 * export. Anything this function wrote would also be a lie in the
 * sheet's edit history.
 */
function readLeadsSheet_(p) {
  var ss = SpreadsheetApp.openById(String(p.sheetId));
  var sheet = null;
  if (p.tab) {
    sheet = ss.getSheetByName(String(p.tab));
    // A named tab that is missing is a configuration error the operator
    // must see — silently reading the first tab would import the wrong
    // campaign's leads under this connection's department and name.
    if (!sheet) throw new Error("tab not found: " + p.tab);
  }
  if (!sheet && p.gid !== undefined && p.gid !== null && p.gid !== "") {
    var all = ss.getSheets();
    for (var i = 0; i < all.length; i++) {
      if (String(all[i].getSheetId()) === String(p.gid)) { sheet = all[i]; break; }
    }
  }
  if (!sheet) sheet = ss.getSheets()[0];
  var lastRow = sheet.getLastRow();
  var lastCol = sheet.getLastColumn();
  if (lastRow < 1 || lastCol < 1) {
    return { ok: true, tab: sheet.getName(), rows: [], truncated: false };
  }
  // Bounded read: a runaway sheet must not produce a payload Apps
  // Script cannot serialise. 5000 rows × 80 columns is far beyond any
  // real campaign export; the flag tells the importer the tail exists.
  var maxRows = Math.min(lastRow,
    Number(p.maxRows) > 0 ? Number(p.maxRows) : 5000);
  var maxCols = Math.min(lastCol, 80);
  var rows = sheet.getRange(1, 1, maxRows, maxCols).getDisplayValues();
  return {
    ok: true,
    tab: sheet.getName(),
    rows: rows,
    truncated: lastRow > maxRows || lastCol > maxCols,
  };
}

// ── "Mavens Fly — Central Leads": the INTERNAL master register ─────────
//
// One spreadsheet, one row per master Request Number, every service and
// every source. Unlike vendor sheets it CARRIES the customer — which is
// exactly why appendCentralLead_ refuses any sheetId other than the one
// registered in CENTRAL_SHEET_ID: a mis-pasted vendor sheet id must
// never receive the customer book. Never share this sheet with any
// supplier. The column list mirrors CENTRAL_COLUMNS in
// functions/central-leads.js — tool/rules/centrallead.test.mjs pins the
// two against each other.
var CENTRAL_COLUMNS = [
  "Request Number", "Date & Time", "Customer Name", "Phone", "Email",
  "Customer City", "Service", "Service Detail", "Source", "Campaign",
  "Origin", "Destination", "Country", "Travel Date", "Return Date",
  "Check-in", "Check-out", "Adults", "Children", "Infants",
  "Requirements", "Notes", "Documents", "Status", "Assigned Department",
  "Assigned To", "Quotation Status", "Booking Status", "Payment Status",
  "Last Updated", "Internal Remarks",
];

// What updateCentralLeads_ may rewrite. Internal Remarks above all is
// the team's column: machine writes stop at append.
var CENTRAL_STATUS_COLUMNS = ["Status", "Assigned Department",
  "Assigned To", "Quotation Status", "Booking Status", "Payment Status",
  "Last Updated"];

/**
 * Keep columns as TEXT. setValues interprets a string the way a typist's
 * entry is interpreted: "03001234567" becomes the number 3001234567 and
 * "+923001234567" becomes 923001234567 — the leading zero and the plus
 * are gone, and a staff member reading the register cannot dial what is
 * left. Applied to every row the grid has, so a row added by hand keeps
 * it too. Cells already stored as numbers keep the shortened figure;
 * the request in the admin has the real one.
 */
function keepAsText_(sheet, headers, names) {
  var rows = sheet.getMaxRows() - 1;
  if (rows < 1) return;
  for (var i = 0; i < names.length; i++) {
    var col = headers.indexOf(names[i]) + 1;
    if (col > 0) sheet.getRange(2, col, rows, 1).setNumberFormat("@");
  }
}

/** The Leads tab, with headers, created/repaired as needed. */
function centralLeadsTab_(ss) {
  pinSheetLocale_(ss);
  var sheet = ss.getSheetByName("Leads");
  if (!sheet) sheet = ss.insertSheet("Leads", 0);
  // A fresh sheet is 26 columns; 31 headers into 26 columns is the
  // out-of-bounds throw the v14 migration hit in Swedish. Grow first.
  if (sheet.getMaxColumns() < CENTRAL_COLUMNS.length) {
    sheet.insertColumnsAfter(sheet.getMaxColumns(),
      CENTRAL_COLUMNS.length - sheet.getMaxColumns());
  }
  if (sheet.getLastRow() === 0) {
    sheet.getRange(1, 1, 1, CENTRAL_COLUMNS.length)
      .setValues([CENTRAL_COLUMNS]).setFontWeight("bold");
    sheet.setFrozenRows(1);
  }
  var headers = sheet.getRange(1, 1, 1, sheet.getLastColumn())
    .getValues()[0].map(String);
  if (headers.indexOf("Request Number") === -1) {
    throw new Error("the Leads tab has no 'Request Number' column — " +
      "this is not a Central Leads sheet");
  }
  keepAsText_(sheet, headers, ["Phone"]);
  return { sheet: sheet, headers: headers };
}

/** Create (or adopt, idempotently) the Central Leads spreadsheet. */
function createCentralLeadsSheet_(p) {
  var existing = props_().getProperty("CENTRAL_SHEET_ID");
  if (existing) {
    try {
      var ssOld = SpreadsheetApp.openById(existing);
      centralLeadsTab_(ssOld);
      return { ok: true, sheetId: existing, adopted: true,
        url: "https://docs.google.com/spreadsheets/d/" + existing };
    } catch (err) { /* stale registration — fall through and recreate */ }
  }
  var ss = SpreadsheetApp.create("Mavens Fly — Central Leads");
  var file = DriveApp.getFileById(ss.getId());
  // Lives in "MavensFLY Procurement", BESIDE the Vendors folder — never
  // inside it: nothing in the vendor pipeline may ever treat this as a
  // vendor sheet.
  vendorsFolder_(); // ensures the Procurement folder exists
  var procIt =
    DriveApp.getRootFolder().getFoldersByName("MavensFLY Procurement");
  file.moveTo(procIt.hasNext() ? procIt.next()
    : DriveApp.getRootFolder());
  centralLeadsTab_(ss);
  var first = ss.getSheets()[0];
  if (first && first.getName() === "Sheet1") ss.deleteSheet(first);
  props_().setProperty("CENTRAL_SHEET_ID", ss.getId());
  return { ok: true, sheetId: ss.getId(), created: true,
    url: "https://docs.google.com/spreadsheets/d/" + ss.getId() };
}

/** Register an EXISTING spreadsheet as the central register. */
function setCentralLeadsSheet_(p) {
  var ss = SpreadsheetApp.openById(String(p.sheetId));
  centralLeadsTab_(ss);
  props_().setProperty("CENTRAL_SHEET_ID", ss.getId());
  return { ok: true, sheetId: ss.getId(),
    url: "https://docs.google.com/spreadsheets/d/" + ss.getId() };
}

function assertCentralSheet_(sheetId) {
  var registered = props_().getProperty("CENTRAL_SHEET_ID") || "";
  if (!registered || String(sheetId) !== registered) {
    throw new Error("not the registered Central Leads sheet — run " +
      "createCentralLeadsSheet or setCentralLeadsSheet first");
  }
}

function centralRowIndex_(tab, number) {
  var col = tab.headers.indexOf("Request Number") + 1;
  var last = tab.sheet.getLastRow();
  if (last < 2) return -1;
  var values = tab.sheet.getRange(2, col, last - 1, 1).getValues();
  for (var i = 0; i < values.length; i++) {
    if (String(values[i][0]) === String(number)) return i + 2;
  }
  return -1;
}

/** One row per master Request Number, idempotent — §11 of the brief. */
function appendCentralLead_(p) {
  assertCentralSheet_(p.sheetId);
  var row = p.row || {};
  var number = String(row["Request Number"] || "");
  if (!number) throw new Error("row has no Request Number");
  var tab = centralLeadsTab_(SpreadsheetApp.openById(String(p.sheetId)));
  if (centralRowIndex_(tab, number) !== -1) {
    return { ok: true, duplicate: true };
  }
  // Laid onto the sheet's OWN headers by name, so a column added later
  // cannot silently shift every value one cell left.
  var line = tab.headers.map(function (h) {
    var v = row[h];
    return v === undefined || v === null ? "" : String(v);
  });
  tab.sheet.getRange(tab.sheet.getLastRow() + 1, 1, 1, line.length)
    .setValues([line]);
  return { ok: true, appended: true };
}

/** Refresh status columns for existing rows. Only the columns in
 *  CENTRAL_STATUS_COLUMNS — Internal Remarks and the request facts are
 *  never machine-rewritten. */
function updateCentralLeads_(p) {
  assertCentralSheet_(p.sheetId);
  var updates = p.updates || [];
  var tab = centralLeadsTab_(SpreadsheetApp.openById(String(p.sheetId)));
  var updated = 0, missing = 0;
  for (var i = 0; i < updates.length; i++) {
    var u = updates[i] || {};
    var rowIdx = centralRowIndex_(tab, u.number);
    if (rowIdx === -1) { missing++; continue; }
    var values = u.values || {};
    for (var c = 0; c < CENTRAL_STATUS_COLUMNS.length; c++) {
      var colName = CENTRAL_STATUS_COLUMNS[c];
      if (!(colName in values)) continue;
      var colIdx = tab.headers.indexOf(colName) + 1;
      if (colIdx < 1) continue;
      tab.sheet.getRange(rowIdx, colIdx)
        .setValue(String(values[colName] === null ? "" : values[colName]));
    }
    updated++;
  }
  return { ok: true, updated: updated, missing: missing };
}

// ── THE CONFIRMED BOOKING REGISTER ─────────────────────────────────────
//
// "MavensFLY Confirmed Booking Data". One row per booking, for the
// booking's whole life — the write is an UPSERT keyed on Booking ID and
// there is no append action, so no retry, no double-save and no
// re-sync can ever produce a second row for one booking.
//
// It carries the customer, so it is registered separately (like the
// Central Leads sheet) and upserts are refused for any other sheetId.
// It must never be shared with a supplier.
//
// The column lists mirror BOOKING_COLUMNS / SERVICE_COLUMNS in
// functions/booking-mirror.js — renamed here because this file ALREADY
// has a BOOKING_COLUMNS, and it is the vendor tab's booking block.
// Shadowing it appended all 37 register columns to every supplier's
// sheet on the next migration; the fake Apps Script caught it, and the
// names are now distinct so it cannot happen again. tool/rules/bookingmirror.test.mjs pins
// the two against each other, byte for byte.
var BOOKING_SHEET_COLUMNS = [
  "Booking ID", "Booked On", "Status", "Customer Name", "Phone", "Email",
  "Department", "Assigned To", "Services", "Travellers",
  "Travel Start", "Travel End", "Days To Travel",
  "Travel Month", "Booked Month",
  "Request Number", "Quotation Number", "Invoice Number",
  "Selling (PKR)", "Cost (PKR)", "Margin (PKR)", "Margin %",
  "Travel Ready", "Open Tasks", "Overdue Tasks", "Awaiting Supplier",
  "Next Deadline", "Vouchers Issued",
  "Cancelled On", "Cancelled By", "Cancellation Reason",
  "Supplier Penalty (PKR)", "Refund Due (PKR)", "Refund Paid",
  "Notes", "Last Updated", "Internal Remarks"];

var BOOKING_SERVICE_COLUMNS = [
  "Row Key", "Booking ID", "Service", "Service Status", "Customer Name",
  "Supplier", "Supplier Reference", "Starts", "Ends", "Nights/Days",
  "Travellers", "Cost (PKR)", "Selling (PKR)", "Next Deadline",
  "Details", "Booking Status", "Last Updated"];

// The team's column. Written once when the row is created (empty) and
// never touched again — the same contract Internal Remarks has on the
// Central Leads register.
var BOOKING_TEAM_COLUMNS = ["Internal Remarks"];

// The service tabs the brief asks for are FILTER views over Services,
// not copies. A copy is a second source of truth that drifts; a view
// cannot disagree with what it filters.
//
// ── THIS LIST IS A FALLBACK, NOT THE REGISTRY ──────────────────────────
//
// The caller sends `serviceViews`, derived from the one service
// registry in functions/booking-mirror.js, and that is what gets built.
// This copy is used only when an older caller sends nothing.
//
// It exists because of what happened on 23 August 2026: `tour` had been
// a service in the CRM for weeks, its rows were landing on the Services
// tab, and the live register had no `Tours` tab — this list had been
// written once and never edited again, and no test could see the
// difference because both halves agreed with themselves. A list that
// arrives with the request cannot go stale between deployments, which
// matters here more than most places: this file is pasted into the
// Apps Script editor by hand.
//
// tool/rules/bookingmirror.test.mjs pins it against the registry so the
// fallback cannot quietly diverge from what the server sends.
var BOOKING_SERVICE_VIEWS = [
  ["Air Tickets", "Air ticket"],
  ["Hotels", "Hotel"],
  ["Visas", "Visa"],
  ["Umrah", "Umrah package"],
  ["Tours", "Tour"],
  ["Transport", "Transport"],
  ["Other Services", "Other service"]];

/**
 * The tab list to build: what the caller sent, or the fallback.
 *
 * Anything malformed is dropped rather than guessed at — a tab named
 * "undefined" filtering nothing is worse than a tab that is missing,
 * because it looks like it works.
 */
function bookingViewsFrom_(sent) {
  if (!sent || !sent.length) return BOOKING_SERVICE_VIEWS;
  var out = [];
  var seen = {};
  for (var i = 0; i < sent.length; i++) {
    var pair = sent[i];
    if (!pair || pair.length < 2) continue;
    var name = String(pair[0] || "").trim();
    var label = String(pair[1] || "").trim();
    if (!name || !label || seen[name]) continue;
    seen[name] = true;
    out.push([name, label]);
  }
  return out.length ? out : BOOKING_SERVICE_VIEWS;
}

/** A tab with the given headers, created or repaired. */
function bookingTab_(ss, name, columns, index) {
  var sheet = ss.getSheetByName(name);
  if (!sheet) sheet = ss.insertSheet(name, index);
  if (sheet.getMaxColumns() < columns.length) {
    sheet.insertColumnsAfter(sheet.getMaxColumns(),
      columns.length - sheet.getMaxColumns());
  }
  if (sheet.getLastRow() === 0) {
    sheet.getRange(1, 1, 1, columns.length)
      .setValues([columns]).setFontWeight("bold");
    sheet.setFrozenRows(1);
  }
  var headers = sheet.getRange(1, 1, 1, sheet.getLastColumn())
    .getValues()[0].map(String);
  // Append any column this build knows and the sheet does not, rather
  // than rewriting the header row: an owner who reordered or renamed
  // columns keeps their layout, and a value is laid on by NAME so a
  // new column can never shift an existing one.
  var added = [];
  for (var i = 0; i < columns.length; i++) {
    if (headers.indexOf(columns[i]) === -1) added.push(columns[i]);
  }
  if (added.length) {
    if (sheet.getMaxColumns() < headers.length + added.length) {
      sheet.insertColumnsAfter(sheet.getMaxColumns(),
        headers.length + added.length - sheet.getMaxColumns());
    }
    sheet.getRange(1, headers.length + 1, 1, added.length)
      .setValues([added]).setFontWeight("bold");
    headers = headers.concat(added);
  }
  keepAsText_(sheet, headers, ["Phone"]);
  return { sheet: sheet, headers: headers };
}

function bookingsTab_(ss) {
  pinSheetLocale_(ss);
  var tab = bookingTab_(ss, "Bookings", BOOKING_SHEET_COLUMNS, 0);
  if (tab.headers.indexOf("Booking ID") === -1) {
    throw new Error("the Bookings tab has no 'Booking ID' column — " +
      "this is not a Confirmed Booking Data sheet");
  }
  return tab;
}

function servicesTab_(ss) {
  return bookingTab_(ss, "Services", BOOKING_SERVICE_COLUMNS, 1);
}

/** Colour by status, so the register reads at a glance. */
function paintBookingStatus_(tab) {
  var col = tab.headers.indexOf("Status") + 1;
  if (col < 1) return;
  // The whole column BELOW the header, and not one row further: Apps
  // Script refuses a range outside the grid, and "1000 rows" on a
  // 1000-row sheet is exactly one row too many.
  var rows = Math.max(1, tab.sheet.getMaxRows() - 1);
  var range = tab.sheet.getRange(2, col, rows, 1);
  var rules = [];
  var palette = [
    ["Cancelled", "#FCE8E6", "#A50E0E"],
    ["On hold", "#F1F3F4", "#5F6368"],
    ["Completed", "#E6F4EA", "#137333"],
    ["Ready for travel", "#E6F4EA", "#137333"],
    ["Travelling", "#E8F0FE", "#1A56A0"],
    ["Travel completed", "#E8F0FE", "#1A56A0"],
    ["Processing", "#FEF7E0", "#8A6116"],
    ["Confirmed", "#FEF7E0", "#8A6116"]];
  for (var i = 0; i < palette.length; i++) {
    rules.push(SpreadsheetApp.newConditionalFormatRule()
      .whenTextEqualTo(palette[i][0])
      .setBackground(palette[i][1])
      .setFontColor(palette[i][2])
      .setRanges([range]).build());
  }
  // Overdue work, wherever the status says: the number that should
  // reach somebody before the status does.
  var overdue = tab.headers.indexOf("Overdue Tasks") + 1;
  if (overdue > 0) {
    rules.push(SpreadsheetApp.newConditionalFormatRule()
      .whenNumberGreaterThan(0)
      .setBackground("#FCE8E6").setFontColor("#A50E0E").setBold(true)
      .setRanges([tab.sheet.getRange(2, overdue, rows, 1)]).build());
  }
  tab.sheet.setConditionalFormatRules(rules);
}

/**
 * The dashboard, built out of FORMULAS rather than pushed numbers.
 *
 * A pushed number is stale the moment anything changes and needs its own
 * sync path to fix; a formula over the Bookings tab is correct the
 * instant a row lands, with nothing to keep in step.
 */
function bookingDashboardTab_(ss) {
  var name = "Dashboard";
  var sheet = ss.getSheetByName(name);
  if (!sheet) sheet = ss.insertSheet(name, 0);
  sheet.clear();
  var rows = [
    ["MAVENSFLY — CONFIRMED BOOKINGS", ""],
    ["Updated by the CRM. Do not type in this tab.", ""],
    ["", ""],
    ["Total bookings", '=COUNTA(Bookings!A2:A)'],
    ["Live (not cancelled or completed)",
      '=COUNTIFS(Bookings!C2:C,"<>Cancelled",Bookings!C2:C,"<>Completed",' +
      'Bookings!A2:A,"<>")'],
    ["Cancelled", '=COUNTIF(Bookings!C2:C,"Cancelled")'],
    ["Completed", '=COUNTIF(Bookings!C2:C,"Completed")'],
    ["", ""],
    ["Travelling in the next 30 days",
      '=COUNTIFS(Bookings!M2:M,">=0",Bookings!M2:M,"<=30")'],
    ["Departing in the next 7 days",
      '=COUNTIFS(Bookings!M2:M,">=0",Bookings!M2:M,"<=7")'],
    ["With overdue work", '=COUNTIF(Bookings!Y2:Y,">0")'],
    ["Awaiting a supplier", '=COUNTIF(Bookings!Z2:Z,">0")'],
    ["Not travel ready", '=COUNTIF(Bookings!W2:W,"No")'],
    ["", ""],
    ["Selling total (PKR)", '=SUM(Bookings!S2:S)'],
    ["Cost total (PKR)", '=SUM(Bookings!T2:T)'],
    ["Margin total (PKR)", '=SUM(Bookings!U2:U)'],
    ["Refunds outstanding",
      '=COUNTIF(Bookings!AH2:AH,"OUTSTANDING")'],
    ["", ""],
    ["BY MONTH OF TRAVEL", ""]];
  sheet.getRange(1, 1, rows.length, 2).setValues(rows);
  sheet.getRange(1, 1).setFontSize(14).setFontWeight("bold");
  sheet.getRange(4, 1, rows.length - 3, 1).setFontWeight("bold");
  // A live pivot of travel months, so "how many in December" needs no
  // report and no sync.
  sheet.getRange(rows.length + 1, 1).setFormula(
    '=IFERROR(QUERY(Bookings!N2:N,' +
    '"select N, count(N) where N is not null group by N order by N ' +
    'label count(N) \'Bookings\'",0),"")');
  sheet.setColumnWidth(1, 300);
  sheet.setColumnWidth(2, 140);
  return sheet;
}

/**
 * Per-service tabs, as live views. Self-healing.
 *
 * Every call brings the sheet up to the list it was given: a tab that
 * is missing is added, a tab whose header or filter has drifted is
 * rewritten, and a tab that is already right is left completely alone —
 * including the column widths and freezes somebody set by hand.
 *
 * A tab is never renamed and never deleted, not even one for a service
 * that no longer exists. It costs nothing to leave, and its formula
 * simply returns no rows.
 *
 * Returns the names of the tabs it had to create, so the caller can say
 * what changed instead of "done".
 */
function bookingServiceViews_(ss, sent) {
  var views = bookingViewsFrom_(sent);
  var added = [];
  for (var i = 0; i < views.length; i++) {
    var name = views[i][0];
    var label = views[i][1];
    var formula =
      '=IFERROR(FILTER(Services!A2:Q,Services!C2:C="' + label + '"),"")';
    var sheet = ss.getSheetByName(name);
    if (!sheet) {
      sheet = ss.insertSheet(name);
      added.push(name);
    } else if (bookingViewIsCurrent_(sheet, formula)) {
      continue;
    }
    sheet.clear();
    sheet.getRange(1, 1, 1, BOOKING_SERVICE_COLUMNS.length)
      .setValues([BOOKING_SERVICE_COLUMNS]).setFontWeight("bold");
    sheet.setFrozenRows(1);
    sheet.getRange(2, 1).setFormula(formula);
  }
  return added;
}

/** True when this tab already IS the view we would write. */
function bookingViewIsCurrent_(sheet, formula) {
  if (sheet.getLastColumn() < BOOKING_SERVICE_COLUMNS.length) return false;
  var headers = sheet
    .getRange(1, 1, 1, BOOKING_SERVICE_COLUMNS.length).getValues()[0];
  for (var i = 0; i < BOOKING_SERVICE_COLUMNS.length; i++) {
    if (String(headers[i]) !== BOOKING_SERVICE_COLUMNS[i]) return false;
  }
  return String(sheet.getRange(2, 1).getFormulas()[0][0]) === formula;
}

/**
 * Warn on the machine-written columns.
 *
 * WARNING_ONLY, not a lock: this sheet is a MIRROR, so an edit here is
 * overwritten the next time the booking changes. The warning says that
 * out loud, which is the honest thing — a hard lock would suggest the
 * data is protected when what is really true is that the edit is
 * pointless.
 */
function protectBookingSheet_(tab) {
  var existing = tab.sheet.getProtections(
    SpreadsheetApp.ProtectionType.RANGE);
  for (var i = 0; i < existing.length; i++) {
    if (existing[i].getDescription() === "MavensFLY CRM mirror") {
      existing[i].remove();
    }
  }
  var remarks = tab.headers.indexOf("Internal Remarks") + 1;
  var lastCol = tab.headers.length;
  var ranges = [];
  if (remarks === 1) {
    ranges.push(tab.sheet.getRange(1, 2, tab.sheet.getMaxRows(),
      lastCol - 1));
  } else if (remarks > 1) {
    ranges.push(tab.sheet.getRange(1, 1, tab.sheet.getMaxRows(),
      remarks - 1));
    if (remarks < lastCol) {
      ranges.push(tab.sheet.getRange(1, remarks + 1,
        tab.sheet.getMaxRows(), lastCol - remarks));
    }
  } else {
    ranges.push(tab.sheet.getRange(1, 1, tab.sheet.getMaxRows(), lastCol));
  }
  for (var r = 0; r < ranges.length; r++) {
    ranges[r].protect()
      .setDescription("MavensFLY CRM mirror")
      .setWarningOnly(true);
  }
}

/**
 * Create (or adopt, idempotently) the booking register.
 *
 * ADOPTING REPAIRS. It used to touch only the two data tabs and return
 * — which meant that once a register existed, pressing "Create booking
 * sheet" could never add anything to it, and the only way a new service
 * tab could appear was to make a brand new spreadsheet. That is why the
 * live register sat without a `Tours` tab: the button that looked like
 * it would fix it was, by construction, the one button that could not.
 * Now the adopt path runs exactly what the refresh path runs.
 */
function createBookingSheet_(p) {
  var existing = props_().getProperty("BOOKING_SHEET_ID");
  if (existing) {
    try {
      var ssOld = SpreadsheetApp.openById(existing);
      var tabOld = bookingsTab_(ssOld);
      servicesTab_(ssOld);
      bookingDashboardTab_(ssOld);
      var addedOld = bookingServiceViews_(ssOld, (p || {}).serviceViews);
      paintBookingStatus_(tabOld);
      protectBookingSheet_(tabOld);
      return { ok: true, sheetId: existing, adopted: true,
        tabsAdded: addedOld,
        url: "https://docs.google.com/spreadsheets/d/" + existing };
    } catch (err) { /* stale registration — fall through and recreate */ }
  }
  var ss = SpreadsheetApp.create("MavensFLY Confirmed Booking Data");
  var file = DriveApp.getFileById(ss.getId());
  // Beside the Vendors folder, never inside it: this sheet carries the
  // customer and nothing in the vendor pipeline may treat it as a
  // vendor sheet.
  vendorsFolder_();
  var procIt =
    DriveApp.getRootFolder().getFoldersByName("MavensFLY Procurement");
  file.moveTo(procIt.hasNext() ? procIt.next() : DriveApp.getRootFolder());
  var tab = bookingsTab_(ss);
  servicesTab_(ss);
  bookingDashboardTab_(ss);
  var added = bookingServiceViews_(ss, (p || {}).serviceViews);
  paintBookingStatus_(tab);
  protectBookingSheet_(tab);
  var first = ss.getSheetByName("Sheet1");
  if (first) ss.deleteSheet(first);
  props_().setProperty("BOOKING_SHEET_ID", ss.getId());
  return { ok: true, sheetId: ss.getId(), created: true, tabsAdded: added,
    url: "https://docs.google.com/spreadsheets/d/" + ss.getId() };
}

/** Register an EXISTING spreadsheet as the booking register. */
function setBookingSheet_(p) {
  var ss = SpreadsheetApp.openById(String(p.sheetId));
  var tab = bookingsTab_(ss);
  servicesTab_(ss);
  bookingDashboardTab_(ss);
  var added = bookingServiceViews_(ss, p.serviceViews);
  paintBookingStatus_(tab);
  protectBookingSheet_(tab);
  props_().setProperty("BOOKING_SHEET_ID", ss.getId());
  return { ok: true, sheetId: ss.getId(), tabsAdded: added,
    url: "https://docs.google.com/spreadsheets/d/" + ss.getId() };
}

function assertBookingSheet_(sheetId) {
  var registered = props_().getProperty("BOOKING_SHEET_ID") || "";
  if (!registered || String(sheetId) !== registered) {
    throw new Error("not the registered Confirmed Booking Data sheet — " +
      "run createBookingSheet or setBookingSheet first");
  }
}

/** Row index of `key` in `column`, or -1. Read in one call. */
function bookingRowIndex_(tab, column, key) {
  var col = tab.headers.indexOf(column) + 1;
  if (col < 1) return -1;
  var last = tab.sheet.getLastRow();
  if (last < 2) return -1;
  var values = tab.sheet.getRange(2, col, last - 1, 1).getValues();
  for (var i = 0; i < values.length; i++) {
    if (String(values[i][0]) === String(key)) return i + 2;
  }
  return -1;
}

/** Lay a {column: value} map onto a row, by NAME, preserving the
 *  team's columns and anything this build does not know about. */
function writeBookingRow_(tab, rowIdx, row, keepTeamColumns) {
  var line = tab.sheet.getRange(rowIdx, 1, 1, tab.headers.length)
    .getValues()[0];
  for (var i = 0; i < tab.headers.length; i++) {
    var h = tab.headers[i];
    if (keepTeamColumns && BOOKING_TEAM_COLUMNS.indexOf(h) !== -1) continue;
    if (!(h in row)) continue;
    var v = row[h];
    line[i] = v === undefined || v === null ? "" : String(v);
  }
  tab.sheet.getRange(rowIdx, 1, 1, line.length).setValues([line]);
}

/**
 * ONE booking, written or rewritten. The only way a booking reaches
 * this sheet.
 *
 * There is deliberately no `appendBooking`: an append action is how a
 * retry becomes a duplicate row, and the brief's first rule is that
 * duplicates must be impossible rather than merely unlikely.
 */
function upsertBooking_(p) {
  assertBookingSheet_(p.sheetId);
  var row = p.row || {};
  var number = String(row["Booking ID"] || "");
  if (!number) throw new Error("row has no Booking ID");
  var ss = SpreadsheetApp.openById(String(p.sheetId));
  var tab = bookingsTab_(ss);
  var idx = bookingRowIndex_(tab, "Booking ID", number);
  var created = false;
  if (idx === -1) {
    idx = tab.sheet.getLastRow() + 1;
    if (idx < 2) idx = 2;
    created = true;
  }
  writeBookingRow_(tab, idx, row, true);

  // The service legs, upserted on their own key. A component removed
  // from the booking is marked, never deleted — a row that vanishes
  // takes its history with it, and nothing in this system deletes.
  var services = p.services || [];
  var stab = servicesTab_(ss);
  var seen = {};
  for (var i = 0; i < services.length; i++) {
    var srow = services[i] || {};
    var key = String(srow["Row Key"] || "");
    if (!key) continue;
    seen[key] = true;
    var sidx = bookingRowIndex_(stab, "Row Key", key);
    if (sidx === -1) {
      sidx = stab.sheet.getLastRow() + 1;
      if (sidx < 2) sidx = 2;
    }
    writeBookingRow_(stab, sidx, srow, false);
  }
  var removed = 0;
  var keyCol = stab.headers.indexOf("Row Key") + 1;
  var bookingCol = stab.headers.indexOf("Booking ID") + 1;
  var statusCol = stab.headers.indexOf("Service Status") + 1;
  var slast = stab.sheet.getLastRow();
  if (keyCol > 0 && bookingCol > 0 && statusCol > 0 && slast > 1) {
    var grid = stab.sheet.getRange(2, 1, slast - 1, stab.headers.length)
      .getValues();
    for (var g = 0; g < grid.length; g++) {
      if (String(grid[g][bookingCol - 1]) !== number) continue;
      var k = String(grid[g][keyCol - 1]);
      if (seen[k]) continue;
      if (String(grid[g][statusCol - 1]) === "removed") continue;
      stab.sheet.getRange(g + 2, statusCol).setValue("removed");
      removed++;
    }
  }
  return { ok: true, created: created, updated: !created,
    services: services.length, removed: removed };
}

/** Repaint the dashboard, the views, the colours and the warnings.
 *  Safe to run at any time; changes no booking data. */
function refreshBookingSheet_(p) {
  assertBookingSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(String(p.sheetId));
  var tab = bookingsTab_(ss);
  servicesTab_(ss);
  bookingDashboardTab_(ss);
  var added = bookingServiceViews_(ss, p.serviceViews);
  paintBookingStatus_(tab);
  protectBookingSheet_(tab);
  return { ok: true, rows: Math.max(0, tab.sheet.getLastRow() - 1),
    tabsAdded: added };
}

/**
 * Actions that only READ a sheet. Everything else runs under the script
 * lock — see doPost. readRequest is deliberately NOT here: it exists to
 * ask "did that write land?", and the honest answer waits for the write.
 */
var READ_ONLY_ACTIONS = ["readQuotes", "readQuoteAttachments",
  "readBookings", "verifyLayout", "planMigration", "listVendorSheets",
  "auditVendorSheets", "readLeadsSheet", "sendEmail"];

/** How long a second writer waits for the first. Longer than a routine
 *  delivery, shorter than the caller's patience (request-fanout.js gives
 *  appendRequest 30 s), so a caller that gives up is answered "busy"
 *  and retries rather than left guessing. */
var LOCK_WAIT_MS = 28000;

function doPost(e) {
  var payload;
  try { payload = JSON.parse((e && e.postData && e.postData.contents) || "{}"); }
  catch (err) { return reply_({ error: "invalid JSON" }); }
  if (!tokenOk_(payload.token)) return reply_({ error: "unauthorized" });

  var action = String(payload.action || "");
  // ── ONE WRITER AT A TIME ───────────────────────────────────────────
  //
  // Two executions of this script can run at once, and nothing here
  // stopped them touching the same tab. The first delivery to a tab
  // after a format change migrates and repaints it (ensureTab_), which
  // takes longer than a caller waits; the caller's retry then started a
  // SECOND repaint on top of the first — deleteRows past a grid the
  // first had already trimmed, a Sheets exception, a "DELIVERY FAILED"
  // recorded for a row the first execution then wrote, and the
  // operator pressing Resend so every supplier was WhatsApped twice.
  // Two requests submitted in the same second also computed the same
  // "next empty row" and overwrote each other while both callers were
  // told ok. Apps Script's answer to this is the script lock: a second
  // writer waits for the first, and past LOCK_WAIT_MS is answered
  // "busy" with transient:true, which request-fanout.js retries like a
  // dropped connection. Reads do not take it; readRequest does, on
  // purpose (see READ_ONLY_ACTIONS).
  var lock = null;
  if (READ_ONLY_ACTIONS.indexOf(action) === -1) {
    lock = LockService.getScriptLock();
    if (!lock.tryLock(LOCK_WAIT_MS)) {
      return reply_({ error: "busy", transient: true,
        detail: "another Gateway write is still running — retry" });
    }
  }
  try {
    return dispatch_(action, payload);
  } catch (err) {
    if (String(err) === "forbidden_sheet" || String(err).indexOf("forbidden_sheet") !== -1) {
      return reply_({ error: "forbidden_sheet" });
    }
    return reply_({ error: String(err).slice(0, 300) });
  } finally {
    if (lock) lock.releaseLock();
  }
}

/** The action table. Every entry answers through reply_. */
function dispatch_(action, payload) {
  switch (action) {
    case "appendRequest": return reply_(appendRequest_(payload));
    case "readRequest": return reply_(readRequest_(payload));
    case "sendEmail": return reply_(sendEmail_(payload));
    case "readQuotes": return reply_(readQuotes_(payload));
    case "readQuoteAttachments":
      return reply_(readQuoteAttachments_(payload));
    case "markPulled": return reply_(markPulled_(payload));
    case "readBookings": return reply_(readBookings_(payload));
    case "markBookingPulled": return reply_(markBookingPulled_(payload));
    case "setRequestStatus": return reply_(setRequestStatus_(payload));
    case "createVendorSheet": return reply_(createVendorSheet_(payload));
    case "syncVendorTabs": return reply_(syncVendorTabs_(payload));
    case "verifyLayout": return reply_(verifyLayout_wrapped_(payload));
    case "planMigration": return reply_(planMigration_(payload));
    case "listVendorSheets": return reply_(listVendorSheets_());
    case "makeSheetPrivate": return reply_(makeSheetPrivate_(payload));
    case "auditVendorSheets": return reply_(auditVendorSheets_(payload));
    case "reshareVendorSheet": return reply_(reshareVendorSheet_(payload));
    case "revokeVendorAccess": return reply_(revokeVendorAccess_(payload));
    case "allowSheet": return reply_(allowSheet_(payload));
    case "rotateToken": return reply_(rotateToken_(payload));
    case "readLeadsSheet": return reply_(readLeadsSheet_(payload));
    case "createCentralLeadsSheet":
      return reply_(createCentralLeadsSheet_(payload));
    case "setCentralLeadsSheet":
      return reply_(setCentralLeadsSheet_(payload));
    case "appendCentralLead": return reply_(appendCentralLead_(payload));
    case "createBookingSheet":
      return reply_(createBookingSheet_(payload));
    case "setBookingSheet": return reply_(setBookingSheet_(payload));
    case "upsertBooking": return reply_(upsertBooking_(payload));
    case "refreshBookingSheet":
      return reply_(refreshBookingSheet_(payload));
    case "updateCentralLeads": return reply_(updateCentralLeads_(payload));
    default: return reply_({ error: "unknown action: " + action });
  }
}

/**
 * What a migration WOULD do, without doing it.
 *
 * A live supplier sheet holding real quoted fares is not a place to find
 * out that a plan was wrong. This returns, per tab, the header before,
 * the header after, the exact operations, and whether the grid needs
 * growing — reviewed by a human, then run for real.
 */
function planMigration_(p) {
  // ── WHY THIS IS A THIN WRAPPER, AND WHY THE CLIENT CALLS IT ────────
  //
  // The dry run is syncVendorTabs with apply:false. Same function, same
  // per-tab call, same header computation — a preview that runs
  // different code from the thing it previews is worth nothing, and a
  // supplier's live fares are not the place to discover the difference.
  //
  // The client must keep calling THIS action rather than sending
  // apply:false itself. An older deployment (v14 is still live at the
  // time of writing) knows syncVendorTabs but not `apply`: it would
  // ignore the flag and migrate for real. A version that does not
  // understand "plan" answers "unknown action" instead — refusing is
  // the only acceptable failure mode for a safety gate.
  assertAllowedSheet_(p.sheetId);
  var services = p.services;
  if (!services || !services.length) {
    services = [];
    var ss = SpreadsheetApp.openById(p.sheetId);
    var names = Object.keys(SERVICE_TABS);
    for (var i = 0; i < names.length; i++) {
      if (ss.getSheetByName(names[i])) services.push(names[i]);
    }
  }
  return syncVendorTabs_({ sheetId: p.sheetId, services: services,
    apply: false });
}

/** verifyLayout, with the same sheet guard every other action carries. */
function verifyLayout_wrapped_(p) {
  assertAllowedSheet_(p.sheetId);
  var ss = SpreadsheetApp.openById(p.sheetId);
  var tabs = verifyLayout_(ss);
  var bad = [];
  for (var i = 0; i < tabs.length; i++) if (!tabs[i].ok) bad.push(tabs[i].tab);
  return { ok: true, tabs: tabs, problems: bad };
}

function doGet(e) {
  var params = (e && e.parameter) || {};
  // Bump on every behavioural change: the health check's version is how
  // anyone can tell WHICH code answers the live URL without opening the
  // Apps Script editor. It is also the only way an owner can confirm
  // that a re-deploy actually took — Apps Script will happily keep
  // serving the previous version if the deployment step is missed.
  //
  // v28 = one writer at a time, and a phone number stays a phone number
  //   (2026-10-01). Two executions could paint the same tab at once:
  //   the first delivery after a format change migrates and repaints
  //   the tab, which takes longer than the caller waits, and the
  //   caller's retry started a second repaint on top of the first — a
  //   Sheets exception, a DELIVERY FAILED recorded for a row that was
  //   then written, and two requests submitted in the same second
  //   landing on the same row. Every writing action now runs under the
  //   script lock; a second writer waits, and past 28 s is answered
  //   "busy" and retried by the caller. Also: the Central Leads and
  //   Booking registers stored Phone as a number — "03001234567" showed
  //   as 3001234567, "+92…" lost its plus — so the column is text now.
  //   Nothing to re-run; rows written before keep the shortened figure.
  // v27 = the customer's own words reach every supplier (2026-09-17).
  //   All eight public forms end with "anything else we should know",
  //   and only the Hotels tab had a Special requests column to receive
  //   the answer — so on seven of the eight services the one field
  //   where a customer says what they actually want reached nobody.
  //   The Umrah tab also gains its own Package tier column: the
  //   required package level shared a cell with the hotel preference on
  //   first-non-empty precedence, and the preference is pre-filled with
  //   "Any", so a customer who chose VIP was quoted Economy-to-anything.
  //   Additive — run Verify layout on every vendor sheet; a tab that
  //   has not been widened drops the cell by name and never shifts a
  //   row, and existing rows keep every value they have.
  // v26 = an Umrah supplier is told about infants (2026-08-24). The
  //   public Umrah form has asked "Infants (under 2)" since it was
  //   written and the Umrah tab had no column for the answer, so it
  //   reached nobody: every supplier quoted a package as though the
  //   party had none. An infant needs a visa and a transport seat even
  //   without a bed. Additive — run Verify layout on each vendor sheet
  //   to add the column; existing rows keep their values.
  // v25 = the service tabs come from the registry, and an existing
  //      register self-heals (2026-08-23). v24 added Tours to a list
  //      inside this file, which fixed nothing until somebody pasted
  //      this file into the Apps Script editor again — and the live
  //      register still had nine tabs and no Tours while tour rows were
  //      already landing on Services. So the tab list now arrives WITH
  //      the request, derived from the one service registry in
  //      functions/booking-mirror.js; the list here is a fallback for
  //      an older caller. Adding a service adds its tab on the next
  //      refresh, with no second edit and no re-deploy of this file.
  //      And createBookingSheet's adopt path now runs the full repair
  //      instead of touching two tabs and returning: the button that
  //      looks like it fixes an existing register now does. A missing
  //      tab is added, a drifted one rewritten, a correct one left
  //      alone; nothing is ever renamed or deleted. Every booking-sheet
  //      action answers with `tabsAdded`.
  // v24 = a Tours view on the booking register (2026-08-23). Tours had
  //      no spec of their own and were recorded through the "other"
  //      escape hatch, so no tour ever reached a per-service tab. The
  //      register now carries a Tours view beside Air Tickets, Hotels,
  //      Visas, Umrah and Transport. Views are FILTER formulas over the
  //      Services tab, so this adds a tab and copies nothing.
  // v23 = the confirmed booking register (2026-08-22): "MavensFLY
  //      Confirmed Booking Data", one row per booking for the booking's
  //      whole life. upsertBooking is an UPSERT keyed on Booking ID and
  //      there is NO append action, so no retry, re-sync or double-save
  //      can mint a second row. A second tab holds one row per service
  //      leg (an Umrah booking is a flight, two hotels and a visa), and
  //      the per-service tabs are FILTER views over it rather than
  //      copies. Dashboard figures are formulas, so they are correct the
  //      instant a row lands and have no sync path of their own.
  //      Created or adopted by createBookingSheet/setBookingSheet;
  //      upserts are refused for any other sheetId, because this sheet
  //      carries the customer and must never be shared with a supplier.
  // v22 = a departure date on Hajj and Visas (2026-08-21): "Travel
  //      dates" on the Hajj tab and "Travel date" on the Visas tab.
  //      Hajj sent a SEASON ("2027") and a visa sent an URGENCY
  //      ("urgent"); neither parses as a date, so both services fell out
  //      of every date sort, reminder and SLA view a supplier works
  //      from. FORMAT_VERSION goes to 2, so the migration action
  //      repaints these two tabs. Not migrating is safe and lossy: the
  //      row still lands, minus the new cell.
  // v21 = late attachments (2026-08-20): readQuoteAttachments re-reads
  //      just the Attachment cell of named, already-pulled rows, so a
  //      screenshot the vendor pastes AFTER submitting still reaches
  //      the desk; floating detection is exact-row (no neighbour
  //      blame); filed cell images are reused by name, never
  //      duplicated.
  // v20 = the Central Leads register (2026-08-19): one INTERNAL master
  //      spreadsheet ("Mavens Fly — Central Leads"), one row per master
  //      Request Number, every service and every source — created or
  //      adopted by createCentralLeadsSheet/setCentralLeadsSheet,
  //      appended by appendCentralLead (idempotent on Request Number),
  //      status columns refreshed by updateCentralLeads. It carries the
  //      customer — which is why appends are refused for any sheetId
  //      other than the registered CENTRAL_SHEET_ID, and why this sheet
  //      must never be shared with a supplier.
  // v19 = private lead sheets stay private (2026-08-18): readLeadsSheet
  //      reads a Meta-campaign leads sheet through the Gateway (which
  //      runs as the owner) instead of the browser's legacy CSV fetch,
  //      which only worked when the sheet was link-shared — and a sheet
  //      of customer names and phone numbers must never be. Read-only,
  //      bounded to 5000×80, and deliberately outside the Vendors-folder
  //      guard because campaign sheets live elsewhere by design.
  // v18 = the locale, named at last (2026-08-17): dates were reaching
  //      suppliers as "17 aug. 2026" and Apps Script was erroring in
  //      Swedish. Both are the SPREADSHEET's locale — a property of the
  //      file, which no account setting and no formatter argument
  //      touches. pinSheetLocale_ sets en_GB + Asia/Karachi on every
  //      path that opens a vendor sheet, including appendRequest.
  //      "Total quoted" is wrapped in IFERROR and every written row is
  //      read back, with any error value cleared and reported rather
  //      than left in a supplier's sheet. Adds auditVendorSheets:
  //      reachability, sharing and named editors for the sheets the
  //      VENDOR RECORDS name — the two live suppliers' sheets are
  //      outside the Vendors folder the old audit walked.
  // v17 = a tab that needs nothing costs nothing (2026-08-16): the
  //      colours, dropdowns, protections and conditional rules are
  //      ~30 round trips per tab and never change between runs, so
  //      eight empty tabs cost ~240 and took over eighty seconds —
  //      which read as a dead button. Each tab records the format
  //      version it was painted with and is skipped when its layout
  //      was already correct; measured 240 -> 42 on a repeat run.
  //      syncVendorTabs takes force:true to repaint anyway.
  // v16 = sharing is a checked fact (2026-08-16): listVendorSheets
  //      reports each sheet's real Drive sharing setting, an unreadable
  //      one counts as exposed rather than safe, and makeSheetPrivate
  //      closes link sharing while keeping every named editor. A vendor
  //      sheet was set to "anyone with the link, editor" in the belief
  //      that privacy was blocking the Gateway — it never was, the web
  //      app runs as the deploying owner — and nothing anywhere said
  //      the supplier's rates had become public.
  // v15 = the migration is transactional (2026-08-16): a tab is read
  //      once, remapped in memory, backed up under a timestamped name,
  //      and written in ONE setValues — the per-column mutation it
  //      replaces ran past two minutes, aborted mid-flight, and left a
  //      correct header above three emptied rows on a live supplier
  //      sheet. The per-row rate setup is batched into whole-column
  //      writes. syncVendorTabs takes apply:false so the dry run and
  //      the real run are one code path.
  // v14 = legacy-sheet migration (2026-08-16): the grid is grown with
  //      insertColumnsAfter BEFORE any header write (a 33-column sheet
  //      threw "Kolumnerna är utanför marginalerna" and left the tab
  //      worse than it found it); headers are reconciled by a pure plan
  //      of rename/move/insert in registry order rather than appended;
  //      adds planMigration for a dry run, and wraps Sheets errors with
  //      the tab, the column and the sheet's real width.
  // v13 = create-sheet safety (2026-08-16): createVendorSheet adopts an
  //      existing sheet instead of minting a duplicate, and no longer
  //      shares/notifies before the caller can persist the id; adds
  //      listVendorSheets so orphaned sheets in the Vendors folder are
  //      visible at all.
  // v12 = the silent-loss fixes (2026-08-16): the PII guard no longer
  //      reads an ad platform's campaign id as a phone number and
  //      refuses the whole row; syncVendorTabs reports per-tab results
  //      and one tab's failure no longer aborts the rest; the stranded
  //      column rescue falls back instead of throwing; money columns
  //      get thousands separators and lose their stray dropdowns.
  // v11 = per-passenger rates (2026-08-16): Rate becomes Adult rate and
  //      gains Child rate / Infant rate plus a Gateway-computed, locked
  //      "Total quoted"; headers are now placed in registry order rather
  //      than appended far right (which is how "Fare type" ended up
  //      behind the hidden system block); adds the verifyLayout action.
  // v10 = three service columns (Special requests / Package or custom /
  //      Fare type) (2026-08-15).
  // v9 = the BOOKING block (2026-08-14): Booking ref / Booking document
  //      / Booking notes / Booking submitted inserted before the hidden
  //      system block, plus readBookings, markBookingPulled, and the
  //      clearBooking flag on setRequestStatus. §6/§9/§10 do not work
  //      against anything older.
  // v8 = sendEmail action (customer quote emails go through the
  //      Gateway's own Google account instead of the retired legacy
  //      master-sheet script) (2026-08-12).
  var health = { ok: true, service: "MavensFLY sheet gateway", version: 28 };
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
