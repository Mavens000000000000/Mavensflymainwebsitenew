# Owner-side tasks — the things code cannot do

Everything in the codebase is shipped, merged and deployed. What is left
needs a human with the company's Google, admin or Firebase login.

Verified live on 16 Aug 2026, 23:28 UTC:

| | |
|---|---|
| API | `ok:true`, all four integrations ready, none incomplete |
| Firestore reads | **720/day projected**, down from 3,960 — `fallback:due-scan` no longer appears in the top sources at all |
| WhatsApp templates | 4 registered, 4 enabled, all Meta-approved |
| Tests | 1,222 node assertions + 214 Flutter tests, 0 failures |
| Build gates | eight, all passing |
| Sheet Gateway | repo is at **version 13**, deployed copy is older |
| Drive | **4 orphaned vendor sheets**, still shared as Editor |

---

## Three prompts

**A** is five minutes and needs nothing else. **B** unlocks everything
else and must be done before C. **C** is the one that closes the real
gap: six of the eight services have never been exercised on real data.

---

## PROMPT A — configuration check (5 min, no dependencies)

```
You are verifying the MavensFly admin configuration. Report the value
you ACTUALLY SAW at each step — never assume a step worked because you
clicked the button.

1. Open https://mavensflytravel.com/#/admin and sign in.
   Hard-refresh once (Ctrl+Shift+R) — a tab opened before today serves
   an older bundle.

2. MANAGE -> Vendor WA Templates.
   a. The COVERAGE panel at the top lists every event that has a gap.
      Read it to me exactly as written.
   b. Press "Validate all". Every row must read META-APPROVED.
      Tell me the state of each of the 4 rows.
      If a row says REJECTED BY META, a line beginning "Meta says:"
      appears under it — send me that sentence VERBATIM. A rejected
      template now BLOCKS its messages rather than falling back to
      free-form, so a rejection stops that event sending.

3. Still on that page, find the "Test as service" dropdown.
   For EACH of the 8 services (Hotels, Transport, Air Tickets, Umrah,
   Hajj, Visas, Tours, Group Tickets):
     - pick the service in the dropdown
     - press the paper-plane Test icon on the "New request" row
   That is 8 messages to the CEO WhatsApp (+92 325 7359610).
   VERIFY and tell me:
     - all 8 arrived
     - each is ONE line with no line breaks
     - the HOTEL one names check-in, nights, rooms and meal plan, and
       contains NO flight words (no cabin, no baggage, no refundable)
     - the VISA one names visa type and entry type, and no flight words
   If any fails with a Twilio error, send me the error verbatim.

4. Procurement Desk -> Diagnostics. Read me every row, especially:
     - "Sheet Gateway" — I need the VERSION NUMBER
     - "Vendor sheets in Drive" — it lists orphaned sheets by name and
       id. Send me that list.

5. Same panel: tell me the Firestore reads-per-day figure it shows.
```

---

## PROMPT B — re-publish the Gateway, then clean up Drive

```
Two jobs: publish new Apps Script code, then delete four orphaned
Google Sheets by hand. Do them IN ORDER. This repository must be
attached — step 1 reads a file from it.

────────────────────────────────────────────────────────────────────
JOB 1 — Re-publish the Sheet Gateway.  BLOCKING.
────────────────────────────────────────────────────────────────────
1. Open https://script.google.com signed in as
   mavensflytravelandtours@gmail.com.
2. Open the project "MavensFLY Sheet Gateway".
3. Read tool/sheets/mavensfly-gateway.gs from this repository and
   replace the ENTIRE contents of the script file with it. Save.
4. CRITICAL — deploy via:
      Deploy -> Manage deployments -> pencil-edit the ACTIVE
      deployment -> Version: New version -> Deploy
   Do NOT use "Deploy -> New deployment". That mints a new /exec URL,
   leaves the old URL serving old code, and everything keeps silently
   working the old way. If you end up looking at a new URL you took the
   wrong path — go back and edit the EXISTING deployment.
5. VERIFY: Admin -> Procurement Desk -> Diagnostics.
   "Sheet Gateway" must say VERSION 13.
   If it says 12 or lower, step 4 did not take. Repeat it.
   Tell me the number you actually saw.

────────────────────────────────────────────────────────────────────
JOB 2 — Delete four orphaned spreadsheets.
────────────────────────────────────────────────────────────────────
A button that appeared to do nothing was pressed five times. Each press
created a spreadsheet AND emailed a share invite. Four are orphans: no
vendor record points at them, nobody monitors them, and they are still
shared as Editor.

In Google Drive, open the MavensFLY Procurement > Vendors folder and
DELETE these four by id:
   1CT3pwmFDlku5MNAgU3vRkYz1wkyU4O0WQZ3on_OjjdM
   1A3teomLW0XemRCuvWrsrSQEpyN_7jehI3LU6D-Bv1Vo
   1CmBiLlKmIResE3-6KUIT_N-xex-7txSRKWqmo9LZfqA
   1-Psvf4OpQYYrD6rBymkW3GmvbZuXx9rx1-dUSIULrRE

KEEP this one — it is the linked sheet:
   1aS_ktjhXGQ_0P55hs_U8vKxHuGc4uYcILgPaVYkq2aA

Before deleting each, open it and confirm it contains no typed supplier
data (the four orphans should be empty template copies). If ANY of them
has data in a rate column, STOP and tell me — do not delete it.

VERIFY: Diagnostics -> "Vendor sheets in Drive" must now report every
sheet linked to a vendor, with no orphans. Tell me what it says.

────────────────────────────────────────────────────────────────────
JOB 3 — Migrate the live vendor sheets.
────────────────────────────────────────────────────────────────────
1. Procurement Desk -> Vendors. Open each vendor one at a time.
2. Press "Sync tabs". This is the migration.
   The result now appears INSIDE the dialog, not as a snackbar. Read it
   and tell me what it said for each vendor — it reports per tab.
3. Press "Verify layout". It must say "Layout matches the registry on
   all N tabs — every column present, in order, and reachable."
   If it lists anything as UNREACHABLE, missing or out of order, press
   "Sync tabs" once more and re-check. Tell me the exact wording.
4. Open one vendor's sheet, GROUP TICKETS tab specifically, and confirm:
     - "Fare type" is in the yellow/grey area BEFORE the hidden columns
       (not at the far right after "Booking pulled at")
     - there is a "Campaign" column next to "Service"
     - there are Adult rate / Child rate / Infant rate and Total quoted
   Tell me which of these you could see.
5. On the AIR TICKETS tab, confirm "Adult rate" now displays 150,000
   with a comma (not 150000), and that no cell in the rate columns or
   Total quoted has a dropdown arrow.
```

---

## PROMPT C — the all-services staging vendor (the real gap)

```
Both live vendors only supply air tickets and group tickets. Six of the
eight services have therefore never been exercised on real data — no
sheet tab, no layout check, no quote round trip. Until this exists, any
claim that the system "supports all services" is untested.

Do PROMPT B first — this needs Gateway v13.

────────────────────────────────────────────────────────────────────
1. Create the staging vendor
────────────────────────────────────────────────────────────────────
Admin -> Procurement Desk -> Vendors -> Add vendor.
   Name:     ZZ STAGING — ALL SERVICES — DO NOT SEND
   Email:    use an address YOU control (it will receive a share invite)
   WhatsApp: leave blank, or use your own number
   Tick ALL EIGHT services.
   Set "Include in fan-out" to OFF for now.
Save the vendor FIRST, then reopen it.

2. Press "Create sheet" ONCE. Wait for it.
   The result now appears inside the dialog. It must show a sheet ID and
   say it was saved on the vendor record.
   Tell me exactly what it said.
   DO NOT PRESS IT TWICE. If it seems to do nothing, tell me what the
   dialog shows — do not press again. (Pressing repeatedly is what
   created five orphaned sheets and five share invites.)

3. Press "Create sheet" a second time ON PURPOSE, once, to test the
   guard. It must say it ADOPTED the existing sheet and created nothing
   new. Tell me what it said. Then confirm in Drive that there is still
   only ONE sheet with this vendor's name.

────────────────────────────────────────────────────────────────────
4. Layout across all eight services
────────────────────────────────────────────────────────────────────
1. Press "Sync tabs", then "Verify layout".
2. Open the sheet. It must have EIGHT service tabs plus START HERE.
3. For EACH of the eight tabs, confirm and tell me:
     - a "Campaign" column sits directly after "Service"
     - Adult rate / Child rate / Infant rate exist, in that order
     - "Total quoted" exists and is greyed
     - NO vendor-facing column sits after "Booking pulled at"
4. On the HOTELS tab, fill an Adult rate on any row. "Total quoted" must
   stay BLANK — hotels are priced per room per night, so a per-head
   total would be wrong. Confirm it does.

────────────────────────────────────────────────────────────────────
5. A real request, end to end
────────────────────────────────────────────────────────────────────
1. Turn "Include in fan-out" ON for the staging vendor.
2. Admin -> Procurement Desk -> New request. Create a HOTEL request:
     City Makkah, 2 rooms, 4 adults, 1 child,
     check-in 20 Sep 2026, check-out 27 Sep 2026, BB.
3. Within 60 seconds the row must appear on the staging sheet's HOTELS
   tab. Tell me whether it did, and what the Service and Campaign
   columns say.
4. On that row: fill Available = Yes, Adult rate = 48000,
   Currency = PKR, Rate basis = per room per night, tick Submitted.
5. Within a few minutes the quote must appear on the desk under that
   request. Tell me the rate the desk shows.
6. Select the quote, approve it, and follow through to NEED BOOKING.
   Confirm the Status column on the sheet changes.

────────────────────────────────────────────────────────────────────
6. Repeat the shape for two more services
────────────────────────────────────────────────────────────────────
Do steps 5.2 to 5.5 again for a VISA request and a TRANSPORT request.
I am looking for one thing in particular: does each land on ITS OWN tab
with ITS OWN fields, and does the desk show the quote back.

────────────────────────────────────────────────────────────────────
7. Turn it off
────────────────────────────────────────────────────────────────────
Set "Include in fan-out" back to OFF on the staging vendor so it never
receives a real customer request. Confirm you did.

────────────────────────────────────────────────────────────────────
RULES
────────────────────────────────────────────────────────────────────
- Never press a gateway button twice because it "looks like nothing
  happened". Read the inline result. If there is none, tell me.
- Vendor sheets are PRIVATE, shared per-email as Editor. NEVER set a
  sheet to "Anyone with the link".
- If a step is blocked, STOP and tell me exactly what you saw.
- Report actual observed values, not "done".
```

---

## What each is worth

**A** is the acceptance check for the WhatsApp work and takes five
minutes. Step 3 is the important one — it is the first time all eight
services will have been sent through the real message builder.

**B** is blocking. The per-passenger rate columns, the column-position
repair, the create-sheet guard and the orphan listing are all in the
Gateway source and inert until it is re-published. Job 2 is the only
part that cannot be undone, which is why it asks you to look inside
each file first.

**C** is the gap that has been open the whole time. Two ticketing
vendors is not evidence that eight services work. Everything in C is
reversible — the staging vendor never receives real traffic.
