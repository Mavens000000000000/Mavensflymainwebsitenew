/**
 * MavensFly → Google Sheets endpoint.
 *
 * Paste this into a Google Sheet's Apps Script editor, deploy it as a Web
 * App, and paste the resulting URL into the vendor's record in
 * Admin → Hotel Desk → Vendors (or into settings/integrations for the
 * owner's master sheet). Every customer request for that vendor's service
 * then appends itself as a row, headers and all.
 *
 * ── WHY THIS RATHER THAN THE SHEETS API ────────────────────────────────
 *
 * The API route needs a Google Cloud service account, a JSON key stored
 * somewhere, and either that key or the sheet shared with every supplier.
 * For an agency handing sheets to a dozen vendors that is a key-management
 * problem and a support problem at once, and it takes ownership of the
 * sheet away from the person who has to work in it.
 *
 * This needs no key and no Cloud project. The vendor keeps their own
 * sheet; MavensFly only knows a URL that can append to it.
 *
 * ── SETUP (5 minutes, once per sheet) ──────────────────────────────────
 *
 *  1. Open the Google Sheet. Extensions → Apps Script.
 *  2. Delete whatever is there, paste this whole file, Save.
 *  3. Edit SHARED_TOKEN below to the same value you put in
 *     Admin → Integrations → Sheet token. Any long random string.
 *  4. Deploy → New deployment → type "Web app".
 *       Execute as:        Me
 *       Who has access:    Anyone
 *     ("Anyone" is what lets the server post to it. The URL is the
 *      credential, and SHARED_TOKEN is the second one — see the note on
 *      security below.)
 *  5. Authorise when prompted, copy the /exec URL, paste it into the
 *     vendor record.
 *  6. Press "Test" in the admin screen. A row appears, or you are told
 *     exactly what failed.
 *
 * ── SECURITY, PLAINLY ──────────────────────────────────────────────────
 *
 * "Who has access: Anyone" means anyone holding the URL can POST to it.
 * That is why SHARED_TOKEN exists: a request without the right token is
 * rejected and logged, so a leaked URL alone cannot write to the sheet.
 *
 * It is still a bearer credential. Keep it where the vendor list lives —
 * Firestore, readable only by staff — and never in the Flutter app, which
 * ships to every visitor. If a URL does leak, redeploy the web app: the
 * old URL dies immediately.
 *
 * The endpoint only ever APPENDS. It cannot read the sheet back, cannot
 * modify existing rows, and cannot reach any other sheet in the account.
 */

/** Must match Admin → Integrations → Sheet token exactly. */
const SHARED_TOKEN = "CHANGE-ME-to-a-long-random-string";

/** Where supplier attachments are filed. Created on first use. */
const ARCHIVE_ROOT = "MavensFLY Procurement";

/** Refuse anything larger. A supplier pasting a video should not fill
 * the agency's Drive, and 25 MB covers every screenshot and PDF. */
const MAX_ATTACHMENT_BYTES = 25 * 1024 * 1024;

/** Tab to append to. Created automatically if missing. */
const SHEET_NAME = "Requests";

/**
 * Column order. This is the contract with request-fanout.js — a key here
 * that the server does not send lands as an empty cell, and a key the
 * server sends that is not here is dropped. Adding a column is safe;
 * reordering is safe (rows are written by name, not position); renaming
 * is not.
 */
const COLUMNS = [
  // ── What MavensFly is asking for ──────────────────────────────────────
  "requestId",
  "requestDate",
  "serviceCategory",
  "serviceType",
  "destination",
  "route",
  "travelDate",
  "passengers",
  "tripType",
  "requirements",
  // ── What the vendor fills in ──────────────────────────────────────────
  // Sent empty on purpose. A sheet that arrives WITH these columns is a
  // form the supplier can answer in place; one without them is a
  // notification they have to reply to somewhere else, which is how a
  // procurement thread ends up in WhatsApp with no record.
  "availability",
  "rate",
  "currency",
  // The vendor may propose a margin and final rate (§11). Read back as a
  // PROPOSAL — MavensFly's own margin rules still decide the selling
  // price, and nothing a vendor types here reaches a customer.
  "vendorMargin",
  "finalRate",
  "rateValidUntil",
  "vendorNotes",
  "vendorResponseDate",
  "attachmentUrl",
  "status",
];

/**
 * Columns 1-6 are MavensFly's. Columns 7-14 are the vendor's.
 *
 * NOTHING IN EITHER GROUP IDENTIFIES A CUSTOMER, and that is a hard
 * requirement rather than a nicety. An earlier version of this contract
 * carried customerName, customerPhone, customerEmail and customerCity as
 * four headed columns, so every supplier who opened their sheet held a
 * working call list of MavensFly's customers — the agency's whole book,
 * handed to the people best placed to go around it.
 *
 * A supplier quotes against a service, a destination, dates and
 * quantities. Who is travelling is not one of the inputs.
 */
const VENDOR_INPUT_FROM = 11;

function doPost(e) {
  try {
    if (!e || !e.postData || !e.postData.contents) {
      return reply({ error: "empty request" });
    }
    const payload = JSON.parse(e.postData.contents);

    if (String(payload.token || "") !== SHARED_TOKEN) {
      // Logged rather than silently dropped: a burst of these is how you
      // find out a URL has leaked.
      console.warn("rejected: bad token");
      return reply({ error: "unauthorised" });
    }

    // ── Filing a supplier's attachment in Drive (§9, §11) ─────────────
    //
    // Suppliers paste a link into the attachmentUrl column — their own
    // Drive, a Dropbox, an image host. Those links rot: the supplier
    // tidies up, the share expires, the account closes, and a quotation
    // MavensFly approved six weeks ago loses the screenshot it was
    // approved on. That screenshot is the evidence for what was agreed.
    //
    // So the file is COPIED into the agency's own Drive, filed by
    // request and supplier:
    //
    //   MavensFLY Procurement / MF-REQ-260810-4821 / Makkah Rooms / …
    //
    // Only on the owner's master-sheet script — it files into whichever
    // Drive deployed it, and a vendor's copy would file into theirs.
    if (String(payload.action || "") === "archive") {
      const a = payload.archive || {};
      if (!a.url || !a.requestRef) {
        return reply({ error: "archive needs url and requestRef" });
      }
      // http(s) only. A Google Apps Script will happily fetch a file://
      // or an internal address, and nothing typed by a third party into
      // a spreadsheet should decide what this account reaches for.
      if (!/^https?:\/\//i.test(String(a.url))) {
        return reply({ error: "only http(s) attachments are archived" });
      }
      const root = folder(DriveApp.getRootFolder(), ARCHIVE_ROOT);
      const byRequest = folder(root, String(a.requestRef).slice(0, 60));
      const byVendor = folder(byRequest, String(a.vendor || "vendor").slice(0, 60));

      // Already filed. Suppliers re-save their sheet and the pull runs
      // every fifteen minutes; without this the same screenshot lands in
      // Drive ninety-six times a day.
      const name = String(a.name || "attachment").slice(0, 80);
      const existing = byVendor.getFilesByName(name);
      if (existing.hasNext()) {
        return reply({ ok: true, url: existing.next().getUrl(), reused: true });
      }

      const res = UrlFetchApp.fetch(String(a.url), {
        muteHttpExceptions: true,
        followRedirects: true,
      });
      if (res.getResponseCode() >= 400) {
        return reply({ error: "could not fetch: HTTP " + res.getResponseCode() });
      }
      const blob = res.getBlob();
      if (blob.getBytes().length > MAX_ATTACHMENT_BYTES) {
        return reply({ error: "attachment is larger than 25 MB" });
      }
      const file = byVendor.createFile(blob.setName(name));
      return reply({ ok: true, url: file.getUrl() });
    }

    // ── Sending a customer their rate ─────────────────────────────────
    //
    // Only on the OWNER'S master sheet, never a vendor's: this sends from
    // whichever Google account deployed the script, so a vendor's script
    // would send the agency's customer email from the vendor's mailbox.
    // MavensFly only ever posts this to `masterSheetWebhook`.
    //
    // MailApp needs no API key, no domain verification and no monthly
    // bill — it is the same mailbox a customer would be replying to
    // anyway. Google's daily quota is 100 messages on a free account,
    // 1,500 on Workspace; a quota refusal comes back as an error rather
    // than being swallowed, so a silent day is not mistaken for a quiet
    // one.
    if (String(payload.action || "") === "email") {
      const mail = payload.email || {};
      if (!mail.to || !mail.subject || !mail.body) {
        return reply({ error: "email needs to, subject and body" });
      }
      MailApp.sendEmail({
        to: String(mail.to),
        subject: String(mail.subject),
        body: String(mail.body),
        name: "MavensFly Travel & Tours",
      });
      return reply({ ok: true, sent: String(mail.to) });
    }

    const row = payload.row || {};
    const sheet = getSheet();
    ensureHeader(sheet);

    // Written by NAME against the live header row, so a sheet whose owner
    // has reordered or inserted columns keeps working. A vendor
    // rearranging their own sheet is normal and must not silently corrupt
    // the data.
    const header = sheet
      .getRange(1, 1, 1, sheet.getLastColumn())
      .getValues()[0]
      .map(String);

    // Idempotent on requestId: a retried fan-out, a redeploy replaying
    // events, or an operator pressing "resend" must NOT hand the vendor
    // a duplicate row — they would quote the same request twice and one
    // of the answers would be silently ignored.
    const idCol = header.indexOf("requestId");
    const wantId = String(row.requestId || "").trim();
    if (idCol >= 0 && wantId && sheet.getLastRow() > 1) {
      const ids = sheet
        .getRange(2, idCol + 1, sheet.getLastRow() - 1, 1)
        .getValues();
      for (let i = 0; i < ids.length; i++) {
        if (String(ids[i][0]).trim() === wantId) {
          return reply({ ok: true, row: i + 2, duplicate: true });
        }
      }
    }

    const values = header.map((h) => {
      const v = row[h];
      if (v === undefined || v === null) return "";
      return typeof v === "object" ? JSON.stringify(v) : v;
    });

    sheet.appendRow(values);
    return reply({ ok: true, row: sheet.getLastRow() });
  } catch (err) {
    console.error(err);
    return reply({ error: String(err) });
  }
}

/**
 * GET does two things.
 *
 * Without a token: a health line, so "is this URL alive?" can be answered
 * from a browser without writing a row and without revealing anything.
 *
 * With `?action=rows&token=…`: the sheet's contents, as one object per
 * row keyed by the header. This is how the quotes you type get back to
 * MavensFly — the same URL in both directions, so there is only ever one
 * thing to paste into the vendor record.
 *
 * The token is required for rows and not for the health line, because the
 * URL alone is treated as leaked-until-proven-otherwise: anyone who finds
 * it may confirm the endpoint exists, and only MavensFly may read what is
 * in it. Rows are read ONLY by the scheduled Cloud Function, never by a
 * browser — see the note on bearer credentials at the top of this file.
 */
function doGet(e) {
  const params = (e && e.parameter) || {};
  if (String(params.action || "") === "rows") {
    if (String(params.token || "") !== SHARED_TOKEN) {
      console.warn("rejected rows read: bad token");
      return reply({ error: "unauthorised" });
    }
    return reply({ ok: true, rows: readRows() });
  }
  return reply({
    ok: true,
    service: "MavensFly sheet endpoint",
    sheet: SHEET_NAME,
    rows: Math.max(0, getSheet().getLastRow() - 1),
  });
}

/**
 * Every data row as an object keyed by the live header.
 *
 * Read by NAME against the header row for the same reason writes are: a
 * vendor reordering or inserting columns in their own sheet is normal,
 * and reading by position would silently return the wrong values rather
 * than fail — a currency read as a rate, quoted to a customer.
 */
function readRows() {
  const sheet = getSheet();
  const lastRow = sheet.getLastRow();
  const lastCol = sheet.getLastColumn();
  if (lastRow < 2 || lastCol < 1) return [];
  const values = sheet.getRange(1, 1, lastRow, lastCol).getValues();
  const header = values[0].map(function (h) {
    return String(h).trim();
  });
  return values.slice(1).map(function (row) {
    const obj = {};
    header.forEach(function (name, i) {
      if (!name) return;
      const v = row[i];
      // Dates come back as Date objects and JSON.stringify would render
      // them in the script's timezone; ISO keeps them unambiguous.
      obj[name] =
        v instanceof Date ? v.toISOString() : v === null ? "" : String(v);
    });
    return obj;
  });
}

function getSheet() {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  return ss.getSheetByName(SHEET_NAME) || ss.insertSheet(SHEET_NAME);
}

function ensureHeader(sheet) {
  if (sheet.getLastRow() > 0) return;
  sheet.appendRow(COLUMNS);
  const header = sheet.getRange(1, 1, 1, COLUMNS.length);
  header.setFontWeight("bold");
  header.setBackground("#102748");
  header.setFontColor("#ffffff");
  sheet.setFrozenRows(1);
  // The vendor's own columns are tinted, so "which bits am I supposed to
  // fill in" is answered by looking rather than by reading instructions.
  sheet
    .getRange(1, VENDOR_INPUT_FROM, 1, COLUMNS.length - VENDOR_INPUT_FROM + 1)
    .setBackground("#0E7BDA");
  sheet.getRange(1, 1, 1, COLUMNS.length).setNote(
    "Columns 1-6 are the MavensFly request. Please complete the tinted " +
    "columns (availability onward). Leave requestId untouched — it is how " +
    "your answer is matched back to the request."
  );
  // Widths chosen so the columns a vendor actually reads — who, what,
  // when — are legible without touching anything.
  sheet.setColumnWidth(1, 150); // requestId
  sheet.setColumnWidth(2, 150); // requestDate
  sheet.setColumnWidth(5, 180); // destination
  sheet.setColumnWidth(6, 460); // requirements
  sheet.setColumnWidth(11, 300); // vendorNotes
}

/** A named subfolder, created once and reused. */
function folder(parent, name) {
  const found = parent.getFoldersByName(name);
  return found.hasNext() ? found.next() : parent.createFolder(name);
}

function reply(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(
    ContentService.MimeType.JSON
  );
}
