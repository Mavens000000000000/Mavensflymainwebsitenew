/**
 * The customer quotation as a PROPER DOCUMENT — the MavensFly proforma,
 * rendered on the shared document theme (doc-theme.js): branded chrome
 * on every page, a drawn flight itinerary with big airport codes and a
 * route line, service details as clean label/value rows, and the total
 * price as the loudest number on the page.
 *
 * Confidentiality by construction, unchanged: the builder takes the
 * request, the SELLING price, and the sanitised ticket — there is no
 * parameter through which a vendor name, vendor cost, or margin could
 * enter the document, and the rig asserts the rendered bytes.
 */

const { openDocument, section, kvRows, pricePanel, flightTimeline,
  finish, dateLine } = require("./doc-theme.js");

const safeStr = (v) => String(v ?? "").replace(/→/g, "-").trim();

/** Ticket map -> [label, value] rows, skipping blanks. The kv fallback
 *  for non-flight services, and the contract the rig pins. */
function detailRows(request, ticket) {
  const t = ticket || {};
  const rows = [];
  const add = (label, v) => {
    const s = safeStr(v);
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

/** The ticket reshaped into drawable segments (outbound + return; a
 *  ticket carrying an explicit `segments` array wins for multi-city). */
function ticketSegments(ticket) {
  const t = ticket || {};
  if (Array.isArray(t.segments) && t.segments.length) {
    return t.segments.map((s) => ({ ...s }));
  }
  const segs = [];
  if (t.fromAirport || t.toAirport || t.airline) {
    segs.push({ from: t.fromAirport, to: t.toAirport,
      departDate: t.departDate, departTime: t.departTime,
      arriveDate: t.arriveDate, arriveTime: t.arriveTime,
      duration: t.duration, stops: t.stops, airline: t.airline,
      flightNumber: t.flightNumber, cabin: t.cabin, baggage: t.baggage });
  }
  if (t.returnDepartDate || t.returnAirline || t.returnFlightNumber) {
    segs.push({ from: t.toAirport, to: t.fromAirport,
      departDate: t.returnDepartDate, departTime: t.returnDepartTime,
      arriveDate: t.returnArriveDate, arriveTime: t.returnArriveTime,
      airline: t.returnAirline || t.airline,
      flightNumber: t.returnFlightNumber, cabin: t.cabin });
  }
  return segs;
}

/** Quantity context for the price block — honest lines only, no
 *  invented unit math (the selling total is the one number we hold). */
function quantityLines(request, ticket) {
  const d = { ...(request.details || {}), ...request };
  const lines = [];
  const add = (label) => lines.push({ label, amount: "", muted: true });
  const n = (v) => (Number.isFinite(Number(v)) && Number(v) > 0
    ? Number(v) : null);
  if (n(d.adults)) add(`${n(d.adults)} adult${n(d.adults) > 1 ? "s" : ""}` +
    (n(d.children) ? ` - ${n(d.children)} child` +
      (n(d.children) > 1 ? "ren" : "") : ""));
  if (n(d.nights)) add(`${n(d.nights)} night${n(d.nights) > 1 ? "s" : ""}` +
    (n(d.rooms) ? ` - ${n(d.rooms)} room${n(d.rooms) > 1 ? "s" : ""}` : ""));
  if (!lines.length && ticket && ticket.cabin) {
    add(`${ticket.cabin} class`);
  }
  return lines;
}

/**
 * Renders the proforma quotation from the SERVICE-AWARE document model
 * (quote-doc-model.js) — the request's own structured submission, the
 * desk-reviewed ticket, and the selected quote's commercial facts, per
 * service. Returns a Promise<Buffer>.
 *
 * Signature is backward compatible: existing callers pass (request,
 * rate, ticket); richer callers add opts {quote, serviceKey,
 * registryEntry, payment}.
 */
async function buildQuotationPdf(request, ratePkr, ticket = null,
  opts = {}) {
  // eslint-disable-next-line global-require
  const { buildDocModel, bookingFromRequest } =
    require("./quote-doc-model.js");
  const model = buildDocModel(request, ratePkr, {
    ticket, quote: opts.quote || null,
    // §8 — once a supplier has filed a booking and the AI has read it,
    // the document describes what EXISTS, not what we proposed.
    booking: opts.booking !== undefined
      ? opts.booking : bookingFromRequest(request),
    serviceKey: opts.serviceKey || "",
    registryEntry: opts.registryEntry || null,
    registry: opts.registry || null,
    quotationLabel: opts.quotationLabel || "",
  });

  // Admin-controlled wording (settings/docs, loaded by the caller):
  // terms, validity fallback and footer lines — §21 of the engine
  // brief, "without developer intervention". Absent keys fall back to
  // the built-in defaults, so an empty settings doc changes nothing.
  const branding = opts.branding || {};
  const brandingStr = (v) => safeStr(v ?? "");

  const ctx = openDocument({
    docType: "Quotation",
    // The quotation's own reference when it has one, the request
    // number when it does not. Never both — that was the §25 double.
    number: model.quotationLabel || model.number,
    status: model.status,
    branding,
  });

  section(ctx, "Prepared for");
  kvRows(ctx, [
    [model.preparedForLabel, model.preparedFor],
    ["Issue date", dateLine()],
    ["Service", model.serviceName],
    // Shown only when the header is carrying the QUOTATION's number, so
    // the customer can still quote the request. When the header already
    // is the request number this row would print it twice on one page.
    ...(model.quotationLabel ? [["Request", model.number]] : []),
    ...(model.destination ? [["Destination", model.destination]] : []),
    ...(model.validity ? [["Valid until", model.validity]] : []),
  ].filter(([, v]) => safeStr(v)));

  for (const s of model.sections) {
    section(ctx, s.title);
    if (s.kind === "itinerary") {
      flightTimeline(ctx, s.segments);
    } else if (s.kind === "list") {
      kvRows(ctx, s.items.map((i) => ["-", i]), { labelWidth: 16 });
    } else {
      kvRows(ctx, s.rows);
    }
  }

  section(ctx, "Price");
  const paxLines = model.paxSummary
    ? [{ label: model.paxSummary, amount: "", muted: true }] : [];
  pricePanel(ctx, paxLines, model.totalPkr, {
    totalLabel: "TOTAL PRICE",
    note: (model.validity
      ? `Valid until ${model.validity}. `
      : brandingStr(branding.quotationValidity)
        ? `Valid for ${brandingStr(branding.quotationValidity)}. ` : "") +
      "All-inclusive as itemised above. To confirm, reply on " +
      "WhatsApp or email.",
  });

  if (opts.payment && (opts.payment.bankName || opts.payment.iban)) {
    section(ctx, "Payment");
    kvRows(ctx, [
      ["Bank", safeStr(opts.payment.bankName)],
      ["Account title", safeStr(opts.payment.accountTitle)],
      ["IBAN / Account", safeStr(opts.payment.iban)],
    ].filter(([, v]) => v));
  }

  return finish(ctx, {
    terms: brandingStr(branding.quotationTerms) ||
      "Fares and availability are subject to change until " +
      "ticketed. This quotation is valid for 24 hours or until " +
      "seats/rooms are sold, whichever comes first. To confirm, reply " +
      "on WhatsApp (wa.me/923257359610) or email " +
      "ticketing@mavensflytravel.com and our team will guide you " +
      "through payment and ticketing.",
  });
}

module.exports = { buildQuotationPdf, detailRows, ticketSegments };
