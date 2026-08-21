/**
 * §14/§25 — the service voucher, rendered on the shared document theme.
 *
 * Same chrome, same type, same navy as the quotation and the invoice, so
 * the three documents a customer receives look like they came from one
 * company. The layout is different because the job is different: a
 * voucher is read standing up, at a counter, by someone who needs one
 * fact fast. The reference number is the loudest thing on the page —
 * where the quotation puts its price.
 *
 * The builder takes the MODEL, not the request: everything that decides
 * what may appear has already happened in voucher-model.js, including
 * dropping every supplier figure. There is no code path here that can
 * put an amount on the page.
 */

const { openDocument, section, kvRows, table, finish, ensure, safe,
  dateLine, COLORS } = require("./doc-theme.js");

const MARGIN = 46;

/** The reference block: the one thing a hotel clerk is looking for. */
function referenceBanner(ctx, model) {
  const { doc } = ctx;
  const h = 58;
  doc.roundedRect(MARGIN, ctx.y, ctx.W, h, 6).fill(COLORS.NAVY);
  doc.font("Helvetica").fontSize(7.5).fill("#9fc3e8")
    .text("SUPPLIER CONFIRMATION REFERENCE", MARGIN + 16, ctx.y + 11,
      { characterSpacing: 1.2 });
  doc.font("Helvetica-Bold").fontSize(20).fill("#ffffff")
    .text(safe(model.supplierReference || "-"), MARGIN + 16, ctx.y + 25,
      { width: ctx.W - 220 });
  doc.font("Helvetica").fontSize(7.5).fill("#9fc3e8")
    .text("OUR REFERENCE", MARGIN, ctx.y + 11,
      { width: ctx.W - 16, align: "right", characterSpacing: 1.2 });
  doc.font("Helvetica-Bold").fontSize(11).fill("#ffffff")
    .text(safe(model.requestNumber || "-"), MARGIN, ctx.y + 26,
      { width: ctx.W - 16, align: "right" });
  ctx.y += h + 6;
}

/** Travellers as a table when passports were typed, a list when not. */
function travellerBlock(ctx, model) {
  const people = model.travellers || [];
  if (!people.length) return;
  section(ctx, "Travellers");
  const anyPassport = people.some((p) => p.passport);
  if (anyPassport) {
    table(ctx, [
      { label: "#", width: 30 },
      { label: "Name as it appears on the passport", width: ctx.W - 190 },
      { label: "Passport number", width: 160 },
    ], people.map((p, i) => [`${i + 1}`, p.name, p.passport || "-"]));
    return;
  }
  kvRows(ctx, people.map((p, i) => [`Traveller ${i + 1}`, p.name]),
    { labelWidth: 110 });
}

/**
 * The 24h line, as a strip rather than a section.
 *
 * A section heading plus a body line costs about fifty points, which was
 * the difference between a one-page hotel voucher and a two-page one —
 * and a voucher whose second page is nothing but terms is a voucher a
 * clerk prints half of. It also reads better loud: this is the line
 * someone looks for at 3am, not a paragraph.
 */
function emergencyStrip(ctx, model) {
  const { doc } = ctx;
  const h = 30;
  ensure(ctx, h + 8);
  ctx.y += 8;
  doc.roundedRect(MARGIN, ctx.y, ctx.W, h, 5).fill(COLORS.PANEL);
  doc.font("Helvetica-Bold").fontSize(8).fill(COLORS.BLUE)
    .text("IF ANYTHING GOES WRONG", MARGIN + 12, ctx.y + 7,
      { characterSpacing: 1 });
  doc.font("Helvetica-Bold").fontSize(10).fill(COLORS.NAVY)
    .text(safe(model.emergencyContact), MARGIN + 12, ctx.y + 17,
      { width: ctx.W - 24 });
  ctx.y += h + 4;
}

/**
 * The voucher's terms, as fine print rather than as a section.
 *
 * `finish({terms})` renders them under a full "TERMS" heading, which is
 * right on a quotation — where the terms are the commercial offer — and
 * costs about seventy points here. Seventy points was the difference
 * between a one-page hotel voucher and a two-page one whose second page
 * held nothing but boilerplate, and a clerk handed two pages prints one.
 *
 * The wording is deliberately not configurable per document. A voucher's
 * terms are about the voucher, not about the sale; an operator editing
 * them per request is how a voucher ends up promising something nobody
 * agreed to.
 */
function fineprint(ctx) {
  const { doc } = ctx;
  const text = "This voucher confirms a booking made through MavensFly " +
    "Travel & Tours (Pvt) Ltd. Present it together with the traveller's " +
    "passport. It is not a receipt and carries no price. Amendments and " +
    "cancellations follow the supplier's own policy as stated above; " +
    "contact us before dealing with the supplier directly so we can act " +
    "on your behalf.";
  // The font has to be selected BEFORE measuring: heightOfString uses
  // whatever face and size are current, and the emergency strip above
  // leaves 10pt bold set — which measured this paragraph half as tall
  // again as it renders, and pushed a one-page voucher onto two.
  doc.font("Helvetica").fontSize(7).fill(COLORS.MUTED);
  const h = doc.heightOfString(text, { width: ctx.W });
  ensure(ctx, h + 10);
  ctx.y += 8;
  doc.text(text, MARGIN, ctx.y, { width: ctx.W });
  ctx.y += h + 4;
}

/**
 * Renders the voucher. Refuses to render one that is not issuable —
 * every caller has already checked, and a builder that would happily
 * produce a voucher with no booking behind it is one refactor away from
 * doing exactly that.
 */
async function buildVoucherPdf(model, { branding = {} } = {}) {
  if (!model || !model.issuable) {
    throw new Error("voucher not issuable: " +
      ((model && model.blockers) || ["no model"]).join(" "));
  }
  const ctx = openDocument({
    docType: model.title,
    number: model.number,
    status: "CONFIRMED",
    branding,
  });

  referenceBanner(ctx, model);

  section(ctx, "Issued to");
  kvRows(ctx, [
    ["Customer", model.customer.name],
    ["Contact", model.customer.phone],
    ["Email", model.customer.email],
    ["Service", model.serviceLabel],
    ["Issued on", dateLine(new Date(model.issuedOn))],
  ].filter(([, v]) => safe(v)), { labelWidth: 110 });

  travellerBlock(ctx, model);

  if (model.rows.length) {
    section(ctx, "Booking details");
    kvRows(ctx, model.rows, { labelWidth: 150 });
  }

  if (model.notes) {
    section(ctx, "Important notes");
    ctx.doc.font("Helvetica").fontSize(9).fill(COLORS.INK)
      .text(safe(model.notes), MARGIN, ctx.y, { width: ctx.W });
    ctx.y += ctx.doc.heightOfString(safe(model.notes),
      { width: ctx.W }) + 6;
  }

  emergencyStrip(ctx, model);

  fineprint(ctx);
  return finish(ctx);
}

module.exports = { buildVoucherPdf };
