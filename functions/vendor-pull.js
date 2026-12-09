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
const { queueStaffNotification } = require("./notify-outbox.js");
const { shouldNotifyOnQuote } = require("./notify-policy.js");
const { loadRegistry } = require("./service-registry.js");
const { marginPolicy, resolveMargin, applyMargin } =
  require("./margin.js");

/** Whether the owner's matrix lets a supplier-quote WhatsApp out. */
function quotePingAllowed(matrix) {
  const m = matrix || {};
  if (m.whatsappEnabled === false) return false;
  const muted = Array.isArray(m.mutedTypes) ? m.mutedTypes : [];
  if (muted.includes("quote") || muted.includes("vendor.quote")) return false;
  const ev = ((m.events || {})["vendor.quote"]) || {};
  if (ev.enabled === false || ev.whatsapp === false) return false;
  return true;
}
const { serviceForTab } = require("./sheet-model.js");
const { postGateway } = require("./request-fanout.js");
const { pushVendorStatus, VENDOR_STATUS, STATUS_NOTE } =
  require("./vendor-status.js");
const { count } = require("./read-meter.js");
const { readRateTable, effectiveCurrency } = require("./fx-rates.js");

/**
 * The rates the pull converts with: `{ live, market, roe, table }`.
 *
 * Once the owner has saved the first rates — the exact condition is
 * `settings/fxRates.firstRatesAt` being a non-empty string — `market`
 * (supplier costs) and `roe` (the agency ROE, prices) come from that
 * table only, `table: "fxRates"`, and DEFAULT_RATES below and
 * settings/currencyRates are never consulted for a new figure (design
 * 1.4). Until then, exactly as before: the old document over the
 * built-in rates, one number for cost and price, `table: "legacy"`. A
 * currency the table does not know converts at 0 — a rate of zero is
 * visibly wrong on the desk, where a silently unconverted foreign rate
 * would read as a bargain.
 */
const DEFAULT_RATES = { PKR: 1, SAR: 74, USD: 278, AED: 76 };
async function currencyRates(db) {
  const table = await readRateTable(db);
  if (table.live) {
    return { live: true, market: table.market, roe: table.roe,
      table: "fxRates" };
  }
  const saved = count("pull:currency-rates",
    await db.doc("settings/currencyRates").get()).data() || {};
  const out = { ...DEFAULT_RATES };
  for (const [k, v] of Object.entries(saved)) {
    if (Number.isFinite(Number(v)) && Number(v) > 0) {
      out[String(k).toUpperCase()] = Number(v);
    }
  }
  return { live: false, market: out, roe: out, table: "legacy" };
}
/** A blank currency converts to 0 — unknown — never to rupees
 *  (decision 8). */
const toPkr = (amount, currency, rates) => {
  const code = String(currency || "").trim().toUpperCase();
  if (!code) return 0;
  return Math.round(Number(amount || 0) * (rates[code] || 0));
};

/** The stamps a pull writes on a quote, kept as a set for the keep rule. */
const STAMP_KEYS = ["ratePkr", "priceBasePkr", "fxMarket", "fxRoe",
  "fxTable", "fxAt", "adultRatePkr", "childRatePkr", "infantRatePkr"];

/**
 * Whether a re-read row keeps the stamps it already has (design 3.4
 * item 2): "a new rate never re-prices anything already saved". True
 * when the stored quote was converted (`ratePkr` above 0) in the same
 * currency the row is in now, the row's rate and per-passenger fares are
 * the stored ones (absent = 0), and the stored stamps are from one pass
 * (an old-table `ratePkr` beside a step-1 `fxMarket`, which an undo
 * leaves, is converted afresh). A changed row, a stamp taken in another
 * currency (a desk pick, a new usual currency) and such a pair are not.
 */
function keepsStamps(before, quote, code) {
  if (!before || !code) return false;
  if (!(Number(before.ratePkr) > 0)) return false;
  const used = String(before.currencyUsed || before.currency || "")
    .trim().toUpperCase();
  if (used !== code) return false;
  for (const k of ["rate", "adultRate", "childRate", "infantRate"]) {
    if ((Number(quote[k]) || 0) !== (Number(before[k]) || 0)) return false;
  }
  return before.fxTable !== "fxRates" ||
    Number(before.ratePkr) ===
      Math.round(Number(before.rate) * Number(before.fxMarket));
}

/**
 * The quote's currency and its rupee stamps, in memory, before the
 * write. Returns `{ code, keepStored }`: `keepStored` names a quote
 * stored before step 1 whose blank cell is read as its stored currency,
 * and whose write must then leave out `currency`, `currencyUsed` and
 * `currencySource` (design 3.3), so every later pass does the same.
 */
function stampQuote(quote, before, vendor, rates) {
  const stored = before && before.currency !== undefined &&
    before.currency !== null
    ? String(before.currency).trim().toUpperCase() : "";
  const keepStored = !quote.currency && !!before && !!stored &&
    !Object.prototype.hasOwnProperty.call(before, "currencySource");
  let code;
  if (keepStored) {
    code = stored;
    // In memory only — the WhatsApp line and auto-send read it.
    quote.currency = stored;
  } else {
    const fx = effectiveCurrency(quote.currency,
      (before || {}).currencyPick, (vendor || {}).usualCurrency);
    code = fx.code;
    quote.currencyUsed = fx.code;
    quote.currencySource = fx.source;
  }
  if (keepsStamps(before, quote, code)) {
    // Nothing is converted: the stored stamps are set in memory, each
    // only where the stored quote has it, so the merge leaves them as
    // they are and auto-send reads the figures already given.
    for (const k of STAMP_KEYS) {
      if (before[k] !== undefined && before[k] !== null) quote[k] = before[k];
    }
    return { code, keepStored };
  }
  // `rate` is the Total quoted where the sheet computed one, so the
  // landed cost and the margin both land on the total — which is what
  // the desk is supposed to be pricing.
  quote.ratePkr = toPkr(quote.rate, code, rates.market);
  quote.fxTable = rates.table;
  quote.fxAt = new Date().toISOString();
  if (rates.live) {
    // After the switch only: the old table's number is not a market
    // rate, and the desk reads a stamp without `fxMarket` as one taken
    // before the switch.
    const foreign = !!code && code !== "PKR";
    if (foreign && quote.ratePkr > 0) quote.fxMarket = rates.market[code];
    quote.priceBasePkr = toPkr(quote.rate, code, rates.roe);
    if (foreign && quote.priceBasePkr > 0) quote.fxRoe = rates.roe[code];
  }
  // The same conversion applied to each passenger type, so a quotation
  // can show the customer a breakdown that adds up to the total they are
  // being charged — at the market rate, and only for a known currency
  // and the types the supplier actually quoted: a missing infant fare
  // stays missing rather than becoming a zero that looks like "free".
  for (const [k, pk] of [["adultRate", "adultRatePkr"],
    ["childRate", "childRatePkr"], ["infantRate", "infantRatePkr"]]) {
    if (quote[k] && code) quote[pk] = toPkr(quote[k], code, rates.market);
  }
  return { code, keepStored };
}

/**
 * Quotes from a Gateway-mode vendor, reshaped to the legacy row keys so
 * everything downstream of here — rowToQuote, dedupe, notify, advance —
 * is ONE code path for both modes (§4: that identity is the point of
 * Block B being the same on every tab).
 */
async function gatewayReadQuotes(gatewayUrl, token, sheetId) {
  const r = await postGateway(gatewayUrl, {
    token, action: "readQuotes", sheetId,
  });
  if (!r.ok) {
    throw new Error(`gateway readQuotes ${r.status}: ${r.body}`);
  }
  return (r.parsed.quotes || []).map((q) => {
    const model = String(q["Rate model"] || "");
    const basis = String(q["Rate basis"] || "").trim().toLowerCase();
    const single = q["Adult rate"] || q["Rate"];
    // ── A PER-PASSENGER ROW WHOSE BASIS IS NOT "PER PERSON" ──────────
    //
    // The Gateway installs a Rate basis dropdown on every per-pax tab —
    // per person / per room per night / per vehicle / per group / total
    // — and deliberately leaves "Total quoted" BLANK when the basis is
    // anything but "per person", with the words "the desk falls back to
    // reading the rate itself". This read Total quoted and nothing
    // else, so a supplier who picked "total" and typed the family's
    // total into Adult rate reached the desk as PKR 0: available,
    // sorted to the bottom, stamped collected, never re-read. The
    // supplier's 300,000 was on the sheet and nowhere on the desk.
    //
    // So: on a per-pax row the total is the price; where the sheet
    // computed none and the supplier said the single figure IS the
    // price (any basis but "per person"), that figure is used, and
    // `rateBasis` travels with it so the desk shows what it means. A
    // per-person row with no total is a supplier who has not finished
    // — see `__incomplete` below — and is NOT a quote.
    const rate = model === "per-pax"
      ? (q["Total quoted"] || (basis && basis !== "per person" ? single : ""))
      : single;
    return {
    requestId: q["Request ID"],
    availability: q["Available"],
    // "Total quoted" is the Gateway's own calculation across passenger
    // types and is what the desk compares on. "Adult rate" is the legacy
    // "Rate" column renamed in place, and remains the answer for the
    // services where a per-head total is meaningless (a hotel room, a
    // vehicle) — and for every quote taken before the split existed.
    // On a tab that computes a total, the total IS the rate — and when
    // it is blank the quote is INCOMPLETE, not cheap. Falling back to
    // the adult fare there would price a family of four at one adult's
    // fare and show it as the winning bid: the sheet computes nothing
    // until every fare the request needs is filled, precisely so that a
    // half-answered quote cannot look like a whole one.
    // Which contract this ROW was written under, straight from the row —
    // never inferred. On a "per-pax" row the total IS the price and a
    // blank one means the supplier has not finished quoting, so falling
    // back to the adult fare would charge a family of four for one
    // adult. On every other row the single rate is the answer it always
    // was.
    rate,
    adultRate: single,
    childRate: q["Child rate"],
    infantRate: q["Infant rate"],
    totalQuoted: q["Total quoted"],
    currency: q["Currency"],
    rateValidUntil: q["Valid until"],
    vendorNotes: [q["Notes"], q["Inclusions"] && `Incl: ${q["Inclusions"]}`,
      q["Exclusions"] && `Excl: ${q["Exclusions"]}`]
      .filter(Boolean).join(" | "),
    vendorResponseDate: "",
    attachmentUrl: q["Attachment link"],
    __tab: q.tab,
    __rateBasis: q["Rate basis"],
    __inclusions: q["Inclusions"],
    __exclusions: q["Exclusions"],
    // A per-passenger row the supplier has not finished: they say they
    // have availability, the sheet computed no total, and the basis
    // says the total is what counts. Writing it would put a PKR 0 quote
    // on the desk and stamp the row so the correction is never read.
    // It is skipped — left on the sheet, unstamped, read again next
    // pull — and counted, so the report says what it is waiting on.
    __incomplete: model === "per-pax" && !rate &&
      isAvailable(String(q["Available"] || "")),
    };
  });
}

/**
 * §6 — the booking documents a supplier has filed since the last pull.
 *
 * Its own Gateway action, and its own unpulled marker, for a reason
 * worth stating: the booking lands DAYS after the quote, on a row whose
 * "Pulled at" was stamped the afternoon the quote came in. Sharing the
 * marker would mean either re-collecting every historical quote or never
 * seeing the booking at all.
 */
async function gatewayReadBookings(gatewayUrl, token, sheetId) {
  const r = await postGateway(gatewayUrl, {
    token, action: "readBookings", sheetId,
  });
  if (!r.ok) {
    throw new Error(`gateway readBookings ${r.status}: ${r.body}`);
  }
  return (r.parsed.bookings || []).slice(0, MAX_ROWS);
}

/**
 * File the supplier's booking against the request it belongs to.
 *
 * Runs INSIDE the quote pull's vendor loop, deliberately: it reuses the
 * vendor list and the same lazy reference→request resolver, so the whole
 * feature costs one extra Gateway call per vendor and — for a pass where
 * no booking was filed — ZERO extra Firestore reads. A second scheduled
 * pass would have doubled the read bill that took the project over its
 * quota once already.
 *
 * What it does NOT do is decide anything. A booking arriving does not
 * move the customer's status, does not authorise issuing, and does not
 * touch the price. It records the document, tells the desk, and lets a
 * person act on it.
 */
async function ingestBookings(db, {
  vendor, rows, requests, settings, fetchImpl, token,
  deps = { pushVendorStatus, VENDOR_STATUS, STATUS_NOTE },
}) {
  const out = { written: 0, unmatched: 0, pulled: [] };
  for (const row of (rows || [])) {
    const ref = String(row.requestId || "").trim().toUpperCase();
    if (!ref) continue;
    const request = await requests.resolve(ref);
    if (!request) { out.unmatched++; continue; }
    const bookingRef = String(row.bookingRef || "").trim();
    const document = String(row.document || "").trim();
    // A tick with nothing behind it is not a booking. Collecting it
    // would stamp the row as pulled and the vendor would never be asked
    // again — so it is left unpulled, and the desk sees nothing changed.
    if (!bookingRef && !document) continue;

    // The supplier's own link, filed into the agency's Drive. Same
    // reasoning as the quote attachment: their link rots, and this
    // document is the evidence for what was reserved.
    let archivedUrl = "";
    if (document && fetchImpl) {
      archivedUrl = await archiveAttachment(
        fetchImpl, settings.masterSheetWebhook || "", token,
        { url: document, requestRef: ref, vendor: vendor.name || vendor.id,
          name: attachmentName(document, `${vendor.id}-booking`, ref) },
      ).catch(() => "");
    }

    // §10 — is this the reservation, or the ISSUED ticket?
    //
    // Told apart by the request, not by anything the vendor typed: a
    // request we have already told them is paid is one where the next
    // document to arrive is the issue. The booking block is reused for
    // both asks (the payment message hands it back by clearing the tick
    // and the pulled marker), so the phase has to come from our side —
    // a supplier cannot promote their own reservation to an issued
    // ticket, and a stray re-tick before payment cannot close a request.
    const isIssue = !!(request.paymentReceived &&
      (request.paymentReceived.at || request.paymentReceived.vendor));

    const record = {
      requestId: request.id,
      requestRef: ref,
      vendorId: vendor.id,
      vendorName: vendor.name || "",
      tab: String(row.tab || ""),
      serviceKey: serviceForTab(String(row.tab || "")) || "",
      phase: isIssue ? "issued" : "booking",
      bookingRef,
      documentUrl: document,
      ...(archivedUrl ? { archivedUrl } : {}),
      notes: String(row.notes || "").trim(),
      at: new Date().toISOString(),
    };
    // Deterministic: one booking per vendor per request, updated in
    // place. A vendor who re-sends a corrected voucher replaces the old
    // one rather than filing a second booking for the same seat. The
    // ISSUED document gets its own id — it is a different document, it
    // gets its own AI reading, and overwriting the reservation with it
    // would lose what was held before it was ticketed.
    const docRef = db.collection("bookingDocuments")
      .doc(isIssue ? `${vendor.id}_${ref}_issued` : `${vendor.id}_${ref}`);
    const before = await docRef.get().catch(() => null);
    const isNew = !(before && before.exists);
    const changed = !before || !before.exists ||
      (before.data() || {}).bookingRef !== bookingRef ||
      (before.data() || {}).documentUrl !== document;
    await docRef.set(record, { merge: true }).catch(() => {});
    await db.collection("hotelRequests").doc(request.id).set(isIssue
      ? {
        issuedDocument: {
          at: record.at, vendor: vendor.id, vendorName: record.vendorName,
          reference: bookingRef, documentUrl: archivedUrl || document,
        },
        // §10 — the backend state. CONFIRMED, not COMPLETED: the ticket
        // exists, the trip has not happened. Telling a customer their
        // September Umrah is "Completed" in August is worse than saying
        // nothing. COMPLETED belongs to whoever closes the file after
        // travel.
        status: "CONFIRMED",
      }
      : {
        vendorBooking: {
          at: record.at, vendor: vendor.id, vendorName: record.vendorName,
          bookingRef, documentUrl: archivedUrl || document,
        },
      }, { merge: true }).catch(() => {});
    if (isIssue) {
      // The customer's mirror is what the tracker reads. Their label
      // ("Booking Confirmed") comes from track.js, which maps CONFIRMED
      // — nothing vendor-shaped crosses into it.
      await db.collection("hotelRequestStatus").doc(ref).set({
        status: "CONFIRMED",
        updatedAt: record.at,
      }, { merge: true }).catch(() => {});
    }
    out.written++;
    out.pulled.push({ tab: row.tab, requestId: ref });

    if (changed) {
      // The desk is told once per real change, not once per pull.
      await queueStaffNotification(db, {
        // One notification per real change, not per pull, and a derived
        // id so a re-pull updates it rather than posting a second.
        key: `vendorbooking_${vendor.id}_${ref}${isIssue ? "_issued" : ""}`,
        title: isIssue
          ? `ISSUED — ${ref}` : `Booking received — ${ref}`,
        body: [
          isIssue
            ? `${record.vendorName || vendor.id} has ISSUED this booking.`
            : `${record.vendorName || vendor.id} has filed the booking.`,
          bookingRef ? `Reference: ${bookingRef}` : "",
          document ? "Document: filed on the request." : "",
          record.notes ? `Vendor notes: ${record.notes}` : "",
          "",
          isIssue
            ? "Check the document against what was sold, then send it to "
              + "the customer."
            : "Confirm payment before asking them to issue.",
        ].filter((l) => l !== "").join("\n"),
        type: "booking",
        dept: "sales",
        byEmail: "vendor-pull",
        at: record.at,
      }).catch(() => {});
    }

    // The vendor's row says we have it. Without this the supplier who
    // just uploaded a voucher sees the row still asking them to book —
    // or, after issuing, still asking them to issue.
    if (isNew && deps.pushVendorStatus && settings.gatewayUrl &&
        vendor.sheetId && row.tab) {
      const status = isIssue
        ? deps.VENDOR_STATUS.issued : deps.VENDOR_STATUS.bookingReceived;
      await deps.pushVendorStatus({
        gatewayUrl: settings.gatewayUrl, token, postGateway,
      }, {
        sheetId: vendor.sheetId, tab: row.tab, requestId: ref,
        status,
        note: deps.STATUS_NOTE[status],
      }).catch(() => {});
    }
  }
  return out;
}

const MAX_ROWS = 500;

/**
 * Files a supplier's attachment into MavensFly's own Drive (§9, §11).
 *
 * The supplier pastes a link — their Drive, a Dropbox, an image host —
 * and those links rot. The supplier tidies up, the share expires, the
 * account closes, and a quotation approved six weeks ago loses the
 * screenshot it was approved ON. That screenshot is the evidence for
 * what was agreed.
 *
 * Copying it is done by the OWNER'S master-sheet Apps Script, because
 * DriveApp files into whichever account deployed the script and a
 * vendor's copy would file into the vendor's Drive.
 *
 * Returns the Drive link, or "" — a failure here must never lose the
 * quote it came with. The original link is kept either way.
 */
async function archiveAttachment(fetchImpl, endpoint, token, {
  url, requestRef, vendor, name,
}) {
  if (!endpoint || !url) return "";
  // http(s) only, checked on both sides. Nothing typed by a third party
  // into a spreadsheet should decide what the agency's Google account
  // reaches for.
  if (!/^https?:\/\//i.test(url)) return "";
  try {
    const r = await fetchImpl(endpoint, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        token,
        action: "archive",
        archive: { url, requestRef, vendor, name },
      }),
    });
    const parsed = JSON.parse(await r.text());
    return parsed && parsed.ok && parsed.url ? String(parsed.url) : "";
  } catch {
    return "";
  }
}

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
    // The comparison figure. Downstream — quote comparison, Quote range,
    // margin, the customer quotation — all read `rate`, so pointing it
    // at the total is what moves every one of them onto the total at
    // once, instead of four separate places each needing to remember.
    rate,
    // The breakdown behind it, so the desk can see WHY a total is what
    // it is and a rejected child fare is visible before the invoice.
    // Absent on quotes taken under the single-rate model — never
    // back-computed, because dividing an old figure by a head count
    // would be inventing a fare nobody quoted.
    ...(toAmount(row.adultRate) ? { adultRate: toAmount(row.adultRate) } : {}),
    ...(toAmount(row.childRate) ? { childRate: toAmount(row.childRate) } : {}),
    ...(toAmount(row.infantRate)
      ? { infantRate: toAmount(row.infantRate) } : {}),
    ...(toAmount(row.totalQuoted)
      ? { totalQuoted: toAmount(row.totalQuoted) } : {}),
    // A blank cell stays blank: it is not rupees (decision 8). The pull
    // fills the currency it converts with from the desk's pick or the
    // supplier's usual currency, as `currencyUsed`.
    currency: clip(row.currency).toUpperCase().slice(0, 8),
    roomType: "",
    mealPlan: "",
    notes,
    // The vendor's own margin/final-rate PROPOSAL (§11). Stored so the
    // desk can see what the supplier suggested; the selling price is
    // still set by MavensFly's margin rules at approval, never by this.
    vendorMarginPkr: toAmount(row.vendorMargin),
    vendorFinalRatePkr: toAmount(row.finalRate),
    validity: clip(row.rateValidUntil),
    attachmentUrl: clip(row.attachmentUrl),
    status: "pending",
    respondedAt: clip(row.vendorResponseDate) || new Date().toISOString(),
    syncedAt: new Date().toISOString(),
  };
}

/** A filename for the archived copy, stable per vendor and request. */
function attachmentName(url, vendorId, requestRef) {
  const tail = String(url).split("?")[0].split("/").pop() || "";
  const ext = /\.[a-z0-9]{2,5}$/i.test(tail) ? tail.slice(tail.lastIndexOf(".")) : "";
  return `${requestRef}-${vendorId}${ext}`;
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
 * Statuses a supplier's own typing is allowed to move a request out of.
 *
 * Firestore is the source of truth (§21): a supplier can carry a request
 * as far as "we have quotes" and no further. Selecting a rate, confirming
 * and taking payment stay decisions a person makes in the admin console,
 * so anything at or past RATE_SELECTED is left alone.
 *
 * PARTIAL_RESPONSE is in the list because a request sitting there must
 * still be able to reach QUOTATIONS_RECEIVED when the last supplier
 * finally answers.
 */
const ADVANCEABLE = [
  "NEW",
  "SENT_TO_VENDORS",
  "WAITING_FOR_RESPONSE",
  "PARTIAL_RESPONSE",
  "received",
  "sentToVendors",
  "waitingVendors",
];

/**
 * Moves a request to the right waiting status once quotes have landed.
 *
 * The distinction is worth more than it looks. Marking a request
 * "quotations received" the moment the FIRST supplier answers announces
 * to the rest of the system that the waiting is over — and
 * `queueReminders` reads exactly that field to decide whether a request
 * is still open. So the suppliers who stayed silent were never chased,
 * which is precisely the case the reminder scheduler was written for:
 * ten vendors go out, four reply, and the other six are the whole reason
 * a procurement desk has a telephone.
 *
 * Some answered → PARTIAL_RESPONSE, which the scheduler treats as open.
 * Everyone answered → QUOTATIONS_RECEIVED, and the chasing stops.
 *
 * Returns the status it wrote, or null if it left the request alone.
 */
async function advanceRequest(db, ref, request) {
  const status = request.status || "";
  if (!ADVANCEABLE.includes(status)) return null;

  // Who was asked, from the fan-out record — the same predicate
  // `queueReminders` uses, so the two cannot disagree about who owes an
  // answer. A vendor with no endpoint was never asked, and counting them
  // would strand every request at PARTIAL_RESPONSE forever.
  const fanSnap = await db
    .collection("requestFanout")
    .doc(`hotelRequests_${request.id}`)
    .get()
    .catch(() => null);
  const fan = fanSnap && fanSnap.exists ? fanSnap.data() || {} : null;
  const asked = (fan && Array.isArray(fan.vendors) ? fan.vendors : [])
    .filter((v) => v && v.sheet === "ok")
    .map((v) => v.vendor);

  // With no fan-out record — an imported or hand-entered request — we
  // cannot tell "everybody answered" from "we never asked anybody", and
  // the honest reading is that the quotes in hand are all there are.
  let next = "QUOTATIONS_RECEIVED";
  const quoteRefs = asked.map((vendorId) =>
    db.collection("hotelQuotes").doc(`${vendorId}_${ref}`));
  if (quoteRefs.length && typeof db.getAll === "function") {
    // One RPC for every asked vendor instead of a sequential get per
    // vendor. Only EXISTENCE is asked, and an unreadable answer must
    // read as "cannot claim everyone answered", exactly like the old
    // per-get catch.
    const snaps = await db.getAll(...quoteRefs).catch(() => null);
    if (!snaps || snaps.some((s) => !s || !s.exists)) {
      next = "PARTIAL_RESPONSE";
    }
  } else {
    // Test fakes have no getAll; the sequential path stays for them.
    for (const qr of quoteRefs) {
      const q = await qr.get().catch(() => null);
      if (!q || !q.exists) {
        next = "PARTIAL_RESPONSE";
        break;
      }
    }
  }
  if (next === status) return null;

  // ── AGAINST THE REQUEST AS IT IS NOW, NOT AS IT WAS RESOLVED ──────
  //
  // `request` was resolved once per pass, when the first row for this
  // reference was processed, and this runs after EVERY vendor has been
  // pulled — a pass across a dozen sheets is routinely minutes. In that
  // window the desk has been told "Quote received" and the normal fast
  // path is to approve it at once: advanceHotelRequest writes
  // RATE_SELECTED and selectedQuoteId, the customer's email and
  // WhatsApp go out — and then this wrote PARTIAL_RESPONSE over it,
  // unconditionally. The desk's approval vanished, the customer held a
  // quotation for a request that said it was still waiting, and the
  // reminder scheduler chased suppliers for a request already sold.
  // So the move is decided against the live document, inside a
  // transaction where the SDK has one, and only when the live status
  // is still one of the waiting ones.
  const reqRef = db.collection("hotelRequests").doc(request.id);
  const decide = async (snap) => {
    const live = snap && snap.exists
      ? String((snap.data() || {}).status || "") : status;
    return ADVANCEABLE.includes(live) && live !== next;
  };
  let moved = false;
  try {
    if (typeof db.runTransaction === "function") {
      moved = await db.runTransaction(async (tx) => {
        if (!(await decide(await tx.get(reqRef)))) return false;
        tx.update(reqRef, { status: next });
        return true;
      });
    } else {
      moved = await decide(await reqRef.get());
      if (moved) await reqRef.update({ status: next });
    }
  } catch {
    moved = false;
  }
  if (!moved) return null;
  await db
    .collection("hotelRequestStatus")
    .doc(ref)
    .set({ status: next, updatedAt: new Date().toISOString() }, { merge: true })
    .catch(() => {});
  request.status = next;
  return next;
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
/** The last pull's attachment-backfill outcome, for /healthz — counts
 *  and an error CLASS only, never a vendor name, url or request id. */
const lastBackfill =
  { at: "", asked: 0, answered: 0, backfilled: 0, error: "" };
const backfillDiag = () => ({ ...lastBackfill });

/**
 * Vendors pulled concurrently. The pull used to run suppliers strictly
 * one at a time, so one slow sheet stretched the whole cycle — a vendor
 * whose Apps Script took 90 seconds delayed every other supplier's
 * quotes by 90 seconds. Three at once takes the slow sheet off the
 * critical path without stampeding Apps Script, which throttles
 * aggressive parallel callers with its transient HTML error page.
 */
const PULL_CONCURRENCY = 3;

/** Bounded-concurrency map; results land at their item's index. */
async function mapLimit(items, n, fn) {
  const out = new Array(items.length);
  let next = 0;
  const worker = async () => {
    while (next < items.length) {
      const i = next++;
      out[i] = await fn(items[i], i);
    }
  };
  await Promise.all(
    Array.from({ length: Math.min(n, items.length) }, () => worker()));
  return out;
}

/** Small stable hash for the legacy row-change short-circuit. */
function fingerprint(s) {
  let h = 0x811c9dc5;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h.toString(36);
}

async function pullQuotes(db, fetchImpl) {
  lastBackfill.at = new Date().toISOString();
  lastBackfill.asked = 0;
  lastBackfill.answered = 0;
  lastBackfill.backfilled = 0;
  lastBackfill.error = "";
  const settings = count("pull:settings",
    await db.doc("settings/integrations").get()).data() || {};
  const token = settings.sheetToken || "";
  const registry = await loadRegistry(db);
  const notifySettings = count("pull:notifications",
    await db.doc("settings/notifications").get()).data() || {};
  // The selling-price rule the DESK uses (settings/margins, with the
  // registry's Margin % folded in) — not a second copy of it. See
  // functions/margin.js for what happened when there were two.
  const margins = marginPolicy(count("pull:margins",
    await db.doc("settings/margins").get()).data(), registry);
  const rates = await currencyRates(db);

  // `vendors` with a fallback to the pre-rename `hotelVendors`, matching
  // request-fanout.js exactly. Pulling from a different collection than
  // we push to would answer requests from suppliers who never got them.
  let collection = "vendors";
  let snap = count("pull:vendors",
    await db.collection(collection).where("enabled", "==", true).get());
  if (snap.empty) {
    collection = "hotelVendors";
    snap = count("pull:vendors-legacy",
      await db.collection(collection).where("enabled", "==", true).get());
  }
  const vendors = snap.docs.map((d) => ({ id: d.id, ...d.data() }));

  // ── Campaign books ───────────────────────────────────────────────────
  // A campaign routed to its OWN spreadsheet collects every selected
  // supplier's rows there instead of in the vendors' normal sheets. That
  // book belongs to no vendor, so the loop above would never read it and
  // the promo quotes would sit in a sheet nobody pulls — the request
  // would look unanswered forever. Each campaign sheet is pulled once,
  // as a synthetic vendor; the row's own vendor columns say who quoted.
  try {
    const routes = count("pull:campaign-routing",
      await db.collection("campaignRouting").get());
    const seen = new Set(vendors.map((v) => String(v.sheetId || "")));
    for (const p of routes.docs) {
      const r = p.data() || {};
      const sheetId = String(r.sheetId || "");
      if (!sheetId || seen.has(sheetId)) continue;
      seen.add(sheetId);
      // The book belongs to no vendor, but its rows do. The service
      // tabs have no supplier column, so a quote can be attributed only
      // when the routing names ONE supplier — which, since a shared
      // book holds one row per request, is the only shape the fan-out
      // delivers into it (request-fanout.js, "a shared book holds one
      // row per request"). Attributed, the quote is filed under the
      // real vendor: the desk's Need booking and Payment received then
      // resolve a vendor record and a phone number, and the status
      // pushes reach the row through the campaign's sheet (quote-
      // outcome.js carries it). Filed under "campaign:<slug>" it was a
      // quote nobody could act on — "selected vendor has no sheet",
      // "vendor has no usable phone number" — on every campaign book.
      // Unattributable (an older routing naming several), it is filed
      // under the campaign as before, visibly, rather than guessed.
      const ids = Array.isArray(r.vendorIds) ? r.vendorIds.map(String) : [];
      const owner = ids.length === 1
        ? vendors.find((v) => v.id === ids[0]) : null;
      vendors.push(owner
        ? { ...owner, sheetId, campaignId: p.id, campaignBook: true }
        : {
          id: `campaign:${p.id}`,
          name: `Campaign — ${r.name || p.id}`,
          sheetId,
          campaignId: p.id,
          enabled: true,
        });
    }
  } catch { /* a campaign read failure must not stop vendor pulls */ }

  // ── The reference → request map, resolved LAZILY ────────────────────
  //
  // This used to load the last 500 requests on every pull, to build a
  // map that a typical pass then used two or three entries of. At the
  // admin's default five-minute cadence that is 288 scans a day; at 500
  // requests it is 144,000 document reads a day for a business that
  // receives a handful. It was the largest single reader in the system,
  // and it re-read the same documents every five minutes whether or not
  // a single supplier had touched their sheet.
  //
  // Now nothing is read until a vendor actually quotes, and then only
  // the request they quoted against. A quiet quarter of an hour costs
  // ZERO reads here. Memoised for the pass, so twelve vendors quoting
  // the same reference still resolve it once.
  //
  // `number` first because that is what the row carries and what the
  // fan-out stamps; `requestRef` is the fallback for older documents
  // that carried only that. Both are single-field equality queries, so
  // both use the automatic index — no composite to deploy.
  // The cache stores PROMISES, not values: with vendors pulled
  // concurrently, two of them resolving the same reference at the same
  // moment must share one lookup — and, more importantly, one OBJECT,
  // because the auto-send guard mutates the resolved request in memory
  // and the second vendor has to see that mutation.
  const requestCache = new Map();
  const requests = {
    resolve(ref) {
      const key = String(ref || "").trim().toUpperCase();
      if (!key) return Promise.resolve(null);
      if (!requestCache.has(key)) {
        requestCache.set(key, (async () => {
          for (const field of ["number", "requestRef"]) {
            const snap = count(`pull:request-by-${field}`, await db
              .collection("hotelRequests")
              .where(field, "==", key)
              .limit(1)
              .get()
              .catch(() => null));
            if (snap && !snap.empty) {
              const d = snap.docs[0];
              return { id: d.id, ...(d.data() || {}) };
            }
          }
          return null;
        })());
      }
      return requestCache.get(key);
    },
  };

  // Report entries land by vendor index so the report reads in the same
  // order whether the pull ran serially or three-at-a-time.
  const report = new Array(vendors.length);
  /** Requests that gained a quote this run, resolved once at the end. */
  const touched = new Map();
  /** Usable auto-send quotes seen this pass; judged after it. */
  const autoSendCandidates = [];

  await mapLimit(vendors, PULL_CONCURRENCY, async (v, vIdx) => {
    const gatewayMode = !!(v.sheetId && settings.gatewayUrl);
    const url = v.sheetWebhookUrl || "";
    if (!gatewayMode && !url) {
      report[vIdx] =
        { vendor: v.id, name: v.name || "", result: "not configured" };
      return;
    }
    try {
      let rows;
      let usedGateway = gatewayMode;
      if (gatewayMode) {
        try {
          rows = await gatewayReadQuotes(settings.gatewayUrl, token, v.sheetId);
        } catch (e) {
          // Unmigrated legacy sheet (derived sheetId, never allowSheet'd):
          // the Gateway refuses it with forbidden_sheet. Same atomic rule
          // as the fan-out — fall back to the legacy /exec reader until
          // the migration flips this answer.
          if (String(e).includes("forbidden_sheet") && url) {
            rows = await fetchRows(fetchImpl, url, token);
            usedGateway = false;
          } else {
            throw e;
          }
        }
      } else {
        rows = await fetchRows(fetchImpl, url, token);
      }
      // Legacy row-change short-circuit. Gateway mode already excludes
      // pulled rows sheet-side; the legacy reader hands back EVERY row
      // on every pull and each one costs a request lookup plus a quote
      // get+set — re-billed every cycle for rows nobody touched. If the
      // fetched rows are byte-identical to the last full pass, skip the
      // ingest. Time-bounded to 6 hours because two stamps are computed
      // at ingest time and must keep moving even on a frozen sheet:
      // quote expiry (`stale`) and the auto-send window.
      let rowsMarkToStamp = null;
      if (!usedGateway) {
        const mark =
          rows.length + ":" + fingerprint(JSON.stringify(rows));
        const markFresh = v.rowsMarkAt &&
          Date.now() - Date.parse(v.rowsMarkAt) < 6 * 3600_000;
        if (mark === v.rowsMark && markFresh) {
          await db.collection(collection).doc(v.id).update({
            lastSyncAt: new Date().toISOString(),
            lastError: "",
            tokenOk: true,
          }).catch(() => {});
          report[vIdx] = { vendor: v.id, name: v.name || "",
            result: "unchanged", rows: rows.length };
          return;
        }
        rowsMarkToStamp = mark;
      }
      let written = 0;
      let unmatched = 0;
      let incomplete = 0;
      const pulled = [];
      for (const row of rows) {
        const ref = clip(row.requestId).toUpperCase();
        if (!ref) continue;
        const request = await requests.resolve(ref);
        if (!request) {
          // A reference we do not recognise: a request that has since
          // been deleted, or a row the supplier typed by hand. Counted
          // and reported, never written — a quote against a request
          // that does not exist is not a quote.
          unmatched++;
          continue;
        }
        const quote = rowToQuote(row, v, ref);
        if (!quote) continue;
        if (row.__incomplete) {
          incomplete++;
          continue;
        }

        // §4.2 landed cost, one code path for both modes: the vendor's
        // raw rate is converted at the stored rate and the margin rule
        // for THIS vendor supplying THIS service produces the
        // customer-facing figure. Both are kept — `rate`/`ratePkr`
        // never appear on a customer document.
        const svcKey = (row.__tab && serviceForTab(row.__tab)) ||
          Object.keys(registry).find((k) =>
            registry[k].tab && request.service &&
            String(request.service).toLowerCase().includes(k.toLowerCase())) ||
          "hotel";
        const entry = registry[svcKey] || null;
        // Only overwrite these when the sync actually carried a value:
        // the legacy (non-Gateway) path has no columns for them, and a
        // merge-write of "" was silently blanking what a Gateway pull
        // had stored (audit defect: alternating sync paths lost data).
        const rb = clip(row.__rateBasis || "");
        const inc = clip(row.__inclusions || "");
        const exc = clip(row.__exclusions || "");
        if (rb) quote.rateBasis = rb;
        if (inc) quote.inclusions = inc;
        if (exc) quote.exclusions = exc;
        // The stored quote is read BEFORE the conversion: the desk's pick
        // and the stamps of an unchanged row live on it (design 3.3,
        // 3.4). Still one read per row.
        const quoteRef = db.collection("hotelQuotes").doc(`${v.id}_${ref}`);
        const beforeSnap = await quoteRef.get().catch(() => null);
        const before = beforeSnap && beforeSnap.exists
          ? (beforeSnap.data() || {}) : null;
        const { keepStored } = stampQuote(quote, before, v, rates);
        // The margin goes on the price base — the agency ROE after the
        // switch, the cost itself before it — and the customer's figure
        // is never below the cost.
        const priced = applyMargin(
          Number(quote.priceBasePkr) || Number(quote.ratePkr) || 0,
          resolveMargin(margins, { vendorId: v.id, serviceKey: svcKey }));
        quote.customerRatePkr =
          Math.max(priced.sellingPkr, Number(quote.ratePkr) || 0);
        // Quote expiry (§3a): stale N hours after Valid until passes.
        const validUntil = Date.parse(quote.validity || "");
        quote.stale = Number.isFinite(validUntil) &&
          Date.now() > validUntil +
            ((Number(settings.quoteExpiryHours) || 0) * 3600000);
        if (row.__tab) pulled.push({ tab: row.__tab, requestId: ref });

        // A supplier's screenshot, filed in the agency's Drive rather
        // than left as a link that will rot. The archive endpoint is
        // idempotent by filename, so re-pulling does not re-upload.
        if (quote.attachmentUrl) {
          const archived = await archiveAttachment(
            fetchImpl,
            settings.masterSheetWebhook || "",
            token,
            {
              url: quote.attachmentUrl,
              requestRef: ref,
              vendor: quote.vendorName || v.id,
              name: attachmentName(quote.attachmentUrl, v.id, ref),
            }
          );
          // The supplier's own link is kept whatever happens. A failed
          // archive must degrade to "the link we were given", never to
          // no attachment at all.
          if (archived) quote.archivedUrl = archived;
        }

        // Deterministic id (`quoteRef`, above): one quote per vendor per
        // request. A re-pull updates in place. Without this, every
        // quarter-hour would add another copy of the same offer to the
        // comparison screen.
        //
        // Dedupe key for "tell us when this vendor quotes": the same
        // filled row re-synced every fifteen minutes must notify ONCE.
        //
        // A Gateway row carries no response date, so respondedAt was
        // "now" on every read — harmless while markPulled stamped the
        // row and it was never read again, and a repeat every quarter-
        // hour when that stamp FAILED: the row came back, its "date"
        // was new, the key was new, the desk was told "Quote received"
        // again and the owner's WhatsApp was re-queued, until a stamp
        // landed. The first time we saw the answer is when it was
        // answered, and the key is the ANSWER — rate, availability,
        // validity, and the sheet's own date where it has one. Anything
        // else is the same row seen again.
        if (!clip(row.vendorResponseDate) && before && before.respondedAt) {
          quote.respondedAt = before.respondedAt;
        }
        const notifyKey = `${ref}|${clip(row.vendorResponseDate)}|` +
          `${quote.rate}|${quote.available}|${quote.validity}`;
        const alreadyNotified = !!before && before.notifiedKey === notifyKey;
        const toWrite = keepStored ? { ...quote } : quote;
        if (keepStored) {
          delete toWrite.currency;
          delete toWrite.currencyUsed;
          delete toWrite.currencySource;
        }
        await quoteRef.set(toWrite, { merge: true });
        written++;

        // The service's "Quotation received" pipeline switch (admin-
        // configured): off = the sheet import above still happened,
        // only the ping is withheld.
        const quotePingOn = !entry || entry.notifyQuote !== false;
        if (!alreadyNotified && quotePingOn &&
            shouldNotifyOnQuote(v, settings)) {
          // Staff ping, both channels the desk already watches. NO
          // customer PII — the vendor row never had any, and this body
          // is built only from it. Detailed by requirement (§5 of the
          // pipeline brief): whatever the sheet row said, the WhatsApp
          // says — the reader must not need to open the site to know
          // what was quoted.
          // eslint-disable-next-line global-require
          const { quotationNotifyMessage } = require("./wa-templates.js");
          const detail = quotationNotifyMessage(
            (entry && entry.name) || request.service || "", ref, quote);
          await queueStaffNotification(db, {
            // notifyKey already deduplicates a row re-synced every
            // fifteen minutes; carrying it into the id means a retry
            // updates the same notification too.
            key: `vendorquote_${v.id}_${ref}`,
            title: `Quote received — ${ref}`,
            body: detail,
            type: "quote",
            dept: "sales",
            byEmail: "vendor-pull",
          }).catch(() => {});
          // A second WhatsApp channel outside the matrix: it obeys the
          // same switches as the catalogue event it duplicates
          // (vendor.quote enabled, WhatsApp on, not muted), or the
          // owner switches "Supplier sent a quotation" off and keeps
          // receiving it here.
          if (settings.internalWhatsApp && quotePingAllowed(notifySettings)) {
            await db
              .collection("internalMessages")
              .doc(`quote_${v.id}_${ref}_${quote.rate}`)
              .set({
                to: String(settings.internalWhatsApp),
                body: detail,
                sent: false,
                at: new Date().toISOString(),
              })
              .catch(() => {});
          }
          await quoteRef
            .set({ notifiedKey: notifyKey }, { merge: true })
            .catch(() => {});
        }

        // ── Auto-send candidates (admin-armed per service, §11) ──────
        // The decision is taken AFTER the whole pass, not here: vendors
        // now run concurrently, and "the first usable quote" must mean
        // the same quote no matter how the workers interleave. The
        // static conditions are checked here; the one-shot guards are
        // judged in the post-pass phase below, in (vendor, row) order —
        // exactly the winner the old one-vendor-at-a-time loop chose.
        if (entry && entry.autoSendQuote === true &&
            quote.available && Number(quote.rate) > 0) {
          autoSendCandidates.push({
            ref, vIdx, seq: written, vendorId: v.id,
            quote, quoteRef, request,
            marginSource: priced.rule.source,
          });
        }

        // Which waiting status this request lands on is decided after the
        // whole run, not here — see advanceRequest. Vendor B's rows may
        // be in flight in a concurrent worker, so a decision taken while
        // processing vendor A is stale before it is written.
        touched.set(ref, request);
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
      // Stamp what was collected so the vendor SEES it arrived: their
      // row turns green with Status RECEIVED. This one write does more
      // for supplier trust than any amount of chasing.
      let stampError = "";
      if (usedGateway && pulled.length) {
        const stamp = await postGateway(settings.gatewayUrl, {
          token, action: "markPulled", sheetId: v.sheetId, items: pulled,
        });
        // The answer was discarded. A stamp that fails leaves the row
        // AWAITING VENDOR RESPONSE on the supplier's screen for a quote
        // the desk already has, and nothing anywhere said why. The
        // quotes stay — they are already written — and the failure is
        // recorded on the vendor and in the report, where Delivery
        // health reads it. A later success clears it.
        if (!stamp.ok || !stamp.parsed || stamp.parsed.ok !== true) {
          stampError = `markPulled ${stamp.status}: ` +
            String((stamp.parsed && stamp.parsed.error) || stamp.body || "")
              .slice(0, 160);
        }
      }

      // ── §6 Booking documents, same pass ────────────────────────────
      // Gateway sheets only: the booking block is part of the Gateway
      // contract, and the legacy /exec reader has no columns for it.
      // Failing here must not fail the quote pull that already
      // succeeded — a supplier's quotes are not lost because their
      // voucher upload had a bad minute.
      let bookings = 0;
      if (usedGateway) {
        try {
          const rowsB = await gatewayReadBookings(
            settings.gatewayUrl, token, v.sheetId);
          if (rowsB.length) {
            const b = await ingestBookings(db, {
              vendor: v, rows: rowsB, requests, settings, fetchImpl, token,
            });
            bookings = b.written;
            if (b.pulled.length) {
              await postGateway(settings.gatewayUrl, {
                token, action: "markBookingPulled", sheetId: v.sheetId,
                items: b.pulled,
              });
            }
          }
        } catch (e) {
          // Recorded, not raised. An older Gateway deployment answers
          // "unknown action: readBookings" until the owner re-publishes
          // it, and that must read as "this vendor's sheet is not
          // upgraded yet", not as a broken pull.
          await db.collection(collection).doc(v.id).update({
            lastBookingError: String(e.message || e).slice(0, 200),
          }).catch(() => {});
        }
      }
      // ── Late attachments, same pass ────────────────────────────────
      // "Pulled at" gates the quote read, so a screenshot the vendor
      // pastes AFTER submitting never re-surfaces on its own — the desk
      // shows "Supplier attachment — not filed yet" forever. Ask the
      // Gateway for JUST the attachment cell of the quotes this vendor
      // answered that we still hold empty (including ones stuck on the
      // floating-image marker, in case the supplier re-inserted the
      // image properly), and re-queue extraction when one appears.
      // Best-effort like the bookings block: an older Gateway answers
      // "unknown action" until the owner re-publishes v21, and that
      // must not fail the pull that already succeeded.
      let backfilled = 0;
      if (usedGateway) {
        try {
          const needy = [];
          const seenNeedy = new Set();
          // Convergence bound: only quotes synced in the last 14 days
          // are re-asked. Without it, every unfixable old quote (dead
          // link, never-attached screenshot) was re-queried on every
          // pull forever — 4 Firestore queries + a gateway scan per
          // vendor per 5 minutes, growing with history. A vendor who
          // fixes an OLDER row still heals it: the fix re-syncs the
          // row, which refreshes syncedAt back into the window.
          const staleCutoff =
            new Date(Date.now() - 14 * 24 * 3600_000).toISOString();
          const consider = (d) => {
            const q = d.data() || {};
            if (q.archivedUrl || !q.requestNumber) return;
            if (String(q.syncedAt || "") < staleCutoff) return;
            if (seenNeedy.has(d.id)) return;
            seenNeedy.add(d.id);
            needy.push(d);
          };
          for (const emptyMark of ["", "floating-image"]) {
            const snap = count("pull:attachment-backfill",
              await db.collection("hotelQuotes")
                .where("vendorId", "==", v.id)
                .where("attachmentUrl", "==", emptyMark)
                .limit(25).get());
            snap.docs.forEach(consider);
          }
          // Quotes whose extraction FAILED on a url that was never
          // archived: the v19-era gateway answered a transient content
          // url instead of filing the image, and those links died.
          // v21 files the in-cell image to Drive and answers the
          // durable link — different from the stored one, so the
          // change-guard below re-queues exactly once and then holds.
          // needs_review is included only while its fields are still
          // empty; a quote the desk typed into is never re-queued.
          const untyped = (m) => !m || Object.values(m).every(
            (x) => x === null || x === undefined || x === "");
          for (const st of ["failed", "needs_review"]) {
            const snap = count("pull:attachment-backfill",
              await db.collection("hotelQuotes")
                .where("vendorId", "==", v.id)
                .where("extractStatus", "==", st)
                .limit(25).get());
            for (const d of snap.docs) {
              const q = d.data() || {};
              if (st === "needs_review" && !untyped(q.ticket)) continue;
              consider(d);
            }
          }
          lastBackfill.at = new Date().toISOString();
          lastBackfill.asked += needy.length;
          if (needy.length) {
            const r = await postGateway(settings.gatewayUrl, {
              token, action: "readQuoteAttachments", sheetId: v.sheetId,
              requestIds: needy.slice(0, 50)
                .map((d) => d.data().requestNumber),
            });
            if (!r.ok) {
              lastBackfill.error =
                `gateway ${r.status}: ${String(r.body).slice(0, 80)}`;
            } else {
              const got = new Map((r.parsed.attachments || []).map((a) =>
                [String(a.requestId).toUpperCase(), String(a.url)]));
              lastBackfill.answered += got.size;
              for (const d of needy) {
                const q = d.data() || {};
                const found =
                  got.get(String(q.requestNumber).toUpperCase()) || "";
                // Only a CHANGE re-queues: writing the same floating
                // marker back every quarter-hour would re-run the
                // extractor forever on an image nobody has fixed yet.
                if (!found || found === q.attachmentUrl) continue;
                await d.ref.set(
                  { attachmentUrl: found, extractStatus: "" },
                  { merge: true });
                backfilled++;
                lastBackfill.backfilled++;
              }
            }
          }
        } catch (e) {
          // Best-effort — the pull result stands — but never invisible:
          // the class of failure is carried on /healthz (no PII).
          lastBackfill.error = String(e && e.message || e).slice(0, 120);
          console.error("attachment backfill failed",
            v.id, String(e).slice(0, 300));
        }
      }

      await db
        .collection(collection)
        .doc(v.id)
        // tokenOk: a successful authorised read IS the proof that this
        // sheet's SHARED_TOKEN matches — which is exactly what the
        // rotate flow needs a vendor to demonstrate before its ✗ clears.
        .update({
          lastSyncAt: new Date().toISOString(),
          lastError: "",
          tokenOk: true,
          // Why a collected row is still not green on the supplier's
          // sheet; empty once a stamp lands.
          lastStampError: stampError,
          // The row hash a legacy sheet's next pull compares against.
          ...(rowsMarkToStamp
            ? { rowsMark: rowsMarkToStamp,
                rowsMarkAt: new Date().toISOString() }
            : {}),
        })
        .catch(() => {});
      report[vIdx] = {
        vendor: v.id,
        name: v.name || "",
        result: "ok",
        written,
        unmatched,
        rows: rows.length,
        ...(incomplete ? { incomplete } : {}),
        ...(stampError ? { stampError } : {}),
        ...(bookings ? { bookings } : {}),
        ...(backfilled ? { attachmentsBackfilled: backfilled } : {}),
      };
    } catch (e) {
      const message = String(e.message || e).slice(0, 300);
      // A transport-level miss (status 0: abort, timeout, connection
      // reset) is OUR side of the wire flaking, not the supplier's
      // sheet breaking — Apps Script answers ~1 in 6 calls that way on
      // a bad minute, and stamping it as the vendor's lastError put
      // "AbortError" on a healthy supplier's row while Delivery health
      // said "Configured" for the same vendor. Only a CONFIRMED
      // failure (a real HTTP status, an error body) may claim the
      // vendor is broken; a transient is recorded as such and the next
      // scheduled pull retries it anyway.
      const transient = /\b0: AbortError|readQuotes 0:|fetch failed|network|ECONNRESET|ETIMEDOUT/i
        .test(message);
      await db
        .collection(collection)
        .doc(v.id)
        .update(transient
          ? { lastTransient: message,
              lastTransientAt: new Date().toISOString() }
          : { lastSyncAt: new Date().toISOString(), lastError: message })
        .catch(() => {});
      report[vIdx] = { vendor: v.id, name: v.name || "",
        result: transient ? `transient: ${message}` : `failed: ${message}` };
    }
  });

  // ── Auto-send (admin-armed per service, §11's explicit auto-approval
  // workflow) ──────────────────────────────────────────────────────────
  // The FIRST usable quote is approved and delivered without a desk
  // click: selecting it triggers the SAME selection listener the manual
  // approve uses — branded email + WhatsApp with the proforma PDF,
  // selling price only.
  //
  // Guards, in order of importance:
  //  - a request that already has a selection (or was auto-sent once,
  //    or holds a margin skip) is never touched again — one auto-send,
  //    ever;
  //  - a quote with no margin applied is NEVER sent: quoting a
  //    customer at vendor cost is a pricing error, so the skip is
  //    stamped on the request where the desk can see and fix it, and
  //    it blocks every later candidate exactly as the serial loop did.
  autoSendCandidates.sort((a, b) => a.vIdx - b.vIdx || a.seq - b.seq);
  for (const c of autoSendCandidates) {
    const { ref, vendorId, quote, quoteRef, request, marginSource } = c;
    if (request.selectedQuoteId || request.autoQuoteSentAt ||
        request.autoQuoteSkipped) continue;
    const selling = Number(quote.customerRatePkr) || 0;
    const cost = Number(quote.ratePkr) || 0;
    // The margin's base: the agency ROE figure after the switch.
    const base = Number(quote.priceBasePkr) || cost;
    // No rupee cost — the currency is unknown, or there is no rate for
    // it: this candidate is skipped and nothing is written on the
    // request, so a priced quote from a later supplier can still go.
    // Not a hold: `autoQuoteSkipped` would block the request for good.
    if (cost <= 0) continue;
    if (selling <= base) {
      await db.collection("hotelRequests").doc(request.id).set({
        autoQuoteSkipped: "auto-send held — no margin configured " +
          "for this service. Set a margin rule (Procurement Desk → " +
          "Margins) or Margin % in the Services registry, then " +
          "approve manually or clear this note.",
      }, { merge: true }).catch(() => {});
      request.autoQuoteSkipped = true;
    } else {
      const quoteId = `${vendorId}_${ref}`;
      await quoteRef.set({ status: "approved" }, { merge: true })
        .catch(() => {});
      // Supplier cost and margin go in the PRIVATE subcollection, not
      // on the request: firestore.rules lets the customer read their own
      // hotelRequests document, and subcollections do not inherit that.
      // `sellingPkr` stays on the parent — it is what the customer is
      // being asked to pay, and the public mirror already carries it.
      const code = String(quote.currencyUsed || quote.currency || "")
        .trim().toUpperCase();
      const foreign = !!code && code !== "PKR";
      await db.collection("hotelRequests").doc(request.id)
        .collection("private").doc("costing").set({
          costPkr: cost,
          marginPkr: selling - cost,
          marginSource: `auto-send (${marginSource || "margin rule"})`,
          at: new Date().toISOString(),
          // Decision 7, for the bill and the books later (design 9): the
          // rate cushion inside the margin, and the supplier's own
          // figure with the table and rates it was converted at.
          cushionPkr: base - cost,
          currency: code,
          amountFx: Number(quote.rate) || 0,
          ...(foreign && quote.fxTable ? { fxTable: quote.fxTable } : {}),
          ...(Number(quote.fxMarket) > 0
            ? { fxMarket: Number(quote.fxMarket) } : {}),
          ...(Number(quote.fxRoe) > 0 ? { fxRoe: Number(quote.fxRoe) } : {}),
        }, { merge: true }).catch(() => {});
      await db.collection("hotelRequests").doc(request.id).set({
        selectedQuoteId: quoteId,
        status: "RATE_SELECTED",
        sellingPkr: selling,
        autoQuoteSentAt: new Date().toISOString(),
      }, { merge: true }).catch(() => {});
      await db.collection("hotelRequestStatus").doc(ref).set({
        status: "RATE_SELECTED",
        tentativeRatePkr: selling,
        updatedAt: new Date().toISOString(),
      }, { merge: true }).catch(() => {});
      request.selectedQuoteId = quoteId;
      request.status = "RATE_SELECTED";
    }
  }

  const advanced = [];
  for (const [ref, request] of touched) {
    const to = await advanceRequest(db, ref, request);
    if (to) advanced.push({ ref, status: to });
  }

  return { collection, vendors: report, advanced };
}

module.exports = {
  pullQuotes, rowToQuote, isAvailable, toAmount, MAX_ROWS, backfillDiag,
  archiveAttachment, attachmentName, advanceRequest, ADVANCEABLE,
  ingestBookings, gatewayReadBookings,
};
