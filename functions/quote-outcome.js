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
  VENDOR_STATUS, STATUS_NOTE } = require("./vendor-status");
const { postGateway, normalise, normalizePhone } =
  require("./request-fanout");
const { SERVICE_TABS } = require("./sheet-model");
const { loadRegistry } = require("./service-registry");
const { loadVendorTemplates, pickTemplate, templateVariables,
  requirementSummary, needBookingMessage } = require("./wa-templates");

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
  const results = await announceSelection(deps, {
    fanoutVendors: vendors,
    winnerVendorId,
    tab,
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
  await db.collection("hotelRequests").doc(requestId).update({
    vendorOutcome: {
      at: new Date().toISOString(),
      selectedVendor: winnerVendorId,
      results,
    },
  }).catch(() => {});
  return { results, winnerVendorId };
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
  const r = await announceWon(deps, { vendor, tab, requestId: reference });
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
async function announceNeedBooking(db, requestId, request, opts = {}) {
  const { log, sendWhatsApp, twilioConfig, collection = "hotelRequests",
    note = "" } = opts;
  const fanout = request.fanout || {};
  const key = String(fanout.serviceKey || "");
  const tab = tabFor(key);
  const reference = request.requestRef || request.number || requestId;
  const winnerVendorId =
    String((request.vendorOutcome || {}).selectedVendor || "");
  if (!winnerVendorId) {
    // Deliberately a refusal, not a guess. Asking a supplier to hold
    // inventory for a quotation we never picked is worse than the
    // operator seeing an error and selecting one first.
    return { ok: false, skipped: "no selected vendor recorded — approve a "
      + "quotation first" };
  }
  if (!tab) return { ok: false, skipped: "no service tab for this request" };

  const deps = await gatewayDeps(db);
  const [vendor] = await resolveVendors(db, [{ vendor: winnerVendorId }]);
  const sheet = await pushNeedBooking(deps, {
    vendor, tab, requestId: reference,
    note: note ? `${STATUS_NOTE[VENDOR_STATUS.needBooking]} ${note}`
      : STATUS_NOTE[VENDOR_STATUS.needBooking],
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
    const summary = requirementSummary(key, req, 650, entry);
    const templates = await loadVendorTemplates(db);
    const tpl = pickTemplate(templates, key, "needBooking");
    if (tpl && tpl.blocked) {
      // A registered-but-disabled template must never be replaced by a
      // freeform business-initiated message — Meta drops those outside
      // the 24h window, and the operator would be told "sent".
      whatsapp = { ok: false,
        error: `template_not_usable: WhatsApp template "${tpl.name}" is ` +
          "disabled — enable it in Admin → Vendor WA Templates" };
    } else {
      const cfg = await twilioConfig(db);
      if (!cfg.sid || !cfg.token || !cfg.from) {
        whatsapp = { ok: false, error: "Twilio not configured" };
      } else {
        const body = needBookingMessage(reference,
          (entry && entry.name) || req.service || key,
          summary, "MavensFly", note);
        try {
          whatsapp = await sendWhatsApp(cfg.sid, cfg.token, cfg.from, to,
            body, tpl && tpl.sid
              ? { contentSid: tpl.sid,
                  contentVariables: templateVariables(key, req, entry) }
              : {});
        } catch (e) {
          whatsapp = { ok: false, error: String(e && e.message ? e.message : e) };
        }
      }
    }
  }

  if (log) {
    log.info("need booking announced", {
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
    .update({ needBooking: record }).catch(() => {});
  return { ok: sheet.ok === true || whatsapp.ok === true, ...record };
}

module.exports = {
  announceQuoteSelection, announceCustomerConfirmed, announceNeedBooking,
  resolveVendors, tabFor, VENDOR_STATUS,
};
