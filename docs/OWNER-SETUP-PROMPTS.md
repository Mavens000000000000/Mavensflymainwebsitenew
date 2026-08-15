# Owner-side tasks — the things code cannot do

Everything in the codebase is shipped, merged and deployed. What is left
needs a human with the company's Google, admin or Firebase login.

Verified live on 16 Aug 2026:

| | |
|---|---|
| API | `ok:true`, email `smtp` (proven), AI configured |
| Deployed bundle | contains every merged admin change (checked in `main.dart.js_1.part.js`) |
| Tests | 1,069 node assertions + 214 Flutter tests, 0 failures |
| Build gates | eight, all passing |
| Firestore reads | 1,104/day projected against a 10,000 target |
| Public routes | 7/7 return 200 |
| Sheet Gateway | repo is at **version 11**, deployed copy is older |
| Vendor templates | `needBooking` and `paymentReceived` still 0 registered |

---

## First, a correction to the last report

The "Create missing templates" button was reported missing from the
Vendor WA Templates screen. It was in the deployed bundle the whole
time — buried in the per-row **Preview** dialog, reached by clicking the
eyeball on an existing template. That is nobody's first guess for
"create the templates I do not have", and the report was right about the
thing that matters: it could not be found.

It is now at the top of the page, next to a new **Validate all**.

Two other items in that report were already live and are confirmed so:
the "Anyone with the link" wording is gone from every deployed file, and
the fare-note override shipped. If the page still looks old, it is a tab
loaded before the deploy — every asset serves `no-cache,
must-revalidate`, so one hard refresh is enough.

---

## Two prompts, not one

They are independent. **Prompt A is five minutes and has the 18 August
deadline**; it needs nothing from Prompt B. Run it first if time is
short.

---

## PROMPT A — WhatsApp templates

Paste verbatim into a Cowork session.

```
You are finishing the WhatsApp setup for MavensFly Travel & Tours.
Booking opens 18 August, so this matters before then.

Background, so you can judge whether a step really worked: two vendor
events (needBooking, paymentReceived) have no approved WhatsApp
template. Those messages currently go out free-form, which WhatsApp
delivers only to a supplier who messaged us in the last 24 hours and
silently drops for everyone else. There is no error when that happens —
the message just never arrives.

Do NOT build these by hand in the Twilio console. The server already
holds the Twilio credentials and creates them over the API.

1. Open https://mavensflytravel.com/#/admin and sign in.
   If anything looks unfamiliar, hard-refresh once (Ctrl+Shift+R) — a
   tab left open from before today serves an old bundle.

2. Go to MANAGE -> "Vendor WA Templates".

3. At the TOP of the page, in the toolbar next to "Register template",
   press "Create missing templates".
   Tell me the exact message it showed you.
   It should report creating 2. It creates ONLY needBooking and
   paymentReceived — the other uncovered events are deliberate and are
   not a failure.

4. Press "Validate all" (same toolbar).
   Tell me the state of EVERY row. Each row shows one of:
     META-APPROVED           - good, this will deliver
     AWAITING META APPROVAL  - Meta has not decided yet
     REJECTED BY META        - Meta refused it
     SID NOT FOUND           - the SID is not on our Twilio account
     CHECK FAILED            - we could not reach Twilio
     NOT VALIDATED           - never checked

5. If any row says AWAITING META APPROVAL, that is normal for a few
   minutes and occasionally a day. Wait 5 minutes and press "Validate
   all" again. The system also re-checks itself every morning at 09:17
   PKT, so this cannot silently rot.

6. If any row says REJECTED BY META, the row displays a line starting
   "Meta says:" underneath it. Copy that sentence to me VERBATIM. It is
   the only actionable information in a rejection, and I need the exact
   wording.
   Important: a rejected template now BLOCKS its messages from sending
   rather than quietly falling back to free-form. So a rejection is not
   cosmetic — that event stops sending until it is fixed.

7. Press the paper-plane "Test" icon on each of the two new rows. Both
   should arrive on the CEO WhatsApp (+92 325 7359610).
   Tell me whether both arrived.

If step 3 fails, report Twilio's exact error verbatim. Do NOT work
around it by creating templates manually in the console — I want to see
the error.
```

---

## PROMPT B — the fixes (Gateway re-publish + verification)

Paste verbatim into a Cowork session **with this repository attached** —
Task 1 requires reading a file from it.

```
You are applying a pending update to MavensFly Travel & Tours'
procurement system. Do these IN ORDER. After each verification step,
tell me the value you ACTUALLY SAW — never assume a step worked because
you clicked the button.

Background: the vendor sheet used to ask for a single "Rate" while every
request carries Adults, Children and Infants separately. Airlines price
all three differently, so a supplier quoting a family had one cell and
three prices. That is fixed in code and completely inert until the
Google Apps Script below is re-published.

────────────────────────────────────────────────────────────────────
TASK 1 — Re-publish the Sheet Gateway.  BLOCKING. Nothing else works
         until this is done.
────────────────────────────────────────────────────────────────────
One Apps Script Web App owns every vendor Google Sheet. Its source is in
this repo at tool/sheets/mavensfly-gateway.gs.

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
   silently working the old way. If you end up looking at a new URL you
   took the wrong path — go back and edit the EXISTING deployment.
5. VERIFY: https://mavensflytravel.com/#/admin -> Procurement Desk ->
   Diagnostics. The "Sheet Gateway" row must say VERSION 11.
   If it says 10 or lower, step 4 did not take — repeat it.
   Tell me the number you actually saw.

────────────────────────────────────────────────────────────────────
TASK 2 — Migrate every vendor sheet, then prove the layout.
────────────────────────────────────────────────────────────────────
1. Procurement Desk -> Vendors. Open each vendor one at a time.
2. Press "Sync tabs". This IS the migration: it renames the old "Rate"
   column to "Adult rate", adds the new columns, and repairs any column
   that had drifted out of place.
3. Press "Verify layout" (the button next to Sync tabs).
   It must say: "Layout matches the registry on all N tabs — every
   column present, in order, and reachable."
   If it lists any tab as missing / unreachable / out of order, press
   "Sync tabs" once more and re-check.
   Tell me exactly what it said for each vendor.

   Why this button exists: a column added to the far right of the sheet
   lands BEHIND the hidden system columns, where the vendor can neither
   see nor fill it. It looks perfectly fine from our side. "Every header
   is present" was true the whole time one column was invisible, so this
   checks POSITION, not just presence.

────────────────────────────────────────────────────────────────────
TASK 3 — Check the new rate columns on a real sheet.
────────────────────────────────────────────────────────────────────
1. Open one ticketing vendor's Google Sheet, "Air Tickets" tab.
2. VERIFY and tell me what you see for each:
     - between "Available" and "Currency" there are THREE yellow
       columns: Adult rate, Child rate, Infant rate
     - there is a GREY "Total quoted" column you CANNOT type into
     - on a row whose request has no infants, the Infant rate cell is
       grey and REFUSES input with an explanation
3. On a test row: type an adult fare and leave the child fare blank.
   "Total quoted" must stay EMPTY. Then fill the child fare — it must
   compute. Tell me whether it behaved that way.
   (Blank is deliberate. A half-filled quote that showed a total would
   look like the cheapest bid on our desk and understate the booking.)
4. Open the "Hotels" tab. "Total quoted" must stay blank there even with
   rates filled — hotels are priced per room per night, so a per-head
   total would be wrong. Confirm it does.
5. Open the "START HERE" tab. Confirm it now tells suppliers to quote
   each passenger type separately.

────────────────────────────────────────────────────────────────────
TASK 4 — Prove a live request lands correctly.
────────────────────────────────────────────────────────────────────
1. Open https://mavensflytravel.com/promo/saudi-promo-tickets in a
   normal browser window.
2. Choose Multi-City and enter TWO legs with DIFFERENT dates:
      leg 1: Lahore -> Jeddah, 25 Aug 2026
      leg 2: Madinah -> Lahore, 2 Sep 2026
   Travellers: 2 adults, 1 child, 1 infant. Cabin: Economy.
   Use your own name and WhatsApp number. Submit.
3. Note the request number (MF-REQ-...).
4. Find that number in the vendor's sheet, Air Tickets tab. VERIFY and
   tell me what EACH of these says:
     - "Route (From -> To)" has TWO numbered lines, each with its own
       date
     - "Depart date" = 2026-08-25
     - "Return date" = 2026-09-02
     - "Infants" = 1, "Children" = 1, "Cabin" = Economy
     - "Service" = Air ticket        <- NOT "saudi-promo-tickets"
     - "Campaign" = the campaign name, in its own separate column
     - Adult rate, Child rate AND Infant rate are all OPEN (this request
       has all three types), and Total quoted is empty until filled
5. Confirm the row contains NO customer name, phone or email. Vendor
   sheets must never carry customer identity.

────────────────────────────────────────────────────────────────────
TASK 5 — Firebase budget alert. Two minutes.
────────────────────────────────────────────────────────────────────
1. Firebase Console -> the mavensfly project -> Usage and billing ->
   Budgets & alerts -> Create budget.
2. Set a monthly budget with email alerts at 50%, 90% and 100%.
3. Tell me the amount you set.
   (Context: reads are running at ~1,100/day against a 10,000/day
   target, so this is insurance against a runaway loop, not a problem.)

────────────────────────────────────────────────────────────────────
RULES FOR ALL TASKS
────────────────────────────────────────────────────────────────────
- Do not change any campaign field, script function, vendor record or
  sheet content beyond what is described above.
- Vendor sheets are PRIVATE and shared per-email with each vendor.
  NEVER set a sheet's sharing to "Anyone with the link" — a sheet of
  supplier rates was published to the open internet that way once.
- If a step is blocked (wrong account, missing permission, a dialog you
  do not recognise), STOP and tell me exactly what you saw. Do not
  improvise around it.
- Report actual observed values, not "done".
```

---

## What each is worth

**Prompt A** is five minutes with a deadline. Free-form vendor messages
are not broken, they are unreliable: they reach a supplier who messaged
us in the last 24 hours and nobody else. On launch day that is the
difference between a supplier holding a reservation and a supplier who
never heard from us.

**Prompt B, Task 1 is blocking.** The per-passenger rate columns, the
computed total, the column-position repair and the booking block are all
in the Gateway source and all inert until it is re-published. Until then
a supplier quoting a family of four still sees one rate cell.

Tasks 2–4 are the acceptance checks for Task 1, and Task 4 verifies
three separate fixes on one submission. Task 5 is insurance.

---

## Known gap I cannot close from here

Both live vendors are ticketing-only, so the Hotels "Special requests"
and Tours "Package or custom" columns have never been exercised against
a real sheet. They pass every test and the column model agrees end to
end, but that is not the same as having watched one land. A staging
vendor supplying every service would close it.

I also cannot read the LIVE Gateway version from outside — it needs the
shared token or the admin Diagnostics panel. The repo is at 11; what
Google is currently serving is what Task 1 step 5 exists to tell us.
