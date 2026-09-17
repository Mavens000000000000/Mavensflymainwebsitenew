# Booking CRM UX + backend UI — the audit, and what it decided

Written before any code changed, because §10 of the brief asked for it
and because the money path is involved.

## What already exists (and must not be duplicated)

| Thing | Where | Verdict |
|---|---|---|
| `accounts.costing` — "View & manage costing" | `lib/data/models/permissions.dart:53` | **The gate the brief asks for already exists.** No department default holds it; Super Admin bypasses everything. So "department users see selling only, admin sees cost and profit" needs ZERO new permissions. |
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

---

## What shipped

### The desk sells; Accounts and Admin see the cost

`canSeeBookingCosts(me)` is true for the **Accounts department by
membership**, for Super Admin and system admins through `staffCan`'s own
bypass, and for anyone explicitly granted `accounts.costing`. Membership
as well as the chip, because the four accounts that exist today have
saved permission maps written before this panel did.

Behind it: the Cost and Margin figures, the cost input in the component
editor, the costing panel, and four profit reports. Never behind it: the
selling price, what the customer has paid, what they still owe.

Hidden is not zeroed — the cost controller carries the stored figure
through an edit made by someone who cannot see it.

**Not touched:** the Procurement Desk still shows supplier cost and
margin to the desk that does the buying. That is where the buying
happens and hiding it there would break the job; §2 of the brief is
about the Booking CRM.

### One-click Add Booking

`booking_quick_add.dart`. Customer → phone (optional) → service → that
service's own fields → selling price → save, and one write at the end.
Nothing is created until Save, so an abandoned form leaves nothing
behind; the old flow left a list of empty shells.

`booking_service_form.dart` holds the inputs, so the quick form and the
component editor cannot drift apart when a field is added to a spec.

Converting a lead opens the same form through
`BookingPrefill.fromLead`, which reads its answer off the draft
`bookingFromLead` builds — the rules about a lead stay in one place.

### Services

`tour` gained a spec; `groupTicket` reuses the air-ticket spec;
`groundHandling` stays on the escape hatch deliberately. Air tickets
gained trip type and arrival; Umrah gained a travellers list.

The register's per-service tabs are DERIVED from `SERVICE_LABELS` in
`functions/booking-mirror.js` (since Gateway v25; the repo Gateway is v26) and sent with every
create/adopt/refresh, so adding a service adds its tab with no second
edit and no Apps Script re-deploy. Every one of those three actions
self-heals an existing register — a missing tab is added, a drifted one
rewritten, a correct one left alone — and answers with `tabsAdded`,
which the console names in its snackbar. Nothing is ever renamed or
deleted.

### Costing and accounting

`BookingCostingPanel` records per-leg supplier costs and
`ConfirmedBooking.otherCosts` (the finance module's own `CostLine`).
Totals, gross profit and margin are derived. **Nothing posts** — the
invoice remains the only path to the ledger.

Reports, all behind the same gate: profit per booking, by service, by
day, by month, each with a TOTAL row.

### The console

A search on the rail that filters what is drawn rather than what exists;
a group heading only when something under it survived; the department
named in the footer. Payment and travel-window filters on the booking
list, and the selling figure on every row.
