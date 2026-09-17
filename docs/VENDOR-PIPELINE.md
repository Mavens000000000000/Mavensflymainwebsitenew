# Vendor pipeline — request → vendor → sheet

*Client asks → we record it → the right suppliers are told → their Google
Sheet fills itself → quotes come back.*

## What it was before

Requests were collected into four collections and then nothing happened.

| collection | written by |
|---|---|
| `inquiries` | contact, trip planner, Umrah customizer, flight inquiry, assistant |
| `bookings` | booking screen, visa application |
| `hotelRequests` | hotel request, procurement service request |
| `reviews` | share-your-journey |

Two things were missing, and both were quiet:

- **`hotelVendors.sheetUrl` was never read.** The field has existed since
  the hotel desk was built. The admin editor writes it; nothing anywhere
  consumes it. No request has ever reached a vendor's sheet.
- **`pushNotification()` was never called on a customer submission.** It
  fires from admin actions, the Twilio setup screen and the sheet
  importer. A customer request arrived and the only way to find out was to
  open the admin console and look.

Separately, about twenty CTAs "submitted" by opening WhatsApp with a
pre-filled brief and recording nothing at all — package pages, city pages,
the shortlist, the Umrah estimator, Hajj, visa country pages, flight
search, the travel assistant, the phone button. If the visitor closed the
tab at the compose screen, the enquiry had never happened.

## What happens now

```
  visitor submits, or taps a WhatsApp CTA
            │
            ▼
  inquiries / bookings / hotelRequests        ← lead_capture.dart also
            │                                    files the WhatsApp-only
            ▼                                    CTAs here
  fanOut  (functions/request-fanout.js, run by the onSnapshot listener
           in server/triggers.js on the Coolify API service — on create)
            │
            ├── normalise to one shape, whatever collection it came from
            ├── resolve vendors whose services match
            ├── POST the row to the Sheet Gateway for each vendor's sheetId
            │   (a vendor not yet migrated to the Gateway is still reached
            │    on its legacy per-sheet endpoint)
            ├── POST the same row to the owner's master sheet — only if a
            │   legacy masterSheetWebhook is set (superseded by the
            │   Central Leads register)
            ├── WhatsApp each vendor (Twilio, existing credentials)
            ├── raise a staff notification through notificationOutbox
            └── write requestFanout/<id> — who got told, and whether it worked
```

Code: `functions/request-fanout.js`, driven by `server/triggers.js` (see
[`COOLIFY_MIGRATION.md`](COOLIFY_MIGRATION.md)). `functions/index.js`
still registers it as a Cloud Function, but that shell is never deployed.

## Setting it up

The per-vendor Apps Script, the per-vendor *Sheet endpoint URL* and
`firebase deploy --only functions` are gone. Nothing here needs the
Blaze plan: the backend is `server/` on Coolify
([`COOLIFY_MIGRATION.md`](COOLIFY_MIGRATION.md)), and every vendor sheet
is served by one Sheet Gateway Web App deployed once by the owner
account ([`VENDOR-GATEWAY.md`](VENDOR-GATEWAY.md)).

### 1. The Gateway (owner, once)

Deploy `tool/sheets/mavensfly-gateway.gs` as `VENDOR-GATEWAY.md`
describes and paste the `/exec` URL into Procurement Desk → Settings →
Vendor pipeline → *Sheet Gateway URL*. The same panel holds the shared
token (with one-click rotate — the Gateway and Firestore rotate in the
same action), the master ON/OFF switch, auto fan-out, *Pull frequency*,
*WhatsApp vendors on a new request*, *Chase suppliers who do not reply*
and *Email the customer when a rate is approved*. It writes
`settings/integrations`, which the rules keep staff-only.

### 2. Each vendor

Procurement Desk → VENDORS → the vendor record:

- **Supplies which services?** — tick every service they can quote
  for. Leave all unticked and they receive NOTHING: an empty list
  matches no request (`selectVendors` in `functions/request-fanout.js`),
  and a request only that supplier could have taken shows NO VENDOR
  MATCHED on the desk rather than pretending to wait. A general-purpose
  supplier needs every chip ticked. (Only a record saved before the
  chips existed — no `services` field at all — still receives
  everything, so a pre-migration supplier is not silently cut off.)
- **Create sheet** — the Gateway builds the vendor's sheet inside the
  `MavensFLY Procurement/Vendors` Drive folder, one tab per service, and
  shares it with the vendor's e-mail as Editor. The sheet stays
  Restricted; nothing about it needs to be public.
- **Active vendor** and **Include in auto fan-out** — both must be on
  for the vendor to be selected.
- **WhatsApp on every new request** — off means their sheet fills
  silently.

A vendor set up before the Gateway, with a per-sheet `/exec` URL, keeps
working on that legacy endpoint until migrated; the fan-out carries both
paths.

## One reference, issued at submission

Every request gets an **`MF-REQ-yymmdd-nnnn`** reference the instant the
form is submitted — before anything is written, so a visitor whose
submission fails still leaves with something to quote back. The same
string is what the customer sees, what the tracker looks up, what the
vendor sheet's `requestId` column carries and what the audit log records.

Before this there were four schemes at once: `HR-`, `TR-` and `FR-` for
procurement requests, and the raw Firestore document id for everything
else. A visitor who filled in the contact form got no reference at all,
and the vendor sheet's `requestId` for that lead was a 20-character
Firebase id nobody had ever been shown.

Requests filed under the old prefixes keep them. Both formats are looked
up the same way, so nothing needs rewriting.

### Suppliers live in `vendors`

The collection was `hotelVendors` and the class was `HotelVendor`. The
same people supply transport, Ziyarat, air tickets and ground handling —
a class named after one service is how a generic procurement engine
quietly becomes a hotel one again.

**The old collection is not deleted and not touched.** Admin →
Procurement → Vendors shows a banner listing how many suppliers are still
only in `hotelVendors`, with a button that copies them across. It keeps
the document ids, so every `hotelQuotes.vendorId` and `requestFanout`
record still points at the right supplier; it never overwrites a vendor
that already exists in `vendors`, so pressing it twice cannot push stale
data over an edit.

Until that button is pressed, the fan-out falls back to reading
`hotelVendors` — deliberately, and only when `vendors` is empty. Without
that, every request between the deploy and the click would reach
no supplier at all, silently, with a clean fan-out record saying zero
vendors matched.

### Statuses

The lifecycle is `RequestStatus` in `lib/data/models/procurement.dart` —
12 statuses, shared by every service. The previous enum was hotel
vocabulary (`hotelSelected`, `voucherIssued`) in a system that also
sources visas and air tickets.

Old status names are translated on read and rewritten the next time staff
touch the request; there is no migration script to run. Three have no
direct counterpart: `availabilityConfirmed` → `RATE_SELECTED`,
`paymentReceived` → `CONFIRMED`, `voucherIssued` → `CONFIRMED`.

`CANCELLED` now carries step −1 rather than a high index. It used to be
declared last, and the public tracker drew every step below the current
one as a completed green tick — so a pilgrim whose Makkah request had
been cancelled saw every step ticked through "Voucher Issued", with a
live **Book Now** button underneath.

## Vendors never see a customer

The sheet contract carries **no customer block at all** — not a name, not
a phone number, not an email, and no key even named `customer*`. An
earlier version had four headed columns of exactly that, which handed
every supplier a working call list of MavensFly's customers: the agency's
whole book, given to the people best placed to go around it.

A supplier quotes against a service, a destination, dates and quantities.
Who is travelling is not one of the inputs.

| REQUEST — MavensFly asks (locked) | YOUR QUOTE — the vendor answers | THE BOOKING — the vendor files | SYSTEM — hidden |
|---|---|---|---|
| `Request ID` `Sent On` `Reply By` `Service` `Campaign` `Last updated`, then the service's own columns (`City`, `Check-in`, `Route (From → To)`, `Pax`, …) | `Available` `Adult rate` `Child rate` `Infant rate` `Currency` `Rate basis` `Total quoted` (locked, Gateway-computed) `Valid until` `Inclusions` `Exclusions` `Notes` `Attachment link` `Submitted` | `Booking ref` `Booking document` `Booking notes` `Booking submitted` | `Status` `Pulled at` `Row hash` `Booking pulled at` `Rate model` |

`functions/sheet-model.js` is the source of truth for these headers (the
Gateway carries a copy). The legacy per-sheet endpoint
(`tool/sheets/mavensfly-sheet-endpoint.gs`) still uses its older
14-column `requestId … status` row for vendors not yet migrated.

The answer columns are sent empty and tinted in the sheet, so the vendor
can reply in place. A sheet without them is a notification the supplier
has to answer somewhere else — which is how a procurement thread ends up
in WhatsApp with no record.

`tool/rules/fanout.test.mjs` asserts the absence: no customer name,
phone or email anywhere in the payload, and no key named `customer*`.

## Security

The endpoint URL is a **bearer credential** — whoever holds it can append
to that sheet. So:

- it lives in `vendors`, which `firestore.rules` keeps staff-only
- it is never read by the storefront and never shipped to a browser
- the script rejects any POST without the matching `SHARED_TOKEN`
- `requestFanout` is `allow write: if false` — only the Admin SDK writes
  it, so a client cannot forge a delivery record and make a request that
  reached nobody look as though it had

If a URL leaks, redeploy that web app. The old URL dies immediately.

## A backfill is not three hundred new demands

Importing an Excel file of historical leads creates one `inquiries`
document per row, and every one of them lands in the fan-out. Both
importers stamp `fanout: {done: true}` to prevent that — but a guard that
lives only at the call sites fails the day somebody adds a third import
path and does not know to stamp it, and by then every supplier's phone
has rung three hundred times.

So the fan-out decides for itself: a request stamped as an import, **or
carrying a `createdAt` more than six hours old**, gets its sheet row and
no WhatsApp. Six hours is comfortably longer than any real request takes
to reach the function and far shorter than a backfill.

A document with no date, or an unreadable one, is treated as real —
silently dropping a genuine supplier notification is worse than one
unexpected WhatsApp.

## Delivery guarantees, honestly

`retry: false`, matching the existing notification dispatcher. A retried
fan-out re-appends rows to a vendor's sheet, and **a duplicated request is
worse for a supplier than a late one**. Instead:

- every attempt is recorded on the request under `fanout`
- a second run is skipped by the guard at the top of the trigger
- failures land in `requestFanout` with the HTTP status and response body

So a vendor sheet that is down means a visible failed delivery, not a
silent one and not a duplicate row. Someone still has to look — see the
open item below.

## And back again — quotes returning

```
  vendor types a rate into the tinted columns of their own sheet
            │
            ▼
  pullQuotes  (functions/vendor-pull.js, run by the minute tick in
               server/crons.js whenever the admin-set interval has elapsed)
            │
            ├── POST readQuotes / readBookings to the Gateway, per vendor sheetId
            │   (a legacy endpoint is read with GET ?action=rows&token=…)
            ├── match each row's requestId to a real request
            ├── skip rows the vendor has not answered yet
            ├── upsert hotelQuotes/<vendorId>_<requestRef>
            ├── move the request to QUOTATIONS_RECEIVED (and no further)
            └── write vendorPulls/<id> — who answered, what failed and why
```

Code: `functions/vendor-pull.js`. The cadence is the admin's —
Procurement Desk → Settings → Vendor pipeline → *Pull frequency*: 2, 5,
15, 30 or 60 minutes, default 5 (`PULL_CHOICES` in `server/crons.js`).

**This did not exist.** `syncVendorSheet` in the admin reads a sheet
through the public gviz CSV endpoint, which needs `sheetId` and `gid` and
a link-shared sheet — and the desk's "Sync all" filters on
`sheetId.isNotEmpty`. A vendor set up exactly as this guide describes has
a `sheetWebhookUrl` and nothing else, so rows went out to them forever
and nothing came back. It also only ran while a staff member had the
console open and pressed a button; quotes arrive when the supplier is at
their desk, not when you are at yours.

For a Gateway vendor the pull asks the Gateway for the sheet by
`sheetId` (`readQuotes`, and `readBookings` for the booking block) and
collects only rows whose **Submitted** box is ticked and whose *Pulled
at* is still empty; the shared token is required. A legacy per-sheet
endpoint is read with `doGet(action=rows)`, token required — the URL
alone is treated as leaked until proven otherwise.

### What a supplier cannot do

- **Quote as somebody else.** The vendor identity on a quote comes from
  the record we pulled *from*, never from anything typed in the sheet.
  Otherwise a supplier could post a rate under a competitor's name.
- **Quote against a request that does not exist.** Unmatched references
  are counted and reported, never written.
- **Drive the pipeline.** A sheet can move a request to
  *quotations received* and no further. Selecting a rate, confirming and
  taking payment stay decisions a person makes in the console — Firestore
  is the source of truth and the sheet is a communication layer.
- **Reopen a finished booking.** A supplier answering weeks late cannot
  drag a CONFIRMED request back to quoting.

A row whose answer columns are all empty is not a quote — that is every
request the moment it is pushed, and writing them would fill the
comparison screen with zero-rate entries from every supplier.

## Cost, margin, selling price

`lib/data/models/margin.dart`. Two numbers that must never be confused:

- **cost** — what the supplier invoices MavensFly. Internal.
- **selling** — what the customer is quoted. The only one that leaves.

Approving a quote used to publish `q.rate` — **the supplier's own cost** —
straight onto the customer's tracker. So a customer saw the wholesale
figure with no margin on it before anyone had quoted them, and any later
attempt to charge more read as a markup applied after the fact.

Margins live in `settings/margins`, staff-only by rule, edited from
Admin → Procurement → **Margins**. Fixed amount or percentage, with an
optional round-up. Resolution is most-specific-wins: a deal with one
supplier beats the service rate card, which beats the house default.

Rounding is always **up**. Rounding a selling price down takes the
difference out of the margin, and on a 500-rupee step across a few
hundred bookings that is real money given away by a default nobody chose.
A negative margin is floored at cost — a minus typed into a percentage
field is a data-entry error every time.

Selling at cost is **flagged** on the comparison rather than passing
silently: it is a margin rule nobody filled in far more often than a
decision.

The comparison ranks on the **selling** price, not the cost. Two
suppliers can quote the same cost and produce different customer prices
when they carry different margin deals, and ranking on cost recommends
whichever earns less. The outlier warnings still judge **cost**, because
"well below the others" is about a supplier pricing a different room, and
a margin difference is not evidence of that.

`tool/rules/customeremail.test.mjs` asserts the customer email quotes the
selling price and never the cost or the margin — including that a missing
selling price sends **nothing** rather than falling through to cost.

## Choosing between quotes

`lib/features/procurement/quote_comparison.dart`. Nothing selects itself:
the desk marks **BEST VALUE** and, separately, **CHEAPEST** — and shows
both only when they disagree, because that disagreement is the entire
point of comparing. Approving asks for confirmation and states in rupees
how much more than the cheapest quote is being spent.

It replaces a score that was 60% price, 25% track record, 15% response
speed, badged "AI RECOMMENDED". Three things were wrong with it:

- **It was not reproducible.** The speed term decayed against
  `DateTime.now()`, so the verdict could change between two openings of
  the same dialog with no new information.
- **The track record was small-sample noise.** A supplier quoted once and
  accepted once scored 100% and beat one at 50 out of 60. An unknown
  supplier scored 0 and could never win, so could never build a record.
- **It was not AI**, and the label mattered more than the maths. A
  machine's verdict with no reason attached trains a person to defer to
  it — the thing the brief guards against.

Each verdict now carries its reason in words, and the cautions a person
should see are shown rather than folded into a number: a rate well below
the field (usually a different room category or a per-person figure), an
expired validity date, a first-time supplier, or a request where only one
quote arrived.

## A supplier's screenshot, filed rather than linked (§9, §11)

Suppliers paste a link into the `Attachment link` column — their own Drive,
a Dropbox, an image host. **Those links rot.** They tidy up, the share
expires, the account closes — and a quotation approved six weeks ago
loses the screenshot it was approved *on*. That screenshot is the
evidence for what was agreed.

So a copy is filed into the agency's own Drive. What is filed, and
where, depends on how the supplier attached it:

- **A screenshot pasted into the cell** (Insert → Image → in cell) is
  read by the Gateway (`extractCellImage_`, and `readQuoteAttachments`
  for one pasted after the pull) and filed flat in
  `MavensFLY Procurement / Attachments`, named
  `<reference> - <tab> screenshot.png`. There is no per-request or
  per-supplier folder tree, and no size cap, on this path.
- **A link typed into `Attachment link`** is kept as the supplier's own
  link. The `archive` action that copies a link into a
  `MavensFLY Procurement / <reference> / <supplier>` folder tree, with
  a 25 MB cap, exists only in the legacy per-sheet script
  (`tool/sheets/mavensfly-sheet-endpoint.gs`); the pull posts it to the
  legacy `masterSheetWebhook`, so it runs only while that endpoint is
  configured.

The copying is done by a script the **owner's** account deployed — the
Gateway executes as that account — because `DriveApp` files into
whichever account deployed the script; a vendor's copy would file into
the vendor's Drive.

- The supplier's original link is **always kept**. A failed archive
  degrades to "the link we were given", never to no attachment at all.
- Filenames are stable per vendor per request, so the Drive side
  recognises a re-pull. Without that the same screenshot lands 96 times
  a day.
- `http(s)` only for a typed link, checked before the legacy archive
  fetches anything. Nothing typed by a third party into a spreadsheet
  should decide what the agency's Google account reaches for.
- Media never reaches the customer. It is attached to the quote, and the
  customer email carries the reference, the dates and the rate — nothing
  else.

## Three answers, not one (§12, §15, §18)

A reviewer can **Approve**, **Reject** or **Request revision**. A desk
that can only approve ends up approving something it does not like,
because there is no other button.

Rejecting records a reason internally. Requesting a revision writes the
note into `vendorMessages`, which `deliverVendorMessage` sends to that
supplier's WhatsApp — so the field says *"the supplier will read this,
word for word"*, because they will. Queued rather than sent from the
browser: Twilio's credentials live only in the function, and a queued
intent survives a delivery failure as a visible row rather than a click
that appeared to work. Only the function may stamp one delivered; a
client that could set `sent` could mark an undelivered message as sent,
and the desk would stop chasing a supplier who was never told.

A rejected quote, or one sent back, **drops out of the comparison** — it
is not recommended and does not set the "cheapest" bar the others are
measured against. Otherwise a rejected PKR 100,000 quote stays cheapest
and every live option is shown as costing 85,000 more than something
that is not on the table.

### Per-vendor status

`lib/data/models/quote_status.dart`. Mostly **derived**, because a stored
status field drifts and a status that lies is worse than none — an
operator told "Responded" stops chasing.

*Not sent* (we never reached them — no endpoint, no number) is kept
separate from *Sent — no reply yet*, because the first is our
configuration and the second is theirs. *Replied, no rate* is its own
state: neither an offer nor a decline, and the one action that helps is
to ask again.

`overdueBy` returns nothing for a supplier who already answered, or one
we never reached, or a clock skewed into the future — the groundwork for
§19's reminders, without which a reminder schedule chases phantoms.

## Chasing the ones who go quiet (§19)

A request goes to ten suppliers and four reply. The other six are the
whole reason a procurement desk has a telephone, and nothing was tracking
them.

`remindVendors` runs hourly and queues reminders into the same
`vendorMessages` queue the revision requests use. Timings are the
owner's, in Procurement Desk → Settings → Vendor pipeline: *Chase
suppliers who do not reply* and the hours box under it, `24, 72` by
default — or switch it off.

**What it refuses to do** is most of the design, because a reminder is a
WhatsApp to a real business partner and reminding somebody about a
request they answered yesterday is how a procurement contact starts
muting you:

- a supplier the request never reached is **not** chased — no endpoint
  and no number means we never asked, and chasing them is chasing our own
  configuration
- a supplier who has quoted is never chased again
- a decided request chases nobody
- a clock skewed into the future does not read as a very long wait and
  fire every level at once
- **one run is capped at 40.** Switching this on with three hundred stale
  requests would otherwise fire six hundred messages in a minute — the
  same shape as the Excel-import blast, and the same answer. The rest
  wait an hour, which for a message already a day late costs nothing.

Reminders are keyed by a deterministic document id — reference, vendor,
level — so running the job twice in the same hour is a no-op. A flag
somebody has to maintain is the part that fails.

## Telling the customer (§17)

`functions/customer-email.js`, fired by the `hotelRequests` listener in
`server/triggers.js` when a quote is approved. It sends through
`functions/email-channel.js`, first configured wins:

1. **SMTP** from the company's own mailbox — credentials in the
   write-only vault `secrets/smtp`, entered at Admin → Email & AI Setup
   (env vars as fallback). The quotation PDF rides this channel only.
2. The Gateway's `sendEmail` action — Apps Script `MailApp` under the
   owner's Google account, no key, no domain verification, no bill.
3. The legacy master-sheet webhook, consulted only when no Gateway URL
   is set.

Never a vendor's script: that would send the agency's mail from the
supplier's account. `/healthz` reports which channel is armed, and every
attempt is logged to `emailLog`.

**Off until somebody turns it on.** `settings/integrations.emailCustomers`
must be exactly `true` — Procurement Desk → Settings → **Vendor
pipeline** → *Email the customer when a rate is approved*.
There are live requests in the database; deploying a function that emails
real customers the moment it lands is not a decision code gets to make.

The customer is told the reference, the service, the dates and the rate.
Not which supplier, and not what the supplier charged: a customer who
learns the hotel's name books with the hotel, and one who learns the
wholesale rate never accepts the retail one. Asserted in
`tool/rules/customeremail.test.mjs`.

It sends once per request, on the transition only — a desk editing an
internal note on an approved request must not put a second quotation in
somebody's inbox — and the "notified" stamp is written only after the
send succeeds, so a failure retries rather than losing the customer
silently.

### Which rate the customer sees

Approving a quote publishes the **selling** price — the supplier's cost
with the margin from `settings/margins` applied (`priced.sellingPkr` in
`lib/features/admin/admin_hotel_desk.dart`) — as `tentativeRatePkr` on
the public tracker, and writes `sellingPkr` on the request. That is the
figure the e-mail quotes unless **Set final rate** has been used, which
publishes a different number and takes precedence. Cost and margin stay
on the staff-only request document; only the selling figure crosses the
mirror. With no margin rule set the selling price equals the cost, and
the comparison flags it rather than passing it silently.

## The board (§20)

Computed from the requests and quotes already on screen, never stored. A
counter somebody increments drifts the first time a write fails halfway,
and a dashboard that is quietly wrong is worse than one that is missing —
it gets trusted.

Three of the figures are deliberately not the obvious implementation:

- **Awaiting vendors** means *we asked and nobody has answered*. A
  brand-new request nobody has distributed does not count — nobody was
  asked, and counting it sends the desk chasing suppliers who received
  nothing.
- **Typical reply** is the **median**, not the mean. One supplier
  answering a stale request three weeks late drags an average into
  uselessness, and the number exists to answer "how long do I normally
  wait".
- **Reply rate** is blank rather than 0% when nothing has been quoted.
  "0%" against no data reads as a catastrophe, and somebody will act
  on it.

A supplier's own record is measured against the requests they were
*asked*, not every request in the system — otherwise a hotel supplier
scores badly for not quoting air tickets. Below three requests there is
no rate at all: two out of two is not a 100% record, it is two requests.

## Seeing whether any of it worked

Admin → Procurement → **Delivery**.

Every fan-out has always written `requestFanout/<id>` — who was told,
whether their sheet accepted the row — and every pull writes
`vendorPulls/<id>`. Both were correct and **invisible**: nothing anywhere
displayed them, which is exactly why "vendor sheets not working" was a
hunch rather than a diagnosis. A supplier whose script is deployed with
the wrong access setting, one still running the write-only version, and
one who simply has not replied yet all looked identical.

The screen separates the three states that mean different jobs:

| | means |
|---|---|
| **No sheet endpoint set** | a setup task — they get WhatsApp only, and no quote can come back |
| **An error** | a broken sheet, quoted verbatim from what Google returned |
| **Reachable** | working; nothing to do |

Below that, one row per distributed request with how many suppliers
accepted it. Only the failures are expanded — a list of twelve "ok" lines
buries the one that matters.

Supplier endpoint URLs are **never rendered**: they are bearer
credentials, and the screen shows only whether one exists and what
happened when it was last used.

## Tracking, without publishing the customers

`hotelRequestStatus` is the public mirror: one document per request, keyed
by the reference, carrying the status, the destination and `phoneKey` —
the last nine digits of the customer's number, so somebody who lost their
reference can still find their request.

The rule was `allow read: if true`. **In Firestore `read` grants `list` as
well as `get`**, so anyone at all could enumerate the collection and walk
off with every customer's destination, dates and phone number. Nine digits
is not a redaction: a Pakistani mobile is eleven digits and starts `03`, so
the last nine leave nothing to guess. The "privacy-safe trailing-digits
key" was the number itself.

Now `allow get: if true` — the document id *is* the reference, so reading
one means you were given it — and `allow list: if isStaff()`. Lookup by
phone runs through `trackRequest` (`functions/track.js`), where the caller
must already know the number instead of downloading the set, and the
response is built from an **allowlist**: a field added to the mirror next
year is not public by default, which is exactly how `phoneKey` became
readable.

## Not done

- **`vendorPulls` is written and not displayed.** The actionable half of
  it — the reason a sheet could not be read — is stamped on the vendor
  row and shows on Admin → Procurement → **Delivery**, so the raw pull
  log is only needed for forensics.
- **Sheets set up before the pull shipped need one re-paste each.** The
  older script could only be written to. The pull names this exactly
  ("running the older, write-only script — re-paste and redeploy") rather
  than reporting a broken sheet. See Task 6 in OWNER-TODO.md.
- **Untested against live Firebase.** This session has no Firebase
  credentials, so neither function has run against a real project. Both
  are exercised end-to-end against a fake Firestore and a real local HTTP
  server (`tool/rules/fanout.test.mjs`, `tool/rules/vendorpull.test.mjs`)
  and the rules against the emulator, but the Apps Script itself has
  never executed — Google runs it, and nothing here can. Test on one
  vendor with one sheet before switching the rest on.
- **`reviews` is deliberately not fanned out.** A customer review is not a
  request and no supplier needs to quote for it.
