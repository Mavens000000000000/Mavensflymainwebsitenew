# Batch S1: safety repairs, quotations

4 December 2026. Local branch `console/batch-S1` in the worktree `/home/user/mf-console-s1`, cut from `886afab` (batch 0.1 included). Nothing was pushed, merged, deployed or dispatched. No login, token or live credential was used, and nothing in Firebase, Firestore or Drive was read, changed or deleted. Plan: PLAN.md §6.2 (S1 rows) and §6.3 item 2, D3 §2.0 and §2.2; the implementation plan and its critique were written in the session scratchpad (`PLAN-batch-S1.md`, `CRITIQUE-S1.md`, and the final `PLAN-batch-S1-final.md` with every critique finding applied).

## Changelog (business words)

Quotation and booking lists scroll to every row; the builder asks before you leave unsaved work (the back arrow and Esc on the first step); a new or duplicated quotation can no longer silently replace your unfinished draft, and saving another quotation no longer deletes it; the save result shows on every step; vouchers you issued stay listed until the page is reloaded and show on their booking row.

**Not in this batch:** the line telling you that a re-save takes a new number ("Saving these changes gives this quotation a new number.", G03-P1) waits for your answer to BF-01. The browser's Back button (also a phone's back button, since the console is a web page) is not caught yet; that comes with the console's addresses in batch 9.

## What was done

| Repair | Problem | What changed | Commit |
|---|---|---|---|
| R1 + R2 | G04-P1, G04-P2 | Quotations: the page header (title, filters, Refresh, New quotation) stays; the KPI strip, continue card, numbering notice and table scroll together. Confirmed bookings: the intro and the table scroll together; the module header and tab bar stay. Loading and error unchanged. | 9df7629 |
| R3 | G03-P4 | "Leave without saving?" (Keep editing / Leave without saving; Keep editing has the focus, Esc and a tap outside keep editing) when work would be lost: a saved quotation with changes, a new one after it got its number in this sitting, a pending same-number retry, or a new one while the stored-draft choice is pending. The check counts the fields the PDF prints but the save payload does not carry (remarks, agent, agent code, document title, theme, language). A status change is not an unsaved change. A new quotation with autosave running still closes at once. `confirmDialog` gains `cancelLabel` and `focusCancel` (defaults unchanged); `confirmLeave` is the shared helper. | c9f5ddb |
| A3 | critique finding 2 (pre-existing) | The 4 s autosave compares the same fingerprint, so a change to remarks, agent, agent code, title, theme or language alone is autosaved too. Slot key, envelope, timing, on-close write and slot clearing unchanged. Its own commit so the lead can drop it alone. | 4780f3d |
| R4 | G03-P3, G04-P5 | While a stored draft waits for the person's choice nothing autosaves (tick and on-close); the offer now also appears for Duplicate. Banner: "You have an autosaved draft for <customer> (<type>, saved <age>). This quotation is not autosaved until you choose." Buttons "Start new (replaces that draft)" and "Restore draft" (pinned, unchanged), below the sentence in a Wrap. Chip "Autosave paused" in the banner's neutral colours while pending, hidden after a save made while pending. A save clears the slot only when it is this quotation's own: not while the offer is pending, never from a builder on a saved quotation (critique finding 1, not in the audit). "Continue building" passes `resumesAutosave` and behaves as today. | 795d64e |
| R5 | G03-P2 | The save result box (KP-006 words unchanged: progress, "Not saved. …" with "Retry save with the SAME number", "Saved. Quotation number: …", the PDF warning) moved, not copied, above the step content outside its scroll. Toasts: "Quotation saved as <number>." and "Save failed. The reason is at the top of the page." | c383dcd |
| R6 | G04-P29 | "Issued this session" held above both tab sets per signed-in person (lower-cased email) until reload; the sentence now ends "…for re-download and sharing until this page is reloaded. …". A booking row shows its last voucher issued this session under the booking number (tooltip "Voucher issued this session"). | fa2acef |
| R7 | G03-P1 | **Held for BF-01, not built.** `_ActionBar` and `_save` keep today's words and behaviour. | none |
| Size | | `CONSOLE_PART_ALLOWANCE` 0 → 849 (the measured growth), dated comment naming batch S1; B-S1-1. | this commit |

Untouched (checked by `git diff 886afab --stat`): numbering formats, pricing, voucher money rules, error codes, every adapter call and payload (`QuotationDraft.toJson`, the gateway actions), `quotation_draft_store.dart`, `quotation_adapter.dart`, `app_table.dart`, the document/PDF code and both themes, `print_language.dart`, `lib/core/**`, `firestore.rules`, `functions/`, `server/`, `pubspec.*`. Files changed under `lib/`: `admin_quotation_list.dart`, `admin_quotation_bookings.dart`, `admin_quotation_builder.dart`, `widgets/admin_ui.dart`.

## Tests

Before touching each file the rule pins were checked: `RP-rule-pins.json` names none of the four files, and no file under `tool/rules/` or `tool/build/` names them, so no rig string was at stake; the test pins (PLAN-batch-S1 section 4) were kept word for word. No existing test changed.

New file `test/quotation_s1_safety_test.dart`, 24 tests (fake adapter, in-memory draft store; table memory and the session voucher map reset before each test):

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
| T14 | voucher kept across the inner tab switch and a module tab switch; shown on its booking row; another person sees none | not run on the base (the test calls `resetIssuedThisSession`, which the base does not have) |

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
| + | golden-tagged files (4) on the head and on 886afab | both "+7 -13", the same 13 failing names (missing reference images, as in BL) |
| + | `rule_pins.mjs` | exit 0, "all hold (236/236)" |

### Sizes

| Build | main.dart.js.br | main.dart.js raw | Console part .br | Part raw |
|---|---:|---:|---:|---:|
| 886afab (rebuilt here twice, same both times) | 1,007,011 | 4,648,477 | 394,518 | 1,875,002 |
| after R1+R2 (9df7629) | 1,006,335 | not recorded | 394,608 | not recorded |
| after R3 (c9f5ddb) | **1,007,034 (+23)** | 4,648,481 | 394,611 | 1,876,496 |
| batch head (fa2acef, Dart unchanged since) | **1,006,617 (−394)** | 4,648,478 | **395,367 (+849)** | 1,878,171 |

- **main.dart.js moves although only deferred code changed.** dart2js gives minified names by frequency across the whole program, deferred parts included, and main.dart.js carries the deferred parts' hashes. A position-by-position comparison of the head's main.dart.js with the base's, with every identifier masked, differs only in the deferred-part hash strings; everything else is renamed identifiers. So no code moved into main, but its compressed size changes by a few hundred bytes either way with every console change. On the intermediate commit c9f5ddb it was 23 B **above** the base; on the batch head it is 394 B below. The owner's rule (must not grow) holds on the head; it did not hold on c9f5ddb alone, which therefore must not be merged on its own. Later batches should expect this noise and measure the head they merge.
- The console part grew 849 B brotli. No honest trim was found in the touched files (the unused code the plan looked at is already dropped by the compiler). The allowance is raised by exactly 849 B (B-S1-1); 19,151 B of the owner's 20,000 B remain.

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

### Still not done

- Browser Back in the builder was not tried in a browser (D-3 rests on reading).
- The Route A camera (`tool/shots/admin_console_shot_test.dart`) was not run again against the before set; the S1 pictures come from the S1 harness below.

## Pictures (check 8)

`tool/shots/s1/s1_frames_test.dart` (new, outside `test/`): the batch 0.1 camera's own parts (fonts, viewport, "Switch to dark", reduced motion, error collector, SAMPLE band, sha256) around the real quotation screens, inside the shell chrome of the camera's composed Quotations frame, with an offline fake adapter and an in-memory draft store. It uses only APIs present at 886afab, so one file drew both sets: **before** with `lib/` checked out at 886afab (restored afterwards; `git status` clean), **after** on the head 45c0c8f. Same Flutter (3.50.1, Dart 3.14.0). (After the pictures, one unused constant and a doubled blank line were removed from the harness for the analyzer; nothing it does changed.) Each variant runs in its own process (the session voucher list and the bookings tab's 60 s cache start empty). Firebase is asserted not initialised before and after; nothing leaves the machine. All data is SAMPLE and every picture carries the SAMPLE band.

- 12 frames for the 8 screens: F1a/F1b Quotations first view and scrolled to the end (G04-S1); F2a/F2b Confirmed bookings, the same (G04-S8); F3 a saved quotation edited, then Esc on step 1 (G03-S5); F4a/F4b a stored draft "SAMPLE Draft A", then New quotation through the popup, then closed after 5 s (G03-S8); F5 the row action Duplicate with the stored draft (G04-S5); F6a Ctrl+S on step 2 answered `upsert_failed` (G03-S21); F6b Ctrl+S on the last step, Payments & review (G03-S16); F7a a voucher issued, the tab switched away and back, scrolled to the end (G04-S11); F7b the booking row it was issued for (G04-S8).
- 5 variants: 1440x900 light and dark, 390x844 light and dark, 390 light with reduced motion. **120 pictures** (60 before, 60 after). Committed (rule B01-17): **9 pairs, 18 pictures**, in `screenshots/after-S1/` with `INDEX.md` and `index.json` (sha256 of all 120).
- Reproducibility: the after and before sets were each taken twice (a frame was changed in between). 45 of 55 shared pictures per set were byte-identical between the two runs; the 10 that differ are F6a/F6b, whose chip prints the clock ("Autosaved 07:57"). For the same reason the 390 reduced-motion F6a/F6b differ from 390 light only in a 12 x 17 px box at that clock; the other 10 reduced-motion pictures equal the light ones byte for byte (nothing in these frames animates once settled).

What the pairs show (before → after):

| Screen | Before (886afab) | After (head) |
|---|---|---|
| G04-S1 list | the end view equals the first view (sha equal: nothing scrolls), overflow band 1,805 px at 390, 1,406 px at 1440 | SAMPLE Customer 40 reachable, page header fixed, no overflow |
| G04-S8 bookings | end view equals first view, overflow 1,268 px (390) / 1,094 px (1440) | last booking reachable, no overflow |
| G03-S5 leave | Esc closes the builder; the list shows, the edit is lost | "Leave without saving?" with "Your changes to MFLY-UMR-2099-0001 will be lost." |
| G03-S8 banner | at 390 the banner sentence is squeezed into a one-word column; after closing, the continue card names **SAMPLE New Customer** (the stored draft was replaced) | sentence across the width, "Start new (replaces that draft)" and "Restore draft" below, chip "Autosave paused"; after closing (the back arrow asked first), the card still names **SAMPLE Draft A** |
| G04-S5 Duplicate | no offer; autosave on | the offer and "Autosave paused" |
| G03-S21 step 2 failure | nothing on step 2 | "Not saved. The number MFLY-UMR-2099-0041 was issued…" with "Retry save with the SAME number" at the top, toast "Save failed. The reason is at the top of the page." |
| G03-S16 last step | the result is below the fold | "Saved. Quotation number: MFLY-UMR-2099-0041" at the top, toast "Quotation saved as MFLY-UMR-2099-0041." |
| G04-S11 vouchers | no "Issued this session" after the tab switch | the list with MFLY-VCH-2099-0001; the booking row shows the voucher under its number |

Errors and overflows recorded by the harness:
- **Before only:** F6a and F6b report "setState() or markNeedsBuild() called during build" (animation library, 3 times each, all 5 variants) after Ctrl+S on 886afab. The pictures were written; the harness marks the rows. The head reports no error in any frame.
- **Overflows before → after:** the list and bookings bands (above) and a 172 px overflow in the builder at 390 are gone. Left on the head, all also present before: 34 and 33 px at the bottom of the New quotation popup at 390 (F4a/F4b; the popup is closed when the picture is taken), 66 px on the right in the last step's action bar at 390 (F6b), and 98 px on the right in the issued-voucher card's title row at 390 (F7a/F7b; visible as a stripe after "for MFLY-UMR-…", because the card is now on screen).

## Look by eye at 390 (check 9)

All 36 after pictures at 390 (12 light, 12 dark, 12 reduced motion; 10 of the last are byte-identical to light) were opened with the Read tool at full size. No sideways page scroll in any frame (the tables scroll sideways inside their own box, as before). Findings:

- **Overflow:** one visible stripe, the issued-voucher card's title row in F7a (98 px, light and dark); pre-existing code, now visible because the card stays listed. Every other frame is clean in the picture.
- **Main button within reach:** Quotations and the builder keep their main button on screen ("New quotation" in the fixed header, "Next" in the builder's bar). **While a save toast shows (the stock SnackBar, 4 s by default), it covers the builder's bottom bar**: in F6a the whole bar, in F6b the "Save quotation" button. The result itself is at the top, so nothing is lost, but the main button is out of reach until the toast goes.
- **Dark mode in the builder (pushed page):** "Start new (replaces that draft)" is dark navy on the dark banner and nearly unreadable (F4a, F5); "Retry save with the SAME number" is the same (F6a); the leave dialog stays light with pale body text (F3). The same pattern is older: before, the banner's "Discard" button was equally unreadable in dark, and "Add hotel line", "Back", "Preview PDF" and "Choose date" are dark-on-dark before and after. Recorded, not fixed (this batch is today's look; the console theme is batch 0.2).
- The light 390 pictures read well: banner sentence across the width, buttons stacked, result box at the top, the list's page header fixed above the scrolling rows.

## How to undo

Revert the batch merge (or the seven repair commits and this one). No stored value, gateway action, payload, number format or price changed, so reverting restores today's screens exactly; it also brings the silent faults back (lists that cannot reach their last rows, edits lost on Esc or the back arrow, a draft silently replaced, the save result hidden, issued vouchers forgotten on a tab switch). Commit 4780f3d (autosave of remarks, agent and title alone) can be reverted on its own. The pictures and the harness are outside the app (`docs/`, `tool/shots/s1/`); deleting them changes nothing staff see.

## Decisions and notes for the lead and the owner

- **BF-01:** `console-decisions.json` records BF-01-now as answered "Yes" (3 December). This batch held G03-P1 on the lead's instruction (B-S1-7). If the lead confirms the answer, the line is a small separate commit.
- **"Restore draft" kept:** PLAN §6.2's "Continue the draft for <customer>" is carried by the banner sentence, which names the customer; the button keeps the pinned "Restore draft" (B-S1-4).
- **For a Duplicate, "Start new (replaces that draft)" reads oddly** (the copy is not "new" in the agent's eyes). The words are fixed by PLAN §6.2; for batch 1.
- **Critique finding 1** (saving an existing quotation deleted the unfinished new draft) was not in the audit; fixed in R4 (B-S1-6).
- **A3** (autosave of payload-less fields) was a pre-existing gap the critique found; taken into S1 as its own commit (B-S1-8).
- **Static state:** the session voucher list and the bookings cache live for the page (and, in tests, for the isolate); the new test file resets the first and uses one bookings list for every test that opens the tab. There is no sign-out hook in the quotation files to clear the voucher list; it is keyed per person.
- Known wording quirk kept: the PDF warning "Tap Save PDF to Drive to try again" now also shows on steps where that button is not visible.
