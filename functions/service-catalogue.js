/**
 * The company service catalogue: what Sales may sell, at which rates.
 *
 * Stored in `serviceCatalogue`, which no Firestore rule opens: only the
 * API server reads and writes it, behind the `rates.*` permissions.
 *
 * One document per service. `live` is what Sales sees; `draft` is the
 * working copy. A draft goes draft > submitted > approved > published;
 * publishing copies it to `live`, raises `version` and keeps the old
 * `live` under `versions`, so a replaced rate is never sold by accident.
 */
const crypto = require("crypto");

const CATEGORIES = [
  ["umrahVisa", "Umrah Visa Packages"],
  ["umrahPackage", "Umrah Packages"],
  ["hotelRates", "Hotel Rates"],
  ["transportRates", "Transport Rates"],
  ["makkahHotels", "Makkah Hotels"],
  ["madinahHotels", "Madinah Hotels"],
  ["ziyarat", "Ziyarat Services"],
  ["intlHotels", "International Hotel Reservations"],
  ["airTickets", "Domestic and International Air Tickets"],
  ["groupTickets", "Group Tickets"],
  ["airlineDeals", "Airline Group Deals"],
  ["individualTicketing", "Individual Ticketing"],
  ["intlTours", "International Tours"],
  ["northernTours", "Northern Areas Tours"],
  ["visitVisa", "Visit Visa Services"],
  ["specialOffers", "Special Offers"],
  ["promoPackages", "Promotional Packages"],
  ["other", "Other Travel Services"],
];
const CATEGORY_IDS = CATEGORIES.map((c) => c[0]);
const AVAILABILITY = ["available", "limited", "onRequest", "soldOut"];
const CURRENCIES = ["PKR", "SAR", "USD", "AED", "EUR", "GBP"];
const MAX_FILE_BYTES = 700 * 1024;
const MAX_FILES = 8;
const FILE_MIMES = ["application/pdf", "image/jpeg", "image/png",
  "image/webp"];

const OFFER_FIELDS = [["airline", 60], ["sector", 80], ["departDate", 10],
  ["returnDate", 10], ["seats", 6], ["ticketDeadline", 10],
  ["conditions", 600]];
const SOURCING_FIELDS = [["vendorName", 100], ["vendorSourcedBy", 80],
  ["negotiatedBy", 80], ["netCost", 60], ["remarks", 400]];
/** What a Sales department admin may do without a ticked permission. */
const SALES_ADMIN_PERMS = ["rates.add", "rates.edit", "rates.upload",
  "rates.submit"];

const PERMS = ["rates.view", "rates.add", "rates.edit", "rates.upload",
  "rates.submit", "rates.approve", "rates.publish", "rates.archive"];
/** Whoever holds one of these sees drafts as well as published rates. */
const DESK_PERMS = PERMS.filter((p) => p !== "rates.view");

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);

function isoDate(v) {
  const s = clip(v, 10);
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  if (!m) return "";
  const d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3]));
  return d.getUTCFullYear() === +m[1] && d.getUTCMonth() === +m[2] - 1 &&
    d.getUTCDate() === +m[3] ? s : "";
}

function lines(v, max, len) {
  const list = Array.isArray(v) ? v : String(v || "").split("\n");
  return list.map((x) => clip(x, len)).filter(Boolean).slice(0, max);
}

/** Cleans what the form sent, or says what is wrong with it. */
function validateContent(body) {
  const b = body || {};
  const category = clip(b.category, 40);
  if (!CATEGORY_IDS.includes(category)) {
    return { ok: false, error: "Choose the service category." };
  }
  const name = clip(b.name, 120);
  if (name.length < 3) {
    return { ok: false, error: "Give the service a name." };
  }
  const validFrom = clip(b.validFrom, 10) ? isoDate(b.validFrom) : "";
  const validTo = clip(b.validTo, 10) ? isoDate(b.validTo) : "";
  if ((clip(b.validFrom, 10) && !validFrom) ||
      (clip(b.validTo, 10) && !validTo)) {
    return { ok: false, error: "The validity dates are not real dates." };
  }
  if (validFrom && validTo && validTo < validFrom) {
    return { ok: false, error: "Valid to is before valid from." };
  }
  const rates = [];
  const rawRates = Array.isArray(b.rates) ? b.rates.slice(0, 40) : [];
  for (let i = 0; i < rawRates.length; i++) {
    const r = rawRates[i] || {};
    const label = clip(r.label, 80);
    const amount = Number(r.amount);
    if (!label && !r.amount) continue;
    if (!label) return { ok: false, error: `Rate ${i + 1} has no label.` };
    if (!Number.isFinite(amount) || amount < 0 || amount > 1e10) {
      return { ok: false, error: `Rate "${label}" has no valid amount.` };
    }
    const currency = clip(r.currency, 3).toUpperCase() || "PKR";
    if (!CURRENCIES.includes(currency)) {
      return { ok: false, error: `Rate "${label}": unknown currency.` };
    }
    rates.push({ label, amount: Math.round(amount * 100) / 100, currency,
      unit: clip(r.unit, 40) });
  }
  const availability = AVAILABILITY.includes(b.availability)
    ? b.availability : "available";
  // A group ticket or an offer in its own fields, shown to Sales.
  const o = b.offer && typeof b.offer === "object" ? b.offer : {};
  const offer = {};
  for (const [k, n] of OFFER_FIELDS) {
    const v = /Date$|Deadline$/.test(k) ? isoDate(o[k]) : clip(o[k], n);
    if (clip(o[k], 10) && /Date$|Deadline$/.test(k) && !v) {
      return { ok: false, error: "A group ticket date is not a real date." };
    }
    if (v) offer[k] = v;
  }
  if (offer.departDate && offer.returnDate &&
      offer.returnDate < offer.departDate) {
    return { ok: false, error: "The return date is before the departure." };
  }
  // Who the vendor is and who brought the offer: never shown to Sales.
  const s = b.sourcing && typeof b.sourcing === "object" ? b.sourcing : {};
  const sourcing = {};
  for (const [k, n] of SOURCING_FIELDS) {
    const v = clip(s[k], n);
    if (v) sourcing[k] = v;
  }
  return { ok: true, content: {
    category, name, offer, sourcing,
    destination: clip(b.destination, 80),
    description: clip(b.description, 2000),
    sellingDetails: clip(b.sellingDetails, 2000),
    rates, validFrom, validTo,
    inclusions: lines(b.inclusions, 30, 160),
    exclusions: lines(b.exclusions, 30, 160),
    terms: clip(b.terms, 3000),
    instructions: clip(b.instructions, 1500),
    availability,
  } };
}

/** Checks one upload; returns the stored record and its data URI. */
function validateFile(body) {
  const b = body || {};
  const name = clip(b.fileName, 120).replace(/[\\/]/g, "_");
  const dataUri = String(b.dataUri || "");
  const m = /^data:([a-z0-9.+/-]+);base64,([A-Za-z0-9+/=]+)$/.exec(dataUri);
  if (!name || !m) return { ok: false, error: "Choose a file to upload." };
  if (!FILE_MIMES.includes(m[1])) {
    return { ok: false, error: "Only PDF, JPG, PNG and WEBP files." };
  }
  const size = Math.floor(m[2].length * 3 / 4);
  if (size > MAX_FILE_BYTES) {
    return { ok: false, error:
      "The file is larger than 700 KB. Compress it and upload again." };
  }
  return { ok: true, dataUri, file: {
    id: crypto.randomBytes(9).toString("hex"), name, mime: m[1], size,
    kind: clip(b.kind, 20) === "image" || m[1] !== "application/pdf"
      ? "image" : "pdf",
  } };
}

/**
 * The next draft status for an action, or an error. `can` answers
 * whether the caller holds a permission.
 */
function transition(doc, action, can) {
  const st = (doc.draft && doc.draftStatus) || "none";
  const deny = { ok: false, status: 403,
    error: "Your account is not allowed to do this." };
  const bad = (error) => ({ ok: false, status: 400, error });
  switch (action) {
    case "submit":
      if (!can("rates.submit")) return deny;
      if (st !== "draft" && st !== "returned") {
        return bad("Only a draft can be sent for approval.");
      }
      return { ok: true, draftStatus: "submitted", what: "Sent for approval" };
    case "approve":
      if (!can("rates.approve")) return deny;
      if (st !== "submitted") return bad("Nothing is waiting for approval.");
      return { ok: true, draftStatus: "approved", what: "Approved" };
    case "return":
      if (!can("rates.approve")) return deny;
      if (st !== "submitted" && st !== "approved") {
        return bad("Nothing to send back.");
      }
      return { ok: true, draftStatus: "returned", what: "Sent back" };
    case "publish":
      if (!can("rates.publish")) return deny;
      // The Website department publishes its own work: no approval
      // step in between (owner decision 2026-12-14).
      if (st === "none") return bad("There is no new version to publish.");
      return { ok: true, publish: true, what: "Published" };
    case "archive":
      if (!can("rates.archive")) return deny;
      if (doc.archived) return bad("Already archived.");
      return { ok: true, archived: true, what: "Archived" };
    case "restore":
      if (!can("rates.archive")) return deny;
      if (!doc.archived) return bad("Not archived.");
      return { ok: true, archived: false, what: "Restored" };
    default:
      return bad("Unknown action.");
  }
}

/** Whether a published rate may be sold on `today` (yyyy-MM-dd). */
function saleState(live, today) {
  if (!live) return "unpublished";
  if (live.validTo && live.validTo < today) return "expired";
  if (live.validFrom && live.validFrom > today) return "upcoming";
  return "current";
}

/**
 * What a Sales login receives: published content only, no drafts, and
 * nothing of the vendor or who sourced it unless [sourcing] is true
 * (the rate desk, Accounts and the CEO).
 */
function publicView(id, doc, today, { sourcing = false } = {}) {
  const live = doc.live || null;
  if (!live || doc.archived) return null;
  return {
    id, ...live,
    sourcing: sourcing ? (live.sourcing || {}) : {},
    createdAt: doc.createdAt || "",
    version: doc.version || 1,
    publishedAt: doc.publishedAt || "",
    publishedBy: doc.publishedBy || "",
    postedBy: doc.createdByName || doc.createdBy || "",
    sourceDept: doc.sourceDept || "",
    updatedAt: doc.publishedAt || doc.updatedAt || "",
    state: saleState(live, today),
    archived: false,
  };
}

/** What a rate desk receives: the published copy and the working copy. */
function deskView(id, doc, today) {
  const pub = doc.live ? publicView(id, { ...doc, archived: false }, today)
    : null;
  return {
    id,
    live: pub,
    draft: doc.draft || null,
    draftStatus: doc.draft ? (doc.draftStatus || "draft") : "none",
    returnNote: doc.returnNote || "",
    archived: doc.archived === true,
    version: doc.version || 0,
    createdBy: doc.createdBy || "",
    postedBy: doc.createdByName || doc.createdBy || "",
    sourceDept: doc.sourceDept || "",
    updatedAt: doc.updatedAt || "",
    updatedBy: doc.updatedBy || "",
    history: (doc.history || []).slice(-40),
  };
}

function historyEntry(what, by, at, note) {
  return { what, by, at, ...(note ? { note: clip(note, 300) } : {}) };
}

module.exports = {
  SALES_ADMIN_PERMS, CATEGORIES, CATEGORY_IDS, AVAILABILITY, CURRENCIES, PERMS, DESK_PERMS,
  MAX_FILE_BYTES, MAX_FILES, validateContent, validateFile, transition,
  saleState, publicView, deskView, historyEntry, clip,
};
