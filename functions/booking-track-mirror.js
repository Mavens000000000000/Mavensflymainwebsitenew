/**
 * Bookings on the tracker: closing the T-9 gap.
 *
 * ── THE GAP ─────────────────────────────────────────────────────────────
 *
 * `/track` reads `hotelRequestStatus` — the public mirror — through
 * functions/track.js. Hotel requests get a mirror document from the
 * public form (and reconcileMirror in request-fanout.js keeps it
 * honest). Package and visa bookings never did: mf-booking.js /
 * mf-visa.js write `bookings` + `documents` and nothing else, so a
 * customer who had just paid for an Umrah package typed their
 * reference into the tracker and was told, in effect, that their
 * booking did not exist (`{found:false}`, confirmed live 2026-11-28 —
 * staging test T-9). The Done screen even links to the tracker.
 *
 * This module is the missing writer: every booking mirrors into
 * `hotelRequestStatus/{requestRef}` in exactly the shape the track
 * API reads, so the reference the customer was shown and the phone
 * number they booked with both find it.
 *
 * ── THE SHAPE (read from functions/track.js, not invented) ─────────────
 *
 *   doc id     the booking's `requestRef`, upper-cased — trackByRef
 *              upper-cases the typed reference and `doc(key).get()`s
 *              it, accepting only /^[A-Z0-9-]{4,40}$/.
 *   phoneKey   last nine digits (track.js `phoneKeyOf`, reused here —
 *              one definition, so the writer and the lookup can never
 *              drift apart).
 *   status     an INTERNAL status in the vocabulary track.js maps to
 *              customer stages (see BOOKING_TO_MIRROR_STATUS below).
 *   hotel      the display title. A package booking has no single
 *              hotel; its `packageTitle` is what the customer bought
 *              and what the tracker header shows.
 *   city       "" — bookings carry no city, and an invented one would
 *              be a lie on a money page.
 *   updatedAt  the booking's own stamp (updatedAt, else createdAt) —
 *              trackByPhone orders matches by it.
 *   rates      `totalPkr` is real booking data, not an estimate:
 *              tentative while payment is under review, confirmed
 *              once the desk confirms — the same two fields the
 *              hotel-request mirror carries.
 *
 * NOTHING ELSE crosses. No receipt (a base64 document), no email, no
 * notes, no travellers: the mirror is the customer-safe subset, and
 * publicView's allowlist is the second lock on the same door.
 *
 * ── IDEMPOTENT BY CONSTRUCTION ──────────────────────────────────────────
 *
 * The document id IS the reference and the write is a merge-set, so a
 * replayed snapshot, a restart, or the same booking arriving twice
 * rewrites one document with the same values. There is no counter, no
 * append, and nothing to duplicate. The write is also authoritative
 * over a squatted mirror: booking references are random within the
 * day (MF-REQ-YYMMDD-NNNN), but a stranger who pre-created
 * `hotelRequestStatus/{ref}` with their own phoneKey — the attack
 * reconcileMirror exists for — is overwritten by the booking's real
 * key on the first server touch.
 *
 * ── WHAT IS NOT MIRRORED ────────────────────────────────────────────────
 *
 * A booking with no usable reference or no phone produces NO mirror
 * document. A half-keyed mirror (findable by ref, invisible by phone,
 * or the reverse) is worse than none: the customer would find it one
 * way and not the other and conclude the booking is half-lost. Every
 * real booking carries both — the phone IS the booking identifier
 * (customerName == phone by owner rule) — so this only refuses
 * malformed documents.
 */

"use strict";

const { phoneKeyOf } = require("./track.js");

/** The reference shape trackByRef will look up — the same regex. */
const REF_RE = /^[A-Z0-9-]{4,40}$/;

/**
 * Booking status (booking.dart `BookingStatus`) → the internal status
 * vocabulary functions/track.js maps to customer stages.
 *
 *   pending        → NEW          stage 1, Inquiry Under Review
 *   paymentReview  → UNDER_REVIEW stage 2, Processing Your Request —
 *                    the receipt is with the desk; "Awaiting Your
 *                    Payment" (PAYMENT_PENDING) would tell a customer
 *                    who has just paid that they have not.
 *   confirmed      → CONFIRMED    stage 6, Booking Confirmed
 *   cancelled      → CANCELLED    stage 0, the cancelled banner
 *
 * Anything else — a future enum value, a missing field — reads as
 * UNDER_REVIEW, which is also track.js's own default for an unknown
 * status. The customer is never shown a raw internal string.
 */
const BOOKING_TO_MIRROR_STATUS = {
  pending: "NEW",
  paymentReview: "UNDER_REVIEW",
  confirmed: "CONFIRMED",
  cancelled: "CANCELLED",
};

function mirrorStatusOf(bookingStatus) {
  return BOOKING_TO_MIRROR_STATUS[String(bookingStatus || "")] ||
    "UNDER_REVIEW";
}

/** The mirror document id for a booking, or "" when it has none. */
function bookingTrackRef(booking) {
  const ref = String((booking || {}).requestRef || "")
    .trim().toUpperCase();
  return REF_RE.test(ref) ? ref : "";
}

/**
 * The mirror document for one booking: `{ref, doc}`, or null when the
 * booking cannot be tracked (no usable reference, no phone).
 *
 * Pure — the writer below is the only thing that touches Firestore,
 * so the shape is pinned by tool/rules/bookingtrack.test.mjs without
 * a database.
 */
function bookingTrackDoc(booking, { now = new Date() } = {}) {
  const b = booking || {};
  const ref = bookingTrackRef(b);
  if (!ref) return null;
  // `phone` is the field; `customerName` is the same number on every
  // HTML booking (no name field, by owner rule) and is only a fallback
  // for a writer that filled one and not the other. phoneKeyOf returns
  // "" for anything that is not a number, so a real name can never
  // become a key.
  const phoneKey = phoneKeyOf(b.phone || b.customerName);
  if (!phoneKey) return null;
  const status = mirrorStatusOf(b.status);
  const doc = {
    status,
    hotel: String(b.packageTitle || "").trim(),
    city: "",
    phoneKey,
    updatedAt: String(b.updatedAt || b.createdAt ||
      now.toISOString()),
  };
  const total = Number(b.totalPkr);
  if (Number.isFinite(total) && total > 0) {
    if (status === "CONFIRMED") doc.confirmedRatePkr = total;
    else doc.tentativeRatePkr = total;
  }
  return { ref, doc };
}

/**
 * Mirror one booking into `hotelRequestStatus`.
 *
 * NEVER THROWS. A booking must not fail to save because its tracker
 * copy could not be written — the booking-mirror rule. The outcome
 * comes back as a value (`{ok}`, `{skipped}`, `{error}`) so the
 * caller can log it where somebody sees it.
 */
async function mirrorBookingToTrack(db, booking, {
  now = new Date(), log = null,
} = {}) {
  const built = bookingTrackDoc(booking, { now });
  if (!built) return { skipped: "no trackable ref/phone" };
  try {
    await db.collection("hotelRequestStatus").doc(built.ref)
      .set(built.doc, { merge: true });
    return { ok: true, ref: built.ref };
  } catch (e) {
    if (log && log.error) {
      log.error("booking track mirror failed", {
        ref: built.ref, error: String(e).slice(0, 200),
      });
    }
    return { error: String(e).slice(0, 300) };
  }
}

/**
 * The fields whose change makes a booking owe the tracker a rewrite.
 *
 * The listener in server/triggers.js keeps the last signature it
 * mirrored per booking (the prevHandling pattern) and mirrors only
 * when it moves — so an unrelated edit (a note, a document arriving)
 * costs no write, and a status change always does.
 */
function trackMirrorSignature(booking) {
  const b = booking || {};
  return [b.requestRef, b.phone || b.customerName, b.status,
    b.packageTitle, b.totalPkr, b.updatedAt || b.createdAt]
    .map((v) => String(v === null || v === undefined ? "" : v))
    .join("|");
}

module.exports = {
  BOOKING_TO_MIRROR_STATUS, mirrorStatusOf,
  bookingTrackRef, bookingTrackDoc, mirrorBookingToTrack,
  trackMirrorSignature,
};
