"use strict";
// Owner, 25 Dec 2026: a booking cancelled by mistake could not be
// brought back at all. The CEO and the Accounts Manager can now
// revert the cancellation; nobody else can, a booking that is no
// longer cancelled refuses, and the record stays in the timeline.
const assert = require("assert");
const {
  canRevertCancellation, planRevertCancellation,
} = require("../functions/booking-revert.js");

const cancelled = {
  number: "MF-BKG-261225-0001",
  stage: "cancelled",
  customerName: "Revert Guest",
  cancellation: {
    at: "2026-12-24T10:00:00.000Z",
    by: "areeba@example.test",
    reason: "Cancelled by mistake",
    penaltyPkr: 5000,
    refundDuePkr: 25000,
    refundPaidAt: null,
    stageBeforeCancel: "processing",
  },
};

// The exact stage it stood at comes back, the live cancellation
// clears whole (explicit nulls, so a merge cannot leave it standing)
// and the refund chase ends with it.
const plan = planRevertCancellation(cancelled, {
  reason: "Wrong booking cancelled",
  by: "ceo@example.test",
  at: "2026-12-25T04:30:00.000Z",
});
assert.strictEqual(plan.ok, true);
assert.strictEqual(plan.stage, "processing");
assert.strictEqual(plan.update.stage, "processing");
assert.deepStrictEqual(plan.update.cancellation, {
  at: null, by: "", reason: "", penaltyPkr: 0, refundDuePkr: 0,
  refundPaidAt: null, stageBeforeCancel: "",
});
assert.strictEqual(plan.update.updatedAt, "2026-12-25T04:30:00.000Z");
// History kept, quoting the original cancellation.
assert.strictEqual(plan.timeline.what, "Cancellation reverted");
assert.strictEqual(plan.timeline.by, "ceo@example.test");
assert.ok(plan.timeline.detail.includes("Wrong booking cancelled"));
assert.ok(plan.timeline.detail.includes("was cancelled: Cancelled by mistake"));
assert.ok(plan.timeline.detail.includes("penalty PKR 5000"));
assert.ok(plan.timeline.detail.includes("refund due PKR 25000"));
assert.ok(plan.timeline.detail.includes("cancelled by areeba@example.test"));

// A cancellation recorded before the old stage was stored returns to
// Confirmed, the entry state.
const old = planRevertCancellation({
  stage: "cancelled",
  cancellation: {at: "2026-12-01T00:00:00.000Z", reason: "Old"},
}, {reason: "Mistake", by: "ceo@example.test"});
assert.strictEqual(old.ok, true);
assert.strictEqual(old.stage, "confirmed");

// A refund already paid back is named as such in the history.
const paid = planRevertCancellation({
  stage: "cancelled",
  cancellation: {
    reason: "Mistake", refundDuePkr: 25000,
    refundPaidAt: "2026-12-24T12:00:00.000Z",
    stageBeforeCancel: "ready",
  },
}, {reason: "Bring it back", by: "accounts@example.test"});
assert.strictEqual(paid.stage, "ready");
assert.ok(paid.timeline.detail.includes("(already paid back)"));

// No longer cancelled: refused, nothing written.
for (const stage of ["confirmed", "processing", "completed", ""]) {
  const refused = planRevertCancellation({stage, cancellation: {}},
    {reason: "Mistake", by: "ceo@example.test"});
  assert.strictEqual(refused.ok, false, stage);
  assert.ok(refused.error.includes("no longer cancelled"));
}

// Who may: the CEO, and the Accounts Manager by every name the
// system gives that seat. Nobody else.
const staff = (department, role, extra = {}) =>
  ({department, role, enabled: true, ...extra});
assert.strictEqual(canRevertCancellation({isCeo: true}), true);
assert.strictEqual(canRevertCancellation(
  {staff: staff("super", "staff")}), true, "the CEO's department");
assert.strictEqual(canRevertCancellation(
  {staff: staff("superAdmin", "staff")}), true);
assert.strictEqual(canRevertCancellation(
  {staff: staff("accounts", "deptAdmin")}), true);
assert.strictEqual(canRevertCancellation(
  {staff: staff("accounts", "systemAdmin")}), true);
assert.strictEqual(canRevertCancellation(
  {staff: staff("accounts", "staff"),
    finance: {role: "financeManager", enabled: true}}), true);
assert.strictEqual(canRevertCancellation(
  {staff: staff("accounts", "staff"),
    finance: {role: "accountsAdmin", enabled: true}}), true);
assert.strictEqual(canRevertCancellation(
  {staff: staff("sales", "staff",
    {perms: {"accounts.desk": true}}),
    finance: {role: "financeManager", enabled: true}}), true,
  "the CEO's accounts.desk grant counts as working Accounts");
assert.strictEqual(canRevertCancellation(
  {staff: staff("accounts", "staff")}), false,
  "accounts staff without a manager seat may not");
assert.strictEqual(canRevertCancellation(
  {staff: staff("accounts", "staff"),
    finance: {role: "accountant", enabled: true}}), false);
assert.strictEqual(canRevertCancellation(
  {staff: staff("sales", "deptAdmin")}), false,
  "another department's admin may not");
assert.strictEqual(canRevertCancellation(
  {staff: staff("hotels", "systemAdmin")}), false,
  "the general Admin (Manager) outside Accounts may not");
assert.strictEqual(canRevertCancellation(
  {staff: staff("accounts", "deptAdmin", {enabled: false})}), false);
assert.strictEqual(canRevertCancellation({}), false);

console.log("booking_revert_test: all assertions passed");
