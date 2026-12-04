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
| S12 | These notes, the plan corrections | 5be6004 |
| Review | Camera draws text with no font family in the production default face | 78fe922 |
| Review | Quotations populated retaken; index: populated coverage by what the picture shows, review captions, identical-across-sections and 1440 overflow summaries; these notes | this commit |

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
| Populated SAMPLE | 175 (Route A 140, Route C 35); 35 of 37 sections photographed at both widths in light, **27** of them showing SAMPLE data (below) |
| Shell extras | Route A 8, Route C 20 |
| Captioned | 95: 46 caveats (Route C on the band, A-composed in the index) and 49 review captions in the index (below) |
| Distinct among the 222 counted | 152 (below) |
| Threw | 0 |
| Route C live-host attempts | 0 in every kept run |
| Loading or error picture identical to empty ("flattened") | 100 |
| Not photographed | 4 (below) |
| Size | 124,560,375 B of new PNGs (Route A 101,053,201; Route C 23,507,174) |

- Route A was taken on 15a33fa (run time 02:56:19 UTC), Route C on ef168c6 (94 pictures) and 8e50c4b (one retake). The four Quotations populated pictures were retaken on 78fe922 after the review (below). `lib/` on all four commits is identical to the base.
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

### Review fixes (after 5be6004)

Three reviewers checked the batch head. What they found and what changed:

- **Boxes instead of text in Quotations, populated (fixed).** The row buttons' labels ('Open / Edit', 'Download PDF') were drawn as white boxes at 1440, light and dark. Their style, `TextStyle(fontSize: 12.5)` (`admin_quotation_list.dart:832` and `:855`), names no font family. Under `flutter test` such text falls back to the test font, and no font the camera loads can change that: a probe loaded Nunito as Roboto, Ubuntu, Cantarell, DejaVu Sans, Arial, sans-serif, FlutterTest, Ahem and the empty name, and unnamed text stayed 1 em per character each time. In the release web build it falls back to the engine's default face, the bundled family called Roboto, which `pubspec.yaml` maps to Nunito. The camera (78fe922) now finds every paragraph and text field whose text names no family, draws it in Roboto (Nunito-Regular), lays the frame out again with a zero-length pump, records the texts in the row (`default_family_text`) and **fails the shot** if any unnamed text is left.
  - A full Route A retake into scratch (616 pictures, 2 min 27 s and 1 min 18 s) found unnamed text in exactly 4 pictures, the Quotations populated ones (240 labels each, all 'Open / Edit' and 'Download PDF'). The other 612 were byte-identical to the before set except the 14 that show the Dashboard greeting (taken at 05:33 instead of 02:56 UTC). So no other picture had boxed text of this kind.
  - Those 4 were retaken into the before set on 78fe922 (`SHOT_ONLY=02`, populated, 26 s); their manifest rows record `default_family_text` and commit 78fe922.
  - With the narrower real text, the button row no longer needs shrinking, so `FittedBox(alignment: centerRight)` puts it at the right end of its 520 px slot: at 1440 the row buttons now start at the picture's right edge, as they would in the browser. Recorded as today's state.
  - `admin_quotation_bookings.dart:347` and `:360` use the same style; Bookings & Vouchers is not among the camera's surfaces, so no picture showed them.
- **"Populated" pictures that show no SAMPLE data (fixed in the index).** `build_index.mjs` now decodes each populated picture and its empty twin and counts the differing pixels above the band (`differs_from_empty_px`). Eight sections show no SAMPLE data on their first view at both widths: 12, 21, 26, 35 (0 px), 16, 17, 20 (30 to 260 px), and 05 Booking CRM (334 to 1,163 px: only the count badge "40"; the list opens on "Needs attention" with no rows). The reviewer counted 28 pictures; with Booking CRM it is **32**. They are captioned, listed in INDEX.md, and no longer count as populated coverage: **27 of 37** sections show SAMPLE data at both widths in light (35 photographed). The camera was not changed to select a party or account in these screens.
- **Content under the SAMPLE band that is not SAMPLE data (captioned in the index).** WhatsApp Templates, empty and populated (8 pictures): "Preview text is the app's built-in example, not SAMPLE data; emoji are not drawn (no emoji font in the offline camera)". Visas, empty and populated (8): "Built-in country list and prices from the app". A search of `lib/` for emoji found them in `notification_templates.dart` (WhatsApp Templates), `admin_logs.dart` (System Logs' "No failed emails on record. 🎉", shown only with the failures filter on), `admin_content_cms.dart` (photo and video markers, not set by the fixtures) and `vendor_pipeline_dialogs.dart` (a sample-message dialog the cameras do not open); only WhatsApp Templates shows emoji in a picture. System Logs and Website Content were checked by eye at 1440 light; the 390 pictures of those two were not re-checked. No emoji font was added (it would be a new asset).
- **Identical across sections (recorded).** INDEX.md has a new section listing pictures byte-identical across sections (8 groups), and states that **152 of the 222** counted pictures are distinct. The 390 loading skeleton is one image for 17 sections in light and in dark (18 in reduced motion), because the 390 loading frame has no title or breadcrumb. Nothing was retaken.
- **"Could not check your access" (captioned in the index).** The 5 lockout pictures were reached with a signed-in user who has no staff record, under the real rules. The card says "This is a connection problem, not a permission one" and then prints `[cloud_firestore/permission-denied]`. Caption: "the app reports a permission denial as a connection problem (app finding for the lockout batch)". Route C was not re-run; this caption is in the index only (these pictures carry no band).
- **Overflows at 1440 (recorded).** INDEX.md now totals both widths: 95 stripes at 1440 (Invoices & Receipts 80, Procurement Desk 13, Quotations 2) and 189 at 390.
- **firebase-tools contacted Google once outside the namespace (recorded).** During S7 (the emulator download, 03:04:03 UTC), firebase-tools fetched its public message of the day (`https://firebase-public.firebaseio.com/cli.json`, sent with `auth: false`; `lib/fetchMOTD.js`) and stored it in the scratchpad's `configstore/firebase-tools.json`. No credentials or project were involved, and no Route C or rigs run was affected (both ran inside `unshare -n`). Later batches: run every firebase-tools command after the jar download inside `unshare -n` (or with `CI=1`, which skips the fetch).
- **The rigs command is now saved.** `rigs.sh` in the session scratchpad runs the command below inside `unshare -n` and prints `ip -o link` from inside the namespace first. Run on this head (gate clear at 05:42 UTC): only `lo` exists in the namespace; node:test **231 tests, 230 pass, 1 fail** (`gatewaycontract.test.mjs`), 65 s, identical to the starting state.

```
unshare -n bash -c "ip link set lo up && ip -o link && exec env -u GOOGLE_APPLICATION_CREDENTIALS \
  -u FIREBASE_TOKEN -u CLOUDSDK_AUTH_ACCESS_TOKEN HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 \
  https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 XDG_CONFIG_HOME=<fresh> CLOUDSDK_CONFIG=<fresh> \
  NODE_PATH=<worktree>/server/node_modules firebase emulators:exec --only firestore --project mavensfly-rules-test \
  'cd tool/rules && node --test --test-concurrency=1 --test-reporter=tap --test-reporter-destination=<tap> \
   --test-reporter=spec --test-reporter-destination=stdout *.test.mjs'"
```

- **Not changed, by decision:** the cleardot.gif probe class in `guard.mjs` still waits for the lead (B01-9); the fonts.googleapis.com exception is now stated in B01-13; the stale `admin_tokens.dart` mention in `test/flutter_test_config.dart:19` and the now unused `isCompact` / `AdminBreakpoints.compact` are left for later batches (B01-14, B01-15), because 0.1 may not edit that test file and the plan leaves the breakpoints to batch 56.

Re-run after the fixes: `flutter analyze --no-pub`, `build_index.mjs --set before` (PASS), the after-0.1 comparison against the updated before set (PASS, 251 equal, 5 named exceptions), and the rigs (above). Results are in the commit message of this commit.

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
- Emoji in the WhatsApp Templates pictures show as empty boxes (no emoji font in the offline camera); captioned in the index.
- The Visas pictures show the app's built-in country list (Visas has no fixture by design); captioned in the index.
- Eight sections' populated pictures show no SAMPLE data on their first view; captioned, and not counted as populated coverage.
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
