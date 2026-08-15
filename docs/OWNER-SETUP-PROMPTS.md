# Owner-side tasks — the things code cannot do

Everything in the codebase is shipped, merged and deployed. What is left
needs a human with the company's Google, admin or Firebase login.

Verified live on 16 Aug 2026, 23:28 UTC:

| | |
|---|---|
| API | `ok:true`, all four integrations ready, none incomplete |
| Firestore reads | **~860/day projected**, down from 3,960 — `fallback:due-scan` no longer appears in the top sources at all |
| WhatsApp templates | 4 registered, 4 enabled, all Meta-approved |
| Tests | 1,222 node assertions + 214 Flutter tests, 0 failures |
| Build gates | eight, all passing |
| Sheet Gateway | repo is at **version 13**, deployed copy is older |
| Drive | **4 orphaned vendor sheets**, still shared as Editor |

---

## One prompt

Everything in a single paste, ordered so each task unblocks the next.
Task 1 is blocking; Task 2 is the only irreversible step; Task 5 closes
the gap that has been open the whole time — six of the eight services
have never been exercised on real data.

```
You are finishing the setup and testing of MavensFly Travel & Tours'
procurement system. Work through this IN ORDER. After every VERIFY
step, tell me the value you ACTUALLY SAW — never assume a step worked
because you clicked the button. If a step is blocked, STOP and tell me
exactly what you saw; do not improvise around it.

This repository must be attached — TASK 1 reads a file from it.

════════════════════════════════════════════════════════════════════
TASK 1 — Re-publish the Sheet Gateway.  BLOCKING. Nothing else works
         until this is done.
════════════════════════════════════════════════════════════════════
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
   Diagnostics. The "Sheet Gateway" row must say VERSION 13.
   If it says 12 or lower, step 4 did not take. Repeat it.
   Tell me the number you actually saw.

════════════════════════════════════════════════════════════════════
TASK 2 — Delete four orphaned spreadsheets.  IRREVERSIBLE — read this
         whole task before starting.
════════════════════════════════════════════════════════════════════
A button that appeared to do nothing was pressed five times. Each press
created a spreadsheet AND emailed a share invite. Four are orphans: no
vendor record points at them, nobody monitors them, and they are still
shared as Editor on files meant to hold supplier rates.

In Google Drive, open MavensFLY Procurement > Vendors and DELETE these
four, by id:
   1CT3pwmFDlku5MNAgU3vRkYz1wkyU4O0WQZ3on_OjjdM
   1A3teomLW0XemRCuvWrsrSQEpyN_7jehI3LU6D-Bv1Vo
   1CmBiLlKmIResE3-6KUIT_N-xex-7txSRKWqmo9LZfqA
   1-Psvf4OpQYYrD6rBymkW3GmvbZuXx9rx1-dUSIULrRE

KEEP this one — it is the linked sheet:
   1aS_ktjhXGQ_0P55hs_U8vKxHuGc4uYcILgPaVYkq2aA

Before deleting each one, OPEN it and confirm it holds no typed
supplier data — the four orphans should be empty template copies. If
ANY of them has a value in a rate column, STOP and tell me. Do not
delete it.

VERIFY: Diagnostics -> "Vendor sheets in Drive". It must now report
every sheet linked to a vendor, with no orphans. Tell me what it says.

════════════════════════════════════════════════════════════════════
TASK 3 — Migrate the two live vendor sheets.
════════════════════════════════════════════════════════════════════
1. Procurement Desk -> Vendors. Open each vendor, one at a time.
2. Press "Sync tabs". This IS the migration — it renames the old "Rate"
   column to "Adult rate", adds the new columns, and repairs any column
   that drifted out of place.
   The result now appears INSIDE the dialog, not as a snackbar, and it
   reports per tab. Read it and tell me what it said for each vendor.
3. Press "Verify layout". It must say:
     "Layout matches the registry on all N tabs — every column present,
      in order, and reachable."
   If it lists anything as UNREACHABLE, missing or out of order, press
   "Sync tabs" once more and re-check. Tell me the exact wording.
4. Open one vendor's sheet, GROUP TICKETS tab specifically. Confirm and
   tell me which of these you can see:
     - "Fare type" sits BEFORE the hidden columns, NOT at the far right
       after "Booking pulled at"
     - a "Campaign" column sits directly after "Service"
     - Adult rate / Child rate / Infant rate exist, in that order
     - "Total quoted" exists and is greyed
5. On the AIR TICKETS tab, confirm:
     - "Adult rate" now displays 150,000 with a comma, not 150000
     - NO cell in any rate column or in "Total quoted" shows a dropdown
       arrow
6. On a test row, type an adult fare and leave the child fare blank.
   "Total quoted" must stay EMPTY. Then fill the child fare — it must
   compute. Tell me whether it behaved that way.
   (Blank is deliberate: a half-filled quote showing a total would look
   like the cheapest bid on our desk and understate the booking.)

════════════════════════════════════════════════════════════════════
TASK 4 — WhatsApp templates: coverage, approval, and all 8 services.
════════════════════════════════════════════════════════════════════
1. Admin -> MANAGE -> Vendor WA Templates.
   Hard-refresh once (Ctrl+Shift+R) — a tab opened before today serves
   an older bundle.
2. Read me the COVERAGE panel at the top, exactly as written. It names
   every event that has a gap.
3. Press "Validate all". Every row must read META-APPROVED.
   Tell me the state of each of the 4 rows.
     - AWAITING META APPROVAL is normal for minutes, occasionally a
       day. Wait 5 minutes and press again. It also re-checks itself
       every morning at 09:17 PKT.
     - REJECTED BY META shows a line beginning "Meta says:" under the
       row. Send me that sentence VERBATIM — it is the only actionable
       thing in a rejection. A rejected template now BLOCKS its
       messages rather than falling back to free-form, so a rejection
       stops that event sending entirely.
4. Find the "Test as service" dropdown. For EACH of the 8 services —
   Hotels, Transport, Air Tickets, Umrah, Hajj, Visas, Tours, Group
   Tickets — select it and press the paper-plane Test icon on the
   "New request" row. That is 8 messages to +92 325 7359610.
   VERIFY and tell me:
     - all 8 arrived
     - each is ONE line, no line breaks, not truncated
     - the HOTEL one names check-in, nights, rooms and meal plan, and
       contains NO flight words (no cabin, no baggage, no refundable)
     - the VISA one names visa type and entry type, and no flight words
   If any fails with a Twilio error, send me the error verbatim.

════════════════════════════════════════════════════════════════════
TASK 5 — The all-services staging vendor.  This is the real gap.
════════════════════════════════════════════════════════════════════
Both live vendors supply only air tickets and group tickets, so six of
the eight services have never been exercised on real data — no sheet
tab, no layout check, no quote round trip.

1. Procurement Desk -> Vendors -> Add vendor.
     Name:     ZZ STAGING — ALL SERVICES — DO NOT SEND
     Email:    an address YOU control (it will receive a share invite)
     WhatsApp: your own number, or blank
     Tick ALL EIGHT services.
     Set "Include in fan-out" to OFF for now.
   Save the vendor FIRST, then reopen it.

2. Press "Create sheet" ONCE. Wait for it.
   The result appears inside the dialog and must show a sheet ID and
   say it was saved on the vendor record. Tell me exactly what it said.
   DO NOT PRESS IT TWICE. If it looks like nothing happened, tell me
   what the dialog shows — pressing repeatedly is what created the five
   orphaned sheets in TASK 2.

3. Now press "Create sheet" a second time ON PURPOSE, once, to test the
   guard. It must say it ADOPTED the existing sheet and created nothing
   new. Tell me what it said, then confirm in Drive that there is still
   only ONE sheet with this vendor's name.

4. Press "Sync tabs", then "Verify layout". Open the sheet: it must
   have EIGHT service tabs plus START HERE.
   For EACH of the eight tabs, confirm and tell me:
     - a "Campaign" column directly after "Service"
     - Adult rate / Child rate / Infant rate, in that order
     - "Total quoted" exists and is greyed
     - NO vendor-facing column sits after "Booking pulled at"

5. On the HOTELS tab, fill an Adult rate on any row. "Total quoted"
   must stay BLANK — hotels are priced per room per night, so a
   per-head total would be wrong. Confirm it does.

6. Turn "Include in fan-out" ON for the staging vendor, then create a
   HOTEL request in the desk:
     City Makkah, 2 rooms, 4 adults, 1 child,
     check-in 20 Sep 2026, check-out 27 Sep 2026, meal plan BB.
   VERIFY: within 60 seconds the row appears on the staging sheet's
   HOTELS tab. Tell me whether it did, and what the Service and
   Campaign columns say.

7. On that row: Available = Yes, Adult rate = 48000, Currency = PKR,
   Rate basis = per room per night, tick Submitted.
   Within a few minutes the quote must appear on the desk under that
   request. Tell me the rate the desk shows.

8. Select the quote, approve it, follow through to NEED BOOKING, and
   confirm the Status column on the sheet changes.

9. Repeat steps 6–8 for a VISA request and a TRANSPORT request. I am
   looking for one thing: does each land on ITS OWN tab with ITS OWN
   fields, and does the desk show the quote back.

10. Set "Include in fan-out" back to OFF on the staging vendor so it
    never receives a real customer request. Confirm you did.

════════════════════════════════════════════════════════════════════
TASK 6 — Submit a real promo request end to end.
════════════════════════════════════════════════════════════════════
1. Open https://mavensflytravel.com/promo/saudi-promo-tickets in a
   normal browser window.
2. Choose Multi-City, two legs with DIFFERENT dates:
      leg 1: Lahore -> Jeddah, 25 Aug 2026
      leg 2: Madinah -> Lahore, 2 Sep 2026
   Travellers: 2 adults, 1 child, 1 infant. Cabin: Economy.
   Use your own name and WhatsApp number. Submit. Note the MF-REQ-...
3. Find that number on the Air Ticketing vendor's Air Tickets tab.
   VERIFY and tell me what EACH of these says:
     - "Route (From → To)" has TWO numbered lines, each with its date
     - "Depart date" = 2026-08-25
     - "Return date" = 2026-09-02
     - "Infants" = 1, "Children" = 1, "Cabin" = Economy
     - "Service"  = Air ticket      <- NOT "saudi-promo-tickets"
     - "Campaign" = the campaign name, in its own column
     - Adult / Child / Infant rate are all OPEN, Total quoted empty
4. Confirm the row contains NO customer name, phone or email.
5. If the row does NOT appear within 60 seconds, go to Procurement Desk
   and tell me what the request shows — it must now display a named
   error, not look normal.

════════════════════════════════════════════════════════════════════
TASK 7 — Firebase budget alert.  Two minutes.
════════════════════════════════════════════════════════════════════
1. Firebase Console -> the mavensfly project -> Usage and billing ->
   Budgets & alerts -> Create budget.
2. Monthly budget with email alerts at 50%, 90% and 100%.
3. Tell me the amount you set.
   (Context: reads are running at ~860/day against a 10,000/day
   target, so this is insurance against a runaway loop, not a problem.)

════════════════════════════════════════════════════════════════════
RULES FOR EVERY TASK
════════════════════════════════════════════════════════════════════
- NEVER press a gateway button twice because it "looks like nothing
  happened". Read the inline result in the dialog. If there is none,
  stop and tell me.
- Vendor sheets are PRIVATE and shared per-email with each vendor as
  Editor. NEVER set a sheet's sharing to "Anyone with the link" — a
  sheet of supplier rates was published to the open internet that way
  once.
- Do not change any campaign field, script function, vendor record or
  sheet content beyond what is described above.
- Report actual observed values, not "done".
```

---

## What each task is worth

**Task 1 is blocking.** The per-passenger rate columns, the column
repair, the create-sheet guard and the orphan listing are all in the
Gateway source and inert until it is re-published.

**Task 2 is the only irreversible step here**, which is why it asks you
to open each file first and stop if any holds data.

**Task 4 step 4** is the first time all eight services will have been
sent through the real message builder. That gap is exactly why a
flight-shaped preview survived to production.

**Task 5** is the one that has been open the whole time. Two ticketing
vendors is not evidence that eight services work. Everything in it is
reversible — the staging vendor never receives real traffic.
