# Owner-side setup — the four things code cannot do

Everything in the Procurement Desk 2.0 work is shipped and live. These
four steps need a human with the company's Google, Twilio and Firebase
logins. Nothing else is outstanding.

Ordered by consequence. **Step 1 is blocking**: §6, §9 and §10 (booking
documents, payment→issue, issued ticket) cannot work on live vendor
sheets until the Gateway is re-published.

---

## Paste-ready prompt for Cowork

Cowork can drive a browser and sign in to Google, so it can do steps 1
and 2 for you. Paste this verbatim into a Cowork session that has this
repository attached:

```
You are helping me finish the setup of MavensFly Travel & Tours'
procurement system. Two tasks, both in a browser. Do them in order and
report what you saw at each verification point — do not assume a step
worked because you clicked the button.

TASK 1 — Re-publish the Google Apps Script Sheet Gateway. BLOCKING.

Context: one Apps Script Web App owns every vendor Google Sheet. Its
source lives in this repo at tool/sheets/mavensfly-gateway.gs. The
deployed copy is an older version and is missing a booking-columns
block plus three actions (readBookings, markBookingPulled, and a
clearBooking flag on setRequestStatus).

Steps:
1. Open https://script.google.com signed in as
   mavensflytravelandtours@gmail.com.
2. Open the project named "MavensFLY Sheet Gateway".
3. Read tool/sheets/mavensfly-gateway.gs from this repository and
   replace the ENTIRE contents of the script file with it. Save.
4. CRITICAL: deploy via Deploy -> Manage deployments -> pencil-edit the
   ACTIVE deployment -> Version: New version -> Deploy.
   Do NOT use "Deploy -> New deployment". That mints a brand new /exec
   URL, leaves the old URL serving the old code, and everything keeps
   silently working the old way. If you find yourself looking at a new
   URL, you took the wrong path — go back.
5. VERIFY: open https://mavensflytravel.com/#/admin -> Procurement Desk
   -> Diagnostics. The "Sheet Gateway" row must report version 9.
   If it reports 8, step 4 did not take. Repeat step 4. Tell me the
   number you actually saw.
6. Then Procurement Desk -> Vendors -> press "Sync tabs" on every
   vendor in the list.
7. VERIFY: open any one vendor's Google Sheet. Between the yellow
   "Submitted" column and the hidden system columns there must now be
   four PALE BLUE columns: Booking ref, Booking document, Booking
   notes, Booking submitted. The START HERE tab must also carry points
   8 through 11 explaining what a vendor does after their quotation is
   selected. Tell me whether you saw all four columns.

TASK 2 — Correct the Saudi promo fare.

The live campaign document holds stale numbers. The public page reads
the two structured fields, so this is a single edit.

1. https://mavensflytravel.com/#/admin -> Marketing -> open the
   campaign "Saudi Airlines Promo 2026".
2. Set "Promotional fare FROM" = 115000 and "TO" = 140000, currency
   PKR. Save.
3. VERIFY: open
   https://mavensflytravel.com/promo/saudi-promo-tickets in a fresh
   tab (hard-reload). BOTH the large fare showcase near the top AND
   the "Indicative fares" card lower down must read 115,000-140,000.
   They are driven by the same two fields now, so if they disagree the
   save did not land — tell me what each one says.

Rules for both tasks:
- Do not change any other campaign field, script function, or vendor
  sheet content.
- Vendor sheets are private and shared per-email. Never change a
  sheet's sharing to "Anyone with the link".
- If a step is blocked (wrong account, missing permission, a dialog
  you do not recognise), stop and tell me exactly what you saw rather
  than improvising around it.
```

---

## 1. Re-publish the Sheet Gateway  ⛔ BLOCKING

The Apps Script that owns every vendor sheet gained a booking block and
three new actions. The deployed copy is still the old one.

**The trap:** "Deploy → New deployment" mints a NEW `/exec` URL and the
old one keeps serving the old code. You want **Manage deployments →
edit the existing one → New version**, which keeps the URL.

1. Sign in to <https://script.google.com> as
   **mavensflytravelandtours@gmail.com**.
2. Open the existing **MavensFLY Sheet Gateway** project.
3. Replace the whole file with `tool/sheets/mavensfly-gateway.gs` from
   this repository (select all, paste, save).
4. **Deploy → Manage deployments** → pencil-edit the ACTIVE deployment →
   Version: **New version** → **Deploy**.
5. Verify: Admin → Procurement Desk → **Diagnostics** → *Sheet Gateway*
   must read **version 9**. If it still says 8, the deployment step did
   not take — repeat step 4. The version number exists for exactly this.

Then push the new columns into the sheets that already exist:

6. Admin → Procurement Desk → **Vendors** → for each vendor, **Sync
   tabs**.
7. Verify: open one vendor sheet. Between the yellow `Submitted` column
   and the hidden system columns there must now be four PALE BLUE
   columns — `Booking ref`, `Booking document`, `Booking notes`,
   `Booking submitted` — and the START HERE tab must carry points 8–11
   about what to do after a quotation is selected.

---

## 2. Correct the Saudi promo fare

The live campaign document still holds the old numbers. The page reads
from the structured fields now, so this is one edit, not three.

1. Admin → **Marketing** → *Saudi Airlines Promo 2026*.
2. **Promotional fare FROM** = `115,000`, **TO** = `140,000`,
   currency `PKR`. Save.
3. Verify on <https://mavensflytravel.com/promo/saudi-promo-tickets>:
   both the big fare showcase and the "Indicative fares" card must read
   **115,000–140,000**. They are now driven by the same two fields, so
   they cannot disagree.

---

## 3. Two WhatsApp templates — NOW ONE BUTTON

**You no longer need the walkthrough below.** Admin → Vendor WA
Templates → **Create missing templates**. The server holds your Twilio
credentials and creates both templates over Twilio's Content API,
submits them for WhatsApp approval as Utility, and registers the SIDs —
in one click. Press **Validate** a few minutes later to confirm Meta
approved them.

It is idempotent by event: pressing it twice creates nothing, and it
never touches a template you registered by hand.

The walkthrough is kept below only for the case where you want to write
a template by hand, or Twilio refuses the API call and you need to see
what it was trying to do.

### (former manual walkthrough)

Freeform vendor messages work inside a 24-hour window and are silently
dropped outside it. The two new events need approved templates to be
reliable: `needBooking` and `paymentReceived`.

See the full walkthrough below.

---

## 4. Blaze budget alert

Firebase Console → **Usage and billing** → **Budgets & alerts** → set a
monthly budget with email alerts at 50 / 90 / 100 %. Two minutes, and
the only thing standing between a runaway loop and a surprise invoice.

Reads are currently running at roughly **1,300–4,000/day** against a
10,000 target — check `https://api.mavensflytravel.com/healthz/reads`,
or Admin → Diagnostics → *Firestore reads*.

---

# Twilio template walkthrough

## The variable contract — do not change it

Every vendor template in this system uses exactly three variables. The
backend always sends all three:

| | |
|---|---|
| `{{1}}` | Request number — `MF-REQ-20260814-0042` |
| `{{2}}` | Service name — `Air ticket` |
| `{{3}}` | The requirement lines, flattened — `Route: LHE → JED · Depart: 2026-09-15 · Adults: 2` |

Two Meta rules the template body must respect, or approval fails:

- a body may not **start or end** with a variable;
- two variables may not sit **next to each other**.

(`{{3}}` used to contain real newlines, which Meta rejects outright.
The backend now flattens it to ` · ` separators — nothing to do on your
side, but do not paste multi-line sample values.)

## Creating them

For each of the two templates below:

1. Twilio Console → **Messaging** → **Content Template Builder** →
   **Create new**.
2. Content type: **Text**. Language: **English**.
3. Paste the body.
4. Category: **Utility** — NOT Marketing. These are transactional
   messages to a supplier about work in progress; Marketing costs more
   and can be blocked by a recipient's preferences.
5. Sample values for approval:
   - `{{1}}` → `MF-REQ-20260814-0042`
   - `{{2}}` → `Air ticket`
   - `{{3}}` → `Route: LHE → JED · Depart: 2026-09-15 · Adults: 2`
6. Save → **Submit for WhatsApp approval**. Approval usually takes
   minutes; it can take a day.
7. When approved, copy the **Content SID** (`HX…`).

### Template A — `needBooking`

Friendly name: `mavensfly_vendor_need_booking`

```
Booking required — MavensFly

Ref: {{1}}
Service: {{2}}

Your quotation has been selected and the client wants the reservation held before payment.

Details: {{3}}

Please create the reservation and put the booking reference (PNR / voucher no.) in your Google Sheet row against this Request Number. Do not issue or charge anything yet — we will confirm payment separately.
```

### Template B — `paymentReceived`

Friendly name: `mavensfly_vendor_payment_received`

```
Payment received — please issue

Ref: {{1}}
Service: {{2}}

Payment has been received for this request. Please proceed with issuing the confirmed booking now.

Details: {{3}}

When issued, put the issued ticket or voucher in the same booking columns on your sheet and tick "Booking submitted" again. That is what closes this request.
```

## Registering them in the admin

1. Admin → **Vendor WA Templates** → **Add**.
2. Fill:
   - **Name** — anything readable, e.g. `Need booking`
   - **SID** — the `HX…` from Twilio
   - **Service** — leave BLANK so it covers every service. Set one only
     if you want a service-specific wording; an exact service match
     beats the blank one.
   - **Event** — `Booking required` for Template A,
     `Payment received` for Template B
   - **Enabled** — ON
3. Press **Validate**. It asks Twilio whether the SID exists on this
   account and whether Meta has approved it — the difference between
   "configured" and "will actually deliver". It must say **valid /
   approved**.
4. Press **Test**. It sends the template to the CEO WhatsApp number with
   sample values, so you can see exactly what a supplier will receive.

## Paste-ready prompt for building the templates

If you would rather have Cowork click through the Twilio console, paste
this in a session where you are already signed in to Twilio:

```
Create two WhatsApp message templates in Twilio for MavensFly Travel &
Tours, then give me the two Content SIDs.

Both are built in Twilio Console -> Messaging -> Content Template
Builder -> Create new. For each one:
  Content type: Text
  Language: English
  Category: Utility  (NOT Marketing — these are transactional messages
                      to a supplier about a job in progress; Marketing
                      costs more and can be suppressed by recipient
                      preferences)

The variable contract is fixed by our backend and must not change.
Every template uses exactly three variables, and the backend always
sends all three:
  {{1}} = request number, e.g. MF-REQ-20260814-0042
  {{2}} = service name, e.g. Air ticket
  {{3}} = requirement lines flattened onto one line, e.g.
          Route: LHE -> JED · Depart: 2026-09-15 · Adults: 2

Use exactly those three strings as the approval sample values. Do not
put newlines, tabs, or four-plus consecutive spaces in any sample
value — Meta rejects those parameters outright and the template will
fail at send time rather than at approval time.

Two Meta body rules to respect or approval fails: a body may not start
or end with a variable, and two variables may not sit next to each
other. The bodies below already satisfy both — paste them exactly,
including the blank lines.

TEMPLATE A
Friendly name: mavensfly_vendor_need_booking
Body:
---8<---
Booking required — MavensFly

Ref: {{1}}
Service: {{2}}

Your quotation has been selected and the client wants the reservation held before payment.

Details: {{3}}

Please create the reservation and put the booking reference (PNR / voucher no.) in your Google Sheet row against this Request Number. Do not issue or charge anything yet — we will confirm payment separately.
---8<---

TEMPLATE B
Friendly name: mavensfly_vendor_payment_received
Body:
---8<---
Payment received — please issue

Ref: {{1}}
Service: {{2}}

Payment has been received for this request. Please proceed with issuing the confirmed booking now.

Details: {{3}}

When issued, put the issued ticket or voucher in the same booking columns on your sheet and tick "Booking submitted" again. That is what closes this request.
---8<---

For each: Save -> Submit for WhatsApp approval. Then report back to me,
per template: the friendly name, the Content SID (HX...), and the
current approval status. If either is rejected, quote Meta's exact
rejection reason — do not reword the body and resubmit on your own.
```

Once you have the two SIDs, register them: Admin -> Vendor WA Templates
-> Add -> Name / SID / Service blank / Event (`Booking required` or
`Payment received`) / Enabled ON -> **Validate** -> **Test**.

## What happens if you skip this

Nothing breaks. With no template registered the system sends a free-form
message, which reaches any supplier who has messaged us in the last 24
hours and is dropped for everyone else. A registered-but-DISABLED
template is different: it blocks the send with a named error rather than
falling back, deliberately — an unapproved template must never go out.
