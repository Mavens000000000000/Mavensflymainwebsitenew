# Owner-side tasks — the things code cannot do

> **HISTORICAL — the 16 August 2026 release (Gateway v14). Do not re-run
> this prompt as written.** The repo Gateway
> (`tool/sheets/mavensfly-gateway.gs`) now serves **version 26**, so the
> health check in TASK 1 step 7 must answer `"version":26`, not 14 — a
> reply of 26 is a successful deploy, not a failed one. The test and
> build-gate counts in the table below are as of that date. The current
> owner checklist is [`COWORK-OWNER-TASKS.md`](COWORK-OWNER-TASKS.md);
> the longer task list is [`OWNER-TODO.md`](OWNER-TODO.md).

Everything in the codebase is shipped, merged and deployed. What is left
needs a human with the company's Google, admin or Firebase login.

Verified live on 16 Aug 2026, 01:15 UTC:

| | |
|---|---|
| API | `ok:true`, all four integrations ready, none incomplete |
| Firestore reads | **~860/day projected**, down from 3,960 — `fallback:due-scan` no longer appears in the top sources at all |
| WhatsApp templates | 4 registered, 4 enabled, all Meta-approved |
| Tests | 1,312 node assertions + 236 Flutter tests, 0 failures |
| Build gates | eight, all passing |
| Sheet Gateway | repo was at **version 14** that day, deployed copy read **13** (curled). The repo is at version 26 now |
| Drive | orphaned vendor sheets — report only, never delete in code |

---

## One prompt

Seven defects were fixed on 16 August. This publishes them and verifies
each one against live production. **TASK 2 is a dry run that gates TASK
3** — Qasim's sheet holds three real requests with real fares, and the
previous migration attempt failed halfway and left a tab worse than it
found it.

```
You are applying and verifying a fix release on MavensFLY's live
procurement system. Work IN ORDER. After every VERIFY step, tell me the
value you ACTUALLY SAW — never assume a step worked because you clicked
the button. If a step is blocked, STOP and tell me exactly what you saw.

This repository must be attached — TASK 1 reads a file from it.

Reference data:
  Qasim vendor sheet    13DxxBR-7-ExESNO7Qfvh9GIIPoHkEy8uzCVKibzy_6g
  Zeeshan vendor sheet  11FqeHHJBtBFJyMqcwayYUWTpVObxUOCAIDymkLf0t6k
  ZZ staging sheet      1aS_ktjhXGQ_0P55hs_U8vKxHuGc4uYcILgPaVYkq2aA

RULE: send TEST REQUESTS only to the ZZ staging vendor. Never raise a
test request against Qasim or Zeeshan. (Migrating their sheets is fine
and is the point of TASK 3 — that is not a test request.)

════════════════════════════════════════════════════════════════════
TASK 1 — Publish Gateway v14, and fix the Swedish.
════════════════════════════════════════════════════════════════════
1. Open https://script.google.com signed in as
   mavensflytravelandtours@gmail.com.
2. Open the project "MavensFLY Sheet Gateway".
3. Replace the ENTIRE contents of the script file with
   tool/sheets/mavensfly-gateway.gs from this repository. Save.
4. Project Settings (gear icon): confirm the timezone is
   (GMT+05:00) Pakistan Standard Time. Set it if it is not.
5. The Swedish error text comes from the project's LANGUAGE, which
   follows the owning Google account. In myaccount.google.com →
   Personal info → Language, set English if it is not already.
   Tell me what it was set to before you changed it.
   (Errors are now wrapped with the tab, column and sheet width
   regardless of language, so this is belt and braces.)
6. CRITICAL — deploy via:
      Deploy → Manage deployments → pencil-edit the ACTIVE
      deployment → Version: New version → Deploy
   NEVER "Deploy → New deployment". That mints a new /exec URL and
   every vendor silently keeps hitting the old one.
7. VERIFY by URL, not by the editor. Open:
   https://script.google.com/macros/s/AKfycbylvwtnWzdg0KHxO2zsGwJ42fNYpC780lPPO_fSxIYDo07dprH_v769uqmKmIhuhE-j/exec
   It must return {"ok":true,"service":"MavensFLY sheet gateway",
   "version":14}. Tell me the version number you actually saw.
   If it says 13, step 6 did not take — repeat it.

════════════════════════════════════════════════════════════════════
TASK 2 — DRY RUN on Qasim.  Report before anything is migrated.
════════════════════════════════════════════════════════════════════
Qasim's sheet holds three real requests with real fares
(MF-REQ-20260814-9472, MF-REQ-20260815-9145, MF-REQ-20260815-9543,
including 150000 and 199000). Nothing touches it until I have seen the
plan.

1. Admin → Procurement Desk → Vendors → open Qasim.
2. Press "Plan migration (dry run)". It applies NOTHING.
3. Send me, per tab, exactly what it reports:
     - the header BEFORE
     - the header AFTER
     - the list of operations (rename / move / insert)
     - widthNow and widthNeeded
4. Do NOT continue to TASK 3 until I have replied.

What I am checking in your report:
  - every column that exists today still exists afterwards
  - "Rate" is RENAMED to "Adult rate", not copied
  - Adult rate / Child rate / Infant rate end up adjacent
  - Fare type moves BEFORE "Available", not after "Booking submitted"
  - Campaign appears immediately after Service
  - widthNeeded is larger than widthNow (that is the bug that threw)

════════════════════════════════════════════════════════════════════
TASK 3 — Migrate for real.  Only after I approve TASK 2.
════════════════════════════════════════════════════════════════════
1. Qasim → "Sync tabs". Watch the dialog: it should immediately show a
   named in-progress line ("Syncing tabs on 13DxxBR…") and say Apps
   Script can take up to two minutes. Tell me whether that appeared
   IMMEDIATELY or whether the button looked dead.
2. When it finishes, send me the inline per-tab result verbatim.
   Every tab must read ok. There must be no Swedish anywhere.
3. Press "Verify layout". It must report the layout matches the
   registry on every tab. Send me the exact wording.
4. Open Qasim's sheet, GROUP TICKETS tab. Confirm and tell me:
     - the header order, left to right, in full
     - Adult rate, Child rate, Infant rate are ADJACENT
     - Fare type is before "Available", not after "Booking submitted"
     - Campaign is immediately after Service
     - nothing vendor-facing appears after "Booking pulled at"
5. AIR TICKETS tab — the data check that matters most. Confirm all
   three request rows are intact and tell me the fare in each:
     MF-REQ-20260814-9472
     MF-REQ-20260815-9145
     MF-REQ-20260815-9543
   The 150000 and 199000 values must still be there, under "Adult rate".
   If ANY value is missing, STOP and tell me immediately.
6. Confirm "Adult rate" now displays with a thousands separator
   (150,000 not 150000) and that NO cell in any rate column or in
   "Total quoted" shows a dropdown arrow.
7. Press "Sync tabs" a second time. It must report no changes — the
   migration is idempotent. Tell me what it said.
8. Repeat steps 1–4 and 6–7 for Zeeshan.

════════════════════════════════════════════════════════════════════
TASK 4 — Prove a failed sync does NOT deactivate a vendor.
════════════════════════════════════════════════════════════════════
Do this on the ZZ STAGING vendor only.

1. Open the ZZ staging vendor. Confirm "Active vendor" is ON.
2. Temporarily break it: change the Vendor Sheet ID to
   1111111111111111111111111111111111111111111 and save.
3. Press "Sync tabs". It must fail.
4. VERIFY, and tell me each one:
     - the dialog shows the failure inline, and the text is SELECTABLE
     - "Active vendor" is STILL ON
     - close and reopen the vendor record — "Active vendor" is still ON
     - the vendor list shows a red "SYNC FAILING" badge on this vendor
     - the vendor is still listed, not hidden
5. Restore the correct Sheet ID
   (1aS_ktjhXGQ_0P55hs_U8vKxHuGc4uYcILgPaVYkq2aA), press Sync tabs
   again, and confirm the badge clears.

════════════════════════════════════════════════════════════════════
TASK 5 — The desk summary and the hotel name.
════════════════════════════════════════════════════════════════════
1. Procurement Desk → New request. Choose HOTELS and fill EXACTLY:
     City: Makkah
     Area / Hotel name: Swissotel Al Maqam    <- this field is new
     Hotel category: 5-star
     Check-in: 2026-09-20
     Check-out: 2026-09-27
     Room type: Quad
     Meal plan: BB
     Rooms: 2
     Guests: 4
     Children: 1
   Save.
2. VERIFY on the Procurement Desk list. The summary line must read:
     Makkah · Swissotel Al Maqam · 20 Sep → 27 Sep · 2 rooms · 5 guests
   Send me the line EXACTLY as rendered.
   It must NOT say "1 Jan", must NOT say "1 room", and must NOT begin
   with "BB".
3. This request fans out to the ZZ staging vendor. On the staging
   sheet's HOTELS tab, confirm and tell me:
     - "Area / Hotel name" = Swissotel Al Maqam    (NOT "BB")
     - "Meal plan" = BB
     - "Check-in" = 20 Sep 2026, "Check-out" = 27 Sep 2026
     - "Rooms" = 2, "Adults" = 4, "Children" = 1
     - the row contains NO customer name, phone or email

════════════════════════════════════════════════════════════════════
TASK 6 — Diagnostics.
════════════════════════════════════════════════════════════════════
Procurement Desk → Diagnostics. Send me every row, and specifically:
1. "Sheet Gateway" — the version number.
2. "Vendor templates" — it should now name the events covered rather
   than saying "N live for new requests". Send me the line verbatim.
   Expected: 4 events covered (newRequest, reminder, needBooking,
   paymentReceived) by 4 enabled templates.
3. "Vendor sheets in Drive" — the orphan count must now be 9 of 10,
   because the ZZ staging sheet is linked. Tell me the number and the
   list. DO NOT DELETE ANYTHING — report only.
4. The Firestore reads-per-day figure.

════════════════════════════════════════════════════════════════════
TASK 7 — Create sheet regression check.
════════════════════════════════════════════════════════════════════
On the ZZ staging vendor, which already has a Sheet ID:
1. Confirm there is NO "Create sheet" button — it should be replaced by
   Sync tabs / Verify layout / Re-share.
2. Tell me which buttons you can actually see.

════════════════════════════════════════════════════════════════════
RULES
════════════════════════════════════════════════════════════════════
- NEVER press a gateway button twice because it "looks like nothing
  happened". It now shows a named in-progress line. If you see nothing
  at all, tell me — that is itself the bug.
- Never delete anything in Google Drive, Firebase or Firestore.
- Vendor sheets are PRIVATE, shared per-email as Editor. Never set any
  sheet to "Anyone with the link".
- Do not change any campaign field, vendor record or sheet content
  beyond what is described above.
- Report actual observed values, not "done".
```

---

## Why TASK 2 gates TASK 3

The previous migration attempt on Qasim failed partway and left the
Group Tickets tab worse than it found it — `Adult rate` at column 18 and
`Child rate` at 32, with the booking block between them. The planner is
now pure and asserted against that exact header, but an assertion in a
test suite is not the same as having watched it run on a sheet holding
real quoted fares. Read the plan first.

## What I could not verify myself

The Gateway was at **version 14** in the repo that day (it is 26 now)
and the deployed copy still answered **13** — I curled it. So everything in TASK 1 and TASK 3 is
inert until it is published, and I have not observed Qasim migrate. The
planner has been run against Qasim's exact header, which is evidence
about the plan, not about the sheet.
