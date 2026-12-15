/**
 * The brochure library of the Service Catalogue: PDFs, posters and
 * pictures that Sales downloads and sends to customers and agents.
 *
 * Uploaded by the CEO, an Admin (Manager), the Operations Department
 * and the Accounts & Finance manager; read by every desk that may open
 * the catalogue. A file is stored in parts because one Firestore
 * document holds under 1 MB.
 */
const crypto = require("crypto");

const MIMES = ["application/pdf", "image/jpeg", "image/png", "image/webp"];
const MAX_BYTES = 40 * 1024 * 1024;
/** Base64 characters in one part: 600 KB, well under the 1 MB document. */
const PART_CHARS = 600 * 1024;
const CATEGORIES = ["Umrah", "Hajj", "Visa", "Tickets", "Hotels",
  "Transport", "Tours", "Offers", "Other"];

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);

/** May this login add or remove brochures? */
function canUpload({ owner = false, staff = null } = {}) {
  if (owner) return true;
  const s = staff || {};
  if (s.enabled !== true) return false;
  // Every login behind the Operations door (owner decision 2026-12-12).
  return s.role === "systemAdmin" ||
    ["operations", "umrah", "visas", "hotels", "ticketing", "groupTickets",
      "transport", "tours"].includes(s.department) ||
    (s.department === "accounts" && s.role === "deptAdmin");
}

/** Checks the description of a new file; returns its record. */
function validateStart(body) {
  const b = body || {};
  const title = clip(b.title, 120);
  const name = clip(b.fileName, 120).replace(/[\\/]/g, "_");
  const mime = clip(b.mime, 40).toLowerCase();
  const size = Number(b.size);
  const chars = Number(b.chars);
  if (title.length < 2) return { ok: false, error: "Write a title." };
  if (!name) return { ok: false, error: "Choose a file to upload." };
  if (!MIMES.includes(mime)) {
    return { ok: false, error: "Only PDF, JPG, PNG and WEBP files." };
  }
  if (!Number.isInteger(size) || size <= 0 || !Number.isInteger(chars) ||
      chars <= 0) {
    return { ok: false, error: "Choose a file to upload." };
  }
  if (size > MAX_BYTES) {
    return { ok: false, error: "The file is larger than 40 MB." };
  }
  return { ok: true, record: {
    title, name, mime, size,
    category: CATEGORIES.includes(clip(b.category, 20))
      ? clip(b.category, 20) : "Other",
    note: clip(b.note, 300),
    parts: Math.ceil(chars / PART_CHARS),
    // A small picture of the first page, shown on the shelf.
    cover: /^[A-Za-z0-9+/=]{100,160000}$/.test(String(b.cover || ""))
      ? String(b.cover) : "",
    complete: false,
  }, id: crypto.randomBytes(9).toString("hex") };
}

/** Checks one part of a file being uploaded. */
function validatePart(doc, body) {
  const n = Number((body || {}).n);
  const data = String((body || {}).data || "");
  if (!doc || doc.complete) return { ok: false, error: "Not found." };
  if (!Number.isInteger(n) || n < 0 || n >= doc.parts) {
    return { ok: false, error: "The upload was interrupted. Try again." };
  }
  if (!data || data.length > PART_CHARS || !/^[A-Za-z0-9+/=]+$/.test(data)) {
    return { ok: false, error: "The upload was interrupted. Try again." };
  }
  return { ok: true, n, data, last: n === doc.parts - 1 };
}

/** What a desk is shown of one brochure. */
function publicBrochure(id, d) {
  const x = d || {};
  return { id, title: String(x.title || ""), name: String(x.name || ""),
    mime: String(x.mime || ""), size: Number(x.size || 0),
    category: String(x.category || "Other"), note: String(x.note || ""),
    parts: Number(x.parts || 0), uploadedBy: String(x.uploadedBy || ""),
    uploadedDept: String(x.uploadedDept || ""),
    cover: String(x.cover || ""),
    uploadedAt: String(x.uploadedAt || "") };
}

module.exports = { MIMES, MAX_BYTES, PART_CHARS, CATEGORIES, canUpload,
  validateStart, validatePart, publicBrochure };
