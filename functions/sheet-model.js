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
const COMMON_REQUEST_COLUMNS = ["Request ID", "Sent On", "Reply By", "Service",
  "Last updated"];

/** Tab name + Block-A service columns, per canonical service key. */
const SERVICE_TABS = {
  hotel: {
    tab: "Hotels",
    columns: ["City", "Area / Hotel name", "Check-in", "Check-out", "Nights",
      "Rooms", "Room type", "Adults", "Children", "Meal plan", "Star rating",
      "Distance from Haram"],
  },
  flight: {
    tab: "Air Tickets",
    columns: ["Route (From → To)", "Trip type", "Depart date", "Return date",
      "Adults", "Children", "Infants", "Cabin", "Preferred airline",
      "Baggage", "Refundable?"],
  },
  transport: {
    tab: "Transport",
    columns: ["City / Sector", "Route", "Vehicle type", "Pax", "Pickup date",
      "Pickup time", "Days", "Ziyarat included?"],
  },
  umrah: {
    tab: "Umrah",
    columns: ["Departure city", "Travel dates", "Nights Makkah",
      "Nights Madinah", "Hotel category", "Adults", "Children",
      "Visa needed?", "Transport needed?", "Meal plan"],
  },
  hajj: {
    tab: "Hajj",
    columns: ["Season / Year", "Package tier", "Pax", "Nights Makkah",
      "Nights Madinah", "Mina/Arafat category", "Hotel category",
      "Maktab preference"],
  },
  visa: {
    tab: "Visas",
    columns: ["Country", "Visa type", "Applicant nationality", "Pax",
      "Entry type", "Stay duration", "Processing speed", "Documents ready?"],
  },
  tour: {
    tab: "Tours",
    columns: ["Destination(s)", "Nights", "Travel dates", "Adults",
      "Children", "Hotel category", "Meals", "Transfers", "Sightseeing",
      "Visa included?"],
  },
  groupTicket: {
    tab: "Group Tickets",
    columns: ["Route", "Airline", "Depart date", "Return date", "Seats",
      "Cabin", "Baggage", "Deposit terms", "Name-change policy",
      "Names deadline"],
  },
};

/** Block B — identical on every tab. The vendor's columns. */
const QUOTE_COLUMNS = ["Available", "Rate", "Currency", "Rate basis",
  "Valid until", "Inclusions", "Exclusions", "Notes", "Attachment link",
  "Submitted"];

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
const SYSTEM_COLUMNS = ["Status", "Pulled at", "Row hash", "Booking pulled at"];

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
  SYSTEM_COLUMNS, headersFor, serviceForTab,
};
