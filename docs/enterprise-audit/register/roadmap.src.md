# MavensFLY Travel & Tours — implementation roadmap

4 December 2026. One roadmap for the whole programme. Finding numbers refer to `AUDIT-REPORT.md`.

## The seven-day plan

This follows the seven days in your brief. Days 1 and 2 are done as far as they can go without you. Days 3 to 7 list what is ready and what each task is waiting for.

Nothing goes to the live site without your say-so, and no ranking is promised. Seven days is enough to publish repairs and have Google re-read key pages. It is not enough to move positions.

### Day 1 — Audit and report (In progress)

Know everything that is on the site and everything that is wrong with it, from evidence.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Completed | Inventory of every page, form, button, script and connection: 168 pages in 25 families (`WEBSITE-INVENTORY.md`). |  |  |
| Completed | Evidence pack: live server checks, 34 speed tests, every page opened at two widths, screenshots. |  |  |
| Completed | Twenty specialist audits (20 of 20 reports in). |  |  |
| In progress | Independent re-check of every specialist report (16 of 20 done). |  |  |
| Completed | One consolidated report: {{count:masters}} findings from {{count:issues}} issues. |  |  |

### Day 2 — Priorities and design approval (Completed)

Agree what comes first, and approve every visible change from screenshots before it is built for real.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Completed | Priorities set: {{count:Critical}} critical and {{count:High}} high-priority findings. |  |  |
| Completed | Approval pack published: six visible bug fixes and five design proposals, each shown today beside proposed. |  |  |
| Completed | Your decisions of 3 December: everything in the approval pack approved (B1 as Option A), and the go-ahead to change the live site. |  |  |

### Day 3 — Core technical fixes (Partly done)

Repair what is broken without changing how the site looks.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Deployed | Invisible fixes: security headers, redirects, forms kept out of Google, sitemap, fonts, picture loading. |  | {{A17-01, A07-03, A07-06, A07-05, A07-09, A07-14, A06-03, A06-07, A05-13, A07-04, A07-19}} |
| Deployed | Five small repairs: Copy buttons on the visa application pages, the booking form’s Package list, visa links on 15 destination guides, six old addresses, and +92 numbers on four enquiry forms. |  | {{AQC-03, AQC-04, A08-91, A13-14, A03-16}} |
| Deployed | Six visible bug fixes, A1 to A6. A6 is the honest sending state on the booking and visa forms: “Sending…” until the record is saved, “received” only then, a plain warning if it stalls, and the reason beside the Submit button if it fails. | Needs you: one real test booking on the live site, to prove the sending state against the real database. | {{A01-01, A07-12, A15-09, A06-06, A05-02}} |
| Deployed | Email field on the 19 visa forms and the sign-in page: accepts an address with a dot before the @. Found in the release review. |  | {{AQC-95}} |
| Not started | Uploads: shrink photos in the browser so phone pictures fit, and refuse a wrong kind of file when it is chosen, not after Submit. |  | {{A15-08, AQC-01}} |
| Not started | Form repairs with nothing new to look at: keep “Continue on WhatsApp” on screen, stop the jump to the top after “Continue”, show the missing error messages. |  | {{A16-01, A03-12, A03-09}} |
| Not started | Staff console: open PDF receipts, and repair the lead panel that fails on leads from the new site. | A console change: built and tested on a branch first. | {{A17-05, A18-07}} |
| Blocked | Database rules that let a stranger set staff-only fields on a new record. | Blocked: you asked that database rules are not changed without approval. Needs your explicit go-ahead, then a test away from the live database. | {{A17-03}} |
| Blocked | A backup of the customer database. | Needs your Firebase account and a decision on the plan. | {{A05-18}} |

### Day 4 — Approved design (Completed)

Build exactly what you approved, nothing else.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Deployed | B1 · Home page first screen, Option A as you chose. |  | {{A04-01}} |
| Deployed | B2 · Menus and footer that reach every section. |  | {{A07-01}} |
| Deployed | B3 · Proof strip and package cards. |  | {{A04-15}} |
| Deployed | B4 · Tours on phones. |  | {{A03-21}} |
| Deployed | B5 · Visa cards that open the country page. |  | {{A03-05}} |
| Completed | Built on a branch from the approved prototype, checked by independent reviewers in three rounds, final screenshots in the approval pack. |  |  |
| Deployed | Released on 3 December after your go-ahead: fixes first, then the design, then the repairs, each verified on the live site. |  |  |
| Deployed | Second design round: seven design proposals (C1 to C7) and one speed proposal (S1), each built on its own copy of the site and checked by an independent reviewer, approved by you on 3 December in the [round 2 pack](https://claude.ai/artifact/1Y4wdpsywc8uATzXGkWbUj), combined on one copy, checked in three rounds and live since 4 December (release 4). |  |  |

### Day 5 — Search, answers and content (Not started)

Correct the facts customers and search engines read. Almost every task here needs a fact from you.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Not started | Year and season: 2027 in titles and headings; the Hajj page corrected after its deadline passed. | Needs you: what the Hajj page should say now. | {{A08-03, A14-11, A08-04}} |
| Not started | Policy pages: final wording in place of the placeholder notices, with real refund amounts. | Needs you: the real refund, payment and privacy terms. | {{A01-08, A14-02, A17-06}} |
| Not started | One price per visa with a “checked on” date; the UK government fee corrected to what gov.uk lists. | Needs you: confirm each fee. | {{A19-07, A09-04, A14-01, A09-05}} |
| Not started | Direct answers: the short answer at the top of all 26 guides; the mahram question answered once, the same everywhere. | Needs you: the rule you want stated, with its official source. | {{A09-01, A09-02}} |
| Not started | Hidden business data: city pages stop declaring separate agencies; map point and hours added; FAQ data matches what the page shows. |  | {{A13-03, A13-06, A07-10}} |
| Blocked | Search Console: read it, resubmit the sitemap, ask Google to re-read ten key pages. | Needs your Google account. | {{A12-01, A12-09}} |
| Blocked | Merging pages that compete with each other: Umrah durations, Umrah visa, city agency pages, services pages. | Blocked until Search Console shows which addresses already get clicks. | {{A08-06, A08-08, A08-07, A08-10}} |
| Not started | Google Business Profile: confirm it exists and complete the checklist. | Needs your Google account. | {{A13-10}} |

### Day 6 — Speed and quality control (In progress)

Make phones on slow data see the page sooner, and prove nothing broke.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Partly done | Lighter photographs in the right sizes and formats; lighter logo files. | Live since 4 December (S1 in design round 2): AVIF copies of 10 photographs, a phone-size Kaaba banner and lossless WebP logos. Still open: right-sized photographs (all except the Kaaba banner are one size) and logos, the old JPEG banner on 34 pages (32 where a script sets the picture; /hotels and /transport, whose photographs have no lighter file). | {{A06-01, A06-04}} |
| Not started | Longer caching with versioned file names, so returning visitors load nothing twice. |  | {{A06-08}} |
| Deployed | Phone layout repairs: booking form wider than the screen, form text that makes iPhones zoom. | Live since 4 December (C6 in design round 2), checked in Chromium, not yet on a real phone. One list keeps 15 px text, so iPhones may still zoom into it: the visa forms’ duration list, where 16 px cut the price’s last digit. | {{A03-13, A16-04}} |
| Deployed | Footer text touching the edge of the phone screen: the new footer keeps at least 16 px clear of both edges (release 2). |  | {{A04-05}} |
| Not started | A 20-minute release checklist built from the 62 scripted checks. |  | {{AQC-07}} |
| Completed | Speed measured again on the same pages with the same settings, before and after: on the live site after the releases of 3 December and again after design round 2 on 4 December. |  |  |

### Day 7 — Review and release (In progress)

Release only what you approved, and only if no critical problem is open.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Completed | Final regression before each release: every page before and after, forms on a local copy, no new error (four releases, 3 and 4 December). |  |  |
| Deployed | Released in order, each after your go-ahead: the invisible fixes and bug fixes, the design and the repairs on 3 December, then design round 2 on 4 December. |  |  |
| Partly done | After release: live server check, sitemap resubmitted, key pages re-read, first week of counting watched. | The live check was done after every release. The rest needs your Google account. |  |
| Not started | Final report with before-and-after figures. |  |  |

## The next 30 days

After the first week the work moves from repair to growth. Each block rests on the one before it.

### Week 2 · See what is happening

Count every enquiry and every visit before spending on anything else.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Not started | Connect Tag Manager to Google Analytics; count WhatsApp taps, call taps and saved forms. One tag, no duplicates. | Needs your Google account. | {{A18-01}} |
| Not started | Save every enquiry form to the staff console with where the visitor came from. | Needs your decision: it adds records to the live database. | {{A15-03, A15-05, A18-05}} |
| Not started | Read Search Console every week and act on what it reports. |  | {{A12-01}} |
| Not started | Read the visitor and real-speed figures Cloudflare already holds. | Needs your Cloudflare account. | {{A18-11}} |

### Week 3 · Put proof beside the claims

Customers choosing an agent compare licences, reviews and hotels before they message anyone.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Not started | The register and number behind “Government Registered”, and one approved statement of who the company is, used everywhere. | Needs you: the facts. | {{A02-02, A10-01}} |
| Not started | Ask real customers for Google reviews; show them on the site once they exist. Never written by us. |  | {{A13-09}} |
| Not started | Real hotels, distances, room prices and dated departures on the package pages. | Needs you: the facts. | {{A19-01, A19-11}} |
| Not started | Real photographs of the office and team; pictures of the right place on every page. |  | {{A04-07, A08-12}} |

### Week 4 · Content that answers

Fix facts first, then the pages that sell this season, then the rest.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Not started | Ramadan 2027 pages first, with one booking message and clear instalment terms. |  | {{A01-04, A14-14}} |
| Not started | Guides: a named author, a date, official sources, and lists and tables that can be quoted. |  | {{A10-02, A10-03, A10-04}} |
| Not started | One page of brand rules and one page of writing rules. |  | {{A02-11, A14-13}} |
| Not started | New pages only where the service is real: 21-day Umrah, group departure dates, four visa countries that have a form and no page. | Needs you: confirm each service and its facts. | {{A08-18}} |
| Not started | Five key pages in Urdu, properly translated. |  | {{A19-12}} |

### Week 5 · Make it safe to run

So a mistake cannot reach customers and a failure cannot lose their data.

| Status | Task | Waiting for | Findings |
|---|---|---|---|
| Not started | A staging copy of the site and the console, and written release and roll-back steps for the new site. |  | {{A05-11}} |
| Not started | Repair the console’s automatic checks; add checks to the public site. | Confirmed on 3 December. A one-line repair is ready on a branch, but a passing run also publishes the database rules, so it waits for your decision on database rules. | {{A05-10, A05-09}} |
| Not started | One place for each price, feeding every page that shows it. |  | {{A05-03, A05-04}} |
| Not started | Take down the three old copies of the website. | Needs your Firebase and hosting accounts. | {{A05-12}} |
| Not started | Stop others sending email in your name (DMARC), and get an alert when the site or a form stops working. |  | {{A17-08, A05-17}} |
| Completed | Staff console redesign (your separate brief), step 1: every admin screen audited (369 screens, dialogs and panels; 855 problems). Nothing in the console was changed. |  |  |
| In progress | Staff console redesign, step 2: the screen-by-screen plan, 65 small batches, on its own [approval page](https://claude.ai/artifact/AvXvaLayDQX7zn1w4ZEbjv), approved by you on 3 December. The batches are built and checked on a working branch, away from the live console; none goes live before the database-rules comparison and your approval of each release. |  |  |
