# Booking CRM UX + backend UI — the audit, and what it decided

Written before any code changed, because §10 of the brief asked for it
and because the money path is involved.

## What already exists (and must not be duplicated)

| Thing | Where | Verdict |
|---|---|---|
| `accounts.costing` — "View & manage costing" | `lib/data/models/permissions.dart:65` | **The gate the brief asks for already exists.** No department default holds it; Super Admin bypasses everything. So "department users see selling only, admin sees cost and profit" needs ZERO new permissions. |
| `bookingFiles` — file costing with `CostLine {description, vendor, amountPkr}` | `lib/data/models/finance_models.dart:510` | Accounts-only, its own collection, its own ledger import and dedupe. **Left alone.** Booking costs live on the booking. |
| `BookingComponent.costPkr` / `sellPkr` | `lib/data/models/booking_crm.dart:361` | Already stored, already mirrored to Sheets. The per-leg vendor cost the brief wants is this field — it does not need inventing, it needs HIDING from the desk. |
| `bookingMoney()` — the invoice projection | `lib/features/admin/booking_providers.dart:119` | Selling/received/outstanding come from the linked invoice. Nothing posts. `autoPost` dedupes on `(refNo, voucher)`, so a second posting path doubles revenue rather than colliding. **Unchanged.** |
| `BookingSpec` — one per service, driving fields, tasks, deadlines, docs, reports, mirror | `lib/data/models/booking_spec.dart` | The scalable form architecture §4 asks for is already the architecture. It was missing three services. |

## What was actually wrong

1. **Cost and margin were shown to anyone who could see a booking.**
   Three sites: the money panel (`booking_detail.dart`), the "Cost (PKR)"
   input in the component editor, and the margin report's Cost / Margin /
   Margin % columns.

2. **"Add booking" was a two-step.** It created a booking with an EMPTY
   component; the service fields and the price were typed afterwards in
   the detail page. Exactly the sequence §3 objects to.

3. **Three services had no spec.** `tour`, `groupTicket` and
   `groundHandling` fell through to the `other` escape hatch, so an
   international tour was recorded as free text.

## Decisions

- **The gate is `accounts.costing`, not a new permission.** A new
  `bookings.costs` would have meant a second place to grant the same
  thing, and the two would drift.
- **Costs stay on the booking**, not in `bookingFiles`. A cross-collection
  join for one number is a relationship to maintain; `costPkr` is already
  there and already mirrored. Non-leg costs get one new field on the
  booking rather than a second collection.
- **Selling price is authoritative from the invoice when one exists**, and
  from the components before that. Unchanged — that rule predates this
  brief and the ledger agrees with it.
- **Nothing new posts to the ledger.** The costing panel records; the
  invoice posts. That boundary is the reason revenue is not doubled.
