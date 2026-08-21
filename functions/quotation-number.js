/**
 * §25 — the quotation's own reference, and its revision.
 *
 * THE PROBLEM THIS SOLVES. The quotation had no number of its own. It
 * was stamped with the REQUEST number and then printed it a second time
 * in the "Prepared for" block — the same string twice on one page. Worse
 * than the duplication: two quotations for one request, a fortnight and
 * a price apart, were INDISTINGUISHABLE. A customer saying "the one you
 * sent me" and a colleague asking "which quotation?" had no way to
 * answer each other.
 *
 * ── WHEN A NUMBER IS ALLOCATED, AND WHEN IT IS NOT ─────────────────────
 *
 * The statement PDF regenerates `MF-STM-<ms % 10000>` on every print, so
 * the same statement printed twice carries two numbers and neither means
 * anything. This must not do that, and the document is rebuilt on EVERY
 * fetch — Twilio pulls the media, the customer opens it, then they
 * forward it, which is three renders of one document.
 *
 * So the number is allocated once and stored, and the REVISION is bumped
 * only when the priced content actually changes: a different selected
 * quote, or a different price. Re-rendering the same offer is R1 every
 * time; re-quoting at a new price is R2, and the customer holding R1 can
 * be told exactly that.
 *
 * ── WHY A FAILURE HERE MUST NOT COST THE DOCUMENT ──────────────────────
 *
 * This runs inside the public `/quote-pdf` route, which a customer may
 * be opening from a WhatsApp thread. A counter that cannot be reached
 * must not turn their quotation into a 500: `stampQuotation` returns the
 * request number unchanged and the document renders exactly as it did
 * before this file existed.
 */

/**
 * What makes one quotation a different quotation. Deliberately narrow:
 * the offer is the selected supplier's quote and the price we are asking
 * for it. A corrected spelling in a note is the same offer.
 */
function pricedFingerprint(data, rate) {
  const d = data || {};
  return [String(d.selectedQuoteId || ""), String(Number(rate) || 0)].join("|");
}

/**
 * Ensures the request carries a quotation number, and bumps the revision
 * if the offer has changed since the last render. Returns
 * `{number, revision, label}` — `label` is what goes on the page.
 *
 * Writes only when something actually changed, so the second and third
 * fetch of the same document are pure reads.
 */
async function stampQuotation(db, id, data, rate, { log = null } = {}) {
  const d = data || {};
  const fallback = {
    number: String(d.number || ""), revision: 0,
    label: String(d.number || ""),
  };
  try {
    const fingerprint = pricedFingerprint(d, rate);
    let number = String(d.quotationNumber || "");
    let revision = Number(d.quotationRevision || 0) || 0;
    const changed = String(d.quotationFingerprint || "") !== fingerprint;
    if (!number) {
      // eslint-disable-next-line global-require
      const { nextQuotationNumber } = require("./doc-number.js");
      number = await nextQuotationNumber(db);
      revision = 1;
    } else if (changed) {
      revision += 1;
    }
    if (!number) return fallback;
    if (changed || String(d.quotationNumber || "") !== number) {
      await db.collection("hotelRequests").doc(String(id)).update({
        quotationNumber: number,
        quotationRevision: revision,
        quotationFingerprint: fingerprint,
        quotationRenderedAt: new Date().toISOString(),
      });
    }
    return { number, revision, label: labelFor(number, revision) };
  } catch (e) {
    if (log) {
      log.warn("quotation number unavailable", {
        id, error: String((e && e.message) || e).slice(0, 160),
      });
    }
    return fallback;
  }
}

/** `MF-QTN-20260821-0001` for the first issue, `… R2` after a re-quote.
 *  R1 is left unwritten: a revision marker on a document nobody has
 *  revised is noise, and it is the R2 that has to be unmissable. */
function labelFor(number, revision) {
  return Number(revision) > 1 ? `${number}  R${revision}` : String(number);
}

module.exports = { stampQuotation, pricedFingerprint, labelFor };
