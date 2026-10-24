# PROPOSAL ONLY — booking tracker: phone-only → booking-ref + phone (NOT applied)

> Nothing in this file is implemented. The tracker still works exactly
> as today. This proposal is for the owner to approve (or reject)
> before anyone changes it. Status: **proposal, 2026-10-25 (Phase B)**.

## Behaviour today (verified in code, not assumed)

- **Route:** `GET/POST /trackRequest` on `server/` (the Flutter
  `/track` page calls it). Handler in `server/app.js` (~600–613);
  lookup logic in `functions/track.js`.
- **Input today:** a phone number **or** a booking/request reference.
  By phone, the caller supplies the number; the server reduces it to
  the last 9 digits (`phoneKey`) and finds the most recently updated
  matching request. By reference, it looks up directly.
- **Why phone lookup exists:** the code's own comment says it plainly
  — "somebody who lost their reference can still find their request"
  by phone. That is the feature customers actually use when they have
  lost the one number the desk gave them.
- **What is returned:** an allowlisted `publicView` — customer status
  label + stage, hotel, city, updated date, tentative/confirmed rate
  (PKR), and the sanitised ticket. **Never returned:** phone, email,
  customer name, `phoneKey`, vendor identity, cost/margin, internal
  status vocabulary (`SENT_TO_VENDORS` etc.), OCR fare references.
  A miss returns `200 { found: false }` — deliberately, so a miss and
  a hit are not distinguishable by status code.
- **Existing protections:** per-IP minute bucket on lookups (a second
  map, separate from the campaign bucket, so a busy promo page cannot
  spend a customer's lookup budget); `list` can be switched off in
  one line; the phone-key query cannot walk the collection (it needs
  a full number, and returns only the latest match).
- **The risk the owner was asked to confirm (2026-10-24 review):**
  phone numbers are semi-public (shared with family, agents, hotels),
  and the response includes destination, hotel, price and reference.
  Anyone who knows — or guesses — a customer's number can see that
  customer's latest trip details. The code treats this as a deliberate
  owner trade-off; this proposal exists because the owner has not yet
  confirmed it either way.

## Proposed behaviour (booking-ref + phone, both required)

| Step | Today | Proposed |
| --- | --- | --- |
| What the customer enters | Phone **or** reference | Reference **and** phone (both fields on the form) |
| Lookup | By phoneKey (last 9 digits) → latest match, **or** by reference | By reference first; then verify the record's phoneKey matches the supplied phone's last 9 digits. Mismatch = `found: false`. |
| Lost-reference recovery | Type your phone, get your trip | No self-serve recovery. The form says: "Lost your reference? Message us on WhatsApp and we will look it up." Staff verify identity in chat before giving the reference. |
| Response on success | Same allowlisted `publicView` | Same allowlisted `publicView` — **no new fields**. |
| Response on failure | `200 { found: false }` | Unchanged: `200 { found: false }` for wrong reference, wrong phone, and no such record alike. No oracle. |
| Rate limiting | Per-IP minute bucket | Unchanged, plus: after N failed attempts per IP per hour (suggested: 10 — owner to confirm), require a short cool-down. Brute-forcing a reference + phone pair is then infeasible as well as uninformative. |

## Privacy impact

- **What gets harder:** casual snooping with only a phone number.
  A number alone no longer returns anything. An attacker now needs
  two independent facts (reference + phone) that are normally only
  together in the customer's own messages.
- **What does not change:** the fields returned on a successful lookup
  are identical, so a customer who *does* authenticate still sees the
  same trip details. No new data is exposed, and no existing data is
  hidden from its owner.
- **What gets worse (honest cost):** genuine customers who lost their
  reference lose self-serve recovery and must contact the desk. That
  is extra WhatsApp load on staff, and a worse experience for exactly
  the customers the phone lookup was built for. The desk should expect
  a small, permanent increase in "I lost my reference" messages.
- **What this does NOT fix:** a reference + phone pair shared by the
  customer (forwarded message, family group) still opens the record.
  That is inherent to any shareable lookup, and no proposal here
  pretends otherwise. Full account-based tracking (login) would be a
  different, larger project.

## Data-model / code change needed (when approved)

- **No Firestore schema change.** References and phoneKeys already
  exist on the records the tracker reads; the change is a *check*,
  not a new field. (`trackByRef` + phoneKey comparison in
  `functions/track.js`; the `/trackRequest` handler already accepts
  both inputs.)
- **Frontend:** `/track` page form gains a required reference field;
  copy changes for the lost-reference path (WhatsApp link, no
  self-serve lookup). The `found: false` copy must stay identical
  for all failure kinds.
- **Tests:** add rig cases — correct pair succeeds; right reference +
  wrong phone fails; right phone + wrong reference fails; phone-only
  submission is rejected by validation (not silently treated as a
  lookup). Existing rigs under `tool/rules/` cover the tracker
  contract and must stay green.
- **Comms:** the desk needs a one-line script for lost-reference
  WhatsApp chats ("please share your full name + travel date so we
  can verify, then we will resend your reference") — staff process,
  not code.

## PENDING OWNER DECISIONS (one page, as required)

1. **Confirm or change?** (a) Keep phone-only lookup as the deliberate
   trade-off — proposal closed, no code change. (b) Approve
   reference + phone as proposed. (c) Approve with a different
   failure budget (the "10 per IP per hour" figure is a suggestion,
   not a fact).
2. **Lost-reference handling:** is WhatsApp recovery (staff verify,
   then resend the reference) acceptable desk load, or does the owner
   want a different recovery path (e.g. email OTP — a bigger build)?
3. **Timing:** with the next frontend deploy, or held until the
   staging environment exists so the new form can be tested first?
4. **Existing customers:** anyone mid-trip who only has their phone
   number will hit the new form — should the desk proactively message
   in-progress customers their references before this ships?
