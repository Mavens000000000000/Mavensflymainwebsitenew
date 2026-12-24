/**
 * M6 (2026-12-07) — Copy link for native quotations, without Drive
 * and without a server PDF port.
 *
 * ── WHY A SUMMARY PAGE, NOT A SERVER PDF ────────────────────────────
 *
 * Native quotations render their PDF in the browser (Dart:
 * document_pdf.dart + premium/simple themes, English/Urdu). There is
 * no server renderer for them — `functions/quote-pdf.js` serves
 * hotelRequests only. Porting the Dart builder to JS would duplicate
 * ~3,700 lines (two themes, per-quotation language, Urdu shaping that
 * pdfkit/Helvetica cannot do) and the two renderers would drift —
 * the customer would hold a document that does not match the one the
 * desk downloaded. That port is scoped in
 * `~/workspace/mavensfly/az-perfection-2026-12-07/area-m6-rules.md`,
 * not attempted here.
 *
 * What Copy link actually needs is a URL a customer can open. This
 * module provides the smallest safe one: a tokenised, read-only HTML
 * SUMMARY of the saved quotation, rendered server-side from the
 * stored `quotations/{number}` document.
 *
 * ── SAFETY, BY CONSTRUCTION ─────────────────────────────────────────
 *
 *   * The URL carries the quotation number AND a 128-bit key
 *     (`shareKey`, minted once, `ensureShareKey` — the same pattern as
 *     `ensurePdfKey` in quote-view.js). The number alone opens
 *     nothing; wrong number and wrong key are the same 404 page.
 *   * The page shows only what the customer PDF shows: customer name,
 *     trip facts, descriptive service lines, validity, and the Summary
 *     (total, per person, both in riyals, the exchange rate). It never
 *     shows contact details, line rates, costs, vendors or margins —
 *     there is no parameter through which they could enter
 *     `buildShareModel`.
 *   * Money is never recomputed here. The server stores the client's
 *     totals verbatim (`totalsSource: "client"`, quotation-native.js)
 *     because the sheet's pricing grammar is unverified (V-19); this
 *     page prints the stored total or says it is not set yet, and
 *     quotation-summary.js shares that total out and turns it into
 *     riyals by the rule of the PDF. Per-line amounts are deliberately
 *     absent for the same reason.
 *   * Every stored string is HTML-escaped before it reaches the page
 *     (staff-typed text must not become markup in a customer's tab).
 *   * Nothing is stored anywhere new: no Drive file, no PDF blob —
 *     the page is rendered per request from Firestore.
 *
 * Revocation: `ensureShareKey(..., { rotate: true })` mints a fresh
 * key, which kills every previously copied link for that quotation.
 */

const crypto = require("node:crypto");
const { quotationSummary } = require("./quotation-summary.js");

/** 128 bits, hex — the same strength as pdfKey / view tokens. */
function mintShareKey() {
  return crypto.randomBytes(16).toString("hex");
}

const KEY_RE = /^[a-f0-9]{32}$/;

/** Constant-time key check. A malformed or missing key never matches. */
function shareKeyMatches(stored, presented) {
  const a = String(stored || "");
  const b = String(presented || "");
  if (!KEY_RE.test(a) || !KEY_RE.test(b)) return false;
  return crypto.timingSafeEqual(Buffer.from(a), Buffer.from(b));
}

/**
 * The per-quotation share key, minted once and reused — the
 * `ensurePdfKey` discipline applied to `quotations/{number}`:
 * re-read before minting (another press may have minted first), and
 * never mint for a document that does not exist (a key pointing at
 * nothing just moves the dead end one hop further along).
 *
 * @returns the key, or "" if it could not be established.
 */
async function ensureShareKey(db, number, data, { rotate = false } = {}) {
  try {
    if (!number) return "";
    const ref = db.collection("quotations").doc(String(number));
    if (!rotate) {
      const existing = String((data && data.shareKey) || "");
      if (KEY_RE.test(existing)) return existing;
      const snap = await ref.get();
      if (!snap.exists) return "";
      const fresh = String((snap.data() || {}).shareKey || "");
      if (KEY_RE.test(fresh)) return fresh;
    } else {
      const snap = await ref.get();
      if (!snap.exists) return "";
    }
    const key = mintShareKey();
    await ref.update({ shareKey: key }).catch(() => {});
    // Confirm the write landed; a key that exists only in this return
    // value would hand the customer a dead link.
    const check = await ref.get().catch(() => null);
    const stored = String(((check && check.data()) || {}).shareKey || "");
    return stored === key ? key : (KEY_RE.test(stored) ? stored : "");
  } catch {
    return "";
  }
}

const esc = (v) => String(v ?? "")
  .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
  .replace(/"/g, "&quot;").replace(/'/g, "&#39;");

const str = (v) => String(v ?? "").trim();
const num = (v) => {
  const n = Number(v);
  return Number.isFinite(n) ? n : 0;
};
const money = (n) => `PKR ${Number(n || 0).toLocaleString("en-PK")}`;

/**
 * Customer-safe projection of one `quotations/{number}` document.
 * Mirrors `quotationListSummary`'s fallbacks (customer / net total /
 * pax from the nested payload when the top level is empty) so the
 * page and the console list can never disagree. Descriptive lines
 * only — no rates, no amounts (see the header: money is stored, not
 * recomputed).
 */
function buildShareModel(doc, id) {
  const d = doc || {};
  const q = (d.quotation && typeof d.quotation === "object")
    ? d.quotation : {};
  const pricing = (q.pricing && typeof q.pricing === "object")
    ? q.pricing : {};
  const trip = (q.trip && typeof q.trip === "object") ? q.trip : {};
  const lines = (q.lines && typeof q.lines === "object") ? q.lines : {};
  const list = (v) => (Array.isArray(v) ? v : []);

  const hasTotals = pricing.netTotalPkr !== undefined &&
    pricing.netTotalPkr !== null || d.totalsSource === "client";
  let netTotalPkr = num(d.netTotalPkr);
  if (netTotalPkr === 0) netTotalPkr = num(pricing.netTotalPkr);

  let totalPax = num(d.totalPax);
  if (totalPax === 0) {
    totalPax = num(trip.adults) + num(trip.children) + num(trip.infants);
  }

  const sections = [];
  const hotels = list(lines.hotels).map((h) => ({
    title: str(h.hotel) || "Hotel",
    detail: [str(h.city), str(h.roomType),
      str(h.checkIn) && str(h.checkOut)
        ? `${str(h.checkIn)} to ${str(h.checkOut)}` : "",
      num(h.rooms) ? `${num(h.rooms)} room${num(h.rooms) > 1 ? "s" : ""}` : "",
    ].filter(Boolean).join(" · "),
  }));
  if (hotels.length) sections.push({ title: "Accommodation", lines: hotels });

  const visas = list(lines.visas).map((v) => ({
    title: str(v.visaType) || "Visa",
    detail: [str(v.duration), str(v.category),
      num(v.pax) ? `${num(v.pax)} traveller${num(v.pax) > 1 ? "s" : ""}` : "",
    ].filter(Boolean).join(" · "),
  }));
  if (visas.length) sections.push({ title: "Visa", lines: visas });

  const transport = list(lines.transport).map((t) => ({
    title: str(t.service) || "Transport",
    detail: [str(t.route), str(t.vehicle), str(t.date),
      num(t.qty) ? `Qty ${num(t.qty)}` : "",
    ].filter(Boolean).join(" · "),
  }));
  if (transport.length) {
    sections.push({ title: "Ground Transport", lines: transport });
  }

  const services = list(lines.services).map((s) => ({
    title: str(s.service) || "Service",
    detail: [str(s.route) || str(s.details), str(s.date),
      num(s.qty) ? `Qty ${num(s.qty)}` : "",
    ].filter(Boolean).join(" · "),
  }));
  if (services.length) sections.push({ title: "Services", lines: services });

  return {
    number: str(d.number) || str(id),
    date: typeof d.date === "string" ? d.date : "",
    customer: str(d.customer) || str((q.customer || {}).name),
    status: str(d.status) || str(q.status),
    totalPax,
    validUntil: str(q.validUntil),
    sections,
    netTotalPkr: hasTotals ? netTotalPkr : null,
    summary: hasTotals ? quotationSummary(d) : null,
    paymentReceivedPkr: hasTotals ? num(d.paymentReceivedPkr) : null,
    remainingPkr: hasTotals && d.remainingPkr !== null &&
      d.remainingPkr !== undefined ? num(d.remainingPkr) : null,
  };
}

/**
 * The summary page. MavensFLY tokens (#102748 / #004577, doc-theme.js),
 * no external resources, print-friendly. Honest labelling: this is a
 * summary — the full PDF is available from the desk on request.
 */
function renderShareHtml(m) {
  const status = str(m.status);
  const banner = status === "Expired"
    ? '<p class="banner warn">This quotation has expired. ' +
      "Please contact us for a fresh rate.</p>"
    : status === "Cancelled"
      ? '<p class="banner warn">This quotation was cancelled. ' +
        "Please contact us if you still wish to travel.</p>"
      : status === "Draft"
        ? '<p class="banner">This quotation is still being prepared ' +
          "by our team.</p>"
        : "";
  const facts = [
    ["Quotation", m.number],
    ["Prepared for", m.customer],
    ["Issue date", m.date],
    ["Travellers", m.totalPax ? String(m.totalPax) : ""],
    ["Valid until", m.validUntil],
    ["Status", status],
  ].filter(([, v]) => str(v))
    .map(([k, v]) =>
      `<div class="row"><span>${esc(k)}</span><strong>${esc(v)}</strong></div>`)
    .join("");
  const sections = (m.sections || []).map((s) =>
    `<h2>${esc(s.title)}</h2>` + (s.lines || []).map((l) =>
      `<div class="line"><strong>${esc(l.title)}</strong>` +
      (l.detail ? `<div class="muted">${esc(l.detail)}</div>` : "") +
      "</div>").join("")).join("");
  // Every figure in a bar of its own, all of one size, each said once;
  // the rate they were turned at once under them. On a phone the label
  // breaks before "(5 travellers)" or "in SAR", never inside them. Where
  // the figure finds no room beside its label it stands under it, whole: a
  // phone may be narrow, or its owner reads with large letters. A long
  // label ("infants not counted") takes the width for itself at once.
  const bar = ([label, amount]) => '<div class="bar">' +
    (label.length > 32 ? '<span class="long">' : "<span>") +
    esc(label).replace(/\((\d+) /, "($1&nbsp;")
      .replace(/ in SAR$/, " in&nbsp;SAR") +
    `</span><strong>${esc(amount)}</strong></div>`;
  const total = "<h2>Summary</h2>" + (!m.summary
    ? bar(["Total amount", "To be confirmed"])
    : m.summary.bars.map(bar).join("") +
      (m.summary.rate
        ? `<p class="muted rate">Exchange rate: ${esc(m.summary.rate)}</p>`
        : "") +
      (m.paymentReceivedPkr
        ? `<div class="row"><span>Received</span>` +
          `<strong>${esc(money(m.paymentReceivedPkr))}</strong></div>` +
          (m.remainingPkr !== null && m.remainingPkr !== undefined
            ? `<div class="row"><span>Remaining</span>` +
              `<strong>${esc(money(m.remainingPkr))}</strong></div>`
            : "")
        : ""));
  return "<!doctype html><html lang=\"en\"><head><meta charset=utf-8>" +
    "<meta name=viewport content='width=device-width,initial-scale=1'>" +
    `<title>MavensFly Quotation ${esc(m.number)}</title><style>` +
    "*{box-sizing:border-box}body{margin:0;font-family:system-ui," +
    "-apple-system,'Segoe UI',sans-serif;background:#f3f6f9;color:#1c2733}" +
    "main{max-width:40rem;margin:0 auto;padding:1.25rem}" +
    "header{background:#102748;color:#fff;border-radius:10px;" +
    "padding:1.25rem}header .brand{font-weight:700;letter-spacing:.04em}" +
    "header .sub{color:#bcd2e8;font-size:.85rem;margin-top:.25rem}" +
    "section{background:#fff;border:1px solid #d9dee5;border-radius:10px;" +
    "padding:1.25rem;margin-top:1rem}h2{font-size:.8rem;letter-spacing:.08em;" +
    "text-transform:uppercase;color:#004577;margin:1rem 0 .5rem}" +
    "h2:first-child{margin-top:0}.row{display:flex;justify-content:" +
    "space-between;gap:1rem;padding:.35rem 0;border-bottom:1px solid #eef1f5}" +
    ".row span{color:#5d6570}.line{padding:.5rem 0;border-bottom:1px " +
    "solid #eef1f5}.muted{color:#5d6570;font-size:.9rem;margin-top:.15rem}" +
    ".bar{display:flex;flex-wrap:wrap;align-items:center;" +
    "gap:.15rem .6rem;background:#102748;color:#fff;border-radius:6px;" +
    "padding:.7rem .75rem;margin-top:.3rem;font-weight:700;" +
    "font-size:1.05rem;line-height:1.3;-webkit-print-color-adjust:exact;" +
    "print-color-adjust:exact}" +
    ".bar span{flex:1 1 8.5rem;max-width:max-content}" +
    ".bar .long{flex-basis:min(100%,20rem)}" +
    ".bar strong{flex:none;max-width:100%;margin-left:auto;font:inherit;" +
    "text-align:right;font-variant-numeric:tabular-nums}" +
    ".rate{margin:.5rem 0 .25rem}" +
    ".banner{background:#eef4fb;border:1px solid #bcd2e8;border-radius:8px;" +
    "padding:.75rem 1rem}.banner.warn{background:#fdf3e7;border-color:#e8cfa8}" +
    "footer{color:#5d6570;font-size:.85rem;text-align:center;padding:1.25rem}" +
    "a{color:#004577}@media print{body{background:#fff}section{border:0}}" +
    "</style></head><body><main>" +
    "<header><div class=\"brand\">MavensFLY Travel &amp; Tours</div>" +
    `<div class="sub">Quotation summary · ${esc(m.number)}</div></header>` +
    `<section>${banner}${facts}${sections}${total}` +
    '<p class="muted" style="margin-top:1rem">This page is a summary ' +
    "of your quotation. For the full document (PDF), reply on " +
    "WhatsApp and we will send it straight away.</p></section>" +
    "<footer>MavensFly Travel &amp; Tours (Pvt) Ltd · Lahore · " +
    '<a href="https://wa.me/923257359610">WhatsApp +92 325 7359610</a> · ' +
    "mavensflytravel.com</footer></main></body></html>";
}

module.exports = {
  mintShareKey, shareKeyMatches, ensureShareKey,
  buildShareModel, renderShareHtml,
};
