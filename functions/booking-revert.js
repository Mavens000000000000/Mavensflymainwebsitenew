"use strict";
/**
 * Reverting a booking cancellation (owner, 25 Dec 2026): a booking
 * cancelled by mistake must be undoable by the CEO and the Accounts
 * Manager. Until now there was no way back at all — a cancelled
 * booking got no stage picker and `withStage` refuses any move out
 * of cancelled, so a mistaken cancel was permanent short of editing
 * the document by hand.
 *
 * Booking cancel is a booking-only write (stage + cancellation
 * object); it never touched the invoice, receipts, ledger entries,
 * vendor bills or Posting Center rows. Reverting therefore moves no
 * money and changes no balance: the stage returns to what it stood
 * at when cancelled, the live cancellation object clears (stopping
 * the refund chase), and the record is kept in the booking timeline.
 *
 * Pure, so the exact write can be asserted without a database. The
 * route in server/app.js re-checks who is asking, reads the booking
 * fresh inside a transaction, and applies this plan.
 */

const text = (v) => String(v == null ? "" : v).trim();

/** Every stage a booking can stand at, by the id the console stores. */
const STAGES = [
  "confirmed", "processing", "ready", "travelling", "travelled",
  "completed", "onHold", "cancelled",
];

/**
 * May this login revert a cancellation? The CEO, and the Accounts
 * Manager — recognised by every name the system already gives that
 * seat, exactly as canEditStatementEntries in the console does: a
 * department/system admin working Accounts, or a finance record
 * whose role is Finance Manager / Accounts Admin. Accounts staff
 * without a manager seat may not, and neither may any other
 * department, whatever booking permissions it holds.
 */
function canRevertCancellation({isCeo, staff, finance} = {}) {
  if (isCeo === true) return true;
  if (!staff || staff.enabled !== true) return false;
  if (["super", "superAdmin"].includes(staff.department)) return true;
  const worksAccounts = staff.department === "accounts" ||
    (staff.perms || {})["accounts.desk"] === true;
  if (!worksAccounts) return false;
  return staff.role === "deptAdmin" ||
    staff.role === "systemAdmin" ||
    (!!finance && finance.enabled !== false &&
      ["financeManager", "accountsAdmin"].includes(finance.role));
}

/**
 * What reverting [booking] writes, or why it refuses.
 *
 * [reason] is required by the route before this is called; it is
 * recorded against the operator's name in the timeline detail.
 * Returns {ok:false, error} or {ok:true, stage, update, timeline}
 * where update is merged onto the booking document and timeline is
 * the history event written in the same transaction.
 */
function planRevertCancellation(booking, {reason, by, at} = {}) {
  const b = booking || {};
  if (text(b.stage) !== "cancelled") {
    return {ok: false,
      error: "This booking is no longer cancelled. Nothing was saved."};
  }
  const c = b.cancellation && typeof b.cancellation === "object"
    ? b.cancellation : {};
  // The stage it stood at when cancelled; a cancellation recorded
  // before that was stored returns to Confirmed, the entry state.
  const before = text(c.stageBeforeCancel);
  const stage = STAGES.includes(before) && before !== "cancelled"
    ? before : "confirmed";
  const when = at || new Date().toISOString();
  const detail = [
    text(reason),
    text(c.reason) ? `was cancelled: ${text(c.reason)}` : "",
    Number(c.penaltyPkr) > 0 ? `penalty PKR ${c.penaltyPkr}` : "",
    Number(c.refundDuePkr) > 0
      ? `refund due PKR ${c.refundDuePkr}` +
        (c.refundPaidAt ? " (already paid back)" : "")
      : "",
    text(c.by) ? `cancelled by ${text(c.by)}` : "",
  ].filter(Boolean).join(" · ");
  return {
    ok: true,
    stage,
    update: {
      stage,
      // Cleared whole, explicit nulls included: a merge that omitted
      // a key would leave the old cancellation standing on the live
      // booking and keep chasing its refund.
      cancellation: {
        at: null,
        by: "",
        reason: "",
        penaltyPkr: 0,
        refundDuePkr: 0,
        refundPaidAt: null,
        stageBeforeCancel: "",
      },
      updatedAt: when,
    },
    timeline: {
      what: "Cancellation reverted",
      detail,
      by: text(by),
      at: when,
    },
  };
}

module.exports = {canRevertCancellation, planRevertCancellation};
