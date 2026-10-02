/**
 * "Where is my request?" — by phone number, without publishing the
 * phone numbers.
 *
 * ── THE HOLE THIS CLOSES ────────────────────────────────────────────────
 *
 * `hotelRequestStatus` is the public tracking mirror: one document per
 * request, keyed by the reference, carrying the status, the destination
 * and `phoneKey` — the last nine digits of the customer's number, so
 * somebody who lost their reference can still find their request.
 *
 * The rule was `allow read: if true`, and in Firestore `read` grants
 * `list` as well as `get`. So anyone at all could enumerate the whole
 * collection and walk off with every customer's destination, travel
 * dates and phone number.
 *
 * Nine digits is not a redaction here. A Pakistani mobile is eleven
 * digits and starts `03`, so the last nine leave nothing to guess: the
 * "privacy-safe trailing-digits key" was the number itself. That is the
 * agency's entire customer book, published to the internet — the same
 * harm as handing the vendor sheets a call list, but to everybody.
 *
 * ── WHY THIS RATHER THAN JUST TURNING LISTING OFF ──────────────────────
 *
 * Turning `list` off closes it in one line and takes the phone lookup
 * with it. For a WhatsApp-first audience — most of whom will not have
 * kept a reference number — that is the feature they actually use.
 *
 * So listing is now staff-only and the lookup happens here, where the
 * query runs against a phone number the caller already had to know. An
 * attacker must guess a full number one at a time instead of downloading
 * the set; the response carries the status and nothing that identifies
 * anybody.
 */

/** Never returned, whatever else is on the document. */
const PRIVATE_FIELDS = ["phoneKey", "phone", "email", "customerName"];

/** Matching requests considered before picking the most recent. */
const MAX_MATCHES = 5;

/** Last nine digits, matching what the submission forms store. */
function phoneKeyOf(raw) {
  const digits = String(raw || "").replace(/[^0-9]/g, "");
  if (digits.length < 7) return "";
  return digits.length > 9 ? digits.slice(digits.length - 9) : digits;
}

/**
 * The subset of a status document that is safe to hand back.
 *
 * An allowlist, not a denylist. The mirror gains fields over time —
 * `confirmedRatePkr` arrived after it was written — and a denylist means
 * the next field added is public by default, which is how `phoneKey`
 * became readable in the first place.
 */
/**
 * INTERNAL status -> what the customer is told.
 *
 * The tracker used to hand back the raw procurement status, so a
 * customer typing their request number read "SENT_TO_VENDORS",
 * "WAITING_FOR_RESPONSE" or — worst — "NO_VENDOR_MATCHED", which
 * announces that we could not find a supplier for them. Vendor activity
 * is OUR business; the customer's business is whether their trip is
 * moving. Everything between "we have it" and "here is your price"
 * collapses to one honest line: we are working on it.
 *
 * The raw `status` still ships (the client uses it for terminal-state
 * logic and it is not displayed), so this adds a field rather than
 * changing the contract.
 */
const CUSTOMER_STATUS = {
  "": ["Inquiry Under Review", 1],
  NEW: ["Inquiry Under Review", 1],
  newRequest: ["Inquiry Under Review", 1],
  received: ["Inquiry Under Review", 1],
  // Every vendor-facing state reads the same to the customer.
  SENT_TO_VENDORS: ["Processing Your Request", 2],
  WAITING_FOR_RESPONSE: ["Processing Your Request", 2],
  PARTIAL_RESPONSE: ["Processing Your Request", 2],
  QUOTATIONS_RECEIVED: ["Processing Your Request", 2],
  UNDER_REVIEW: ["Processing Your Request", 2],
  // A hole in OUR pipeline is not a message for the customer.
  NO_VENDOR_MATCHED: ["Processing Your Request", 2],
  RATE_SELECTED: ["Quotation Ready", 3],
  AWAITING_CUSTOMER_CONFIRMATION: ["Quotation Sent", 4],
  PAYMENT_PENDING: ["Awaiting Your Payment", 5],
  CONFIRMED: ["Booking Confirmed", 6],
  COMPLETED: ["Completed", 6],
  CANCELLED: ["Cancelled", 0],
};

/** The customer-facing label and 1-6 progress step for a raw status. */
function customerStatus(raw) {
  const hit = CUSTOMER_STATUS[String(raw || "")];
  // An unknown status must never fall through to the raw string.
  return hit || ["Processing Your Request", 2];
}

function publicView(d) {
  // The approved flight details, re-sanitised through the ticket
  // vocabulary even though the writer already stores only safe fields —
  // the allowlist principle applied twice. Vendor identity, cost and
  // margin are not representable in this map by construction.
  let ticket;
  if (d.ticket && typeof d.ticket === "object") {
    // eslint-disable-next-line global-require
    const { sanitise } = require("./ticket-extract");
    ticket = sanitise(d.ticket);
    delete ticket.fareSeen; // OCR fare reference is internal-only
  }
  const [label, stage] = customerStatus(d.status);
  return {
    // NO raw status. "SENT_TO_VENDORS" is procurement vocabulary, and
    // §1 of the desk brief is explicit that a customer must never see
    // it — a tracker that says the request was sent to vendors has told
    // them there are vendors. The label and the stage are the whole
    // customer-facing contract; `cancelled` is the one extra fact the
    // page needs, because a stopped request must never render as
    // progress.
    customerStatus: label,
    ...(stage === 0 ? { cancelled: true } : {}),
    customerStage: stage,
    hotel: d.hotel || "",
    city: d.city || "",
    updatedAt: d.updatedAt || "",
    ...(d.tentativeRatePkr ? { tentativeRatePkr: d.tentativeRatePkr } : {}),
    ...(d.confirmedRatePkr ? { confirmedRatePkr: d.confirmedRatePkr } : {}),
    ...(ticket ? { ticket } : {}),
  };
}

/**
 * Finds the most recently updated request for a phone number.
 *
 * `db` is injected so this can run against a fake — see
 * tool/rules/track.test.mjs.
 */
async function trackByPhone(db, phone) {
  const key = phoneKeyOf(phone);
  if (!key) return null;
  const snap = await db
    .collection("hotelRequestStatus")
    .where("phoneKey", "==", key)
    .limit(MAX_MATCHES)
    .get();
  if (snap.empty) return null;
  const docs = snap.docs
    .map((d) => ({ ref: d.id, ...(d.data() || {}) }))
    .sort((a, b) => String(b.updatedAt || "").localeCompare(String(a.updatedAt || "")));
  const best = docs[0];
  return { ref: best.ref, ...publicView(best) };
}

/**
 * Finds one request by the reference the customer was shown.
 *
 * The browser used to `get` the mirror document itself — "the reference
 * is the id, so having it is the permission". But the document carries
 * `phoneKey`, and references are SEQUENTIAL: MF-REQ-<day>-0001, 0002,
 * 0003… Two hundred gets a day, by number, read every customer's phone
 * off the public collection — the same book the phone lookup above was
 * moved here to protect, through the front door instead of the side.
 *
 * So the reference lookup comes through here too: the same allowlist,
 * the same per-address ceiling, and the collection is staff-only to the
 * SDK. A reference is letters, digits and dashes; anything else is not
 * looked up at all.
 */
async function trackByRef(db, ref) {
  const key = String(ref || "").trim().toUpperCase();
  if (!/^[A-Z0-9-]{4,40}$/.test(key)) return null;
  const snap = await db.collection("hotelRequestStatus").doc(key).get();
  if (!snap || !snap.exists) return null;
  return { ref: key, ...publicView(snap.data() || {}) };
}

module.exports = { customerStatus, trackByPhone, trackByRef, phoneKeyOf, publicView, PRIVATE_FIELDS };
