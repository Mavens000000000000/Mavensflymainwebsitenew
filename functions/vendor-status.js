/**
 * What the vendor's sheet says happened to their quotation.
 *
 * Until this module existed the Status column only moved between
 * AWAITING VENDOR RESPONSE and RECEIVED. A supplier who sent us a price
 * learned nothing further — not whether it won, lost, or was still
 * being compared — so the only way to find out was to ring the desk.
 * That phone call is exactly what the sheet is supposed to replace.
 *
 * ── SELECTED IS NOT WON ────────────────────────────────────────────────
 *
 * The distinction is the whole point of this file, and getting it wrong
 * is expensive in both directions.
 *
 *   Quotation Selected   WE picked this vendor's price as the one to
 *                        quote the customer. Nothing is sold yet. The
 *                        customer may never confirm.
 *   Quotation Lost       We picked someone else's price for this
 *                        request. Said plainly and immediately, because
 *                        a supplier holding space for a booking that is
 *                        never coming loses money on our behalf.
 *   Quotation Won        The CUSTOMER confirmed. This is a sale, and
 *                        the vendor may act on it.
 *
 * Marking Won at selection time would tell a supplier to hold inventory
 * — or start ticketing — against a quotation the customer has not yet
 * accepted. Marking it only at selection would leave a real sale
 * looking provisional. Two different events, two different words.
 */

/** The vendor-facing vocabulary. One place, so the sheet, the WhatsApp
 *  template and the desk can never drift apart. */
const VENDOR_STATUS = {
  awaiting: "AWAITING VENDOR RESPONSE",
  received: "RECEIVED",
  selected: "QUOTATION SELECTED",
  lost: "QUOTATION LOST",
  won: "QUOTATION WON — CONFIRMED",
  needBooking: "NEED BOOKING",
  bookingReceived: "BOOKING RECEIVED",
  paymentReceived: "PAYMENT RECEIVED — PLEASE ISSUE",
  issued: "ISSUED",
  cancelled: "REQUEST CANCELLED",
};

/** Human note written beside the status, so the row explains itself. */
const STATUS_NOTE = {
  [VENDOR_STATUS.selected]:
    "Your quotation has been selected and sent to the customer. Please " +
    "hold this rate — we will confirm as soon as the customer responds.",
  [VENDOR_STATUS.lost]:
    "This request has been quoted from another supplier. No action " +
    "needed, and you may release any space held. Thank you for quoting.",
  [VENDOR_STATUS.won]:
    "The customer has CONFIRMED this booking. Please proceed as agreed.",
  [VENDOR_STATUS.needBooking]:
    "Please create the reservation against your selected quotation and " +
    "record the booking reference in this row.",
  [VENDOR_STATUS.bookingReceived]:
    "Booking received, thank you. Please hold it and do NOT issue until " +
    "this row says payment has been received.",
  [VENDOR_STATUS.paymentReceived]:
    "Payment received. Please issue now, then put the issued document " +
    "back in the booking columns and tick Booking submitted again.",
  [VENDOR_STATUS.issued]:
    "Issued and received, thank you. Nothing further is needed on this " +
    "request.",
  [VENDOR_STATUS.cancelled]:
    "This request has been cancelled. No action needed.",
};

/**
 * Push one status into one vendor's sheet row.
 *
 * Failures are RETURNED, never thrown: a supplier's sheet being
 * unreachable must not abort the loop that is telling the other
 * suppliers they lost, and must not take down the customer-quotation
 * path this hangs off.
 */
async function pushVendorStatus(deps, {
  sheetId, tab, requestId, status, note, clearBooking = false,
}) {
  const { gatewayUrl, token, postGateway } = deps;
  if (!gatewayUrl || !token) {
    return { ok: false, error: "gateway not configured" };
  }
  if (!sheetId || !tab || !requestId) {
    return { ok: false, error: "missing sheetId/tab/requestId" };
  }
  try {
    const r = await postGateway(gatewayUrl, {
      token,
      action: "setRequestStatus",
      sheetId,
      tab,
      requestId,
      status,
      ...(note ? { note } : {}),
      ...(clearBooking ? { clearBooking: true } : {}),
    });
    const parsed = r && r.parsed;
    if (r && r.ok && parsed && parsed.ok) {
      return { ok: true, updated: parsed.updated || 0,
        found: parsed.found === true };
    }
    return { ok: false,
      error: (parsed && parsed.error) || `gateway ${r && r.status}` };
  } catch (e) {
    return { ok: false, error: String(e && e.message ? e.message : e) };
  }
}

/**
 * The admin picked a winner: tell every vendor where they stand.
 *
 * `fanoutVendors` is the fan-out record's vendor list — the suppliers
 * who were actually ASKED. Anyone asked gets an answer, including the
 * ones who never replied: silence from us is what makes a supplier stop
 * quoting for us at all.
 */
async function announceSelection(deps, {
  fanoutVendors, winnerVendorId, tab, requestId,
}) {
  const results = [];
  for (const v of (fanoutVendors || [])) {
    const id = String(v.vendor || v.id || "");
    const sheetId = v.sheetId || "";
    if (!sheetId) {
      results.push({ vendor: id, skipped: "no sheet" });
      continue;
    }
    const won = id && id === String(winnerVendorId || "");
    const status = won ? VENDOR_STATUS.selected : VENDOR_STATUS.lost;
    const r = await pushVendorStatus(deps, {
      sheetId, tab, requestId, status, note: STATUS_NOTE[status],
    });
    results.push({ vendor: id, status, ...r });
  }
  return results;
}

/**
 * The CUSTOMER confirmed. Only the selected vendor hears about it —
 * the losers were told at selection time and must not be pinged again.
 */
async function announceWon(deps, { vendor, tab, requestId }) {
  if (!vendor || !vendor.sheetId) {
    return { ok: false, error: "winning vendor has no sheet" };
  }
  return pushVendorStatus(deps, {
    sheetId: vendor.sheetId,
    tab,
    requestId,
    status: VENDOR_STATUS.won,
    note: STATUS_NOTE[VENDOR_STATUS.won],
  });
}

/**
 * The customer confirmed a price but wants a RESERVATION before paying.
 *
 * Distinct from Won on purpose. Won says "the sale is agreed, proceed as
 * agreed"; Need Booking says "hold a real seat/room under a PNR and give
 * me the reference" — the supplier has to do something specific and has
 * to write something back. Collapsing it into Won would leave a vendor
 * guessing whether we wanted a booking or an issue, which on a ticket is
 * the difference between a held fare and a charged one.
 *
 * Only the selected supplier is told. The others had their answer at
 * selection time.
 */
async function announceNeedBooking(deps, { vendor, tab, requestId, note }) {
  if (!vendor || !vendor.sheetId) {
    return { ok: false, error: "selected vendor has no sheet" };
  }
  return pushVendorStatus(deps, {
    sheetId: vendor.sheetId,
    tab,
    requestId,
    status: VENDOR_STATUS.needBooking,
    note: note || STATUS_NOTE[VENDOR_STATUS.needBooking],
  });
}

/**
 * §9 — the money has arrived: issue it.
 *
 * `clearBooking` is what makes the second half of the row usable again.
 * The vendor filed a reservation into the booking block and we stamped
 * it collected; now they must file the ISSUED document into the same
 * block, and a stamped row is one the Gateway will never hand back.
 * Clearing the tick and the pulled marker — and nothing else, so their
 * reference and their document stay visible — turns the block into the
 * ask it now is, without a second set of columns nobody would fill.
 */
async function announcePaymentReceived(deps, { vendor, tab, requestId, note }) {
  if (!vendor || !vendor.sheetId) {
    return { ok: false, error: "selected vendor has no sheet" };
  }
  return pushVendorStatus(deps, {
    sheetId: vendor.sheetId,
    tab,
    requestId,
    status: VENDOR_STATUS.paymentReceived,
    note: note || STATUS_NOTE[VENDOR_STATUS.paymentReceived],
    clearBooking: true,
  });
}

/** §10 — the ticket or voucher is issued. The last thing this row says. */
async function announceIssued(deps, { vendor, tab, requestId, note }) {
  if (!vendor || !vendor.sheetId) {
    return { ok: false, error: "selected vendor has no sheet" };
  }
  return pushVendorStatus(deps, {
    sheetId: vendor.sheetId,
    tab,
    requestId,
    status: VENDOR_STATUS.issued,
    note: note || STATUS_NOTE[VENDOR_STATUS.issued],
  });
}

module.exports = {
  VENDOR_STATUS, STATUS_NOTE, pushVendorStatus, announceSelection,
  announceWon, announceNeedBooking, announcePaymentReceived, announceIssued,
};
