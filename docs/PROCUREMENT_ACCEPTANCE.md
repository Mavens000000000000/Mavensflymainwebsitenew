# Proving the Procurement Desk actually works — on the live system

The automated rig in `tool/rules/e2e.test.mjs` drives one request through
every stage of this pipeline and asserts 39 things about it. What it
cannot prove is that the **deployed** system does the same, because it
runs against a fake database and three fake supplier sheets on
`localhost`.

This is the same journey, run against production, by hand, once. It takes
about twenty minutes and it is the difference between "the code is
correct" and "it works".

> **Before you start, confirm the backend is up.** The fan-out and the
> pull run on the Coolify API service (`server/`), not on Cloud
> Functions — Task 0a in `OWNER-TODO.md` is superseded; do not grant
> those IAM roles. `https://api.mavensflytravel.com/healthz` must answer
> `ok:true`, and Procurement Desk → Settings → Vendor pipeline must hold
> a *Sheet Gateway URL*. Without either, every check below fails at
> step 2 for that one reason. You would be diagnosing a plumbing fault
> in a house with no water supply.

Use a real service you can cancel, and your own phone number. Nothing
here needs a customer.

---

## Before you start

| Thing | Where | What it should say |
|---|---|---|
| Suppliers configured | Admin → Procurement Desk → **VENDORS** | At least three suppliers for the service you are about to test, each with a Gateway sheet (**Create sheet** on the record), the service ticked under *Supplies which services?*, and **Active vendor** and **Include in auto fan-out** on |
| WhatsApp configured | Admin → **Twilio / WhatsApp Setup** | SID, token and from-number present |
| Sending switched on | Admin → **Procurement Desk** → **Settings** → *Vendor pipeline* | **WhatsApp vendors on a new request** — on |
| Chasing switched on | same panel | **Chase suppliers who do not reply** — on. The hours box below it reads e.g. `24, 72`; set it to `1, 2` for this run so you do not wait a day, then put it back |
| Customer email | same panel | **Email the customer when a rate is approved** — **off** for this run. You are about to approve a test request and you do not want it emailing anybody |

The last four are super-admin screens.

---

## 1. The request gets an identity the moment it is made

**Do:** open the public website — not the admin — and submit a request
exactly as a customer would. Real phone number, your own email.

**You should see:** a reference in the form `MF-REQ-260810-4821` on the
confirmation, and the same request appear under Admin → Procurement Desk
→ **REQUESTS** with status **New**.

**If the reference is missing or reads differently on the two screens,**
stop here. Everything downstream matches on that string.

---

## 2. Every approved supplier for that service receives it

This is the step that has never run in production.

**You should see, within about a minute:**

- **In each supplier's sheet** — a new row carrying the reference,
  the dates, the destination and the requirement.
- **On each supplier's WhatsApp** — a message carrying the *same*
  reference.
- **In your own master sheet** — one row, for your records.
- Admin → Procurement Desk → **DELIVERY** — under *Recent distributions*,
  the request listed with one line per supplier, each reading `ok`.
  *Supplier health* above it should show none unconfigured.

**Now read one of those supplier rows carefully.** It must contain **no
customer name, no phone number, no email address, and no city that is the
customer's rather than the destination**. If you can work out who the
customer is from what the supplier received, that is a leak — report it
and stop.

**If DELIVERY shows the request but the supplier lines read anything
other than `ok`,** the line carries the Gateway's own answer:
`forbidden_sheet` (the sheet is outside `MavensFLY Procurement/Vendors`
and not allow-listed), `unauthorized` (token mismatch — rotate it from
the Vendor pipeline panel), `unknown_tab` (the vendor's sheet has no tab
for that service — press **Sync tabs** on the vendor record), or
`pii_in_payload`. Fix it on the vendor record and press **Send to
vendors** on the request. If every supplier fails the same way, it is the
Gateway deployment — URL, token, or not deployed with *Who has access:
Anyone* — not the vendors.

**If DELIVERY is empty,** the fan-out did not run. Check
`https://api.mavensflytravel.com/healthz`, then Procurement Desk →
**Diagnostics** (the *Sheet Gateway* row), then the API container's logs
in Coolify. IAM roles have nothing to do with it.

---

## 3. Suppliers answer, and nobody sees anybody else

**Do:** in **two** of the supplier sheets — not all of them — fill in
*Available* and the rate columns (*Adult rate* at least) and tick
**Submitted**; the pull collects only ticked rows. Paste a screenshot
into the *Attachment link* cell of one (Insert → Image → in cell). Leave
the third supplier's sheet untouched.

**You should see, within the pull interval** (Procurement Desk →
Settings → Vendor pipeline → *Pull frequency*; default 5 minutes):

- Both quotes on the request in the desk, each against the right
  supplier's name.
- The request status now **Some vendors have replied** — *not* "quotations
  received". One supplier still owes you an answer and the system knows
  it.
- The screenshot copied into your own Google Drive, in the single
  folder **MavensFLY Procurement → Attachments**, named
  `<reference> - <tab> screenshot.png`. (A link typed into the cell is
  kept as the supplier's link and not copied; the per-request folder
  tree belongs to the legacy per-sheet script.)

**Open the third supplier's sheet.** It must show the request row and
nothing about the other two — no rate, no name, no hint that anybody has
quoted. Do the same for the other two sheets.

**If the status jumped straight to "Quotations received" while one
supplier is still silent,** that supplier will never be chased. Report it.

---

## 4. The silent supplier gets chased, and only them

**You should see,** once the first threshold has passed: a WhatsApp
reminder to the **third** supplier only.

The sweep runs hourly, so with the box set to `1, 2` this arrives
somewhere between one and two hours after the request went out — not on
the hour exactly. Nothing is wrong if it has not appeared after ninety
minutes; something is wrong if it has not appeared after three hours.

The two who answered must receive nothing. A supplier who is reminded
about a request they answered yesterday starts muting you, and a muted
supplier is worse than a slow one.

---

## 5. The margin is yours and stays yours

**Do:** open Procurement Desk → **Settings** → **Margins** and set a
default margin — fixed or percentage — then open the request and look at
the comparison. There is no margin field on the request itself; margins
are a rule in `settings/margins` (default, per service, per supplier).

**You should see:** for each quote, the supplier's cost, your margin, and
the selling rate, as three separate figures. The cheapest is *not*
pre-selected for you.

**Then check the supplier sheets again.** None of them may contain the
selling price or the margin. They know their own cost and nothing else.

---

## 6. Nothing reaches the customer until you say so

**Do:** reject one quotation, with a reason.

**You should see:** the reason stored against that quote, and **no
message of any kind** to the customer. Check the tracker on the public
site with the phone number you used: it must still show the request as in
progress, with no rate.

**Do now:** approve the other one.

**You should see:** the tracker showing your **selling** price. Never the
supplier's cost, never the margin, never the supplier's name. If you
turned customer email on, the email says the same and no more.

**If the tracker or the email shows the cost,** stop and report it. A
customer who learns the wholesale rate does not accept the retail one.

---

## 7. The customer can find their own request and nobody else's

**Do:** on the public tracker, enter the reference. Then clear it and
enter just the phone number.

**You should see:** the same request both ways.

**Then enter a phone number that is not yours.** It must find nothing —
not an error, not a partial match, nothing.

---

## When you are done

- Cancel the test request in the desk.
- Delete the test rows from the supplier sheets.
- Put the reminder timings back to `24, 72`.
- Turn customer email to whatever you actually want it to be.

If every step above did what it says, the pipeline is operational: a real
customer request reaches every relevant supplier by sheet and by
WhatsApp, comes back, is priced by you, and reaches the customer only
after you have approved it — with your margin invisible at both ends.

If any step did not, write down **which number** and what you saw. Each
one fails for a small number of specific reasons, and the number narrows
it immediately.
