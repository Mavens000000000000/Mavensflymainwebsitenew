# The owner's outstanding tasks, written for an assistant — round 4

**PR #207 and #208 are both merged and deployed.** The Booking CRM UX
work is live too: one-click Add Booking, costing visible only to Accounts
and Admin, profit reports, a searchable console rail. This brief
supersedes all three earlier ones.

Round 1 closed four tasks (tax repair, supplier list, tour prices, the
five package pages) — they are not repeated here. Round 2 corrected the
navigation, and its corrections are folded in below.

Copy from the line below. It is written to be pasted whole.

---

## HARD RULES — these override everything else

1. **Never delete anything** in Google Drive, Firebase or Firestore. If
   something looks like it needs deleting, stop and report it.
2. **Never set a spreadsheet to "Anyone with the link."** Named email
   addresses only.
3. **Test only on the ZZ staging sheet.** Send test WhatsApp messages
   only to **+92 325 7359610**. Never to Qasim, Zeeshan, or any real
   supplier.
4. **Never put a customer's name, phone or passport number** into a
   vendor sheet, a WhatsApp template, or anywhere outside the console.
5. **If a screen does not match this brief, stop that task and report
   what you actually saw.** That has been the right call twice now.

## Before you start

The console was redeployed. **Hard-refresh it** (Ctrl/Cmd + Shift + R)
before the first task, or you will be looking at yesterday's build and
half of this brief will appear to be missing.

## Already closed — do NOT repeat

Tax posting repair ("Nothing to repair. 0 invoices"), the supplier list
move (no banner, 4 vendors), the two tour prices (**the site's figures
are correct** — Baku 240,000 / 5 days, 4 Countries 475,000 / 10 days;
Google's listing is the stale one), and the five package pages (all real).

## Where things live — memorise this, it caused six failures in round 1

| Looking for | It is at |
|---|---|
| Vendor sheets, the Gateway, Create sheet, Verify layout, migrations | **Procurement Desk** (the sidebar's *Google Sheets* is only the campaign lead-import connector) |
| Quiet hours, the Gateway URL and token, the customer-email switch | **Procurement Desk → settings button → Vendor pipeline** |
| Per-user permissions | **User Management → click a user → Edit** — the chips are in that dialog |
| The notification event matrix | **Settings → Event & channel matrix** |
| The booking sheet | **Google Sheets → Booking Data** |
| A booking's cost and profit | **the booking itself** — a COSTING & PROFIT panel, visible only to Accounts and Admin |
| Any module, when you cannot find it | **the search box at the top of the left rail** |

---

# ORDER MATTERS. Task 1 unblocks 6 and 7.

## 1 · Gateway script → v27 (5 min) · DO THIS FIRST

Last round this was refused five times by *"Permission for this action
was denied by the Claude Code auto mode classifier."* That is a guard in
your session, not in MavensFly. In order:

- **a.** Re-run in a session where you can approve browser actions
  manually (auto mode off), and approve the Apps Script save.
- **b.** If it refuses again, **stop and hand step c to the owner.** Do
  not keep retrying.
- **c.** *For the owner, 2 minutes:* master sheet → **Extensions → Apps
  Script** → select all → delete → paste the whole of
  `tool/sheets/mavensfly-gateway.gs` from `main` → **Deploy → Manage
  deployments → pencil → Version: New version → Deploy** (same
  deployment, so the URL does not change).

**Verify:** open the `/exec` URL. It must answer `"version": 27`. It
answered `21` last time. **Report the number you see.**

**Then, whatever number it reports:** in the admin, go to **Procurement
Desk**, press **Booking Data** in the row of buttons, and in the
**Confirmed Booking Data** dialog press **Repair & repaint**. This is safe
at any time — it adds any per-service tab the sheet is missing, rebuilds
the dashboard and the colours, and touches no booking data. Nothing is
renamed and nothing is deleted. The register was missing its **Tours**
tab; the snackbar will name any tab it adds. **Report what it says.**

This step works even if the deploy above is still stuck: from v25 the
tab list is sent WITH the request by the server, so the Apps Script no
longer has to be redeployed for a new service to get its tab.

**Then, one more thing this paste unlocks — and it is the one that
costs money.** v27 adds a **Special requests** column to all eight
service tabs; only Hotels had one. Every public form ends with *"anything
else we should know"* and on seven of the eight services the answer
reached no supplier at all. v26 adds *infants* to an Umrah request. The public Umrah
form has asked *"Infants (under 2)"* since it was written and the Umrah
tab had no column to receive the answer, so it reached nobody: every
supplier has been quoting Umrah as though the party had no infants. An
infant needs a visa and a transport seat even without a bed.

After the deploy, go to **Procurement Desk** and press **Verify layout**
on **every** vendor sheet — Special requests lands on all eight tabs,
and the Umrah infants column on the Umrah ones. It is additive — nothing is
renamed, nothing is deleted, and every existing row keeps every value it
has. **Report which sheets you ran it on and what each one said.**

## 2 · Give the desks "Cancel bookings" (5 min)

1. **User Management** → a user → **Edit** → the **BOOKINGS** chips →
   tick **Cancel bookings** → Save.
2. Do it for Sales, Umrah, Tours, Visas, Hotels and Ticketing people.
   **Leave Transport and Group Tickets without it.**
3. If a gold **"Apply department defaults (N)"** button is now showing at
   the top of User Management, press it instead — it does all of the
   above for any account that has no permission map. It stays hidden when
   every account already has one, which is why you could not find it.
4. **Verify:** open any confirmed booking as one of those users. The red
   **Cancel booking** button should appear. It must NOT appear for
   someone without the permission.

## 3 · Confirm who may see what a booking COST (5 min) · READ, THEN ASK

New rule, live now: a department user records what a booking was SOLD
for and sees nothing about cost, supplier cost, profit or margin. Costing
belongs to the **Accounts department** and to **Admin**.

Nothing needs switching on for that to work — the Accounts department
passes by membership. What needs checking is whether anybody OUTSIDE
Accounts should also see it.

1. **User Management** → for each user, note their department.
2. Report the list back and **ask the owner** whether anyone outside
   Accounts should see costing — a branch manager, for instance.
3. Only if the owner names someone: open that user → **Edit** → the
   **ACCOUNTS & FINANCE** chips → tick **View & manage costing** → Save.
   Do not tick it for a whole department.
4. **Verify** by opening any confirmed booking: an Accounts or Admin
   login shows a **COSTING & PROFIT** panel under the money figures; a
   sales or Umrah login shows no such panel and no Cost or Margin
   figure anywhere.

## 4 · Fix the three WhatsApp numbers (5 min) · REPORT, DO NOT GUESS

Only **Miss Ufaq (+923046905791)** is verified.

- **Sohaib — 03174398143** is local format and will never send. It should
  be **+923174398143**. Fix the FORMAT only, and only if the digits after
  the leading 0 match exactly. **Do not mark it verified.**
- **Asif Anjum — +923025430342** — format fine, unverified.
- **Areeba — no number.** Leave blank; ask the owner.

Never verify a number you have not confirmed belongs to that person.
Report the final state of all four.

## 5 · Read back the Vendor pipeline settings (5 min) · READ ONLY

**Procurement Desk → settings → Vendor pipeline.** Change nothing.
Report:

- Stop sending anything at all (master switch) — on or off?
- The Sheet Gateway URL and shared token — set, or empty?
- **Email the customer when a rate is approved** — expected OFF. Confirm,
  and **do not turn it on**; it would email the customer the supplier's
  raw rate.
- Quiet hours — the two times, Pakistan time.
- How many suppliers one request may reach.

## 6 · Create the Confirmed Booking Data sheet (5 min) · needs task 1

1. **Google Sheets → Booking Data → Create the booking sheet.** If one
   already exists this ADOPTS it and repairs it — it will not make a
   second spreadsheet, and it will not touch any booking data.
2. **Verify** it appears in Drive under *MavensFLY Procurement*, beside
   the Central Leads register, with tabs: `Dashboard`, `Bookings`,
   `Services`, `Air Tickets`, `Hotels`, `Visas`, `Umrah`, `Tours`,
   `Transport`, `Other Services`. **`Tours` is the one that was
   missing** — if it is there, task 1 worked.
3. **Check its sharing is private** — it carries customer names and phone
   numbers. If it is shared with anyone, report it; do not fix it by
   deleting the file.
4. Send a screenshot of the Dashboard tab.

Nothing is lost while this is undone: bookings live in the CRM, and any
existing booking reaches the sheet the first time it changes afterwards.

## 7 · Vendor sheets (5 min each) · needs task 1

First report what **Procurement Desk → Vendors** actually shows, per
vendor: name, whether a **Sheet link** is filled in, whether a **Sheet
endpoint URL (…/exec)** is filled in. You reported "zero sheets" last
round and that does not match what we expect — a screenshot of the list
is enough, and it decides whether the rest of this task exists.

If sheets do exist, start with **ZZ staging and nothing else**, and
report before touching a second one:

1. Sheet → **Extensions → Apps Script** → replace everything with
   `tool/sheets/mavensfly-sheet-endpoint.gs` → **Deploy → Manage
   deployments → pencil → New version → Deploy**.
2. Press **Verify layout** in the vendor's dialog. Report what it says.
3. Press **Plan migration (dry run)** — writes nothing. Report the number
   it plans to change and **STOP**. Do not apply it.

## 8 · Review the notification matrix (10 min)

**Settings → Event & channel matrix.** 32 events, each with the channels
it may use.

1. Still on WhatsApp by default: new lead, new request, supplier quote,
   supplier booking, booking confirmed, booking cancelled, payment
   received, overdue task, deadline about to pass. Now in-app and push
   only: lead status changes, sheet imports, invoices created, quotations
   created, follow-ups, assignments.
2. Turn back on whatever the business wants loud. **Save.**
3. **Verify:** reopen the dialog and confirm the ticks persisted.
4. Report which events you changed.

Two things to know while you are in there. **The admin matrix is a
ceiling**: a person may switch a channel off for themselves, and can
never switch on one you disabled here. And **quiet hours now apply to
staff**, not only suppliers — except for urgent events, which today means
a booking deadline about to pass.

## 9 · WhatsApp templates for the booking events (30 min + Meta's clock)

Optional — the booking events currently reuse the general template.

1. **WhatsApp Templates** → add one per event the owner wants its own
   wording for: booking confirmed, booking cancelled, deadline about to
   pass, task overdue. Placeholders: `{title}` `{body}` `{department}`
   `{by}` `{date}`.
2. Submit for approval as the vendor templates were done, and register
   the approved SID back in that screen.
3. **Test only to +92 325 7359610.**

Approval is Meta's clock. Report the SIDs and their state.

## 10 · Try the new booking form once (5 min) · ZZ / test data only

The point of the change: recording a sale is now ONE form instead of
five screens.

1. **Booking CRM → Add booking.**
2. Type a made-up customer name (something obviously fake — "ZZ Test"),
   leave the phone blank, pick **Air ticket**, and watch the fields
   below the picker change when you switch to **Hotel** and back.
3. Enter a selling price and Save. It should land straight on the
   booking, with the service, the dates and the price already on it.
4. Report whether the checklist and the deadlines appeared by
   themselves, and whether you were asked for a cost anywhere. **You
   should not have been** — that panel is Accounts' and Admin's.
5. Leave the test booking in place. **Do not delete it**; tell the owner
   its number so they can decide.

## Still true

**Push notifications are inert.** The server sends them to
`staff/{email}.fcmTokens` and nothing writes those tokens, because no
mobile app exists. Ticking "Push" in the matrix is harmless and does
nothing until an app ships. WhatsApp and the in-app centre both work.

**Do not grant the five IAM roles in OWNER-TODO Task 0a.** Superseded —
the backend is no longer Cloud Functions and those roles fix nothing.

## What to report back

Per task: **done / not done / blocked**, and the number or message the
screen actually showed. Your last report was exactly the right shape.
