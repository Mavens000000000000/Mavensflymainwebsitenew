/**
 * §14/§25 — sequential daily reference numbers for the documents this
 * system ISSUES.
 *
 * `MF-VOU-20260821-0001`, `MF-QTN-20260821-0001` — sequential within the
 * day, allocated inside a Firestore transaction on
 * `counters/<kind>-YYYYMMDD`, the same counter mechanism and the same
 * shape as the request number (lib/data/request_number.dart). Two staff
 * acting in the same second cannot get the same number.
 *
 * ── WHY NOT MF-VCH- ────────────────────────────────────────────────────
 *
 * `MF-VCH-` is already the accounting voucher register's prefix (a sale,
 * a receipt, a journal — an internal money record). A customer-facing
 * service voucher is a different document for a different reader, and two
 * documents sharing a prefix is how a receipt ends up filed as a hotel
 * confirmation. `MF-VOU-` is new and unambiguous.
 *
 * ── WHY IT IS ALLOCATED ONCE AND STORED ────────────────────────────────
 *
 * The statement PDF regenerates `MF-STM-<ms % 10000>` on every print, so
 * the same statement printed twice carries two different numbers and
 * neither means anything. A voucher is handed to a hotel, quoted down a
 * phone line and attached to an email; it has to survive a reprint
 * unchanged. `issueVoucher` allocates only when there is no number yet,
 * and every reprint after that reads the stored one.
 *
 * ── WHY NO OFFLINE FALLBACK ────────────────────────────────────────────
 *
 * The request number has one because a customer mid-submission must never
 * be blocked by a dead connection. A voucher is issued by a staff member
 * at a desk who can press the button again. A guessy random reference on
 * a document a hotel will check is worse than an error message.
 */

/** `20260821` — UTC, so the sequence cannot go backwards on a clock change. */
function dayKey(now) {
  const t = now instanceof Date ? now : new Date();
  return String(t.getUTCFullYear()).padStart(4, "0") +
    String(t.getUTCMonth() + 1).padStart(2, "0") +
    String(t.getUTCDate()).padStart(2, "0");
}

/** Four digits, and deliberately not truncated past 9999. */
function formatDocNumber(prefix, day, sequence) {
  return `${prefix}-${day}-${String(sequence).padStart(4, "0")}`;
}

const formatVoucherNumber = (day, sequence) =>
  formatDocNumber("MF-VOU", day, sequence);
const formatQuotationNumber = (day, sequence) =>
  formatDocNumber("MF-QTN", day, sequence);

/** Anything shaped like a reference this system has issued. */
const VOUCHER_REF_PATTERN = /^MF-VOU-\d{8}-\d{4,}$/;
const QUOTATION_REF_PATTERN = /^MF-QTN-\d{8}-\d{4,}$/;

/**
 * Allocates the next number of [kind] for today. Throws on failure — the
 * callers are staff actions and server-rendered documents with visible
 * fallbacks, not customer submissions that must never be blocked.
 */
async function nextDocNumber(db, { prefix, counter, now = new Date() }) {
  const day = dayKey(now);
  const ref = db.collection("counters").doc(`${counter}-${day}`);
  const sequence = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = snap.exists ? (snap.data() || {}) : {};
    // `n` is the last number ISSUED, so the first voucher of the day
    // becomes 1 — not 0, which reads as "none yet" to anyone looking.
    const last = Number(data.n || 0) || 0;
    const next = last + 1;
    tx.set(ref, { n: next, day, updatedAt: new Date().toISOString() },
      { merge: true });
    return next;
  });
  return formatDocNumber(prefix, day, sequence);
}

/**
 * The next `MF-INV-YYYYMMDD-NNNN`, for every invoice this system
 * raises: retail, travel agent and bulk posting alike. ONE counter,
 * `counters/invoices-<day>`, because one number format is one series.
 *
 * Agent invoices once drew from `counters/invoices-b2b-<day>`, so a
 * retail and an agent invoice of the same day carried the same number
 * and the second sale entry replaced the first. That counter is no
 * longer written, but it is read: on the day of the change the series
 * continues past whichever of the two had gone further.
 */
async function nextInvoiceNumber(db, { now = new Date() } = {}) {
  const day = dayKey(now);
  const ref = db.collection("counters").doc(`invoices-${day}`);
  const old = db.collection("counters").doc(`invoices-b2b-${day}`);
  const sequence = await db.runTransaction(async (tx) => {
    const [a, b] = [await tx.get(ref), await tx.get(old)];
    const n = (s) => (s.exists ? Number((s.data() || {}).n || 0) || 0 : 0);
    let next = Math.max(n(a), n(b)) + 1;
    // A number already on an invoice (keyed by hand, or restored from a
    // backup) is stepped over, so staff are never asked to press again.
    for (let i = 0; i < 500; i += 1) {
      const taken = await tx.get(db.collection("invoices")
        .where("number", "==", formatDocNumber("MF-INV", day, next)).limit(1));
      if (taken.empty) break;
      next += 1;
    }
    tx.set(ref, { n: next, day, updatedAt: new Date().toISOString() },
      { merge: true });
    return next;
  });
  return formatDocNumber("MF-INV", day, sequence);
}

/**
 * Gives back an invoice [number] that was drawn and put on nothing, so that
 * none is missing in the books: only while it is the last one drawn. With a
 * later one out, or a number of another kind, nothing is changed.
 */
async function returnInvoiceNumber(db, number) {
  const [, day, drawn] = /^MF-INV-(\d{8})-(\d{4,})$/.exec(String(number)) || [];
  if (!day) return false;
  const ref = db.collection("counters").doc(`invoices-${day}`);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const last = snap.exists ? Number((snap.data() || {}).n) : 0;
    if (last !== Number(drawn)) return false;
    tx.set(ref, { n: last - 1, day, updatedAt: new Date().toISOString() },
      { merge: true });
    return true;
  });
}

const nextVoucherNumber = (db, opts = {}) =>
  nextDocNumber(db, { prefix: "MF-VOU", counter: "vouchers", ...opts });
const nextQuotationNumber = (db, opts = {}) =>
  nextDocNumber(db, { prefix: "MF-QTN", counter: "quotations", ...opts });

module.exports = {
  dayKey, formatDocNumber, nextDocNumber, nextInvoiceNumber,
  returnInvoiceNumber,
  formatVoucherNumber, nextVoucherNumber, VOUCHER_REF_PATTERN,
  formatQuotationNumber, nextQuotationNumber, QUOTATION_REF_PATTERN,
};
