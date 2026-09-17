/**
 * The vendor-sheet contract, as data: tabs, columns, and which block each
 * column belongs to. ONE sheet per vendor, one TAB per service — the §1
 * decision — and this file is the single JS source of truth for it. The
 * Gateway Apps Script (tool/sheets/mavensfly-gateway.gs) carries a copy
 * of the same tables because Apps Script cannot require(); if you edit
 * here, edit there.
 *
 * Block A (REQUEST) is written by MavensFly and locked in the sheet.
 * Block B (YOUR QUOTE) is identical on every tab — that identity is what
 * keeps the pull logic to a single code path regardless of service.
 * Block C (SYSTEM) is written by the pull and hidden from the vendor.
 *
 * Headers are matched BY NAME, never by index, at both ends. Adding a
 * column must never break an older sheet.
 */

// "Last updated" is stamped by the Gateway ONLY when an existing row is
// refreshed in place — "Sent On" stays the original send time, which is
// what a vendor reasonably reads it as. A fresh append leaves it blank.
// "Campaign" sits beside "Service", never inside it: a request from a
// promotional landing page is still an air ticket, and the campaign it
// arrived through is a separate fact. Mirrors the Gateway.
const COMMON_REQUEST_COLUMNS = ["Request ID", "Sent On", "Reply By", "Service",
  "Campaign", "Last updated"];

/** Tab name + Block-A service columns, per canonical service key. */
// Every tab carries "Special requests" — the customer's own words.
//
// Only Hotels had one. The public campaign forms all ask a `notes`
// question ("anything else we should know"), and no builder read it, so
// for seven of the eight services the one field where a customer says
// what they actually want reached no supplier on the Gateway at all. It
// rode only the legacy /exec row, which is the path being retired.
// Appended last on each tab, which is the additive case the Gateway's
// header handling is built for: a column laid on by NAME never shifts
// an existing one, and an owner's reordered sheet keeps its layout.
const SERVICE_TABS = {
  hotel: {
    tab: "Hotels",
    columns: ["City", "Area / Hotel name", "Check-in", "Check-out", "Nights",
      "Rooms", "Room type", "Adults", "Children", "Meal plan", "Star rating",
      "Distance from Haram", "Special requests"],
  },
  flight: {
    tab: "Air Tickets",
    columns: ["Route (From → To)", "Trip type", "Depart date", "Return date",
      "Adults", "Children", "Infants", "Cabin", "Preferred airline",
      "Baggage", "Refundable?", "Special requests"],
  },
  transport: {
    tab: "Transport",
    columns: ["City / Sector", "Route", "Vehicle type", "Pax", "Pickup date",
      "Pickup time", "Days", "Ziyarat included?", "Special requests"],
  },
  umrah: {
    tab: "Umrah",
    columns: ["Departure city", "Travel dates", "Package tier",
      "Nights Makkah",
      "Nights Madinah", "Hotel category", "Adults", "Children", "Infants",
      "Visa needed?", "Transport needed?", "Meal plan",
      "Special requests"],
  },
  hajj: {
    tab: "Hajj",
    columns: ["Season / Year", "Travel dates", "Package tier", "Pax",
      "Nights Makkah",
      "Nights Madinah", "Mina/Arafat category", "Hotel category",
      "Maktab preference", "Special requests"],
  },
  visa: {
    tab: "Visas",
    columns: ["Country", "Travel date", "Visa type",
      "Applicant nationality", "Pax",
      "Entry type", "Stay duration", "Processing speed", "Documents ready?",
      "Special requests"],
  },
  tour: {
    tab: "Tours",
    columns: ["Destination(s)", "Package or custom", "Nights",
      "Travel dates", "Adults",
      "Children", "Hotel category", "Meals", "Transfers", "Sightseeing",
      "Visa included?", "Special requests"],
  },
  groupTicket: {
    tab: "Group Tickets",
    columns: ["Route", "Airline", "Depart date", "Return date", "Seats",
      "Cabin", "Fare type", "Baggage", "Deposit terms",
      "Name-change policy", "Names deadline", "Special requests"],
  },
};

/**
 * Block B — identical on every tab. The vendor's columns.
 *
 * Three rates, not one, because a request carries Adults, Children and
 * Infants separately and airlines price all three differently. One cell
 * for three prices meant every supplier picked a different convention —
 * one wrote the adult fare, another a blend, another the total — and the
 * desk compared those against each other as if they meant the same
 * thing. See QUOTE_COLUMNS in tool/sheets/mavensfly-gateway.gs, which
 * this mirrors.
 *
 * "Total quoted" is written by the Gateway and locked: it is what the
 * desk compares on and applies margin to, and a figure both sides can
 * edit is a figure neither can trust.
 */
const QUOTE_COLUMNS = ["Available", "Adult rate", "Child rate",
  "Infant rate", "Currency", "Rate basis", "Total quoted",
  "Valid until", "Inclusions", "Exclusions", "Notes", "Attachment link",
  "Submitted"];

/** The rate cells, in passenger order. */
const RATE_COLUMNS = ["Adult rate", "Child rate", "Infant rate"];

/**
 * The tabs where "Total quoted" is actually computed — mirrors
 * PAX_COLUMNS in tool/sheets/mavensfly-gateway.gs.
 *
 * A total across passenger types only means something where the rates
 * ARE per passenger. A hotel is quoted per room per night and transport
 * per vehicle; multiplying either by a head count produces a confident
 * wrong number, so those tabs compute nothing and are read exactly as
 * they were before the split.
 */
const TOTALLED_TABS = ["Air Tickets", "Umrah", "Hajj", "Visas", "Tours",
  "Group Tickets"];

/**
 * Block B2 — THE BOOKING (§6). Vendor-editable, like Block B.
 *
 * A supplier who has been asked to hold a reservation had nowhere to put
 * the thing that proves they did. The booking reference went into
 * "Notes" if it went anywhere, and the confirmation PDF arrived on
 * WhatsApp — outside the record, unsearchable, and lost the moment
 * someone's phone was replaced.
 *
 * "Booking document" accepts three things, because vendors do all
 * three: a pasted link (Drive, WeTransfer, an airline's retrieve-booking
 * URL), a hyperlink on text, and a screenshot pasted straight into the
 * cell — the same cell-image extraction the quote attachment already
 * uses. Nothing here asks the vendor to retype what the document
 * already says; that is §7's job.
 */
const BOOKING_COLUMNS = ["Booking ref", "Booking document", "Booking notes",
  "Booking submitted"];

/** Block C — the pull's columns. Locked and hidden. */
// Hidden, locked, ours. "Rate model" records which pricing contract a
// ROW was written under: after the per-passenger split, a blank "Total
// quoted" means "not finished quoting" on a new row and "the column did
// not exist" on an old one, and nothing visible tells them apart.
const SYSTEM_COLUMNS = ["Status", "Pulled at", "Row hash",
  "Booking pulled at", "Rate model"];

/** Every header a given service's tab carries, in order. */
function headersFor(serviceKey) {
  const svc = SERVICE_TABS[serviceKey];
  if (!svc) return null;
  return [...COMMON_REQUEST_COLUMNS, ...svc.columns,
    ...QUOTE_COLUMNS, ...BOOKING_COLUMNS, ...SYSTEM_COLUMNS];
}

/** Tab display name → canonical service key. */
function serviceForTab(tabName) {
  for (const [key, v] of Object.entries(SERVICE_TABS)) {
    if (v.tab === String(tabName)) return key;
  }
  return null;
}

module.exports = {
  COMMON_REQUEST_COLUMNS, SERVICE_TABS, QUOTE_COLUMNS, BOOKING_COLUMNS,
  SYSTEM_COLUMNS, RATE_COLUMNS, TOTALLED_TABS, headersFor,
  serviceForTab,
};
