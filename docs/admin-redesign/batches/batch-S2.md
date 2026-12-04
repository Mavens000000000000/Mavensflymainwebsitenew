# Batch S2: safety repairs, bookings and enquiries

4 December 2026. Local branch `console/batch-S2` in the worktree `/home/user/mf-console-s2`, cut from `5b02e42` (batches 0.1 and S1 included). Nothing was pushed, merged, deployed or dispatched. No login, token or live credential was used, and nothing in Firebase, Firestore or Drive was read, changed or deleted. Plan: PLAN.md §6.2 (S2 rows) and §6.3 item 3, D2 §3.6 (the number box in interim mode), D3 §2.0 and §2.2; the implementation plan, its critique (19 findings, all applied) and the final plan with what was built are in the session scratchpad (`console/s2/PLAN-batch-S2.md`, `CRITIQUE-S2.md`, `PLAN-batch-S2-final.md`).

## Changelog (business words)

Booking and enquiry changes no longer vanish without a word: a service, a cancellation and every change on an enquiry now wait for the database and say they were saved, or why not, without losing what you typed; with your yes to D3-Q6, a price, cost, refund, penalty or number of travellers typed with a comma ("45,000") is no longer stored as 0: the box says what will be saved and stops the save if that is not what you typed; a second booking from the same enquiry now says the enquiry already has one and saves nothing; stored PDFs open in a new tab or download; removing a cost line asks first; and a campaign filter with no match no longer offers to recreate the Saudi campaign, which now asks before it publishes and says what it resets.

**Not in this batch (held for your answers):**
- **G08-P20, held for BF-116** (open, no answer in `console-decisions.json`): a service's dropdowns that were left empty are still saved as their first option (the voucher then prints a choice nobody made). `booking_detail.dart` still has `_choices[f.key] = v.isEmpty ? f.choices.first : v;` (line 1035 on the head, 850 at 5b02e42).
- **G12-P1's refusal, held for BF-75** (not in `console-decisions.json`: open): the Saudi seed still runs after a yes even when the campaign already exists, and resets it; the new question says so in full.

## What was done

| Repair | Problem | What changed | Commit |
|---|---|---|---|
| Shared box | D2 §3.6, D3-Q6 | `widgets/console_fields.dart`: the number box in interim mode. It reads the text the screen's own way and compares that with a strict reading of what was typed. Agree: "Will be saved as Rs 85,000" and Save goes ahead exactly as today. Disagree: Save stops with 'This box would save Rs 0 for "85,000". Type it as 85000.' Handles commas, Indian grouping, a Rs/PKR prefix, a trailing "/-", paisa, Urdu and Arabic-Indic digits and `1e3`. After the review (830a938, 134c568): a whole number is compared digit for digit at any length and a hex number up to 2^53 - 1 is read as its value, so `0x10`, `-0x10` and 16-digit numbers save as before; a number the browser cannot hold exactly still stops. Blank still saves what it saved (D-9). One small helper S3 and S4 reuse. | 50cac6b |
| Shared write | D2 §3.17 | `widgets/console_save.dart`: the awaited write with plain words: a 20-second answer limit ("Not confirmed yet."), the error code read from the Firebase error first, the permission sentence word for word as `runGuarded`'s, and a fallback that never shows an exception's text. | 50cac6b |
| Seams | (no behaviour change) | Four test entry points (service editor, cancel dialog, Add booking's repository, the document viewer with data already fetched, the costing panel's write), so the dialogs can be tested and pictured without a database. | 0c489da |
| R1 + R2 | G08-P5, G08-P4 | Service dialog (G08-S18): the write runs inside the dialog; one write per press; it cannot be closed while it runs; a failure keeps every entry and says why; after 20 s without an answer Cancel becomes Close and the words say the save may still land. Travellers, Cost and Selling are interim boxes: a disagreeing box stops Save, its sentence under the row, "Not saved: check the numbers marked above." beside the buttons. | 63224e0 |
| R3 + R4 | G08-P6, G08-P3 | "Cancel this booking?" (G08-S17): the same pattern; penalty and refund are interim money boxes; after a timeout "Keep it" becomes "Close" and the words say the cancellation may still go through. Toast "Booking cancelled. Refund owed: Rs 25,000." | 23214fb |
| R5 | G08-P8 | Add booking (G08-S20): when the lead or request already has a booking, "This lead already has booking" / "<number>." / "Nothing new was saved." on three lines (since the review; or "This request …"), the form kept, nothing added to the sitting list, "Open booking" returns that booking. A second press while saving is ignored (B-S2-3). | ac6b897 |
| R6 | G09-P1 | Document viewer (G09-S5): a stored PDF gets "Open in new tab" and "Download" from the bytes already fetched, under a safe file name; "This file could not be read." when the data is bad. | dee8a25 |
| R7 | G09-P2 | Costing (G09-S11): the X asks 'Remove the cost "Courier"?', naming the line and its amount; "Keep cost" has the focus (Enter keeps). The write itself is unchanged. Since the review, "Cost removed." once the write lands (plan R7; the question's message words differ from R7's, B-S2-9). | 1646511, de25fb5 |
| R8 + R9 | G12-P2, G12-P20 | Lead panel (G12-S12, G12-S16): department, assignee, payment and documents wait for the database; the panel stays open and cannot be closed while a write runs; each write starts from what this sitting has saved; one status line ("Department saved: Visa Department." or "Department change not confirmed. <reason> Close and reopen the lead to see what was saved."); the control keeps its old value on failure. The three inline fields say "Saved." or "Not confirmed. …", and DEAL VALUE says the number it stored ("Saved as Rs 18,500,050."; the parse itself is unchanged, D-5). | 3b7b4a3 |
| R10 | G12-P1 | Campaigns (G12-S20): a filter with no match says "No campaigns match this filter" with "Clear filter"; the seed is offered only on a truly empty list, asks first ("Create the Saudi Promo campaign?", naming name, content, status, dates, counts, creator, routing and its switches, and the search-engine setting it resets: completed after the review), and waits while it runs. No refusal (BF-75). | d9bd583, e0c5fbb |
| Size | | `CONSOLE_PART_ALLOWANCE` 1,160 → 5,279 (+4,119 B, the measured growth), dated comment naming S2; B-S2-4. After the review 5,279 → 5,637 (+358 B, the review fixes' measured growth); B-S2-8. | 7396d5c, e70ac41 |
| Pictures and notes | | `tool/shots/s2/` (harness), `screenshots/after-S2/` (12 pairs and the index of all 130 pictures; after the review 16 pairs of 160), this file, PLAN-corrections B-S2-1 to B-S2-7 (after the review B-S2-8, B-S2-9). | b34ca96, 2b91b19 |

**Untouched** (checked: `git diff 5b02e42 HEAD` over these paths is empty): `lib/core/**`, `lib/data/**` (models, number formats), `booking_repo.dart`, `booking_documents.dart`, `admin_providers.dart`, `booking_service_form.dart`, the quotation document/PDF code and themes, `print_language.dart`, `firestore.rules`, `functions/`, `server/`, `pubspec.*`. No line added or removed in `lib/` names a gateway call, a collection, `.set(`, `.update(` or `SetOptions`: every write is the same repository call with the same arguments as before. Files changed under `lib/`: `admin_leads.dart`, `admin_marketing.dart`, `booking_costing.dart`, `booking_detail.dart`, `booking_documents_panel.dart`, `booking_quick_add.dart`, and the new `widgets/console_fields.dart`, `widgets/console_save.dart` (8 files, +1,238 / −131 lines at b34ca96; +1,318 / −134 after the review fixes, the same 8 files; the checks above re-run on the final head, section "After the review").

**Owner answers** (read in `console-decisions.json`, not from memory): D3-Q6 answered "(a) Yes; nothing that saves correctly today changes" (G08-P3, G08-P4 built); BF-116 in `open_plan_questions`, `answer: null` (G08-P20 held); BF-75 not in the file (refusal held); BF-18, BF-54 open business questions (untouched); D2-Q3 answered (a) (allowance at most 20,000 B).

## Tests

Before touching a file, the strings the rule rigs and the tests read from it were listed and kept (final plan §3 and §5; `rule_pins.mjs` "all hold (236/236)" before the first edit, after R8 and R10, and at the head). No existing test changed. New: `test/console_fields_test.dart` 40, `test/console_save_test.dart` 8, `test/booking_s2_safety_test.dart` 23, `test/enquiries_s2_safety_test.dart` 11 (82 in all; 87 after the review: console_fields 45).

"Fails without the repair" is shown against **0c489da** (the seams commit: 5b02e42 plus test entry points, no behaviour change), not against 5b02e42: at 5b02e42 three of the four new files fail only because they do not compile (the seams and helpers are missing), which proves nothing about behaviour; `enquiries_s2_safety_test` does compile there and 10 of its 11 tests fail on real assertions (T20b passes). With the test files after the review, at 0c489da **29 of the 34 screen tests fail**; the five that pass are T4, T6, T13 (behaviour that must not change) and T1b, T20b. T13b now fails at 0c489da ("Expected: <1> Actual: <2>": two bookings) and passes at the head. Double-tap tests, corrected (B-S2-3): T1b, T7b and T20b fail when their guard is removed at the head (measured by the review), so they guard the new code, but they show no fault on the old code; T13b now shows the fault and the fix.

## Checks on the batch head

Every heavy command waited for the speed-measurement gate first (clear every time, 10:38 to 11:13 UTC). Logs in the session scratchpad, `console/s2/v/logs/`. Head d9bd583 for checks 1-5 and the rigs; 7396d5c (allowance only) for the size check and the pictures.

| # | Check | Result line |
|---|---|---|
| 1 | `flutter analyze --no-pub` | exit 0, "No issues found! (ran in 1.3s)"; the picture harness alone: "No issues found! (ran in 1.5s)" |
| 2 | `flutter test --no-pub --exclude-tags golden` | exit 0, "01:44 +1431: All tests passed!" (1,349 + 82 new) |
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
| 4a | `check_campaign_fields` | exit 0, "campaign fields ok — 88 fields across 8 forms, every one accounted for" |
| 4a | `check_sharing` | exit 0, "sharing: ok — 336 files, no copy advises publishing a sheet" |
| 4a | `check_intake` | exit 0, "intake: ok — every field reaches a column, every column has a source" |
| 4a | `check_indexes` | exit 0, "indexes: ok — every composite query has a declared index" |
| 4b | 76 rule rigs (S2 changes three rig-read files: `booking_detail.dart` by bookingvoucher, `admin_leads.dart` by b2cspeed, `admin_marketing.dart` by b2cspeed and campaignlead) | run inside `unshare -n` (only `lo` in the namespace), local Firestore emulator, firebase-tools from batch 0.1's folder, no credentials, `tool/rules/node_modules` linked to batch 0.1's for the run and removed after: "# tests 231", "# pass 230", "# fail 1" (`gatewaycontract.test.mjs`, pre-existing, B01-11). The file-level results are identical to S1's run; campaignlead's 22 and bookingvoucher's 18 tests and b2cspeed pass. 64 s. |
| 5 | `check_routes_parity` | exit 0, "all manifest routes resolve to a runtime route" |
| 5 | `check_spa_fallback` | exit 0, "spa fallback: every real route reaches the app, every bogus slug 404s" |
| 6 | `flutter build web --release --no-pub --no-web-resources-cdn` | exit 0, "✓ Built build/web" (63.5 s on d9bd583; 72.2 s on 7396d5c) |
| 7 | `precompress.mjs` | exit 0, "Pre-compressed 59 files: 36.70 MB raw → 13.87 MB gzip → 10.67 MB brotli (23% under gzip)" |
| 7 | `check_bundle_size.mjs` at allowance 1,160 (d9bd583) | exit 1, "FAIL console part main.dart.js_1.part.js.br 399797 B (limit 395,678 B = base 394,518 + allowance 1,160)" |
| 7 | `check_bundle_size.mjs` at allowance 5,279 (7396d5c) | exit 0, "main.dart.js.br 1006342 B (budget 1,050,000 B)", "console part main.dart.js_1.part.js.br 399797 B (limit 399,797 B = base 394,518 + allowance 5,279)", "bundle size: every shipped file is under budget" |
| 8 | pictures | 130 taken, 12 pairs committed (section "Pictures"); retaken after the review: 160, 16 pairs (section "After the review") |
| 9 | look by eye at 390 | every after picture at 390, light and dark (section "Look by eye at 390") |
| + | `rule_pins.mjs` | exit 0, "all hold (236/236)" |
| + | beyond the nine (PLAN §6.3 item 3) | `booking_quick_add_widget_test` (11, it covers Save & Open, Save & New and Save & Duplicate), `booking_lens_test` (49), `booking_costs_test` (15), `booking_document_test` (6), `doc_number_test` (5), `attribution_labels_test` (21) run by name: "+105: All tests passed!"; `gateway.test.mjs` and `rules.test.mjs` "ok" in the rig run |
| + | `git status` after the checks and the builds | clean (the harness was the only new folder until this commit) |

### Sizes

| Build (same machine, Flutter 3.50.1 / Dart 3.14.0) | main.dart.js.br | main.dart.js raw | Console part .br | Part raw |
|---|---:|---:|---:|---:|
| `lib/` at 5b02e42 (the S2 base) | 1,006,337 | 4,648,520 | 395,678 | 1,879,191 |
| S2 head d9bd583 | **1,006,342** (+5) | 4,648,955 | **399,797 (+4,119)** | 1,899,150 |
| 7396d5c (allowance only), rebuilt | 1,006,342 | 4,648,955 | 399,797 | 1,899,150 |

- **main.dart.js.br: 1,006,342 B, under the 1,007,011 B limit** (669 B to spare). It moved by +5 B against the base build because dart2js's renaming is whole-program (B-S1-1); no code moved into main (S2 touches nothing outside `lib/features/admin/`).
- **Console part: +4,119 B brotli** (+19,959 B raw). The allowance was raised by exactly that, to 5,279 B; 14,721 B of the owner's 20,000 B remain (B-S2-4). The S2 plan's own estimate was 1,800 to 3,200 B, and its stop line (D-7) 4,000 B: the measured growth is **119 B over that line**. The raise is its own commit (7396d5c) so the lead can drop it and ask for a trim first.

## Pictures (check 8)

Harness `tool/shots/s2/` (outside `test/`): `s2_common.dart` (the batch 0.1 camera's parts and the S1 harness's shell chrome: rail, top bar, "Switch to dark", reduced motion, error collector, SAMPLE band, sha256 manifest), `s2_booking_frames_test.dart` (F1-F8) and `s2_enquiry_frames_test.dart` (F9-F13). Offline fakes record what each write receives; a write can be made to refuse with `permission-denied`; an error nothing on the screen catches is recorded, not hidden. Firebase is asserted not initialised before and after; nothing leaves the machine. All data SAMPLE.

**Before and after.** After: the head's `lib/`. Before: F9-F13 with `lib/` at **5b02e42**; F1-F8 with `lib/` at **0c489da**, because 5b02e42 cannot open those dialogs offline (the booking page builds the live database client while it draws). 0c489da is 5b02e42 plus four test entry points and changes nothing staff see (B-S2-2). `lib/` was restored with `git restore` after each set; `git status` showed only the new harness folder.

**Frames (13):** F1 service, Selling "45,000", Save; F2 service, Travellers 2 and Selling 45000 typed; F3 service, Save refused; F4 cancel, refund "25,000"; F5 cancel refused; F6 Add booking from a lead that already has a booking, Save & New; F7 a stored PDF in the viewer; F8 the X on a cost line; F9 lead department changed; F10 the same, refused; F11 DEAL VALUE saved, refused; F12 campaigns, filter "archived" with no match; F13 no campaign, the seed (after set only: pressed).

**130 pictures** (13 frames x 5 variants x 2 sets; all retaken after the review with three more frames, 160: see "After the review" and INDEX.md, which now describes the retaken set). Committed (rule B01-17): **12 pairs, 24 pictures** in [`screenshots/after-S2/`](../screenshots/after-S2/INDEX.md), with `INDEX.md` and `index.json` (sha256, writes received, uncaught errors, overflow sources and clock text of all 130).

What the fakes recorded (every variant alike):

| Frame | Before | After |
|---|---|---|
| F1 | dialog closed; write `sellPkr 0` (typed 45,000) | no write; dialog open with the stop sentence |
| F3, F5 | dialog closed; write refused; the refusal uncaught (`[cloud_firestore/permission-denied]`), nothing on screen | write refused; the reason inside the dialog, entries kept |
| F4 | dialog closed; cancellation written with `refundDuePkr 0` (typed 25,000) | no write; dialog open with the stop sentence |
| F6 | `create` answered "already existed"; green "MF-BKG-991231-0001 saved 11:11" (wall clock), form cleared, "Done" | the same answer; "This lead already has booking MF-BKG-991231-0001. Nothing new was saved." and "Open booking", form kept |
| F8 | write at once: `otherCosts: Bank charge` (Courier removed) | no write; the question shown |
| F9 | `setLeadDept(visas)`; panel closed | the same write; panel open, "Department saved: Visa Department." |
| F10 | refused, uncaught; panel closed | refused; panel open, "Department change not confirmed. …", control still on Sales |
| F11 | refused, uncaught; panel open, nothing said | refused; "Not confirmed. …", value and Save kept |

Errors and overflows (sources from the manifests):
- **Every overflow in the after set is also in the before set, from the same widget:** Add booking's form row at 390, 80 px right (`booking_quick_add.dart:240`, 236 at the base); the costing panel's header row at 390, 5 px (`booking_costing.dart:79`); the leads list behind the lead panel at 390, 372 px bottom (`admin_leads.dart:368`, 367 at the base) and the Assign dropdown, 59 px right; the campaign list rows at 390, 68 and 82 px (`admin_marketing.dart:326`, 303 at the base). None at 1440.
- **Before only:** F6 at 1440 (light and dark): a debug-build layout failure in Add booking once its sitting list has a row ("RenderViewport does not support returning intrinsic dimensions", then repeated semantics assertions); the picture is written, the run ends "Some tests failed" for that frame. The after set never adds the row for an existing booking. Pre-existing, B-S2-6. F6 at 1440 was first taken by a harness that stopped on that failure; the harness was made to survive it and **all 130 pictures were retaken with the final harness** (the first set is kept in the scratchpad, `shots-run1/`).
- The 390 reduced-motion pictures equal the 390 light ones byte for byte in 25 of 26 (before-F6 differs by the clock in "saved 11:11").

## Look by eye at 390 (check 9)

Opened with the Read tool at full size: every after picture at 390, light (13) and dark (13); the reduced-motion set is byte-identical to light. Before pictures opened: 390 light F1, F6, F7, F8, F11, F12. No picture has a sideways page scroll; the main button of each screen is on screen and inside the dialog (Save, Cancel booking, Save & Open, Remove cost, Create and publish, Close, Clear filter). Findings:

- **The stop sentence and the problem line** are visible without scrolling in the service dialog (under the three-box row, and above Cancel / Save) and in the cancel dialog, in light and dark; in dark they are salmon on the dark surface.
- **Add booking (F6), S2's own line cut at 390** (as first built): the sentence ran past the dialog's right edge and split the booking number at "MF-". Fixed after the review: three lines, each inside the dialog (B-S2-7).
- **Cancel dialog (F4)** (as first built): the penalty box's read-back line touched the refund box's floating label, at every width and in both themes, not only at 390 light as first written here. Fixed after the review with a small gap (B-S2-7).
- **Pre-existing, seen again, not S2's:** the three-box row's labels are cut at 390 in light ("Travelle…", "Cost (P…", "Selling …", G08-P41, batch 22); the refund box's helper is cut to two lines ("…goes unp…", `helperMaxLines: 2`, unchanged); the lead panel's Assign dropdown overflows 59 px; the Add booking form overflows 80 px; the costing header 5 px. The text selection handle (the drop under the cursor) overlapped the read-back line in F2 and F3: it is the test's touch cursor, present on phones while typing; the retaken pictures hide it after typing.
- **Dark:** the S2 lines use the console's dark error, success and warning colours (salmon, green, amber) on the dark surface; "Open in new tab", "Download", "Clear filter", "Keep cost" and "Open booking" are light blue. The dialogs' dark look (title face, pill buttons) is the console's existing dark theme, the same before S2.

## Keep items

KP-044, KP-046 to KP-051, KP-053, KP-054, KP-127, KP-129, KP-131 (PLAN §6.3 item 3) and the critique's additions KP-041 to KP-043, KP-045, KP-056, KP-128, KP-130 were kept: S2 changes none of the code paths they name except where the final plan §5 says how each survives, and the tests it names for them are in the suite that passed in check 2. KP-047 (a hidden cost carried through untouched) has its own new test (T4); KP-048 ("<number> saved HH:MM" for a new booking) T13.

## How to undo

Revert the batch merge, or the commits one by one: d9bd583 (campaigns), 3b7b4a3 (lead panel), 1646511 (cost line), dee8a25 (PDF), ac6b897 (Add booking), 23214fb (cancel), 63224e0 (service), then 7396d5c (allowance) and this docs commit. 0c489da (seams) and 50cac6b (helpers) change nothing staff see and can stay or go. Each repair commit can be reverted alone (the cancel and service commits need 50cac6b). No stored value, field, gateway action, payload, number format or price changed, so reverting restores today's screens exactly, and brings the silent faults back: "45,000" stored as Rs 0, refused saves closing with nothing said, a second booking reported as saved, PDFs that cannot be opened, cost lines removed with no question, enquiry changes closing the panel unconfirmed, and a filter offering to reset the Saudi campaign. The pictures and the harness are outside the app (`docs/`, `tool/shots/s2/`).

## Notes for the lead and the owner

- **Size over the plan's stop line by 119 B** (B-S2-4): raised as instructed, in a commit of its own. After the review fixes S2's growth is 4,477 B (+358 B, B-S2-8), 477 B over the plan's 4,000 B line; again its own commit (e70ac41).
- **Before pictures of the booking dialogs from 0c489da**, not 5b02e42 (B-S2-2).
- **Held:** G08-P20 (BF-116) and the seed refusal (BF-75); the false code comment above the seed's routing write is left inside the campaignlead rig's slice and goes with BF-75 (B-S2-5).
- **Not done here:** no browser run (Route C) of the real rules refusal on the local emulators (plan D-6, optional); the 20-second limit and the lead panel's "cannot close while saving" rest on the widget tests and the pictures, not on a browser. The number box's browser behaviour above 2^53 rests on a test that hands it the browser's reading, not on a dart2js run.
- **Recorded for batch 22:** the Add booking width at 390 (B-S2-7), the wide-window debug failure and the Super Admin department default (B-S2-6), and the pre-existing stale-write window behind every `repo.save` (plan D-11), which the cost-line question makes a little more likely.

## After the review (4 December 2026)

Three reviews of b34ca96 (behaviour and constraints: passed with four things to fix; tests and checks: passed with three; pictures: not passed). Every finding was checked against the code or the pictures; none was found wrong, two optional ones were left with a reason. Commits 830a938 to the docs commit below, on `console/batch-S2`; nothing pushed.

| Finding | What was done | Commit |
|---|---|---|
| B-S2-1 / D-3 said `0x10` was the one input that saved before and stops now; untrue (16-digit numbers below 2^53 and `-0x10` too: 10 of the review's 225 cases) | Fixed in the box rather than in the words: whole numbers compared digit for digit at any length, hex up to 2^53 - 1 read as its value. The first version used BigInt and pushed main.dart.js.br over its limit (1,007,133 B); replaced without it. The review's matrix re-run: 85 of 225 save exactly as at 0c489da, 140 stop, every one a value 0c489da stores wrongly; 0 correct values stop, 0 stop without a sentence. B-S2-1 and the plan's D-3 corrected | 830a938, 134c568 |
| "Not saved: check the numbers marked above." stayed after the boxes were corrected | Goes as soon as every box agrees again (service and cancel dialogs); T1 and T7 check it | de25fb5 |
| R7 departure not recorded: no "Cost removed." | "Cost removed." added on removal only (T15); the remaining wording departure recorded (B-S2-9) | de25fb5 |
| The seed's question left out some resets | Now also names the name, who created it, supplier limit, last sync, and the lead alerts, WhatsApp and sheet switches turned back on (T23) | e0c5fbb |
| Blocked new tab says nothing | Left, with reason: needs `lib/core/utils/export/pdf_open_web.dart`, shared with the quotation PDFs (B-S2-9, batch 21) | — |
| 390 px overflow of the service dialog's dropdown | Pre-existing, identical at 0c489da: nothing for S2 (G08-P41, batch 22) | — |
| T13b guarded nothing; B-S2-3 misdescribed the double-tap tests | T13b presses the handler twice before a redraw: fails without the guard and at 0c489da, passes at the head. B-S2-3 and this file reworded to what was measured | de25fb5 |
| "Fails without the repair" proof is at 0c489da, a compile failure at 5b02e42 | Said plainly in "Tests" above | this commit |
| The penalty line touched the refund label at every width and theme | Gap added; F4, F4b, F5 retaken at 1440 and 390, light and dark; B-S2-7 and "Look by eye" corrected | de25fb5 |
| G12-P20 and other built repairs had no picture | New frames F11b (DEAL VALUE saved), F3b (no answer after 20 s), F4b (cancel dialog like for like); INDEX.md lists the repairs still without a picture and the test for each | 5e9da54, 2b91b19 |
| Before F1, F3, F4 (and F5) are one closed-page picture | Captions and INDEX.md say so and point to the recorded writes; F4b is the cancel dialog's like-for-like pair | 2b91b19 |
| F6 split the booking number at its hyphen; F6 caption overstated the before | Notice on three lines; caption corrected ("the customer and price are emptied", the service fields stay) | de25fb5, 2b91b19 |
| "Rs" split from its figure; cursor handle over the line; path split; "at … at once" | Handle hidden in the harness; seed sentence reworded ("at once, at the address …"); the "Rs" split and the path break left, with reasons (B-S2-9) | 5e9da54, e0c5fbb |

### Checks re-run on the final code

Gate clear before every heavy command (11:38 to 12:10 UTC). Logs in the session scratchpad, `console/s2/fix/logs/` (rigs in `console/s2/v/logs/fix-rigs-final.*`).

| Check | Result |
|---|---|
| `flutter analyze --no-pub` (2b91b19) | exit 0, "No issues found! (ran in 1.7s)" |
| `flutter test --no-pub --exclude-tags golden` (2b91b19) | exit 0, "01:43 +1436: All tests passed!" (1,349 + 87 new) |
| The 17 node checks (five guards, ten pipeline checks, routes parity, SPA fallback) (2b91b19) | all exit 0, same last lines as the table above |
| `rule_pins.mjs` | "all hold (236/236)" |
| PLAN §6.3 named tests | "+105: All tests passed!" |
| 76 rule rigs, inside `unshare -n` (only `lo`), local Firestore emulator, `tool/rules/node_modules` linked to batch 0.1's for the run and removed after | "# tests 231", "# pass 230", "# fail 1" (`gatewaycontract.test.mjs`, "no accepted action is unroutable", pre-existing, B01-11); file-level results identical to the S2 head run; 64 s. A first attempt without the node_modules link failed four files on a missing package and is not counted |
| Release build + precompress + `check_bundle_size` (lib as at 134c568, unchanged since) | build exit 0 (68 s); "main.dart.js.br 1006753 B (budget 1,050,000 B)"; "console part main.dart.js_1.part.js.br 400155 B (limit 400,155 B = base 394,518 + allowance 5,637)"; "bundle size: every shipped file is under budget" |
| Pictures | 160 taken (16 frames x 5 variants x 2 sets), 16 pairs committed; the after set retaken at e70ac41 is byte-identical to e0c5fbb's (80 of 80); every after overflow is in the before set from the same widget; no after picture has an error, an uncaught error or an unreached step; reduced motion equals 390 light in 31 of 32 (before-F6 prints the clock) |
| Look by eye | opened: 390 light after F4, F4b, F6, F3b, F11b; 390 dark after F2, F4, F5, F13; 1440 light after F4, F6; 390 light before F4b |
| `git status` after the checks | clean |

### Sizes after the review

| Build | main.dart.js.br | main.dart.js raw | Console part .br | Part raw |
|---|---:|---:|---:|---:|
| S2 head b34ca96 (d9bd583's `lib/`) | 1,006,342 | 4,648,955 | 399,797 | 1,899,150 |
| First review fix, with BigInt (e0c5fbb's `lib/`, not kept) | 1,007,133 (over 1,007,011) | 4,649,095 | 403,513 | 1,910,346 |
| Final (134c568's `lib/`, unchanged at the head) | **1,006,753** | 4,648,959 | **400,155 (+358)** | 1,900,322 |

The allowance was raised by the measured +358 B to 5,637 B (B-S2-8); 14,363 B of the owner's 20,000 B remain. main.dart.js.br is 258 B under its limit: +4 B raw, +411 B brotli from dart2js's whole-program renaming (B-S1-1).

