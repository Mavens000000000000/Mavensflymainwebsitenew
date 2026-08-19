/**
 * AI ticket-screenshot extraction.
 *
 * A vendor answers a flight request by pasting a fare/ticket screenshot
 * into their sheet; this module turns that image into STRUCTURED,
 * customer-safe flight data — airline, flight numbers, route, dates,
 * times, stops, cabin, baggage — for the desk to review and the
 * quotation email to render.
 *
 * Hard rules, enforced by prompt AND parser:
 *  - Never invent. A field the model cannot read with confidence comes
 *    back null and the whole extraction is flagged needs_review.
 *  - Vendor branding is data to IGNORE, not to extract: the customer
 *    quotation is MavensFly's. The prompt says so; the field list has
 *    nowhere to put it.
 *  - The model's fare reading is REFERENCE ONLY — the selling price
 *    always comes from the vendor's typed rate + the margin engine,
 *    never from OCR.
 *
 * The Anthropic key/model come from the environment (ANTHROPIC_API_KEY,
 * ANTHROPIC_MODEL) — never from any client. Everything is injectable so
 * the rigs run without network or key.
 */

/** The customer-facing vocabulary. Everything else the image shows —
 *  vendor names, agency stamps, portal chrome — is deliberately not
 *  representable. */
const TICKET_FIELDS = [
  "airline", "flightNumber", "fromAirport", "toAirport",
  "departDate", "departTime", "arriveDate", "arriveTime",
  "duration", "stops", "stopCities",
  "returnFlightNumber", "returnDepartDate", "returnDepartTime",
  "returnArriveDate", "returnArriveTime",
  "cabin", "baggage", "fareSeen", "notes",
];

/** Fields a quotation is unreviewable without. */
const REQUIRED_FIELDS = ["airline", "fromAirport", "toAirport", "departDate"];

const PROMPT = `You are extracting flight information from a travel
vendor's fare/ticket screenshot for a travel agency's internal system.

Return ONLY a JSON object with exactly these keys (no markdown, no
commentary): ${TICKET_FIELDS.join(", ")}.

Rules — these are absolute:
- If a value is not CLEARLY legible in the image, use null. NEVER guess,
  infer, or invent. A wrong flight date costs a real traveller money.
- Dates as YYYY-MM-DD; times as HH:MM (24h). "stops" is a number (0 for
  direct) or null.
- "fareSeen" is any fare amount visible, as a plain string with its
  currency — reference only.
- IGNORE all vendor / agency / booking-portal branding, logos, agent
  names and contact details. They are not flight data and must not
  appear in any field, including notes.
- "notes" is ONLY for operationally relevant remarks visible in the
  image (e.g. "refundable", "seats left: 4"), max 200 characters.`;

function clip(v, n = 120) {
  if (v === null || v === undefined) return null;
  const s = String(v).trim();
  return s === "" ? null : s.slice(0, n);
}

/** Parse + sanitise whatever came back into the fixed vocabulary. */
function sanitise(raw) {
  const out = {};
  for (const k of TICKET_FIELDS) {
    out[k] = k === "stops"
      ? (Number.isFinite(Number(raw?.[k])) ? Number(raw[k]) : null)
      : clip(raw?.[k], k === "notes" ? 200 : 120);
  }
  return out;
}

function missingRequired(fields) {
  return REQUIRED_FIELDS.filter((k) => fields[k] === null);
}

/**
 * Fetch the screenshot and extract. Returns
 *   { status: 'done'|'needs_review'|'unconfigured'|'failed',
 *     fields, missing, note }
 * — 'needs_review' still carries whatever WAS read; the desk edits the
 * rest. This function never throws for content reasons; only transport
 * bugs propagate to the caller's retry.
 */
async function extractTicket({ imageUrl, fetchImpl = fetch,
  apiKey = process.env.ANTHROPIC_API_KEY,
  model = process.env.ANTHROPIC_MODEL || "claude-sonnet-5" }) {
  if (!apiKey) {
    return { status: "unconfigured", fields: sanitise({}),
      missing: REQUIRED_FIELDS,
      note: "AI extraction needs ANTHROPIC_API_KEY on the server " +
        "(Coolify -> Environment Variables). The screenshot is attached " +
        "for manual review." };
  }
  // eslint-disable-next-line global-require
  const { driveDirectUrl, sniffMediaType, FLOATING_IMAGE_MARKER,
    HTML_NOTE, FLOATING_NOTE } = require("./drive-url");
  if (imageUrl === FLOATING_IMAGE_MARKER) {
    // The Gateway saw a screenshot pasted OVER the grid — unreadable by
    // any API. Failing with the reason beats failing with a mystery.
    return { status: "failed", fields: sanitise({}),
      missing: REQUIRED_FIELDS, note: FLOATING_NOTE };
  }
  // A Drive VIEWER link fetches as an HTML page, not the image — that
  // is exactly what the Gateway's file.getUrl() stores. Normalise to
  // the direct-content endpoint, then believe the BYTES over the
  // content-type header.
  const imgRes = await fetchImpl(driveDirectUrl(imageUrl),
    { redirect: "follow" });
  if (!imgRes.ok) {
    return { status: "failed", fields: sanitise({}),
      missing: REQUIRED_FIELDS,
      note: `screenshot fetch failed: ${imgRes.status}` };
  }
  const bytes = Buffer.from(await imgRes.arrayBuffer());
  const contentType =
    sniffMediaType(bytes, imgRes.headers.get("content-type") || "image/png");
  if (!contentType.startsWith("image/")) {
    return { status: "needs_review", fields: sanitise({}),
      missing: REQUIRED_FIELDS,
      note: contentType === "text/html"
        ? HTML_NOTE
        : `attachment is ${contentType}, not an image — review manually` };
  }
  const b64 = bytes.toString("base64");

  const res = await fetchImpl("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "x-api-key": apiKey,
      "anthropic-version": "2023-06-01",
      "content-type": "application/json",
    },
    body: JSON.stringify({
      model,
      max_tokens: 1024,
      messages: [{
        role: "user",
        content: [
          { type: "image",
            source: { type: "base64", media_type: contentType, data: b64 } },
          { type: "text", text: PROMPT },
        ],
      }],
    }),
  });
  const body = await res.json().catch(() => null);
  if (!res.ok || !body) {
    return { status: "failed", fields: sanitise({}),
      missing: REQUIRED_FIELDS,
      note: `AI call failed: ${res.status} ` +
        `${String(body && body.error && body.error.message || "").slice(0, 160)}` };
  }
  const text = (body.content || [])
    .filter((c) => c.type === "text").map((c) => c.text).join("");
  let raw = null;
  try {
    // The model is told "JSON only", but belt-and-braces: take the
    // outermost object if anything wraps it.
    const m = text.match(/\{[\s\S]*\}/);
    raw = JSON.parse(m ? m[0] : text);
  } catch {
    return { status: "needs_review", fields: sanitise({}),
      missing: REQUIRED_FIELDS,
      note: "AI answer was not parseable — review the screenshot manually" };
  }
  const fields = sanitise(raw);
  const missing = missingRequired(fields);
  return {
    status: missing.length ? "needs_review" : "done",
    fields,
    missing,
    note: missing.length
      ? `not confidently readable: ${missing.join(", ")}` : "",
  };
}

/** One line for desk chips and the WhatsApp message. */
function summariseTicket(t) {
  if (!t) return "";
  const bits = [];
  if (t.airline) bits.push(t.airline);
  if (t.flightNumber) bits.push(t.flightNumber);
  if (t.fromAirport && t.toAirport) {
    bits.push(`${t.fromAirport} → ${t.toAirport}`);
  }
  if (t.departDate) {
    bits.push(t.departTime ? `${t.departDate} ${t.departTime}` : t.departDate);
  }
  if (t.stops === 0) bits.push("direct");
  else if (Number.isFinite(t.stops) && t.stops > 0) {
    bits.push(`${t.stops} stop${t.stops === 1 ? "" : "s"}`);
  }
  if (t.cabin) bits.push(t.cabin);
  return bits.join(" · ");
}

module.exports = { extractTicket, summariseTicket, sanitise,
  missingRequired, TICKET_FIELDS, REQUIRED_FIELDS, PROMPT };
