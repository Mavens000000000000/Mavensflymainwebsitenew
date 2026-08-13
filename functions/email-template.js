/**
 * The premium customer quotation email — MavensFly-branded HTML with a
 * plain-text twin.
 *
 * One composer feeds the automatic approval email, the desk's manual
 * "Email the quotation", and (concise form) the customer WhatsApp, so
 * no two channels can ever quote different terms.
 *
 * Contains the SELLING price only. There is no parameter for vendor
 * name, vendor cost, or margin — the leak the brief forbids is not
 * representable here, and the customeremail rig asserts it.
 *
 * Inline CSS throughout (email clients strip <style> unpredictably),
 * single-column at 600px, dark-on-paper palette matching the site,
 * print-friendly (no backgrounds bleeding to the edge).
 */

const clip = (v, n = 200) =>
  v === undefined || v === null ? "" : String(v).slice(0, n).trim();

const money = (n) =>
  `PKR ${Number(n || 0).toLocaleString("en-PK", { maximumFractionDigits: 0 })}`;

const esc = (s) => String(s)
  .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

/** Rows for the flight-details table: [label, value], empties dropped. */
function ticketRows(t) {
  if (!t) return [];
  const rows = [];
  const add = (label, v) => { if (v) rows.push([label, clip(v, 120)]); };
  add("Airline", t.airline);
  add("Flight", t.flightNumber);
  if (t.fromAirport && t.toAirport) {
    add("Route", `${t.fromAirport} → ${t.toAirport}`);
  }
  add("Departure", [t.departDate, t.departTime].filter(Boolean).join(", "));
  add("Arrival", [t.arriveDate, t.arriveTime].filter(Boolean).join(", "));
  add("Duration", t.duration);
  if (t.stops === 0) add("Stops", "Direct flight");
  else if (Number.isFinite(t.stops) && t.stops > 0) {
    add("Stops", `${t.stops}${t.stopCities ? ` (via ${t.stopCities})` : ""}`);
  }
  if (t.returnFlightNumber || t.returnDepartDate) {
    add("Return flight", t.returnFlightNumber);
    add("Return departure",
      [t.returnDepartDate, t.returnDepartTime].filter(Boolean).join(", "));
    add("Return arrival",
      [t.returnArriveDate, t.returnArriveTime].filter(Boolean).join(", "));
  }
  add("Cabin", t.cabin);
  add("Baggage", t.baggage);
  add("Notes", t.notes);
  return rows;
}

/**
 * The full quotation. `request` is the procurement document (customer
 * name, reference, service, city, dates); `ticket` is the desk-reviewed
 * extraction (may be null for non-flight services); `ratePkr` is the
 * SELLING price.
 */
function quotationEmail(request, ratePkr, ticket = null, model = null) {
  const ref = clip(request.requestRef || request.number, 40);
  const name = clip(request.customerName, 80) || "Assalam o Alaikum";
  const service = clip(request.service, 40) || "travel";
  const where = clip(request.city, 120);
  // The SERVICE-AWARE document model wins when the caller assembled it
  // (customer-email does): the email then mirrors the PDF's sections
  // exactly — one source of truth across every channel. The bare
  // ticket path stays for older callers.
  const rows = model
    ? model.sections.flatMap((s) => s.kind === "kv"
      ? s.rows
      : s.kind === "itinerary"
        ? s.segments.map((g, i) => [
            model.sections.length > 1 && s.segments.length > 1
              ? `Segment ${i + 1}` : "Flight",
            [[g.from, g.to].filter(Boolean).join(" → "),
              [g.airline, g.flightNumber].filter(Boolean).join(" "),
              [g.departDate, g.departTime].filter(Boolean).join(" ")]
              .filter((x) => x).join(" · ")])
        : s.items.map((i) => ["Included", i]))
      .filter(([, v]) => String(v || "").trim())
    : ticketRows(ticket);

  const subject = `Your MavensFly quotation — ${ref}`;

  // ── Plain-text twin ────────────────────────────────────────────────
  const textLines = [
    `Assalam o Alaikum ${name},`,
    "",
    `Your quotation for the ${service} request${where ? ` (${where})` : ""} ` +
      "is ready.",
    "",
    `Reference: ${ref}`,
    ...rows.map(([l, v]) => `${l}: ${v}`),
    "",
    `Total price: ${money(ratePkr)}`,
    "",
    "What happens next:",
    "",
    "  1. Reply to this email, or message us on WhatsApp",
    "     +92 325 7359610, to confirm.",
    "  2. We hold the booking and send you the payment details.",
    "  3. Your documents follow once payment clears.",
    "",
    `Track this request any time: https://mavensflytravel.com/track`,
    `(reference ${ref}).`,
    "",
    "Terms: fares and rates are subject to availability until confirmed",
    "in writing. No payment is due before written confirmation.",
    "",
    "JazakAllah khair,",
    "MavensFly Travel & Tours",
    "3rd Floor, City Star Centre, Township, Lahore",
    "mavensflytravel.com · WhatsApp +92 325 7359610",
  ];

  // ── HTML ───────────────────────────────────────────────────────────
  const detailRows = rows.map(([l, v]) => `
      <tr>
        <td style="padding:7px 12px;color:#5b6b7c;font-size:13px;
            border-bottom:1px solid #e8eef4;white-space:nowrap;">
          ${esc(l)}</td>
        <td style="padding:7px 12px;color:#102748;font-size:13px;
            font-weight:600;border-bottom:1px solid #e8eef4;">
          ${esc(v)}</td>
      </tr>`).join("");

  const html = `<!doctype html><html><body style="margin:0;padding:0;
  background:#f2f6fa;font-family:Arial,Helvetica,sans-serif;">
  <div style="max-width:600px;margin:0 auto;padding:24px 12px;">
    <div style="background:#102748;border-radius:12px 12px 0 0;
        padding:22px 28px;">
      <div style="color:#ffffff;font-size:20px;font-weight:bold;
          letter-spacing:1px;">MAVENS FLY</div>
      <div style="color:#8fc1f0;font-size:11px;letter-spacing:2px;">
        TRAVEL AND TOURS</div>
    </div>
    <div style="background:#ffffff;padding:28px;border:1px solid #e2e9f0;
        border-top:none;">
      <div style="color:#1e78c8;font-size:11px;letter-spacing:2px;
          font-weight:bold;">QUOTATION · ${esc(ref)}</div>
      <h1 style="color:#102748;font-size:20px;margin:10px 0 6px;">
        Assalam o Alaikum ${esc(name)},</h1>
      <p style="color:#3d4c5c;font-size:14px;line-height:1.6;margin:0 0 18px;">
        Your quotation for the ${esc(service)} request${
          where ? ` (${esc(where)})` : ""} is ready.</p>
      ${rows.length ? `
      <table cellpadding="0" cellspacing="0" width="100%"
          style="border:1px solid #e2e9f0;border-radius:8px;
          border-collapse:separate;overflow:hidden;margin:0 0 18px;">
        ${detailRows}
      </table>` : ""}
      <div style="background:#f7fafd;border:1px solid #cfe3f5;
          border-radius:8px;padding:16px 20px;margin:0 0 20px;">
        <table width="100%" cellpadding="0" cellspacing="0"><tr>
          <td style="color:#102748;font-size:12px;letter-spacing:1.5px;
              font-weight:bold;">TOTAL PRICE</td>
          <td align="right" style="color:#102748;font-size:22px;
              font-weight:bold;">${esc(money(ratePkr))}</td>
        </tr></table>
      </div>
      <p style="color:#3d4c5c;font-size:13px;line-height:1.7;margin:0 0 6px;">
        <strong>To confirm:</strong> reply to this email or message us on
        WhatsApp. We hold the booking and send payment details; your
        documents follow once payment clears.</p>
      <div style="margin:18px 0 22px;">
        <a href="https://wa.me/923257359610?text=${encodeURIComponent(
          `AoA, I want to confirm quotation ${ref}`)}"
           style="background:#25D366;color:#ffffff;text-decoration:none;
           padding:12px 26px;border-radius:8px;font-size:14px;
           font-weight:bold;display:inline-block;">
          Confirm on WhatsApp</a>
        <a href="https://mavensflytravel.com/track"
           style="color:#1e78c8;text-decoration:none;font-size:13px;
           padding:12px 16px;display:inline-block;">Track this request</a>
      </div>
      <p style="color:#8a97a5;font-size:11px;line-height:1.6;margin:0;
          border-top:1px solid #e8eef4;padding-top:14px;">
        Fares and rates are subject to availability until confirmed in
        writing. No payment is due before written confirmation.</p>
    </div>
    <div style="background:#f7fafd;border:1px solid #e2e9f0;border-top:none;
        border-radius:0 0 12px 12px;padding:16px 28px;color:#5b6b7c;
        font-size:11px;line-height:1.7;">
      MavensFly Travel &amp; Tours · 3rd Floor, City Star Centre,
      Township, Lahore<br>
      mavensflytravel.com · WhatsApp +92 325 7359610 ·
      ticketing@mavensflytravel.com
    </div>
  </div></body></html>`;

  return {
    subject,
    body: textLines.filter((l) => l !== null).join("\n")
      .replace(/\n{3,}/g, "\n\n"),
    html,
  };
}

/**
 * The WhatsApp that ACCOMPANIES the quotation — it is not the
 * quotation. Owner's rule: abbreviated itinerary texts are for VENDORS
 * ("quote in your sheet"); the customer receives the proper branded
 * proforma as a PDF document (functions/quote-pdf.js) attached to this
 * message. So this stays a short courteous cover note: reference,
 * total, how to confirm — no itinerary rows.
 */
function quotationWhatsApp(request, ratePkr, ticket = null) {
  const ref = clip(request.requestRef || request.number, 40);
  return [
    "*MavensFly Travel & Tours*",
    `Your quotation ${ref} is attached as a PDF document with the ` +
      "full itinerary and terms.",
    "",
    `*Total: ${money(ratePkr)}*`,
    "",
    "Reply here to confirm — we hold the booking and send payment " +
      "details. Track: https://mavensflytravel.com/track",
  ].join("\n");
}

module.exports = { quotationEmail, quotationWhatsApp, ticketRows };
