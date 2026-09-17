# Booking CRM — architecture decisions

Written after auditing the existing system, before any code. Every
decision below exists because the audit found a specific way of getting
it wrong.

## The problem the audit surfaced first

**Three unrelated things in this codebase already use the word
"booking", and conflating any two of them breaks something live.**

| Thing | What it actually is |
|---|---|
| `bookings` collection | A **public intake form submission** — a package enquiry or visa application. It is a LEAD. `BookingStatus.confirmed` is written *nowhere*. It feeds the CRM as `LeadKind.booking`, and it is a **fan-out source**, so anything written into it WhatsApps the vendor panel. |
| `hotelRequests` with `status: CONFIRMED` + `issuedDocument` | **The real confirmed booking today.** A supplier files an issued ticket or voucher, the pull writes `issuedDocument` and flips the status. The only place in the system that mints "confirmed" from evidence rather than from a click. |
| `bookingFiles` (`MF-FILE-…`) | Accounts-only **file costing** — sell/cost/margin, with its own ledger import and its own dedupe. |

A fourth, `bookingDocuments`, is the supplier's reservation record and is
read-only to every client.

## D1 — The Booking CRM is a NEW collection, `confirmedBookings`

Not `bookings`: that is a lead intake and a fan-out source
(`functions/request-fanout.js:80`). Writing a confirmed booking into it
would WhatsApp the entire vendor panel about a booking that is already
done.

Not `hotelRequests`: a request is the *ask*. A booking is what happens
after the ask succeeds, and a single request can produce more than one
(a package that is a flight plus two hotels).

Doc id **is** the booking number, so a retry updates rather than
duplicating — the same rule `invoices/{RCP-number}` already follows.

## D2 — `MF-BKG-` is its own prefix namespace

`deleteInvoiceDoc` and `cancelInvoiceDoc` sweep the ledger with a prefix
range query (`refNo >= number && refNo < number`) and act on every
`AUTO ·` row inside it. A booking reference that is a prefix of an
invoice number — or vice versa — would be swept by the other document's
cancel. `MF-BKG-` shares a prefix with nothing.

Minted through the existing `docNumber()` helper. There are already four
numbering schemes and a 30-line comment explaining what happened when
someone invented a fifth; this is not a fifth, it is a new prefix on the
existing one.

## D3 — The booking posts NOTHING to the ledger. Ever.

The brief says "do not create a separate duplicate accounting system",
and the audit found exactly how that goes wrong:
`admin_finance.dart` already turns a `bookings` document into a `sale`
voucher, and `_postInvoiceLedger` posts a `sale` under the invoice
number. `autoPost` dedupes on `(refNo, voucher)` — **two different
references for the same sale do not collide, they double the revenue.**

So: a booking's financial panel is a **read-only projection of the
linked invoice and its vouchers**. Selling price, cost, margin, received,
outstanding, refund — every one is computed from
`invoices/{invoiceNumber}` and the ledger, never stored on the booking
and never posted by it.

If a booking has no invoice yet, the panel says so and offers the
existing "Create invoice" flow. That is the only path to money.

Consequence: no `refNo: '${…}-SUFFIX'` is minted by this module, so
`check_vouchers` has nothing to guard here — and that guard was extended
to scan all of `lib/` before this module was written, so if that ever
changes it will be caught.

## D3b — TWO status levels, because one is always a lie

The research settled this. Tourplan states it plainly: *"Service statuses
reflect the status of individual services whereas booking statuses relate
to the entire booking."* Travelport's Universal Record, TourCMS and
Rezdy all do the same.

A booking is **CONFIRMED** — the customer has committed, money is due —
while three of its five components are still on request with suppliers.
With a single status field you are forced to invent lies like "partially
confirmed", and the brief's own list (documents pending, vendor
confirmation pending) is really a list of *component* states wearing a
booking's clothes.

So:

- **`BookingStage`** on the header — the commercial state of the deal.
- **`ComponentStatus`** per service component — the fulfilment state with
  that supplier.

And, following TourCMS, **payment state and cancellation are separate
axes, not values in the status enum**. Payment is derived from the
ledger (D3). Cancellation is an object — `cancelledAt`, `cancelledBy`,
`cancelReason` — because a booking marked "Cancelled" with no refund
tracking is how an agency loses money quietly.

## D3c — A status must gate something

Tourplan's statuses are not labels; each carries flags that decide what
the system will *permit* — can issue a voucher, can invoice, consumes
allocation. Liability is recognised in the ledger from the voucher flag.

The test applied to every stage and component status here: **it must
have an owner, a deadline, and exactly one action that moves it
forward.** Anything failing that test is a filter, not a state, and it
was deleted.

## D3d — One header, typed components, and an escape hatch

Three shapes were considered:

| Shape | Cost |
|---|---|
| One flat record with every service's fields nullable | Nothing stops a hotel row carrying a PNR. Rots. |
| A separate collection per service | "What is happening tomorrow?" becomes a union that someone forgets to extend when the next service ships — **the dashboard silently stops being correct, with no error** |
| One header + typed components | Adding a service touches no cross-cutting query |

The third. It is what Travelport's Universal Record does (one header,
typed `AirReservation` / `HotelReservation` / … sub-records) and it is
where IATA ONE Order is taking the whole industry.

The escape hatch is the part worth stealing: Travelport keeps **passive
segments** so that things booked outside the system still live inside
the record for accounting and reporting. Here that is
`ComponentKind.other` — ziyarat, a Nusuk permit, qurbani, a SIM card
can all ship on day one with no new code, and graduate to a typed spec
when they earn one.

**Firestore shape.** The components are an array on the header document,
not a subcollection. A subcollection would need `collectionGroup`
queries, which need composite indexes, and this project runs with
`firestore.indexes.json` deliberately empty and a build guard that fails
any query needing one. An array keeps every cross-cutting query a simple
read of the header collection. A booking with five components is a few
kilobytes against a 1 MB ceiling.

The one concession: `travelStartAt` and `nextDeadlineAt` are rolled up
onto the header so the dashboard can range-query them. They are a
**cache, recomputed from the components on every write by one
function** — never typed by a human, never authoritative.

## D4 — One status vocabulary, projected, not forked

`RequestStatus`, `BookingStatus` and `LeadStatus` already overlap on the
word "confirmed", and `RequestStatus._legacy` is the scar from the last
fork.

`BookingStage` is the booking's own lifecycle — the brief names states
that no existing enum has (documents pending, vendor confirmation
pending, ready for travel, on hold, partially refunded). The intent was
that it **projects one-way onto `RequestStatus`** when a request is
linked, so the customer tracker and the vendor sheets only ever see
words the glossary already defines, through a single tested map.

**Status: decided, not built.** No such projection exists. Nothing in
`lib/data/models/booking_crm.dart`, `booking_spec.dart`,
`lib/features/admin/booking_repo.dart`, `booking_providers.dart` or
`admin_booking_crm.dart` references `RequestStatus`, and
`functions/booking-mirror.js` writes only the linked `Request Number` to
the register, never a status. A booking cancelled or marked ready for
travel leaves the linked `hotelRequests` document — and the public
tracker built from it — at whatever the procurement desk last set. Until
the map is written, the tracker is driven only by the procurement desk,
and a request must be cancelled there as well as in the CRM.

## D5 — Service-specific fields are a registry, not a schema

`BookingServiceSpec` per service: its own typed fields, its own task
template, its own date semantics (which field is "travel date", which is
"check-in"). Adding Hajj or ziyarat is an entry in `kBookingSpecs`, not
a migration and not a new screen — the same shape the marketing form
specs use.

Common fields are universal and live on the document; service fields
live in a `fields` map, typed on the way in by the spec.

## D6 — Urgency is computed, never stored

`desk_metrics.dart` already states the rule. A stored "overdue" flag is
wrong the moment the clock moves and needs a job to correct it. Every
alert in this module is derived from the booking's own dates at read
time, so it is right at midnight without anything having run.

## D7 — Documents reuse the existing store

There is **no Firebase Storage in this project** — the bucket name in
`FirebaseOptions` is boilerplate and nothing can reach it. Customer
documents are base64 data URIs inside Firestore, ≤600 KB by convention
against a 1 MB document ceiling; supplier documents are Drive URLs
written server-side.

A booking's documents subcollection follows the same shape, and its
delete path must sweep the subcollection explicitly — Firestore never
cascade-deletes, and the last time that was forgotten it orphaned
passport scans.

## D8 — Vouchers go through the existing engine, with a second route

`POST /admin/voucher/:id` (`server/app.js`) issues a voucher for a
procurement request, and `voucherBlockers` in `functions/voucher-model.js`
refuses unless there is an *issued* supplier document — the one guard
that stops the company printing a promise for a booking that does not
exist.

The Booking CRM does not call that route. It has its own,
`POST /admin/booking-voucher/:number/:componentId`, because a voucher is
issued per component and filed under the component id.
`functions/booking-voucher.js` is a mapper, not a second engine: it
projects the component onto the request shape the engine reads, so the
same `voucherBlockers` apply (plus `bookingVoucherBlockers` for the
booking's own preconditions), and the document, rows and PDF are the
code that already ships. The route allocates the number itself with
`nextVoucherNumber` inside a transaction.

What differs is the permission gate. The request route requires
`vouchers.issue` or `procurement.manage`; the booking route requires
`vouchers.issue` or `bookings.update` — and `bookings.update` sits in
every department default that carries `bookings.*` (D9). Whether the
booking route should be tightened to match the desk route is an open
decision, not something this document has settled.

## D9 — Permissions reuse `bookings.*`

`bookings.view`, `bookings.update`, `bookings.approve` and
`bookings.cancel` already exist in the catalog, already sit in eight
department defaults, and the last two are enforced nowhere — free to
claim rather than inventing a new module name.

Department scoping is applied in Dart, as the leads screen does, because
composite indexes are deployed by hand here and a missing one throws
`FAILED_PRECONDITION` for every department user.

## D10 — The conversion reuses the lead's own choke points

`setLeadStatus(lead, won)` already stamps `wonAt`, appends a note, logs
an activity entry and fires a notification. Conversion calls it rather
than duplicating it, and writes **no second lead** — the audit found
five distinct ways a duplicate customer or lead can be created here.

## D11 — Deadlines are instants with a timezone, and urgency is a function

Every deadline in this business is in someone else's clock. A Hotelbeds
free-cancellation deadline is in the destination's timezone — Makkah is
UTC+3 and Lahore is UTC+5, so "cancel by 23:59" is two hours earlier
than the desk assumes. An airline ticketing time limit cancels at the
responsible office's local midnight when no time is given.

So a deadline is stored as a UTC instant plus the timezone it was
quoted in, plus what kind of deadline it is. Never a free-text note:
"TTL Friday" is unqueryable, therefore unalertable, therefore invisible.

Severity is computed from `deadline − now` at read time. Nothing stores
"overdue". A stored urgency is wrong the moment the clock moves, needs a
job to correct it, and does not stop being urgent when the booking is
cancelled.

## D12 — The ticketing time limit is the highest-value field here

It is the one deadline that silently destroys a confirmed sale: the
airline cancels the segments and the customer finds out at the airport.
The internal deadline is deliberately set **earlier** than the airline's,
and the alert fires against the internal one.

Its sibling is the void window — in a BSP market like Pakistan a ticket
can only be voided the **same day** it was issued. Missing it turns a
free correction into a refund with fees.

## D13 — Alerts: three tiers, and CRITICAL has a volume budget

The failure mode is documented and measured: in clinical monitoring,
80–99% of alarms are false or insignificant, and the result is
desensitisation and *missed real alarms*. A travel CRM that notifies on
everything reaches the same place.

- **CRITICAL** — irreversible loss within ~24h. Notifies the named
  owner. **Budget: fewer than five a day for the whole agency.** If it
  exceeds that, the tier definition is wrong, not the volume.
- **HIGH** — loss within 7 days. Morning digest only.
- **WATCH** — everything else. A dashboard tile. No notification.

Re-notify **at most once per calendar day** while the condition
persists — not only on a severity transition. `functions/booking-alerts.js`
keys a deadline alert `bkdeadline_<number>_<component>_<kind>_<day>` and
an overdue-task alert `bkoverdue_<number>_<day>`, so the fifteen-minute
sweep in `server/crons.js` produces one message a day rather than
ninety-six; a passed deadline is said once more on the day it passed and
then dropped. The consequence: a deadline three days inside a 72-hour
critical window WhatsApps the assignee each morning until it passes.
Re-notifying only on a severity transition was the design intent and is
not what is built.
Auto-suppress on cancelled, completed and waived. Every alert carries
what will be lost, when exactly, who owns it, and one action — or it is
a dashboard row, not an alert.

## D14 — Tasks: templates belong to the component, and "not required" is three states

A checklist attached to a booking has to be maintained by hand. A
checklist whose templates attach to the **component type** maintains
itself: adding a hotel adds "get the confirmation number", "record the
free-cancel deadline", "issue the voucher".

Due dates are **rules**, not dates — an anchor (`departure`, `check-in`,
`ticketing deadline`, `visa must-enter-by`) plus an offset. Stored
materialised for the index, and recomputed whenever the anchor moves,
because when a group's flight shifts three days, thirty derived
deadlines shift with it.

"Not required" is three different things, and conflating them destroys
the only completeness signal there is:

| | created? | counts toward completion? | alerts? |
|---|---|---|---|
| **not applicable** — conditional, never instantiated | no | no | no |
| **waived** — applicable, consciously skipped, with a reason and a name | yes | no | no |
| **blocked** — applicable, cannot proceed yet | yes | **yes** | **yes** |

Readiness is **blocking-task-based, never a percentage**. A booking at
92% with an unissued ticket is not 92% fine.

## D15 — Documents belong to a traveller, not a booking

**Status: decided, not built.** Documents are stored per booking, at
`confirmedBookings/{number}/documents`
(`lib/features/admin/booking_documents.dart`) — the shape D7 describes
and the shape this decision argues against. There is no traveller-level
document store and no passport-expiry alert. The text below is the
intent.

A passport is reused across five bookings over three years. Attached to
a booking, you get five copies, five expiry dates and no reliable
"passport expires within six months of travel" alert.

And the dates come **out** of the document into columns — passport
number and expiry, visa number, issue date, must-enter-by. A date locked
inside a PDF cannot drive an alert.

## D16 — Passport custody is a state, not a note

**Status: decided, not built.** No custody field, state, alert or tile
exists anywhere in `lib/` or `functions/`; `functions/booking-alerts.js`
raises only deadline, overdue-task and travel-date-approaching alerts. A
passport held in the office has no tracked state today.

For a Lahore Umrah operator this is arguably the highest-consequence
object in the system, and no general travel CRM models it: who holds the
physical passport, where it is, when it is expected back. The design is
that it gets its own state, its own overdue alert and its own dashboard
tile.

## D17 — Umrah realities that are booking blockers, not paperwork

- Since June 2025 an Umrah visa is not issued unless the housing
  contract is documented on **Nusuk Masar** in a Ministry-licensed
  hotel. The Nusuk reference therefore belongs on the hotel component,
  and a booking without one is blocked, not merely incomplete.
- An Umrah visa **auto-cancels 30 days after issuance** if the pilgrim
  has not entered. `mustEnterBy` is a real deadline with a real cliff.
- Season-wide cut-offs (last issuance, final entry, mandatory exit) are
  **agency-level** constraints every booking inherits.
- Passport data quality is a **ticketing blocker** — an incomplete APIS
  record inhibits ticket issuance outright.

Sources for all of the above are recorded in the research notes; the
season-specific dates and the transport-on-Nusuk requirement were flagged
as needing verification each season rather than hard-coding.
