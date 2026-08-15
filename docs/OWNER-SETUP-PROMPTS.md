# Owner-side tasks — the things code cannot do

Everything in the codebase is shipped, merged and deployed. What is left
needs a human with the company's Google, admin or Firebase login.

Verified live on 15 Aug 2026, 17:00 PKT:

| | |
|---|---|
| API | `ok:true`, email `smtp` (proven), AI configured |
| Integrations | Gateway, Twilio, SMTP, AI — all ready, none incomplete |
| Firestore reads | ~1,830/day against a 10,000 target |
| Tests | 1,323 assertions, 0 failures |
| WhatsApp templates | 2 registered · **`needBooking` and `paymentReceived` uncovered** |
| Sheet Gateway | repo is at **version 10**, deployed copy is older |

Two of the four below actually matter. Ordered by consequence.

---

## Paste this into Cowork

Cowork can drive a browser and sign in, so it can do all four. Paste
verbatim into a session with this repository attached.

```
You are finishing the setup of MavensFly Travel & Tours' procurement
system. Four tasks in a browser. Do them IN ORDER, and after each
verification step tell me the value you actually saw — never assume a
step worked because you clicked the button.

────────────────────────────────────────────────────────────────────
TASK 1 — Re-publish the Google Apps Script Sheet Gateway.  BLOCKING.
────────────────────────────────────────────────────────────────────
One Apps Script Web App owns every vendor Google Sheet. Its source is
in this repo at tool/sheets/mavensfly-gateway.gs. The deployed copy is
older than the source and is missing:
  - a booking-columns block (Booking ref, Booking document, Booking
    notes, Booking submitted) plus three actions,
  - three newly added service columns.

Steps:
1. Open https://script.google.com signed in as
   mavensflytravelandtours@gmail.com.
2. Open the project "MavensFLY Sheet Gateway".
3. Read tool/sheets/mavensfly-gateway.gs from this repository and
   replace the ENTIRE contents of the script file with it. Save.
4. CRITICAL — deploy via:
      Deploy -> Manage deployments -> pencil-edit the ACTIVE
      deployment -> Version: New version -> Deploy
   Do NOT use "Deploy -> New deployment". That mints a brand new /exec
   URL, leaves the old URL serving the old code, and everything keeps
   silently working the old way. If you end up looking at a new URL,
   you took the wrong path — go back and edit the existing deployment.
5. VERIFY: https://mavensflytravel.com/#/admin -> Procurement Desk ->
   Diagnostics. The "Sheet Gateway" row must report VERSION 10.
   If it says 9 or 8, step 4 did not take — repeat it. Tell me the
   number you actually saw.
6. Then Procurement Desk -> Vendors -> press "Sync tabs" on EVERY
   vendor in the list, one at a time.
7. VERIFY: open one vendor's Google Sheet, Air Tickets tab. Between
   the yellow "Submitted" column and the hidden system columns there
   must be four PALE BLUE columns: Booking ref, Booking document,
   Booking notes, Booking submitted. On the Hotels tab there must now
   be a "Special requests" column; on Tours a "Package or custom"
   column; on Group Tickets a "Fare type" column. Tell me which of
   these you could see.

────────────────────────────────────────────────────────────────────
TASK 2 — Create the two missing WhatsApp templates.  ONE BUTTON.
────────────────────────────────────────────────────────────────────
Two vendor events (needBooking, paymentReceived) have no approved
WhatsApp template, so those messages currently go out free-form —
delivered only to suppliers who messaged us in the last 24 hours and
silently dropped for everyone else. Booking opens 18 August, so this
matters before then.

Do NOT build these by hand in the Twilio console. The server already
holds the Twilio credentials and creates them over the API.

1. https://mavensflytravel.com/#/admin -> Vendor WA Templates.
2. Press "Create missing templates" (top of the dialog).
3. It should report creating 2 templates. Tell me exactly what the
   message said.
4. Wait about five minutes, then press "Validate" on each of the two
   new rows. Each must report valid / Meta-approved. If one says
   "SID exists but WhatsApp approval is pending", wait longer and
   validate again — approval is Meta's and occasionally takes a day.
5. Press "Test" on each. Both should arrive on the CEO WhatsApp
   (+92 325 7359610). Tell me whether both arrived.

If step 2 fails, report Twilio's exact error message verbatim. Do not
work around it by creating templates manually — I want to see the
error.

────────────────────────────────────────────────────────────────────
TASK 3 — Prove a multi-city request reaches a vendor intact.
────────────────────────────────────────────────────────────────────
A multi-city itinerary used to lose every leg date after the first, so
suppliers received a request they could not quote (live example
MF-REQ-20260815-9145). That is fixed; this confirms the fix on real
data. Do this AFTER Task 1.

1. Open https://mavensflytravel.com/promo/saudi-promo-tickets in a
   normal browser window.
2. In the booking form choose Multi-City and enter TWO legs with
   DIFFERENT dates, e.g.
      leg 1: Lahore -> Jeddah, 25 Aug 2026
      leg 2: Madinah -> Lahore, 2 Sep 2026
   Travellers: 2 adults, 1 child, 1 infant. Cabin: Economy.
   Use your own name and WhatsApp number. Submit.
3. Note the request number it shows you (MF-REQ-...).
4. Open the Air Ticketing vendor's Google Sheet, Air Tickets tab, and
   find that request number. VERIFY, and tell me what each one says:
      - "Route (From → To)" contains TWO numbered lines, each with its
        own date:   1) Lahore → Jeddah — 2026-08-25
                    2) Madinah → Lahore — 2026-09-02
      - "Depart date"  = 2026-08-25
      - "Return date"  = 2026-09-02   (this used to be EMPTY)
      - "Infants"      = 1            (this used to be EMPTY)
      - "Children"     = 1
      - "Cabin"        = Economy
5. Also confirm the row contains NO customer name, phone or email —
   vendor sheets must never carry customer identity.

────────────────────────────────────────────────────────────────────
TASK 4 — Firebase budget alert.  Two minutes.
────────────────────────────────────────────────────────────────────
1. Firebase Console -> the mavensfly project -> Usage and billing ->
   Budgets & alerts -> Create budget.
2. Set a monthly budget (PKR or USD, your call — something you would
   actually notice) with email alerts at 50%, 90% and 100%.
3. Tell me the amount you set.

Current usage for context: Firestore reads are running at roughly
1,830/day against a 10,000/day target, so this is insurance against a
runaway loop, not a live problem.

────────────────────────────────────────────────────────────────────
RULES FOR ALL FOUR TASKS
────────────────────────────────────────────────────────────────────
- Do not change any campaign field, script function, vendor record or
  sheet content beyond what is described above.
- Vendor sheets are PRIVATE and shared per-email with each vendor.
  Never set a sheet's sharing to "Anyone with the link" — a sheet of
  supplier rates was published to the open internet that way once.
- If a step is blocked (wrong account, missing permission, a dialog you
  do not recognise), STOP and tell me exactly what you saw. Do not
  improvise around it.
- Report the actual observed values, not "done".
```

---

## What each task is worth

**Task 1 is the only blocking one.** Three merged features — booking
documents, payment→issue, and issued-ticket pull — are complete, tested
and **inert on live vendor sheets** until the Gateway is re-published.
The three new service columns are additive; nothing breaks without them,
the data simply has nowhere to land.

**Task 2** is a five-minute job with a deadline. Free-form vendor
messages are not broken, they are unreliable: they reach a supplier who
messaged us in the last 24 hours and nobody else. On launch day that is
the difference between a supplier holding a reservation and a supplier
who never heard from us.

**Task 3** is verification, not repair. Worth doing because it is the
one path I could not test against a real sheet.

**Task 4** is insurance. Two minutes, and the only thing between a
runaway loop and a surprise invoice.

---

## Why these four and nothing else

Everything else is done and verified: 1,323 assertions across 23 test
suites, eight build gates, and a live production check of the API,
network reachability, Firestore read volume and every integration's
wiring. The four above are the ones that need a login I do not have.
