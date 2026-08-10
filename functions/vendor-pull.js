/**
 * The other direction: vendor sheets → Firestore.
 *
 * `request-fanout.js` pushes a request out to every supplier's sheet.
 * Nothing brought the answers back for a supplier configured the way the
 * setup guide describes.
 *
 * ── WHY THE ADMIN'S EXISTING SYNC DOES NOT COVER THIS ───────────────────
 *
 * `syncVendorSheet` in admin_hotel_desk.dart reads a sheet through the
 * public gviz CSV endpoint, which needs `sheetId` and `gid` — the sheet
 * must be link-shared or published. The Apps Script setup gives a vendor
 * a `sheetWebhookUrl` and nothing else, and the desk's "Sync all" filters
 * on `sheetId.isNotEmpty`. So a vendor set up exactly as documented gets
 * rows pushed to them forever and has no path back: quotes typed into the
 * tinted columns are read by nobody.
 *
 * It also only ran while a staff member had the admin console open and
 * pressed a button. Quotes arrive when the supplier is at their desk, not
 * when MavensFly is at theirs.
 *
 * ── WHY SERVER-SIDE ────────────────────────────────────────────────────
 *
 * The same URL that accepts a row can serve the rows back (see
 * `doGet(action=rows)` in tool/sheets/mavensfly-sheet-endpoint.gs), so a
 * vendor still pastes ONE thing. But that URL is a bearer credential and
 * must never reach a browser — which rules out fetching it from the
 * Flutter admin — and an Apps Script `/exec` GET redirects to
 * googleusercontent.com, where cross-origin reads from a browser are not
 * dependable. Server-side has neither problem and runs on a schedule.
 *
 * ── WHAT A SUPPLIER CANNOT DO ──────────────────────────────────────────
 *
 * The vendor identity on a quote comes from the vendor record we pulled
 * FROM, never from anything typed in the sheet. A supplier editing their
 * own sheet therefore cannot post a quote as a competitor, undercut them
 * on the record, or write to a vendor id that is not theirs.
 *
 * A row is only accepted against a request that exists. Rows are capped
 * per pull. Firestore stays the source of truth: the sheet is a
 * communication layer, and nothing in it moves a request past
 * "quotations received" on its own.
 */

/** Rows accepted from one sheet in one pull. */
const MAX_ROWS = 500;

/** Requests loaded to match references against. */
const REQUEST_WINDOW = 500;

/** Longest free-text field we store from a sheet cell. */
const MAX_CELL = 500;

const clip = (v) =>
  v === undefined || v === null ? "" : String(v).slice(0, MAX_CELL).trim();

/**
 * A sheet cell that means "yes, I have this".
 *
 * Suppliers type "Yes", "Y", "available", "OK", "confirmed", "1" — and
 * "No", "N", "not available", "sold out", "full". Anything unrecognised
 * counts as UNAVAILABLE, deliberately: treating a cell nobody understood
 * as an offer is how a rate gets quoted to a pilgrim for a room that does
 * not exist.
 */
function isAvailable(raw) {
  const s = String(raw || "").trim().toLowerCase();
  if (!s) return false;
  if (/^(n|no|not|none|unavailable|sold|full|closed|0|false)/.test(s)) {
    return false;
  }
  return /^(y|yes|a|avail|ok|confirm|have|1|true)/.test(s);
}

/** "PKR 185,000" / "185000.00" → 185000. Returns 0 when there is no number. */
function toAmount(raw) {
  const digits = String(raw || "").replace(/[^0-9.]/g, "");
  if (!digits) return 0;
  const n = Math.round(Number.parseFloat(digits));
  return Number.isFinite(n) && n >= 0 ? n : 0;
}

/**
 * Turns one sheet row into a quote, or null if the supplier has not
 * answered yet.
 *
 * "Has not answered" is the common case by a wide margin — every request
 * we push lands as a row with the answer columns empty, and most sit that
 * way for hours. Writing those as quotes would fill the comparison screen
 * with zero-rate entries from everyone.
 */
function rowToQuote(row, vendor, requestRef) {
  const availability = clip(row.availability);
  const rate = toAmount(row.rate);
  const notes = clip(row.vendorNotes);
  if (!availability && !rate && !notes) return null;

  return {
    requestNumber: requestRef,
    // From the vendor record we pulled from — NEVER from the sheet.
    vendorId: vendor.id,
    vendorName: clip(vendor.name),
    available: isAvailable(availability),
    rate,
    currency: (clip(row.currency) || "PKR").toUpperCase().slice(0, 8),
    roomType: "",
    mealPlan: "",
    notes,
    validity: clip(row.rateValidUntil),
    attachmentUrl: clip(row.attachmentUrl),
    status: "pending",
    respondedAt: clip(row.vendorResponseDate) || new Date().toISOString(),
    syncedAt: new Date().toISOString(),
  };
}

/** GET the vendor's endpoint and return its rows. */
async function fetchRows(fetchImpl, url, token) {
  const sep = url.includes("?") ? "&" : "?";
  const r = await fetchImpl(
    `${url}${sep}action=rows&token=${encodeURIComponent(token)}`,
    { method: "GET", redirect: "follow" }
  );
  const body = await r.text();
  if (!r.ok) {
    throw new Error(`${r.status} ${body.slice(0, 200)}`);
  }
  let parsed;
  try {
    parsed = JSON.parse(body);
  } catch {
    // An Apps Script that is not deployed, or deployed with the wrong
    // access setting, answers with a Google sign-in PAGE and HTTP 200.
    // Reporting "unexpected token <" helps nobody; name the real cause.
    throw new Error(
      body.trim().startsWith("<")
        ? "got an HTML page, not JSON — the web app is probably not " +
          'deployed with "Who has access: Anyone"'
        : `unreadable response: ${body.slice(0, 160)}`
    );
  }
  if (parsed.error) throw new Error(String(parsed.error).slice(0, 200));
  if (!Array.isArray(parsed.rows)) {
    // A sheet still running the version of the script that could only be
    // written to answers the health line and ignores action=rows. That is
    // the expected state of EVERY vendor set up before this shipped, so
    // it has to name the fix rather than say "no rows in response" — the
    // owner would otherwise be told twelve sheets are broken when they
    // each need one re-paste.
    if (parsed.service) {
      throw new Error(
        "this sheet is running the older, write-only script — re-paste " +
          "tool/sheets/mavensfly-sheet-endpoint.gs and redeploy it"
      );
    }
    throw new Error("no rows in response");
  }
  return parsed.rows.slice(0, MAX_ROWS);
}

/**
 * Pulls every enabled vendor's sheet and writes the quotes it finds.
 *
 * `db` is a Firestore instance, `fetchImpl` is `fetch`. Neither is
 * imported here so this can be exercised against a fake database and a
 * local HTTP server — see tool/rules/vendorpull.test.mjs.
 *
 * Returns a per-vendor report. Nothing throws: one supplier whose sheet
 * is down must not stop the other eleven.
 */
async function pullQuotes(db, fetchImpl) {
  const settings = (await db.doc("settings/integrations").get()).data() || {};
  const token = settings.sheetToken || "";

  // `vendors` with a fallback to the pre-rename `hotelVendors`, matching
  // request-fanout.js exactly. Pulling from a different collection than
  // we push to would answer requests from suppliers who never got them.
  let collection = "vendors";
  let snap = await db.collection(collection).where("enabled", "==", true).get();
  if (snap.empty) {
    collection = "hotelVendors";
    snap = await db.collection(collection).where("enabled", "==", true).get();
  }
  const vendors = snap.docs.map((d) => ({ id: d.id, ...d.data() }));

  // One read for the reference → request map, rather than a query per
  // row. Twelve vendors × 200 rows would otherwise be 2,400 queries a
  // quarter of an hour.
  const reqSnap = await db
    .collection("hotelRequests")
    .orderBy("createdAt", "desc")
    .limit(REQUEST_WINDOW)
    .get();
  const requests = new Map();
  reqSnap.docs.forEach((d) => {
    const data = d.data() || {};
    const ref = data.requestRef || data.number;
    if (ref) requests.set(String(ref).trim().toUpperCase(), { id: d.id, ...data });
  });

  const report = [];

  for (const v of vendors) {
    const url = v.sheetWebhookUrl || "";
    if (!url) {
      report.push({ vendor: v.id, name: v.name || "", result: "not configured" });
      continue;
    }
    try {
      const rows = await fetchRows(fetchImpl, url, token);
      let written = 0;
      let unmatched = 0;
      for (const row of rows) {
        const ref = clip(row.requestId).toUpperCase();
        if (!ref) continue;
        const request = requests.get(ref);
        if (!request) {
          // A reference we do not recognise: an older request that has
          // fallen out of the window, or a row the supplier typed by
          // hand. Counted and reported, never written — a quote against
          // a request that does not exist is not a quote.
          unmatched++;
          continue;
        }
        const quote = rowToQuote(row, v, ref);
        if (!quote) continue;

        // Deterministic id: one quote per vendor per request. A re-pull
        // updates in place. Without this, every quarter-hour would add
        // another copy of the same offer to the comparison screen.
        await db
          .collection("hotelQuotes")
          .doc(`${v.id}_${ref}`)
          .set(quote, { merge: true });
        written++;

        // Firestore is the source of truth (§21): a supplier typing in
        // their sheet can move a request to "quotations received" and no
        // further. Selecting a rate, confirming and taking payment stay
        // decisions a person makes in the admin console.
        const status = request.status || "";
        if (["NEW", "SENT_TO_VENDORS", "WAITING_FOR_RESPONSE",
             "received", "sentToVendors", "waitingVendors"].includes(status)) {
          await db
            .collection("hotelRequests")
            .doc(request.id)
            .update({ status: "QUOTATIONS_RECEIVED" })
            .catch(() => {});
          await db
            .collection("hotelRequestStatus")
            .doc(ref)
            .set(
              {
                status: "QUOTATIONS_RECEIVED",
                updatedAt: new Date().toISOString(),
              },
              { merge: true }
            )
            .catch(() => {});
          request.status = "QUOTATIONS_RECEIVED";
        }
      }
      // Deliberately does NOT touch `quotesCount`.
      //
      // That field is a LIFETIME counter, and the vendor list divides
      // `acceptedCount` by it to show an acceptance rate. Writing this
      // pull's count into it would set a lifetime total to whatever the
      // last quarter-hour happened to contain — and since acceptedCount
      // keeps accumulating, a supplier who answered two requests today
      // and won nine over the year would be shown as 450% reliable.
      //
      // The pull is idempotent by design (one document per vendor per
      // request), so incrementing would be just as wrong in the other
      // direction: the same quote counted again every fifteen minutes.
      await db
        .collection(collection)
        .doc(v.id)
        .update({ lastSyncAt: new Date().toISOString(), lastError: "" })
        .catch(() => {});
      report.push({
        vendor: v.id,
        name: v.name || "",
        result: "ok",
        written,
        unmatched,
        rows: rows.length,
      });
    } catch (e) {
      const message = String(e.message || e).slice(0, 300);
      // Stamped on the vendor row, because "last sync —" with no error is
      // indistinguishable from a vendor nobody has tried yet.
      await db
        .collection(collection)
        .doc(v.id)
        .update({ lastSyncAt: new Date().toISOString(), lastError: message })
        .catch(() => {});
      report.push({ vendor: v.id, name: v.name || "", result: `failed: ${message}` });
    }
  }

  return { collection, vendors: report };
}

module.exports = { pullQuotes, rowToQuote, isAvailable, toAmount, MAX_ROWS };
