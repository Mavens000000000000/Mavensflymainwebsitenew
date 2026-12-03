# FD: Website catalogue and content flow, end to end (as staff experience it)

Scope: the staff member who keeps the website's packages, prices and words up to date. Every line of admin_packages, admin_group_tickets, admin_services_cms, admin_visas, admin_content_cms and lib/core/utils/export/import_preview.dart was followed into the repository methods they call (admin_providers.dart), the shared readers (lib/data/cms_providers.dart, lib/data/repositories.dart, lib/data/group_tickets_providers.dart), the seed (lib/data/seed_frontend_data.dart), the database rules for these collections (firestore.rules), the old storefront screens that read them, the old prerenderer (tool/seo) and the build that runs it (Dockerfile, .github/workflows/deploy.yml). To answer "does the public website change?", the live public website's own checkout at /home/user/mavensflyhtml was read, read-only, for where it gets its prices and words. Nothing was changed anywhere. 2026-12-03.

Screen ids are from INDEX.json (group G13 unless another group is named). Problem ids (G13-P2) are from the group reports and PROBLEMS.md. Breaks with no screen problem number get this study's own reference, "FD F1" to "FD F12" (listed under "Friction points, ranked"). Owner questions are BF-NN, keep items KP-NNN.

## Summary for synthesis

1. **The link the console promises does not exist.** The live public website, mavensflytravel.com, is 174 hand-written static HTML files in a separate repository with no build step (docs/enterprise-audit/BRIEF.md:21). Its prices and words are typed into its own files: the ten packages and their prices in `assets/js/main.js:84` (`var PKGS=[`) and again in `assets/js/mf-booking.js:55-68`, the booking discount and tax fixed at 0 (`var BK_DISCOUNT_PCT=0, BK_TAX_PCT=0;`, main.js:252), the visa fees in each `visas/<country>/index.html`. It reads none of the Firestore collections or settings this flow writes (packages, groupTickets, categories, services, rates, visas, reviews, faqs, offers, posts, airlines, docRequirements, botRules, settings/pricing, hero, site, bot). Its only database traffic is writing enquiries and bookings and the "track my request" lookup (mf-config.js:66-76). **Nothing saved in Packages & Services, Group Tickets, Services & Rates, Visas or Website Content reaches mavensflytravel.com, today, by any route: not live, not at a build, not by a button.** (FD F1, blocker.)
2. **What the edits do reach:** the OLD Flutter storefront that is still in this repository and still answers at `mavensfly.web.app` and `mavensfly.firebaseapp.com` (evidence/LIVE.md:374-387). That storefront reads every one of these collections live (`.snapshots()`, cms_providers.dart:22-30), so there a change shows within seconds, with no release step. The same repository's old prerenderer (tool/seo) bakes its OWN hard-coded copy of the packages and visas into static HTML (routes.mjs:68, 228) and reads Firestore only for news posts, campaign pages and SEO overrides, and only when a push to `main` triggers a build (deploy.yml:23-41; routes.mjs:26-40). The public site no longer uses that prerender either (BRIEF.md:23).
3. **Every "it is live" sentence in these screens is therefore wrong for the real website**, and staff have no way to tell. Quoted promises: "Everything here shows live on the public site (Services pages)." (admin_services_cms.dart:59-62); "customers see changes instantly" (admin_visas.dart:43-44); "Saved — live now." (admin_content_cms.dart:174, 865, 1110); "It disappears from the public website immediately." (admin_content_cms.dart:359-361); "The package is removed from the backend and the website." (admin_packages.dart:290-291); "The public page will show this package at PKR 0." (admin_packages.dart:702-703). This is the wider form of owner question BF-123.
4. **Prices can be saved wrong without a word** (true even on the old storefront and in the console's own Service Costing page): a rate typed "32,000" is saved as PKR 0 under "Rate saved." (G13-P2, admin_services_cms.dart:462); group ticket price and seats typed with a comma are saved as 0, and 0 seats flips the group to Sold Out (G13-P3, admin_group_tickets.dart:851-869); a visa tier keeps only the digits, so "32000.50" becomes PKR 3,200,050 and "30 days | TBC" becomes PKR 0 (FD F4, admin_visas.dart:309-312). The editors read a typed number in four different ways (see Key numbers); only the package editor, the visa editor and the import accept a comma (admin_packages.dart:690-691, admin_visas.dart:311, import_preview.dart:33-39).
5. **A zero price spreads.** On the old storefront the homepage "from" price for Umrah and Tours is the lowest live package price (marketplace_section.dart:219-225), and the visa "from" price is the lowest visa tier (228-236). One package saved through "Save at PKR 0", or one visa tier saved as 0, makes the homepage say "from PKR 0" for the whole category. The guard's text speaks only of "this package" (FD F5).
6. **Show/hide, reorder and delete are mostly silent.** Package and group-ticket show/hide, every Services & Rates row action, and content show/hide and delete are fire-and-forget writes with no result message (G13-P6, P8, P9, P10). The group-ticket eye and the assistant switch are shown to people the rules refuse, and fail with nothing said (G13-P8, G13-P21). Moving a package works inside whatever filter is on, so it can jump over rows the filter is hiding, and a new package always gets position 0, the same as the first seeded one (FD F7).
7. **There is no undo anywhere and no record of what the old value was.** Deletes say "There is no undo."; visa "Reset to defaults" deletes a hand-made visa outright (G13-P26, BF-73); the team activity feed stores only a one-line summary, never the old and new values (admin_providers.dart:612-621), and show/hide and reorder through `setEnabled`/`setOrder` write no activity line at all (651-659).
8. **The seed buttons put sample data on the storefront.** "Import website content" (Packages, Services & Rates) and "Sync website content" (Dashboard, Super Admin) seed every empty collection, including sample group tickets with 40 seats, status Available, visible, and the note "Sample group — update dates, seats and fare from the admin portal." (seed_frontend_data.dart:120-150; G13-P14, G02-P2, BF-74). The seed never overwrites real data (KP-144).
9. **Two Contact & Footer fields are dangerous or dead** (FD F2, FD F3). "Office address" is saved and read by nothing: the footer prints the address written in code (footer.dart:205, `AppConstants.officeStreet`). "WhatsApp number (92XXXXXXXXXX)" has no check; any value with 11 or more digits replaces the number behind every WhatsApp button on the old storefront (cms_providers.dart:73-76), including a number typed with a leading 0 instead of 92.
10. **Imports add, never update.** Re-importing a package list or a group list creates duplicates (G13-P17, G13-P18); re-importing a rate list adds a second rate under every service and leaves the old price live beside the new one (FD F6, admin_services_cms.dart:270-283).
11. **Hand-offs to make one click (detail at the end):** "Publish to website" with a visible status per item (draft / on the website / changed since publish); one money box everywhere; "Preview on the website" from every editor; "Update prices from file" (match and update, with a before/after preview); "Undo" for show/hide, reorder and delete; one switch for "Assistant on the website" that says who may change it.
12. **Keep** (KP-135 to KP-144): the per-row brochure and fare-sheet PDFs, the Group Tickets KPI strip, cost hidden from non-cost users, the seats-follow-status rule, the "Save with no price?" guard, delete confirmations, the import preview, the fixed visa address, the gates that match the rules, the seed's never-overwrite rule.

Key numbers:
- Sidebar entries in this flow: 5 (Packages & Services, Group Tickets, Services & Rates, Visas, Website Content) plus the Dashboard's "Sync website content"; 38 screens and dialogs (G13-S1 to G13-S38).
- Collections and settings documents this flow writes: 13 collections and 4 settings documents (listed in "Where each saved value goes").
- Of those 17, the live public website reads 0. The old Flutter storefront reads all 17 (one field, "Office address" in settings/site, is read by nothing). The old prerenderer reads 1 of them (`posts`), only at a build.
- Rules for reading a typed number: 4. Comma allowed and anything else refused with a message (package editor, import); anything that is not a plain whole number silently becomes 0 (rates, group tickets, package nights); every non-digit silently dropped (visa tiers); a decimal or silently 0 (Pricing tab).
- Row actions that give no result message: show/hide on 4 screens (packages, group tickets, Services & Rates, content lists), reorder on 2 (packages, Services & Rates), delete on 2 (Services & Rates, content lists).

---

## Where the public website gets these values (the decisive fact)

```
 STAFF CONSOLE (admin.mavensflytravel.com/admin)
   Packages & Services | Group Tickets | Services & Rates | Visas | Website Content
                    |
                    |  every Save, eye, arrow, bin = a direct Firestore write
                    v
            FIRESTORE (project mavensfly)
   packages  groupTickets  categories  services  rates  visas
   reviews  faqs  offers  posts  airlines  docRequirements  botRules
   settings/pricing  settings/hero  settings/site  settings/bot
        |                         |                          |
        | live (seconds)          | only at a build          | NOTHING
        v                         | (push to main)           |
  OLD FLUTTER STOREFRONT          v                          x
  mavensfly.web.app        OLD PRERENDER tool/seo            x
  mavensfly.firebaseapp.com  reads: posts, marketingPages,   x
  (this repo; Firebase copy   seoOverrides                    x
   last published 2 Oct)                                     x
                             packages + visas: its OWN       x
                             copy typed in routes.mjs        x
                                                             x
                                    LIVE PUBLIC WEBSITE  mavensflytravel.com
                                    174 static HTML files, separate repository
                                    prices typed in main.js:84, mf-booking.js:55-68
                                    visa fees typed in visas/<country>/index.html
                                    discount and tax fixed at 0 (main.js:252)
                                    reads from Firestore: only "track my request"
```

How each part was established:

| Claim | Evidence (path:line, quoted) |
|---|---|
| The public site is a separate, hand-written static site | docs/enterprise-audit/BRIEF.md:21: "174 hand-written static HTML files, one folder per URL ... No build step. Live pages are byte-identical to this checkout (verified)." |
| This repository's storefront and prerender are no longer used by the public site | BRIEF.md:23: "The same repo still holds the OLD Flutter storefront and its SEO prerender (`tool/seo`), which the public site no longer uses." |
| Public package prices are typed into the static site | /home/user/mavensflyhtml/assets/js/main.js:83-84: "/* ---------- data (locked facts only) ---------- */ var PKGS=[ {id:'umrah-economy-15',...,price:285000" ; assets/js/mf-booking.js:55-57: "Live package ids + from-prices + kind, copied from the merged build (main.js PKGS)." |
| The booking calculator on the public site ignores settings/pricing | main.js:252: "var BK_DISCOUNT_PCT=0, BK_TAX_PCT=0; /* live settings/pricing defaults; rows show only when > 0 */"; mf-booking.js:89: "var total = p.price * n; /* discount/tax are 0 in this build */" |
| The public site's database use | mf-config.js:66-76: `MF.COLLECTIONS = { bookings, bookingDocuments, bookingNotes, inquiries, hotelRequests, hotelRequestStatus, packages, visas }`. A search of every script for `getDoc`, `onSnapshot` and `MF.firestore` finds only writes (`MF.firestoreAdd` in mf-booking.js:154, mf-enquiry.js:76, mf-plan.js:102, mf-visa.js:128, mf-attribution.js:156) and the track lookup (mf-track.js). The names `packages` and `visas` are listed but never read. No page or script names groupTickets, botRules or any settings document. |
| Visa fees on the public site are typed per page | All 20 `visas/<country>/index.html` pages carry PKR amounts as plain text (6 to 26 each); `visas/uae/index.html`, for example, has PKR 10,000, 15,000, 20,000, 27,000, 32,000, 40,000, 44,000 and 61,000 |
| /admin on the public site goes to the console | /home/user/mavensflyhtml/nginx.conf:77-78: `location = /admin { return 301 https://admin.mavensflytravel.com/admin; }` |
| The old storefront still answers | evidence/LIVE.md:374-387: `mavensfly.web.app` and `mavensfly.firebaseapp.com` return 200 for `/`, `/umrah-packages`, `/visas`, `/contact`, `/package/umrah-economy-15` |
| The old storefront reads live | lib/data/cms_providers.dart:10-12: "Shared CMS streams — consumed by BOTH the public storefront (read) and the admin portal (read/write)."; `_col` uses `.collection(collection).snapshots()` (22-24); packages through lib/data/repositories.dart:41-61 |
| The old prerender keeps its own copy of packages and visas | tool/seo/routes.mjs:1-3: "Mirrors the app's Dart content (lib/data/content/*, lib/data/sample_data.dart); update both when data changes."; routes.mjs:68 `const packages = [`; routes.mjs:227 "// Condensed from lib/data/content/visa_countries_data.dart" |
| The only check of that copy compares it with the sample file, never with what staff saved | tool/build/check_package_consistency.mjs:36-37: `const DART = 'lib/data/sample_data.dart'; const SEO = 'tool/seo/routes.mjs';` |
| The old prerender reads Firestore only for posts, campaign pages and overrides | tool/seo/posts.mjs:122 `const res = await list('posts');`; promo.mjs:44 `fetchRest('marketingPages', slug)`; overrides.mjs:166 `fetchOverrides`; no other `fetchDoc` or `listDocs` call in tool/seo |
| A build happens only on a push to main | .github/workflows/deploy.yml:23-41 (`push: branches: main, master`, `pull_request`, `workflow_dispatch`; no schedule); no file in functions/ or server/ starts a build when content is saved (search for `repository_dispatch`, `workflow_dispatch`, `redeploy`) |

Consequence in plain words: a staff member who changes the Economy Umrah price in "Packages & Services" changes it on mavensfly.web.app within seconds and on mavensflytravel.com never. The price a customer sees on the real website, and the price written into the customer's booking by the real website (mf-booking.js:87-89), stays whatever a developer last typed into the static site's files.

---

## The flow as a diagram (as the console presents it today)

```
 [Sidebar: Packages & Services G13-S1]       [Sidebar: Group Tickets G13-S6]
   "New Package / Service" > editor S3          "New Group Ticket" > editor S8
   row: Move up/down, Download PDF,              row: Fare sheet PDF, eye, Delete
        eye, Delete > confirm S4                 "Import Excel" > S36 > S37
   "Import Excel" > S36 > S37                    (empty) "Add first group"
   (empty) "Import website content" = SEED
          |                                             |
 [Sidebar: Services & Rates G13-S10]           [Sidebar: Visas G13-S16]
   Categories > Services > Rate options (S11)   "New Visa" / row > editor S17
   "Add" per column > S12 / S13 / S14            "Reset to defaults" > S18
   row: Move up, eye, Edit, Delete > S15         (no delete, no reorder)
   "Import Excel" > S36 > S37
   (no categories) "Import website content" = SEED
          |                                             |
 [Sidebar: Website Content G13-S19]  10 tabs
   Reviews S20/S21  FAQs S22  Offers S23  News/Blog S24  Airlines S25/S26
   Booking Docs S27  (list tabs: "Add", eye, pencil, bin > S34)
   Pricing S28  AI Bot S29 (switch + texts + rules S30)  Hero S31  Contact & Footer S32
   (settings tabs: one "Save" each, Super Admin only by the rules)
          |
          v   every action = one direct Firestore write (no gateway, no server step)
   saved in Firestore > old Flutter storefront shows it within seconds
                      > LIVE public website: never (see the section above)
                      > console's own pages that read it: Service Costing (G11-S11)
                        reads package and rate prices; the brochure and fare-sheet
                        PDFs (KP-135) print the saved values for staff to send
```

---
## Step A. A package is added or changed (Packages & Services)

Sidebar "Packages & Services" (admin_dashboard.dart:151), screen G13-S1 `AdminPackagesSection` (admin_packages.dart:40). Shown to `packages.view`; the eye needs `packages.publish` (`_canPublish`, 50-51) and the bin `packages.delete` (52-53). "New Package / Service", "Import Excel", a row tap and the move arrows have no gate in the screen, although the rules need `packages.edit` or `packages.create` (firestore.rules:136-140).

| # | Step | Screen and exact label (path:line) | What happens | Feedback | Where staff trip |
|---|---|---|---|---|---|
| A1 | Open the list | G13-S1 title "Packages & Services", subtitle "Every sellable product — flexible for any service type, fully manual fields." (admin_packages.dart:97-100); search "Search title / type / destination…" (134); "Type" filter (138) | Reads `packages` live through `adminPackagesProvider` (admin_providers.dart:150-156), hidden ones included | Skeleton, plain error with "Try again" (`AsyncSection`, 63-66) | The list shows nothing about the public website: no "on the website since", no "last changed by". The only state shown is a red "hidden" pill (228-231) and a "featured" pill (224-227) |
| A2 | Start a new one | "New Package / Service" (123) | Opens G13-S3 with `barrierDismissible: false` (417-424), title "New Package / Service" (493-495) | none | Offered to view-only roles; their Save then fails silently (G13-P4, G13-P42) |
| A3 | Fill it in | G13-S3: "Service type (any — e.g. Honeymoon Tour)" with suggestions G13-S38 (785, list at 28-38); "Storefront section" "Umrah pages" / "Tours pages" (511-523); "Featured" (533); "Title *" (543); "Price *" (562); "Currency" (570, default 'PKR', 449-450); "Nights (0 = n/a)" (578); hotels, image and gallery URLs, inclusions, exclusions, itinerary, documents, terms, FAQs and custom fields | Nothing until Save | none | "Storefront section", not "Service type", decides whether the package appears under Umrah or Tours on the storefront (`category`, 712; repositories.dart:63-73). "Currency" is free text but every price is shown and charged as PKR (243; booking_screen.dart:99; BF-47). "Nights" typed as "14 nights" is saved as 0 with no message (723; G13-P28). Phone width breaks the form (G13-P29) |
| A4 | Save | "Save" (764) | Title check: snackbar "Give the package a title before saving." (684-688). Price check: commas removed, then "The price is not a number — digits only, e.g. 185000." (690-697). Price 0 or blank opens G13-S5 "Save with no price?" / "The public page will show this package at PKR 0. Continue only if that is intended." / "Save at PKR 0" (698-708). Then `savePackage` writes the WHOLE document with `set()` (admin_providers.dart:662-669, 667), `enabled: e?.enabled ?? true`, `order: e?.order ?? 0` (admin_packages.dart:756-757), and one activity line 'Package "<title>"' (admin_providers.dart:668) | Success: the dialog just closes (762). Failure: nothing; the call is not guarded (759-761), so a refused save leaves the dialog open with no message (G13-P4). No busy state; a second press can write a second package (G13-P5) | The checks appear as snackbars behind the dialog (G13-S3). "The public page will show this package at PKR 0" is wrong twice: the real public site never shows it (FD F1), and on the old storefront the homepage "from" price for the whole category becomes PKR 0 (FD F5, marketplace_section.dart:219-225). A new package is visible at once even for a creator without `packages.publish` (BF-64) |
| A5 | It reaches a website | none | Old storefront: `packagesProvider` keeps `enabled` packages sorted by `order` (repositories.dart:41-61) and shows them on the Umrah, Tours, home and package pages (umrah_packages_screen.dart, tours_screen.dart, home_screen.dart, package_detail_screen.dart) within seconds. Live public site: not at all (FD F1). A new package gets a database-made id (admin_providers.dart:666), so its old-storefront address is /package/<random id>, never in any sitemap | none | Staff cannot see, from the console, any of the three places a package price lives: Firestore, the static site's main.js and mf-booking.js, the old prerender's routes.mjs |
| A6 | Show or hide | Eye, tooltip "Hide from website" / "Show on website" (267), only with `packages.publish` (265) | `saveDoc('packages', id, {'enabled': !p.enabled}, logAs: '"<title>" hidden/published')` (276-279), not awaited | none (G13-P6); the pill changes when the write lands | A dropped connection looks like success. "Hide from website" hides it from the old storefront only (FD F1) |
| A7 | Reorder | "Move up" / "Move down" (247, 254) | `_swapOrder` writes two `order` values (304-310); the swap partner is the neighbour in the FILTERED view (176-180, 251, 258) | none; a failure is not caught (G13-P7) | With a search or type filter on, "Move up" swaps with the neighbouring row on screen and jumps over the rows the filter is hiding. The console sorts by order then title (68-73) but the storefront by order only (repositories.dart:53), so packages sharing one order number (every new package gets 0, 757) can appear in a different order on the storefront than in the console (FD F7) |
| A8 | Delete | Bin "Delete" (283), only with `packages.delete` | G13-S4 "Delete "<title>"?" / "The package is removed from the backend and the website." (287-291), then guarded `deletePackage` (295-296; admin_providers.dart:671-674) | '"<title>" deleted.' or a refusal explained (`runGuarded`) | No undo, no copy kept. "backend" is jargon (G13-P15). Service Costing keeps any cost record linked to the deleted package id (FD F10) |
| A9 | Brochure | "Download PDF" (261) | `printPackagePdf(p)` builds the brochure from the saved values (263) | No busy state or error (G13-P43) | The one reliable way a package reaches a customer today is this PDF, sent by staff (KP-135) |
| A10 | Export | "Excel" (112), "PDF" (118) | `exportSheet('mavensfly-packages.csv', …)` with an "Enabled" column, or the "Packages & Services Catalogue" report (312-347) | none | The export has an "Enabled" column the import ignores (G13-P17) |

## Step B. A group ticket is added or changed (Group Tickets)

Sidebar "Group Tickets" (admin_dashboard.dart:154), G13-S6 (admin_group_tickets.dart:36). Shown to `groupTickets.view`; delete needs `groupTickets.delete` (297). New, edit, import and the eye have no gate (G13-P8). Cost is shown only to the Super Admin and the Accounts department (`seesCost`, 54-56; BF-59, KP-137).

| # | Step | Screen and exact label (path:line) | What happens | Feedback | Where staff trip |
|---|---|---|---|---|---|
| B1 | Open | G13-S6 with KPI strip "Active groups", "Seats available", "Filling fast", "Sold out" (KP-136); filters; "No group tickets yet" with "Add first group" when empty (183, 190) | Reads `groupTickets` live (group_tickets_providers.dart:8-25) | Skeleton, error, "Try again" | The empty text shows also when a filter matches nothing (G13-P13) |
| B2 | New | "New Group Ticket" (117) | Opens G13-S8 with `showDialog` and no `barrierDismissible: false` (481-485) | none | One click outside the dialog discards everything typed (G13-P49) |
| B3 | Fill in | "Trip type" (604), "Class" (627), "Status" (648), "FLIGHT SEGMENTS" (662) with "Airline", "Flight #", "From *", "To *", "Date (15 Sep 2026)" (730), "Departs", "Arrives"; "Seats total" (777), "Seats available" (785), "Cost price (internal)" (cost users only), "Selling price *" (805), "Currency", "Notes", "Terms & conditions (shown on PDF)" | Nothing until Save | none | Dates and times are free text and "From *"/"To *" are not enforced (838-843 keeps a segment if EITHER city is filled; G13-P50). Changing "Trip type" trims segments (G13-P34) |
| B4 | Save | "Save group ticket" (889) | Segments check "Add at least one flight segment." (844-850). Status is recomputed: 0 seats > 'soldOut'; seats above 0 on a sold-out group > 'available'; 'closed' stays (851-859; KP-138, BF-90). Numbers: `int.tryParse(_seatsAvailable.text) ?? 0`, `int.tryParse(_seatsTotal.text) ?? 0`, `int.tryParse(_cost.text) ?? 0`, `int.tryParse(_sell.text) ?? 0` (851-852, 866-869), no comma removal. Then `saveDoc('groupTickets', id, ticket.toMap())` (882-885) | 'Group ticket saved.' (886), dialog closes (887); a refusal is explained and the dialog stays | **"118,000" is saved as 0 and "40 seats" or "4O" as 0 seats, which silently turns the group into Sold Out (G13-P3).** The status the staff member chose is overruled with no message (G13-P33). No busy state |
| B5 | It reaches a website | none | Old storefront: `publicGroupTicketsProvider` shows every enabled ticket that is not 'closed' (group_tickets_providers.dart:28-33) on the Group Tickets page, sorted by `order` then newest (17-22). Live public site: its group-tickets/index.html is static text (FD F1) | none | There are no move arrows for group tickets: a new ticket gets `order: 0` (876) and the order on the storefront cannot be changed from the console |
| B6 | Show or hide | Eye "Hide from website" / "Show on website" (282) | `saveDoc('groupTickets', id, {'enabled': …})` (291-294), not awaited, offered to everyone | none (G13-P8) | For a role the rules refuse (`groupTickets.edit`, firestore.rules:214), the eye does nothing and says nothing |
| B7 | Delete | "Delete" (299), `groupTickets.delete` only (297) | G13-S9 "Delete group ticket?" / '"<airline> <route>" will be removed from the backend and the website.' (303-307); guarded delete (309-313) | '<route> deleted.' | No undo |
| B8 | Fare sheet | "Fare sheet PDF" (277) | `printGroupTicketPdf(t)` (279) | none | KP-135 |
| B9 | Import | "Import Excel" (99) | G13-S36 > G13-S37; each valid row `saveDoc('groupTickets', null, …)`: always a NEW ticket (446-473); numbers here DO accept commas (420-421); unknown trip type becomes one-way (422-427; BF-121); the status is taken from the file and NOT recomputed from seats (467-470) | "<n> record(s) imported." | Re-importing duplicates every group (G13-P18). The same "118,000" that the editor saves as 0 is read correctly by the import: two rules on one screen |

## Step C. A service rate is added or changed (Services & Rates)

Sidebar "Services & Rates" (admin_dashboard.dart:157), G13-S10 `AdminServicesCms` (admin_services_cms.dart:18). Shown to the Super Admin and the Visas, Hotels, Ticketing and Transport departments, matching `isServiceDept()` (firestore.rules:146-156).

| # | Step | Screen and exact label (path:line) | What happens | Feedback | Where staff trip |
|---|---|---|---|---|---|
| C1 | Open | Header "Services & Rates" / "Categories › services › rate options. Everything here shows live on the public site (Services pages)." (57-63); three columns G13-S11: "Categories", "Services", "Rate options" | Reads `categories`, `services`, `rates` with `.value ?? []` (32-37) | No loading or error state (G13-P11) | A slow or failed read looks like an empty price list, and then "Import website content" is offered (79-94). The header's promise is false for the live site (FD F1) |
| C2 | Pick | Click a category, then a service; "Select a category" / "Select a service" until then | Filters in memory (40-45) | Selected row tinted | Three columns side by side do not fit a phone (G13-P30) |
| C3 | Add or edit a rate | Column icon "Add" (518) or row "Edit" (579) > G13-S14 "New Rate" / "Edit Rate" (427): "Label (e.g. 28 Days Visa)" (434), "Price PKR" (440), "Detail (e.g. 3–7 working days)" (445) | "Save" runs `saveDoc('rates', …)` with `pricePkr: int.tryParse(price.text.trim()) ?? 0` (454-468, 462) | "Rate saved." (468); the dialog stays open with the reason on refusal | **"32,000" or "Rs 32000" is saved as PKR 0 and the message still says "Rate saved." (G13-P2).** On the old storefront the Services page then shows the rate at PKR 0 (category_screen.dart:156, 187) |
| C4 | Add a category or service | G13-S12 "New Category" (298): "Title (e.g. Umrah Visa)", "Short subtitle", "Owning department"; G13-S13 "New Service" (365): "Title (e.g. Saudi Umrah Visa)", "Description", "Photo URL (optional)" | `saveDoc('categories'|'services', …)`; a new category gets `order` = the current time in seconds (343), so it goes last | "Category saved." / "Service saved." | No required fields. On the old storefront homepage a new category is shown under All Services only if no word of four letters or more in its title matches a word of the eight built-in service titles (marketplace_section.dart:85-194, 245-260). A new category called "Hajj Packages" would not appear there, because "package" is in "Umrah Packages" (89); nothing in the console says so |
| C5 | Reorder | Row "Move up" (557) | `setOrder(collection, id, orderOf(items[i - 1]) - 1)` (562-563; admin_providers.dart:658-659), not awaited | none (G13-P10) | There is no "Move down". No activity line is written |
| C6 | Show or hide | Row eye "Disable (hide from site)" / "Enable" (568-573) | `setEnabled(collection, id, …)` (admin_providers.dart:651-656), not awaited | none (G13-P10) | Five different ways to say hidden across the group (G13-P40). No activity line |
| C7 | Delete | Row "Delete" (585) | G13-S15 'Delete "<label>"?' / "This service/rate disappears from the public website immediately. There is no undo." (588-596); then `deleteDoc` not awaited (597-601) | none (G13-P10) | The same text is shown when deleting a whole category, whose services and rates are left behind (G13-P35, BF-71) |
| C8 | Import | "Import Excel" (70) | G13-S36 > G13-S37. Categories and services are matched by title and reused (225-269); every row with a "Rate label" ADDS a new rate (270-283), price with commas removed (276-278) | "<n> record(s) imported." | **Re-importing a price list to change prices leaves the old rate and the new rate both live under each service** (FD F6). The count mixes categories, services and rates in one number |
| C9 | Export | "Excel" (77) | mavensfly-services-rates.xlsx | none | — |

## Step D. A visa is added or changed (Visas)

Sidebar "Visas" (admin_dashboard.dart:160), G13-S16 `AdminVisasScreen` (admin_visas.dart:17). Super Admin or the Visas department (firestore.rules:198-200).

| # | Step | Screen and exact label (path:line) | What happens | Feedback | Where staff trip |
|---|---|---|---|---|---|
| D1 | Open | G13-S16, no title; "Visa rates, requirements and covers — customers see changes instantly. "Visa is charged as per number of days" — manage the day tiers per visa." (43-45); one card per visa with "POPULAR" (93) and a subtitle of tiers or "no rates set" (101-103) | `visaProductsProvider` merges saved visas OVER the built-in country list by address (cms_providers.dart:103-126) | Skeleton, error, "Try again" (25-32) | Staff cannot tell which visas are built-in, which are changed, which were added by hand (G13-P47). A hidden visa is shown only by a crossed-eye icon (69-75). "customers see changes instantly" is false for the live site (FD F1) |
| D2 | New or edit | "New Visa" (53), row "Edit" (109) or tap > G13-S17 "New Visa" / "Edit <country>" (162) | `showDialog` without `barrierDismissible: false` (121-125) | none | A click outside loses the typing (G13-P49) |
| D3 | Fill in | "Visible" (177), "Popular" (186), "Country / destination *" (190), "URL slug * (e.g. uae — cannot change later)" (194-203, locked when editing: KP-142), "Visa type …", "Processing time", "Length of stay", "Cover photo URL (https://…)", "Rates by days — one per line as: 30 days | 32000" (208-210), "Required documents — one per line", "Overview (customer-facing)", "Note banner (optional)" | Inline "Required" and "Lowercase letters, numbers and dashes only" | Inline | "URL slug" is jargon (G13-P38). A line without "|" is dropped silently (306; G13-P24) |
| D4 | Save | "Save" / "Saving…" (258) | Each tier price: every character that is not a digit is removed, then read, else 0 (309-312). `saveDoc('visas', slug, visa.toMap())` with merge (317-319) | Success: the dialog closes, no message (320). Failure: "Save failed: <raw error>" (321-325; G13-P27) | **"32,000" works, but "32000.50" becomes PKR 3,200,050 and "30 days | TBC" or "30 days | on request" becomes a PKR 0 tier, with no message** (FD F4). On the old storefront the lowest tier of all visas becomes the homepage visa "from" price (marketplace_section.dart:228-236). **A New Visa whose address is already used ("uae") silently replaces that visa (G13-P25)** |
| D5 | Hide | "Visible" switch inside the editor (174-177), then Save | `enabled` saved with the rest | as D4 | No eye on the list; hiding needs opening the editor |
| D6 | Restore or delete | "Reset to defaults" (250), edit only > G13-S18 "Reset <country> to defaults?" / "Every price tier, processing time and document requirement typed for <country> is deleted and the built-in defaults come back. This cannot be undone." / "Reset" (231-239) | `deleteDoc('visas', slug)` (242-247) | "<country> reset to defaults." (247) | For a visa added by hand there is no built-in version, so "Reset" deletes the visa outright while saying defaults "come back" (G13-P26, BF-73). There is no other way to delete a visa, and no way to reorder (popular first, then A to Z, cms_providers.dart:110-113) |

## Step E. Website words are added or changed (Website Content, the six list tabs)

Sidebar "Website Content" (gated `content.edit`, admin_dashboard.dart:230), G13-S19 `AdminContentCms` (admin_content_cms.dart:17): a scrolling tab bar of ten tabs "Reviews", "FAQs", "Offers", "News/Blog", "Airlines", "Booking Docs", "Pricing", "AI Bot", "Hero", "Contact & Footer" (30-41), with no page title or explanation. The six list tabs share one list, G13-S33 `_CrudList`; their collections are writable by `canEditContent()` (firestore.rules:161-205).

| # | Step | Screen and exact label (path:line) | What happens | Feedback | Where staff trip |
|---|---|---|---|---|---|
| E1 | Open a list tab | G13-S20 Reviews (collection 'reviews', 442), G13-S22 FAQs ('faqs', 907), G13-S23 Offers ('offers', 947), G13-S24 News/Blog ('posts', 991), G13-S25 Airlines ('airlines', 581), G13-S27 Booking Docs ('docRequirements', 708) | Live read of the collection (cms_providers.dart:45-58, 91-97) | Skeleton; error "Could not load the <collection> list" with the database name, no "Try again" (297; G13-P48); empty "Nothing yet — the site shows its built-in content until you add items here." | Reviews sent in by customers arrive hidden (`enabled == false` is required for a customer's review, firestore.rules:163-171) and are only greyed, not marked "waiting for approval" (G13-P19) |
| E2 | Add or edit | "Add" (290) or pencil > dialog: G13-S21 "New Review" (fields to "Stars (1–5)", 478; "Add photo / screenshot", 523; "Image too large (max 600 KB).", 508); G13-S35 "New FAQ" (919), "New Offer" (961, "Target path (/umrah-packages)", 966), "New Post / Announcement" (1003); G13-S26 "New Airline" ("Upload logo (PNG best)", 657); "New Required Document" ("Required for bookings of", 739) | "Save" runs `runGuarded(onSave, success: …)` and closes only on success (427-429) | "Saved." / "Review saved." (565) / "Airline saved." (692) / "Booking document saved." (776); a refusal keeps the dialog open with the reason (KP-140) | No required fields and no checks (G13-P36); stars outside 1-5 are clamped silently (G13-P37). A new item gets `order` = the current time in seconds (240-242), so it goes to the end and cannot be moved: these lists have no reorder at all (G13-P45) |
| E3 | Show or hide | Eye, tooltip "Hide from site" / "Show on site" (331-333) | `setEnabled(collection, id, …)` (334-337), not awaited | none (G13-P9) | No activity line (admin_providers.dart:651-656). Pencil and bin have no tooltip (G13-P39) |
| E4 | Delete | Red bin > G13-S34 "Delete this item?" / "It disappears from the public website immediately. There is no undo." (355-362) | `deleteDoc(collection, idOf(item))` not awaited (364-365); the activity line reads "<collection>/<id> deleted" (admin_providers.dart:648) | none (G13-P9) | The message is false for the live site (FD F1). After the fact nobody can tell which review or FAQ was deleted: the log keeps only a database id |
| E5 | It reaches a website | none | Old storefront, within seconds, enabled items only: reviews (home_screen.dart:884, reviews_screen.dart:62), FAQs (faq_screen.dart:21, home_sections.dart:936), offers (home_sections.dart:38), news (news_screens.dart:24), airlines (home_sections.dart:813), booking documents (booking_screen.dart:324). The old prerenderer also turns enabled news posts into static pages, at the next build only (posts.mjs:120-131). Live public site: never (its reviews/, faqs/ and news/ pages are hand-written) | none | — |

## Step F. Website settings, the booking calculator and the assistant switch (Website Content, four settings tabs)

All four write `settings/<doc>` through `saveSettings` (admin_providers.dart:1887-1900), which the rules allow only to the Super Admin (firestore.rules:832-835), while the tabs open for every `content.edit` holder (G13-P20).

| # | Step | Screen and exact label (path:line) | What happens | Feedback | Where staff trip |
|---|---|---|---|---|---|
| F1 | Booking calculator | G13-S28 Pricing: "Booking price calculator" (827), "Applied live in the booking summary: subtotal − discount, then tax on the remainder. Set 0 to hide a line." (830), "Tax %" (838), "Discount %" (845), "Save" (894) | `saveSettings('pricing', {taxPct: double.tryParse(...) ?? 0, discountPct: …})` (856-860) | "Saved — live now." (865) or "Nothing was saved: <error>" (887), which for a non-Super-Admin reads "Bad state: permission-denied: …" (G13-P20) | "8,5" or "8 %" saves 0 with "Saved — live now." (G13-P22). The old storefront applies it to every package booking (booking_screen.dart:328-332, 97-109). **The live public site never does: `BK_DISCOUNT_PCT=0, BK_TAX_PCT=0` (mavensflyhtml main.js:252).** A second tax setting exists in Accounts "Tax & Charges" (BF-44) |
| F2 | Assistant on or off | G13-S29 AI Bot: "Assistant on the website" with an unlabelled Switch (130-138) | `repo.saveSettings('bot', {'enabled': v})` straight from `onChanged`, not awaited (136-137) | none. The switch shows the stored value, so a refused change simply springs back (G13-P21) | **Shown to every content editor; only the Super Admin can change it; nobody else is told why it will not stay.** The old storefront hides the chat bubble when `enabled` is false (assistant_widget.dart:326-328). The live public site has no part that reads this switch (FD F1) |
| F3 | Assistant texts | "Greeting message" (152), "Fallback (when the bot has no answer)" (159), "Save texts" / "Saving…" (195) | `saveSettings('bot', {greeting, fallback})` (167) | "Saved — live now." (174) / "Nothing was saved: <error>" (186) | Same Super Admin rule as F2 |
| F4 | Assistant rules | "Automation rules" (202), a list of `botRules` in a fixed 420px box (210-212; G13-P44); G13-S30 "New Rule": "Keywords (comma separated)" (227), "Bot reply" (228) | As E2 to E4 (`canEditContent()`, firestore.rules:188-190) | "Saved." | Rules are editable by content editors while the switch and texts above them are not: one card, two permission levels, no sign of which is which |
| F5 | Homepage headline | G13-S31 Hero: "Homepage hero text" (56), "Headline (use \n for line break)" (58), "Sub-headline", "Headline (Urdu, optional)", "Sub-headline (Urdu, optional)"; "Leave a field empty to use the built-in default." (1084) | "Save" writes every field, trimmed (1102-1106) | "Saved — live now." (1110) / "Nothing was saved: …" (1132) | Fields stay blank until the settings document arrives (1066-1073) and Save is live meanwhile, so a fast Save can blank the live headline (G13-P23). "use \n for line break" is programmer wording (G13-P38) |
| F6 | Contact and footer | G13-S32 Contact & Footer: "Contact, footer & socials" (66): "WhatsApp number (92XXXXXXXXXX)" (68), "Phone shown on site", "Footer company description", "Facebook URL", "Instagram URL", "TikTok URL", "Office address" (74) | As F5, into settings/site | As F5 | **"WhatsApp number" has no check.** On the old storefront any value with 11 or more digits replaces the number behind every WhatsApp button (cms_providers.dart:73-76; app_constants.dart:44), so "0325 7359610" (11 digits, no 92) is accepted and used (FD F3). **"Office address" is saved and read by nothing:** the footer prints the address written in code (footer.dart:205, `AppConstants.officeStreet`) and settings/site is read only by the footer (footer.dart:25) and this form (FD F2). On the live public site the number and address are typed into each page (FD F1) |

## Step G. Many items at once (CSV import with its preview)

Shared by Packages ("Import Packages & Services", admin_packages.dart:354-414), Group Tickets (admin_group_tickets.dart:416-479) and Services & Rates (admin_services_cms.dart:206-287). Also used by Leads & CRM (outside this flow).

| # | Step | Screen and exact label (path:line) | What happens | Feedback | Where staff trip |
|---|---|---|---|---|---|
| G1 | Start | "Import Excel" on G13-S1 (107), G13-S6 (99), G13-S10 (70) > G13-S36: "Upload an Excel-compatible CSV file. Start from the sample template so the columns match — extra columns are ignored." (import_preview.dart:85-89); column chips with " *" for required (91-99) | none | none | The button says Excel; the file must be CSV |
| G2 | Template | "Sample template" (109) | `downloadImportTemplate` (110-111) | none | **The template downloads as .xlsx; "Choose file" accepts only .csv or .txt, so the filled-in template cannot be picked (G13-P1)** |
| G3 | Choose | "Choose file" (115) | `pickCsvRows()` (122) | "The file has no data rows below the header." (128) | — |
| G4 | Preview | G13-S37 "Preview — <title>" (206): "<n> valid row(s) ready · <m> row(s) with problems" (232), per-row errors such as "Row 4: Title is empty, Price PKR must be a number", first 12 valid rows | Number columns accept commas (`requiredNumber`, `optionalNumber`, 33-39) | In the dialog | The preview never says whether a row will CREATE a new item or UPDATE an existing one. It always creates (G13-P17, G13-P18, FD F6) |
| G5 | Import | "Import <n> row(s)" (316) | Calls the screen's `onImport` (322): packages `savePackage` with id '' (admin_packages.dart:387-409), group tickets `saveDoc(…, null, …)` (admin_group_tickets.dart:447-473), rates `addDoc('rates', …)` (admin_services_cms.dart:271-281); one write per row, in sequence, all visible at once | "<n> record(s) imported." (328) or "Import failed: <raw error>" (335) | A failure part-way leaves the first rows written and the message says only "Import failed" (G13-P41). Imported packages are visible at once (`enabled` defaults true, travel_package.dart:71) and the file's own "Enabled" column is not offered as an import column (G13-P17) |

## Step H. The "seed" buttons (Import website content, Sync website content)

| # | Step | Screen and exact label (path:line) | What happens | Feedback | Where staff trip |
|---|---|---|---|---|---|
| H1 | From an empty package list | G13-S1 empty state "No packages in the backend yet" / "Import everything currently shown on the website with one click, then edit freely — or start from a blank package." / "Import website content" (admin_packages.dart:150-171) | `seedFrontendData()` (159): for each of `packages`, `categories` (with services and rates), `groupTickets`, `docRequirements` that is EMPTY, writes the built-in sample data (seed_frontend_data.dart:21-173) | "<n> records imported from the website content." (164-165); no error handling (G13-P14) | Also shown when a filter matches nothing (G13-P12). "everything currently shown on the website" means the old storefront's built-in samples, not the live site's prices (FD F1) |
| H2 | From an empty price list | G13-S10 "Import website content" while there are no categories, including while still loading (admin_services_cms.dart:79-94) | Same seed | Same | Can be pressed during a slow load; harmless only because the seed checks emptiness first (KP-144) |
| H3 | From the Dashboard | G02 greeting banner "Sync website content", Super Admin only (admin_dashboard_home.dart:265-288) | Same seed | "Website content is already in the backend." or "<n> records imported from the website content." (278-282) | "Sync" suggests it updates the website; it only fills empty collections (G02-P3). If Group Tickets has been emptied, it puts sample groups back (BF-74) |
| H4 | What the seed publishes | none | Sample group tickets: each Umrah route with `seatsTotal: 40`, `seatsAvailable: 40`, `status: 'available'`, `notes: 'Sample group — update dates, seats and fare from the admin portal.'`, no dates (seed_frontend_data.dart:120-150), visible by default (`enabled = true`, group_ticket.dart:104) | none | On the old storefront these appear at once as bookable groups with no dates (G02-P2, G13-P14). Packages are seeded with `order` 0 to n (seed_frontend_data.dart:27-31) |

---
## Where each saved value goes

"Old storefront" is the Flutter storefront in this repository, still answering at mavensfly.web.app and mavensfly.firebaseapp.com. "Old prerender" is tool/seo, run only inside a build. "Live site" is mavensflytravel.com.

| Console screen (id) | Written to | Who may write (firestore.rules) | Old storefront reads it (live) | Old prerender | Live site | Console's own readers |
|---|---|---|---|---|---|---|
| Packages & Services (G13-S1, S3) | `packages/{id}`, whole document (admin_providers.dart:667) | create: packages.edit or .create; change of `enabled`: also packages.publish; delete: packages.delete (134-144) | yes: repositories.dart:41-88 (Umrah, Tours, home, package page, booking, homepage "from" price) | no: own copy, routes.mjs:68 | no: main.js:84, mf-booking.js:58-68 | Service Costing G11-S11 (admin_finance_saas.dart:281); brochure PDF |
| Group Tickets (G13-S6, S8) | `groupTickets/{id}` | create: groupTickets.edit or .create; update: .edit; delete: .delete (208-215) | yes: group_tickets_providers.dart:28-33 (Group Tickets page) | no | no: group-tickets/index.html is static | fare-sheet PDF |
| Services & Rates (G13-S10 to S15) | `categories`, `services`, `rates` | Super Admin or a service department (146-156) | yes: category_screen.dart:22-187, marketplace_section.dart:258-260, hero_search.dart:98 | no | no | Service Costing G11-S11 (rates, admin_finance_saas.dart:282) |
| Visas (G13-S16 to S18) | `visas/{slug}` (merged over the built-in list) | Super Admin or Visas (198-200) | yes: visa_assistance_screen.dart:23, visa_country_screen.dart, visa_apply_screen.dart, marketplace_section.dart:228-236 | no: own copy, routes.mjs:228 | no: visas/<country>/index.html | — |
| Reviews, FAQs, Offers, Airlines, Booking Docs (G13-S20 to S27) | `reviews`, `faqs`, `offers`, `airlines`, `docRequirements` | canEditContent() (161-205) | yes (Step E5) | no | no | — |
| News/Blog (G13-S24) | `posts` | canEditContent() (187) | yes: news_screens.dart:24 | **yes, at the next build only** (posts.mjs:120-131) | no: news/index.html is static | — |
| Pricing (G13-S28) | `settings/pricing` | Super Admin only (832-835) | yes: booking_screen.dart:328-332 | no | no: main.js:252 fixes both at 0 | — |
| AI Bot (G13-S29, S30) | `settings/bot`, `botRules` | settings: Super Admin; rules: canEditContent() | yes: assistant_widget.dart:56-68, 110-111, 326-328 | no | no | — |
| Hero (G13-S31) | `settings/hero` | Super Admin | yes: home_screen.dart:419-493 | no | no | — |
| Contact & Footer (G13-S32) | `settings/site` | Super Admin | yes, except "Office address": footer.dart:25-35, cms_providers.dart:73-76 | no: its own WHATSAPP and OFFICE_ADDRESS (routes.mjs:43, 57-65) | no | — |
| (no screen) | `seoOverrides/{route}` | canEditContent() (181-183) | no | yes, at the next build (overrides.mjs:1-20, 166) | no | none: "what does not exist yet is a console screen that writes it" (cms_providers.dart:162-164) |

When a change shows, in plain words:
- On the old storefront: within seconds, for everyone, with no review step and no "publish" button. Every save is a publication.
- In the old prerender's static HTML: only news posts, campaign pages and SEO overrides, and only after the next push to `main` builds and deploys (deploy.yml:23-41). The console has no button that starts a build and does not say when the last one ran. That pipeline has not succeeded on `main` since 2 October (BL-baseline.md:30).
- On the live public website: never. A developer has to edit the static site's files by hand.

## Reorder, show/hide, delete, restore: one table

| Action | Packages (S2) | Group tickets (S7) | Services & Rates (S11) | Visas (S16/S17) | Content lists (S33) |
|---|---|---|---|---|---|
| Reorder | "Move up"/"Move down", inside the filtered view, failure not caught (admin_packages.dart:247-258, 304-310; G13-P7, FD F7) | none (new ones get order 0, admin_group_tickets.dart:876) | "Move up" only, not awaited (admin_services_cms.dart:557-564; G13-P10) | none (popular, then A to Z) | none (G13-P45) |
| Show/hide | eye, publish right, not awaited, no message (276-279; G13-P6) | eye, no gate, not awaited, no message (291-294; G13-P8) | eye "Disable (hide from site)", not awaited, no message, no log (568-573; G13-P10) | "Visible" switch inside the editor, then Save (admin_visas.dart:174-177) | eye "Hide from site", not awaited, no message, no log (admin_content_cms.dart:331-337; G13-P9) |
| Delete | confirm, guarded, message (287-296) | confirm, guarded, message (303-313) | confirm, NOT awaited, no message (588-601; G13-P10); a category leaves its services and rates behind (G13-P35, BF-71) | no delete; "Reset to defaults" deletes a hand-made visa (G13-P26, BF-73) | confirm, NOT awaited, no message (355-366; G13-P9) |
| Restore | none | none | none | "Reset to defaults" restores a built-in visa (242-247) | none |
| Undo | none anywhere | | | | |
| Record kept | save, show/hide: activity line with the title (admin_providers.dart:668; admin_packages.dart:278-279); a move: "packages updated" twice (saveDoc default, admin_providers.dart:633) | save, show/hide, delete: activity line with the route (885, 293-294, 312) | save and delete: line with the label (admin_services_cms.dart:346, 407, 467, 599-600); show/hide and order: none | save and reset: "visa <country>" (admin_visas.dart:246, 319) | save: line with the item for reviews, airlines, rules (admin_content_cms.dart:245, 564, 691), otherwise "<collection> updated"; delete: "<collection>/<id> deleted" (admin_providers.dart:648); show/hide: none |

The activity feed stores who, department, action and a one-line summary (admin_providers.dart:612-621) and is read as the latest 80 entries (admin_providers.dart:428-438) on the Dashboard and CRM Insights. It never stores the old value, so even the Super Admin cannot tell what a price was before someone changed it.

---

## Friction points, ranked

### Blocker

1. **FD F1. The console does not reach the live public website, and says it does.** Nothing this flow saves reaches mavensflytravel.com (section "Where the public website gets these values"). Staff are told "Everything here shows live on the public site" (admin_services_cms.dart:59-62), "customers see changes instantly" (admin_visas.dart:43-44), "Saved — live now." (admin_content_cms.dart:174, 865, 1110) and "It disappears from the public website immediately." (359-361). A staff member who lowers a price for a promotion, hides a sold-out group, or removes a wrong FAQ believes the customer now sees it; the customer does not. The live site's booking form writes its own typed price into the customer's booking (mf-booking.js:87-89), so a booking can arrive in the console at a price the console no longer shows. Related: BF-123 (asks this for some settings only), AUDIT.md section 5 (this flow was unmapped).
2. **G13-P2. A rate typed "32,000" is saved as PKR 0 under "Rate saved."** (admin_services_cms.dart:462). Seen on the old storefront's Services page and in Service Costing.
3. **G13-P3. Group ticket price and seats typed with a comma are saved as 0; 0 seats makes the group Sold Out** (admin_group_tickets.dart:851-869), with "Group ticket saved."
4. **G13-P4. Package Save fails with no message** for the roles that are offered the editor but may not save (admin_packages.dart:759-761).
5. **G13-P8, G13-P21. The group-ticket eye and the "Assistant on the website" switch are shown to people the rules refuse** and do nothing, silently (admin_group_tickets.dart:291; admin_content_cms.dart:136-137).
6. **G13-P25. "New Visa" with an address already in use silently replaces that visa** (admin_visas.dart:317-319).
7. **G13-P1. The import template is .xlsx and the import takes only .csv** (import_preview.dart:109, 122).

### Major

8. **FD F4. Visa tier prices keep only the digits.** "32000.50" saves PKR 3,200,050; "30 days | TBC" saves PKR 0; both with the dialog simply closing (admin_visas.dart:309-312, 320). A 0 tier becomes the old storefront's homepage visa "from" price (marketplace_section.dart:228-236). Related G13-P24, G13-P27.
9. **FD F5. One zero price becomes the whole category's "from" price.** The homepage Umrah, Tours and visa "from" prices are the lowest live price (marketplace_section.dart:219-236). "Save at PKR 0" (admin_packages.dart:704) warns only about "this package". KP-139 keeps the guard; its words must name the homepage effect.
10. **FD F6. Re-importing a rate list adds a second rate beside every existing one** instead of updating the price (admin_services_cms.dart:270-283). The old price stays live. Same family as G13-P17 (packages) and G13-P18 (group tickets).
11. **FD F3. "WhatsApp number (92XXXXXXXXXX)" has no check and, on the old storefront, re-points every WhatsApp button** once it has 11 or more digits (admin_content_cms.dart:68; cms_providers.dart:73-76).
12. **FD F2. "Office address" is saved and shown nowhere** (admin_content_cms.dart:74; footer.dart:205). Staff who correct the address believe it is corrected.
13. **FD F7. Reorder is unpredictable.** Packages move within the filtered view; new packages and new group tickets all get position 0 (admin_packages.dart:757; admin_group_tickets.dart:876); the console breaks ties by title (admin_packages.dart:68-73) and the storefront does not (repositories.dart:53), so the console's order can differ from the storefront's. Group tickets, visas and the six content lists cannot be reordered at all (G13-P45).
14. **FD F8. No undo and no old value anywhere** (admin_providers.dart:612-621, 651-659). Deletes say "There is no undo."; a wrong price change cannot be traced back to what it was.
15. **Silent row actions:** package show/hide (G13-P6), package reorder (G13-P7), content show/hide and delete (G13-P9), every Services & Rates row action (G13-P10).
16. **G13-P11.** Services & Rates has no loading or error state; a slow read looks like an empty price list and offers the seed.
17. **G13-P14, G02-P2, BF-74.** The seed buttons publish sample group fares (40 seats, no dates) to the old storefront.
18. **G13-P17, G13-P18, G13-P41.** Imports never update, lose status and flight numbers, and hide a half-finished import.
19. **G13-P20, G13-P22, G13-P23.** The four settings tabs open for content editors but only the Super Admin can save; a mistyped percent saves 0; Hero can be saved blank before it has loaded.
20. **G13-P26, BF-73.** "Reset to defaults" deletes a hand-made visa.
21. **G13-P33, G13-P49, G13-P50.** Group status is overruled without a word; the group and visa editors close on a stray click; dates are free text.
22. **G13-P19, G13-P35, G13-P36.** Waiting customer reviews are not marked; deleting a category leaves its services behind; content forms have no required fields.
23. **FD F10. Service Costing (G11-S11) reads the catalogue's selling prices** (admin_finance_saas.dart:281-282) and links costs by item id: a comma-zero rate shows a selling price of 0 there, and a deleted or re-imported item loses its cost record.
24. **Responsive:** the package, group-ticket and Services & Rates screens do not fit a phone (G13-P29 to G13-P32).

### Minor

25. **FD F9.** Four labels for one action: "Hide from website" (packages, group tickets), "Disable (hide from site)" (Services & Rates), "Hide from site" (content lists), "Visible" (visas). G13-P40 counts five ways to say "hidden".
26. **FD F11.** Package "Currency" is free text while the list, the booking and the homepage treat every price as PKR (admin_packages.dart:243, 720-722; booking_screen.dart:99; BF-47).
27. **FD F12.** The old prerender carries a third copy of package and visa prices that is compared only with the sample file (check_package_consistency.mjs:36-37), never with what staff saved; and `seoOverrides` can be written only in the Firebase console (cms_providers.dart:162-164). Both matter only while the old prerender is used.
28. G13-P15 ("backend"), G13-P16 ("Excel"/"PDF"/"Import Excel"), G13-P37, G13-P38 (jargon: "URL slug", "Target path", "Hero", "AI Bot", "use \n for line break"), G13-P39 (icons without tooltips), G13-P43 (exports without busy state), G13-P44 (420px bot rules box), G13-P47 (untitled Visas page), G13-P48 (database names in error messages).

## Hand-offs that should become one click

| # | Today (clicks and places) | One click the redesign should offer | Uses |
|---|---|---|---|
| 1 | Change a price in the console; ask a developer to change main.js, mf-booking.js and the page's HTML; no one confirms both match | "Publish to website" on each item and each list, with a per-item status: Draft / On the website / Changed since published, and the date and person of the last publish. Needs the missing link (next section) | Firestore item + a publish step that writes the live site's data |
| 2 | Type a price in four kinds of box with four rules | One money box everywhere: accepts "32,000" and "Rs 32,000", flags "32000.50" and "TBC" inline before Save, shows the number it understood ("PKR 32,000") | G13-P2, G13-P3, FD F4, G13-P22 |
| 3 | Save, then open the storefront in another tab to check | "Preview on the website" from every editor, showing the card, the homepage "from" price and, for visas, the tier table as customers will see them | the existing storefront widgets |
| 4 | Export, edit, re-import: duplicates | "Update prices from file": match on title or id, show "<n> will change, <m> new, <k> unchanged" with old and new price side by side, then apply | import preview (KP-141) |
| 5 | Eye, arrow, bin with no message and no undo | Every row action ends in a message with "Undo" for a few seconds; delete moves the item to "Recently removed" for a period the owner chooses | G13-P6 to P10, FD F8 |
| 6 | "Assistant on the website" springs back silently for most staff | One labelled switch that shows "Only the Super Admin can change this" to everyone else, and the result when it does change | G13-P21 |
| 7 | Hide a sold-out group: open, set seats 0, save; or press the eye | "Mark sold out" on the row, which keeps the seats-follow-status rule (KP-138) | BF-90 |
| 8 | "Import website content" / "Sync website content" fill every empty list, groups included | Seed per section, with a list of what will be added and the sample group fares left out unless ticked | KP-144, BF-74 |
| 9 | Change the office address in Contact & Footer: nothing happens | Either remove the field or make it the one source for the footer and every page; say which pages show it | FD F2 |

## The link between the console and the public static website that does NOT exist today

Said plainly:

- **There is no link at all from the console to mavensflytravel.com.** Not live (the static site reads none of these collections), not at a build (the static site has no build step: BRIEF.md:21), and not by a button (no console screen, server job or gateway action writes the static site's files or starts its deployment). Packages, group tickets, service rates, visas, reviews, FAQs, offers, news, airlines, booking documents, the booking calculator (fixed at 0), the homepage headline, the contact details and the footer on the real website are all typed by hand into the static site's repository. The real website has no chat assistant for the AI Bot tab to switch: its /travel-assistant page offers WhatsApp ("Chat with us — +92 325 7359610") and loads only main.js and the group-c, group-e and group-g scripts, none of which mentions an assistant, a bot or keywords.
- **The only live link from the console goes to the old Flutter storefront** (mavensfly.web.app, mavensfly.firebaseapp.com), which reads the same collections in real time.
- **The only build-time link goes to the old prerender** (tool/seo), which the public site no longer uses, and covers just news posts, campaign pages and SEO overrides.
- The link that does exist runs the other way: the live site writes enquiries and bookings into Firestore (mf-booking.js:154, mf-enquiry.js:76) and reads one thing back, the request tracker (mf-track.js).

What has to be decided before the redesign draws a "Publish" button: which of the two websites customers should see these values on, and therefore whether the console writes the static site's data (a publish step) or the static site starts reading Firestore. That is an owner decision (suggested question below), not a design choice.

## Owner questions this flow touches

- **BF-123** Settings that may no longer reach the public website. This study answers it for the whole catalogue: none of it reaches the live site. Suggested wider question for the owner: "Should prices and words changed in the console appear on mavensflytravel.com? (a) Yes, add a Publish step; (b) No, the static site stays hand-edited and the console's catalogue screens are labelled 'internal only'; (c) Retire the catalogue screens."
- **BF-44** Tax % and Discount % can be changed in two places (and, on the live site, in neither).
- **BF-47** Package prices shown as PKR whatever the currency (FD F11).
- **BF-59** Group ticket cost hidden by department, not permission.
- **BF-64** A new package goes live without the publish right.
- **BF-71** Deleting a category leaves its services and rates behind.
- **BF-73** "Reset to defaults" deletes a hand-made visa.
- **BF-74** "Sync website content" re-creates sample group tickets.
- **BF-90** Group ticket status follows the seats left.
- **BF-121** Group ticket import guesses the trip type.
- New, not yet in BF (for the owner list): should "Office address" in Contact & Footer drive the footer, or be removed (FD F2)? Is a visa tier with no price ("TBC") allowed, and how should the website show it (FD F4)? Should the homepage "from" price ignore packages and tiers at PKR 0 (FD F5)?

## What the redesign must keep

- **KP-135** Per-row "Download PDF" brochure and "Fare sheet PDF" (designs unchanged). Today these are the most reliable route from the catalogue to a customer.
- **KP-136** Group Tickets KPI strip counting all tickets while the list count follows the filters.
- **KP-137** Group ticket cost hidden from non-cost users in the list, editor, Excel and PDF.
- **KP-138** Status follows seats: 0 seats is Sold Out, Closed stays manual (explain it on screen: G13-P33).
- **KP-139** "Save with no price?" guard, the "not a number" check, the package editor that cannot be closed by a stray click, free-text type with suggestions.
- **KP-140** Confirmation before every delete and the visa reset; dialogs stay open with the reason when a save is refused.
- **KP-141** The import flow: template, required-column check, per-row errors with row numbers, preview, only valid rows written.
- **KP-142** A visa's address cannot change after creation; saved visas override built-ins by address.
- **KP-143** Row gates follow the rule keys (packages.publish, packages.delete, groupTickets.delete).
- **KP-144** The seed never overwrites a collection that has data.

## Hard constraints this flow touches

- PDF designs: package brochure (`package_pdf.dart`) and group fare sheet (`group_ticket_pdf.dart`), and the `exportPdf` report with its MF-RPT- reference. Restyle the buttons only.
- The seats-follow-status rule (admin_group_tickets.dart:851-859).
- Collection names, document shapes and ids, because the old storefront, the old prerender (`posts`, `seoOverrides`) and Service Costing read them: `packages` with `enabled` and `order`, `groupTickets`, `categories` with `dept`, `services` with `categoryId`, `rates` with `serviceId` and `pricePkr`, `visas/{slug}`, `settings/pricing|bot|hero|site`.
- Database rules for these collections (firestore.rules:134-216, 832-835): the screens' gates must keep matching them (KP-143). These rules have not been published since 2 October (BL-baseline.md:30), so the live rules may differ from the file read here.
- `check_toolbars.mjs`: several header rows here are Row plus Spacer or Expanded and must be rebuilt as Wrap (G13 report).
- `check_glyphs.mjs`: no U+2192 arrow in labels.
- No gateway action and no pricing calculation lives in these screens; a "Publish" step would be new server work, not a redesign of these screens.

---

## Technical part (for developers)

- **Writes.** All through `AdminRepo` on the client, no gateway: `saveDoc` (merge set or add, then an `activity` line; admin_providers.dart:624-634), `addDoc` (638-643), `deleteDoc` (645-649), `setEnabled` and `setOrder` (plain `update`, no activity line; 651-659), `savePackage` (full `set`, 662-669), `deletePackage` (671-674), `saveSettings` (merge set into `settings/<doc>`, permission-denied turned into a StateError sentence; 1887-1900).
- **Un-awaited calls.** admin_packages.dart:276 (eye), admin_group_tickets.dart:291 (eye), admin_services_cms.dart:562, 572, 598 (order, eye, delete), admin_content_cms.dart:136 (assistant switch), 334 (eye), 364 (delete). `_swapOrder` awaits its writes but is called from `onPressed` with nothing catching (admin_packages.dart:251, 258).
- **Number parsing.** `int.tryParse(x.replaceAll(',', ''))` in the package editor (691, 717-718) and every import (import_preview.dart:33-39; admin_packages.dart:396; admin_group_tickets.dart:421; admin_services_cms.dart:276-277); `int.tryParse(x) ?? 0` with no comma removal in the rate editor (admin_services_cms.dart:462), the group ticket editor (admin_group_tickets.dart:852, 866-869) and package nights (admin_packages.dart:723, and import 398); `replaceAll(RegExp(r'[^0-9]'), '')` for visa tiers (admin_visas.dart:309-312); `double.tryParse(...) ?? 0` for Pricing (admin_content_cms.dart:858-860).
- **Readers.** `_col` reads every document and sorts in the app, "No Firestore orderBy: a missing sort field would silently EXCLUDE the document" (cms_providers.dart:19-30); `packagesProvider` filters `enabled` and sorts by `order` only (repositories.dart:49-53) and, when the collection is empty, returns an empty list with an MF-ALERT log line rather than the samples (54-58); `visaProductsProvider` merges overrides by slug and sorts popular first then country (103-126).
- **Old prerender.** Run in the Docker build after `flutter build web` (Dockerfile:59, 114); `check_package_consistency.mjs` (Dockerfile:96-104) compares routes.mjs with sample_data.dart only. Firestore is read over public REST with the browser key (firestore-rest.mjs:1-17). The sitemap date is the build date (routes.mjs:26-40).
- **Live static site** (/home/user/mavensflyhtml, read only): PKGS in assets/js/main.js:84; PACKAGES in assets/js/mf-booking.js:58-68 with `price` used for the booking total (87-89); BK_DISCOUNT_PCT and BK_TAX_PCT fixed at 0 (main.js:252); visa tier price read back from the rendered `<select>` text (mf-visa.js:52-61); Firestore use limited to adds and the tracker (mf-config.js:66-76, mf-firebase.js:105-113).
- **Deploy state.** The Firebase deploy (the copy at mavensfly.web.app and the database rules) has not succeeded on `main` since 2 October (BL-baseline.md:30-32); the console image at admin.mavensflytravel.com is built separately from the Dockerfile. This study read the code in the repository, which may differ from what is running on either host.

## Files read for this flow

- lib/features/admin/admin_packages.dart (1-834), admin_group_tickets.dart (36-200, 208-320, 380-490, 540-894), admin_services_cms.dart (18-290, 418-616), admin_visas.dart (17-330), admin_content_cms.dart (17-256, 257-436, 438-780 labels, 792-900, 903-1030 labels, 1030-1147).
- lib/core/utils/export/import_preview.dart (1-343, focused on 33-39, 70-128, 206-336).
- lib/features/admin/admin_providers.dart (150-156, 425-438, 590-674, 1880-1900); admin_dashboard_home.dart (255-295); admin_finance_saas.dart (264-300).
- lib/data/cms_providers.dart (1-168), repositories.dart (1-162), group_tickets_providers.dart (1-34), seed_frontend_data.dart (1-176); models travel_package.dart, group_ticket.dart, content/content_models.dart (fromPricePkr), cms_models.dart (Post).
- Old storefront readers: lib/features/home/marketplace_section.dart (85-275), home_screen.dart (419-493, 884), home_sections.dart (38, 813, 936), hero_search.dart (98), services/category_screen.dart (22-187), booking/booking_screen.dart (95-110, 320-332), assistant/assistant_widget.dart (32-68, 110-111, 326-328), core/widgets/footer.dart (22-45, 165-220), core/constants/app_constants.dart (16, 39-68), visas screens (enabled filter).
- firestore.rules (126-216, 826-835).
- tool/seo/firestore-rest.mjs, prerender.mjs (1-80), routes.mjs (1-110, 224-290, 570-766, 1356-1450), posts.mjs (1-140), overrides.mjs (1-60, 160-188), promo.mjs (39-61); tool/build/check_package_consistency.mjs (1-60); Dockerfile; .github/workflows/deploy.yml (20-45).
- /home/user/mavensflyhtml (read only): assets/js/main.js (80-90, 252), mf-booking.js (50-92), mf-config.js (60-90), mf-firebase.js, mf-visa.js (1-61), nginx.conf (70-80), visas/uae/index.html (prices), group-tickets, news, reviews, faqs index pages (headings and scripts).
- docs/enterprise-audit/BRIEF.md (1-60), evidence/LIVE.md (363-387); docs/admin-redesign/AUDIT.md (sections 1, 4, 5), audit/G13-catalog-content.md, BF-business-flags.md (BF-44, 47, 59, 64, 71, 73, 74, 90, 121, 123), KP-keep-list.md (KP-135 to KP-144), BL-baseline.md, INDEX.json (G13 screens and problems, G02-P2, G02-P3, G11-S11), FA, FB and FC for form.
