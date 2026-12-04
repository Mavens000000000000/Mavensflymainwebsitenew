"""The Chief Auditor's hand-written content: verdict, priorities, roadmap, status,
decisions, search plan. One source for both the Markdown report and the
phone-readable page, so the two cannot disagree.

Markup understood by both renderers: **bold**, `code`, [text](https://...),
{{A08-01}} (printed as the master finding that issue was merged into) and
{{count:masters}} style live counts. Write for a non-technical owner reading on
a phone: plain words, short sentences, the most important thing first.
"""
import json
import os

_REG = os.environ.get("MF_AUDIT_REG") or os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "docs", "enterprise-audit", "register"))
_AGENTS = json.load(open(os.path.join(_REG, "agents.json"), encoding="utf-8"))
_CLUSTERS = json.load(open(os.path.join(_REG, "clusters.json"), encoding="utf-8"))
_FIXED = [c.get("fix_status") or "" for c in _CLUSTERS if (c.get("fix_status") or "").lower().startswith("fixed")]
FIXED_3DEC = sum(1 for s in _FIXED if "3 December" in s)
FIXED_4DEC = sum(1 for s in _FIXED if "4 December" in s)
N_AGENTS = len(_AGENTS)
N_RECHECKED = sum(1 for a in _AGENTS if a.get("verified_by_skeptic"))
ALL_IN = N_AGENTS >= 20
ALL_RECHECKED = ALL_IN and N_RECHECKED == N_AGENTS

PACK = "https://claude.ai/artifact/P3Wg7BS51LYBVf4t9tD3um"
PACK2 = "https://claude.ai/artifact/1Y4wdpsywc8uATzXGkWbUj"
CONSOLE = "https://claude.ai/artifact/AvXvaLayDQX7zn1w4ZEbjv"
DATE = "4 December 2026"
PAGES_AUDITED = 168
INTRO = ("One report for the whole public website: what was checked, what is wrong, what is already repaired and what needs you. "
         "**Everything you approved for the website is live:** the invisible fixes, the bug fixes A1 to A6, the design B1 to B5 and the repairs since 3 December "
         "2026, and the second design round (C1 to C7, the lighter photographs S1, four small repairs and a phone hint) since 4 December. Each "
         "step was checked on the live site, file by file. What waits for you: a real test booking, the open questions of the staff console "
         "redesign, and the facts under Your decisions (see Status).")

# ---------------------------------------------------------------------------- summary
VERDICT = [
    "The website is well built and honestly written. It is not yet doing its job, which is to bring you enquiries you can see and follow up.",
    "Three things stand in the way. **Most enquiries leave no trace:** several forms save nothing, WhatsApp and call taps are counted nowhere, and the "
    "tracking container on every page is empty ({{A15-03, A15-05, A18-01}}). **Customers cannot find what is already written:** the menus reach 7 of "
    "the 168 pages ({{A07-01}}). **Google has not been read:** the site appeared in none of 24 test searches, and the last recorded look at Search "
    "Console was on 16 November, before the new site replaced the old one ({{A08-16, A12-01}}).",
    "One finding is critical. The Umrah visa card on `/visas/saudi-arabia-umrah` takes a passport copy and a bank receipt, shows a reference number "
    "and saves nothing ({{A01-01}}). You approved the repair as item A1 and it has been live since 3 December.",
    "None of this needs a rebuild. Pages are complete before any script runs, nothing shifts on a phone, there is no broken link on 168 pages and the "
    "three core Umrah prices agree everywhere. The work is to connect the forms and the counting, correct what customers can see is unfinished, and "
    "put proof beside the claims the site makes.",
]

TOP = [
    {"title": "A visa form that saves nothing",
     "text": "Critical. A customer can pay, upload a passport and believe they have applied while your team receives nothing. Repaired and tested; "
             "approved by you as A1 and live since 3 December.",
     "refs": ["A01-01"]},
    {"title": "Booking and visa forms say “received” too early",
     "text": "“Booking received!” and a reference appear before anything is saved. If the save fails or the connection stalls, nobody is told. "
             "That part is repaired, approved by you as A6 and live since 3 December. Still open: the same forms refuse photos over 600 KB, tick "
             "files of the wrong kind, and accept PDF receipts the staff console cannot open.",
     "refs": ["A05-02", "A15-08", "AQC-01", "A17-05"]},
    {"title": "Enquiries that are never saved or counted",
     "text": "The hotel, flight, group-ticket, transport and contact forms, and the Enquire panel on every page, keep nothing unless the visitor "
             "presses Send in WhatsApp. No visit, WhatsApp tap or call tap is counted, so you cannot see where customers come from.",
     "refs": ["A15-03", "A15-05", "A18-01"]},
    {"title": "Customers cannot find most of the site",
     "text": "Before 3 December the menus and footer reached 7 pages, and 88 pages, including Hajj, flights, hotels and all four policies, could not "
             "be reached from the home page. On the visa page, 19 of 20 country cards opened WhatsApp instead of the country page that shows the fee. "
             "B2 and B5, live since 3 December, link every section and each visa card to its country page, so 111 of the 168 pages could be "
             "reached from the home page; since 4 December, when the new Umrah packages page (C2) links the 12 city pages, 135 can.",
     "refs": ["A07-01", "A03-05", "A03-15"]},
    {"title": "Customers can see that the site is unfinished or out of date",
     "text": "Builder’s notes on 166 pages (repaired: A3 and A4, live since 3 December). All four policy pages open with a notice that their wording is a placeholder. "
             "37 titles still say 2026. The Hajj page urges registration before a deadline that passed on 30 November. 11 visa pages give two prices for "
             "one visa, the UK page quotes a government fee that is out of date, and the Umrah visa pages answer the mahram question both ways.",
     "refs": ["A15-09", "A01-08", "A08-03", "A08-04", "A19-07", "A14-01", "A09-02"]},
    {"title": "Claims with no proof beside them",
     "text": "“Government Registered” is on every page with no register or number named. “Since 2014” and “10K+ travellers” stand unproven. The "
             "reviews page is empty while all ten rival sites compared show reviews or a rating. Only you can supply the proof; nothing may be invented.",
     "refs": ["A02-02", "A13-09"]},
    {"title": "Google and Google Maps have not been read",
     "text": "Nobody knows which pages Google holds today or where the site ranks, and the Business Profile could not be checked from outside. "
             "Both need your Google account. Until then every ranking statement would be a guess, so this report makes none.",
     "refs": ["A12-01", "A08-16", "A13-10"]},
    {"title": "Risks behind the scenes",
     "text": "The database rules let a stranger set fields only staff should set. No backup of the customer database was found. The staff console’s "
             "automatic checks have failed on every change since 2 October. Prices are typed by hand into up to 45 files, the console’s price "
             "editor no longer changes the website, and campaign pages made in the console show “Page not found” on the public site.",
     "refs": ["A17-03", "A05-18", "A05-10", "A05-03", "A05-04", "A05-91"]},
    {"title": "Phones on slow data wait for the main picture",
     "text": "Before the releases the main picture arrived in 3.9 to 7.0 seconds on a simulated slow phone, against a target of 2.5. Measured again "
             "on the live site after the releases of 3 December, it arrived in 2.2 to 3.7 seconds, and 9 of the 16 pages tested met the target. The 7 "
             "that did not opened with the heaviest photographs (the home photograph alone was 323 KB). Lighter versions of the same photographs "
             "went live on 4 December (S1 in design round 2). Measured again on the live site that afternoon, the main picture arrives in 1.8 to 2.6 "
             "seconds and 12 of the 16 pages meet the target (on the Hajj page the largest thing on the first screen is now its introduction text); "
             "the 4 that do not (the home page, the Umrah packages page, the booking form and the Ihram guide) miss it by 0.01 to 0.12 seconds.",
     "refs": ["A06-03", "A06-01"]},
]

KEEP = [
    "Every page is finished HTML before any script runs, so Google, AI tools and slow phones all receive the whole page.",
    "Nothing jumps while a page loads: layout shift measured 0 on all 168 pages on a phone.",
    "No broken link on 168 pages and no script error in normal use.",
    "Every page has its own title and description, names its official address and carries structured data.",
    "The three core Umrah prices are the same on every page, and prices are stated up front.",
    "Plain, honest writing on the Umrah, payment and guide pages, including the line that the office is in Lahore on the city pages.",
    "298 question-and-answer rows on 74 pages: a lot of answer material is already written.",
    "The trip planner, the three booking pages and the 19 visa application forms are wired to save into your staff console.",
    "Accessibility scored 98 to 100 in the lab on all 16 pages tested.",
    "Tag Manager is installed once on every page and two clean events already fire after a real save. They need connecting, not rebuilding.",
]

DONE_INTRO = (f"On 3 December you approved everything in the [approval pack]({PACK}) and gave the go-ahead to change the live site. It went "
              f"out the same day in four steps, each compared with the reviewed release on the live site, file by file, before the next: a server "
              f"rule at 11:32 Lahore time, the fixes at 11:37, the design at 12:01 and the repairs at 12:04. The site stayed up throughout. "
              f"That evening you approved the second design round in the [round 2 pack]({PACK2}), and on 4 December you gave the go-live: it went "
              f"live at 5:29 pm Lahore time and was checked on the live site in the same way.")
DONE = [
    {"title": "Invisible technical fixes", "status": "Deployed",
     "text": "Live since 3 December (release 1). Eight commits covering eleven findings a visitor cannot see: security headers, one-step redirects, forms kept out of Google again, a "
             "correct sitemap, fonts served by your own site, the top picture loaded first. Every page was compared before and after at phone and "
             "desktop width: 334 of 336 views identical, the other 2 a repaired “&amp;”."},
    {"title": "Six bugs visitors can see (A1 to A6)", "status": "Deployed",
     "text": "Live since 3 December (release 1). One more fault was found and fixed in review: a booking that was saved could be reported as not "
             "sent if the visit counter failed, and a second press saved a duplicate. The six: the Umrah visa form that saves nothing; visa countries and guides listed twice; the “Live URL” note on 166 pages and a breadcrumb that "
             "could not be tapped; builder’s notes inside customer text; “Book now” removed from the three Umrah package cards by a script; and "
             "booking and visa forms that said “received” before anything was saved."},
    {"title": "Five small repairs", "status": "Deployed",
     "text": "Approved and live since 3 December (release 3). The 228 “Copy” buttons beside the bank details on the 19 visa application pages (0 worked, now all 228 do); the booking form’s "
             "Package list, which pointed the address bar at a page that does not exist; visa links on 15 destination guides that opened the wrong "
             "page; six old addresses that answered “Page not found”; and four enquiry forms that refused a number typed as +92."},
    {"title": "The approved design (B1 to B5)", "status": "Deployed",
     "text": "Live since 3 December (release 2); B1 as Option A. Home page first screen, menus and footer, proof strip and package cards, tours on "
             "phones, visa cards that link to the country pages, built on all 168 pages. Independent reviewers found a real fault in my prototype: "
             "the longer phone menu could not be scrolled on short screens, so WhatsApp and Call could not be reached. That and several smaller "
             "slips are corrected. On the approved screen sizes the built pages match the approved pictures pixel for pixel."},
    {"title": "Email addresses on the visa forms", "status": "Deployed",
     "text": "Found in the release review: all 19 visa application forms and the sign-in page refused an address with a dot before the @, such as "
             "first.last@gmail.com. Repaired, tested with 24 cases, approved by you and live since 3 December (release 3)."},
    {"title": "A dated note on the Hajj page", "status": "Deployed",
     "text": "One line saying the 30 November deadline has passed, approved by you and live since 3 December (release 3). The page’s own text "
             "about the deadline is unchanged and still needs the facts from you."},
    {"title": "Design round 2 (C1 to C7 and S1)", "status": "Deployed",
     "text": "Approved by you on 3 December and live since 4 December (release 4): shorter inner-page banners with one clear button where it "
             "helps: mostly WhatsApp (‘Get a quote on WhatsApp’, ‘Apply on WhatsApp’ or ‘WhatsApp us’), ‘Start your application’ on the visa "
             "application pages and the Umrah visa page, and on six pages a button to the page’s own form (C1); the Umrah packages page with the "
             "three packages first (C2); WhatsApp and Call in one tap on phones (C3); easier reading on laptops (C4); price tables that fit a "
             "phone (C5); forms that fit the screen at every width checked, with 16 px fields so iPhones should no longer zoom, except one list "
             "on the visa forms (C6); package pages with the price where you look first (C7); and lighter files for 10 of the 12 photographs and both "
             "logos, where no script sets the picture (S1). The "
             "combined build went through three rounds of independent release checks. On the live site afterwards, all 186 changed files that "
             "visitors load were identical to the checked build, and the new server settings were in effect."},
    {"title": "Four small repairs and the phone hint", "status": "Deployed",
     "text": "Live since 4 December (release 4): the Copy label after a double tap, no “Copied” when nothing was copied, a stricter email "
             "check, and the “&amp;” in the Short Umrah page’s WhatsApp message; and on the four quick enquiry forms the hint "
             "“03xx xxxxxxx or +92 3xx xxxxxxx”, as on the booking form."},
]

LIMITS_INTRO = "I say what I could not see instead of guessing. Each of these needs access or facts only you hold."
LIMITS = [
    "**Google Search Console, Analytics, Business Profile, Ads, Bing and Clarity.** No account is connected to this session, so no ranking, click, "
    "visitor or indexing figure in this report comes from Google.",
    "**Real-visitor speed.** Google’s field data could not be retrieved and the Cloudflare dashboard was not open to me. Every speed figure is a lab "
    "test run from a cloud server, not a phone in Pakistan.",
    "**Search volumes and keyword difficulty.** Not reliably available without a paid tool or Search Console. None is quoted.",
    "**A real save into the database.** Submitting on the live site would create real records, and no staging site exists. Saving was tested on a "
    "local copy with the site’s own test switch.",
    "**Real phones.** Camera uploads, the iPhone keyboard and the hand-off to WhatsApp were tested in an emulated phone browser only.",
    "**Whether the site’s claims are true.** Registration, founding year, customer numbers, fees and visa rules are claims on the website. I verified "
    "none and invented none.",
    "**Cloudflare, Coolify and Firebase settings.** Read from the code and from outside only.",
    "**Parts 5, 6 and 7 of your master command** were not in the message I received: it went from Part 4 to Part 8. If they hold requirements, "
    "send them and I will fold them in.",
]

METHOD = [
    "First an evidence pack: every page listed with its title, links, forms and structured data; every address fetched from the live server; 34 speed "
    "tests on 16 live pages; all 168 pages opened in a real browser at phone and desktop width; a screenshot of every first screen.",
    "Twenty specialists then audited one area each from that evidence and from the source code. Each finding had to quote the file and line it rests "
    "on, and a checker rejected any report whose quotations were not really in the files.",
    "A second, independent reviewer then tried to disprove each specialist’s findings. {{count:rechecked}} of the {{count:agents}} reports have been "
    "through that re-check. Each finding says whether it has been.",
    "As Chief Auditor I merged the {{count:issues}} issues that survived into {{count:masters}} findings, one per cause, set each priority and "
    "rejected or downgraded recommendations that were fashionable, unproven or outside the rules you set.",
    "Nothing was clicked or submitted on the live site, no test touched the database, and no file of the live site was changed.",
]

FINDINGS_INTRO = "Each finding has one cause and one fix. Open one to see the evidence, the fix, the effort and whether it needs your approval."

# ---------------------------------------------------------------------------- roadmap
ROADMAP_INTRO = [
    "This follows the seven days in your brief. Days 1 and 2 are done as far as they can go without you. Days 3 to 7 list what is ready and what "
    "each task is waiting for.",
    "Nothing goes to the live site without your say-so, and no ranking is promised. Seven days is enough to publish repairs and have Google re-read "
    "key pages. It is not enough to move positions.",
]
ROADMAP = [
    {"day": 1, "title": "Audit and report", "status": "Completed" if ALL_RECHECKED else "In progress",
     "goal": "Know everything that is on the site and everything that is wrong with it, from evidence.",
     "tasks": [
         {"status": "Completed", "text": "Inventory of every page, form, button, script and connection: 168 pages in 25 families (`WEBSITE-INVENTORY.md`)."},
         {"status": "Completed", "text": "Evidence pack: live server checks, 34 speed tests, every page opened at two widths, screenshots."},
         {"status": "Completed" if ALL_IN else "In progress", "text": f"Twenty specialist audits ({N_AGENTS} of 20 reports in)."},
         {"status": "Completed" if ALL_RECHECKED else "In progress",
          "text": f"Independent re-check of every specialist report ({N_RECHECKED} of {N_AGENTS} done)."},
         {"status": "Completed", "text": "One consolidated report: {{count:masters}} findings from {{count:issues}} issues."},
     ]},
    {"day": 2, "title": "Priorities and design approval", "status": "Completed",
     "goal": "Agree what comes first, and approve every visible change from screenshots before it is built for real.",
     "tasks": [
         {"status": "Completed", "text": "Priorities set: {{count:Critical}} critical and {{count:High}} high-priority findings."},
         {"status": "Completed", "text": "Approval pack published: six visible bug fixes and five design proposals, each shown today beside proposed."},
         {"status": "Completed", "text": "Your decisions of 3 December: everything in the approval pack approved (B1 as Option A), and the go-ahead to change the live site."},
     ]},
    {"day": 3, "title": "Core technical fixes", "status": "Partly done",
     "goal": "Repair what is broken without changing how the site looks.",
     "tasks": [
         {"status": "Deployed", "text": "Invisible fixes: security headers, redirects, forms kept out of Google, sitemap, fonts, picture loading.",
          "refs": ["A17-01", "A07-03", "A07-06", "A07-05", "A07-09", "A07-14", "A06-03", "A06-07", "A05-13", "A07-04", "A07-19"],
          },
         {"status": "Deployed", "text": "Five small repairs: Copy buttons on the visa application pages, the booking form’s Package list, visa links on "
                                      "15 destination guides, six old addresses, and +92 numbers on four enquiry forms.",
          "refs": ["AQC-03", "AQC-04", "A08-91", "A13-14", "A03-16"]},
         {"status": "Deployed", "text": "Six visible bug fixes, A1 to A6. A6 is the honest sending state on the booking and visa forms: "
                                                 "“Sending…” until the record is saved, “received” only then, a plain warning if it stalls, and the "
                                                 "reason beside the Submit button if it fails.",
          "refs": ["A01-01", "A07-12", "A15-09", "A06-06", "A05-02"],
          "need": "Needs you: one real test booking on the live site, to prove the sending state against the real database."},
         {"status": "Deployed", "text": "Email field on the 19 visa forms and the sign-in page: accepts an address with a dot before the @. Found in the release review.",
          "refs": ["AQC-95"]},
         {"status": "Not started", "text": "Uploads: shrink photos in the browser so phone pictures fit, and refuse a wrong kind of file when it is "
                                           "chosen, not after Submit.", "refs": ["A15-08", "AQC-01"]},
         {"status": "Not started", "text": "Form repairs with nothing new to look at: keep “Continue on WhatsApp” on screen, stop the jump to the "
                                           "top after “Continue”, show the missing error messages.",
          "refs": ["A16-01", "A03-12", "A03-09"]},
         {"status": "Not started", "text": "Staff console: open PDF receipts, and repair the lead panel that fails on leads from the new site.",
          "refs": ["A17-05", "A18-07"], "need": "A console change: built and tested on a branch first."},
         {"status": "Blocked", "text": "Database rules that let a stranger set staff-only fields on a new record.", "refs": ["A17-03"],
          "need": "Blocked: you asked that database rules are not changed without approval. Needs your explicit go-ahead, then a test away from the live database."},
         {"status": "Blocked", "text": "A backup of the customer database.", "refs": ["A05-18"],
          "need": "Needs your Firebase account and a decision on the plan."},
     ]},
    {"day": 4, "title": "Approved design", "status": "Completed",
     "goal": "Build exactly what you approved, nothing else.",
     "tasks": [
         {"status": "Deployed", "text": "B1 · Home page first screen, Option A as you chose.", "refs": ["A04-01"]},
         {"status": "Deployed", "text": "B2 · Menus and footer that reach every section.", "refs": ["A07-01"]},
         {"status": "Deployed", "text": "B3 · Proof strip and package cards.", "refs": ["A04-15"]},
         {"status": "Deployed", "text": "B4 · Tours on phones.", "refs": ["A03-21"]},
         {"status": "Deployed", "text": "B5 · Visa cards that open the country page.", "refs": ["A03-05"]},
         {"status": "Completed", "text": "Built on a branch from the approved prototype, checked by independent reviewers in three rounds, final screenshots in the approval pack."},
         {"status": "Deployed", "text": "Released on 3 December after your go-ahead: fixes first, then the design, then the repairs, each verified on the live site."},
         {"status": "Deployed", "text": f"Second design round: seven design proposals (C1 to C7) and one speed proposal (S1), each built on its own "
                                        f"copy of the site and checked by an independent reviewer, approved by you on 3 December in the "
                                        f"[round 2 pack]({PACK2}), combined on one copy, checked in three rounds and live since 4 December (release 4)."},
     ]},
    {"day": 5, "title": "Search, answers and content", "status": "Not started",
     "goal": "Correct the facts customers and search engines read. Almost every task here needs a fact from you.",
     "tasks": [
         {"status": "Not started", "text": "Year and season: 2027 in titles and headings; the Hajj page corrected after its deadline passed.",
          "refs": ["A08-03", "A14-11", "A08-04"], "need": "Needs you: what the Hajj page should say now."},
         {"status": "Not started", "text": "Policy pages: final wording in place of the placeholder notices, with real refund amounts.",
          "refs": ["A01-08", "A14-02", "A17-06"], "need": "Needs you: the real refund, payment and privacy terms."},
         {"status": "Not started", "text": "One price per visa with a “checked on” date; the UK government fee corrected to what gov.uk lists.",
          "refs": ["A19-07", "A09-04", "A14-01", "A09-05"], "need": "Needs you: confirm each fee."},
         {"status": "Not started", "text": "Direct answers: the short answer at the top of all 26 guides; the mahram question answered once, the same everywhere.",
          "refs": ["A09-01", "A09-02"], "need": "Needs you: the rule you want stated, with its official source."},
         {"status": "Not started", "text": "Hidden business data: city pages stop declaring separate agencies; map point and hours added; FAQ data "
                                           "matches what the page shows.", "refs": ["A13-03", "A13-06", "A07-10"]},
         {"status": "Blocked", "text": "Search Console: read it, resubmit the sitemap, ask Google to re-read ten key pages.",
          "refs": ["A12-01", "A12-09"], "need": "Needs your Google account."},
         {"status": "Blocked", "text": "Merging pages that compete with each other: Umrah durations, Umrah visa, city agency pages, services pages.",
          "refs": ["A08-06", "A08-08", "A08-07", "A08-10"], "need": "Blocked until Search Console shows which addresses already get clicks."},
         {"status": "Not started", "text": "Google Business Profile: confirm it exists and complete the checklist.", "refs": ["A13-10"],
          "need": "Needs your Google account."},
     ]},
    {"day": 6, "title": "Speed and quality control", "status": "In progress",
     "goal": "Make phones on slow data see the page sooner, and prove nothing broke.",
     "tasks": [
         {"status": "Partly done", "text": "Lighter photographs in the right sizes and formats; lighter logo files.", "refs": ["A06-01", "A06-04"],
          "need": "Live since 4 December (S1 in design round 2): AVIF copies of 10 photographs, a phone-size Kaaba banner and lossless WebP logos. "
                  "Still open: right-sized photographs (all except the Kaaba banner are one size) and logos, the old JPEG banner on 34 pages (32 where "
                  "a script sets the picture; /hotels and /transport, whose photographs have no lighter file)."},
         {"status": "Not started", "text": "Longer caching with versioned file names, so returning visitors load nothing twice.", "refs": ["A06-08"]},
         {"status": "Deployed", "text": "Phone layout repairs: booking form wider than the screen, form text that makes iPhones zoom.",
          "refs": ["A03-13", "A16-04"], "need": "Live since 4 December (C6 in design round 2), checked in Chromium, not yet on a real phone. One list "
                                                "keeps 15 px text, so iPhones may still zoom into it: the visa forms’ duration list, where 16 px cut "
                                                "the price’s last digit."},
         {"status": "Deployed", "text": "Footer text touching the edge of the phone screen: the new footer keeps at least 16 px clear of both edges (release 2).",
          "refs": ["A04-05"]},
         {"status": "Not started", "text": "A 20-minute release checklist built from the 62 scripted checks.", "refs": ["AQC-07"]},
         {"status": "Completed", "text": "Speed measured again on the same pages with the same settings, before and after: on the live site after "
                                         "the releases of 3 December and again after design round 2 on 4 December."},
     ]},
    {"day": 7, "title": "Review and release", "status": "In progress",
     "goal": "Release only what you approved, and only if no critical problem is open.",
     "tasks": [
         {"status": "Completed", "text": "Final regression before each release: every page before and after, forms on a local copy, no new error "
                                         "(four releases, 3 and 4 December)."},
         {"status": "Deployed", "text": "Released in order, each after your go-ahead: the invisible fixes and bug fixes, the design and the repairs "
                                        "on 3 December, then design round 2 on 4 December."},
         {"status": "Partly done", "text": "After release: live server check, sitemap resubmitted, key pages re-read, first week of counting watched.",
          "need": "The live check was done after every release. The rest needs your Google account."},
         {"status": "Not started", "text": "Final report with before-and-after figures."},
     ]},
]

ROADMAP30_INTRO = ["After the first week the work moves from repair to growth. Each block rests on the one before it."]
ROADMAP30 = [
    {"title": "Week 2 · See what is happening", "goal": "Count every enquiry and every visit before spending on anything else.",
     "tasks": [
         {"status": "Not started", "text": "Connect Tag Manager to Google Analytics; count WhatsApp taps, call taps and saved forms. One tag, no duplicates.",
          "refs": ["A18-01"], "need": "Needs your Google account."},
         {"status": "Not started", "text": "Save every enquiry form to the staff console with where the visitor came from.",
          "refs": ["A15-03", "A15-05", "A18-05"], "need": "Needs your decision: it adds records to the live database."},
         {"status": "Not started", "text": "Read Search Console every week and act on what it reports.", "refs": ["A12-01"]},
         {"status": "Not started", "text": "Read the visitor and real-speed figures Cloudflare already holds.", "refs": ["A18-11"], "need": "Needs your Cloudflare account."},
     ]},
    {"title": "Week 3 · Put proof beside the claims", "goal": "Customers choosing an agent compare licences, reviews and hotels before they message anyone.",
     "tasks": [
         {"status": "Not started", "text": "The register and number behind “Government Registered”, and one approved statement of who the company is, used everywhere.",
          "refs": ["A02-02", "A10-01"], "need": "Needs you: the facts."},
         {"status": "Not started", "text": "Ask real customers for Google reviews; show them on the site once they exist. Never written by us.", "refs": ["A13-09"]},
         {"status": "Not started", "text": "Real hotels, distances, room prices and dated departures on the package pages.", "refs": ["A19-01", "A19-11"], "need": "Needs you: the facts."},
         {"status": "Not started", "text": "Real photographs of the office and team; pictures of the right place on every page.", "refs": ["A04-07", "A08-12"]},
     ]},
    {"title": "Week 4 · Content that answers", "goal": "Fix facts first, then the pages that sell this season, then the rest.",
     "tasks": [
         {"status": "Not started", "text": "Ramadan 2027 pages first, with one booking message and clear instalment terms.", "refs": ["A01-04", "A14-14"]},
         {"status": "Not started", "text": "Guides: a named author, a date, official sources, and lists and tables that can be quoted.", "refs": ["A10-02", "A10-03", "A10-04"]},
         {"status": "Not started", "text": "One page of brand rules and one page of writing rules.", "refs": ["A02-11", "A14-13"]},
         {"status": "Not started", "text": "New pages only where the service is real: 21-day Umrah, group departure dates, four visa countries that have a form and no page.",
          "refs": ["A08-18"], "need": "Needs you: confirm each service and its facts."},
         {"status": "Not started", "text": "Five key pages in Urdu, properly translated.", "refs": ["A19-12"]},
     ]},
    {"title": "Week 5 · Make it safe to run", "goal": "So a mistake cannot reach customers and a failure cannot lose their data.",
     "tasks": [
         {"status": "Not started", "text": "A staging copy of the site and the console, and written release and roll-back steps for the new site.", "refs": ["A05-11"]},
         {"status": "Not started", "text": "Repair the console’s automatic checks; add checks to the public site.", "refs": ["A05-10", "A05-09"],
          "need": "Confirmed on 3 December. A one-line repair is ready on a branch, but a passing run also publishes the database rules, so it waits "
                  "for your decision on database rules."},
         {"status": "Not started", "text": "One place for each price, feeding every page that shows it.", "refs": ["A05-03", "A05-04"]},
         {"status": "Not started", "text": "Take down the three old copies of the website.", "refs": ["A05-12"], "need": "Needs your Firebase and hosting accounts."},
         {"status": "Not started", "text": "Stop others sending email in your name (DMARC), and get an alert when the site or a form stops working.", "refs": ["A17-08", "A05-17"]},
         {"status": "Completed", "text": "Staff console redesign (your separate brief), step 1: every admin screen audited (369 screens, dialogs and panels; "
                                         "855 problems). Nothing in the console was changed."},
         {"status": "In progress", "text": f"Staff console redesign, step 2: the screen-by-screen plan, 65 small batches, on its own "
                                         f"[approval page]({CONSOLE}), approved by you on 3 December. The batches are built and checked on a "
                                         f"working branch, away from the live console; none goes live before the database-rules comparison "
                                         f"and your approval of each release."},
     ]},
]

# ---------------------------------------------------------------------------- search plan
SEARCH_INTRO = [
    "Where you rank is not known. The site appeared in none of 24 test searches on 2 December, including its own name. That tool is US-based and is "
    "not Google, so it shows what kind of page wins, not your position in Pakistan.",
    "No first-page position is promised, in seven days or after. What seven days can do: publish the repairs that are ready, resubmit the sitemap, "
    "have Google re-read about ten key pages, and correct the titles and facts those pages show.",
    "Nothing here uses bought links, fake reviews, copied pages, hidden text or pages made only to catch a search. Two groups of existing pages come "
    "close to that line and are flagged for your decision: the 11 city agency pages ({{A08-07}}) and the near-identical 5-day and 7-day Umrah pages ({{A08-06}}).",
]
KEYWORDS_INTRO = ("The thirteen topics in your brief. Search volume and difficulty are not quoted because neither could be measured honestly: both need "
                  "Search Console or a paid keyword tool.")
_NOT_SEEN = "Not measured. Not among the results of the test searches on 2 December (a US-based tool, not Google Pakistan). Needs Search Console."
_NOT_TESTED = "Not measured and not among the 24 test searches. Needs Search Console."
KEYWORDS = [
    {"topic": "Umrah packages", "intent": "Compare, buy", "page": "`/umrah-packages`, with `/umrah-packages/lahore` and the three package pages",
     "standing": _NOT_SEEN, "rivals": "Price guides and city pages with a table of prices by days and hotel class: trips.pk, a Wego blog, ilmkidunya.com, news sites.",
     "do": "Rework the packages page so Umrah comes first and its questions are visible; 2027 in the titles; link the city pages from the menu; name hotels and room prices.",
     "value": "The widest Umrah search, on the page every other page links to.", "refs": ["A03-15", "A08-03", "A07-01", "A19-01"]},
    {"topic": "Umrah visa services", "intent": "Know, buy", "page": "`/visas/saudi-arabia-umrah`",
     "standing": _NOT_SEEN, "rivals": "Guides that state the fee, the requirements and the year.",
     "do": "Put the repaired form live (A1). Make one Umrah visa page out of five. Answer the mahram question once, with its source.",
     "value": "Sold on its own; the site quotes three prices for it.", "refs": ["A01-01", "A08-08", "A09-02"]},
    {"topic": "Hajj services", "intent": "Know", "page": "`/hajj-packages`",
     "standing": _NOT_SEEN, "rivals": "News sites and the Ministry of Religious Affairs. No travel agent.",
     "do": "Correct the passed deadline and retitle the page as what it is. Aim to be accurate, not to outrank the news.",
     "value": "Trust, and a list of interested people for the next season.", "refs": ["A08-04"]},
    {"topic": "Air ticketing", "intent": "Compare, buy", "page": "`/flights` and `/group-tickets`",
     "standing": _NOT_SEEN, "rivals": "Airlines and booking engines with live fares.",
     "do": "Do not chase fare searches. Aim these pages at Umrah tickets and Umrah group tickets, link them from the menu, and save the enquiry form.",
     "value": "Useful to customers already on the site; low for search.", "refs": ["A07-01", "A15-03"]},
    {"topic": "International flights", "intent": "Compare, buy", "page": "`/flights`",
     "standing": _NOT_SEEN, "rivals": "flydubai, Turkish Airlines, Expedia, Skyscanner, Booking.com, Trip.com.",
     "do": "The same page as air ticketing. An agent without live fares will not win this search; do not build pages for it.",
     "value": "Low. Effort is better spent on Umrah and visas.", "refs": ["A07-01"]},
    {"topic": "Hotel reservations", "intent": "Buy", "page": "`/hotels`",
     "standing": _NOT_TESTED, "rivals": "Not examined.",
     "do": "Link the page from the menu, save its enquiry form, and name the hotels you really book with their distance from the Haram.",
     "value": "Sells with every Umrah package.", "refs": ["A07-01", "A15-03", "A19-01"]},
    {"topic": "Visit visas", "intent": "Know, buy", "page": "`/visas` and its country pages",
     "standing": _NOT_SEEN, "rivals": "Pages titled exactly “Dubai Visa Price in Pakistan” with fee tables; news sites that post each fee change.",
     "do": "Link the country pages from the visa cards (B5). Lead each title with the fee and 2027. Show one fee per visa with the date it was checked.",
     "value": "The pages already hold fee tables in rupees. They need to be found.", "refs": ["A03-05", "A19-07", "A09-05"]},
    {"topic": "Saudi Arabia travel services", "intent": "Know, buy", "page": "No single page: Umrah packages, the Umrah visa page and the Saudi guides together",
     "standing": _NOT_TESTED, "rivals": "Not examined.",
     "do": "Link these pages to each other. Do not create a new page only to carry this phrase.",
     "value": "Carried by the Umrah and visa work.", "refs": ["A07-01"]},
    {"topic": "Makkah and Madinah hotels", "intent": "Compare", "page": "`/hotels`, the hotel-distance guide and the Makkah and Madinah pages",
     "standing": _NOT_TESTED, "rivals": "Not examined.",
     "do": "Publish real hotel names, distances and room prices. Five of nine rival Umrah sellers compared already do.",
     "value": "The detail customers compare before they message an agent.", "refs": ["A19-01"]},
    {"topic": "International tours", "intent": "Buy", "page": "`/tours` and the tour pages",
     "standing": _NOT_SEEN, "rivals": "Tour pages by number of nights with a price per person.",
     "do": "A real picture of each place (the Baku page shows Istanbul), “from Pakistan” in the titles, and dates.",
     "value": "Seven tours with prices and no dates or booking route today.", "refs": ["A08-12", "A01-18"]},
    {"topic": "Northern Pakistan tours", "intent": "Buy", "page": "No page exists",
     "standing": "No page, so nothing to rank.", "rivals": "Not examined.",
     "do": "Create a page only if you sell these tours, with real routes, prices and dates from you.",
     "value": "Only if the service is real.", "refs": ["A08-18"]},
    {"topic": "B2B travel services", "intent": "Buy", "page": "No page exists",
     "standing": "No page, so nothing to rank.", "rivals": "Not examined.",
     "do": "Create a page only if you serve agents or companies, with your real terms.",
     "value": "Only if the service is real.", "refs": ["A01-19"]},
    {"topic": "Travel agency services", "intent": "Local", "page": "The home page, `/travel-agency-in-lahore` and your Google Business Profile",
     "standing": _NOT_SEEN, "rivals": "A list article, Google Business Profiles, the Punjab tourism department’s licensed list, directories.",
     "do": "Say Lahore and travel agency in the home title. Make the Lahore page the real office page. Complete the Business Profile. Show the licence number and real reviews.",
     "value": "Walk-in and phone customers from your own city.", "refs": ["A08-15", "A13-16", "A13-10", "A02-02", "A13-09"]},
]
SEARCH_SECTIONS = [
    {"title": "What to do first for Google",
     "items": ["Put the invisible fixes live: 23 form pages go back out of Google, the sitemap is correct, lost addresses redirect again.",
               "Open Search Console, resubmit the sitemap and ask for about ten key pages to be re-read.",
               "Change 2026 to 2027 in titles and headings, and correct the Hajj page.",
               "Link the 88 unreachable pages (B2) and the visa country pages (B5).",
               "Confirm and complete the Google Business Profile.",
               "Put the repaired Umrah visa form live (A1)."],
     "refs": ["A07-03", "A07-06", "A12-01", "A08-03", "A07-01", "A03-05", "A13-10", "A01-01"]},
    {"title": "Direct answers (AEO)",
     "text": ["The answers are mostly written already. They are in the wrong place: all 26 guides open with a slogan while the short answer sits in "
              "hidden data, the mahram question is asked and not answered, and no price or rule shows when it was last checked.",
              "The specialist reports that Google no longer gives FAQ or how-to markup a special display, so the effort belongs in visible, dated "
              "answers under question headings, not in more markup."],
     "refs": ["A09-01", "A09-02", "A09-05", "A09-09", "A09-10"]},
    {"title": "AI assistants (GEO and AIO)",
     "text": ["An AI tool can open and read every page. It cannot learn who MavensFLY is with confidence: the company is described four different "
              "ways, no register backs “Government Registered”, the guides show no author, date or source, and outside the website a search found "
              "one job advert.",
              "Access is not the problem: every AI crawler tested receives the full page. Trust in the facts is. An older copy of the site with a "
              "different Dubai visa fee is still served on the staff address, every page carries the same “last changed” date, and visa fees exist "
              "only in sentences that disagree with the page’s own table.",
              "Two specialists looked at `llms.txt`, the fact sheet some sites publish for AI tools. The site’s old one was lost in the move. "
              "Neither found an AI provider that says it reads such a file. My ruling: last in the queue, and only with the approved company facts in it."],
     "refs": ["A10-01", "A10-02", "A10-03", "A10-06", "A11-01", "A11-02", "A10-08", "A11-04"]},
    {"title": "Google Maps and local search",
     "text": ["The Business Profile could not be found or checked from outside. On the site, 24 city pages tell Google there is a separate agency in "
              "each city, 11 pages present MavensFLY as a local agency where it has no office, and no page shows a map, directions or opening hours."],
     "refs": ["A13-10", "A13-03", "A08-07", "A13-04", "A13-05"]},
    {"title": "Pages that compete with each other",
     "text": ["Ten pages share three Umrah products, five share the Umrah visa, and each city has two pages. Merging them is right, but only after "
              "Search Console shows which address already gets clicks. Redirecting the wrong one would lose them."],
     "refs": ["A08-06", "A08-08", "A08-07", "A08-10"]},
]

# ---------------------------------------------------------------------------- status (the final report's 21 items)
STATUS_INTRO = [
    "The 21 items your brief asks the final report to cover, in your order and with your words for status: Completed, Tested, Deployed, Awaiting "
    "approval, Not started, Blocked.",
    "Deployed means live on mavensflytravel.com and compared there, file by file, with the reviewed release. Everything you approved for the "
    "website is deployed: the first approval pack on 3 December 2026 and design round 2 on 4 December 2026.",
]
_SPEED = {"head": ["Page", "First paint", "Main picture", "Score"], "num": [1, 2, 3],
          "rows": [["Home", "2.61 s → 0.76 s", "7.44 s → 5.26 s", "72 → 80"],
                   ["Umrah packages", "2.61 s → 0.81 s", "3.81 s → 5.83 s *", "85 → 79"],
                   ["Package page", "2.45 s → 0.75 s", "3.05 s → 2.55 s", "91 → 97"],
                   ["Visas", "2.61 s → 0.81 s", "3.09 s → 2.76 s", "90 → 96"]],
          "caption": "Before → after the invisible fixes. Lab test on local copies of the site: Lighthouse mobile, simulated slow 4G, processor slowed "
                     "four times, median of three runs. * The “before” figure on this page is unstable (3.9 to 6.3 s between runs): the banner photograph "
                     "sets the time and this batch does not change it."}
_CWV = {"head": ["Measure", "Target", "Before, 2 December", "After the releases, 3 December", "After design round 2, 4 December", "Verdict"],
        "rows": [["Main picture (LCP), phone", "2.5 s or less", "3.9 to 7.0 s on the 16 pages tested", "2.2 to 3.7 s; 9 of 16 pages at 2.5 s or less", "1.8 to 2.6 s; 12 of 16 pages at 2.5 s or less", "Faster than 2 December on all 16; 4 still miss, by 0.01 to 0.12 s"],
                 ["Main picture (LCP), desktop", "2.5 s or less", "1.1 to 1.7 s on 6 pages", "0.5 to 0.7 s on 6 pages", "0.5 to 1.0 s on 6 pages (one run each)", "Meets it"],
                 ["First paint, phone", "1.8 s or less", "1.8 to 3.0 s", "0.9 to 1.1 s", "1.2 to 1.4 s", "Meets it; 0.07 to 0.30 s later than on 3 December"],
                 ["Response to a tap (INP)", "200 ms or less", "Cannot be measured in a lab. Blocking time 42 to 102 ms", "Blocking time 39 to 413 ms, on a busier test machine", "Blocking time 26 to 75 ms", "Not measurable in a lab"],
                 ["Layout shift (CLS)", "0.1 or less", "0.000 on every phone run", "0.000 on every phone run", "0.000 on every phone run", "Meets it"]],
        "caption": "Lighthouse 12 against the live site from a cloud server: 34 runs on 2 December, 64 runs on 3 December after the releases, and 64 "
                   "runs on 4 December after design round 2. Median per page. Lab figures, not real visitors. The test machine was shared with other "
                   "work during the 3 December run, which inflates blocking time; most of that time belongs to Google Tag Manager, which the releases "
                   "did not change. During the 4 December run the other work on the machine was paused."}
_LIVE = {"head": ["Page", "Main picture", "Within 2.5 s", "Score", "First paint"], "num": [1, 3, 4],
         "rows": [["Home", "7.0 → 3.7 → 2.6 s", "Not yet", "71 → 88 → 97", "2.9 → 1.1 → 1.4 s"], ["Umrah packages", "5.7 → 3.6 → 2.6 s", "Not yet", "75 → 88 → 97", "2.6 → 1.1 → 1.2 s"], ["Economy Umrah package", "4.4 → 2.2 → 2.3 s", "Yes", "80 → 98 → 98", "2.9 → 1.0 → 1.2 s"], ["Visas", "4.5 → 2.4 → 1.9 s", "Yes", "80 → 97 → 99", "2.9 → 1.0 → 1.2 s"], ["Contact", "4.4 → 2.4 → 1.9 s", "Yes", "80 → 95 → 99", "2.9 → 1.0 → 1.2 s"], ["Travel agency in Lahore", "4.4 → 2.4 → 2.1 s", "Yes", "79 → 98 → 99", "2.9 → 1.0 → 1.2 s"], ["Booking form", "5.0 → 3.1 → 2.6 s", "Not yet", "77 → 90 → 96", "2.9 → 1.0 → 1.2 s"], ["Hajj", "5.6 → 3.5 → 2.48 s", "Yes", "74 → 90 → 97", "3.0 → 1.0 → 1.2 s"], ["Tours", "4.6 → 2.4 → 2.1 s", "Yes", "78 → 97 → 99", "3.0 → 1.0 → 1.2 s"], ["Ihram guide", "4.8 → 3.5 → 2.51 s", "Not yet", "78 → 79 → 97", "2.9 → 1.0 → 1.2 s"], ["15-day Umrah", "4.4 → 2.2 → 2.0 s", "Yes", "79 → 86 → 99", "3.0 → 0.9 → 1.2 s"], ["Umrah visa", "5.7 → 3.6 → 2.49 s", "Yes", "73 → 83 → 97", "3.0 → 1.0 → 1.2 s"], ["Dubai guide", "4.2 → 2.4 → 2.1 s", "Yes", "85 → 92 → 99", "1.8 → 1.0 → 1.2 s"], ["Trip planner", "4.4 → 2.8 → 2.2 s", "Yes", "79 → 87 → 98", "2.9 → 1.0 → 1.2 s"], ["Track a booking", "4.0 → 2.5 → 2.2 s", "Yes", "82 → 96 → 97", "2.9 → 1.0 → 1.2 s"], ["FAQ", "3.9 → 2.2 → 1.8 s", "Yes", "83 → 98 → 99", "3.0 → 1.0 → 1.2 s"]],
         "caption": "2 December (before the releases) → 3 December (after the three releases) → 4 December (after design round 2), measured on the live site with a simulated slow phone (Lighthouse mobile: slow 4G, processor slowed four times). Median of three or four runs per page, except the 2 December figure of the last ten pages, which is a single run. “Within 2.5 s” is for 4 December. On 4 December the largest thing on the Hajj page’s first screen is its introduction text (C1), so its figure times that text."}
STATUS = [
    {"n": 1, "title": "Pages audited", "status": "Completed",
     "text": ["All 168 pages of the public site (174 HTML files). Each was read as source, fetched from the live server and opened in a real browser "
              "at phone and desktop width; 43 key page types also at tablet width. Full list: `docs/enterprise-audit/WEBSITE-INVENTORY.md`."]},
    {"n": 2, "title": "Components audited", "status": "Completed",
     "text": ["13 forms and every field in them; 1,098 WhatsApp links and 388 call links; the menu, footer, Enquire panel and bottom bar; 15 script "
              "files; the structured data on every page; the server configuration; and the booking, visa, planner and tracking journeys in 62 "
              "scripted checks on a local copy."]},
    {"n": 3, "title": "Findings of all 20 specialists", "status": "Completed" if ALL_RECHECKED else "In progress",
     "text": [f"{N_AGENTS} of 20 reports are in and {N_RECHECKED} have been re-checked by an independent skeptic. {{{{count:reported}}}} issues were "
              "raised, {{count:refuted}} were thrown out on re-check, and the rest are merged into {{count:masters}} findings. Each specialist’s summary "
              "is under Specialists."]},
    {"n": 4, "title": "Critical bugs identified", "status": "Completed",
     "text": ["One: the Umrah visa form that saves nothing ({{A01-01}}). {{count:High}} findings are high priority. The ones that can lose a booking "
              "or a customer’s documents are {{A05-02}}, {{AQC-01}}, {{A15-08}} and {{A17-05}}."]},
    {"n": 5, "title": "Bugs fixed", "status": "Deployed",
     "text": [f"{{{{count:fixed}}}} findings are repaired and live: {FIXED_3DEC} since 3 December and {FIXED_4DEC} since 4 December (release 4); "
              f"others are partly repaired, each with what is still open. Each change was proved by opening every page before and after: only the "
              f"intended differences, no new error. Still to prove, by you: one real test booking."],
     "items": ["Release 1: the invisible fixes and the bug fixes A1 to A6. 336 page views compared before and after; the forms tested in 16 normal "
               "cases and 22 injected-fault cases; three independent reviews.",
               "Found and fixed during those reviews: a booking or visa application that was saved could be reported as not sent, and a second press saved a duplicate.",
               "Release 3: the two button repairs, the three small repairs (guide links, old addresses, +92 numbers), the email field on the visa "
               "forms and the dated note on the Hajj page. 304 of 336 page views identical; the other 32 are the corrected links and the note.",
               "Release 4 (4 December): design round 2 (C1 to C7 and S1), the four small repairs and the phone hint. Every page checked at 8 widths "
               "from 320 to 1440 px, the forms with 22 injected faults, three rounds of release checks; on the live site afterwards the 186 changed "
               "files that visitors load were identical to the checked build."]},
    {"n": 6, "title": "Design improvements proposed", "status": "Completed",
     "text": ["Five proposals (B1 to B5) built as a working prototype, plus the six visible bug fixes (A1 to A6). Each is shown today beside "
              "proposed at phone, tablet and desktop width, with what changes, why, and what it does for the customer, the brand, search and existing functions.",
              f"Second round, 3 December: seven design proposals (C1 to C7: inner-page banners, the Umrah packages page, the phone bottom bar, "
              f"easier reading on laptops, price tables on phones, forms on phones, package pages) and one speed proposal (S1: the same "
              f"photographs and logo as lighter files). Each was built on its own copy of the site and checked by a reviewer who did not build it. "
              f"Seven were found ready; C2's second check said not ready, because C2 then loaded a style file of its own, and that file is now gone: "
              f"C2's and C7's styles moved into the shared style file, with every page's look proven unchanged. After the pack was published, other "
              f"reviewers read every sentence in it against the checks and found 135 points that were wrong, misleading or missing; all were corrected "
              f"and the corrections checked again. All eight were also combined on one copy and re-tested (336 page views: no sideways scrolling, "
              f"no script error, no failed request). Measured in the lab with all eight together, the main picture came 0.6 to 2.1 seconds sooner "
              f"on 4 of 6 pages and the first text about 0.1 to 0.15 seconds later on all 6. 168 screenshots in the [round 2 pack]({PACK2}). "
              f"You approved all eight on 3 December, and they went live on 4 December."]},
    {"n": 7, "title": "Design improvements approved", "status": "Completed",
     "text": ["All five, on 3 December: B1 as Option A, and B2 to B5. The six visible bug fixes A1 to A6 were approved the same day. "
              f"The eight round 2 proposals (C1 to C7 and S1) were approved on 3 December in the [round 2 pack]({PACK2}), with four small "
              f"repairs and a phone hint."]},
    {"n": 8, "title": "Design improvements implemented", "status": "Deployed",
     "text": [f"Live on all 168 pages since 3 December (release 2), built from the approved prototype and checked by independent reviewers in four "
              f"rounds. The final screenshots are in the [approval pack]({PACK}). "
              "The reviews found a real fault in my prototype, a phone menu that could not be scrolled on short screens, and several smaller "
              "slips. All are corrected and listed in the pack under each item.",
              "The second round, C1 to C7 and S1, has been live since 4 December (release 4). The combined build was checked in three rounds before "
              "release; what changed during those checks is on the [Round 2 release page](https://claude.ai/artifact/LFJbVfhN58zmskZjVvxYAs). "
              "After the release, all 186 changed files that visitors load were compared on the live site with the checked build: all identical; "
              "the new server settings were in effect."]},
    {"n": 9, "title": "Technical SEO improvements", "status": "Deployed",
     "text": ["Live since 3 December:"],
     "items": ["23 form pages (visa forms, booking forms, sign-in) kept out of Google again.",
               "Sitemap rebuilt: 132 addresses, each dated from the page’s real last change; the empty reviews page removed.",
               "Three lost redirects restored, and old addresses redirect in one step.",
               "The logo address given to Google now exists; share previews no longer print “&amp;amp;”.",
               "The fast-notify key for Bing and Yandex restored.",
               "The new menus and footer link to every section. Pages reachable from the home page by following links rise from 80 "
               "to 111 of 168, and sitemap addresses with no link pointing at them fall from 17 to 2."],
     "refs": ["A07-03", "A07-06", "A07-05", "A07-09", "A07-14", "A07-19"]},
    {"n": 10, "title": "AEO improvements (direct answers)", "status": "Not started",
     "text": ["Audited, nothing changed yet. Every improvement rewrites text customers read, so each needs your approval and, for rules such as "
              "mahram, your confirmed fact and its source."], "refs": ["A09-01", "A09-02", "A09-05", "A09-10"]},
    {"n": 11, "title": "GEO improvements (AI answers)", "status": "Not started",
     "text": ["Audited, nothing changed yet. The first step is one approved statement of who the company is, which only you can give."],
     "refs": ["A10-01", "A10-02", "A10-06"]},
    {"n": 12, "title": "AIO improvements (AI readiness)", "status": "Not started",
     "text": ["Audited, nothing changed yet. The basics are right and are kept: every AI crawler tested receives the full page, and pages read the "
              "same with scripts switched off. The first repair is the older copy of the site on the staff address, which invites AI crawlers and "
              "shows a different Dubai visa fee. `llms.txt` and similar files are ranked last: the specialist found no AI provider that says it reads them."],
     "refs": ["A11-01", "A11-02", "A11-04"]},
    {"n": 13, "title": "Pre-rendering improvements", "status": "Deployed",
     "text": ["The site is already fully pre-rendered: every one of the 168 pages is complete HTML before any script runs. The improvement was to "
              "stop scripts rewriting finished pages. The lists shown twice ({{A07-12}}) and the deleted “Book now” button ({{A06-06}}) are repaired "
              "and live. 31 pages still carry a second copy of their content inside scripts ({{A06-10}})."]},
    {"n": 14, "title": "Performance before and after", "status": "Deployed",
     "text": ["Measured on the live site before the releases (2 December) and after them (3 December), on the same 16 pages. Every page is faster: "
              "the score went from 71 to 85 up to 79 to 98, the first paint from as much as 3.0 seconds to about 1.0, and the main picture from "
              "3.9 to 7.0 seconds down to 2.2 to 3.7.",
              "Nine pages then showed their main picture within 2.5 seconds; before, none did. The seven that did not were the pages with the "
              "heaviest banner photographs. Lighter versions of the same photographs went live on 4 December (S1).",
              "Measured again on the live site on 4 December, after design round 2, with the same 64 runs: 12 of the 16 pages show their main "
              "picture within 2.5 seconds. Against 3 December it came sooner on 15 of the 16 pages, by 0.17 to 1.10 seconds, and 0.11 seconds "
              "later on the Economy Umrah package page, just over the 0.1 seconds agreed for the lab check before release. Scores are 96 to 99, and 15 of the 16 pages are lighter, the home page by 43 percent. The "
              "first text appears 0.07 to 0.30 seconds later than on 3 December (0.18 seconds in the middle of the 16 pages), because the shared "
              "style file roughly doubled; at 1.2 to 1.4 seconds it is still well within the 1.8-second target. On 3 of the 16 pages (home +0.30 s, "
              "15-day Umrah +0.26 s, Tours +0.23 s) that is more than the 0.2 seconds agreed for the lab check before release; the home page’s "
              "three runs spread from 1.15 to 1.69 seconds. On the Hajj page the largest thing on the first screen is now its introduction text, "
              "so its figure times that text. Details: `evidence/LIGHTHOUSE-after-release4.md`.",
              "The booking form’s search score reads 69 in this run. That is intended: release 1 keeps the booking and application forms out of "
              "search results.",
              "The second table is the earlier measurement on local copies, before and after the invisible fixes alone."], "tables": [_LIVE, _SPEED]},
    {"n": 15, "title": "Core Web Vitals before and after", "status": "Blocked",
     "text": ["Real-visitor figures are blocked: Google’s field data could not be retrieved, and Search Console and Cloudflare are not open to me. "
              "Lab figures stand in for them below: taken on 2 December before the releases, on 3 December after them, and on 4 December after "
              "design round 2."], "tables": [_CWV]},
    {"n": 16, "title": "Google indexing status", "status": "Blocked",
     "text": ["Not verified. I state no page as indexed or not indexed. What can be said from outside: nothing on the site blocks Google, all 167 "
              "real pages answer correctly and name their official address, and robots.txt and the sitemap are served properly. The risk is in what "
              "Google is offered: 47 of the 167 open pages are forms, empty pages, repeats or city copies."], "refs": ["A12-01", "A12-02"]},
    {"n": 17, "title": "Search Console findings", "status": "Blocked",
     "text": ["None: no access. A Google ownership record sits in the domain’s DNS, so a property very probably exists. Its last recorded reading "
              "was 16 November, before the new site replaced the old one."], "refs": ["A12-01"]},
    {"n": 18, "title": "Keyword baseline", "status": "Blocked",
     "text": ["Positions, impressions and clicks are not measured; they need Search Console. What exists: 24 test searches on 2 December on a "
              "US-based tool that is not Google, in which the site never appeared; and a keyword-to-page map for all 167 pages in the keyword "
              "specialist’s report (`docs/enterprise-audit/agents/08-onpage-keywords.md`). The Search plan tab covers your thirteen topics."],
     "refs": ["A08-16"]},
    {"n": 19, "title": "Remaining problems", "status": "Not started",
     "text": ["{{count:notstarted}} of the {{count:masters}} findings are not started. On the Findings tab choose State: Not started to list them."]},
    {"n": 20, "title": "Pending approvals", "status": "Awaiting approval",
     "text": [f"Nothing in the first [approval pack]({PACK}) is waiting. In the [round 2 pack]({PACK2}) you approved all eight proposals as "
              f"built, and they are live; that answered its questions about what was built. Seven of its questions asked for a fact or offered "
              f"a change that was not built, and stay open, with nothing changed for them: 11 or 12 departure cities (the Umrah packages page "
              f"still says 11 and lists 12), one hotel fact per package, the home banner’s photo credit on phones, whether the phone menu’s "
              f"WhatsApp and Call buttons go, ‘Track’ instead of ‘Enquire’ in the bar, ‘Get the PDF brochure on WhatsApp’, and the bar’s Call "
              f"button on tablets. The optional package facts are still yours to send too.",
              f"Waiting for you now: one real test booking; the 21 staff console questions that had no recommended answer, on its "
              f"[approval page]({CONSOLE}), and the business questions it left for later, each of which keeps today’s behaviour in the batch it "
              f"shapes until you answer (for example BF-75, which holds the campaign-seed refusal in batch S2); and the facts and choices under "
              f"Your decisions. You approved the console plan on 3 December; its "
              f"batches are being built and checked away from the live console, and none reaches the live console before the database rules "
              f"its deploy pipeline would publish (unpublished since 2 October) are compared with the live ones and tested away from the live "
              f"database, which needs your Firebase access (see Database rules and backups)."]},
    {"n": 21, "title": "Future 30-day roadmap", "status": "Completed",
     "text": ["Written. See Roadmap: weeks 2 to 5."]},
]
TASKS = [
    {"status": "Completed", "text": "Website inventory: every page, form, button, script and connection."},
    {"status": "Completed", "text": "Evidence pack: live checks, speed tests, browser sweep, screenshots."},
    {"status": "Completed" if ALL_IN else "In progress", "text": f"Twenty specialist audits ({N_AGENTS} of 20 in)."},
    {"status": "Completed" if ALL_RECHECKED else "In progress", "text": f"Independent re-check of each specialist report ({N_RECHECKED} of {N_AGENTS} done)."},
    {"status": "Completed", "text": "One consolidated audit report, one roadmap, this status report."},
    {"status": "Completed", "text": "Approval pack with today-versus-proposed screenshots."},
    {"status": "Deployed", "text": "Release 1: invisible fixes and bug fixes A1 to A6. Live 3 December, 11:37 Lahore time."},
    {"status": "Deployed", "text": "Release 2: the approved design on all 168 pages. Live 3 December, 12:01."},
    {"status": "Deployed", "text": "Release 3: the two button repairs, the three small repairs, the email field and the Hajj note. Live 3 December, 12:04."},
    {"status": "Deployed", "text": "Release 4: design round 2 (C1 to C7 and S1), the four small repairs and the phone hint. Live 4 December, 5:29 pm Lahore time."},
    {"status": "Awaiting approval", "text": "One real test booking by you on the live site."},
    {"status": "Deployed", "text": f"Second design round: seven design proposals and one speed proposal, each independently checked, approved in the "
                                   f"[round 2 pack]({PACK2}) and live since 4 December (release 4)."},
    {"status": "Deployed", "text": "Four small follow-ups from the release review (the Copy label after a double tap, no “Copied” when nothing was "
                                   "copied, a stricter email check, the “&amp;” in the Short Umrah page’s WhatsApp message): live since 4 December (release 4)."},
    {"status": "Not started", "text": "Content corrections that need your facts: year, Hajj page, policies, fees, registration number."},
    {"status": "Blocked", "text": "Search Console, Analytics, Tag Manager, Business Profile, Cloudflare: no access."},
    {"status": "Blocked", "text": "Database rules and backups: need your explicit go-ahead and your Firebase account."},
    {"status": "Completed", "text": "Staff console redesign, step 1 (your separate brief): audit of every admin screen. 369 screens, dialogs and panels; "
                                    "855 problems, 48 of them blockers; five work flows mapped end to end; 160 questions about business rules that look "
                                    "odd but may be intended; 172 behaviours that must be kept. Each screen group and each flow study was re-read against "
                                    "the code by a second reviewer. Nothing in the console was changed. It confirms in detail one finding of this report "
                                    "({{A05-04}}): prices and words staff change in the console’s catalogue screens never reach mavensflytravel.com, "
                                    "though those screens say “Saved — live now”; they show only on the old copies of the site ({{A05-12}})."},
    {"status": "In progress", "text": f"Staff console redesign, step 2: the screen-by-screen plan, in 65 small batches, on its own "
                                      f"[approval page]({CONSOLE}). You approved it on 3 December, taking every recommended answer; 21 questions "
                                      f"without a recommendation stay open and hold only the items the page names. The first batches (the camera "
                                      f"and the safety repairs) are built and checked on a working branch; nothing in the live console has changed."},
]

# ---------------------------------------------------------------------------- decisions
APPROVALS_INTRO = [f"You answered every item of the first [approval pack]({PACK}), and you approved all eight proposals of the [round 2 pack]({PACK2}) "
                   f"as built; all of it is live. You approved the staff console [approval page]({CONSOLE}) on 3 December. What is still open is below."]
APPROVALS = [
    "**One real test booking**, please: Umrah Economy, your own WhatsApp number, “Send documents on WhatsApp instead”, “Cash at our Lahore office”. "
    "You should see “Sending your booking…” and then “Booking received!” with a reference, and find it in your staff console.",
    f"**The package facts** asked in the [round 2 pack]({PACK2}) (optional): hotels, nights, meals, room prices, dates and the VIP wording "
    f"for the package pages. Nothing on those pages was invented while they are missing.",
    f"**Seven small questions left from round 2** (optional, listed at the end of the [round 2 pack]({PACK2})): 11 or 12 departure cities, one "
    f"hotel fact per package, the home banner’s photo credit on phones, the phone menu’s WhatsApp and Call buttons, ‘Track’ instead of "
    f"‘Enquire’ in the bar, the PDF brochure label, and the bar’s Call button on tablets. Nothing changes for them until you answer.",
    f"**The staff console [approval page]({CONSOLE})**: 21 questions had no recommended answer and stay open; each holds only the items the "
    f"page names, and the screens keep today’s behaviour, described honestly, until you answer. Your Firebase access is also needed before any "
    f"console batch can go live (see Database rules and backups).",
    "Decided on 3 December and live since 3 December: the invisible fixes; **A1** to **A6**; **B1** (Option A) to **B5**; the two button repairs; the three small repairs; the email repair; the Hajj page note.",
    "Decided on 3 December and live since 4 December: **C1** to **C7** and **S1**; the four small repairs; the phone hint on the four quick enquiry forms.",
]
DECISIONS_INTRO = "Facts and choices nobody else can supply. Each one unlocks the findings beside it."
DECISIONS = [
    {"title": "Which register, and what number?", "refs": ["A02-02", "A10-01"],
     "text": "“Government Registered” is on every page. Tell me the register and the number, and whether “since 2014” and “10K+ travellers” are right. "
             "If a claim cannot be backed, it should come off."},
    {"title": "The real policy wording", "refs": ["A01-08", "A14-02", "A17-06"],
     "text": "Refund, terms, privacy and payment pages each open with a notice that the wording is a placeholder, and the refund policy gives no amounts. "
             "I need your real terms."},
    {"title": "2027, and the Hajj page", "refs": ["A08-03", "A14-11", "A08-04"],
     "text": "May I change 2026 to 2027 in titles and headings? And what should the Hajj page say now that the 30 November registration deadline has passed?"},
    {"title": "One fee for each visa", "refs": ["A19-07", "A09-04", "A14-01"],
     "text": "11 visa pages give two different prices for the same visa, and the UK page quotes a government fee of GBP 115 where gov.uk says GBP 135. "
             "Confirm the fee for each country."},
    {"title": "Should every enquiry form save to your staff console?", "refs": ["A15-03", "A15-05"],
     "text": "Today the hotel, flight, group-ticket, transport and contact forms and the Enquire panel keep nothing unless the visitor sends the WhatsApp "
             "message. Saving them adds records to the live database, so it is your call."},
    {"title": "Should “Book” ask for a bank receipt first?", "refs": ["A15-07", "AQC-04"],
     "text": "Book, Enquire and Request a quote all open a form that will not submit without a bank receipt, before any price is confirmed. And should "
             "the seven tours be bookable online at all? Today they are offered in the booking form with no booking page."},
    {"title": "The words the booking form shows while it sends", "refs": ["A05-02"],
     "text": "Live since 3 December as you approved in A6; tell me if you want any word changed. While sending: “Sending your booking… Please keep this page open until you see "
             "your booking reference.” After 20 seconds with no save: “This is taking longer than usual. Your booking is not confirmed yet. Keep this "
             "page open, or send your details to us on WhatsApp now.” If the save is refused: “We could not send your booking. Your details are "
             "still on this page. Please try again, or send them to us on WhatsApp.” The remaining wording is quoted in the approval pack under A6."},
    {"title": "The mahram rule, and the other rules stated as current", "refs": ["A09-02", "A09-08"],
     "text": "The visa page asks whether women under 45 need a mahram and does not answer; two guides say the opposite of each other. Tell me the rule "
             "you want stated and its official source."},
    {"title": "City agency pages", "refs": ["A08-07", "A13-12"],
     "text": "11 pages present MavensFLY as a travel agency in cities where it has no office. Redirect them into the Umrah city pages, or reword them "
             "as “serving the city from Lahore”? Decide after Search Console shows whether they get clicks."},
    {"title": "Personal accounts on the payment step", "refs": ["A01-15"],
     "text": "Customers are told to pay into two personal “Owner’s accounts” while the page says “official company account”. Keep, relabel or remove?"},
    {"title": "The sign-in page", "refs": ["A03-19"],
     "text": "Sign In and Create account are live and answer “sign-in is not connected in this preview”. Remove the page until it works, or connect it?"},
    {"title": "One spelling of the name, one set of contact details", "refs": ["A13-07", "A02-01"],
     "text": "The name is written at least seven ways, and customer quotations carry two phone numbers and a Gmail address that appear nowhere on the "
             "website. Tell me the one name, number and email to use everywhere."},
    {"title": "The Ramadan instalment offer", "refs": ["A01-04"],
     "text": "Instalments run past the trip, three hotel classes share one price and the enrolment form does not exist. Confirm the real terms or pause the offer."},
    {"title": "Database rules and backups", "refs": ["A17-03", "A05-18", "A05-10"],
     "text": "The rules let a stranger set fields only staff should set on a new record, and no backup was found. You asked that rules are not changed "
             "without approval. Do I have your go-ahead to prepare and test a correction, and to set up a backup? Checked on 3 December: the staff "
             "console’s deploy pipeline has not finished since 2 October, so neither the console’s Firebase copy nor the database rules have been "
             "published since then. A one-line repair of the check that stops it is ready on a branch. Once it passes, the pipeline publishes the "
             "rules in the code to the live database in the same run: they differ from the rules published on 2 October by one 18-line "
             "addition for the quotation wizard (24 November), and nobody can say whether the live rules still match 2 October without "
             "reading them. So the repair waits for this answer, and for a comparison with the live rules "
             "and a test away from the live database first. For the staff console you chose that order on 3 December (compare, test away from the "
             "live database, then release batch by batch with your approval); the comparison needs your Firebase access, or the live rules as text."},
    {"title": "Campaign pages made in the staff console", "refs": ["A05-91"],
     "text": "The console’s Marketing Pages gives each campaign an address on the public site (`/promo/…`), and the public site answers “Page not found” "
             "for it. The pages work only on the staff address. If any advert or message points at one, it is losing visitors today. Should the public "
             "site serve them, or should the console stop offering those links?"},
    {"title": "The old copies of the site", "refs": ["A05-12"],
     "text": "Three older copies still answer on other addresses, and an old staff console still works on two of them. May they be taken down? "
             "Decide this together with the console question BF-123: the console’s catalogue screens (packages, group fares, rates, visas, "
             "website words) show their changes only on these old copies, so taking them down leaves those edits showing nowhere."},
    {"title": "Three old addresses", "refs": ["A07-05", "A13-14"],
     "text": "`/mavensfly-umrah-packages`, `/28-days-umrah-packages` and `/donate-and-apply-umrah-for-free` used to exist. On the fix branches they "
             "forward to `/umrah-packages`. Is that the right destination, and does the free-Umrah programme still run?"},
    {"title": "How you want to collect reviews", "refs": ["A13-09"],
     "text": "Real reviews from real customers, on Google first. I will not write, buy or adapt any. Tell me who asks customers and when."},
]
ACCESS_INTRO = ("For each account: what I found from outside, why it matters, what you gain and what I need. I change nothing in any account without "
                "your approval, I install no second copy of any tag, and I do not touch advertising campaigns or budgets.")
ACCESS = [
    {"name": "Google Search Console", "status": "Blocked",
     "found": "A Google ownership record is in the domain’s DNS, so a property very probably exists. I have no access. Its last recorded reading was 16 November, before the new site.",
     "why": "It is the only place that shows which pages Google holds, which searches show the site and what Google could not read.",
     "benefit": "A true starting point, the sitemap resubmitted, and key pages re-read within days.",
     "access": "Add me as a user, connect it to this session, or send screenshots of Pages, Sitemaps and Performance.",
     "approval": "Reading needs none. Submitting the sitemap and asking for re-reads: your go-ahead."},
    {"name": "Google Tag Manager", "status": "Blocked",
     "found": "Container GTM-55QKTLFW loads on every page and is empty: no tags and no triggers. I read the published container file to confirm it ({{A18-01}}).",
     "why": "It is the switchboard for all counting. Empty, it counts nothing.",
     "benefit": "Visits, WhatsApp taps, call taps and saved forms counted, with where each visitor came from.",
     "access": "Publish rights on the container, or you publish a container I prepare.",
     "approval": "Yes, before anything is published."},
    {"name": "Google Analytics", "status": "Blocked",
     "found": "No Analytics tag fires on the public site. An old Analytics stream still runs on the staff console and two old addresses ({{A18-09}}).",
     "why": "Without it you cannot tell which page or channel brings enquiries.",
     "benefit": "Weekly numbers you can act on.",
     "access": "Editor access to the Analytics property.",
     "approval": "Yes. One tag, installed once through Tag Manager."},
    {"name": "Google Business Profile", "status": "Blocked",
     "found": "Could not be found or checked from outside ({{A13-10}}).",
     "why": "For “travel agency in Lahore” the map listing matters more than the website.",
     "benefit": "Calls, directions and reviews from your own city.",
     "access": "Manager access, or screenshots of the profile.",
     "approval": "Yes, for every edit to the profile."},
    {"name": "Google Ads", "status": "Not started",
     "found": "No Ads tag or conversion on the site. No account access. No campaign was seen or touched.",
     "why": "If adverts run, they are running blind: no enquiry can be traced back to an advert.",
     "benefit": "Only after counting works: knowing which advert sells.",
     "access": "Read access, if you advertise.",
     "approval": "No campaign or budget change is proposed. Conversion tracking only with your approval."},
    {"name": "Bing Webmaster Tools", "status": "Not started",
     "found": "No ownership tag or file on the site. The fast-notify key is restored on the fix branch ({{A07-19}}).",
     "why": "Bing also feeds several AI assistants.",
     "benefit": "A second search engine reading the correct sitemap. About ten minutes of work.",
     "access": "A Microsoft account; it can import from Search Console.",
     "approval": "Yes."},
    {"name": "Microsoft Clarity", "status": "Not started",
     "found": "Not installed.",
     "why": "Free recordings of where visitors tap and where they give up.",
     "benefit": "Shows why a form is abandoned, which numbers alone cannot.",
     "access": "A Microsoft account.",
     "approval": "Yes: it adds a script to every page. Recommended only after Analytics is counting."},
    {"name": "Social profiles", "status": "Not started",
     "found": "The site shows no social link although its contact description promises them, and three differently named profiles were found ({{A13-13, A02-07}}).",
     "why": "Customers and search engines use them to confirm the company is real.",
     "benefit": "One consistent identity.",
     "access": "Tell me which profiles are official.",
     "approval": "Yes, before any link is added."},
    {"name": "Conversion tracking", "status": "Not started",
     "found": "Two events already fire after a real save (a booking and a visa application), with nothing listening. WhatsApp and call taps are not counted ({{A18-10}}).",
     "why": "These are your conversions. Today none is recorded.",
     "benefit": "A weekly count of real enquiries by source.",
     "access": "Comes with Tag Manager and Analytics.",
     "approval": "Yes."},
    {"name": "Cloudflare", "status": "Blocked",
     "found": "It sits in front of the site. Visitor and real-speed figures already exist there and have not been read ({{A18-11}}).",
     "why": "It holds the only real-visitor speed data available today.",
     "benefit": "True speed for visitors in Pakistan, free.",
     "access": "Read access to the dashboard, or screenshots.",
     "approval": "Reading needs none. Any setting change: your go-ahead."},
    {"name": "Coolify (hosting) and Firebase (database)", "status": "Blocked",
     "found": "No access. No backup of the customer database was found ({{A05-18}}).",
     "why": "This is where bookings, passports and receipts are kept.",
     "benefit": "A backup, and a safe place to test before release.",
     "access": "Read access first.",
     "approval": "Yes, for any change. Nothing is ever deleted."},
]
SPECIALISTS_INTRO = ["One paragraph from each specialist, what they found working and what they could not check. The full reports are in the repository."]
