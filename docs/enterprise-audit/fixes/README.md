# Safe technical fixes — batch 1

Branch `claude/homepage-travel-redesign-lceb3b` of the public site repository (`MavensflyHTML`),
eight commits on top of `main` (`8d59e6a`). Written on 2 December, when it was not merged or deployed.
**Live since 3 December 2026 (release 1, merge `f30e1bc`).**

Nothing in this batch changes what a visitor sees, with one exception that is a text bug fix
(the breadcrumb on one page printed `&amp;` instead of `&`).

## What is in it

| # | Commit | What it fixes | Evidence it was broken | How it was checked |
|---|---|---|---|---|
| 1 | `1f43ef9` nginx | No security headers on any response. Old addresses redirected through `http://` first. The server config file could be downloaded at `/nginx.conf`. | `evidence/LIVE.md`: header list of the home page; `/umrah` answers `Location: http://…`; `/nginx.conf` answers 200. | Real nginx with the new config against the current one, 583 addresses: `SERVER-RESPONSES-batch1.md`. No status, content-type or cache change other than the intended ones. |
| 2 | `94a0dd2` entities | Share-preview tags on 64 pages printed `&amp;amp;`; one breadcrumb printed `&amp;` to visitors. | `evidence/INVENTORY.md`, "double-escaped entities". | 139 entities repaired by script; regression check. |
| 3 | `0284c1b` logo | The company logo address in the structured data of 167 pages answered 404. | `curl -I https://mavensflytravel.com/logo.png` → 404. | Every address inside structured data now exists in the folder (1,570 checked on the branch, 0 missing). |
| 4 | `8b26988` banner image | The banner photo is the largest thing painted on 167 pages and was marked "load lazily". | `evidence/LIGHTHOUSE.md`, "Largest element painted". | Regression check; speed comparison. |
| 5 | `559cf2a` fonts | Fonts came from two Google servers through a render-blocking stylesheet. They now come from the site itself (same font files, same rules). | Lighthouse "render-blocking resources" on every page. | Regression check: same fonts, same layout on all 336 page views. |
| 6 | `1281232` lazy images | 175 photographs below the first screen loaded immediately on 166 pages (about 700 KB on the home page). | `evidence/SWEEP.md`, measured in a real browser. | Regression check with every image scrolled into view. |
| 7 | `fe67e52` forms and redirects | 23 form pages lost their "keep out of search" rule in the move to static pages. Three old addresses the previous site redirected answered 404. | Technical SEO report, A07-03 and A07-05. | Local nginx: header on those 23 pages only; three 301s; the 23 pages render exactly as before. |
| 8 | `cc69246` sitemap | Every date in `sitemap.xml` was older than the page it described; an empty page was listed. The Bing/Yandex ownership file was missing. | Technical SEO report, A07-06, A07-16, A07-19. | Valid XML, 132 addresses, each date equals the page's last change. |

## Proof that nothing visible changed

`REGRESSION-batch1.md`: every page (168) opened before and after at phone width (390 px) and desktop
width (1440 px), full page, 336 views. **334 identical; 2 differ, both the intended `&amp;` text
repair on `/umrah-packages/short-umrah-packages`.** "Identical" means: same text, same links, same
images, every element the same colour, font and size and within one pixel of the same position, and
no new console error. A deliberate one-digit colour change was used to confirm the checker catches
changes (it flagged all four test views).

## Measured speed effect (lab)

`SPEED-batch1.md`: Lighthouse mobile settings (simulated slow 4G, 4x CPU slowdown), three runs per
page per copy, alternating, both copies on the same local server. Lab numbers, not real-visitor data.

| Page | First paint before → after | Largest paint before → after | Score before → after |
|---|---|---|---|
| Home | 2.61 s → 0.76 s | 7.44 s → 5.26 s | 72 → 80 |
| Umrah packages | 2.61 s → 0.81 s | 3.81 s → 5.83 s (see note) | 85 → 79 |
| Package detail | 2.45 s → 0.75 s | 3.05 s → 2.55 s | 91 → 97 |
| Visas | 2.61 s → 0.81 s | 3.09 s → 2.76 s | 90 → 96 |

Note on the Umrah packages page: the "before" figure is unstable. In an earlier run of the same test
its three "before" values were 6.3 s, 3.9 s and 6.3 s. With the banner photo loaded lazily, Lighthouse
sometimes counted the heading as the largest element (about 3.9 s) and sometimes the photo (about
6.3 s). After the fix the photo is always counted (about 5.8 to 6.2 s). The honest reading: on this
page the largest-paint time is set by the 323 KB banner photograph and this batch does not change
that. A lighter banner image is a design decision and is in the design proposals.

Blocking time after first paint rises from 0 to between 9 and 88 ms: the page now paints before its
scripts finish instead of after. The scripts do the same work as before.

## What this batch does not do

- It does not make the largest-paint target (2.5 s) on the home page or the Umrah packages page.
  That needs the banner photograph changed (design proposal) and the page cached at the edge
  (Cloudflare setting, owner's account).
- It does not touch forms, prices, wording, the database or the staff console.

## To put it live

Merge the branch into `main` of `MavensflyHTML`; Coolify deploys `main`. After the deploy, run
`python3 tool/enterprise_audit/live_check.py` again and compare with `evidence/LIVE.md`.
To undo: revert the merge commit; the site returns to `8d59e6a`.

---

# Visible bug fixes and button repairs — batches 2 and 3

Branch `claude/visible-bug-fixes-lceb3b` of the public site repository, eleven commits on top of the
batch-1 tip (`cc69246`). Written on 2 December, before the owner's approval. **Live since 3 December
2026: A1 to A6 in release 1 (merge `f30e1bc`), the button repairs and the later repairs in release 3
(merge `c00bbbf`).**

| # | Commit | What it fixes | Pack item | How it was checked |
|---|---|---|---|---|
| 1 | `84702ec` | The Umrah visa page's "Apply — 3 steps" card showed a reference number and saved nothing. The card now sends visitors to the application form that does save, or to WhatsApp. | A1 | `REGRESSION-batch2.md` |
| 2 | `25d1f74` | `/visas` listed every country twice (40 cards) and `/faqs` every guide twice. | A2 | `REGRESSION-batch2.md` |
| 3 | `82b95a8` | "Live URL: /…" printed beside the breadcrumb on 166 pages; the breadcrumb was plain text and is now links. | A3 | `REGRESSION-batch2.md` |
| 4 | `87b8b02` | Builder's notes in customer text: "(live SEO copy)" on 14 visa pages, an untrue "nothing is saved" note on the planner, "Preview copy - not a live booking." in the booking PDF. | A4 | `REGRESSION-batch2.md` |
| 5 | `0fde8a6` | The 228 "Copy" buttons beside the bank details on the 19 visa application pages did nothing. | "Two button repairs" | `functional-batch3.json`: 0 of 228 worked before, 228 of 228 after |
| 6 | `92b3dfc` | A script removed "Book now" from the three Umrah package cards on `/umrah-packages` every time the page opened. | A5 | `functional-batch3.json`; `REGRESSION-batch3.md` |
| 7 | `de12287` | Choosing a tour in the booking form's Package list pointed the address bar at `/book/<tour>`, which answers 404. | "Two button repairs" | `functional-batch3.json`: address after choosing a tour answered 404 before, 200 after |
| 9 | `904126f` | On 15 destination guides the link '<Country> visa for Pakistanis' went to the general Visas page instead of that country's page. | "Three more small repairs" | `functional-batch5.json`: 15 wrong links before, 0 after, every target answers 200 |
| 10 | `754613a` | Six addresses of the previous site answered 'Page not found': `/umrah-packagesdetails`, `/donate-and-apply-umrah-for-free` and four country visa pages. | "Three more small repairs" | `functional-batch5.json`: 404 before, 301 or 302 after; an unknown address still answers 404 |
| 11 | `91ac287` | The hotel, flight, group-ticket and transport forms refused a number typed as +92…, 92…, 0092… and every overseas number. | "Three more small repairs" | `functional-batch5.json`: 9 numbers on 4 forms, before and after |
| 8 | `36bb94a` | The booking form and the 19 visa application forms said "received" and showed a reference before anything was saved; a stalled or refused save left the customer with a confirmation for a booking nobody had. | A6 | `functional-batch4.json` (16 simulated cases); `REGRESSION-batch4.md` |

## Proof for batch 3

- **Functional test** (`tool/enterprise_audit/tests/batch3_functional.cjs`, run against the copy before
  and the copy after): every Copy button on every visa application page is clicked and the clipboard
  read back; the package list is loaded, filtered, cleared, sorted and searched; the booking form's
  Package list is switched to a tour, then to another Umrah package, then the page is reloaded.
  Results in `functional-batch3.json`. No script error on either copy.
- **Every-page regression** (`REGRESSION-batch3.md`): 336 page views, 334 identical, 2 different. The
  two are `/umrah-packages` at phone and desktop width, where the three "Book now" buttons are back.
- After the repair the package list the visitor sees on load is byte-for-byte the list the server
  sends, and the list the script rebuilds after "Clear all filters" is identical to it.

## Proof for the form change (commit 8)

- **Functional test** (`tool/enterprise_audit/tests/sending_state.cjs`): 16 cases on the booking form
  and the UAE visa application form, with saves simulated by the site's own in-memory test switch
  (`window.__MF_FIREBASE_STUB__`), so nothing leaves the browser. Covered: a copy with no database
  wiring (must behave exactly as before); a normal save; a save that never finishes; a refused save
  followed by a successful second try; documents of the wrong kind; a receipt of the wrong kind.
  All 16 behave as designed, with no script error. Results in `functional-batch4.json`.
- **Every-page regression** (`REGRESSION-batch4.md`): 336 page views, all 336 identical. The change
  acts only after Submit, and only when a save will really be attempted.
- **What is written to the database is unchanged**: same records, same fields, same reference format.
  The form never sends twice by itself: the Firebase SDK keeps a pending write and sends it when the
  connection returns, so an automatic retry could create a second booking.
- **Not tested, and it cannot be from here**: a real save into the live database. That needs a
  staging copy or one supervised test booking by the owner.

## Proof for the three later repairs (commits 9 to 11)

- **Functional test** (`tool/enterprise_audit/tests/small_repairs.cjs`, copy before and copy after):
  the visa link on all 19 destination guides is read and its target fetched; 13 addresses are
  requested without following redirects; 9 phone numbers are tried on each of the 4 forms.
- **Every-page regression** (`REGRESSION-batch5.md`): 336 page views, 306 identical. The 30 that
  differ are the 15 destination guides at two widths, and the only difference is where that one
  link goes. Nothing looks different.
- `/donate-and-apply-umrah-for-free` goes to `/umrah-packages` as a default. If the free-Umrah
  programme still runs it needs its own page; that is the owner's to say.

## What batch 3 does not do

- It does not decide whether tours can be booked online. The seven tours are still offered in the
  booking form's Package list and no `/book/<tour>` page exists. That is the owner's decision.
- Files of the wrong kind still get a tick when they are chosen; commit 8 tells the customer after the
  save which documents were not attached, and refuses a wrong kind of receipt with the reason.

## To put it live

Merge `claude/homepage-travel-redesign-lceb3b` (batch 1) first, then this branch, into `main` of
`MavensflyHTML`. If only some pack items are approved, the commits are independent and can be taken
one at a time. To undo: revert the merge commit.

---

# The releases of 3 and 4 December 2026

The owner decided on 3 December: the invisible fixes go live, A1 to A6 are approved, and the design
B1 (Option A) and B2 to B5 is approved. The two button repairs and the three small repairs got no
answer and are in neither release. How the releases go live and how to undo them is in
`../RELEASES.md`. Later the same day the owner gave the go-ahead and approved the remaining repairs,
and everything went live: see the release log there.

## Release 1: branch `claude/release-1-lceb3b` (`dadd9e1`)

Batch 1 (8 commits) + A1 to A6 (cherry-picked from the visible-fix branch, without the five
unanswered repairs) + four more commits:

| Commit | What | Why |
|---|---|---|
| `aa0ee09` | The new on-screen messages can never stop or change a save | Fault injection showed a missing helper could stop a booking being sent |
| `c66d0a9` | `?v=20261203` on every stylesheet and script address | A browser must not mix old and new files after a release |
| `4cac23f` | A stylesheet or script asked for with another release's version is answered `no-store` | The CDN keeps each file a day under its full address; two containers overlap during a deploy |
| `25eb95a` | A record that is saved is never reported as not sent | Found by the independent forms reviewer: a missing visit counter, or a refused 'documents on WhatsApp' marker, sent the customer back to the form although the record was saved, and a second press saved a duplicate |

Independent review, round 1 (three reviewers on forms and data, server and delivery, visible changes
against the approval): no blocking problem. Their findings led to `4cac23f`, `25eb95a`, the
preliminary step `claude/stage-a-lceb3b`, and three additions to the approval pack's A6 text (the
leave-page question, and two messages that had not been quoted).

Proof: every page before and after at phone and desktop width (336 views, only the approved
differences); 16 normal form cases identical in what is saved (14 cases compared record by record
by the reviewer: 0 differences); 22 injected-fault cases pass (before `25eb95a`, 6 of them saved
the booking twice); 38 old/new mixes of scripts and stylesheet in 5 scenarios each, 190 runs, 0
failures; every header on every published file.

## Release 2: branch `claude/release-2-lceb3b` (`e513f39`)

Release 1 + the approved design built on all 168 pages by `tool/enterprise_audit/design/apply_design.py`
+ gzip level 6. Version `20261203.2`.

Independent quality control, round 1 (four reviewers) found, in the prototype the owner had approved:

| Finding | Corrected by |
|---|---|
| BLOCKING: the 18-link phone menu was taller than short screens and could not scroll; WhatsApp and Call could not be reached | The open menu scrolls inside itself; hidden above 900 px where its button does not exist |
| Footer text touched the screen edge; lone column on tablets; small tap targets | Side padding kept; two columns from 641 to 1020 px; 44 px links on touch widths |
| 'Track my booking' and 'FAQ' nowhere above the footer from 901 to 1020 px | They stay in the top bar down to 901 px |
| 'Install the app' could not be opened on a desktop | The link is in the footer as well |
| First screen: buttons behind the bottom bar on short phones; facts past the edge at 320 px | Rules for narrow and for short screens; also for short laptop windows |
| A phone spacing rule changed the height of /about and /tours | Limited to the home page |
| First paint 0.1 s later in the lab (larger stylesheet) | gzip level 6: the stylesheet is smaller on the wire than before the design |
| The 19 visa cards share two link texts | Each link's accessible name adds its country |

Round 2 (three reviewers) and a final sign-off on the last changes followed. The approved look was
compared with the approved pictures pixel by pixel on the approved screen sizes: identical apart
from the footer corrections. Scope: `<head>` identical on all 174 pages apart from the version;
`<main>` changed only on the home page and the visa hub.

Kept out of release 2 although built: a dated note on the Hajj page (the owner has not seen its words).

## Found in review (both repaired since)

- Branch `claude/fix-email-lceb3b` (`fa4b8bb`): the visa forms and the sign-in page refused an email
  address with a dot before the @ (not caused by the releases). 24 test cases. Live since 3 December
  (release 3).
- The trip planner said 'Plan received' whether or not the plan was saved (finding M-183). Repaired by
  C6 in design round 2, after the owner approved its new words: live since 4 December (release 4).

## Release 3: branch `claude/release-3-lceb3b` (`05b058f`), live 3 December

Release 2 + the seven repair commits the owner approved on 3 December (Copy buttons, booking address
guard, 15 guide links, six redirects, +92 numbers, email field, Hajj note) + version `20261203.3`.
Proof: `email_field.cjs` 24 cases; `small_repairs.cjs`; `batch3_functional.cjs` (228 of 228 Copy
buttons); 22 fault cases; every page against release 2 at phone and desktop width: 304 of 336 views
identical, the other 32 the 15 corrected links and the Hajj note; one independent reviewer on all
seven repairs and the merge and undo mechanics: no blocking problem.

## Release 4: branch `claude/release-4-lceb3b` (`539b8b9`), live 4 December

Design round 2 (C1 to C7 and S1), the four small follow-ups from the release review (branch
`claude/followups-lceb3b`) and the phone hint on the four quick enquiry forms, approved on 3 December and
put live on 4 December after the owner's "GO LIVE AND COMPLETE EVERYTHING AS I MENTIONED". Built by
`tool/enterprise_audit/design/round2/build_release.sh` + version `20261203.4`. The checks, what changed
during them and the accepted limits are in `../round2/COMBINE-CHECKLIST.md`; the release log, the live
check and the undo command in `../RELEASES.md`; the lab speed before release in
`../evidence/round2/release-candidate-speed.md` and on the live site after it in
`../evidence/LIGHTHOUSE-after-release4.md`.
