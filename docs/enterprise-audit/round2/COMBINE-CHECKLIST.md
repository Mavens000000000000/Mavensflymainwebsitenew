# Round 2: checklist for combining the approved proposals

Nothing here runs until the owner has answered the round-2 pack. It collects every point the builders and the independent checkers raised that only matters when the approved proposals are put together on one copy of the site.

## 1. Build the combination

- Start from a clean checkout of what is live (`main` of MavensflyHTML), not from an old branch.
- `python3 tool/enterprise_audit/design/round2/combine.py <checkout> <approved ids>`: it applies them in the fixed order C3, C2, C7, C1, C5, C6, C4, S1, runs each twice, and stops if a second run changes anything. All eight together were combined cleanly on 3 December (new C3, final C7).
- Before release, fix the one C2 item left for this step: on a 390 px phone with the filter panel open, the result-count line can briefly cover the 'Search, filter and sort' button and, just after opening, the first row of price buttons.

## 2. Release mechanics the checkers flagged

- **Cache stamps.** Run the release tool's `asset_version.py` so that every page's `?v=` on `site.css`, `r2-c2.css`, `r2-c7.css`, `r2-c2.js`, `main.js` and `mf-plan.js` carries the new release stamp. Without it, a returning visitor could get the new HTML with yesterday's stylesheet or script for up to a day (nginx caches CSS and JS for 86,400 s). C7's checker showed what old `main.js` does on new package pages: a script error, because `#dFact1` is gone.
- **S1 pictures.** Upload all 13 new files (10 AVIF photographs, the phone Kaaba file, the two lossless WebP logos). A missing file breaks the picture: the browser does not fall back to the JPEG when a `<source>` answers 404. After release, confirm on the live site that `.avif` answers `Content-Type: image/avif` and `.webp` answers `image/webp`.
- **The automatic design check.** `tool/enterprise_audit/tests/design_checks.cjs` compares the height of "ten pages outside the redesign". Update its page list for every page an approved proposal changes on purpose: C1 (inner banner pages), C2 (`/umrah-packages`), C4 (text-heavy pages at 1440 px), C5 (`/visas/uae`, `/flights` at 390 px), C6 (`/umrah-packages` length row), C7 (`/package/umrah-economy-15`). `/hajj-packages` already differs from the old reference because of the Hajj note released on 3 December.

## 3. Verify the combination (not each proposal alone)

- Every route at 320, 360, 390, 412, 768, 1024, 1366 and 1440 px: no sideways scrolling, no clipped text, no script error, every image loads. Pre-checked on 3 December with all eight combined after the C1, C5 and C7 fix rounds, at 360 and 1440 px: 336 page views, 0 sideways scrolling, 0 script errors, 0 failed requests (the not-found test page answers 404 as intended).
- Forms: `sending_state.cjs` and `sending_state_faults.cjs` (22 faults, 0 failures), planner states.
- Pictures (S1 with C2 and C7): no photograph fetched in two formats on any page; filter and sort taps on `/umrah-packages` fetch nothing new. Pre-checked on 3 December with all eight combined (before the C1, C5 and C7 fix rounds): 336 page views, 0 photographs fetched twice, 0 pictures fetched that today's page does not fetch, picture data 52% of today's.
- Keyboard: Tab order on the package pages from 1021 px (C7 booking card), the breadcrumb focus ring on every banner (C1), one WhatsApp mark per button (C1 with C3), touch targets of 44 px on the table links (C5).
- Speed: Lighthouse before and after on the home page, `/umrah-packages`, `/hajj-packages`, two booking pages and two package pages.
- Search: `<head>` byte-identical on every page except the one stylesheet line on `/umrah-packages` (C2) and the ten package pages (C7).

## 4. Final screenshots

Take today-versus-combined pairs where proposals meet: the C2 filter box and the Enquire panel with C6's 16 px fields; the package price strip with C3's bar and C7's strip; inner banners with C1's button and C3's WhatsApp mark; tables (C5) inside C4's reading column on laptops; the home page (C3 bar and S1 files only).

## 5. Going live

Only with the owner's explicit word ("go live: yes"), as in the three December releases: merge to `main`, let the host deploy, then verify the live site file by file and route by route, and keep the one-command rollback ready.
