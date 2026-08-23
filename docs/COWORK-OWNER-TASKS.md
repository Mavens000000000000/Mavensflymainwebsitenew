# The owner's outstanding tasks, written for an assistant — round 2

Round 1 was run and reported. Three tasks came back **done** (tax repair,
supplier list, tour prices/pages), two were **blocked** by a permission
guard in the assistant's own session, and six failed because **the brief
described screens that only exist in unmerged pull request #207**. That
was the brief's fault, not the assistant's.

This version fixes it. Everything in PART 1 exists on the LIVE console
today. PART 2 is explicitly deferred — do not attempt it.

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
   what you actually saw.** You did exactly that last time and it was
   the right call.

## Already done — do NOT repeat

- **Tax posting repair** — "Nothing to repair. 0 invoices." Closed.
- **Supplier list move** — no banner, 4 vendors. Closed.
- **Tour prices** — the site's figures are correct (Baku 240,000 / 5
  days; 4 Countries 475,000 / 10 days). Google's listing is the stale
  one. Closed.
- **The five package pages** — all five load real content. Closed.

## Where things actually live (this is what went wrong last time)

| You looked for | It is actually |
|---|---|
| Sheet migration, Booking Data, Vendor pipeline, on **Google Sheets** | The sidebar's **Google Sheets** is ONLY the campaign lead-import connector. Everything to do with vendor sheets and the Gateway lives in **Procurement Desk**. |
| **Settings → WhatsApp & Push Notifications** | Does not exist. There is **Twilio / WhatsApp Setup** in the sidebar, and **Vendor pipeline** inside Procurement Desk's settings. |
| **Apply department defaults** on User Management | Correct screen — but the button only appears when some account has NO permission map at all. All four are configured, so it is hidden on purpose. Edit a user instead; the permission chips are in that dialog. |

---

# PART 1 — do these today

## 1 · Gateway script → v23 (5 min) · everything else waits on this

Last time this was refused five times by *"Permission for this action was
denied by the Claude Code auto mode classifier."* That is a guard in your
session, not in MavensFly. Try in this order and report which one worked:

- **a.** Re-run this task in a session where you can approve browser
  actions manually (auto mode off), and approve the Apps Script save.
- **b.** If it refuses again, **stop and hand step c to the owner.** Do
  not keep retrying.
- **c.** *For the owner, 2 minutes:* open the master sheet →
  **Extensions → Apps Script** → select all → delete → paste the whole of
  `tool/sheets/mavensfly-gateway.gs` from branch
  `claude/homepage-travel-redesign-lceb3b` → **Deploy → Manage
  deployments → pencil → Version: New version → Deploy** (same
  deployment, so the URL does not change).

**Verify either way:** open the `/exec` URL. It must answer
`"version": 23`. It currently answers `21`. Report the number you see.

Nothing breaks while it stays at 21 — the new actions simply are not
there.

## 2 · Give the desks "Cancel bookings" (5 min)

This permission already exists on the live console.

1. **User Management** → click a user → **Edit**.
2. In the permission chips, find the **BOOKINGS** group and tick
   **Cancel bookings**. Save.
3. Do it for the Sales, Umrah, Tours, Visas, Hotels and Ticketing people.
   **Leave Transport and Group Tickets without it.**
4. **Report** which of the four users you changed, and paste back the
   BOOKINGS chips you saw so the owner knows what each person now holds.

## 3 · Fix the three WhatsApp numbers (5 min) · REPORT, DO NOT GUESS

From your own last report: only **Miss Ufaq (+923046905791)** is verified.

- **Sohaib — 03174398143** is in local format and will never send. It
  should be **+923174398143**. Fix the FORMAT only, and only if the
  digits after the leading 0 match exactly. Do not mark it verified.
- **Asif Anjum — +923025430342** — format is fine, just unverified.
- **Areeba — no number.** Leave blank. Ask the owner for it.

**Never verify a number you have not confirmed belongs to that person.**
Report the final state of all four.

## 4 · Read back the Vendor pipeline settings (5 min) · READ ONLY

**Procurement Desk** → the settings button → **Vendor pipeline**. Change
nothing. Report the state of each of these:

- Stop sending anything at all (master switch) — on or off?
- The Sheet Gateway URL and shared token — set, or empty?
- **Email the customer when a rate is approved** — expected OFF. Confirm,
  and **do not turn it on**; it would email the customer the supplier's
  raw rate.
- Quiet hours — the two times, in Pakistan time.
- How many suppliers one request may reach.

## 5 · Tell us what Procurement Desk actually shows (5 min)

You reported "zero sheets, including ZZ staging", which does not match
what we expect. Open **Procurement Desk → Vendors** and report, per
vendor: the name, whether a **Sheet link** is filled in, and whether a
**Sheet endpoint URL (…/exec)** is filled in. A screenshot of the list is
enough. This decides whether task 6 has anything to do at all.

## 6 · Vendor sheets — only if task 5 found any (5 min each)

Needs task 1 done first. Start with **ZZ staging and nothing else**, and
report before touching a second sheet.

1. Sheet → **Extensions → Apps Script** → replace everything with
   `tool/sheets/mavensfly-sheet-endpoint.gs` → **Deploy → Manage
   deployments → pencil → New version → Deploy**.
2. Back in the vendor's dialog press **Verify layout**. Report what it
   says.
3. Then **Plan migration (dry run)** — this writes nothing. Report the
   number it plans to change, and **STOP**. Do not apply it.

---

# PART 2 — NOT YET. Do not attempt these.

These screens are in pull request #207, which is still a draft and is not
on the live site. Attempting them will waste your time exactly as it did
last round.

- The **Confirmed Booking Data** sheet (Booking Data → Create the booking
  sheet)
- The **Event & channel matrix** for notifications
- **Apply department defaults** including the new booking permissions
- WhatsApp templates for the new booking events (booking confirmed,
  booking cancelled, deadline about to pass, task overdue)

When the owner says #207 has shipped, ask for the round-3 brief.

## Two things NOBODY should do

- **Do not merge pull request #207.** It is a draft awaiting the owner.
- **Do not grant the five IAM roles in OWNER-TODO Task 0a.** Superseded —
  the backend is no longer Cloud Functions and those roles fix nothing.

## One thing that cannot be done at all yet

**Push notifications are inert.** The server sends them to
`staff/{email}.fcmTokens` and nothing writes those tokens, because no
mobile app exists. WhatsApp and the in-app centre both work today.

## What to report back

Per task: **done / not done / blocked**, and the number or message the
screen actually showed. Your last report was exactly the right shape —
same again.
