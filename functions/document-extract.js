/**
 * §7 — reading a vendor's booking document, per service.
 *
 * A supplier files a confirmation (§6) and the desk then retypes it: the
 * PNR into one field, the flight times into another, the hotel's
 * cancellation deadline into a note that gets lost. That retyping is
 * where wrong dates come from, and a wrong date on a ticket costs a real
 * traveller money.
 *
 * ── WHY NOT ONE GENERIC EXTRACTOR ──────────────────────────────────────
 *
 * Because the documents have nothing in common. A hotel voucher has a
 * check-out and a cancellation policy and no flight number; an e-ticket
 * has a PNR and a baggage allowance and no meal plan; a visa grant has
 * an entry type and a validity window and no rooms. Asking one prompt
 * for the union of every field teaches the model that most fields are
 * absent, and a model that expects to answer null starts answering null
 * for things that ARE on the page. Each service gets its own field list
 * and its own instruction, and the parser will not accept a key that is
 * not on that list.
 *
 * ── WHAT IT WILL NOT DO ────────────────────────────────────────────────
 *
 *  - Never invent. A value not clearly legible comes back null and the
 *    whole extraction is flagged needs_review for a person to finish.
 *  - Never price anything. Amounts read off a document are REFERENCE
 *    ONLY (`totalSeen`), stored beside — never inside — the selling
 *    chain, which comes from the vendor's typed rate and the margin
 *    engine. OCR must not be able to move money.
 *  - Never carry vendor branding. The agency, portal and agent details
 *    on the page are not booking data and have nowhere to go: the field
 *    lists have no room for them, and the sanitiser drops keys it does
 *    not know.
 *
 * `passengerNames` is deliberately present. It is OUR customer's name on
 * OUR customer's ticket, and a name that does not match the passport is
 * the single most common and most expensive ticketing error there is —
 * the desk has to be able to see it. It stays internal by construction:
 * vendor rows are built from an allowlist (vendor-row.js) that has no
 * such column, so nothing here can reach a supplier's sheet.
 *
 * Key/model come from the server (vault first, env second) — never from
 * a client. Everything is injectable so the rigs run with no network.
 */

/** Fields every service's document carries, whatever it is. */
const COMMON_FIELDS = ["documentType", "confirmationNumber", "issuedOn",
  "totalSeen", "currencySeen", "passengerNames", "notes"];

/**
 * Per-service field lists and the one instruction that tells the model
 * what it is looking at. Keys are canonical service keys (sheet-model).
 */
const DOC_SCHEMAS = {
  flight: {
    label: "airline e-ticket or booking confirmation",
    fields: ["airline", "flightNumber", "pnr", "eTicketNumbers",
      "fromAirport", "toAirport",
      "departDate", "departTime", "arriveDate", "arriveTime", "duration",
      "stops", "stopCities", "returnFlightNumber", "returnDepartDate",
      "returnDepartTime", "cabin", "baggage", "passengerType",
      "fareSeen", "taxesSeen", "ticketStatus"],
    required: ["airline", "pnr", "fromAirport", "toAirport", "departDate"],
    numeric: ["stops"],
    verbatim: ["eTicketNumbers"],
  },
  hotel: {
    label: "hotel booking voucher or confirmation",
    fields: ["hotelName", "hotelAddress", "hotelPhone", "city", "checkIn",
      "checkOut", "checkInTime", "checkOutTime", "nights",
      "roomType", "mealPlan", "occupancy", "rooms", "rateSeen",
      "taxesSeen", "cancellationPolicy", "cancellationDeadline"],
    required: ["hotelName", "checkIn", "checkOut", "confirmationNumber"],
    numeric: ["nights", "rooms"],
    // A traveller standing at the wrong Ibis in Makkah at midnight needs
    // the property's own line, not ours. See VERBATIM_FIELDS.
    verbatim: ["hotelPhone"],
  },
  transport: {
    label: "ground-transport booking or voucher",
    fields: ["vehicle", "vehicleCapacity", "route", "pickupPoint",
      "dropoffPoint", "serviceDate", "pickupTime", "dropoffTime",
      "driverName", "driverPhone", "passengerCount",
      "serviceType", "rateSeen"],
    required: ["vehicle", "route", "serviceDate"],
    numeric: ["vehicleCapacity", "passengerCount"],
    verbatim: ["driverPhone"],
  },
  visa: {
    label: "visa grant, approval or application receipt",
    fields: ["country", "visaType", "visaNumber", "applicantNationality",
      "entryType", "stayDuration", "validFrom", "validUntil",
      "appointmentDate", "appointmentTime", "biometricCentre",
      "processingTime", "applicationStatus", "feeSeen"],
    required: ["country", "visaType", "confirmationNumber"],
    numeric: [],
    verbatim: ["visaNumber"],
  },
  umrah: {
    label: "Umrah package confirmation",
    fields: ["packageName", "makkahHotel", "makkahCheckIn", "makkahCheckOut",
      "madinahHotel", "madinahCheckIn", "madinahCheckOut", "nightsTotal",
      "roomType", "mealPlan", "pax", "transportIncluded", "visaIncluded",
      "ziyaratIncluded", "rateSeen"],
    required: ["packageName", "pax"],
    numeric: ["nightsTotal", "pax"],
  },
  tour: {
    label: "tour or holiday package confirmation",
    fields: ["packageName", "destinations", "startDate", "endDate", "nights",
      "hotels", "inclusions", "exclusions", "pax", "rateSeen"],
    required: ["packageName", "startDate"],
    numeric: ["nights", "pax"],
  },
};
// Two services read the same documents as ones already described.
DOC_SCHEMAS.groupTicket = { ...DOC_SCHEMAS.flight,
  label: "group-block airline confirmation",
  required: ["airline", "fromAirport", "toAirport", "departDate"] };
DOC_SCHEMAS.hajj = { ...DOC_SCHEMAS.umrah,
  label: "Hajj package confirmation" };

/** Anything we do not have a service for still gets read, generically —
 *  a document nobody can open is worse than a shallow reading of it. */
const GENERIC_SCHEMA = {
  label: "travel booking document",
  fields: ["serviceDescription", "serviceDate", "supplierReference",
    "rateSeen"],
  required: ["confirmationNumber"],
  numeric: [],
};

function schemaFor(serviceKey) {
  return DOC_SCHEMAS[String(serviceKey || "")] || GENERIC_SCHEMA;
}

/** Every key a given service's extraction may contain, in order. */
function fieldsFor(serviceKey) {
  return [...COMMON_FIELDS, ...schemaFor(serviceKey).fields];
}

/** The one sentence that un-forbids the two phone numbers a traveller
 *  standing in a foreign airport actually needs. Absent for every service
 *  that has no such field, so no prompt gains a licence it cannot use. */
function contactException(serviceKey) {
  const labels = {
    driverPhone: "the assigned driver's mobile number",
    hotelPhone: "the hotel property's own reception number",
  };
  const allowed = (schemaFor(serviceKey).verbatim || [])
    .filter((k) => labels[k]);
  if (allowed.length === 0) return "";
  return `
- EXCEPTION to the rule above, for these fields only: ` +
    `${allowed.map((k) => `"${k}" (${labels[k]})`).join(", ")}. ` +
    `Fill them from the document when printed. This is service contact
  the traveller is meant to use on the day, not the supplier's sales or
  office contact — which stays forbidden everywhere.`;
}

function buildPrompt(serviceKey) {
  const s = schemaFor(serviceKey);
  return `You are reading a ${s.label} that a travel supplier sent to a
travel agency. Extract the booking facts for the agency's internal
records.

Return ONLY a JSON object with exactly these keys (no markdown, no
commentary): ${fieldsFor(serviceKey).join(", ")}.

Rules — these are absolute:
- If a value is not CLEARLY legible in the document, use null. NEVER
  guess, infer, or complete a partial value. A wrong date or reference
  costs a real traveller money.
- Dates as YYYY-MM-DD; times as HH:MM (24h). Numeric fields are numbers,
  not text.
- Every field whose name ends in "Seen" is a figure copied verbatim from
  the document for reference only — never a calculation, never converted.
- "passengerNames" is the travelling passengers exactly as printed, joined
  by "; ". Do NOT include any phone number, email address, passport
  number or address, in this or any other field.${contactException(serviceKey)}
- IGNORE the supplier's own branding, logo, agent name, office address
  and contact details. They are not booking data and must not appear in
  any field, including notes.
- "notes" is ONLY for operationally relevant remarks printed on the
  document (e.g. "non-refundable", "ticket time limit 18:00"), max 200
  characters.`;
}

function clip(v, n = 160) {
  if (v === null || v === undefined) return null;
  const s = String(v).trim();
  return s === "" || s.toLowerCase() === "null" ? null : s.slice(0, n);
}

/**
 * Fields exempt from the contact heuristic below, for every service.
 *
 * `stripContact` nulls any value carrying a run of ten or more digits,
 * on the theory that a booking reference is short and alphanumeric while
 * a phone number is long and numeric. That theory is wrong about
 * reference numbers themselves: a ten-digit hotel confirmation number or
 * a six-to-thirteen-digit airline record was being deleted by the very
 * function meant to protect it — and `confirmationNumber` is REQUIRED for
 * hotel and visa, so the extraction was then flagged needs_review for a
 * field that was legible on the page all along.
 *
 * Per-service additions live in each schema's `verbatim` list. Nothing
 * else is exempt, and `passengerNames` keeps its own separate exemption
 * because a name is not a number at all.
 */
const VERBATIM_FIELDS = new Set(["confirmationNumber"]);

function verbatimFor(serviceKey) {
  return new Set([...VERBATIM_FIELDS,
    ...(schemaFor(serviceKey).verbatim || [])]);
}

/** Contact details never belong in a booking record. The prompt says so;
 *  this is what happens when a model does it anyway. */
const EMAIL_RE = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/;
function stripContact(s) {
  if (s === null) return null;
  if (EMAIL_RE.test(s)) return null;
  // A run of 10+ digits that is not a date: a phone or a passport-like
  // number. Booking references are alphanumeric and shorter.
  const digitsOnly = s.replace(/[^0-9]/g, "");
  if (digitsOnly.length >= 10 && !/^\d{4}-\d{2}-\d{2}/.test(s)) return null;
  return s;
}

/** Whatever came back, reduced to this service's vocabulary and nothing
 *  else. A key the schema does not know is dropped, not stored. */
function sanitiseDocument(serviceKey, raw) {
  const s = schemaFor(serviceKey);
  const numeric = new Set(s.numeric || []);
  const verbatim = verbatimFor(serviceKey);
  const out = {};
  for (const k of fieldsFor(serviceKey)) {
    if (numeric.has(k)) {
      const n = Number(raw && raw[k]);
      out[k] = Number.isFinite(n) ? n : null;
      continue;
    }
    const v = clip(raw && raw[k],
      k === "notes" || k === "cancellationPolicy" ? 300 : 160);
    // passengerNames is the one place a person's name legitimately
    // lives; the verbatim list is where a long number legitimately
    // lives. Everywhere else a contact-shaped value is a leak.
    out[k] = (k === "passengerNames" || verbatim.has(k)) ? v : stripContact(v);
  }
  return out;
}

function missingRequired(serviceKey, fields) {
  return (schemaFor(serviceKey).required || [])
    .filter((k) => fields[k] === null || fields[k] === undefined);
}

/** What the media type says we can send Anthropic. */
function contentBlock(mediaType, b64) {
  if (mediaType === "application/pdf") {
    return { type: "document",
      source: { type: "base64", media_type: "application/pdf", data: b64 } };
  }
  if (mediaType.startsWith("image/")) {
    return { type: "image",
      source: { type: "base64", media_type: mediaType, data: b64 } };
  }
  return null;
}

/**
 * Read one booking document.
 *
 * Returns { status, fields, missing, note, mediaType }, where status is
 * 'done' | 'needs_review' | 'unconfigured' | 'failed'. needs_review
 * still carries everything that WAS read — a half-read document with
 * three fields filled saves the desk three fields of typing, and the
 * status is what stops it being trusted as complete.
 *
 * Never throws for content reasons.
 */
async function extractDocument({ url, serviceKey = "", fetchImpl = fetch,
  apiKey = process.env.ANTHROPIC_API_KEY,
  model = process.env.ANTHROPIC_MODEL || "claude-sonnet-5",
  maxBytes = 8 * 1024 * 1024 }) {
  const empty = sanitiseDocument(serviceKey, {});
  const required = schemaFor(serviceKey).required || [];
  if (!url) {
    return { status: "failed", fields: empty, missing: required,
      note: "no document url" };
  }
  if (!apiKey) {
    return { status: "unconfigured", fields: empty, missing: required,
      note: "AI extraction needs an Anthropic key on the server " +
        "(Admin → Email & AI Setup, or ANTHROPIC_API_KEY). The document " +
        "is filed on the request for manual reading." };
  }
  // eslint-disable-next-line global-require
  const { driveDirectUrl, sniffMediaType, FLOATING_IMAGE_MARKER,
    HTML_NOTE, FLOATING_NOTE } = require("./drive-url");
  if (url === FLOATING_IMAGE_MARKER) {
    return { status: "failed", fields: empty, missing: required,
      note: FLOATING_NOTE };
  }
  let res;
  try {
    // Viewer link → direct-content endpoint; the bytes then decide the
    // media type, because uc answers octet-stream more often than not.
    res = await fetchImpl(driveDirectUrl(url), { redirect: "follow" });
  } catch (e) {
    return { status: "failed", fields: empty, missing: required,
      note: `document fetch failed: ${String(e.message || e).slice(0, 160)}` };
  }
  if (!res.ok) {
    return { status: "failed", fields: empty, missing: required,
      note: `document fetch failed: ${res.status}` };
  }
  const bytes = Buffer.from(await res.arrayBuffer());
  const mediaType = sniffMediaType(bytes,
    res.headers.get("content-type") || "application/pdf");
  if (bytes.length > maxBytes) {
    return { status: "needs_review", fields: empty, missing: required,
      note: `document is ${Math.round(bytes.length / 1e6)}MB — too large ` +
        "to read automatically, filed for manual reading" };
  }
  const block = contentBlock(mediaType, bytes.toString("base64"));
  if (!block) {
    // A Drive folder link, an HTML "sign in to view" page, a .docx: all
    // readable by a person, none of them by this.
    return { status: "needs_review", fields: empty, missing: required,
      note: mediaType === "text/html"
        ? HTML_NOTE
        : `document is ${mediaType}, which cannot be read automatically ` +
          "— open it from the desk", mediaType };
  }

  let body;
  try {
    const aiRes = await fetchImpl("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "x-api-key": apiKey,
        "anthropic-version": "2023-06-01",
        "content-type": "application/json",
      },
      body: JSON.stringify({
        model,
        max_tokens: 1500,
        messages: [{
          role: "user",
          content: [block, { type: "text", text: buildPrompt(serviceKey) }],
        }],
      }),
    });
    body = await aiRes.json().catch(() => null);
    if (!aiRes.ok || !body) {
      return { status: "failed", fields: empty, missing: required,
        mediaType,
        note: `AI call failed: ${aiRes.status} ${String(
          (body && body.error && body.error.message) || "").slice(0, 160)}` };
    }
  } catch (e) {
    return { status: "failed", fields: empty, missing: required, mediaType,
      note: `AI call failed: ${String(e.message || e).slice(0, 160)}` };
  }

  const text = (body.content || [])
    .filter((c) => c.type === "text").map((c) => c.text).join("");
  let raw = null;
  try {
    const m = text.match(/\{[\s\S]*\}/);
    raw = JSON.parse(m ? m[0] : text);
  } catch {
    return { status: "needs_review", fields: empty, missing: required,
      mediaType,
      note: "AI answer was not parseable — read the document manually" };
  }
  const fields = sanitiseDocument(serviceKey, raw);
  const missing = missingRequired(serviceKey, fields);
  return {
    status: missing.length ? "needs_review" : "done",
    fields,
    missing,
    mediaType,
    note: missing.length
      ? `not confidently readable: ${missing.join(", ")}` : "",
  };
}

/** One line for the desk chip — service-shaped, like the document. */
function summariseDocument(serviceKey, f) {
  if (!f) return "";
  const bits = [];
  const add = (v) => { if (v !== null && v !== undefined && v !== "") bits.push(String(v)); };
  switch (String(serviceKey)) {
    case "flight":
    case "groupTicket":
      add(f.airline); add(f.flightNumber);
      if (f.fromAirport && f.toAirport) add(`${f.fromAirport} → ${f.toAirport}`);
      add(f.departDate); add(f.pnr && `PNR ${f.pnr}`); add(f.cabin);
      break;
    case "hotel":
      add(f.hotelName); add(f.city);
      if (f.checkIn && f.checkOut) add(`${f.checkIn} → ${f.checkOut}`);
      add(f.nights && `${f.nights} nights`); add(f.roomType);
      break;
    case "transport":
      add(f.vehicle); add(f.route); add(f.serviceDate); add(f.pickupTime);
      break;
    case "visa":
      add(f.country); add(f.visaType); add(f.entryType);
      add(f.validUntil && `valid to ${f.validUntil}`);
      break;
    case "umrah":
    case "hajj":
      add(f.packageName); add(f.makkahHotel); add(f.madinahHotel);
      add(f.pax && `${f.pax} pax`);
      break;
    case "tour":
      add(f.packageName); add(f.destinations); add(f.startDate);
      break;
    default:
      add(f.serviceDescription); add(f.serviceDate);
  }
  add(f.confirmationNumber && `#${f.confirmationNumber}`);
  return bits.join(" · ");
}

module.exports = {
  extractDocument, sanitiseDocument, summariseDocument, missingRequired,
  schemaFor, fieldsFor, buildPrompt, DOC_SCHEMAS, GENERIC_SCHEMA,
  COMMON_FIELDS,
};
