// "Mavens Fly — Central Leads": the INTERNAL master lead sheet.
//
// ── WHAT THIS IS, AND WHAT IT IS NOT ───────────────────────────────────
//
// One Gateway-managed spreadsheet in the owner's Drive that receives a
// row for EVERY lead the business takes in — website request, campaign
// form, desk-raised, imported Meta lead — whatever the service, and
// regardless of whether any vendor was involved. It is the office's
// master register.
//
// It is NOT a vendor sheet. Vendor rows deliberately carry no customer
// identity (see sheetRow in request-fanout.js and the incident that
// rule comes from); THIS sheet is the opposite — it exists to hold the
// customer alongside the requirement, and therefore must NEVER be
// shared with any supplier. The Gateway refuses to append central rows
// to any sheet other than the one registered as central, so a
// mis-pasted vendor sheet id cannot receive a customer book.
//
// ── ONE ROW PER MASTER REQUEST NUMBER ──────────────────────────────────
//
// The append is idempotent on Request Number (§11 of the brief): a
// request delivered to three vendor sheets, retried twice, and touched
// by the desk still occupies exactly one central row. Status columns
// are refreshed in place by updateCentralLeads; Internal Remarks is
// never machine-written after append — that column belongs to the team.
"use strict";

/** The column contract. tool/sheets/mavensfly-gateway.gs carries the
 *  same list (CENTRAL_COLUMNS) — tool/rules/centrallead.test.mjs pins
 *  the two against each other, byte for byte. */
const { dateCell } = require("./vendor-row.js");

const CENTRAL_COLUMNS = [
  "Request Number", "Date & Time", "Customer Name", "Phone", "Email",
  "Customer City", "Service", "Service Detail", "Source", "Campaign",
  "Origin", "Destination", "Country", "Travel Date", "Return Date",
  "Check-in", "Check-out", "Adults", "Children", "Infants",
  "Requirements", "Notes", "Documents", "Status", "Assigned Department",
  "Assigned To", "Quotation Status", "Booking Status", "Payment Status",
  "Last Updated", "Internal Remarks",
];

/** Columns updateCentralLeads may rewrite on an existing row. Everything
 *  else — above all Internal Remarks — is append-once, team-owned. */
const CENTRAL_STATUS_COLUMNS = [
  "Status", "Assigned Department", "Assigned To", "Quotation Status",
  "Booking Status", "Payment Status", "Last Updated",
];

const clip = (v) => {
  const s = v === null || v === undefined ? "" : String(v);
  // A data URI is a customer's document, not a cell value — and at
  // hundreds of KB it would take the whole row down with it.
  if (s.startsWith("data:")) return "";
  return s.length > 300 ? `${s.slice(0, 300)}…` : s;
};

/** ISO timestamp → the office's clock (PKT, UTC+5), as a display
 *  string — sheets get display strings, never typed values that the
 *  spreadsheet's locale can re-render into "17 aug." (the D5 lesson). */
function pktDisplay(iso) {
  const ms = Date.parse(iso);
  if (!Number.isFinite(ms)) return clip(iso);
  const d = new Date(ms + 5 * 3600 * 1000);
  const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug",
    "Sep", "Oct", "Nov", "Dec"];
  const hh = d.getUTCHours(), mm = String(d.getUTCMinutes()).padStart(2, "0");
  const h12 = hh % 12 === 0 ? 12 : hh % 12;
  return `${d.getUTCDate()} ${months[d.getUTCMonth()]} ` +
    `${d.getUTCFullYear()}, ${h12}:${mm} ${hh < 12 ? "AM" : "PM"}`;
}

// Detail fields that are internal machinery or documents, never a
// requirement a person needs to read on the register.
const SKIP_DETAIL_KEYS = new Set([
  "fanout", "timeline", "routing", "centralLead", "passports",
  "receiptUrl", "requestRef", "number", "status", "createdAt",
  "importedAt", "updatedAt", "sheetRowKey", "sheetConnectionId",
  "customerName", "name", "fullName", "phone", "whatsapp", "mobile",
  "email", "source", "campaign", "campaignId", "details", "handled",
  "paymentStatus", "docsStatus", "assignedTo", "dept",
]);

function flatRequirements(d) {
  const parts = [];
  const walk = (obj) => {
    for (const [k, v] of Object.entries(obj || {})) {
      if (SKIP_DETAIL_KEYS.has(k)) continue;
      if (v === null || v === undefined || v === "") continue;
      if (typeof v === "object") {
        if (k === "formAnswers") walk(v);
        continue;
      }
      const text = clip(v);
      if (text !== "") parts.push(`${k}: ${text}`);
    }
  };
  walk(d);
  // details holds the desk intake's structured fields — same treatment.
  if (d && typeof d.details === "object") walk(d.details);
  return parts.join(" | ").slice(0, 4000);
}

/**
 * The central row for one normalised request (the `normalise` output of
 * request-fanout.js), as a {column: value} map — the Gateway lays it
 * onto its headers by name, so adding a column later cannot silently
 * shift every value one cell to the left.
 */
function centralRow(req, { documents = 0, now = () => new Date() } = {}) {
  const d = req.details || {};
  const svcDetail = d.serviceType || d.hotelName || d.packageTitle ||
    req.title || "";
  return {
    "Request Number": clip(req.number),
    "Date & Time": pktDisplay(d.createdAt || req.at),
    "Customer Name": clip(req.customer.name),
    "Phone": clip(req.customer.phone),
    "Email": clip(req.customer.email),
    "Customer City": clip(req.customer.city),
    "Service": clip(req.service),
    "Service Detail": clip(svcDetail),
    "Source": clip(req.source),
    "Campaign": clip(req.campaign || req.campaignId),
    "Origin": clip(d.departureCity || d.origin || ""),
    "Destination": clip(d.destination || d.city || d.country || ""),
    "Country": clip(d.country || ""),
    // Calendar dates, on the Pakistan calendar — the forms store a
    // picked date as local midnight in UTC (12 Aug → 2026-08-11T19:00Z),
    // and the raw instant named the previous day on the owner's
    // register. The vendor row has made this conversion since the
    // audit found MF-REQ-20260812-0002 departing on the 11th.
    "Travel Date": dateCell(d.travelDate || d.checkIn || d.date || ""),
    "Return Date": dateCell(d.returnDate || d.checkOut || ""),
    "Check-in": dateCell(d.checkIn || ""),
    "Check-out": dateCell(d.checkOut || ""),
    "Adults": clip(d.adults ?? ""),
    "Children": clip(d.children ?? ""),
    "Infants": clip(d.infants ?? ""),
    "Requirements": flatRequirements(d),
    "Notes": clip(d.notes || d.message || ""),
    "Documents": documents > 0 ? `${documents} attached` : "",
    "Status": clip(d.status || "new"),
    "Assigned Department": clip(d.dept || ""),
    "Assigned To": clip(d.assignedTo || ""),
    "Quotation Status": "",
    "Booking Status": "",
    "Payment Status": clip(d.paymentStatus || ""),
    "Last Updated": pktDisplay(now().toISOString()),
    "Internal Remarks": "",
  };
}

/**
 * Append this request's master row, through the Gateway. Never throws:
 * the central register must never take a customer submission down with
 * it — a failure is RETURNED so the caller can record it visibly.
 */
async function appendCentralLead(settings, req, extra, { postGateway }) {
  const sheetId = settings.centralLeadsSheetId || "";
  if (!sheetId || settings.centralLeadsEnabled === false) {
    return { skipped: "not configured" };
  }
  try {
    const r = await postGateway(settings.gatewayUrl, {
      token: settings.sheetToken || "",
      action: "appendCentralLead",
      sheetId,
      row: centralRow(req, extra),
    });
    if (!r.ok || !r.parsed || r.parsed.ok !== true) {
      return { error: String((r.parsed && r.parsed.error) || r.body ||
        "gateway unreachable").slice(0, 300) };
    }
    return { ok: true, duplicate: r.parsed.duplicate === true };
  } catch (e) {
    return { error: String(e).slice(0, 300) };
  }
}

module.exports = { CENTRAL_COLUMNS, CENTRAL_STATUS_COLUMNS, centralRow,
  appendCentralLead, pktDisplay, flatRequirements };
