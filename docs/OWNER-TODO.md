# Your To-Do List — MavensFly (owner tasks only)

_The site, SSL, 125 SEO pages, sitemap, GA4 code and IndexNow are all live. This file is the things **that need your logins or your judgement** — I can't do them for you. Do them in order. Task 0 is a security job and should not wait; the rest is ≈ 1–2 hours, then weekly upkeep._

Quick links to the detail docs: [SEO plan](SEO-PLAN.md) · [Backlinks kit](BACKLINKS.md) · [How the site is deployed](COOLIFY-DEPLOY.md)

---

## ⬛ Task 0a — SUPERSEDED. Do not do this. (0 minutes)

> **No longer applies as of the Coolify migration.** The backend stopped
> being Cloud Functions and became a plain Node service on the Coolify
> box (`server/`), precisely because deploying functions needs the Blaze
> plan. `deploy.yml` now ships Hosting and Firestore rules only — both
> work on Spark — and it deploys no functions at all, so the five IAM
> roles below fix nothing. Granting a deploy account Cloud Functions
> Admin and Artifact Registry Administrator for a pipeline that never
> touches either is permission it does not need.
>
> Kept here rather than deleted so the history reads straight. The
> original text follows.

**(Historical) This is why the Procurement Desk did not work.**

Your deploy pipeline has run 193 times and reported success every time.
It has been deploying the website and the security rules correctly — and
**failing to deploy the Cloud Functions on every single run**, silently,
because that one step was marked "ignore errors".

The whole procurement engine lives in those functions. So:

- no supplier has ever been sent a request, by sheet or by WhatsApp
- no vendor quote has ever been read back
- no staff notification has ever been delivered
- the customer tracker's phone lookup has never worked

The code is there and is tested. It has simply never been switched on.

The error, from the build log, is one line and it is **not** the Blaze
plan and **not** anything in the code:

> `Permission denied to get service [runtimeconfig.googleapis.com]` — 403

The account that deploys cannot check whether Google's APIs are enabled.
It needs five roles.

**Do this:**

1. Open **console.cloud.google.com/iam-admin/iam?project=mavensfly**
2. Find the service account the deploy uses — its email is printed in
   every build log under "Show deploy identity".
3. Click the pencil → **+ ADD ANOTHER ROLE**, and add all five:
   - Service Usage Consumer
   - Cloud Functions Admin
   - Service Account User
   - Artifact Registry Administrator
   - Cloud Build Editor
4. **Save.**
5. GitHub → **Actions** → "Deploy to Firebase" → **Re-run all jobs**.

The build now **fails loudly** if this is still wrong, and prints these
same instructions — so you will never again see a green tick over a
pipeline that is not running.

You also need the project on the **Blaze** plan: the functions make
outbound calls to Google Sheets and Twilio, which the free plan blocks.

**Once the re-run is green**, walk through
[`PROCUREMENT_ACCEPTANCE.md`](PROCUREMENT_ACCEPTANCE.md) — twenty minutes,
one test request, and at the end of it you will know the pipeline works
rather than being told it does. Do it before you point a real customer at
any of this.

---

## ✅ Task 0 — Turn off the eleven test logins — DONE 2026-08-12

While the customer portal was being built, eleven test accounts were created so
the login, booking and tracking screens could be checked end to end. They all
end in **@mavensfly.dev** and they **all share one password**, which is written
down in this repository (file since deleted).

The portal is live. Those logins work right now, on the real site.

The code is in a private repository, which is not the same thing as those
accounts being safe — anyone who is ever given access to the code, now or in
future, has eleven working logins to your customer portal.

**What to do:**

1. Go to **console.firebase.google.com** → the MavensFly project → **Authentication** → **Users**.
2. Search for `mavensfly.dev`.
3. For each account: the ⋮ menu on the right → **Delete account**.
   (If you would rather keep them for future testing, choose **Disable account**
   instead — but then change the password on each one first.)
4. DONE (2026-08-12): all eleven accounts deleted, staff documents disabled,
   and `docs/TESTING_CREDENTIALS.md` removed from the repository.
   from the repository.

I cannot do this one for you: it needs your Firebase login, which I do not have
and should not have.

---

## ✅ Task 0b — Re-submit the sitemap (2 minutes)

Every page title on the site was rewritten, and 22 pages that Google could not
previously reach are now linked and crawlable. Google will find them eventually
on its own; re-submitting makes it days instead of weeks.

1. **search.google.com/search-console** → pick **mavensflytravel.com**.
2. Left menu → **Sitemaps**.
3. In "Add a new sitemap" type `sitemap.xml` → **Submit**.
   (If it is already listed, that is fine — submitting again re-triggers the crawl.)

---

## ✅ Task 1 — Turn on GA4 conversions (2 minutes)
The website already sends 4 signals to Google Analytics every time a visitor acts. You just flip them to "conversion" so you can see how many leads your traffic makes.

1. Go to **analytics.google.com** → pick the **MavensFly** property.
2. Bottom-left **Admin** (gear) → **Key events** → **New key event**.
3. Type each of these, one at a time, and Create:
   - `whatsapp_click`
   - `phone_call`
   - `generate_lead`
   - `booking_submit`
4. To check it works: open **mavensflytravel.com**, tap a WhatsApp button, then in GA4 open its Reports menu and choose Realtime — you'll see it appear within seconds.

---

## ✅ Task 2 — Finish your Google Business Profile (15 minutes + weekly)
Your profile already exists (5★, verified). It just needs a description, regular posts, and more reviews. Search **"Mavens FLY Travel And Tours"** on Google while logged in as `mavensflytravelandtours@gmail.com` → the **"Your business on Google"** box appears.

**a) Add the description** — click **Edit profile → About** → paste:
> MavensFly Travel & Tours is a licensed Lahore-based travel agency serving pilgrims and travellers across Pakistan. We specialise in Umrah packages (economy to VIP), Umrah & Hajj visa processing, and international tours to Baku, Turkey, Dubai, Malaysia, Thailand and the Maldives. We also handle visit-visa assistance for 15+ countries (UAE, Turkey, UK, Schengen and more), plus flights, Makkah/Madinah hotels and transport. Departures from Lahore, Karachi, Islamabad and all major cities. Transparent pricing, WhatsApp support, honest guidance. Where Devotion Meets Destination.

**b) Post once a week** — click **Posts → Add update** → paste one of these each week (rotate):
- 🕋 Umrah Packages 2026 from Pakistan — Economy from PKR 285,000. Nusuk visa, return flights, Makkah & Madinah hotels, transfers & guided Ziyarat included. 👉 mavensflytravel.com/umrah-packages · WhatsApp +92 325 7359610
- 🌍 Visit-visa assistance — Dubai, Turkey, UK, Schengen, Malaysia, Thailand & more. Honest file prep, fees & refusal-reason guidance. 👉 mavensflytravel.com/visas
- ✈️ Azerbaijan / Baku tour from PKR 240,000 (visa assistance included) — plus Turkey, Dubai, Maldives, Malaysia & Thailand packages. 👉 mavensflytravel.com/tours
- 🌙 Ramadan Umrah 2027 — book early, fills fast. 👉 mavensflytravel.com/ramadan-umrah-packages-2027  _(start posting this from ~November)_

**c) Get reviews** — click **"Ask for reviews"** to copy your review link; send it on WhatsApp to every customer after their trip. You have 4 — aim for 20+. Reply to every review.

**d) Add photos** — 10+ real photos (office, team, Kaaba/Madinah, tour groups). Photos strongly boost local ranking + clicks.

---

## ✅ Task 3 — List the business on the top directories (30–45 minutes)
These build your "local trust" signals. Use your **exact business details** identically on each (copy-paste, don't retype):

> **Name:** MavensFly Travel And Tours (Pvt) Ltd
> **Address:** 3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770
> **Phone:** +92 325 7359610  ·  **Website:** https://mavensflytravel.com
> **Category:** Travel agency

Do these **top 5 first** (the rest are in [BACKLINKS.md](BACKLINKS.md)):
- [ ] **Bing Places** — bingplaces.com (can import straight from your Google profile)
- [ ] **Apple Business Connect** — businessconnect.apple.com (shows you on Apple Maps/Siri)
- [ ] **BusinessList.pk** — businesslist.pk (the biggest Pakistani directory)
- [ ] **Trustpilot** — business.trustpilot.com (collect reviews outside Google too)
- [ ] **Tripadvisor** — tripadvisor.com/Owners (list as a Travel Agency; search first so you don't make a duplicate)

⛔ **Do NOT** pay anyone for "500 backlinks" or bulk directory submissions — Google penalises that. Slow and genuine wins.

---

## ✅ Task 4 — Bing Webmaster Tools (5 minutes, optional but easy)
- Go to **bing.com/webmasters** → **Import from Google Search Console** (one click, since GSC is already set up). This gets you on Bing/Copilot too. Your sitemap comes across automatically.

---

## 🟡 Task 5 — After the next deploy: move the supplier list across (1 minute)

Only needed once, and only after the next code deploy.

Your suppliers used to live under the name `hotelVendors` — a name from
when the desk only did hotels. The same suppliers now also handle
transport, tickets and ground handling, so the list is simply called
**vendors**.

1. Open **Procurement Desk → Vendors**.
2. If a gold banner says "*N supplier(s) still in the old list*", press
   **Move them across**.
3. That's it. It tells you how many moved.

**Nothing is deleted.** The old list stays exactly as it is, so if
anything looks wrong the originals are still there. Pressing the button
twice is safe — it skips anyone already moved rather than overwriting
them.

**If you deploy and forget:** requests keep reaching your suppliers
anyway. The server falls back to the old list until you press it. You
just won't see them on the Vendors screen, and edits you make there won't
be the ones being used — so press it when you see the banner.

---

## 🟡 Task 6 — Re-paste the sheet script for each vendor (5 min per sheet)

Only needed for sheets you set up **before** this update, and only once
each.

Quotes now come back from your suppliers automatically, every 15 minutes,
without anyone opening the admin. The script in each vendor's sheet has to
be the new version for that to work — the old one could only be written
to, not read.

For each vendor sheet (and your own master sheet):

1. Open the sheet → **Extensions → Apps Script**
2. Select everything, delete it, paste `tool/sheets/mavensfly-sheet-endpoint.gs`
3. Put your **Sheet token** back into `SHARED_TOKEN` at the top (the same
   one as Admin → Integrations)
4. **Deploy → Manage deployments** → the pencil icon → *Version:* **New
   version** → **Deploy**

**Keep the same deployment** (step 4 edits the existing one) so the URL
does not change and nothing needs re-pasting into the vendor record.

You do not have to guess which sheets still need this: Admin →
Procurement → Vendors shows the reason against any vendor it could not
read, and for these it says *"running the older, write-only script —
re-paste and redeploy"*.

---

## 🟡 Task 7 — Decide whether customers get emailed (2 minutes)

When your desk approves a supplier's rate, MavensFly can email the
customer straight away with their reference, dates and the rate — no
extra service, no monthly bill. It sends from your own master sheet's
Google account.

**It is switched off.** Nothing is sent until you turn it on:

1. **Procurement Desk → settings button → Vendor pipeline**
2. Turn on **"Email the customer when a rate is approved"** → **Save**

Only requests that carry an email address are emailed, once each. The
customer is never told which supplier was chosen or what that supplier
charged.

The same screen has **"Chase suppliers who do not reply"** and the hours
to wait — 24 and 72 by default. It only chases suppliers the request
actually reached, only until they answer, and never more than 40
messages in one hour.

**Check this first.** Approving a quote publishes the *selling* price —
the supplier's rate with your margin applied, from
**Procurement Desk → Settings → Margins** — to the customer's tracker,
and that is the figure the email quotes. **Set final rate** on the
request overrides it. With no margin rule set, the selling price equals
the supplier's rate and the comparison flags it, so set the margin
before approving anything real.

You will also need Task 6 done on your master sheet (the newer script has
the emailing in it).

---

## 🟡 Task 8 — Confirm two tour prices, and check five pages exist

**a) Two packages were advertised on Google differently from how the site
sells them.** I have made Google match the site, because the page a
customer lands on is the product — but please confirm the site is the one
that is right:

| Package | The site sells | Google was told |
|---|---|---|
| Azerbaijan / Baku | **PKR 240,000**, 5 days, meals not included | PKR 185,000, 6 days, "daily breakfast" |
| 4 Countries Tour | **PKR 475,000**, 10 days, Sri Lanka · Thailand · Indonesia · Malaysia | PKR 565,000, 12 days, "4 Countries **Europe** Tour" |

Anyone searching for a Europe tour was being shown a result for a Europe
tour you do not sell, and landing on a Southeast Asia holiday. Anyone
clicking the Baku result saw a price 30% higher than the one advertised.

If the site's figures are out of date, change them in **Admin → Packages**
and tell me, and I will bring the Google side with them.

**b) Five packages are prerendered for Google but are not in the built-in
sample list:** Turkey, Dubai, Maldives, Malaysia, Thailand. That is fine
*if* they exist in **Admin → Packages** — but if any is missing, its
Google result leads to an empty page. Please open each and check:

- mavensflytravel.com/package/turkey-tour
- mavensflytravel.com/package/dubai-tour
- mavensflytravel.com/package/maldives-honeymoon
- mavensflytravel.com/package/malaysia-tour
- mavensflytravel.com/package/thailand-tour

From now on the build refuses to ship if the two ever disagree again.

---

## 🟡 Task 9 — Hajj and Visa: add the departure-date column (5 minutes)

**Deployed 21 August 2026. Until you do this, Hajj and Visa requests
reach your suppliers with no travel date on the row.**

Hajj requests carried a *season* ("2027") and visa requests carried an
*urgency* ("urgent"). Neither is a date, so neither service had one at
all — they dropped out of every date sort, every reminder and every
deadline view, and the supplier saw no departure. For a visa this is the
sharper of the two, because the deadline **is** the travel date: the form
asked how urgent it was without ever asking by when.

The desk now collects it. Your sheets need one new column each to
receive it:

1. Open the **Gateway** Apps Script (the central one, not a vendor
   sheet): **Extensions → Apps Script**.
2. Select everything, delete it, paste `tool/sheets/mavensfly-gateway.gs`.
3. **Deploy → Manage deployments** → pencil icon → *Version:* **New
   version** → **Deploy**. Keep the same deployment so the URL does not
   change.
4. In the admin, run the **sheet migration** action. It adds *"Travel
   dates"* to the Hajj tab and *"Travel date"* to the Visas tab.

You can confirm it took: the Gateway health check reports **version 28**
(it was 21). Deploying once covers Task 9 **and** Task 11 below — they
are the same paste of the same file.

**Also in this paste (v28): one writer at a time, and phone numbers
stay phone numbers.** Two deliveries could repaint the same vendor tab
at once, and one of them was reported as failed although its row was
written; the script now takes a lock around every write. And the
**Phone** column on the Central Leads and Confirmed Booking Data
registers was being stored as a number — *03001234567* showed as
*3001234567* — so it is text from now on. Rows written before this keep
the shortened figure; the real number is on the request in the admin.
Nothing to re-run.

**Also in this paste (v27): the customer's own words reach every
supplier.** All eight public forms end with *"anything else we should
know"*, and only the Hotels tab had a **Special requests** column to
receive the answer — so on every other service the one field where a
customer says what they actually want reached nobody. It is on all eight
tabs now. Run **Verify layout** on each vendor sheet (below) to add it.

**And in this paste (v26): infants on an Umrah request.** The public
Umrah form has asked *"Infants (under 2)"* since it was written and the
Umrah tab had no column for the answer, so it reached nobody — every
supplier has been quoting Umrah packages as though the party had no
infants. An infant needs a visa and a transport seat even without a bed.
After deploying, run **Verify layout** on each vendor sheet — every one,
not only the Umrah ones, since Special requests is on all eight tabs. It is additive: nothing is renamed, nothing is
deleted, and existing rows keep every value they have.

**About the booking register's Tours tab.** v24 added it to a list
inside the script, which fixed nothing until the script was pasted in
again — and the live register still had nine tabs and no *Tours* while
tour bookings were landing on the Services tab. From v25 the tab list is
sent **with the request** by the server, derived from the one service
registry, so adding a service adds its tab on the next refresh with no
re-deploy of this file. To repair the existing sheet now: admin →
**Procurement Desk → Booking Data → Repair & repaint** (the button opens
a dialog titled *Confirmed Booking Data*). It adds
what is missing, renames nothing, deletes nothing and touches no booking
data, and it names any tab it added.

**If you deploy and forget:** nothing breaks and nothing is lost from the
existing columns. The row still arrives — it just arrives without the new
cell, because the script places every value by its **column heading**
rather than by position. A missing heading costs that one value and
cannot shift the rest of the row sideways.

**This is a different script from Task 6.** Task 6 is the *vendor sheet*
script (`mavensfly-sheet-endpoint.gs`); this is the *Gateway*
(`mavensfly-gateway.gs`). Doing one does not do the other.

---

## 🟡 Task 11 — Create the Confirmed Booking Data sheet (3 minutes)

**Deployed 22 August 2026. Until you do this, the Booking CRM keeps
every confirmed booking perfectly — it just does not appear in a
spreadsheet.**

Nothing is lost while this is undone. The CRM is the record; the sheet
is a mirror of it, and any booking made before you connect it is written
into the sheet the first time it changes afterwards (and the heal pass
catches the rest within a few minutes).

1. Deploy the Gateway script exactly as Task 9 describes — it is the
   same file and the same paste, so if you have already done Task 9
   since 22 August, skip to step 2.
2. In the admin: **Google Sheets → Confirmed Booking Data → Create the
   booking sheet**. It appears in *MavensFLY Procurement* in your Drive,
   beside the Central Leads register.
3. That is all. Bookings start arriving as they are created and edited.

**What you get.** A *Bookings* tab with one row per booking — status,
customer, department, travel dates, money, margin, overdue work,
vouchers issued and the refund position. A *Services* tab with one row
per leg, because an Umrah booking is a flight, two hotels and a visa. A
*Dashboard* tab whose figures are live formulas, and per-service tabs
(Air Tickets, Hotels, Visas, Umrah, Transport) that are filtered views
of the Services tab rather than copies.

**One row per booking, always.** A booking edited forty times is forty
writes and one row. The script has no "append" action at all, so no
retry, re-sync or double-save can produce a duplicate.

**This sheet carries your customers' names and phone numbers.** Like the
Central Leads register, it must never be shared with a supplier. The
Gateway refuses to write booking rows into any other spreadsheet.

**Typing in it.** The one column you own is *Internal Remarks* — the CRM
never writes it and never overwrites it. Everything else is rewritten
the next time that booking changes, so a correction typed there is lost;
make it in the console instead. Google will warn you when you edit one
of those cells.

---

## 🟡 Task 13 — Who may CANCEL a booking (3 minutes)

**Deployed 22 August 2026. Do this after the next deploy or only you
will be able to cancel a booking.**

Cancelling is not an edit. It ends a customer's arrangement and decides
what they are owed back, so it now takes its own permission —
`bookings.cancel` — in the console **and** in the database rules. Until
today that permission existed and was checked nowhere, which meant
anybody who could correct a room type could also end the booking.

Every desk that can edit bookings is *supposed* to have it, and the
built-in department defaults now include it. But an account whose
permissions you have already saved by hand keeps exactly what you saved
— and none of those saved sets contain `bookings.cancel`, because
nothing used it.

So, once: **Admin → Users**, and either

- press **Apply department defaults** for the desks that should have it
  (Sales, Umrah, Tours, Visas, Hotels, Ticketing), or
- tick **bookings.cancel** for the individual people you want to trust
  with it.

Transport and Group Tickets are read-only on bookings by default and
correctly get neither.

**How to tell it worked:** open any confirmed booking as that user. The
red *Cancel booking* button appears only for someone who holds the
permission. If they press it without it, the database refuses the write
as well — the hidden button is not the enforcement.

---

## 🟡 Task 12 — Notifications: check who gets what (10 minutes)

**Deployed 22 August 2026. Nothing is broken until you do this — but
some things that used to WhatsApp everybody now do not, on purpose.**

Every notification used to go out on WhatsApp AND push, to the whole
department and to you, whatever it was — including "lead status
changed". That is the fastest way to teach a team to ignore the phone,
and then the message that actually mattered is ignored with the rest.

Each event now has its own setting. **Admin → Settings → WhatsApp & Push
Notifications → Event & channel matrix.** Every row is one event: who it
reaches, how loud it is, and whether it may use WhatsApp and push.

**What changed by default.** These still WhatsApp: a new lead, a new
request, a supplier quote, a supplier booking, a booking confirmed, a
booking cancelled, a payment received, an overdue task, and a deadline
about to pass. These are now in-app and push only: lead status changes,
sheet imports, invoices created, quotations created, follow-ups,
assignments. **Anything can be switched back on in the matrix** — one
tick, saved instantly, no deploy.

**Three things worth knowing:**

1. **Your staff can turn a channel DOWN, never UP.** Each person has
   "My notifications" behind the bell icon. They can stop WhatsApp for
   an event; they cannot start one you have switched off. The in-app
   notification centre always receives everything, so nothing is ever
   lost — only the interruption changes.
2. **A staff member with an unverified mobile gets no WhatsApp at all.**
   Verify numbers under **Admin → Users** (there is a "verified" switch
   beside the number). This is deliberate: a WhatsApp to an unproven
   number is a customer's details sent to a stranger.
3. **Quiet hours now apply to your team, not only to suppliers.** Set
   them in **Procurement Desk → Settings → Vendor pipeline** (the
   quiet-hours fields there govern both). Messages held
   overnight are delivered when the window ends — except URGENT ones,
   which go straight through. Today only one event is urgent: a booking
   deadline about to pass. A ticketing time limit expiring at 4am
   cancels a confirmed sale in silence, and that is worth a phone
   ringing.

**Two things still need YOU, and cannot be done from the code:**

- **WhatsApp templates for the new events.** Twilio only delivers a
  template Meta has approved, outside a 24-hour reply window. The new
  booking events (deadline, cancelled, confirmed, overdue task) reuse
  the general template today; if you want their own wording, add them
  under **Admin → WhatsApp Templates** and submit for approval the same
  way the vendor templates were done.
- **Push notifications need a mobile app, and there is not one yet.**
  The server sends FCM to `staff/{email}.fcmTokens`, and nothing writes
  those tokens because no Android or iOS build exists. Everything marked
  "Push" in the matrix is therefore inert until an app ships. WhatsApp
  and the in-app centre both work today. This is stated plainly here
  rather than left to be discovered.

---

## 🔴 Task 10 — Move the tax out of your sales figures (5 minutes)

**Deployed 21 August 2026. Your revenue is currently reported HIGHER than
it really is, by every rupee of tax you have ever charged.**

When an invoice charges tax, that money is a government fee you collect
and owe onward — it was never your income. The old posting credited the
whole invoice total, tax included, to **Sales**. So:

- revenue, department-wise profit and the P&L all read high;
- nothing on the balance sheet showed what you owe onward — the
  **Taxes Payable** account existed from day one and had never once been
  used.

New invoices already post the two separately. This repairs the older
ones:

1. Open **Accounts & Finance** (use **Switch department** in the side
   menu if you are in Sales & Operations), then **Tax & Charges**, and
   scroll to **Tax posting repair**.
2. Press **Check what would change**. *Nothing is written yet.* It shows
   how many invoices are affected, how much moves out of Sales, and the
   breakdown per department.
3. **Read that number.** If it is not roughly the tax you expect to have
   charged, stop and tell me rather than pressing on.
4. Press **Re-post them**.

**Your customers are not affected at all.** Every customer still owes
exactly what they owed — no balance, statement, invoice or ageing figure
changes by a rupee. Only the account the money was credited to moves.

**Nothing is deleted**, and pressing it twice is safe: the second run
finds everything already correct and writes nothing. It also tells you
what it deliberately left alone and why — a cancelled invoice, for
instance, is skipped, because re-posting one would undo a cancellation
somebody meant.

---

## 🟡 Task 14 — Lower-case old customer emails, once (2 minutes)

**Why.** Until the fix in PR #217, every public form saved a customer's
email exactly as typed — capitals and all. The My Account hub (and the
security rule behind it) matches on the lower-case form, because that is
how Firebase stores a signed-in address. So a customer who typed
`Bilal@Example.com` on the booking form, then signed in and confirmed
their email, saw an empty hub and was told they had no bookings. New
forms lower-case on the way in now; this repairs the records already
saved.

**What it does.** Only the `email` field, only where it has capitals or
stray spaces, only on requests, bookings and inquiries. It deletes
nothing and adds nothing. It is a DRY RUN unless you add `--apply`, and
the dry run prints every record it would change — before and after.

**Do this on the server (the Coolify host), where the API's credentials
already are:**

1. `cd server && npm ci`
2. `node ../tool/backfill/lowercase-emails.mjs` — read the list it prints.
   Expect a handful; each line is `collection/id "As@Typed.com" → "as@typed.com"`.
3. If the list looks right: `node ../tool/backfill/lowercase-emails.mjs --apply`
4. It ends with `N written`. Run step 2 again — it should now say
   `0 carry a mixed-case email`.

Nothing else in the system calls this; it is yours to run once.

## 🟡 Task 15 — Coolify: one API container at a time (1 minute)

Every safety guard inside the API — the one that stops a notification
going out twice, the one that stops a double-click starting two sheet
migrations, the vendor-sheet pull clock — lives in the memory of **one**
running copy of the server. Coolify's default *rolling update* starts
the new copy, waits for it to pass its health check, and only **then**
stops the old one — so for 30–60 seconds on every deploy **two copies
run side by side**, both watching Firestore, both running the
background jobs.

1. Coolify → the **API** application → **General** → **Advanced**.
2. Turn on **Consistent Container Names**.
3. Save. The next deploy stops the old copy *before* starting the new
   one (about one second of API downtime — the public site is static
   and unaffected).

`docs/COOLIFY-DEPLOY.md` Step 11 explains it.

## 🤝 Handing this list to an assistant

[`COWORK-OWNER-TASKS.md`](COWORK-OWNER-TASKS.md) is this same list
rewritten as a brief you can paste to Cowork, or to anyone with your
browser sessions. It carries the house rules (never delete anything in
Drive or Firestore, never share a sheet by link, test only against ZZ
and only to +92 325 7359610), puts the tasks in dependency order, and
says which two decisions must come back to you rather than being made:
the tax re-post, and whether customers get emailed a supplier's rate.

---

## 🔁 Ongoing (light, weekly)
- 1 Google Business Profile post/week (Task 2b).
- Ask every booked customer for a Google review.
- Work down the [BACKLINKS.md](BACKLINKS.md) list — a few per week.
- Once a month, glance at **GSC → Performance** (are clicks growing?) and **GA4 → Conversions**.

## What's already done for you (no action needed)
Site live on your server with HTTPS · 125 pages Google can read (incl. Lahore/Karachi/Islamabad Umrah pages, Schengen visa pages, Ramadan page) · sitemap submitted to Google · top pages sent for indexing · Bing/Yandex pinged (IndexNow) · GA4 tracking code live · Business Profile confirmed. Rankings build over **3–6 months** as the tasks above accumulate — weeks 1–4 are about Google *finding* everything (already in motion).

## Ticketing department — credentials that arm the new channels (2026-08-12)

The code for all three is deployed and tested; each channel stays
cleanly OFF (with named status, never a fake success) until its
credential exists.

> **UPDATE (same day):** SMTP and the Anthropic key can now be entered
> directly in **Admin → Email & AI Setup** (write-only vault, like
> Twilio) — no Coolify, no redeploy; the server picks vault changes up
> within 30 seconds and the screen shows the live /healthz answer.
> The Coolify environment variables below still work and remain the
> fallback when the vault is empty.

The environment-variable route: **Coolify → mavensfly-api →
Environment Variables**, then Redeploy:

1. **Official email identity** (ticketing@mavensflytravel.com via
   Hostinger SMTP):
   - `SMTP_HOST` = `smtp.hostinger.com`
   - `SMTP_PORT` = `465`
   - `SMTP_USER` = `ticketing@mavensflytravel.com`
   - `SMTP_PASS` = the mailbox password (hPanel → Emails → Mailboxes)
   - `MAIL_FROM_NAME` = `MavensFly Travel & Tours` (optional)
   Until set, quotation emails fall back to the Gateway's Google
   account (Apps Script v8, MailApp — which itself still needs the
   one-time "Send email as you" authorization in the Apps Script
   editor). `/healthz` shows `email: smtp` once armed.

2. **AI ticket-screenshot extraction**:
   - `ANTHROPIC_API_KEY` = an Anthropic API key (console.anthropic.com)
   - `ANTHROPIC_MODEL` = optional override (default `claude-sonnet-5`)
   Until set, every screenshot quote is flagged AI OFF / needs manual
   review on the desk — nothing is lost, nothing is invented.
   `/healthz` shows `aiExtraction: configured` once armed.

3. **Customer WhatsApp** (Twilio): credentials are already configured
   via Admin → Twilio / WhatsApp Setup, but live sends have been
   answering HTTP 400 — that is Twilio/Meta's side, not the code:
   the WhatsApp sender (or the message template) needs approval in
   the Twilio console (Messaging → Senders → WhatsApp). Until then
   every attempt is recorded on the request (WHATSAPP FAILED pill,
   Retry button) rather than silently dropped.

## Vendor WhatsApp templates — registering the approved SIDs (2026-08-13)

Business-initiated WhatsApps (a NEW request pushed to a supplier who has
not messaged us in 24h) only deliver as Meta-APPROVED templates. The
plumbing is live and database-driven; what remains is pasting the SIDs:

1. Twilio Console → **Content Template Builder** → create one template
   per service/event you want (at minimum a "new request" template).
   Build the body on the standard variables:
   `{{1}}` request number · `{{2}}` service · `{{3}}` requirement lines.
   Submit for WhatsApp approval (Meta usually answers in minutes-hours).
2. Once approved, copy the template's **Content SID** (starts `HX`).
3. Admin → **Vendor WA Templates** → Register template → paste the SID,
   pick the service + event, save. The "coverage" banner on that screen
   shows which services still fall back to free-form text.
4. Press the **send-test** icon on the row — the template arrives on the
   CEO WhatsApp exactly as a vendor would see it.

Until a service has a registered template it keeps the old free-form
send (delivers only inside a 24h session). A DISABLED template blocks
sends for its service with a visible error — re-enable or delete it.
