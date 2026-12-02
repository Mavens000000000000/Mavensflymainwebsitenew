# Agent 05 — Technical Architecture & System

MavensFLY enterprise audit · 2 December 2026 · written for the owner

**My question:** is the platform built so that it stays correct, safe to change and cheap to run as the business grows?

**Short answer:** The foundation is good and worth keeping. The public site is plain, fast pages. But it was built as a preview and switched to "live" by editing files by hand, and some parts were never connected. Two customer journeys are affected today. Nothing here needs a rewrite. It needs two repairs, a safety net, and then two structural steps.

Every finding below has an ID (A05-01 …). The same findings, with exact file and line references, are in `05-architecture.json`.

---

## The six things that matter most

1. **The Umrah visa form does not send anything (A05-01, Critical).** On the Umrah visa page a customer can upload a passport, see your bank accounts, upload a payment receipt and press Submit. The page then says "Your application is with our team" and shows a reference number. Nothing reaches you. Meanwhile the 19 visa forms that do work cannot be reached, because no page links to them.
2. **"Booking received!" appears before the booking is saved (A05-02, High).** The reference shown first is replaced by a different one when the save finishes. A customer who copies the first number, or closes the page early, holds a number your staff cannot find.
3. **Every price is typed into dozens of files (A05-03, High).** The Economy Umrah price is written 208 times in 45 files. Scripts then overwrite what the page says. A price change done by hand will leave old prices behind.
4. **The staff console no longer controls the website (A05-04, High).** The price, bank-account and content editors in the console change the old site only. The new site ignores them.
5. **Most enquiries never reach the staff console, and the database is open to anyone (A05-05, A05-06, High).** Only online bookings and trip plans are recorded. Public forms write straight into the database with nothing checking them.
6. **There is no safety net (A05-09, A05-10, A05-11, A05-18).** The public site has no automatic checks and no test copy. The staff console's own checks have failed on every push since 2 October. I found no backup of the database.

---

## What I looked at

- All 174 files of the public site, as a system: which scripts each page loads, how much of each page is repeated, and where prices, the phone number, the address and the bank accounts are written.
- All 15 script files of the public site, read in full.
- The path a booking takes: public form → database → server → staff console. I read the database rules, the server code that reacts to new records, and the console code that lists them.
- How both sites are built and published: Docker files, server settings, the publish and rollback instructions, and the full change history of the public site.
- What is left over from the old Flutter website.
- The automatic checks: what exists, and whether they actually pass (GitHub's run history, read-only).
- Seven small tests on the **local copy** of the site only. Nothing was clicked or submitted on the live site. Where a test needed a "save", I used the site's own built-in test switch, so nothing left the browser.

---

## How the system fits together

In plain words, there are five parts.

1. **The public website** (`mavensflytravel.com`). 168 ready-made pages and 6 redirect pages in their own repository (the project's folder of code on GitHub). A small web server (nginx) hands them out. Coolify (the tool on your server that builds and runs things) builds it. Cloudflare (the service in front of the site) sits between visitors and the server. There is no build step: what is in the repository is what is published.
2. **Scripts in the visitor's browser.** Four scripts run on every page (menus, WhatsApp messages, the booking and visa forms). Eleven more "wiring" scripts are on 26 pages only. On the booking, apply-visa and trip-planner pages they write straight into the database from the customer's phone. The Track page asks the API server instead.
3. **The database** (Google Firestore, project `mavensfly`). It holds enquiries, bookings, customer documents, finance and settings. Staff sign in with Google's sign-in service.
4. **The API server** (`api.mavensflytravel.com`, the `server/` folder in this repository). It watches the database. When a new enquiry or booking appears it informs suppliers and staff and keeps a customer-safe copy for the Track page. It also answers the Track page and makes PDFs.
5. **The staff console** (`admin.mavensflytravel.com/admin`). A Flutter app in this repository. It reads and writes the database directly. The same app still contains the whole old public website.

Also still online: three **old copies** of the public site (on the admin address, and on two Firebase addresses).

Who talks to whom: visitor → Cloudflare → public site. Visitor's browser → database (bookings, visa applications, trip plans). Visitor's browser → API (tracking). API ↔ database → suppliers' sheets, WhatsApp, email. Staff → console → database and API.

### The 15 scripts of the public site, one line each

On every page (4 files, 81 KB, about 30 KB as sent):
- `main.js` — menu, enquiry sheet, package list and package details, the booking steps, the bank-accounts box, the contact form. Holds two price tables.
- `group-c.js` — the hotel, flight, group-ticket and transport enquiry forms. They build a WhatsApp message.
- `group-g.js` — the trip planner. Only `/plan` uses it.
- `group-e.js` — the apply-visa steps with the 19-country fee table, the services pages, news, the sign-in preview, and a promo form that is on no page.

On 26 pages only (11 files, 68 KB):
- `mf-staging-config.js`, `mf-production-config.js`, `mf-config.js` — decide by web address which database to use. Production saving is on only for `mavensflytravel.com` and `www.`. Everything else stays dormant.
- `mf-firebase.js` — fetches Google's database library at the moment of submit. Holds the second safety switch for production.
- `mf-booking.js`, `mf-visa.js`, `mf-plan.js` — save a booking, a visa application, a trip plan. `mf-booking.js` holds a third price table.
- `mf-enquiry.js` — would save enquiries, but it is loaded only on pages that have no such form, so it does nothing.
- `mf-attribution.js` — remembers which ad or campaign a visitor came from. Also holds a WhatsApp-click recorder that nothing calls.
- `mf-analytics.js` — tells Google Tag Manager after a successful save.
- `mf-track.js` — asks the API for the status of a request.

How the pieces are layered: a plain "demo" layer (`main.js`, `group-*.js`) shows every screen, including the success screens. The `mf-*` layer was added afterwards to do the real saving, page by page, by hand. Most of what is wrong below comes from the gaps between those two layers.

### What one change costs today (measured)

- A price: up to 45 files and 208 places (Economy Umrah).
- The phone number: 175 files, 2,173 places.
- A menu item: 168 files, 4 places in each.
- A bank account: 20 files.

---

## What is working — keep it

- **Plain static pages.** Fast, simple, and search engines can read them without running scripts. All 167 addresses answer correctly and match the repository exactly. Do not replace this.
- **The shared parts are still identical everywhere.** Header, footer, top bar, enquiry sheet and company details are byte-for-byte the same on all 168 pages. Nothing has drifted yet.
- **No script errors and no broken links or images** on any page.
- **A careful safety switch.** Saving to the real database is only switched on for the two real web addresses. Any other address stays dormant. I confirmed this on the local copy.
- **Light pages.** No heavy framework. The database library is only fetched at the moment a form is submitted, and its version is fixed.
- **A privacy-minded Track page.** It goes through the API, with a limit on lookups and a fixed list of fields it may show.
- **Careful server code.** The server already copies bookings to the tracker, and it is written to be safe to restart without sending things twice.
- **A defensive console.** One malformed record cannot crash the leads screen, and lists are limited to the newest 250.
- **The 600 KB upload limit** keeps every record under the database's size limit.
- **The team knows how to write checks.** This repository has 21 build checks, 81 test files for the app and 76 for the server logic, each explained by the incident that caused it. The skill is there. It needs to be pointed at the public site, and kept passing.
- **No card payments online.** This keeps the system simple and out of card-security rules.

---

## What is wrong (verified)

Effort: S = under 2 hours, M = up to a day, L = 2–5 days.

### Customers are affected today

**A05-01 · Critical · The Umrah visa form saves nothing; the working visa forms are unreachable**
- What happens: on `/visas/saudi-arabia-umrah` (linked from the footer of every page) the "Apply — 3 steps" form takes a WhatsApp number, a passport copy and a bank receipt, then shows a reference and "Your application is with our team". Nothing is sent: no database record, no WhatsApp, no email.
- How I know: I completed the form on the local copy. After the page had loaded, the browser made 0 network requests. The page does not load the saving scripts at all.
- The other half: the 19 `/apply-visa/…` pages do save, but no page on the site links to them.
- Fix: connect this form to the same save the apply-visa pages use, today. Then link each visa page to its apply page so there is one flow. Ask the desk if any customer has quoted a reference nobody could find.
- Effort M. First fix needs no visual approval; the new links do.

**A05-02 · High · "Booking received!" and a reference appear before the booking is saved**
- What happens: the success screen shows at once with one reference. The save runs afterwards (up to about 3 MB of files as text). When it ends, the reference on screen changes to a different one. If the save fails, the success screen is taken away.
- How I know: test on the local copy with a 4-second pretend save: first `…-3261`, then `…-2153`. With a failed save: "Booking received!" first, then "Could not submit". The visa flow does the same.
- Also: a document that fails to upload is ignored silently. And on any address that is not the real site, the page says "Booking received!" and saves nothing.
- Fix: show "Saving your booking…" and confirm only when the database confirms. One reference, never replaced. Say so when a document fails.
- Effort M. Needs your approval of the new "Saving…" screen.

**A05-15 · Medium · Preview leftovers are still live**
- The trip planner tells customers "nothing is saved in this preview" while their name and number are saved to the staff console.
- The booking PDF a customer can download says "Preview copy - not a live booking."
- `/account` has a sign-in form that answers "sign-in is not connected in this preview".
- "Live URL: /about" style labels are visible in the banner of 166 pages.
- Choosing a tour in the booking form changes the address to a page that does not exist (404 on reload).
- Fix: remove these lines and labels. Effort S. Wording changes need your approval.

### Prices and content can go wrong

**A05-03 · High · One price in up to 45 files, and scripts overwrite the page**
- What happens: Economy Umrah (PKR 285,000) is written 208 times in 45 files; on its own page 16 times. Three script files hold the prices again and replace what the page says when it opens.
- How I know: I changed the price to 299,000 in a page as it was delivered (not on disk). The browser title said 299,000. The page, the booking summary and the total still said 285,000.
- Already inconsistent: the Faisalabad page shows PKR 298,000 for Economy and links to a package page that shows PKR 285,000.
- Fix: one small data file for prices; scripts read from it and stop overwriting; an automatic check for stray prices. Effort M. No visible change.

**A05-04 · High · Console editors no longer change the public website**
- What happens: staff can edit packages, prices, bank accounts, tax and discount, required documents, visas and news in the console. The new site reads none of it. Bank accounts are typed into 20 files of the site.
- Risk: a staff member changes a bank account in the console and believes the website shows it.
- Fix now: a clear note on those console screens, and a written procedure for changing a price or bank account. Fix later: A05-22. Effort S. Your decision.

**A05-14 · Medium · A change can take 24 hours to reach visitors**
- What happens: pages are always fetched fresh, but scripts and styles are kept for a day by browsers and by Cloudflare, under names that never change. After a release a visitor can get the new page with yesterday's script. Prices live in those scripts.
- Fix: add a version to script and style addresses at release time; clear Cloudflare's cache automatically. Effort S. No visible change.

### Leads and data

**A05-05 · High · Lead-saving scripts are on only 26 of 168 pages**
- What happens: the hotel, flight, group-ticket and transport forms never reach the staff console, although code to save them exists. The code that records a WhatsApp button press is never called. A visitor who clicks an ad and lands on a package page is later recorded as coming "from the website itself".
- How I know: script list of every page; and a test on the local copy with an ad-style address.
- Fix: one combined script on every page; connect the four forms; remember the ad source everywhere. Effort M. You decide which presses count as leads.

**A05-06 · High · Public forms write straight into the database, unchecked**
- What happens: six database rules say "anyone may create". There is no check on fields or size, no limit per visitor, no server in between. Each new booking also starts supplier and staff notifications.
- Risk: a short script could fill the lists with junk and use up the free daily allowance (20,000 writes a day). Then real bookings fail and the console stops loading until the next day.
- Not tested: I made no write. The security specialist (Agent 17) should set the detailed rules.
- Fix: tighten the rules now; add a bot check; later move writes behind the API (A05-20). Effort M.

**A05-07 · Medium · The customer's phone picks the reference and the time**
- What happens: the reference is the date plus four random digits made in the browser. Nothing checks it is free. The tracker keeps one record per reference and overwrites. The booking's time is the phone's clock.
- Risk: at 10 bookings a day a clash is 0.5% likely per day; at 50 a day, about 13%. A clash shows one customer another customer's package and status. A phone with a badly wrong date makes a booking the server never notices.
- Fix: the server issues the reference and the time. Effort M.

**A05-08 · Medium · Passports and receipts are stored as text inside database records**
- What happens: every booking list the console opens also downloads the receipts. One booking with four files at the limit is about 3.2 MB; the free database holds 1 GiB in total.
- Fix: keep files in file storage and only a link in the record. Effort L. Your decision (may need a paid plan or Google Drive).

### Safety net and operations

**A05-09 · High · The public website has no automatic checks**
- What happens: a change is pushed and published. Nothing tests links, prices or forms first.
- What a simple check would have caught, all live today: a logo address that returns "not found" in the company data of 167 pages; the "Live URL" labels; 64 pages with garbled characters in their sharing tags; 35 real pages missing from the sitemap; the visa form in A05-01.
- Fix: seven checks that run on every change, and publish only when they pass. Effort M.

**A05-10 · High · The console's own checks have failed on every push since 2 October**
- What happens: GitHub's history shows the last 100 runs as 68 failed and 32 cancelled. It stops at a different check each week; today at a one-line spacing rule in one console screen. Everything after the failing check is skipped, including the step that publishes the database's access rules. The console is published anyway.
- Risk: the rules running in production may be older than the file in the repository. I could not read the live rules.
- Fix: get one green run; separate "must block" checks from style checks; publish only after green; compare live rules with the file. Effort M. Needs your Firebase and Coolify accounts.

**A05-11 · High · No test copy, and the instructions describe the old website**
- What happens: the staging address named in the code does not exist. The rollback instructions start with a command that now returns "page not found". This repository's README still says the Flutter app is the public site. The public site's own README is empty. On 28 November, saving to the real database was switched on by 25 separate changes over 12 minutes, a page or two at a time.
- Fix: create a test copy; stamp each release with its version; one change = one release; rewrite the instructions. Effort M. Needs DNS and Coolify access.

**A05-17 · Medium · Nobody is alerted if the website stops working**
- What happens: the only monitor checks the API, not the website. It is set to run every 10 minutes but GitHub actually ran it 1 to 5 times a day.
- Fix: an outside uptime service on four addresses, alerting two people. Effort S. Needs an account.

**A05-18 · High · No backup of the database was found (needs your answer)**
- What I found: no backup or export job in either repository. Several files say the project is on Google's free plan. Google's documentation says scheduled backups need the paid plan.
- What I need from you: the plan, and whether any backup exists. If none, either the paid plan with a small budget alert, or a nightly copy to Google Drive.

**A05-13 · Medium · Everything in the site repository is published**
- What happens: the build copies the whole repository into the public folder. The server configuration can be downloaded from the live site. The staging settings file is sent to visitors and contains a hostname that reveals a server address.
- Fix: publish only a `public` folder; stop sending staging settings to production. Effort S. The security specialist will rate the exposure.

### Leftovers

**A05-12 · Medium · Three old copies of the website are still online**
- What happens: the old Flutter site still answers on the admin address for public pages, and on two Firebase addresses. The console's build still prepares about 145 old pages and still tells a search-engine service about them in the public site's name, with a key file the public site does not have. About 31,000 lines of screens outside the console, and 4,900 lines of search tooling, are still built with it.
- Fix: redirect those addresses to `mavensflytravel.com`; remove the old steps from the console's build. Effort M. Your decision.

**A05-16 · Low · Old-address redirects exist three times**
- What happens: the same six redirects are in the server settings, in six small pages and in an unused file. `/umrah` first sends visitors to an `http://` address. `/umrah/` behaves differently from `/umrah`.
- Fix: one set of rules, straight to `https://`. Effort S.

---

## What I recommend: the target, in small safe steps

Keep the pages static. Change how they are produced and how data comes in. Each step stands on its own and can be stopped after.

**Step 0 — Stop customers being told untrue things (this week).**
A05-01, A05-02, A05-15. *Buys:* every "received" message is true, and every reference exists.

**Step 1 — A safety net (2–3 days).**
A05-09 checks on the public site. A05-10 get the console's checks passing and confirm the live database rules. A05-17 an uptime monitor. A05-18 a backup. *Buys:* mistakes are caught before customers see them, and the data survives an accident.

**Step 2 — A place to rehearse (about a day, plus your accounts).**
A05-11 a test copy, version stamps and written instructions. A05-13 publish only the public folder. A05-14 versioned script addresses. *Buys:* changes can be tried first and undone quickly.

**Step 3 — One source of truth (about a week) — A05-19.**
One data file (packages, prices, visa fees, bank accounts, phone, address) and a few templates produce the same pages as today. The first release must match today's pages byte for byte, so there is no visible change and no risk to search. *Buys:* a price, a phone number or a menu item becomes one edit. The sitemap and script lists are produced automatically.

**Step 4 — One front door for data (about a week) — A05-20.**
A small intake service on the existing API receives bookings, visa applications and enquiries. It checks them, numbers them, stamps the time and stores files properly. Then the database is closed to the public. *Buys:* A05-06, A05-07 and A05-08 are solved together.

**Step 5 — Tidy the estate (2–3 days).**
A05-12 retire the old copies. A05-16 one set of redirects. A05-21 build away from the customer-facing server and fix the web server's version. *Buys:* one website, less to maintain, faster console builds.

**A05-21 · Low · Recommendation.** The repository's documents say the server that answers customers also compiles the staff console for several minutes on each release. I could not see the server, so this is advice, not a measured fault.

---

## Opportunities

- **A05-22 — "Publish to website" button in the console.** After Step 3, the data file can come from the database. Staff edit prices in the console again and press Publish. The site stays static.
- **A05-23 — Online booking for the seven tours.** The booking form and the save already handle tours. Only the seven small pages and a "Book this tour" button are missing. Do this after A05-02.

---

## What I could not check, and what I would need

- **Coolify and Cloudflare settings.** Whether the site publishes on every push, the cache and firewall rules, the server's size. *Need:* read access or screenshots.
- **The Firebase console.** The plan, how full the database is, the rules that are actually live, any backup. *Need:* read access.
- **Which version the API and console are running.** The console's version stamp answers "unknown".
- **Whether bookings appear on the Track page live.** The server code for it exists; I did not call the API or make a test booking.
- **The second staging address** in the settings file. I did not contact it.
- **Google Tag Manager.** What it records on WhatsApp and phone presses is not visible from the code.
- **Real volumes.** Bookings, applications and enquiries per day.
- **The original generator and design notes** for the static site. They are in neither repository.

---

## Questions for the owner

1. Where is the tool that generated the 174 pages (code comments call the folder `production-build`), and the notes it mentions? Who has them?
2. Has any customer quoted an MF-REQ reference that staff could not find, or said they applied for an Umrah visa on the website and heard nothing?
3. Do staff still change prices, bank accounts, visas or news in the console expecting the website to change?
4. Are the Economy prices on the Faisalabad, Multan and Peshawar pages (PKR 295,000–298,000) intended, when the package and booking pages say PKR 285,000?
5. Is the Firebase project on the free plan? Is there any backup, and has a restore ever been tried?
6. Does Coolify publish the public site on every push to main? Is an old staging application still running?
7. Roughly how many online bookings, visa applications and trip plans arrive per day in a busy week?
8. Should a press on a WhatsApp button be recorded as a lead, or only completed forms?
9. May the old copies of the site be redirected to `mavensflytravel.com`?
10. Who can publish each site, and who can do it if that person is away?
11. Do you use any outside uptime-monitoring service today?

---

## Method and sources

- Evidence files used: `INVENTORY.md`, `inventory.json`, `LIVE.md`, `live.json`, `SWEEP.md`, and the screenshot `about--mobile-fold.jpg`.
- My own scripts and outputs are in my scratch folder (`…/scratchpad/agents/05`): `scripts_matrix.py`, `blocks.py`, `head_variants.py`, `ratio.py`, and the local-copy tests `exp1`–`exp7` with their outputs.
- Live checks, all read-only, 2 December 2026: 8 GET requests for version, health, logo, key-file and one booking path on the public and admin hosts.
- Public DNS lookup, 2 December 2026: `https://cloudflare-dns.com/dns-query?name=staging.mavensflytravel.com&type=A` → no such name.
- GitHub Actions run history of both repositories, read-only, 2 December 2026.
- Web research, 2 December 2026:
  - Query "Firestore free quota Spark plan stored data 1 GiB document reads 50,000 per day writes 20,000 per day maximum document size 1 MiB" → https://firebase.google.com/docs/firestore/pricing and https://firebase.google.com/docs/firestore/quotas (free tier 1 GiB, 50,000 reads and 20,000 writes a day; 1 MiB per record).
  - Query "Firestore scheduled backups point-in-time recovery require Blaze pricing plan billing enabled managed export import Spark plan" → https://firebase.google.com/docs/firestore/backups and https://firebase.google.com/docs/firestore/use-pitr (scheduled backups need the paid plan; point-in-time recovery needs billing).
  - AWS public address list https://ip-ranges.amazonaws.com/ip-ranges.json (used only to place the address found in the public staging settings file).
- I changed no file in either repository other than my two output files. I printed no keys, bank numbers or customer data.
