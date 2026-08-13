/**
 * The customer quotation as a PROPER DOCUMENT — a branded MavensFly
 * proforma PDF, not a text message.
 *
 * The owner's rule: short abbreviated quotes on WhatsApp are for
 * VENDORS ("quote in your sheet"); a CUSTOMER receives a real
 * quotation. This module renders it: letterhead, quotation number
 * (the request reference), date, the flight/service details table,
 * the total price panel, terms, and the company footer.
 *
 * Confidentiality by construction, same contract as email-template:
 * the function takes the request, the SELLING price, and the sanitised
 * ticket — there is no parameter through which a vendor name, vendor
 * cost, or margin could enter the document.
 *
 * pdfkit is lazy-required (same discipline as nodemailer) so rigs and
 * runtimes that never render a PDF do not need the dependency loaded.
 */

const NAVY = "#102748";
const GOLD = "#B08D42";
const INK = "#1c2733";
const LINE = "#d8dee6";

/** Helvetica (WinAnsi) has no arrow glyph — normalise before drawing. */
const safe = (v) => String(v ?? "").replace(/→/g, "-")
  .replace(/[‘’]/g, "'").replace(/[“”]/g, '"');

const money = (n) => `PKR ${Number(n || 0).toLocaleString("en-PK")}`;

/** Ticket map -> [label, value] rows, skipping blanks. Mirrors the
 *  email template's table so the two documents can never disagree. */
function detailRows(request, ticket) {
  const t = ticket || {};
  const rows = [];
  const add = (label, v) => {
    const s = safe(v).trim();
    if (s) rows.push([label, s]);
  };
  add("Airline", [t.airline, t.flightNumber].filter(Boolean).join(" "));
  if (t.fromAirport || t.toAirport) {
    add("Route", `${t.fromAirport || "?"} - ${t.toAirport || "?"}`);
  }
  add("Departure", [t.departDate, t.departTime].filter(Boolean).join("  "));
  add("Arrival", [t.arriveDate, t.arriveTime].filter(Boolean).join("  "));
  add("Duration", t.duration);
  if (t.stops !== null && t.stops !== undefined && t.stops !== "") {
    add("Stops", Number(t.stops) === 0 ? "Direct flight" : `${t.stops}`);
  }
  add("Return departure",
    [t.returnDepartDate, t.returnDepartTime].filter(Boolean).join("  "));
  add("Return arrival",
    [t.returnArriveDate, t.returnArriveTime].filter(Boolean).join("  "));
  add("Return flight",
    [t.returnAirline, t.returnFlightNumber].filter(Boolean).join(" "));
  add("Cabin", t.cabin);
  add("Baggage", t.baggage);
  if (!rows.length) {
    add("Service", request.service);
    add("Details", request.title || request.city);
  }
  return rows;
}

/**
 * Renders the proforma quotation. Returns a Promise<Buffer>.
 */
function buildQuotationPdf(request, ratePkr, ticket = null) {
  // eslint-disable-next-line global-require
  const PDFDocument = require("pdfkit");
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({ size: "A4", margin: 48,
      info: { Title: `MavensFly quotation ${request.number || ""}`,
        Author: "MavensFly Travel & Tours" } });
    const chunks = [];
    doc.on("data", (c) => chunks.push(c));
    doc.on("end", () => resolve(Buffer.concat(chunks)));
    doc.on("error", reject);

    const W = doc.page.width - 96; // inner width at 48pt margins

    // ── Letterhead ────────────────────────────────────────────────────
    doc.rect(0, 0, doc.page.width, 92).fill(NAVY);
    doc.fill("#ffffff").font("Helvetica-Bold").fontSize(22)
      .text("MAVENS FLY", 48, 26);
    doc.font("Helvetica").fontSize(9.5).fill("#cfd8e6")
      .text("Travel & Tours  ·  Where Devotion Meets Destination",
        48, 54);
    doc.font("Helvetica-Bold").fontSize(13).fill(GOLD)
      .text("PROFORMA QUOTATION", 48, 30,
        { width: W, align: "right" });
    doc.font("Helvetica").fontSize(9.5).fill("#cfd8e6")
      .text(safe(request.number || ""), 48, 50,
        { width: W, align: "right" });

    // ── Reference block ───────────────────────────────────────────────
    let y = 116;
    doc.fill(INK).font("Helvetica").fontSize(10);
    const ref = [
      ["Quotation no.", safe(request.number || "")],
      ["Date", new Intl.DateTimeFormat("en-GB",
        { timeZone: "Asia/Karachi", day: "2-digit", month: "short",
          year: "numeric" }).format(new Date())],
      ["Prepared for", safe(request.customerName || request.name ||
        "Valued customer")],
      ["Service", safe(request.service || "Travel service")],
    ];
    for (const [k, v] of ref) {
      doc.font("Helvetica-Bold").text(`${k}:`, 48, y,
        { width: 110, continued: false });
      doc.font("Helvetica").text(v || "-", 160, y, { width: W - 112 });
      y += 16;
    }

    // ── Details table ─────────────────────────────────────────────────
    y += 12;
    doc.font("Helvetica-Bold").fontSize(10.5).fill(NAVY)
      .text("ITINERARY / SERVICE DETAILS", 48, y);
    y += 18;
    const rows = detailRows(request, ticket);
    for (const [label, value] of rows) {
      doc.moveTo(48, y - 4).lineTo(48 + W, y - 4)
        .lineWidth(0.5).stroke(LINE);
      doc.font("Helvetica-Bold").fontSize(10).fill(INK)
        .text(label, 48, y, { width: 150 });
      doc.font("Helvetica").fontSize(10)
        .text(value, 205, y, { width: W - 157 });
      y += 18;
      if (y > doc.page.height - 220) { doc.addPage(); y = 60; }
    }
    doc.moveTo(48, y - 4).lineTo(48 + W, y - 4)
      .lineWidth(0.5).stroke(LINE);

    // ── Price panel — the SELLING price, the only number that exists
    // in this document ────────────────────────────────────────────────
    y += 16;
    doc.rect(48, y, W, 46).fill("#f4f0e6");
    doc.font("Helvetica-Bold").fontSize(11).fill(NAVY)
      .text("TOTAL PRICE", 64, y + 9);
    doc.font("Helvetica").fontSize(8.5).fill("#6a6f76")
      .text("All-inclusive as itemised above", 64, y + 26);
    doc.font("Helvetica-Bold").fontSize(17).fill(NAVY)
      .text(money(ratePkr), 48, y + 13,
        { width: W - 16, align: "right" });

    // ── Terms + footer ────────────────────────────────────────────────
    y += 66;
    doc.font("Helvetica-Bold").fontSize(9.5).fill(NAVY)
      .text("TERMS", 48, y);
    y += 14;
    doc.font("Helvetica").fontSize(8.5).fill("#4a5158").text(
      "Fares and availability are subject to change until ticketed. " +
      "This quotation is valid for 24 hours or until seats/rooms are " +
      "sold, whichever comes first. To confirm, reply on WhatsApp or " +
      "email and our team will guide you through payment and ticketing.",
      48, y, { width: W });
    y += 44;
    doc.moveTo(48, y).lineTo(48 + W, y).lineWidth(1).stroke(GOLD);
    y += 10;
    doc.font("Helvetica").fontSize(8.5).fill("#6a6f76").text(
      "MavensFly Travel & Tours (Pvt) Ltd  ·  " +
      "3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali " +
      "Road, Township, Lahore\n" +
      "ticketing@mavensflytravel.com  ·  wa.me/923257359610  ·  " +
      "mavensflytravel.com",
      48, y, { width: W, align: "center" });

    doc.end();
  });
}

module.exports = { buildQuotationPdf, detailRows };
