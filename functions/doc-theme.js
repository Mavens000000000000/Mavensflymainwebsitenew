/**
 * The MavensFly document design system — ONE theme for every PDF the
 * server produces (quotations today; any future document joins it
 * instead of hand-rolling a layout).
 *
 * Design language: premium neutral base, the brand's navy (#102748)
 * and blue (#004577) doing the talking, thin rules, generous spacing,
 * consistent header/footer chrome on every page. No gold typography,
 * no gradients — an international travel company's paper, not a CRUD
 * app's printout.
 *
 * Everything here is layout machinery; CONTENT decisions (what a
 * quotation shows, what an itinerary is) live with the callers. The
 * theme guarantees: chrome on every page, tables that break cleanly
 * across pages with their header row repeated, headings never orphaned
 * at a page's foot, and Helvetica-safe text (no tofu arrows).
 */

const NAVY = "#102748";
const BLUE = "#004577";
const INK = "#1c2733";
const MUTED = "#5d6570";
const FAINT = "#8a919b";
const LINE = "#d9dee5";
const PANEL = "#f3f6f9";
const PANEL_DEEP = "#e9eef4";

const STATUS_COLORS = {
  DRAFT: "#7a8290", PENDING: "#8a6d3b", QUOTED: BLUE,
  APPROVED: "#2f6f4f", CONFIRMED: "#2f6f4f", PAID: "#2f6f4f",
  CANCELLED: "#a94442",
};

/** Helvetica (WinAnsi) safe: no arrows/smart quotes reach the page. */
const safe = (v) => String(v ?? "").replace(/→/g, "-")
  .replace(/[‘’]/g, "'").replace(/[“”]/g, '"').replace(/·/g, "-");

const money = (n, currency = "PKR") =>
  `${currency} ${Number(n || 0).toLocaleString("en-PK")}`;

const dateLine = (d = new Date()) => new Intl.DateTimeFormat("en-GB",
  { timeZone: "Asia/Karachi", day: "2-digit", month: "short",
    year: "numeric" }).format(d);

const MARGIN = 46;
const HEADER_H = 96;
const FOOTER_H = 54;

/**
 * Opens a themed document. Returns a context the section helpers work
 * on: { doc, W, y } plus internal chrome state. The header band, the
 * footer and the page number are drawn on EVERY page automatically.
 */
function openDocument({ docType, number = "", status = "",
  meta = [], branding = {} } = {}) {
  // eslint-disable-next-line global-require
  const PDFDocument = require("pdfkit");
  const doc = new PDFDocument({ size: "A4", margin: MARGIN, bufferPages: true,
    info: { Title: `MavensFly ${docType} ${number}`.trim(),
      Author: "MavensFly Travel & Tours" } });
  const W = doc.page.width - MARGIN * 2;
  const ctx = { doc, W, y: HEADER_H + 26, docType, number, status, meta };
  // Admin-controlled footer lines (settings/docs) — the office moves or
  // the phone number changes without a developer touching this file.
  // Empty/absent falls back to the built-in default.
  const footerAddress = safe((branding || {}).footerAddressLine) ||
    "MavensFly Travel & Tours (Pvt) Ltd  -  3rd Floor, City Star " +
    "Centre, 51-B Main Maulana Shaukat Ali Road, Township, Lahore";
  const footerContact = safe((branding || {}).footerContactLine) ||
    "ticketing@mavensflytravel.com  -  wa.me/923257359610  -  " +
    "mavensflytravel.com";

  const drawChrome = () => {
    const { width, height } = doc.page;
    // Footer text sits below the page's bottom margin; pdfkit would
    // "helpfully" start a new page for it — which redraws chrome —
    // which recurses. Zero the margin while the chrome is drawn.
    const savedBottom = doc.page.margins.bottom;
    doc.page.margins.bottom = 0;
    // Header band: navy, typographic wordmark (no asset dependency —
    // the wordmark IS the brand's type treatment).
    doc.save();
    doc.rect(0, 0, width, HEADER_H).fill(NAVY);
    doc.rect(0, HEADER_H, width, 3).fill(BLUE);
    // The REAL logo (embedded base64 — the API ships no asset files),
    // with the typographic wordmark as the fallback if decoding ever
    // fails. The audit was explicit: never plain text where the brand
    // mark exists.
    let logoDrawn = false;
    try {
      // ONE embedded copy, reused on every page.
      //
      // pdfkit caches images only when `src` is a STRING (its
      // `_imageRegistry` is keyed on it). Handing it a fresh Buffer per
      // page — which is what this did, because drawChrome runs on every
      // `pageAdded` — decoded the PNG again and wrote a NEW XObject each
      // time. Measured on a 10-page quotation: 470 ms / 599 KB before,
      // 63 ms / 65 KB after. A 25-page Umrah quotation was 1.4 MB of the
      // same logo, sent over WhatsApp media.
      //
      // `doc.image()` accepts an already-opened image (it has .width and
      // .height, so pdfkit skips openImage) and `embed()` is a no-op
      // once `.obj` is set — so page 2 onward costs a reference, not a
      // decode.
      doc.image(logoImage(doc), MARGIN, 16, { height: 46 });
      logoDrawn = true;
    } catch { /* wordmark fallback below */ }
    if (!logoDrawn) {
      doc.font("Helvetica-Bold").fontSize(21).fill("#ffffff")
        .text("MAVENS", MARGIN, 28, { continued: true })
        .fill("#9fc3e8").text(" FLY");
      doc.font("Helvetica").fontSize(8.5).fill("#b8c4d6")
        .text("TRAVEL & TOURS  -  WHERE DEVOTION MEETS DESTINATION",
          MARGIN, 56, { characterSpacing: 0.8 });
    }
    doc.font("Helvetica-Bold").fontSize(13).fill("#ffffff")
      .text(safe(docType).toUpperCase(), MARGIN, 30,
        { width: W, align: "right" });
    doc.font("Helvetica").fontSize(9).fill("#b8c4d6")
      .text(safe(number), MARGIN, 48, { width: W, align: "right" });
    if (status) {
      const label = safe(status).toUpperCase();
      const color = STATUS_COLORS[label] || "#7a8290";
      doc.font("Helvetica-Bold").fontSize(7.5);
      const w = doc.widthOfString(label) + 40;
      const x = width - MARGIN - w;
      doc.roundedRect(x, 63, w, 16, 8).fill("#ffffff");
      doc.font("Helvetica-Bold").fontSize(7.5).fill(color)
        .text(label, x, 68, { width: w, align: "center",
          characterSpacing: 1 });
    }
    // Footer: rule, contacts, page number (stamped in finish()).
    doc.moveTo(MARGIN, height - FOOTER_H)
      .lineTo(width - MARGIN, height - FOOTER_H)
      .lineWidth(0.75).stroke(LINE);
    doc.font("Helvetica").fontSize(7.5).fill(FAINT)
      .text(footerAddress, MARGIN, height - FOOTER_H + 10,
        { width: W, align: "center" })
      .text(footerContact, MARGIN, height - FOOTER_H + 22,
        { width: W, align: "center" });
    doc.restore();
    doc.page.margins.bottom = savedBottom;
  };

  drawChrome();
  doc.on("pageAdded", () => {
    drawChrome();
    ctx.y = HEADER_H + 26;
  });
  return ctx;
}

/** The brand mark, opened once per document and reused on every page.
 *  Memoised on the document because a PDFImage is bound to the document
 *  that embedded it — it cannot be shared across concurrent requests. */
function logoImage(doc) {
  if (!doc._mfLogo) {
    // eslint-disable-next-line global-require
    const { LOGO_PNG_BASE64 } = require("./brand-logo.js");
    doc._mfLogo = doc.openImage(Buffer.from(LOGO_PNG_BASE64, "base64"));
  }
  return doc._mfLogo;
}

/** Ensures `need` points of room; breaks the page when short. */
function ensure(ctx, need) {
  const limit = ctx.doc.page.height - FOOTER_H - 16;
  if (ctx.y + need > limit) ctx.doc.addPage();
}

/** A section heading: blue eyebrow over a hairline. Never orphaned —
 *  it reserves room for itself plus a first line of content. */
function section(ctx, title) {
  ensure(ctx, 44);
  const { doc } = ctx;
  ctx.y += 8;
  doc.font("Helvetica-Bold").fontSize(9).fill(BLUE)
    .text(safe(title).toUpperCase(), MARGIN, ctx.y,
      { characterSpacing: 1.1 });
  ctx.y += 15;
  doc.moveTo(MARGIN, ctx.y).lineTo(MARGIN + ctx.W, ctx.y)
    .lineWidth(0.75).stroke(LINE);
  ctx.y += 10;
}

/** Label/value rows, two columns, page-break aware. Blank values are
 *  skipped by the caller (a premium document shows no empty fields). */
function kvRows(ctx, rows, { labelWidth = 150 } = {}) {
  const { doc } = ctx;
  for (const [label, value] of rows) {
    const v = safe(value);
    const h = Math.max(
      doc.heightOfString(v, { width: ctx.W - labelWidth - 8 }), 12) + 6;
    ensure(ctx, h);
    doc.font("Helvetica-Bold").fontSize(9.5).fill(MUTED)
      .text(safe(label), MARGIN, ctx.y, { width: labelWidth });
    doc.font("Helvetica").fontSize(9.5).fill(INK)
      .text(v, MARGIN + labelWidth + 8, ctx.y,
        { width: ctx.W - labelWidth - 8 });
    ctx.y += h;
  }
}

/**
 * A real table: column headers repeated after every page break, subtle
 * zebra rows, right-alignable columns. cols: [{label, width, align?}].
 */
function table(ctx, cols, rows) {
  const { doc } = ctx;
  const drawHead = () => {
    ensure(ctx, 26);
    doc.rect(MARGIN, ctx.y - 3, ctx.W, 18).fill(PANEL_DEEP);
    let x = MARGIN + 6;
    for (const c of cols) {
      doc.font("Helvetica-Bold").fontSize(8).fill(NAVY)
        .text(safe(c.label).toUpperCase(), x, ctx.y + 1,
          { width: c.width - 10, align: c.align || "left",
            characterSpacing: 0.6 });
      x += c.width;
    }
    ctx.y += 19;
  };
  drawHead();
  rows.forEach((row, i) => {
    const cells = row.map((v) => safe(v));
    const h = Math.max(...cells.map((v, j) =>
      doc.heightOfString(v || " ", { width: cols[j].width - 10 })), 10) + 7;
    const limit = doc.page.height - FOOTER_H - 16;
    if (ctx.y + h > limit) { doc.addPage(); drawHead(); }
    if (i % 2 === 1) {
      doc.rect(MARGIN, ctx.y - 3, ctx.W, h).fill("#f8fafc");
    }
    let x = MARGIN + 6;
    cells.forEach((v, j) => {
      doc.font("Helvetica").fontSize(9).fill(INK)
        .text(v, x, ctx.y, { width: cols[j].width - 10,
          align: cols[j].align || "left" });
      x += cols[j].width;
    });
    ctx.y += h;
  });
  doc.moveTo(MARGIN, ctx.y).lineTo(MARGIN + ctx.W, ctx.y)
    .lineWidth(0.75).stroke(LINE);
  ctx.y += 6;
}

/**
 * The calculation block: labelled amount lines, a divider, and the
 * total in a navy-typed panel. Lines: [{label, amount, currency?,
 * muted?}]. The TOTAL is the document's loudest number by design.
 */
function pricePanel(ctx, lines, total, { currency = "PKR",
  totalLabel = "TOTAL PRICE", note = "" } = {}) {
  const { doc } = ctx;
  ensure(ctx, 40 + lines.length * 16 + 52);
  ctx.y += 4;
  const amountX = MARGIN + ctx.W - 170;
  for (const l of lines) {
    doc.font("Helvetica").fontSize(9.5).fill(l.muted ? MUTED : INK)
      .text(safe(l.label), MARGIN + 8, ctx.y,
        { width: amountX - MARGIN - 16 });
    doc.font("Helvetica").fontSize(9.5).fill(l.muted ? MUTED : INK)
      .text(typeof l.amount === "number"
        ? money(l.amount, l.currency || currency) : safe(l.amount),
      amountX, ctx.y, { width: 170 - 8, align: "right" });
    ctx.y += 16;
  }
  if (lines.length) {
    doc.moveTo(amountX - 60, ctx.y).lineTo(MARGIN + ctx.W, ctx.y)
      .lineWidth(0.75).stroke(LINE);
    ctx.y += 8;
  }
  doc.rect(MARGIN, ctx.y, ctx.W, 44).fill(PANEL);
  doc.rect(MARGIN, ctx.y, 3, 44).fill(BLUE);
  doc.font("Helvetica-Bold").fontSize(10.5).fill(NAVY)
    .text(safe(totalLabel), MARGIN + 14, ctx.y + 9);
  if (note) {
    doc.font("Helvetica").fontSize(7.5).fill(MUTED)
      .text(safe(note), MARGIN + 14, ctx.y + 26,
        { width: ctx.W - 220 });
  }
  doc.font("Helvetica-Bold").fontSize(16).fill(NAVY)
    .text(money(total, currency), MARGIN, ctx.y + 13,
      { width: ctx.W - 14, align: "right" });
  ctx.y += 54;
}

/**
 * The flight itinerary, drawn — big airport codes, a route line with
 * end caps, times and dates under each end, carrier line beneath. One
 * card per segment; multi-city reads top to bottom. Understandable
 * without reading a paragraph, per the brief.
 */
function flightTimeline(ctx, segments) {
  const { doc } = ctx;
  segments.forEach((s, i) => {
    ensure(ctx, 96);
    const top = ctx.y;
    doc.roundedRect(MARGIN, top, ctx.W, 86, 6).fill(PANEL);
    // Segment tag + carrier
    doc.font("Helvetica-Bold").fontSize(7.5).fill(BLUE)
      .text(segments.length > 1 ? `SEGMENT ${i + 1}` : "ITINERARY",
        MARGIN + 14, top + 10, { characterSpacing: 1 });
    const carrier = [s.airline, s.flightNumber].filter(Boolean).join("  ");
    if (carrier) {
      doc.font("Helvetica-Bold").fontSize(9).fill(INK)
        .text(safe(carrier), MARGIN + 14, top + 10,
          { width: ctx.W - 28, align: "right" });
    }
    // Route line
    const lineY = top + 44;
    const x1 = MARGIN + 110;
    const x2 = MARGIN + ctx.W - 110;
    doc.moveTo(x1, lineY).lineTo(x2, lineY).lineWidth(1.2).stroke(BLUE);
    doc.circle(x1, lineY, 3).fill(BLUE);
    doc.circle(x2, lineY, 3).lineWidth(1.2).fillAndStroke("#ffffff", BLUE);
    const middle = [s.duration,
      s.stops === 0 || s.stops === "0" ? "Direct"
        : s.stops ? `${s.stops} stop${Number(s.stops) > 1 ? "s" : ""}` : ""]
      .filter(Boolean).join("  -  ");
    if (middle) {
      doc.font("Helvetica").fontSize(7.5).fill(MUTED)
        .text(safe(middle), x1, lineY - 14,
          { width: x2 - x1, align: "center" });
    }
    // Endpoints: code big, time + date beneath
    const endpoint = (x, code, time, date, align) => {
      doc.font("Helvetica-Bold").fontSize(17).fill(NAVY)
        .text(safe(code || "—"), x, lineY - 10, { width: 96, align });
      doc.font("Helvetica-Bold").fontSize(9).fill(INK)
        .text(safe(time || ""), x, lineY + 10, { width: 96, align });
      doc.font("Helvetica").fontSize(7.5).fill(MUTED)
        .text(safe(date || ""), x, lineY + 22, { width: 96, align });
    };
    endpoint(MARGIN + 12, s.from, s.departTime, s.departDate, "left");
    endpoint(MARGIN + ctx.W - 108, s.to, s.arriveTime, s.arriveDate,
      "right");
    // Cabin / baggage strip
    const strip = [s.cabin, s.baggage ? `Baggage ${s.baggage}` : ""]
      .filter(Boolean).join("   -   ");
    if (strip) {
      doc.font("Helvetica").fontSize(8).fill(MUTED)
        .text(safe(strip), MARGIN + 14, top + 70,
          { width: ctx.W - 28, align: "center" });
    }
    ctx.y = top + 94;
  });
}

/** Small print, then the buffered pages get their page numbers and the
 *  document closes into a Buffer. */
function finish(ctx, { terms = "" } = {}) {
  const { doc } = ctx;
  if (terms) {
    section(ctx, "Terms");
    ensure(ctx, 40);
    doc.font("Helvetica").fontSize(8).fill(MUTED)
      .text(safe(terms), MARGIN, ctx.y, { width: ctx.W });
    ctx.y += doc.heightOfString(safe(terms), { width: ctx.W }) + 6;
  }
  const range = doc.bufferedPageRange();
  for (let i = range.start; i < range.start + range.count; i++) {
    doc.switchToPage(i);
    // Same page-break trap as the chrome: the stamp sits below the
    // bottom margin, so the margin is zeroed while it is placed.
    const savedBottom = doc.page.margins.bottom;
    doc.page.margins.bottom = 0;
    doc.font("Helvetica").fontSize(7.5).fill(FAINT)
      .text(`Page ${i - range.start + 1} of ${range.count}`,
        MARGIN, doc.page.height - FOOTER_H + 34,
        { width: ctx.W, align: "center" });
    doc.page.margins.bottom = savedBottom;
  }
  return new Promise((resolve, reject) => {
    const chunks = [];
    doc.on("data", (c) => chunks.push(c));
    doc.on("end", () => resolve(Buffer.concat(chunks)));
    doc.on("error", reject);
    doc.end();
  });
}

module.exports = { openDocument, section, kvRows, table, pricePanel,
  flightTimeline, finish, ensure, safe, money, dateLine,
  COLORS: { NAVY, BLUE, INK, MUTED, LINE, PANEL } };
