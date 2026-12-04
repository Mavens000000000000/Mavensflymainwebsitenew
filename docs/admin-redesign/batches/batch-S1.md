# Batch S1: safety repairs, quotations

4 December 2026. Local branch `console/batch-S1` in the worktree `/home/user/mf-console-s1`, cut from `886afab` (batch 0.1 included). Nothing was pushed, merged, deployed or dispatched. No login, token or live credential was used, and nothing in Firebase, Firestore or Drive was read, changed or deleted. Plan: PLAN.md §6.2 (S1 rows) and §6.3 item 2, D3 §2.0 and §2.2; the implementation plan and its critique were written in the session scratchpad (`PLAN-batch-S1.md`, `CRITIQUE-S1.md`, and the final `PLAN-batch-S1-final.md` with every critique finding applied).

**Review round (4 December, from 08:25 UTC):** three reviews of 27f37e9 found faults in S1's own new UI and in its notes and pictures; every finding is answered in "Review findings and what was done" below. Lib fixes in ffb1bba and 4bb3a7a; pictures retaken and notes corrected in the docs commit after them.

**G03-P1 added (4 December, from 09:25 UTC):** the line "Saving these changes gives this quotation a new number." was held by mistake; the owner's answer BF-01-now ("Yes", 3 December) covers it. Built in a07303a, under BF-01-now; section "G03-P1 under BF-01-now" below has where and when it shows, the tests, the checks and the pictures.

## Changelog (business words)

Quotation and booking lists scroll to every row and to the page buttons; the builder asks before you leave unsaved work (the back arrow and Esc on the first step), and does not close at all while a save is still running; a new or duplicated quotation can no longer silently replace your unfinished draft, and saving another quotation no longer deletes it; the save result shows on every step, and its short message no longer covers the buttons at the bottom; vouchers you issued stay listed until the page is reloaded and show on their booking row (point at the number to see it whole); the new question and buttons are readable in dark mode; on a quotation that already has a number, and on any quotation once it has been saved, the line "Saving these changes gives this quotation a new number." sits under "Save quotation" (your answer BF-01-now; whether a re-save should keep the number is still your question BF-01).

**Not in this batch:** the browser's Back button (also a phone's back button, since the console is a web page) is not caught yet; that comes with the console's addresses in batch 9.

## What was done

| Repair | Problem | What changed | Commit |
|---|---|---|---|
| R1 + R2 | G04-P1, G04-P2 | Quotations: the page header (title, filters, Refresh, New quotation) stays; the KPI strip, continue card, numbering notice and table scroll together. Confirmed bookings: the intro and the table scroll together; the module header and tab bar stay. Loading and error unchanged. | 9df7629 |
| R3 | G03-P4 | "Leave without saving?" (Keep editing / Leave without saving; Keep editing has the focus, Esc and a tap outside keep editing) when work would be lost: a saved quotation with changes, a new one after it got its number in this sitting, a pending same-number retry, or a new one while the stored-draft choice is pending. The check counts the fields the PDF prints but the save payload does not carry (remarks, agent, agent code, document title, theme, language). A status change is not an unsaved change. A new quotation with autosave running still closes at once. `confirmDialog` gains `cancelLabel` and `focusCancel` (defaults unchanged); `confirmLeave` is the shared helper. | c9f5ddb |
| A3 | critique finding 2 (pre-existing) | The 4 s autosave compares the same fingerprint, so a change to remarks, agent, agent code, title, theme or language alone is autosaved too. Slot key, envelope, timing, on-close write and slot clearing unchanged. Its own commit so the lead can drop it alone. | 4780f3d |
| R4 | G03-P3, G04-P5 | While a stored draft waits for the person's choice nothing autosaves (tick and on-close); the offer now also appears for Duplicate. Banner: "You have an autosaved draft for <customer> (<type>, saved <age>). This quotation is not autosaved until you choose." Buttons "Start new (replaces that draft)" and "Restore draft" (pinned, unchanged), below the sentence in a Wrap. Chip "Autosave paused" in the banner's neutral colours while pending, hidden after a save made while pending. A save clears the slot only when it is this quotation's own: not while the offer is pending, never from a builder on a saved quotation (critique finding 1, not in the audit). "Continue building" passes `resumesAutosave` and behaves as today. | 795d64e |
| R5 | G03-P2 | The save result box (KP-006 words unchanged: progress, "Not saved. …" with "Retry save with the SAME number", "Saved. Quotation number: …", the PDF warning) moved, not copied, above the step content outside its scroll. Toasts: "Quotation saved as <number>." and "Save failed. The reason is at the top of the page." | c383dcd |
| R6 | G04-P29 | "Issued this session" held above both tab sets per signed-in person (lower-cased email) until reload; the sentence now ends "…for re-download and sharing until this page is reloaded. …". A booking row shows its last voucher issued this session under the booking number (tooltip "Voucher issued this session"). | fa2acef |
| R7 | G03-P1 | **Built under BF-01-now** (first held by mistake). On the step with "Save quotation", directly under the button, in the builder's small-note style (`AppType.bodySmall`, `cc.warning`, right-aligned under the button, wrapping at 390): "Saving these changes gives this quotation a new number." Shown whenever the next save takes a new number, that is whenever the quotation has a number (`_header.quotationNo` not empty): opened from the list or a booking with one, or saved in this sitting (from the moment the save succeeds). Never on a new quotation before its first save lands, also not while a same-number retry waits (that retry keeps the issued number). Words only: `_save`, the payload, the gateway call, numbering, pricing, stored fields, PDFs and the language gate unchanged. | a07303a |
| Size | | `CONSOLE_PART_ALLOWANCE` 0 → 849 (the measured growth), dated comment naming batch S1; B-S1-1. | 45c0c8f |
| Review fixes | the three S1 reviews (section "Review findings" below) | No leaving while a save runs (toast "Still saving. You can leave once the result shows at the top of the page."); the restore offer, Sheets notice and save result scroll in their own box once the step would keep less than 200 px (two thirds of a region under 300 px); the save toasts float above the action bar at every width; in the console's dark mode the leave dialog (`confirmDialog`, every caller), the restore offer and the save result take the console's own theme (in light, and inside the console, the theme is the one they had: the light pictures of F4a and F5 are byte-identical before and after this change); the booking-row voucher marker's tooltip carries the full number ("Voucher MFLY-VCH-… issued this session"). | ffb1bba, 4bb3a7a |
| Size | | `CONSOLE_PART_ALLOWANCE` 849 → 1,145 (+296 B measured for the review fixes); B-S1-9. | ffb1bba, 4bb3a7a |
| Size | | `CONSOLE_PART_ALLOWANCE` 1,145 → 1,160 (+15 B measured for G03-P1); B-S1-13. | a07303a |

Untouched (checked by `git diff 886afab --stat`): numbering formats, pricing, voucher money rules, error codes, every adapter call and payload (`QuotationDraft.toJson`, the gateway actions), `quotation_draft_store.dart`, `quotation_adapter.dart`, `app_table.dart`, the document/PDF code and both themes, `print_language.dart`, `lib/core/**`, `firestore.rules`, `functions/`, `server/`, `pubspec.*`. Files changed under `lib/`: `admin_quotation_list.dart`, `admin_quotation_bookings.dart`, `admin_quotation_builder.dart`, `widgets/admin_ui.dart`.

## Tests

Before touching each file the rule pins were checked: `RP-rule-pins.json` names none of the four files, and no file under `tool/rules/` or `tool/build/` names them, so no rig string was at stake; the test pins (PLAN-batch-S1 section 4) were kept word for word. No existing test changed.

New file `test/quotation_s1_safety_test.dart`, 38 tests (24 with the repairs, 8 with the review fixes, 6 with G03-P1; fake adapter, in-memory draft store; table memory and the session voucher map reset before each test). `_scrollTo` now first checks that the page has a vertical scroller at all ("the page cannot scroll"), so T1-T3 fail with that reason instead of "Bad state: No element" when a page cannot scroll:

| Test | Proves | Fails without the repair |
|---|---|---|
| T1/T2 (1440, 390) | list: row 50, pager, row 60 reachable; New quotation stays | yes (all 4 failed on 886afab) |
| T3 (1440, 390) | bookings: row 50, pager, row 60 reachable; tab bar stays | yes |
| T4 | saved, edited: Esc on step 1 and the back arrow ask with "Your changes to MFLY-UMR-2026-0012 will be lost."; Keep editing stays; Esc on step 2 goes back a step with no dialog (KP-014); Leave leaves | yes |
| T4b | Ctrl+S still saves after Keep editing (KP-014); once saved, back leaves at once and the list reloads showing the saved row (KP-021) | yes |
| T5 | saved, unchanged: back leaves at once, also after a status change | no (guard) |
| T6 | new with autosave: back leaves at once, on-close autosave keeps the work (KP-001) | no (guard) |
| T13a | after upsert_failed, back asks ("…MFLY-UMR-2026-0007…", KP-005) | yes |
| T15a | animations off: no scale or slide above the leave dialog | yes |
| T17 | saved: a Remarks-only change asks | yes |
| T18 | new: a Remarks-only change is autosaved on the next tick | yes (on c9f5ddb) |
| T7 | fresh new + stored draft: nothing autosaves, "Autosave paused"; "Start new (replaces that draft)" resumes autosave | yes |
| T8 | leaving while pending asks and says "Your autosaved draft for Old Customer is kept."; the slot is untouched | yes |
| T9 | a save while pending keeps the slot and hides the chip; with no stored draft a save clears the slot (KP-001) | yes |
| T10 | Duplicate + stored draft: offer shown, nothing autosaves; the copy has no number, Draft, no payments, the viewer as preparer, no retry number (KP-019) | yes |
| T10b | Duplicate, then Restore draft brings the stored draft | yes |
| T10c | Duplicate of a Sheets-only record: the refusal word for word (KP-019) | no (guard) |
| T11 | Continue building: no offer, autosaves into the same slot | no (guard) |
| T16 | saving an existing quotation keeps the unfinished new draft | yes |
| T12 | Ctrl+S on step 2: "Saved. Quotation number: …" once and hit-testable there; toast | yes |
| T13 | failure on step 1: "Not saved." once, hit-testable, toast; upsert_failed on step 2: retry hit-testable, second call carries MFLY-UMR-2026-0007 | yes |
| T15b | animations off: the toast does not scale in; the only stock SlideTransition between the page and the toast (the SnackBar's swipe-to-dismiss) stays at offset zero | yes |
| T14 | voucher kept across the inner tab switch and a module tab switch; shown on its booking row (tooltip "Voucher MFLY-VCH-2026-0001 issued this session", changed with the words in ffb1bba); another person sees none | yes: the checks review ran it on 886afab without the reset call; it fails at the booking-row voucher number and, without that, at "Issued this session" after the tab switch |
| T19 | new quotation, save still running: the back arrow and Esc do not leave, toast "Still saving. …"; after the save answers, the slot is cleared (KP-001) and back leaves | yes (on 27f37e9) |
| T20 | saved quotation, edited, save still running: back shows no "will be lost" dialog and does not leave; the save lands; back then leaves at once | yes |
| T21 (390x640, 390x844, 844x390) | stored-draft offer plus a same-number retry: the step keeps 200 px (two thirds of a region under 300 px); the retry is reachable and sends MFLY-UMR-2026-0007 | yes |
| T22 (390, 1440) | the save toast's surface ends above "Next", which stays hit-testable | yes |
| T23 | console dark mode: "Start new (replaces that draft)", "Retry save with the SAME number", the leave dialog's title, message, "Keep editing" and "Leave without saving" all at 4.5:1 or better | yes |
| T24a | a quotation opened from the list: the exact words "Saving these changes gives this quotation a new number." once on the last step, below the button; none on steps 1 and 2; Save sends no number and the loaded record's own payload (`toJson` equal); the line stays after the save | yes |
| T24b | a brand-new quotation: no line before its first save; shown once the save succeeds; none on the step before (no Save there); a second press sends the same call (no number) and the same payload | yes |
| T24c | a new quotation whose save failed: no line; after `upsert_failed`, with the same-number retry waiting: no line; once the retry lands (it sends MFLY-UMR-2026-0007): shown | yes |
| T24d | a Duplicate (no number): no line | no (guard) |
| T24e (390 light, 390 dark) | the line inside the screen, under the button, hit-testable, no overflow on the last step at 390; text at 4.5:1 or better on the bar (light #8A5A00 on white 5.93:1, dark #E9B44C on #121F30 8.78:1) | yes |

"Fails without the repair" was checked by running the file with `lib/` at the previous commit (`git stash push lib`), never by editing tests.

## Checks on the batch head

Every heavy command waited for the speed-measurement gate first (it was blocked once, 06:33 to about 06:51 UTC, and clear every other time). Logs are in the session scratchpad (`console/s1/logs/`).

| # | Check | Result |
|---|---|---|
| 1 | `flutter analyze --no-pub` | exit 0, "No issues found!" |
| 2 | `flutter test --no-pub --exclude-tags golden` | exit 0, "+1335: All tests passed!" (1,311 + 24 new) |
| 3 | five guards (`check_glyphs`, `check_toolbars`, `check_contrast`, `check_motion`, `check_package_consistency`) | 5 of 5 exit 0. New strings are ASCII; no U+2192 and no U+203A added. |
| 4a | ten pipeline checks (`density`, `dialog_actions`, `glossary`, `vouchers`, `deadfields`, `owner_docs`, `campaign_fields`, `sharing`, `intake`, `indexes`) | 10 of 10 exit 0 |
| 4b | 76 rigs (inside `unshare -n`, only `lo` in the namespace, no credentials; `tool/rules/node_modules` linked to batch 0.1's for the run and removed after) | 231 tests, 230 pass, 1 fail (`gatewaycontract.test.mjs`, pre-existing, B01-11): identical to the starting state. A first run without the link failed 3 more rigs on a missing package (`@firebase/rules-unit-testing`), not on the change. |
| 5 | `check_routes_parity.mjs`, `check_spa_fallback.mjs` | both exit 0 |
| 6 | release build `flutter build web --release --no-pub --no-web-resources-cdn` | exit 0 |
| 7 | size (`precompress.mjs`, `check_bundle_size.mjs`) | see below; exit 0 with the allowance |
| 8 | pictures | taken in the verification pass: 120 pictures, 9 pairs committed (section "Pictures" below) |
| 9 | look by eye at 390 | done on all 36 after pictures at 390 (section "Look by eye at 390" below) |
| + | golden-tagged files (4) on the head and on 886afab | both "+7 -13", the same 13 failing names, identical on head and base: **9 missing reference images** (all in `admin_redesign_golden_test.dart`, which has none, so it detects nothing and cannot count as "kept green") **+ 4 pixel differences** (console-booking-dark and -peek 0.06% / 6,517 px, promo-desktop 0.02% / 1,129 px, promo-mobile 0.11% / 1,129 px). Corrected after the checks review; the first wording ("missing reference images") was wrong for 4 of the 13. |
| + | `rule_pins.mjs` | exit 0, "all hold (236/236)" |

### Sizes

| Build | main.dart.js.br | main.dart.js raw | Console part .br | Part raw |
|---|---:|---:|---:|---:|
| 886afab (rebuilt here twice, same both times) | 1,007,011 | 4,648,477 | 394,518 | 1,875,002 |
| after R1+R2 (9df7629) | 1,006,335 | not recorded | 394,608 | not recorded |
| after R3 (c9f5ddb) | **1,007,034 (+23)** | 4,648,481 | 394,611 | 1,876,496 |
| batch head before review (fa2acef … 27f37e9, Dart unchanged) | **1,006,617 (−394)** | 4,648,478 | **395,367 (+849)** | 1,878,171 |
| review fixes, first cut (ffb1bba) | 1,006,488 (−523) | 4,648,520 | 395,638 (+1,120) | 1,879,000 |
| review fixes (4bb3a7a, Dart unchanged since) | **1,006,473 (−538)** | 4,648,520 | **395,663 (+1,145)** | 1,879,020 |

- **main.dart.js moves although only deferred code changed.** dart2js gives minified names by frequency across the whole program, deferred parts included, and main.dart.js carries the deferred parts' hashes. A position-by-position comparison of the head's main.dart.js with the base's, with every identifier masked, differs only in the deferred-part hash strings; everything else is renamed identifiers. So no code moved into main, but its compressed size changes by a few hundred bytes either way with every console change. On the intermediate commit c9f5ddb it was 23 B **above** the base; on the batch head it is 394 B below. The owner's rule (must not grow) holds on the head; it did not hold on c9f5ddb alone, which therefore must not be merged on its own. Later batches should expect this noise and measure the head they merge.
- The console part grew 849 B brotli. No honest trim was found in the touched files (the unused code the plan looked at is already dropped by the compiler). The allowance is raised by exactly 849 B (B-S1-1). The review fixes added 296 B more (B-S1-9): allowance 1,145 B; 18,855 B of the owner's 20,000 B remain.

### Verification pass on the head (45c0c8f, 4 December, 07:30 to 08:05 UTC)

The standard checks were run again on the batch head, exactly as batch 0.1 ran them (`fl.sh … --no-pub`, the speed gate before every heavy command; it was clear every time). Logs: session scratchpad `console/s1/v/logs/`.

| # | Check | Result line |
|---|---|---|
| 1 | `flutter analyze --no-pub` | exit 0, "No issues found! (ran in 1.4s)"; again with the picture harness added: exit 0, "No issues found!" |
| 2 | `flutter test --no-pub --exclude-tags golden` | exit 0, "01:45 +1335: All tests passed!" (1 min 51 s) |
| 3 | `check_glyphs` | exit 0, "every rendered character is covered by the 10 bundled fonts" |
| 3 | `check_toolbars` | exit 0, "no Row pushes buttons off the screen with a Spacer" |
| 3 | `check_contrast` | exit 0, "all pass" |
| 3 | `check_motion` | exit 0, "all pass" |
| 3 | `check_package_consistency` | exit 0, "10 packages checked, 5 matched against lib/data/sample_data.dart, no disagreements" |
| 4a | `check_density` | exit 0, last line "section titles at h2Page" |
| 4a | `check_dialog_actions` | exit 0, "none puts a Flex child where there is no Flex" |
| 4a | `check_glossary` | exit 0, "every status the backend writes is defined (10 vendor, 7 customer)" |
| 4a | `check_vouchers` | exit 0, "every companion voucher can retract itself" |
| 4a | `check_deadfields` | exit 0, "every one is either read somewhere or says it is not" |
| 4a | `check_owner_docs` | exit 0, "all pass" |
| 4a | `check_campaign_fields` | exit 0, "88 fields across 8 forms, every one accounted for" |
| 4a | `check_sharing` | exit 0, "334 files, no copy advises publishing a sheet" |
| 4a | `check_intake` | exit 0, "every field reaches a column, every column has a source" |
| 4a | `check_indexes` | exit 0, "every composite query has a declared index" |
| 4b | 76 rigs | **not re-run**: no rig-read file changed. None of the 8 files changed since 886afab is named by any `tool/rules/*.test.mjs` (searched by file name), no rig lists a `lib/` folder, and `RP-rule-pins.json` names none of them. The implementation run's result stands (231 tests, 230 pass, 1 pre-existing fail). |
| 5 | `check_routes_parity` | exit 0, "all manifest routes resolve to a runtime route" |
| 5 | `check_spa_fallback` | exit 0, "every real route reaches the app, every bogus slug 404s" |
| 6 | `flutter build web --release --no-pub --no-web-resources-cdn` | exit 0, "Compiling lib/main.dart for the Web… 64.9s", "✓ Built build/web" |
| 7 | `precompress.mjs` | exit 0, "Pre-compressed 57 files: 36.67 MB raw → 13.86 MB gzip → 10.66 MB brotli (23% under gzip)" |
| 7 | `check_bundle_size.mjs` | exit 0, "main.dart.js.br 1006617 B (budget 1,050,000 B)", "console part main.dart.js_1.part.js.br 395367 B (limit 395,367 B = base 394,518 + allowance 849)", "bundle size: every shipped file is under budget" |
| + | `rule_pins.mjs` | exit 0, "all hold (236/236)" |
| + | `git status` after the build | clean apart from the new, then uncommitted, picture harness |

**Sizes in the verification build** (same as the implementation run): main.dart.js.br **1,006,617 B** (raw 4,648,478 B); the console part **395,367 B** brotli (raw 1,878,171 B), limit 395,367 B with the 849 B allowance. main.dart.js.br is therefore **not** byte-equal to the 1,007,011 B the task named: it is 394 B smaller, for the whole-program renaming reason above. It did not grow.

### Re-run after the review fixes (head 4bb3a7a plus the picture harness, 4 December, 08:29 to 09:22 UTC)

The speed gate was blocked twice (from about 08:43 to 08:48 and from about 09:11 to 09:20 UTC) and every heavy command waited for it. Logs: session scratchpad `console/s1/fix/logs/`.

| # | Check | Result |
|---|---|---|
| 1 | `flutter analyze --no-pub` (with the harness) | exit 0, "No issues found! (ran in 1.5s)" |
| 2 | `flutter test --no-pub --exclude-tags golden` | exit 0, "01:24 +1343: All tests passed!" (1,335 + 8 new) |
| 2a | `test/quotation_s1_safety_test.dart` alone | "+32: All tests passed!"; with `lib/` at 27f37e9 (stash) T19, T20, T21 x3, T22 x2, T23 fail, and T14 fails on its new tooltip words |
| 3 | five guards | 5 of 5 exit 0 (glyphs, toolbars, contrast, motion, package consistency); the new strings are ASCII |
| 4a | ten pipeline checks | 10 of 10 exit 0 |
| 4b | 76 rigs | **not re-run**: no rig and no `RP-rule-pins.json` entry names any changed file (searched by file name: only `check_bundle_size.mjs` names itself) |
| 5 | `check_routes_parity`, `check_spa_fallback` | both exit 0 |
| 6 | release build | exit 0 (on 4bb3a7a's tree, before the docs commit; no Dart changed after it) |
| 7 | `precompress`, `check_bundle_size` | exit 0: main.dart.js.br **1,006,473 B** (base 1,007,011 B: did not grow); console part **395,663 B** (limit 395,663 B = 394,518 + 1,145) |
| 8 | pictures | retaken, both sets (section "Pictures") |
| 9 | look by eye at 390 | section "Look by eye at 390" |
| + | golden-tagged files on the head | "+7 -13", the same 13 names as before the fixes, the same 4 pixel differences |
| + | `rule_pins.mjs` | exit 0, "all hold (236/236)" |

### Still not done

- Browser Back in the builder was not tried in a browser (D-3 rests on reading; B-S1-3, batch 9).
- The review fixes were not tried in a browser either; they rest on the widget tests (T19-T23) and the harness pictures.
- The Route A camera (`tool/shots/admin_console_shot_test.dart`) was not run again against the before set; the S1 pictures come from the S1 harness below.

## Pictures (check 8)

`tool/shots/s1/s1_frames_test.dart` (outside `test/`): the batch 0.1 camera's own parts (fonts, viewport, "Switch to dark", reduced motion, error collector, SAMPLE band, sha256) around the real quotation screens, inside the shell chrome of the camera's composed Quotations frame, with an offline fake adapter and an in-memory draft store. It uses only APIs present at 886afab, so one file draws both sets: **before** with `lib/` checked out at 886afab (restored afterwards; `git status` showed only the harness change), **after** on the head 4bb3a7a. Same Flutter (3.50.1, Dart 3.14.0). Each variant runs in its own process; Firebase is asserted not initialised before and after; nothing leaves the machine. All data is SAMPLE and every picture carries the SAMPLE band.

The first set (120 pictures, taken on 45c0c8f) was replaced after the picture review. The harness now:
- lists **60** quotations and 60 bookings (two table pages of 50), so the pager shows; it is brought into view as a person would (at 390 the table also scrolls sideways inside its own box);
- **checks that every step reached its screen** (the builder after Open / Edit, New quotation, Duplicate and Continue building; the pager; row 60; the issued voucher). A step that did not is recorded in the manifest as `unreached` and appended to the caption: the picture then shows where the person is left. Nothing is tapped blind any more;
- records **where each overflow comes from** (the "relevant error-causing widget", file and line under `lib/`) and the autosave chip's **clock text**.

Frames (15): F1a/F1b/F1c Quotations first view, end of page 1 with the pager, "Next page" and the end of page 2 (G04-S1); F2a/F2b/F2c Confirmed bookings, the same (G04-S8); F3 a saved quotation edited, then Esc on step 1 (G03-S5); F4a/F4b a stored draft "SAMPLE Draft A", then New quotation through the popup, then closed after 5 s (G03-S8); F5 the row action Duplicate with the stored draft (G04-S5); F6a Ctrl+S on step 2 answered `upsert_failed` (G03-S21); F6b Ctrl+S on the last step (G03-S16); **F7-pre** a voucher issued, before any tab switch; F7a the tab switched away and back, scrolled to the end (G04-S11); F7b the booking row it was issued for (G04-S8).

5 variants (1440x900 light and dark, 390x844 light and dark, 390 light with reduced motion): **150 pictures** (75 before, 75 after). Committed (rule B01-17): **15 pairs, 30 pictures**, in `screenshots/after-S1/` with `INDEX.md` and `index.json` (sha256, unreached steps, overflow sources and clock text of all 150). The committed Duplicate pair is now the 1440 one (the builder opens in both sets); the 390 pair stays, captioned with what the before picture really shows.

**Not reached, before set only** (the after set reached every step in every variant): the pager under row 50 and row 60 on page 2, in all 5 variants (F1b, F1c, F2b, F2c: the list and the bookings do not scroll at 886afab, at 390 or at 1440); the builder after the row action Duplicate at 390 (light, dark and reduced motion): at 886afab the list does not scroll, so the row's Duplicate cannot be reached and the before picture shows the list. The picture review's reading of the first set was right. F3's before at 390 did open the builder (checked now), and F7-pre shows that at 886afab the voucher **was** issued and listed under "Issued this session" before the tab switch, so F7a's before shows it forgotten, not never issued.

What the pairs show (before → after):

| Screen | Before (886afab) | After (4bb3a7a) |
|---|---|---|
| G04-S1 list | the end view equals the first view (nothing scrolls), overflow 2,321 px at 390 and 1,922 px at 1440 (`app_table.dart:406`); pager and row 60 not reached | the end of page 1 with "1 / 2" and the pager; "Next page" then row 60 (SAMPLE Customer 60); page header fixed; no overflow |
| G04-S8 bookings | end view equals first view, overflow 1,730 px (390) / 1,556 px (1440); pager not reached | the end of page 1 with the pager, then "51-60 of 60" on page 2; no overflow |
| G03-S5 leave | Esc closes the builder; the list shows, the edit is lost | "Leave without saving?" with "Your changes to MFLY-UMR-2099-0051 will be lost."; in dark, the dialog in the console's dark colours |
| G03-S8 banner | after closing, the continue card names **SAMPLE New Customer** (the stored draft was replaced) | sentence across the width, "Start new (replaces that draft)" and "Restore draft" fully visible at 390 (light and dark), chip "Autosave paused"; after closing, the card still names **SAMPLE Draft A** |
| G04-S5 Duplicate | 1440: the copy opens with "Autosave on" and no offer; 390: not reached | the offer and "Autosave paused" at both widths |
| G03-S21 step 2 failure | nothing on step 2 | "Not saved. The number MFLY-UMR-2099-0041 was issued…" with "Retry save with the SAME number" at the top; the toast above the action bar, "Back" and "Next" visible |
| G03-S16 last step | the result is below the fold | "Saved. Quotation number: MFLY-UMR-2099-0041" at the top; the toast above the action bar at 390 and 1440 ("Document", "Preview PDF" and "Save quotation" visible) |
| G04-S11 vouchers | F7-pre: listed; F7a: gone after the tab switch | listed before and after the switch; the booking row shows the voucher under its number |

Errors and overflows recorded by the harness (sources from the manifest):
- **Before only:** F6a and F6b report "setState() or markNeedsBuild() called during build" (3 times each, all 5 variants) after Ctrl+S on 886afab. The pictures were written; the harness marks the rows and the runs end "Some tests failed" for those two frames only. The head reports no error in any frame.
- **Gone on the head:** the list and bookings bands (`app_table.dart:406`, all widths) and the **172 px overflow at 390, which is the Quotations list's Column at `admin_quotation_list.dart:396` (886afab) when a stored draft puts the continue card on the list**, not the builder as the first notes said (the picture review was right: it appears in every frame with a stored draft, also F5 before where only the list shows).
- **Left on the head, all also present before:** 34 and 33 px at the bottom of the New quotation popup at 390 (`quotation_new_flow.dart:649`; F4a/F4b; the popup is closed when the picture is taken); 66 px on the right in the last step's **price summary "ROE (1 SAR = PKR)" row** at 390 (`admin_quotation_builder.dart:2500` on the head, 2210 at 886afab; F6b), not the action bar as the first notes said, and scrolled out of view in the picture, so no stripe shows; 98 px on the right in the issued-voucher card's title row at 390 (`admin_quotation_bookings.dart:745` on the head, 687 at 886afab; F7-pre, F7a: visible as a stripe after "for MFLY-UMR-…"; F7b: the card is on the other tab, so no stripe).
- **Clock:** the builder's chip prints the wall clock (`DateTime.now()` in the app). `package:clock` is not one of the app's dependencies and this batch changes no `pubspec`, so the harness cannot fix it; a process-wide fake clock was not used either. F6a and F6b therefore differ between runs in that chip only ("Autosaved 09:07" after, "Autosaved 09:00" before at 390); the text is recorded per picture. The 390 reduced-motion pictures equal the 390 light ones byte for byte in 13 of 15 frames in both sets; F6a and F6b differ by that clock.

## Look by eye at 390 (check 9)

Opened with the Read tool at full size, after set at 390: light F1b, F1c, F2c, F3, F4b, F5, F6a, F6b, F7a, F7b; dark F3, F4a, F6a, F6b; before set: 390 light F7-pre and 1440 light F5. The reduced-motion set was compared by bytes (13 of 15 identical to light; F6a/F6b differ by the clock). Not opened: light F1a, F2a, F2b, F4a, F7-pre (after); dark F1a-F2c, F4b, F5, F7-pre, F7a, F7b. No sideways page scroll in any opened frame (the tables scroll sideways inside their own box). Findings:

- **Toast:** at 390 and 1440 the save toast now sits above the action bar; "Back", "Next", "Document", "Preview PDF" and "Save quotation" stay visible. At 390 on the last step the bar is three rows high, so the toast covers the lower part of the step content for its 4 s instead.
- **Dark mode, S1's own UI:** the leave dialog has the console's dark surface, white title and pale body text, a light-blue "Keep editing" and a salmon "Leave without saving" with dark text; "Start new (replaces that draft)" is light blue on the dark banner and "Restore draft" a light-blue filled button; "Retry save with the SAME number" is light blue. T23 measures each at 4.5:1 or better.
- **Light mode:** unchanged by the theme fix (F4a and F5 at 390 and 1440 light are byte-identical to the first after set); the banner shows its sentence and both buttons without scrolling at 390x844.
- **Overflow:** one visible stripe, the issued-voucher card's title row (F7-pre and F7a, 98 px; pre-existing).
- **Still cut, by the column width, as before S1:** the booking number ("MFLY-BKG-20…") and, under it, the voucher marker ("MFLY-VCH-20…"). The marker's tooltip now carries the whole number; the column is Table v2's (batch 0.3) or the vouchers batch's (batch 2).
- **Pre-existing, seen again, not S1's:** in dark, "Back" and "Preview PDF" are dark-on-dark and the payment summary box is white with pale text (F6b); "Add hotel line" is dark-on-dark (F6a dark); the "Choose date" label is cut in half inside its button (F6b at 1440 after; the picture review saw it before too); the tab labels are cut ("BOOKINGS & …", "CONFIRMED BOOKINGS" clipped at 390). For batches 0.2 (theme), 2 (vouchers) and 5 (builder).

## G03-P1 under BF-01-now (4 December, 09:25 to 09:40 UTC)

`console-decisions.json` records BF-01-now as "Yes" ("Until you choose, may the screen say under the Save button 'Saving these changes gives this quotation a new number'?", recommended answer, owner approved all, 3 December 2026). The batch had held it on an instruction that was a mistake (B-S1-7); it is built now as PLAN §6.2 gives it: words only, shown from the moment a save succeeds (FA step 5: a corrected quotation, or a second press of "Save quotation" in the same sitting, takes a new number on both quotation engines).

**When it shows.** Whenever the next press of "Save quotation" takes a new number: the quotation has a number, either because it was opened with one (Open / Edit, a booking's "Open quotation") or because a save succeeded in this sitting. Not on a new, Duplicate or "Continue building" quotation before its first save lands; not while the same-number retry waits after `upsert_failed` (the retry button reuses the issued number, and "Save quotation" there is still that quotation's first save); shown once the retry lands. While a saved record is still loading it shows too: the quotation has its number from the start, and the next save would take a new one. **Where.** Only on the step that has "Save quotation" (the last), directly under the button, right-aligned with it, in the builder's existing small-note style (`AppType.bodySmall`, `cc.warning`, the same as the hint under the bar); it wraps to two lines at 390 (picture F8). Above the existing "why Save is off" hint when both show. English; ASCII; no arrow.

**Unchanged** (`git diff 4e490d6 a07303a -- lib`: one file, 24 lines added, 0 removed): `_save`, the adapter call and its arguments, `QuotationDraft.toJson`, numbering formats, pricing, stored fields, PDFs, the language gate, the button's label and enabling.

### Checks (on the working tree that became a07303a; logs in the session scratchpad `console/s1/g1/logs/`; the speed gate was clear every time)

| # | Check | Result line |
|---|---|---|
| 1 | `flutter analyze --no-pub` | exit 0, "No issues found! (ran in 1.7s)" |
| 2 | `flutter test --no-pub --exclude-tags golden` | exit 0, "02:08 +1349: All tests passed!" (1,343 + 6 new) |
| 2a | T24 with `lib/` at 4e490d6 (stash) | "+1 -5: Some tests failed." (T24a, T24b, T24c, T24e x2 fail; T24d, the guard, passes) |
| 3 | `check_glyphs` | exit 0, "glyph check: every rendered character is covered by the 10 bundled fonts" |
| 3 | `check_toolbars` | exit 0, "no Row pushes buttons off the screen with a Spacer" |
| 3 | `check_contrast` | exit 0, "all pass" |
| 3 | `check_motion` | exit 0, "all pass" |
| 3 | `check_package_consistency` | exit 0, "10 packages checked, 5 matched against lib/data/sample_data.dart, no disagreements" |
| 4a | `check_density` | exit 0, "section titles at h2Page" |
| 4a | `check_dialog_actions` | exit 0, "none puts a Flex child where there is no Flex" |
| 4a | `check_glossary` | exit 0, "every status the backend writes is defined (10 vendor, 7 customer)" |
| 4a | `check_vouchers` | exit 0, "every companion voucher can retract itself" |
| 4a | `check_deadfields` | exit 0, "every one is either read somewhere or says it is not" |
| 4a | `check_owner_docs` | exit 0, "all pass" |
| 4a | `check_campaign_fields` | exit 0, "88 fields across 8 forms, every one accounted for" |
| 4a | `check_sharing` | exit 0, "334 files, no copy advises publishing a sheet" |
| 4a | `check_intake` | exit 0, "every field reaches a column, every column has a source" |
| 4a | `check_indexes` | exit 0, "every composite query has a declared index" |
| 4b | 76 rigs | not re-run: no rig and no `RP-rule-pins.json` entry names the changed files (as before) |
| 5 | `check_routes_parity`, `check_spa_fallback` | exit 0, "all manifest routes resolve to a runtime route"; exit 0, "every real route reaches the app, every bogus slug 404s" |
| + | `rule_pins.mjs` | exit 0, "all hold (236/236)" (before and after the allowance edit) |
| 6 | `flutter build web --release --no-pub --no-web-resources-cdn` | exit 0, "✓ Built build/web" (108 s) |
| 7 | `precompress.mjs` | exit 0, "Pre-compressed 57 files: 36.67 MB raw → 13.86 MB gzip → 10.66 MB brotli (23% under gzip)" |
| 7 | `check_bundle_size.mjs` at allowance 1,145 | exit 1, "FAIL console part main.dart.js_1.part.js.br 395678 B (limit 395,663 B = base 394,518 + allowance 1,145)": +15 B |
| 7 | `check_bundle_size.mjs` at allowance 1,160 | exit 0, "console part main.dart.js_1.part.js.br 395678 B (limit 395,678 B = base 394,518 + allowance 1,160)", "bundle size: every shipped file is under budget" |

**Sizes:** main.dart.js.br **1,006,337 B** (raw 4,648,520 B; base 1,007,011 B: did not grow; 4bb3a7a 1,006,473 B); console part **395,678 B** brotli (raw 1,879,191 B), +15 B on the 4bb3a7a build (395,663 B, Dart unchanged since). No honest trim in so small a change; the allowance is raised by exactly 15 B (B-S1-13): 1,160 B used, 18,840 B of the owner's 20,000 B remain.

**Pictures:** harness frame F8 (Open / Edit on a saved SAMPLE quotation, Ctrl+Enter to the last step, not saved), 390 and 1440 light; before with `lib/` at 886afab (as every S1 pair; restored afterwards), after on the tree of a07303a (manifest label `g03p1-wt`, index says a07303a). Committed as two pairs in `screenshots/after-S1/` with INDEX.md and index.json (154 pictures listed, 34 committed). Looked at by eye: after, at 390 the line wraps to two lines under the button, right-aligned, in the bar's brown note colour; at 1440 it is one line under "Save quotation". Before at 390 records the list's 2,321 px band behind the builder (886afab) and the price summary's 66 px ROE row overflow (pre-existing, batch 5); after at 390 only the ROE row; after at 1440 none.

## Review findings and what was done

Three reviews of 27f37e9 (behaviour, checks, pictures). Every finding, with what was done:

| # | Finding | Outcome |
|---|---|---|
| BC-1 | A new quotation could be left while its save ran; the work since the last tick was lost if the save failed, and the slot stayed after a success | **Fixed** (ffb1bba): `_autosaveKeepsWork` also needs no save running; while one runs, back and Esc on step 1 do not leave and the toast "Still saving. You can leave once the result shows at the top of the page." shows. The gateway gives up after 30 s (`admin_api.dart`), so the wait is bounded. T19. |
| BC-2 | While a saved quotation was being saved, the dialog said the changes "will be lost" although the save landed | **Fixed** by the same change; T20. |
| BC-3 | The moved result box and the restacked banner took most of a short screen (390x640: 32 px for the step with both) | **Fixed** (ffb1bba, 4bb3a7a): the three notices scroll in their own box once the step would keep less than 200 px (two thirds of a region under 300 px). A third as the cap, the reviewer's first suggestion, cut "Restore draft" at 390x844, so 200 px it is. T21 at 390x640, 390x844, 844x390. |
| BC-4 | Nit: on a Duplicate, "Start new (replaces that draft)" keeps the copy, and "Restore draft" discards the copy without asking | **Not changed** (owner wording, BF-68; the words are PLAN §6.2's). Nothing is lost that cannot be made again: Duplicate on the same row makes the copy again. Recorded below. |
| CK-1 | The golden note said 13 missing reference images; `admin_redesign_golden_test.dart` cannot count as kept green | **Corrected** in the checks table: 9 missing reference images (all in `admin_redesign_golden_test.dart`) + 4 pixel differences, identical on head and base. For the lead: that file has no reference images, so it detects nothing; a later batch renders them on the pinned SDK or drops it from the kept-green list. |
| CK-2 | `check_bundle_size.mjs` comments still said the allowance is 0, with a broken sentence | **Fixed** (ffb1bba): "0 except as recorded next to the constant (S1: 1,145 B, B-S1-1 and B-S1-9)", paragraph re-wrapped, the D2-Q3 line updated. |
| CK-3 | T1-T3 failed on the base with "Bad state: No element" | **Fixed** (ffb1bba): `_scrollTo` first expects a vertical scroller with the reason "the page cannot scroll". |
| PI-1 | The 390 Duplicate "before" showed the list, not the builder | **Confirmed and fixed**: the harness now checks the builder opened (manifest `unreached`), the 1440 pair is committed and the 390 caption says the step was not reached. |
| PI-2 | Leave dialog unreadable in dark (1.43:1 body, 2.14:1 button) | **Fixed** (ffb1bba): `confirmDialog` builds its dialog under `consoleTheme(cc, …)`, which is the theme it already had in light and inside the console. T23. |
| PI-3 | "Start new" (1.01:1) and "Retry" (1.11:1) invisible in dark | **Fixed** (ffb1bba): the restore offer and the save result take the console's theme. T23. |
| PI-4 | The save toast covered the action bar at 1440 too | **Fixed** at every width (ffb1bba): floating, lifted by the bar's measured height. The builder's other, older PDF toasts are unchanged. T22. |
| PI-5 | No picture showed the pager | **Fixed**: 60 rows, F1b/F2b end at the pager, F1c/F2c reach row 60. |
| PI-6 | The 172 px overflow was put on the builder | **Confirmed and corrected**: `admin_quotation_list.dart:396` at 886afab (the list with the continue card). |
| PI-7 | Nothing showed the voucher listed before the tab switch at 886afab | **Fixed**: frame F7-pre, committed as a pair. |
| PI-8 | The voucher marker is cut to "MFLY-VCH-20…" | **Partly fixed** (ffb1bba): the tooltip carries the whole number. The cell width is the table's and cuts the booking number above it too; widening it is Table v2's (batch 0.3). |
| PI-9 | Two overflows left no stripe | **Explained** from the new widget paths: the 66 px one is the ROE row in the price summary, scrolled out of view; the 98 px one is on the other tab in F7b. |
| PI-10 | Pictures not reproducible because of the clock | **Not fixable in the harness without a dependency change** (see Pictures); the clock text is recorded per picture. |
| PI-11 | Pre-existing faults seen in the pictures | **Recorded** above ("Choose date" now listed). |
| BC not done | Browser Back is not caught | **Unchanged**: B-S1-3, batch 9. |

## How to undo

Revert the batch merge (or the seven repair commits, the two review-fix commits ffb1bba and 4bb3a7a, the G03-P1 commit a07303a, and the docs commits). a07303a can be reverted on its own: it adds one line of words, its tests, the harness frame and 15 B of allowance. No stored value, gateway action, payload, number format or price changed, so reverting restores today's screens exactly; it also brings the silent faults back (lists that cannot reach their last rows, edits lost on Esc or the back arrow, a draft silently replaced, the save result hidden, issued vouchers forgotten on a tab switch). Commit 4780f3d (autosave of remarks, agent and title alone) can be reverted on its own. The pictures and the harness are outside the app (`docs/`, `tool/shots/s1/`); deleting them changes nothing staff see.

## Decisions and notes for the lead and the owner

- **BF-01:** `console-decisions.json` records BF-01-now as answered "Yes" (3 December). G03-P1 was first held by mistake (B-S1-7) and is now built under that answer (a07303a, B-S1-12). BF-01 itself (should a re-save keep the number?) stays the owner's question; the line comes out, or changes, when it is answered.
- **"Restore draft" kept:** PLAN §6.2's "Continue the draft for <customer>" is carried by the banner sentence, which names the customer; the button keeps the pinned "Restore draft" (B-S1-4).
- **For a Duplicate, "Start new (replaces that draft)" reads oddly** (the copy is not "new" in the agent's eyes), and "Restore draft" replaces the copy on screen without asking (the behaviour review's nit). The words are fixed by PLAN §6.2; owner wording, BF-68 ("Keep this copy (replaces that draft)", or a sentence "Restoring replaces what is on this screen."); for batch 1. Nothing is lost that cannot be made again: Duplicate on the same row makes the copy again.
- **No leaving while a save runs** is new behaviour: the back arrow and Esc on step 1 wait for the save's answer (at most about 30 s, the gateway's limit) with the toast "Still saving. You can leave once the result shows at the top of the page." The browser's Back still leaves (B-S1-3).
- **`confirmDialog` takes the console's theme** for every caller, not only the leave check: in light, and inside the console, nothing changes (the theme function returns the theme the dialog already had); in dark, every confirmation opened from a page pushed above the console (today, the quotation builder) is now dark like the console's own.
- **Critique finding 1** (saving an existing quotation deleted the unfinished new draft) was not in the audit; fixed in R4 (B-S1-6).
- **A3** (autosave of payload-less fields) was a pre-existing gap the critique found; taken into S1 as its own commit (B-S1-8).
- **Static state:** the session voucher list and the bookings cache live for the page (and, in tests, for the isolate); the new test file resets the first and uses one bookings list for every test that opens the tab. There is no sign-out hook in the quotation files to clear the voucher list; it is keyed per person.
- Known wording quirk kept: the PDF warning "Tap Save PDF to Drive to try again" now also shows on steps where that button is not visible.
