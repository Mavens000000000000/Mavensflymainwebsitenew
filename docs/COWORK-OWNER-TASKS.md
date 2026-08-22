# The owner's outstanding tasks, written for an assistant

This is the brief to hand to Cowork (or to any assistant with the
owner's browser sessions) so the jobs that need a human's logins get
done. Everything here is a click in a screen the code cannot reach:
Google Cloud, the Apps Script editor, the MavensFly admin console.

Copy the block below verbatim. It is written to be pasted whole.

---

## HARD RULES — these override anything else in the task list

1. **Never delete anything** in Google Drive, Firebase or Firestore. Not
   a sheet, not a tab, not a row, not a document. If something looks
   like it needs deleting, stop and report it instead.
2. **Never set a spreadsheet's sharing to "Anyone with the link."** The
   vendor sheets and both internal registers carry customer names and
   phone numbers. Share by named email address only.
3. **Test only against the ZZ staging sheet**, and send test WhatsApp
   messages only to **+92 325 7359610** (the CEO's own number). Never
   send a test request, quote or notification to Qasim or Zeeshan or to
   any real supplier.
4. **Never paste a customer's name, phone or passport number into a
   vendor sheet, a WhatsApp template or anywhere outside the admin
   console.**
5. If any step's result does not match what this brief predicts, **stop
   that task and report it** rather than improvising. A half-finished
   task described honestly is worth more than a finished one you had to
   guess at.

## What to report back

For each task: **done / not done / blocked**, the number or message the
screen actually showed, and a screenshot where the brief asks for one.
Do not report a task done because the button was pressed — report what
the screen said afterwards.

---

## TASK A — Re-paste the Gateway script (5 min) · DO THIS FIRST

Three other tasks depend on it.

1. Open the **Gateway** Apps Script project — this is the CENTRAL one,
   not a vendor sheet: **Extensions → Apps Script** from the master
   sheet.
2. Select everything in the editor, delete it, and paste the full
   contents of `tool/sheets/mavensfly-gateway.gs` from the repository
   (branch `claude/homepage-travel-redesign-lceb3b`, or `main` once it
   is merged).
3. **Deploy → Manage deployments** → the pencil icon → *Version:* **New
   version** → **Deploy**. Keep the SAME deployment so the URL does not
   change.
4. **Verify:** open the deployment URL in a browser. It must answer
   `"version": 23`. If it still says 21 or 22, the deploy did not take —
   repeat step 3.

If you deploy and nothing else: nothing breaks. Rows keep arriving; the
new features simply stay unavailable.

## TASK B — Sheet migration for Hajj and Visa dates (2 min)

Needs Task A.

Hajj requests carried a *season* ("2027") and visa requests an *urgency*
("urgent"). Neither is a date, so both services dropped out of every
date sort and reminder a supplier works from.

1. Admin console → **Google Sheets Integration**.
2. Run the **sheet migration** action.
3. **Verify:** the Hajj tab has a *"Travel dates"* column and the Visas
   tab a *"Travel date"* column. Report the count of tabs it says it
   changed.

## TASK C — Create the Confirmed Booking Data sheet (3 min)

Needs Task A.

1. Admin console → **Google Sheets → Booking Data → Create the booking
   sheet**.
2. **Verify** the new spreadsheet appears in Drive under *MavensFLY
   Procurement*, beside the Central Leads register, and has these tabs:
   `Dashboard`, `Bookings`, `Services`, `Air Tickets`, `Hotels`,
   `Visas`, `Umrah`, `Transport`, `Other Services`.
3. **Check its sharing is private.** It carries customer names and
   phone numbers. If it is shared with anyone, report it — do not fix
   it by deleting the file.
4. Send a screenshot of the Dashboard tab.

Nothing is lost while this is undone: bookings live in the CRM, and any
booking made earlier reaches the sheet the first time it changes
afterwards.

## TASK D — Booking cancellation permission (3 min)

Cancelling a booking now needs its own permission, `bookings.cancel`,
which no saved permission set contains — because until this week nothing
checked it. Without this step only the owner can cancel a booking.

1. Admin console → **Users**.
2. For each of Sales, Umrah, Tours, Visas, Hotels and Ticketing: press
   **Apply department defaults**, OR tick **bookings.cancel** for the
   individual people who should have it.
3. Leave **Transport** and **Group Tickets** alone — they are read-only
   on bookings by design.
4. **Verify:** sign in as (or ask) one of those users to open a
   confirmed booking. The red **Cancel booking** button should be
   visible. For someone without the permission it should not appear.

## TASK E — Review the notification matrix (10 min)

Some events deliberately stopped WhatsApping everybody. Every one can be
switched back on with a tick.

1. Admin console → **Settings → WhatsApp & Push Notifications → Event &
   channel matrix**.
2. Read down the list. Still on WhatsApp by default: new lead, new
   request, supplier quote, supplier booking, booking confirmed, booking
   cancelled, payment received, overdue task, deadline about to pass.
   Now in-app and push only: lead status changes, sheet imports,
   invoices created, quotations created, follow-ups, assignments.
3. Turn back on whatever the business actually wants loud. **Save.**
4. While you are there, check **quiet hours** (`quietFrom` / `quietTo`,
   Pakistan time). They now apply to staff, not only to suppliers.
   Urgent events ignore them — today that means a booking deadline about
   to pass, which is the one worth a phone ringing at 4am.
5. **Verify:** reopen the dialog and confirm your ticks persisted.

**Also:** any staff member whose mobile number is not marked *verified*
under **Users** receives no WhatsApp at all. Report the list of people
whose numbers are unverified — do not verify a number you have not
confirmed belongs to that person.

## TASK F — Tax posting repair (5 min) · CHECK BEFORE YOU PRESS

Revenue currently reads higher than it is, by every rupee of tax ever
charged. Tax is money collected on the government's behalf; it was being
credited to Sales.

1. Admin console → **Accounting → Tax & Charges** → **Tax posting
   repair**.
2. Press **Check what would change**. **Nothing is written by this.**
3. **Report the number it shows** — how many invoices, how much moves
   out of Sales, and the per-department breakdown — and **STOP THERE**.
   The owner reads that number and decides. Do not press *Re-post them*
   without their explicit go-ahead in writing.

No customer is affected either way: every balance, statement and ageing
figure stays identical. Only the account the money is credited to moves.

## TASK G — Move the supplier list across (1 min)

1. Admin console → **Procurement → Vendors**.
2. If a gold banner says "*N supplier(s) still in the old list*", press
   **Move them across**. Report the number it says moved.
3. If there is no banner, the move is already done — report that.

Nothing is deleted; the old list stays. Pressing it twice is safe.

## TASK H — Re-paste the vendor sheet script (5 min per sheet)

Only for sheets created **before** this update, and once each.

For each vendor sheet, and the master sheet:

1. Open the sheet → **Extensions → Apps Script**.
2. Replace everything with `tool/sheets/mavensfly-sheet-endpoint.gs`.
3. **Deploy → Manage deployments** → pencil → **New version** →
   **Deploy**, keeping the same deployment.
4. **Verify on the ZZ staging sheet first**, and only then on the
   others. Report which sheets you did.

## TASK I — Decide whether customers get emailed (2 min) · ASK FIRST

This one is a business decision, not a setting to flip.

1. Admin console → **Google Sheets Integration → Vendor pipeline**.
2. There is a switch, **"Email the customer when a rate is approved"**,
   currently OFF. Approving a quote would then email the customer the
   **supplier's rate** unless a final rate was set first.
3. **Do not turn it on.** Report that it is off, and ask the owner
   whether they want it on — the answer depends on whether they add a
   margin before approving.

## TASK J — Two tour prices and five pages (15 min)

**a)** Confirm which figures are right, the site's or Google's:

| Package | The site sells | Google was told |
|---|---|---|
| Azerbaijan / Baku | PKR 240,000, 5 days, meals not included | PKR 185,000, 6 days, "daily breakfast" |
| 4 Countries Tour | PKR 475,000, 10 days, Sri Lanka · Thailand · Indonesia · Malaysia | PKR 565,000, 12 days, "4 Countries **Europe** Tour" |

Ask the owner which is correct. Do not change a price yourself.

**b)** Open each of these and report whether a real package page loads
or an empty one does:

- mavensflytravel.com/package/turkey-tour
- mavensflytravel.com/package/dubai-tour
- mavensflytravel.com/package/maldives-honeymoon
- mavensflytravel.com/package/malaysia-tour
- mavensflytravel.com/package/thailand-tour

## TASK K — WhatsApp templates for the new booking events (30 min +
## Meta's approval time)

Twilio only delivers a template Meta has approved, outside a 24-hour
reply window. The new booking events currently reuse the general
template. If the owner wants their own wording:

1. Admin console → **WhatsApp Templates**.
2. Add a template for each event they want: booking confirmed, booking
   cancelled, deadline about to pass, task overdue. Placeholders
   available: `{title}` `{body}` `{department}` `{by}` `{date}`.
3. Submit for approval the same way the vendor templates were done, and
   register the approved SID back in that screen.
4. **Test only to +92 325 7359610.**

Approval is Meta's clock, not ours. Report the SIDs and their state.

---

## Two things NOBODY should do right now

- **Do not merge pull request #207.** It is a draft awaiting the owner's
  review.
- **Do not grant the five IAM roles in OWNER-TODO Task 0a.** That task
  is superseded — the backend stopped being Cloud Functions and those
  roles now fix nothing.

## One thing that cannot be done at all yet

**Push notifications are inert.** The server sends them to
`staff/{email}.fcmTokens` and nothing writes those tokens, because no
Android or iOS app exists. Ticking "Push" in the matrix is harmless and
has no effect until an app ships. WhatsApp and the in-app notification
centre both work today.
