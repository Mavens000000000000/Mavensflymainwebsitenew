# MavensFly Procurement System — Operations Manual

> **SUPERSEDED — this manual describes a desk that no longer exists.**
> It is kept as history. Do not train staff or brief vendors from it.
> Read [`VENDOR-GATEWAY.md`](VENDOR-GATEWAY.md) (the Gateway and the sheet
> model), [`VENDOR-PIPELINE.md`](VENDOR-PIPELINE.md) (the pipeline end to
> end) and [`PROCUREMENT_ACCEPTANCE.md`](PROCUREMENT_ACCEPTANCE.md)
> (proving it on the live system). The owner's outstanding steps are in
> [`OWNER-TODO.md`](OWNER-TODO.md).
>
> What is different today:
>
> - **Request numbers** are `MF-REQ-yymmdd-nnnn` for every service
>   (`lib/data/request_number.dart`). `HR-` / `TR-` / `FR-` appear only on
>   requests filed before the change; the tracker still finds them.
> - **There is no ten-minute robot.** The fan-out in `server/triggers.js`
>   writes the row into each matched vendor's sheet through the Sheet
>   Gateway within seconds of the request, and the pull in
>   `server/crons.js` reads quotes back on the interval set in
>   Procurement Desk → Settings → Vendor pipeline (default 5 minutes).
>   Do not install the "MavensFly Vendor Distribution" Apps Script
>   (`VENDOR_SHEET_AUTOMATION.md`, also superseded), and do not ask a
>   vendor to share a sheet: the desk creates the sheet (**Create sheet**
>   on the vendor record) and shares it with the vendor's e-mail.
> - **The vendor sheet** is one sheet per vendor, one tab per service.
>   The vendor fills `Available · Adult rate · Child rate · Infant rate ·
>   Currency · Rate basis · Valid until · Inclusions · Exclusions · Notes
>   · Attachment link` and ticks `Submitted`; `Total quoted` is locked
>   and computed. A `Booking ref · Booking document · Booking notes ·
>   Booking submitted` block follows (`functions/sheet-model.js`). There
>   is no `Rate`, `Room Type` or `Validity` column, and no customer notes.
> - **There is no "AI RECOMMENDED" badge.** The comparison marks **BEST
>   VALUE** and, only when it differs, **CHEAPEST**, each with its reason
>   in words (`lib/features/procurement/quote_comparison.dart`).
> - **Statuses** are `RequestStatus` in `lib/data/models/procurement.dart`:
>   New → Sent to vendors → Waiting for vendor response → Some vendors
>   have replied → Quotations received → Under review → Rate selected →
>   Awaiting your confirmation → Payment pending → Confirmed →
>   Completed, plus Cancelled. "Hotel Selected", "Availability
>   Confirmed", "Payment Received", "Booking Confirmed" and "Voucher
>   Issued" no longer exist; old records carrying them are translated on
>   read.
> - **Approving a quote publishes the selling price** — cost plus the
>   margin from Procurement Desk → Settings → Margins — to the customer's
>   tracker, never the supplier's rate. **Set final rate** overrides it.
> - **The KPI band** reads Today · Awaiting vendors · Quotes in ·
>   Available · Not available · Under review · Awaiting customer ·
>   Confirmed · Cancelled · Vendors.
> - **Troubleshooting** starts at Procurement Desk → Diagnostics and the
>   DELIVERY tab, not at an Apps Script Executions page.

---

## Historical text — do not follow

*For the owner and department staff. Simple language, no jargon.*

---

## 1. The Big Picture

You have ONE procurement engine that runs THREE desks:

| Desk | Customer page | Request number | Vendors are… |
|---|---|---|---|
| **Hotels** | mavensflytravel.com/hotels | HR-xxxxxx-xxxx | Hotel suppliers in Makkah, Madinah, anywhere |
| **Transport** | mavensflytravel.com/transport | TR-xxxxxx-xxxx | Fleet companies (cars, vans, buses) |
| **Air Tickets** | mavensflytravel.com/flights | FR-xxxxxx-xxxx | Ticket consolidators / airline agents |

The idea: **a customer asks once, ALL your vendors compete, you pick the
best offer, the customer books.** Nobody copies anything by hand.

---

## 2. Who does what

*Historical — the "robot" no longer exists; see the banner at the top.*

- **Customer** — fills the request form on the website. Gets a Request
  ID instantly, a PDF receipt, a WhatsApp brief, an email, and a
  tracking page.
- **The robot (your "MavensFly Vendor Distribution" Apps Script)** —
  every 10 minutes it: (a) copies each new request into every matching
  vendor's Google Sheet, and (b) emails customers their confirmation.
- **Vendor** — opens THEIR OWN Google Sheet, sees the new request rows,
  types their offer into the empty columns. They never see other
  vendors' prices.
- **Your staff (Procurement Desk in the admin portal)** — presses
  "Sync all vendor sheets", compares all offers side by side, approves
  the best one, sets the final rate, moves the status forward.
- **Accounting (automatic)** — when staff approves a vendor offer, the
  vendor bill posts itself into the finance ledgers. When an invoice is
  issued/paid, revenue and cash post themselves too.

---

## 3. The full journey of one request (example: hotel)

*Historical — numbers, columns, badge and statuses are wrong for the
current desk; see the banner at the top.*

1. **Customer submits** on /hotels: country → city → hotel (optional),
   dates, rooms, guests, star class, meal plan, name, WhatsApp, email.
2. **Instantly**: Request ID `HR-260718-4821` appears with buttons:
   Copy ID · Share on WhatsApp · Download PDF receipt · Continue.
   Status = **Request Received**.
3. **Within 10 minutes** the robot writes one row into every hotel
   vendor's sheet, and emails the customer a confirmation.
4. **Vendors answer in their sheet** — they fill only:
   `Available | Rate | Currency | Room Type | Meal Plan | Notes | Validity`
5. **Staff syncs**: Admin → Procurement Desk → "Sync all vendor
   sheets". All quotations appear under the request, sorted cheapest
   first, with an **AI RECOMMENDED** badge (price + vendor track record
   + speed). Status moves to **Quotations Received**.
6. **Staff approves** the best quote (one click):
   - the other quotes are auto-rejected,
   - the vendor's win-rate statistics update,
   - the **vendor bill posts into accounting** automatically,
   - the customer's tracker now shows a **TENTATIVE RATE**.
   Status = **Hotel Selected**.
7. **Staff sets the final rate** ("Set final rate" button) once the
   vendor confirms holding the room. The customer's tracker now shows
   the **FINAL CONFIRMED RATE with a Book Now button**.
   Status = **Availability Confirmed**.
8. **Customer clicks Book Now** → WhatsApp opens with their Request ID
   and acceptance message → your team takes payment.
9. **Staff advances the status** step by step (chips in the request
   dialog): Awaiting Customer → Payment Pending → Payment Received →
   Booking Confirmed → Voucher Issued → Completed.
   The customer's tracking page updates at every step by itself.

Transport (TR-) and Air Tickets (FR-) work EXACTLY the same — only the
form fields differ (route, date, travelers, vehicle/cabin).

---

## 4. Onboarding a new vendor (5 minutes each)

*Historical — do not follow. Do not ask a vendor to create or share a
sheet: press **Create sheet** on the vendor record and the Gateway
builds and shares it. See the banner at the top.*

1. Ask the vendor to create a Google Sheet (or create one for them).
2. The sheet must be **shared with YOUR Google account as Editor**
   (the account that runs the Apps Script / owns Firebase).
3. Admin portal → **Procurement Desk → VENDORS → Add vendor**:
   - Which desk: Hotels / Transport / Air Tickets
   - Name, contact, WhatsApp
   - Paste the Google Sheet URL (the sheet ID is read automatically)
4. Done. Within 10 minutes the robot starts writing requests into
   their sheet. Tell the vendor: *"Answer in the empty columns of each
   row; leave the row alone if you have no offer."*

**Vendor sheet columns (the robot writes the first 9, the vendor fills
the last 6):**

```
Request No | Service | Details | Check-in | Check-out | Rooms | Guests |
Meal Plan | Customer Notes | Available | Rate | Currency | Room Type |
Vendor Notes | Validity
```

---

## 5. Daily staff routine (morning + afternoon)

1. Open **Procurement Desk** → look at the KPI band: Today / Waiting on
   vendors / Quotes in / Confirmed.
2. Click **Sync all vendor sheets** (or wait — vendors' answers arrive
   whenever you sync).
3. Open each request in "Quoted" filter → compare → **Approve** best.
4. Call/WhatsApp the winning vendor to hold the booking → **Set final
   rate**.
5. When the customer pays → advance the status chips.
6. Check the **VENDORS tab** weekly: acceptance %, last sync, errors —
   drop vendors who never answer.

---

## 6. Where the money side happens (automatic)

- **Approve a quote** → posts: Cost of Sales – Hotels/Transport/Air
  Tickets (debit) vs Payable – VendorName (credit).
- **Issue an invoice** (Invoices & Receipts) → posts: Accounts
  Receivable vs Sales – service category.
- **Mark invoice paid** → posts: Cash in Hand / Bank Account vs
  Accounts Receivable.
- Result: the **P&L shows profit per service line by itself**, the
  parties ledger shows what each vendor is owed, and **Bank
  Reconciliation** (Accounting menu) lets you tick entries against the
  bank statement. Manual corrections: **Posting Center › Journal
  voucher** (multi-line, must balance).

---

## 7. Customer-side surfaces (what your buyers see)

- **Request forms**: /hotels, /transport, /flights
- **Tracking**: same pages — enter the Request ID (HR/TR/FR-…) or the
  WhatsApp number used. Shows the status timeline, tentative rate, and
  the confirmed-rate Book Now card.
- **Confirmations**: instant on-screen success + PDF receipt + WhatsApp
  brief + email (if provided).

---

## 8. Adding ANOTHER desk later (e.g. Visas, Cruises, Insurance)

The engine is service-agnostic. A new desk needs three small additions
(a coding task — ask Claude in a session, ~30 minutes):

1. A form on the relevant page (`ServiceRequestSection` with a new
   service key, e.g. `visa`) — new request prefix (e.g. `VR-`).
2. The new desk chip in the Procurement Desk filter list.
3. The Apps Script needs NOTHING changed — it matches vendors to
   requests by the service key automatically.

Then just add vendors for that desk with their sheets, as in section 4.

---

## 9. Troubleshooting

*Historical — there is no Apps Script Executions page to check; use
Procurement Desk → Diagnostics and the DELIVERY tab.*

| Symptom | Fix |
|---|---|
| Requests not appearing in vendor sheets | Apps Script → Executions page: look for red runs. Usually the sheet isn't shared as Editor with your account, or the vendor has no Sheet URL saved. |
| "Sync all" shows an error for one vendor | The vendor's sheet must have a "Request No" column header (don't let them delete the header row). |
| Customer says tracking shows nothing | They must use the exact reference (`MF-REQ-260810-4821`), or the same WhatsApp number they typed in the form. Older requests still carry HR/TR/FR numbers and those keep working. |
| A request sits at "Some vendors have replied" | That is correct and deliberate: at least one supplier you asked has still not answered. It moves to "Quotations received" when the last one does — or you can simply select a rate from the quotes you already have and move on. |
| Emails not sending | Executions page → red run on emailNewRequestConfirmations → usually Gmail daily limit (500/day) or the request had no email. |
| Vendor answered but no quote appears | Their Rate cell must contain digits; "call me" in the rate cell is ignored by design. |

---

## 9a. Proving it works, once

Before you trust any of the above with a real customer, walk through
[`PROCUREMENT_ACCEPTANCE.md`](PROCUREMENT_ACCEPTANCE.md). It is one test
request taken through every stage, with what you should see at each — and
what it means when you do not.

---

## 10. One-line summary for your team

> Customer asks once → robot tells every vendor → vendors answer in
> their own sheet → you compare and approve in one screen → customer
> sees the confirmed rate and books → the books keep themselves.
