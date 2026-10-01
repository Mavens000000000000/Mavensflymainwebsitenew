/**
 * When a quotation is selected — or the customer confirms — every
 * supplier who was asked finds out where they stand.
 *
 * This is the join between our records and the vendors' sheets. It
 * resolves the winner from the selected quote, resolves the sheet for
 * each supplier the request was actually fanned out to, and writes the
 * outcome into their row. It is deliberately separate from the customer
 * email: whether we email the customer is a marketing setting, whereas
 * whether a supplier who quoted for us finds out they lost is a matter
 * of not wasting their time and their held inventory.
 *
 * Nothing here throws at the caller. A supplier whose sheet is
 * unreachable must not stop the others being told, and must never take
 * down the selection path itself.
 */

const { announceSelection, announceWon, announceNeedBooking: pushNeedBooking,
  announcePaymentReceived: pushPaymentReceived,
  VENDOR_STATUS, STATUS_NOTE } = require("./vendor-status");
const { postGateway, normalise, normalizePhone, contactDetailsIn } =
  require("./request-fanout");
const { SERVICE_TABS } = require("./sheet-model");
const { loadRegistry } = require("./service-registry");
const { loadVendorTemplates, pickTemplate, templateVariables,
  requirementSummary, needBookingMessage, paymentReceivedMessage } =
  require("./wa-templates");

/** The vendor documents behind a fan-out record, sheet ids included.
 *  Reads `vendors` first and falls back to the pre-rename collection,
 *  the same order the fan-out and the pull use. */
async function resolveVendors(db, fanoutVendors) {
  const out = [];
  for (const v of (fanoutVendors || [])) {
    const id = String(v.vendor || "");
    if (!id) continue;
    let snap = await db.collection("vendors").doc(id).get();
    if (!snap.exists) {
      snap = await db.collection("hotelVendors").doc(id).get();
    }
    const d = snap.exists ? snap.data() || {} : {};
    out.push({ vendor: id, name: v.name || d.name || "",
      sheetId: d.sheetId || "",
      // Carried for the §5 booking message. The status writes ignore
      // them; nothing here is ever sent to a customer.
      phone: d.phone || v.phone || "",
      notifyWhatsApp: d.notifyWhatsApp !== false });
  }
  return out;
}

/** The tab a request's rows live in, from its stamped service key. */
function tabFor(serviceKey) {
  const svc = SERVICE_TABS[String(serviceKey || "")];
  return svc ? svc.tab : null;
}

/**
 * Where a campaign request's row actually lives.
 *
 * A campaign routed to its own book delivered the request THERE, not
 * to the vendor's sheet (request-fanout.js, deliverToVendor), and every
 * status push for it — QUOTATION SELECTED/LOST, NEED BOOKING, PAYMENT
 * RECEIVED — went to the vendor's own sheet, where the row never was:
 * setRequestStatus answered found:false and the supplier was told
 * nothing, while the desk read "ok". The fan-out uses the book only
 * when ONE supplier was chosen (a book holds one row per request), so
 * the same rule decides here: one supplier asked and a book on the
 * routing means the row is on the book.
 */
async function campaignBook(db, request, fanout) {
  const id = String((request && request.campaignId) ||
    (fanout && fanout.campaignId) || "");
  if (!id || !Array.isArray(fanout && fanout.vendors) ||
      fanout.vendors.length !== 1) {
    return null;
  }
  try {
    const snap = await db.collection("campaignRouting").doc(id).get();
    const r = (snap && snap.exists ? snap.data() : null) || {};
    const sheetId = String(r.sheetId || "");
    return sheetId ? { sheetId, tab: String(r.sheetTab || "") } : null;
  } catch {
    return null;
  }
}

/** The vendor as the push should see it: on the book, if there is one. */
const onBook = (vendor, book) =>
  (book && vendor ? { ...vendor, sheetId: book.sheetId } : vendor);

/** Shared gateway config + poster for the status writes. */
async function gatewayDeps(db) {
  const settings = (await db.doc("settings/integrations").get()).data() || {};
  return {
    gatewayUrl: settings.gatewayUrl || "",
    token: settings.sheetToken || "",
    postGateway,
  };
}

/**
 * Admin selected a quotation: winner gets SELECTED, everyone else who
 * was asked gets LOST. Recorded on the request so the desk can show
 * what the suppliers were told, and so a repeat selection is visible.
 */
async function announceQuoteSelection(db, requestId, request, { log } = {}) {
  const fanout = request.fanout || {};
  const tab = tabFor(fanout.serviceKey);
  const reference = request.requestRef || request.number || requestId;
  if (!tab) return { skipped: "no service tab" };
  if (!Array.isArray(fanout.vendors) || fanout.vendors.length === 0) {
    return { skipped: "no vendors were asked" };
  }

  // Which supplier's price we picked. The quote document is the only
  // place that mapping exists.
  let winnerVendorId = "";
  try {
    const q = await db.collection("hotelQuotes")
      .doc(String(request.selectedQuoteId || "")).get();
    winnerVendorId = String((q.data() || {}).vendorId || "");
  } catch { /* falls through: everyone is told "lost", which is safe */ }

  const deps = await gatewayDeps(db);
  const vendors = await resolveVendors(db, fanout.vendors);
  const book = await campaignBook(db, request, fanout);
  const results = await announceSelection(deps, {
    fanoutVendors: vendors.map((v) => onBook(v, book)),
    winnerVendorId,
    tab: (book && book.tab) || tab,
    requestId: reference,
  });
  if (log) {
    log.info("vendor outcome announced", {
      reference,
      selected: winnerVendorId || "(unresolved)",
      told: results.filter((r) => r.ok).length,
      failed: results.filter((r) => r.ok === false).length,
    });
  }
  // ── THIS WRITE IS THE GUARD ──────────────────────────────────────
  //
  // The comment below already says what this field is for. It was then
  // written with `.catch(() => {})`, so the guard could simply fail to
  // exist — and server/triggers.js rebuilds `prevSelected` from empty
  // on every boot, making `justSelected` true for the whole 365-day
  // window. The announcement re-runs, and pushVendorStatus sets the
  // Status column unconditionally: the WINNING supplier, whose row had
  // moved on to NEED BOOKING, then PAYMENT RECEIVED, then ISSUED, is
  // reset to "QUOTATION SELECTED — please hold this rate" on a booking
  // they have already ticketed. Every restart, until it writes.
  //
  // Retried, and when it still will not write the failure is LOGGED
  // with the reference, because the next restart will re-announce and
  // somebody should know why a supplier is about to be told to hold a
  // rate on a trip that has flown.
  const outcome = {
    at: new Date().toISOString(),
    selectedVendor: winnerVendorId,
    // WHICH selection this announcement was for — the restart guard
    // in server/triggers.js compares it so a boot replay never
    // re-WhatsApps every supplier about last week's outcome.
    selectedQuoteId: String(request.selectedQuoteId || ""),
    results,
  };
  let recorded = false;
  for (let attempt = 1; attempt <= 3 && !recorded; attempt++) {
    try {
      await db.collection("hotelRequests").doc(requestId)
        .update({ vendorOutcome: outcome });
      recorded = true;
    } catch (e) {
      if (attempt < 3) {
        await new Promise((r) => setTimeout(r, attempt * 250));
      } else if (log && log.error) {
        log.error("vendor outcome announced but NOT recorded", {
          reference, requestId,
          selected: winnerVendorId || "(unresolved)",
          error: String(e).slice(0, 200),
          consequence: "the restart guard is missing; the next boot " +
            "will announce this outcome again",
        });
      }
    }
  }
  return { results, winnerVendorId, recorded };
}

/**
 * The CUSTOMER confirmed. Only the selected supplier is told — the
 * others were given their answer at selection time and pinging them
 * again with a status about someone else's booking is noise.
 */
async function announceCustomerConfirmed(db, requestId, request,
  { log } = {}) {
  const fanout = request.fanout || {};
  const tab = tabFor(fanout.serviceKey);
  const reference = request.requestRef || request.number || requestId;
  const winnerVendorId =
    String((request.vendorOutcome || {}).selectedVendor || "");
  if (!tab || !winnerVendorId) {
    return { skipped: "no selected vendor recorded" };
  }
  const deps = await gatewayDeps(db);
  const [vendor] = await resolveVendors(db, [{ vendor: winnerVendorId }]);
  const book = await campaignBook(db, request, fanout);
  const r = await announceWon(deps, { vendor: onBook(vendor, book),
    tab: (book && book.tab) || tab, requestId: reference });
  if (log) {
    log.info("vendor told the customer confirmed", {
      reference, vendor: winnerVendorId, ok: r.ok === true,
    });
  }
  await db.collection("hotelRequests").doc(requestId).update({
    vendorWon: { at: new Date().toISOString(), vendor: winnerVendorId, ...r },
  }).catch(() => {});
  return r;
}

/**
 * §5 — NEED BOOKING. The client has accepted the price but wants a
 * reservation held before paying.
 *
 * One admin click has to do four things or it has done nothing:
 *   1. the selected vendor's sheet row reads NEED BOOKING,
 *   2. the vendor's phone tells them so,
 *   3. the message restates WHAT to book (same requirement lines as the
 *      sheet row — a supplier booking four days after quoting should not
 *      have to scroll a chat), and
 *   4. it says what to send back: a booking reference, and no issuing.
 *
 * The sheet write and the WhatsApp are reported SEPARATELY. They fail
 * independently, and an operator told "sent" when only the sheet moved
 * will assume the vendor has been reached.
 */
async function askSelectedVendor(db, requestId, request, opts, ask) {
  const { log, sendWhatsApp, twilioConfig, collection = "hotelRequests",
    note = "" } = opts;
  const fanout = request.fanout || {};
  const key = String(fanout.serviceKey || "");
  const tab = tabFor(key);
  const reference = request.requestRef || request.number || requestId;
  const winnerVendorId =
    String((request.vendorOutcome || {}).selectedVendor || "");
  if (!winnerVendorId) {
    // Deliberately a refusal, not a guess. Asking a supplier to act on
    // a quotation we never picked is worse than the operator seeing an
    // error and selecting one first.
    return { ok: false, skipped: "no selected vendor recorded — approve a "
      + "quotation first" };
  }
  if (!tab) return { ok: false, skipped: "no service tab for this request" };
  // The operator's note goes into the supplier's Notes cell and onto
  // the supplier's phone, word for word. Every other vendor payload is
  // gated by code, not by a helper line under a text field; this one
  // was not, and it is the field an operator reaches for when a
  // supplier asks "book it for whom?". Refused here — in the shared
  // engine, so the Coolify route and the Cloud Function cannot differ —
  // with a sentence the desk can act on.
  const found = contactDetailsIn(note,
    normalise(collection, requestId, request).customer);
  if (found) {
    return { ok: false, skipped: `the extra instruction carries ${found} ` +
      "— suppliers must never receive those. Reword it and send again." };
  }

  const deps = await gatewayDeps(db);
  const [vendor] = await resolveVendors(db, [{ vendor: winnerVendorId }]);
  const book = await campaignBook(db, request, fanout);
  const baseNote = STATUS_NOTE[ask.status] || "";
  const sheet = await ask.push(deps, {
    vendor: onBook(vendor, book), tab: (book && book.tab) || tab,
    requestId: reference,
    note: note ? `${baseNote} ${note}` : baseNote,
  });

  // ── The vendor's phone ────────────────────────────────────────────────
  let whatsapp = { ok: false, skipped: "not attempted" };
  const to = normalizePhone(vendor && vendor.phone);
  if (!sendWhatsApp || !twilioConfig) {
    whatsapp = { ok: false, skipped: "no WhatsApp sender wired" };
  } else if (!to) {
    whatsapp = { ok: false, skipped: "vendor has no usable phone number" };
  } else if (vendor.notifyWhatsApp === false) {
    whatsapp = { ok: false, skipped: "vendor opted out of WhatsApp" };
  } else {
    const registry = await loadRegistry(db).catch(() => ({}));
    const entry = registry[key] || null;
    const req = normalise(collection, requestId, request);
    const templates = await loadVendorTemplates(db);
    const tpl = pickTemplate(templates, key, ask.event);
    if (tpl && tpl.blocked) {
      // A registered template that cannot deliver must never be replaced
      // by a freeform business-initiated message — Meta drops those
      // outside the 24h window, and the operator would be told "sent".
      // `why` carries Meta's own words when Meta is the one refusing.
      whatsapp = { ok: false,
        error: `template_not_usable: WhatsApp template "${tpl.name}" ` +
          `cannot be sent — ${tpl.why || "it is disabled"}` };
    } else {
      const cfg = await twilioConfig(db);
      if (!cfg.sid || !cfg.token || !cfg.from) {
        whatsapp = { ok: false, error: "Twilio not configured" };
      } else {
        const body = ask.body({
          reference, key, entry, req, note,
          serviceName: (entry && entry.name) || req.service || key,
        });
        try {
          whatsapp = await sendWhatsApp(cfg.sid, cfg.token, cfg.from, to,
            body, tpl && tpl.sid
              ? { contentSid: tpl.sid,
                  contentVariables: templateVariables(key, req, entry) }
              : {});
          // ── AN UNCOVERED EVENT IS NOT A SUCCESSFUL SEND ────────────
          //
          // A BLOCKED template is already refused above. A MISSING one
          // fell straight through to free-form text and reported "ok",
          // because Twilio accepts it and answers 201 — Meta then
          // delivers it only inside a 24-hour customer-service window
          // and drops it otherwise, with no error returned to anyone.
          // Four of the eight vendor events had no template at all, so
          // four kinds of message were evaporating and being logged as
          // sent.
          //
          // The send still goes (inside a window it genuinely arrives),
          // but it carries the fact with it so the desk can say so.
          if (!tpl || !tpl.sid) {
            whatsapp = { ...whatsapp, uncoveredEvent: ask.event,
              warning: `No approved WhatsApp template for "${ask.event}". ` +
                "Sent as free-form text, which WhatsApp delivers ONLY if " +
                "this vendor messaged us in the last 24 hours — otherwise " +
                "it is dropped with no error. Register a template in " +
                "Admin → Vendor WA Templates." };
          }
        } catch (e) {
          whatsapp = { ok: false, error: String(e && e.message ? e.message : e) };
        }
      }
    }
  }

  if (log) {
    log.info(`${ask.field} announced`, {
      reference, vendor: winnerVendorId,
      sheet: sheet.ok === true, whatsapp: whatsapp.ok === true,
    });
  }
  const record = {
    at: new Date().toISOString(), vendor: winnerVendorId,
    vendorName: (vendor && vendor.name) || "",
    sheet, whatsapp, ...(note ? { note } : {}),
  };
  await db.collection(collection).doc(requestId)
    .update({ [ask.field]: record }).catch(() => {});
  return { ok: sheet.ok === true || whatsapp.ok === true, ...record };
}

async function announceNeedBooking(db, requestId, request, opts = {}) {
  return askSelectedVendor(db, requestId, request, opts, {
    field: "needBooking",
    event: "needBooking",
    status: VENDOR_STATUS.needBooking,
    push: pushNeedBooking,
    body: ({ reference, key, entry, req, note, serviceName }) =>
      needBookingMessage(reference, serviceName,
        requirementSummary(key, req, 650, entry), "MavensFly", note),
  });
}

/**
 * §9 — PAYMENT RECEIVED. The customer has paid; the supplier may issue.
 *
 * The most consequential of the three asks, and the only one whose
 * message tells a vendor to spend our money. It therefore refuses on the
 * same rule as §5 (no selected vendor, no ask) and additionally hands
 * the booking block back — see announcePaymentReceived in vendor-status
 * for why the row's tick and pulled marker are cleared.
 *
 * It does NOT check that a booking was filed first. Plenty of real
 * requests are paid and issued directly off a quotation with no
 * reservation step, and a system that blocked those would be worked
 * around by phone within a week.
 */
async function announcePaymentReceived(db, requestId, request, opts = {}) {
  const bookingRef = String((request.vendorBooking || {}).bookingRef || "");
  return askSelectedVendor(db, requestId, request, opts, {
    field: "paymentReceived",
    event: "paymentReceived",
    status: VENDOR_STATUS.paymentReceived,
    push: pushPaymentReceived,
    body: ({ reference, note, serviceName }) =>
      paymentReceivedMessage(reference, serviceName, bookingRef,
        "MavensFly", note),
  });
}

module.exports = {
  announceQuoteSelection, announceCustomerConfirmed, announceNeedBooking,
  announcePaymentReceived, resolveVendors, tabFor, VENDOR_STATUS,
};
