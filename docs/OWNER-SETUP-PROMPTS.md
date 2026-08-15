# Owner-side tasks — the things code cannot do

Everything in the codebase is shipped, merged and deployed. What is left
needs a human with the company's Google, admin or Firebase login.

Verified live on 16 Aug 2026:

| | |
|---|---|
| API | `ok:true`, email `smtp` (proven), AI configured |
| Deployed bundle | contains every merged admin change (checked in `main.dart.js_1.part.js`) |
| Tests | 1,069 node assertions + 211 Flutter tests, 0 failures |
| Build gates | eight, all passing |
| Sheet Gateway | repo is at **version 11**, deployed copy is older |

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

## Paste this into Cowork

Cowork can drive a browser and sign in, so it can do all of it. Paste
verbatim into a session with this repository attached.

```
You are finishing the setup of MavensFly Travel & Tours' procurement
system. Do these IN ORDER, and after each verification step tell me the
value you actually saw — never assume a step worked because you clicked
the button.

────────────────────────────────────────────────────────────────────
TASK 1 — Re-publish the Google Apps Script Sheet Gateway.  BLOCKING.
────────────────────────────────────────────────────────────────────
One Apps Script Web App owns every vendor Google Sheet. Its source is
in this repo at tool/sheets/mavensfly-gateway.gs. The deployed copy is
older and is missing, among other things, the per-passenger rate
columns that the 18 August launch depends on.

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
   Diagnostics. The "Sheet Gateway" row must report VERSION 11.
   If it says 10 or lower, step 4 did not take — repeat it. Tell me the
   number you actually saw.
6. Then Procurement Desk -> Vendors -> press "Sync tabs" on EVERY
   vendor, one at a time. This is also the migration: it renames the
   old "Rate" column, adds the new ones, and repairs any column that
   drifted out of place.
7. Then press the new "Verify layout" button on each vendor. It must
   report "Layout matches the registry on all N tabs". If it lists any
   tab as missing / unreachable / out of order, press "Sync tabs" once
   more and re-check. Tell me what it said.

────────────────────────────────────────────────────────────────────
TASK 2 — Check the new rate columns on a real sheet.
────────────────────────────────────────────────────────────────────
The vendor sheet used to ask for a single "Rate" while every request
carries Adults, Children and Infants separately. Suppliers quoting a
family had one cell and three prices. Do this AFTER Task 1.

1. Open one ticketing vendor's Google Sheet, Air Tickets tab.
2. VERIFY, and tell me what you see for each:
     - between "Available" and "Currency" there are THREE yellow
       columns: Adult rate, Child rate, Infant rate
     - there is a GREY "Total quoted" column that you cannot type into
     - on a row for a request with no infants, the Infant rate cell is
       grey and refuses input with a message
     - on the Hotels tab there is NO "Total quoted" value — hotels are
       priced per room per night and a per-head total would be wrong
3. On a test row, type an adult fare and leave the child fare blank.
   "Total quoted" must stay EMPTY. Then fill the child fare — it must
   compute. Tell me whether it behaved that way.
4. Check the START HERE tab now mentions quoting each passenger type
   separately.

────────────────────────────────────────────────────────────────────
TASK 3 — Create and verify the WhatsApp templates.  DEADLINE 18 AUG.
────────────────────────────────────────────────────────────────────
Two vendor events (needBooking, paymentReceived) have no approved
WhatsApp template, so those messages go out free-form — delivered only
to suppliers who messaged us in the last 24 hours, silently dropped for
everyone else.

Do NOT build these by hand in the Twilio console. The server holds the
credentials and creates them over the API.

1. https://mavensflytravel.com/#/admin -> Vendor WA Templates.
   If the page looks unfamiliar, hard-refresh once (Ctrl+Shift+R).
2. At the TOP of the page press "Create missing templates".
3. It should report creating 2. Tell me exactly what it said.
4. Press "Validate all". Every row must show META-APPROVED. Tell me
   the exact state of each row.
   - AWAITING META APPROVAL means Meta has not decided yet. Wait and
     press it again; this is normal for minutes and occasionally a day.
     It re-checks itself every morning regardless.
   - REJECTED BY META shows Meta's own sentence on the row. Send me
     that sentence verbatim — it is the only actionable thing there.
5. Press "Test" (paper-plane icon) on each. Both should arrive on the
   CEO WhatsApp (+92 325 7359610). Tell me whether both arrived.

If step 2 fails, report Twilio's exact error verbatim. Do not work
around it by creating templates manually — I want to see the error.

────────────────────────────────────────────────────────────────────
TASK 4 — Prove a multi-city request reaches a vendor intact.
────────────────────────────────────────────────────────────────────
1. Open https://mavensflytravel.com/promo/saudi-promo-tickets in a
   normal browser window.
2. Choose Multi-City, enter TWO legs with DIFFERENT dates, e.g.
      leg 1: Lahore -> Jeddah, 25 Aug 2026
      leg 2: Madinah -> Lahore, 2 Sep 2026
   Travellers: 2 adults, 1 child, 1 infant. Cabin: Economy.
   Use your own name and WhatsApp number. Submit.
3. Note the request number (MF-REQ-...).
4. Open the vendor's sheet, Air Tickets tab, find that number. VERIFY
   and tell me what each one says:
      - "Route (From → To)" has TWO numbered lines with their own dates
      - "Depart date" = 2026-08-25
      - "Return date" = 2026-09-02
      - "Infants" = 1, "Children" = 1, "Cabin" = Economy
      - "Service" = Air ticket   <- NOT "saudi-promo-tickets"
      - "Campaign" = the campaign's name, in its own column
      - Adult rate / Child rate / Infant rate are all OPEN (this
        request has all three), Total quoted is empty until filled
5. Confirm the row contains NO customer name, phone or email.

────────────────────────────────────────────────────────────────────
TASK 5 — Firebase budget alert.  Two minutes.
────────────────────────────────────────────────────────────────────
1. Firebase Console -> the mavensfly project -> Usage and billing ->
   Budgets & alerts -> Create budget.
2. Set a monthly budget with email alerts at 50%, 90% and 100%.
3. Tell me the amount you set.

────────────────────────────────────────────────────────────────────
RULES FOR ALL TASKS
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

**Task 1 is blocking, and now more so than last time.** The
per-passenger rate columns, the computed total, the position repair and
the booking block are all in the Gateway source and all inert until it
is re-published. Until then suppliers keep quoting a family of four in
one cell.

**Task 2** is the acceptance check for Task 1. Five minutes, and it is
the only way to see the locking and the total behave on real data.

**Task 3** has the 18 August deadline. Free-form vendor messages are not
broken, they are unreliable: they reach a supplier who messaged us in
the last 24 hours and nobody else.

**Task 4** verifies three fixes at once on one submission.

**Task 5** is insurance against a runaway loop.

---

## Known gap I cannot close from here

Both live vendors are ticketing-only, so the Hotels "Special requests"
and Tours "Package or custom" columns have never been exercised against
a real sheet. They pass every test and the column model agrees end to
end, but that is not the same as having watched one land. A staging
vendor supplying every service would close it.
