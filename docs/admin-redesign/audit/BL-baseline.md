# BL: verified baseline of today's console build

Run on 3 December 2026 against the code on branch `claude/homepage-travel-redesign-lceb3b` (console code last changed in commit `6e315e1`, 2 December 23:58 +0500). Nothing was changed to make these pass. They are the numbers the redesign must keep green.

**In plain words:** today's console code compiles with no analyzer issues. Every automatic test that the deploy pipeline runs passes. 16 of its 17 source checks pass; one, the console density check, fails on one line. The deploy workflow on `main` has not succeeded since 2 October, so neither the Firebase copy of the console nor the database rules have been published since then (see the correction below). The release build compiles and stays under its size limit, with little room to spare: the budgeted file is 1,007,011 bytes compressed against a limit of 1,050,000. The only failing tests are pixel-comparison "golden" screenshots. The project deliberately keeps those out of the deploy pipeline, because they depend on the exact Flutter version they were drawn with.

## Toolchain

- Flutter 3.50.1 (stable, released 18–20 November 2026), Dart 3.14.0: the current stable release. The deploy pipeline uses the same channel without a pinned version (`subosito/flutter-action@v2` with `channel: stable` in `.github/workflows/deploy.yml`; `ghcr.io/cirruslabs/flutter:stable` in the Dockerfile).
- `flutter pub get` on this SDK moves seven transitive test and analyzer packages in `pubspec.lock` (`_fe_analyzer_shared` 99.0.0 to 111.0.0, `analyzer` 12.1.0 to 14.7.0, `clock` 1.1.2 to 1.1.3, `stack_trace` 1.12.1 to 1.12.2, `test` 1.31.1 to 1.32.0, `test_api` 0.7.12 to 0.7.14, `test_core` 0.6.18 to 0.6.20), adds `listen` 1.0.1, and raises the lock's Dart floor from 3.12.0 to 3.13.0. The pipeline runs `flutter pub get` on the same stable SDK, so it resolves the same way at build time. The lock file in the repository was left unchanged.

## What was run, in the deploy pipeline's order

| Step (as in `.github/workflows/deploy.yml`) | Command | Result |
|---|---|---|
| Dart analyzer | `flutter analyze` | **No issues found** (24 s) |
| Dart tests, goldens excluded | `flutter test` (all tests were run; the pipeline runs `--exclude-tags golden`) | **1,318 passed, 13 failed. All 13 failures are in the three files tagged `golden`**: `admin_redesign_golden_test.dart` (9: its reference images are not in the repository, "Could not be compared against non-existent file"), `golden_console_test.dart` (2) and `golden_promo_test.dart` (2: pixel differences on this SDK). With the pipeline's `--exclude-tags golden`, nothing fails. |
| Glyphs | `node tool/build/check_glyphs.mjs` | pass: "every rendered character is covered by the 10 bundled fonts" |
| Contrast | `node tool/build/check_contrast.mjs` | pass: "all pass" (weakest exempt pair: dark.lineStrong #6D8FBB, 3.75:1, borders only) |
| Motion | `node tool/build/check_motion.mjs` | pass: "all pass" |
| Package consistency | `node tool/build/check_package_consistency.mjs` | pass: 10 packages checked, 5 matched against `lib/data/sample_data.dart`, no disagreements (2 notes: malaysia-tour and thailand-tour are prerendered but not in the sample data) |
| Toolbars | `node tool/build/check_toolbars.mjs` | pass: 350 Rows across `lib/features/admin`, "no Row pushes buttons off the screen with a Spacer" |
| Routes parity | `node tool/build/check_routes_parity.mjs` | pass: 145 manifest routes; 53 declared router paths; all resolve |
| SPA fallback | `node tool/build/check_spa_fallback.mjs` | pass: "every real route reaches the app, every bogus slug 404s" |
| Release build | `flutter build web --release --no-web-resources-cdn` | **built** in 94 s (`build/web`, 51 MB with the bundled CanvasKit) |
| Bundle size | `node tool/build/precompress.mjs && node tool/build/check_bundle_size.mjs` | **pass**: "every shipped file is under budget". `main.dart.js.br` **1,007,011 B** against the 1,050,000 B budget (42,989 B, 4.1%, of headroom). CanvasKit files 2,271,173 / 1,551,043 / 1,216,263 B, each under its own budget. |

**Correction (found during consolidation, re-run by me):** the GitHub pipeline also runs eleven more source checks after the build. Ten pass on today's code: glossary, indexes, sharing, intake, vouchers, dead fields, dialog actions, campaign fields, owner docs, and the bundle-size check above. **One fails: `check_density.mjs` ("The console stays dense")**, on `lib/features/admin/quotation/quotation_new_flow.dart:139`: "panel padded at AppSpace.lg or wider", with no `// density: generous` marker.

**What GitHub's records show (read with `gh api`, 3 December).** The deploy workflow ("Deploy to Firebase", `.github/workflows/deploy.yml`) last succeeded on `main` on **2 October 2026, 01:08 UTC** (commit 266e489). Every run on `main` since then has failed or been cancelled; of the latest 100, 41 failed and 30 were cancelled (the other 29 runs in that list are a separate uptime job). The most recent three stop at the density check; the two before stopped at the toolbar check. This is the same problem as finding A05-10 of the main audit: "The console's own checks have failed on every push since 2 October."

**Why this is not a one-line fix to push.** A one-line repair is ready on the working branch (`f99db3c`). It adds the check's own marker, a comment, so the compiled code and the layout do not change. With it, all 17 source checks pass locally, the analyzer is clean and `test/quotation_phase2_test.dart` passes (16 of 16). But once that check passes, the pipeline goes on: it runs the database-rule test rigs under the emulator, then **deploys Firebase Hosting** (project `mavensfly`), then **publishes the Firestore rules to production**. Those rules have not been published since 2 October, so a green run would put two months of rule changes live at once. That is exactly the step the owner asked to approve first ("database rules are not changed without approval"; the main audit's A05-10 and A17-03 ask for a comparison with the live rules and a test away from the live database). So the repair stays off `main` until the owner decides, with that consequence in front of him.

Not run, on purpose: the API smoke test (`tool/build/smoke_server.sh`, server code, outside this redesign's scope), and the Dockerfile's later steps `tool/seo/prerender.mjs`, `check_links`, `check_meta`, `check_schema` (public-site SEO, outside scope) and `tool/seo/indexnow.mjs` (it contacts an outside service).

## Where the console's code sits in the build, and what the size limit covers

- The budget (`tool/build/check_bundle_size.mjs`) covers `main.dart.js.br`, the code every visitor downloads first: **1,007,011 B** of 1,050,000 B. The script's own comment asks that a budget be lowered after each trim and never raised to turn a red build green.
- The console itself is loaded later, as a deferred part, when `/admin` opens: `main.dart.js_1.part.js` (1,875,002 B raw, **394,518 B** brotli) holds the console screens (it is the only file containing "Procurement Desk", "Chart of Accounts" and "Booking CRM"). All 30 deferred parts together are 699,481 B brotli. **No budget covers the deferred parts today.**
- What this means for the redesign: work inside `lib/features/admin/` lands mostly in the console's deferred part, where no check would notice growth; work on shared tokens and widgets used by the first screen lands in the budgeted file, where only 42,989 B are left. The plan should (a) keep the budgeted file at or under today's size, and (b) propose a budget for the console part at today's 394,518 B so that the redesign can only make it smaller. That second point changes a build check, so it is the owner's decision.

## Files the toolchain touched

`flutter pub get` rewrote `pubspec.lock` and the generated Windows plugin files (`windows/flutter/generated_plugin_registrant.cc`, `windows/flutter/generated_plugins.cmake`). All three were put back to the committed versions after the runs; `build/` and `.dart_tool/` are ignored by git.

## Screenshots

There is no screenshot of any console screen at 390 px wide, and no full-shell screenshot (see GR §4.2). The 17 images in `docs/admin-redesign/screenshots/before/` are test goldens, three of them of a mock screen. The redesign plan's first batch builds the screenshot harness GR §4.6 proposes, so that every batch has before and after images at 1440 and 390 px.
