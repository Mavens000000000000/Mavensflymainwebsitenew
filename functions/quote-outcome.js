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

const { announceSelection, announceWon, VENDOR_STATUS } =
  require("./vendor-status");
const { postGateway } = require("./request-fanout");
const { SERVICE_TABS } = require("./sheet-model");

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
      sheetId: d.sheetId || "" });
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

module.exports = {
  announceQuoteSelection, announceCustomerConfirmed, resolveVendors,
  tabFor, VENDOR_STATUS,
};
