# Batch 0.1: screenshot camera, before pictures, housekeeping

4 December 2026. Local branch `console/batch-0.1`, cut from `4ddf951` on `claude/homepage-travel-redesign-lceb3b` (the lead's Q1). Nothing was pushed, merged, deployed or dispatched. No login, token or live credential was used, and nothing in Firebase, Firestore or Drive was read, changed or deleted. Plan: `plan/batch-0.1/PLAN-batch-0.1.md` with the lead's answers in `plan/batch-0.1/README.md`.

## Changelog (business words)

Nothing you can see changes. We set up the camera that photographs every console screen at computer and phone width, took the "before" pictures, and tidied unused code.

## What was done

| Plan step | What | Commit |
|---|---|---|
| S1 | The strings the rule rigs require of the 12 rig-read files the plan touches: 179 pins (236 with the 9 files outside the plan), all hold | 639243c |
| S2 | Offline camera (Route A) in `tool/shots/`, outside the app and outside `test/` | ff962d5 |
| S5 | SAMPLE data for the populated pictures (0.1b), in `tool/shots/admin/fixtures.dart` only | 4ca5833 |
| S6 | Browser camera (Route C) for the seven surfaces the offline camera cannot draw, local emulators only | 9db4116 |
| S10 tool | Picture index and 222-rule checker (`tool/shots/build_index.mjs`) | f4674dd |
| Q9 | Console-part size limit in `tool/build/check_bundle_size.mjs`: 394,518 B brotli, allowance 0 | 428f889 |
| S3 | Camera fixes from the first compile and trial | 7fd3fe3 |
| S5 | Camera fixes from the populated run (debug notices recorded, offline gaps) | 15a33fa |
| S9 | Browser camera fixes from the first Route C runs | ef168c6, 8e50c4b |
| S9/S10 | Index counts Route C connectivity probes and checks earlier runs' verdicts | 445c62e |
| S10 | Before pictures, manifests, index, INDEX.md, rigs starting state | 65fa1f4 |
| S11 | Deletions: `admin_tokens.dart` whole; `ResponsivePage`, `MoneyText` and their two imports | 33ba655 |
| S12 | These notes, the plan corrections | this commit |

The deletions (33ba655) touch two files under `lib/` and nothing else:
- `lib/features/admin/design/admin_tokens.dart` deleted whole (Q5): `AdminColors`, `AdminSpacing`, `AdminRadius`, `AdminShadow`, `AdminType` and an unused duplicate `AdminBreakpoints`. Nothing imported it.
- `lib/features/admin/widgets/admin_responsive.dart`: `ResponsivePage` and `MoneyText` with their docs, the imports of `console_palette.dart` and `typography.dart`, and a comment-only header update. 4 lines added, 272 removed across both files.
- **AppMeter stays** (PLAN.md:1267; Q2: batch 0.3 re-points `test/golden_console_test.dart:124` and deletes it in the same commit).
- Compared with the base, nothing under `test/`, `pubspec.*`, `analysis_options.yaml`, `firestore.rules`, `.github`, the `Dockerfile`, `tool/rules`, `server` or `functions` changed.

## The standard nine on the batch head (33ba655)

Every heavy command waited for the speed-measurement gate first; it was clear each time. Logs are in the session scratchpad (`console/b01/runs/`), not kept in the repository.

| # | Check | Command | Result |
|---|---|---|---|
| 1 | Analyzer (covers `tool/shots/`) | `flutter analyze --no-pub` | exit 0, "No issues found! (ran in 3.5s)" |
| 2 | Tests | `flutter test --no-pub --exclude-tags golden` | exit 0, "+1311: All tests passed!", 1 min 32 s |
| 3 | Five guards | `node tool/build/check_{glyphs,toolbars,contrast,motion,package_consistency}.mjs` | 5 of 5 exit 0 |
| 4a | Ten pipeline checks | `node tool/build/check_{density,dialog_actions,glossary,vouchers,deadfields,owner_docs,campaign_fields,sharing,intake,indexes}.mjs` | 10 of 10 exit 0; density "7 wide-padded surface(s), all 7 acknowledged" |
| 4b | 76 rigs | the S8 command again (below) | first run: 229 pass, 2 fail; second run: 230 pass, 1 fail, identical to the starting state |
| 5 | Routes | `check_routes_parity.mjs`, `check_spa_fallback.mjs` | both exit 0 ("145 manifest routes … all resolve"; "every real route reaches the app, every bogus slug 404s") |
| 6 | Release build | `flutter build web --release --no-pub --no-web-resources-cdn` | exit 0, "Compiling lib/main.dart for the Web… 70.5s", "✓ Built build/web"; `git status` clean after |
| 7 | Size | `node tool/build/precompress.mjs && node tool/build/check_bundle_size.mjs` | both exit 0, "bundle size: every shipped file is under budget" |
| 8 | Pictures | `build_index.mjs --set before`; verification camera and `--compare before` | both PASS (below) |
| 9 | Look by eye at 390 | all 381 pictures at 390 | viewed; findings below |

Also run: the rule-pin record on the head (`node tool/enterprise_audit/admin/rule_pins.mjs`): exit 0, "all hold (236/236)".

**Test count.** The pipeline-equivalent count is **1,311**, not 1,318. BL-baseline ran the whole suite (1,318 passed and 13 failed, 1,331 tests). Four files are tagged `golden` (`phase1_goldens_test.dart` 6, `admin_redesign_golden_test.dart` 9, `golden_promo_test.dart` 2, `golden_console_test.dart` 3: 20 tests, of which 7 passed and 13 failed in BL). 1,331 − 20 = 1,311. No file under `test/` changed on this branch.

### Bundle sizes (check 7)

| File | Brotli | Uncompressed | Limit |
|---|---:|---:|---:|
| `main.dart.js` | **1,007,011 B** | 4,648,477 B | 1,050,000 B (budget), and not above the base's 1,007,011 B |
| Console part `main.dart.js_1.part.js` | **394,518 B** | 1,875,002 B | 394,518 B (base 394,518 + allowance 0) |

Both are byte-for-byte the base's figures: the deleted classes had no users, so the compiler had already dropped them. The other budgeted files: canvaskit.wasm 2,271,173; chromium/canvaskit.wasm 1,551,043; skwasm.wasm 1,216,263; canvaskit.js 24,420; skwasm.js 15,009; flutter_bootstrap.js 5,685 B (all brotli, all within budget). Toolchain: Flutter 3.50.1, Dart 3.14.0, local. The console part is the deferred part that contains "Procurement Desk"; `check_bundle_size.mjs` found the same part (`main.dart.js_1.part.js`) and lists 23 parts the console loads.

### Rigs (checks 4b and B5)

Command (as `deploy.yml:313-321`, plus TAP and spec reporters), firebase-tools 15.38.1 (pinned), Firestore emulator v1.22.0, OpenJDK 21.0.13.1, Node 22.23.5 (CI uses Node 20; Q6), no credentials, outbound network blocked by `HTTPS_PROXY=http://127.0.0.1:9` and a loopback-only network namespace (`unshare -n`):

```
firebase emulators:exec --only firestore --project mavensfly-rules-test \
  "cd tool/rules && node --test --test-concurrency=1 *.test.mjs"   # NODE_PATH=server/node_modules
```

| Run | Commit | node:test results | Self-counted checks | Time |
|---|---|---|---|---|
| Starting state (S8, `RB-rigs-baseline.md`) | 15a33fa | 230 pass, 1 fail | 3,436 passed, 1 failed | 58.5 s tests, 62 s with emulator |
| End, first run | 33ba655 | 229 pass, 2 fail | 3,434 passed, 3 failed | 59 s |
| End, second run | 33ba655 | 230 pass, 1 fail | 3,436 passed, 1 failed | 60 s |

- The one failure in every run: `gatewaycontract.test.mjs` check 2, six quotation actions "accepted by the API, handled by nobody" (`quotationSave`, `quotationPdfStore`, `quotationVoucher`, `quotationStatus`, `quotationBookings`, `quotationMasters`). It reads source only. The rig was last changed on 1 Oct (0edec56) and the actions arrived on 24 Nov (a083558); the rig most likely lags the quotation channel (`functions/quotation-channel.js`). Recorded, not fixed.
- The extra failure in the first end run is a **time-dependent rig fault**, not the deletions: `voucher.test.mjs` checks "nor the supplier's tax line" (`!flat.includes('630')`) and "no *Seen field survives" (the same value) over the JSON of a voucher model that carries `issuedOn: new Date().toISOString()` (`functions/voucher-model.js:341`). Whenever the clock's ISO string contains "630" (for example milliseconds `.630`), both checks fail. Shown directly: the model built with `now = 2026-12-04T05:10:12.630Z` contains "630"; with `.631Z` it does not. The rig passed alone three times in a row, and the second full run matched the starting state result for result (all 231). No rig and no `tool/build` check reads either changed file.

## Pictures

### The before set (`screenshots/before/`, commit 65fa1f4)

`node tool/shots/build_index.mjs --set before`: exit 0, **PASS**; checks a, b, c, d and integrity ok.

| | Count |
|---|---:|
| Pictures | **711** (Route A 603, A-composed 13, Route C 95), plus 17 legacy PNGs left untouched |
| By folder | 1440x900 light 165, 1440x900 dark 165, 390x844 light 163, 390x844 dark 163, 390x844 light reduced motion 55 |
| By state | empty 167, loading 180, error-connection 144, populated 175, and the Route C states (form, checking, could-not-check, awaiting-access, stub-ok, stub-down, connection-lost, none, routed: 5 each) |
| 222 rule (light, both widths, 3 counted states) | **37 of 37 sections**, 222 counted pictures, missing none |
| Dark | 37 of 37 complete (328 pictures) |
| Reduced motion | 37 of 37 sections (55: Route A 36, Route C 19) |
| Populated SAMPLE | 175 (Route A 140, Route C 35); 35 of 37 sections at both widths in light |
| Shell extras | Route A 8, Route C 20 |
| Captioned (a caveat on the band) | 46 |
| Threw | 0 |
| Route C live-host attempts | 0 in every kept run |
| Loading or error picture identical to empty ("flattened") | 100 |
| Not photographed | 4 (below) |
| Size | 124,560,375 B of new PNGs (Route A 101,053,201; Route C 23,507,174) |

- Route A was taken on 15a33fa (run time 02:56:19 UTC), Route C on ef168c6 (94 pictures) and 8e50c4b (one retake). `lib/` on all three is identical to the base.
- Flutter 3.50.1, Dart 3.14.0; Chromium 158.0.8127.36; firebase-tools 15.38.1.
- Route A timings: before set 476 pictures in 2 min 46 s; populated 140 pictures in 1 min 31 s; 0.39 s per picture on average in the trial.
- Route C: five passes of 19 frames, 4.6 to 7.3 min each; 77 frames reached normally, 18 by the resize fallback.

### Verification after the deletions (check 8)

```
flutter test tool/shots/admin_console_shot_test.dart --no-pub --dart-define=SHOT_SET=after-0.1 \
  --dart-define=SHOT_COMMIT=33ba655 --dart-define=SHOT_THEMES=light
node tool/shots/build_index.mjs --set after-0.1 --compare before
```

- Camera: exit 0, 259 tests passed, "256 picture(s), 0 threw, 0 failure(s)", 1 min 37 s.
- Compare: exit 0, **PASS**. "251 equal, 5 named exception(s), 0 differ, 0 without twin; same day: true".
- The 5 exceptions are the Dashboard greeting, which changes with the hour (before taken at 02:56 UTC, after at 05:08 UTC): `01-dashboard--empty` at 1440 and 390, and three shell pictures that show the Dashboard behind them (`00-shell.notifications`, `00-shell.rail-collapsed`, `00-shell.drawer`). Each difference is confined to one box around the greeting (largest 299 x 69 px); cropped side by side, the before reads "Good night, Demo" and the after "Good morning, Demo".
- The after-0.1 pictures are not committed (they equal the before set); they are kept in the session scratchpad.

### Look by eye at 390 (check 9)

All 381 pictures at 390 (163 light, 163 dark, 55 reduced motion) were viewed on 24 contact sheets at about a quarter of their size, light and dark side by side. Earlier steps also read about 140 of them at full size. No camera fault was seen: no blank picture, no wrong theme, no debug banner, every populated picture carries the SAMPLE band, loading shows skeletons (WhatsApp Templates shows a spinner) and errors show "Could not load …". Recorded as today's state, not as failures (overflow stripes are debug-only markers staff never see):

- **Services & Rates is unusable on a phone today.** In every state and both themes its heading breaks into one letter per line down the left edge, with large overflow stripes (2 per picture).
- **File Costing, populated:** the file card's text breaks into one letter per line.
- The vendor dialog's WhatsApp help text collapses into a one-letter column (Procurement Desk vendor sheet).
- The header button is cut off at the right edge in Vouchers, Bank & Cash and Finance Users.
- User Management, populated: an overflow stripe runs down through every row.
- Quotations, Leads & CRM and Procurement Desk, empty: a large overflow band at the bottom of the first screen.
- Vendor WhatsApp Templates: the "Test messages are built…" text is squeezed into a narrow column.
- Visas and Finance Dashboard have no section heading at 390.
- Error messages run to the screen edges.
- Booking CRM populated opens on "Needs attention" and shows no rows although 40 bookings exist.
- Dark mode: the Dashboard figure cards and the notification dialog stay white; text fields show only an underline; the sign-in page stays light.
- Overflow stripes at 390 per section (index): Invoices & Receipts 80, WhatsApp Templates 30, Services & Rates 14, User Management 14, Finance Users 9, Group Tickets 8, Vendor WA Templates 6, and 4 each in Quotations, Leads & CRM, Marketing Pages, Procurement Desk, Finance Dashboard, Vouchers, Bank & Cash.

## Caveats

- **Not photographed (4):** Packages & Services and Services & Rates at 390, populated, light and dark. The app's own ListTile layout check ("Trailing widget consumes the entire tile width") stops the layout under `flutter test`. The cause is in `lib/` (`admin_packages.dart` `_tile`; the item ListTile in `admin_services_cms.dart`); only a release build in the browser could draw them, and they were not added to Route C.
- **Route C captions (Q8, accepted):** awaiting access is reachable only with an emulator-only rules variant (5 pictures); the Diagnostics health answers come from a local SAMPLE stub (10); send, approve and vendor sheet at 390 are reached by resizing from 1440 (9); the three lead frames at 390 were opened at 1440 and resized because the camera could not scroll the 390 lead list (9; whether a finger can scroll it was not tested).
- **A change to the live-host guard that needs the lead's acceptance.** The vendored Firestore SDK loads `www.google.com/images/cleardot.gif` as a connectivity test when a request fails. `guard.mjs` now treats exactly that URL shape, as a GET image request, as a separate kind, "probe": aborted, never answered, counted per frame. Everything else on google.com still discards the run. The before set has 61 aborted probes, all in the five Settings connection-lost frames.
- **Direct internet egress is open on this machine.** The plan's proxy variables alone would not have blocked Node's `fetch`. Every rigs run and every Route C run used a loopback-only network namespace as well.
- **Size.** The plan estimated 45-60 MB of PNGs; the committed set is 124.6 MB (Q4 was answered "commit all" on that estimate).
- **Toolchain (merge prerequisite).** The console-part base (394,518 B) was measured with Flutter 3.50.1 locally. CI (`deploy.yml:72`, `channel: stable`) and the production image run an unpinned stable Flutter, and `check_bundle_size.mjs` runs in both (`deploy.yml:164`, `Dockerfile:162`). Build the base on the pipeline's toolchain and confirm or re-set `CONSOLE_PART_BASE` before this reaches `main`.
- Emoji in the WhatsApp Templates populated pictures show as empty boxes (no emoji font in the offline camera).
- The Visas populated picture is the app's built-in country list under the SAMPLE band (Visas has no fixture by design).
- Settings connection-lost is byte-identical to Settings empty in all five passes: the app shows no offline state there.
- After "Switch to dark", widgets that never redraw keep their light colours until the screen is rebuilt; the camera rebuilds once so the pictures show a dark load.

## What was not done, and why

- No push, merge, deploy or workflow run: the orchestrator decides.
- `gatewaycontract.test.mjs` and the `voucher.test.mjs` clock fault are recorded, not fixed (0.1 changes no rig and no rig-read file).
- The four offline gaps were not drawn by the browser camera (not among its seven surfaces).
- The 390 eye check was done on contact sheets, not on every picture at full size; no automated pixel scan for blank pictures (PIL is broken on this machine); the composed Quotations frame was compared by sha256 only.
- The 1440 pictures were not all viewed by eye (check 9 is about 390).
- The plan documents themselves were not edited; the corrections are in `plan/PLAN-corrections.md` (Q10).
- The verification set covered light only (256 pictures), as the plan says; dark was not re-photographed after the deletions.
- The console-part limit was not measured on the CI toolchain.
