# Batch 0.1 implementation plan: camera, before pictures, housekeeping

Written 4 December 2026 from the three read-only studies in this folder (`offline-camera.md`, `browser-route.md`, `housekeeping-pins.md`, `rule-pins.json`), re-checked against branch `claude/homepage-travel-redesign-lceb3b` at HEAD `4ddf951`. Nothing was edited, built or run to write it. Every step marked **HEAVY** waits until the page-speed job has finished (section 9).

Abbreviations:
- PLAN = `docs/admin-redesign/PLAN.md`
- D3 = `docs/admin-redesign/plan/D3-screens-and-batches.md`
- GR = `docs/admin-redesign/audit/GR-guardrails-tests-screenshots.md`
- BL = `docs/admin-redesign/audit/BL-baseline.md`
- `admin/` = `lib/features/admin/`

---

## 0. The plan on one screen

1. **Work in a separate git worktree** on a new local branch, `console/batch-0.1`. The round-2 release work on the main checkout is left alone. Nothing is pushed or merged, and `workflow_dispatch` is never used.
2. **Commit 1, rule pins (light).** Commit the required-strings table for the 12 rig-read files the plan touches. That is 179 pins; `admin_hotel_desk.dart` is read by **12** rigs, not 13.
3. **Commit 2, offline camera (Route A).** Add `tool/shots/admin_console_shot_test.dart` and its helpers under `tool/shots/admin/`. It photographs 36 of the 37 sections at 1440x900 and 390x844, light and dark, in the states empty, loading and error. Quotations uses a composed frame for its non-error states.
4. **Commit 3, SAMPLE fixtures (0.1b).** Add `tool/shots/admin/fixtures.dart` for the populated pictures. Everything stays in `tool/shots/`.
5. **Commit 4, browser camera (Route C).** Add `tool/shots/admin_console_browser.mjs` and its helpers. It covers the seven surfaces Route A cannot draw, including Settings. It runs against the local Firestore and Auth emulators, with four independent network blocks. It is a new driver: `tool/demo/admin-shot.mjs` is not reused because it seeds the owner's real email and predates the verified-email rule.
6. **Commit 5, before pictures, index and rig baseline (HEAVY runs).**
   - All pictures are taken on commit 4, whose `lib/` is identical to the base.
   - One index lists every picture with its section, width, theme, state and route (A, A-composed or C).
   - A checker enforces the 222 rule: each of the 37 sections has 3 states at both widths.
   - All 76 rigs are run once under the Firestore emulator, exactly as `deploy.yml:313-321` runs them, to record their starting state.
7. **Commit 6, deletions.**
   - Delete `admin/design/admin_tokens.dart` whole. Nothing imports it, and it holds the five classes plus an unused duplicate `AdminBreakpoints`.
   - Delete `ResponsivePage` and `MoneyText` and their two now-unused imports from `admin/widgets/admin_responsive.dart`.
   - **Keep AppMeter**, as PLAN says. It is not possible to delete it in 0.1 without changing a golden test, and no batch is named yet to re-point that test. Section 2.1 recommends naming batch 0.3.
8. **Commit 7, check results and notes (HEAVY runs).**
   - Run the standard nine checks on the batch head, including the release build, the size check and the 76 rigs again.
   - Re-photograph a verification subset after the deletions; its hashes must equal the before set. This is the evidence that nothing staff see changed.
9. **Density.** The marker from f99db3c is already on the base (`admin/quotation/quotation_new_flow.dart:139`, verified). No change is needed unless the base is `main`; then cherry-pick f99db3c (open question Q1).
10. **Owner view.** The owner sees six to eight before pictures on a phone page, with counts and one line per picture in business words.
11. **Fallback.** If the emulator cannot be downloaded, Route A still delivers 36 sections × 2 widths × 2 themes × 3 states (432 pictures). Settings and the six other surfaces are recorded as "not photographed: needs the emulator", with no fake pictures. Check 4 (rigs) and the Settings part of the 222 rule stay open, so the batch is **not** called done.

---

## 1. Claims this plan depends on, re-checked (4 Dec, HEAD 4ddf951)

| Claim | Evidence (re-read today) | Verdict |
|---|---|---|
| Batch 0.1 scope and checks; AppMeter kept until the batch that re-points `test/golden_console_test.dart:124` | PLAN.md:1263-1269 (checks at :1267); PLAN.md:1-3 says PLAN is the one approved plan | as stated |
| D3 deletes AppMeter in 0.1 | D3:1028 | conflict confirmed; PLAN wins (section 2.1) |
| D3 check 4 says "16 rigs"; PLAN check 4 says all 76 | D3:933 vs PLAN.md:1204; `ls tool/rules/*.test.mjs` gives 76 | follow PLAN (76) |
| Standard nine checks | PLAN.md:1200-1209 | used in section 8 |
| D3-Q1 (a), D3-Q2 (a), D3-Q3 (a), D2-Q3 (a) answered on 3 Dec | console-decisions.json:7-40 | as stated |
| D3-Q3 names the seven surfaces: Settings, booking detail, lead documents, campaign routing, procurement sub-dialogs, lockout, sign-in | PLAN.md:2092 | Route C list |
| f99db3c is on the base and the marker is on line 139 | `git merge-base --is-ancestor f99db3c HEAD` is true; `quotation_new_flow.dart:139` ends `// density: generous`; f99db3c is the last commit to touch the file | density needs no edit on this base |
| `admin_tokens.dart` is imported by nothing | `grep -rn admin_tokens lib test tool` finds only the comment at `test/flutter_test_config.dart:19` | whole-file delete is safe |
| `admin_tokens.dart` layout | imports :16-17; `AdminColors` starts :19-20; `AdminBreakpoints` :188-194; 194 lines | as stated |
| `admin_responsive.dart` deletion range and imports | doc of `ResponsivePage` starts :148, class :154; `MoneyText` :190 to end of file :216; `console_palette.dart` import :19, used only at :212 (`cc.textPrimary`); `typography.dart` import :21, used only at :210 (`AppType.body()`) and the doc at :186 | delete :148-216 plus :19 and :21 |
| No other users of the seven classes | `grep -rn` for the names in lib, test and tool finds only their definitions, plus `AppMeter` at `test/golden_console_test.dart:124` | as stated |
| AppMeter's one user is a golden-tagged test the analyzer still compiles | `golden_console_test.dart:17` `@Tags(['golden'])`, `:124` `cell: (_, b) => AppMeter(b.done)`; analysis_options.yaml excludes only build, android, ios, web and windows | deleting AppMeter alone would be an analyzer error |
| `flutter analyze` also analyses `tool/` | analysis_options.yaml `exclude:` (build/**, android/**, ios/**, web/**, windows/**) | the camera must be analyzer-clean |
| Settings throws offline | `admin_settings.dart:388` mounts `_MarketingTrackingCard`; `:741-747` calls `FirebaseFirestore.instance` in `initState` | Route C |
| Finance Dashboard's empty state attempts a write | `admin_finance.dart:53-58` (`Future.microtask(seedDefaultAccounts)` when accounts are empty) | override `finAccountsProvider` |
| Email & AI calls the live API when it opens | `admin_email_ai.dart:51-55` (`_refreshHealth` in `initState`); `lib/data/api_base.dart:12-15` defaults to `https://api.mavensflytravel.com` | Route A: flutter_test's mock HttpClient; Route C: `API_BASE` stub plus blocks |
| The live rail puts Quotations second, with no adapter seam in the shell | `admin_dashboard.dart:477-483` builds `AdminQuotationModule(viewer: me)`; the module's `adapter` parameter is at `widgets/admin_quotation_button.dart:31-35` | composed frame for Quotations |
| `AdminSidebar.items` and `onSelect` are public | `widgets/admin_sidebar.dart:47`, `:52` | the camera checks its table against the live list |
| Dark mode resets at mount | `admin_dashboard.dart:314` calls `loadConsoleBrightness()` in `initState` | switch to dark after mounting |
| Follow-up reminders write on a leads change | `admin_dashboard.dart:352-358` | constant overrides only; sample leads get no `followUpAt` |
| The top bar shows today's date; the Dashboard greets by the hour | `widgets/admin_topbar.dart:82`; `admin_dashboard_home.dart:122-128` | record the run time; compare on the same day |
| Auth emulator is wired only at sign-in; "Forgot password?" calls live Auth | `admin_screen.dart:216-227` (`useAuthEmulator` inside `_signIn`), `:249` (`sendPasswordResetEmail`) | Route C driver rules |
| Emulator ports, UI off, singleProjectMode, no `.firebaserc` | firebase.json `emulators` (127.0.0.1:8080, :9099, ui disabled, singleProjectMode true); `ls .firebaserc` finds no file | as stated |
| The CI rigs step | `.github/workflows/deploy.yml:313-321`; firebase-tools installed unpinned (:276-277); JDK 21 (:286-290) | mirrored in step S8 |
| `admin_hotel_desk.dart` is read by 12 rigs, not 13 | 13 rigs name it, but `tool/rules/e2e.test.mjs:230-233` names it only in a comment and has no `readFileSync` | correct the figure in the pin record |
| A pin with no slack | `grep -c "_gwBusy || !_canUseGateway ? null :" admin/admin_hotel_desk.dart` gives 10 (apigates needs at least 10) | listed among the fragile pins |
| Existing tool files | `tool/shots/` holds only `campaign_shot_test.dart`; `tool/demo/` holds `admin-shot.mjs`, `procurement-demo.mjs`, `sheet-server.mjs` | new files do not collide |
| `admin-shot.mjs` must not be reused as is | `tool/demo/admin-shot.mjs:12-19` (firebase-admin from `functions/`; `STAFF_EMAIL` is a real personal address) | new driver |
| Ignored outputs | `.gitignore:33` `/build/`; `:53`/`:60` node_modules; `:50` `tool/demo/proof/` | trial output goes to `build/shots/` |
| `.dart_tool/package_config.json` is the newer resolution (analyzer 14.7.0, test_api 0.7.14, listen 1.0.1); `pubspec.lock` is the committed one | read today; both dated 3 Dec 15:16 | `--no-pub` everywhere (section 3) |
| The before folder holds 17 legacy PNGs (3.9 MB) | `ls docs/admin-redesign/screenshots/before` | left untouched; indexed as "legacy" |

Corrections that come out of this re-check:
- GR §4.6's frame (`AppTheme.light` alone, `Stream.error`, `consoleBrightness` set before the pump) is wrong in three places. Use the frame in section 5.2.
- GR §4.5 row 6 says the routing panel throws offline. browser-route.md §7 finds `campaignRequestsStream` called nowhere. It stays in Route C anyway, because D3-Q3 lists it.
- PLAN.md:2195 says the workflow runs only on pushes. `deploy.yml:37-41` also triggers on pull_request and workflow_dispatch.

---

## 2. Decisions this plan takes

### 2.1 AppMeter: follow PLAN, keep it in 0.1

- PLAN.md:1267 keeps AppMeter until "the batch that re-points `test/golden_console_test.dart:124` … and is deleted in that same commit". That is possible: AppMeter is used, by a test the analyzer compiles, so keeping it costs nothing and breaks nothing.
- D3:1028 (and D2:754, :782) delete it in 0.1. That cannot be done without also editing a golden test, which 0.1 does not own.
- **Recommendation: keep AppMeter in batch 0.1. Name batch 0.3 as the re-pointing batch.** In its own commit, 0.3 drops `cell:` at `golden_console_test.dart:124`, so the column shows its `text:` from :123, deletes `admin/widgets/admin_ui.dart:179-249`, and regenerates the three `console-booking-*` goldens it already re-renders when it restyles AppTable, StatusPill and SectionToolbar.
- The gap: today no batch in PLAN §6.3 names that re-pointing (housekeeping-pins.md §2). Record it in the batch notes and ask for it to be written into `plan/PLAN-corrections.md` (open question Q2). Batch 0.1 does not edit the plan documents.

### 2.2 `admin_tokens.dart`: delete the whole file

- Deleting only the five classes leaves imports :16-17 unused: two `unused_import` warnings, and `flutter analyze` exits 1.
- Whole-file deletion also removes `AdminBreakpoints` (:188-194). It is unused, and it duplicates the name of the class that is used at `admin_responsive.dart:24`.
- Fallback if the owner or orchestrator wants the literal scope only: keep the file and delete :16-186, which is the two imports and the five classes. It must still be analyzer-clean.
- Leave the comment at `test/flutter_test_config.dart:19` as it is: it is a comment, and that file is load-bearing for every test.

### 2.3 `admin_responsive.dart`

- Delete lines 148-216 (`ResponsivePage` and `MoneyText`, with their docs) and the imports at :19 and :21.
- Make a comment-only update to the header at :5-7 and :10-14: drop "tabular money text, and adaptive page padding", and change the import note to "tokens.dart". No code beyond that.
- `isCompact` (:37) and `AdminBreakpoints.compact` (:29) become unused public members. That raises no analyzer issue; leave them for batch 56 (Trim).

### 2.4 Pictures

- **Pixel density, both routes.** 1440x900 at 1x gives a 1440x900 px picture; 390x844 at 2x gives 780x1688 px. Existing 1x console PNGs are 21-93 KB; 3x ones are 383-466 KB.
- **States** (GR:144; console-decisions.json D3-Q2):
  - Required: `empty`, `loading`, `error-connection`. These are the three states that count towards the 222.
  - `populated` (SAMPLE) is added in 0.1b.
  - `error-no-access` is optional, off by default.
- **Themes.** Light and dark for every picture (PLAN check 8). Reduced motion: one 390 px, light, loading picture per section (PLAN.md:185, :1208). Only the skeleton reacts to reduced motion today.
- **Populated before pictures.** Taken (D3-Q2 (a); PLAN.md:2091 option (b) implies that (a) covers both sides). They are not needed for the 222, so if the owner says no, they are deleted without touching done-ness (Q3).
- **SAMPLE marking.**
  - Data text itself says SAMPLE ("SAMPLE Customer A", round amounts, reserved number ranges such as `MF-REQ-20991231-0001`, `@example.invalid` emails, phone `00000000000`).
  - Populated pictures also get a 28 px band **below** the captured frame reading "SAMPLE DATA · test harness". So a populated 1440 picture is 1440x928.
  - Route C composes the same band after capture, in a blank local page's canvas, so nothing is drawn over the app.

### 2.5 Identities

- **Route A:** `StaffMember(email: 'demo@example.invalid', name: 'Demo User', department: Department.superAdmin)`, provided with `overrideWithValue(AsyncValue.data(...))`. It passes all 37 gates (`admin/admin_dashboard.dart:76-251`; `lib/data/models/permissions.dart:458-460`).
- **Route C:**
  - `sample.owner@example.invalid`: verified email, staff doc with department `super` and role `systemAdmin`.
  - `sample.newstaff@example.invalid`: unverified.
  - `sample.noaccess@example.invalid`: verified, no staff doc.
  - Passwords are generated per run and never written down.

---

## 3. Execution safety rules (apply to every step)

1. **Nothing live.**
   - Never run `firebase login`, `firebase deploy`, `--token`, or `gh workflow run`. No `workflow_dispatch`: a dispatch deploys Hosting and publishes the rules from any branch (`deploy.yml:54`, `:326-411`).
   - Never push. Commits stay on the local branch `console/batch-0.1` in the worktree.
   - Before any emulator process, unset `GOOGLE_APPLICATION_CREDENTIALS`, `FIREBASE_TOKEN` and `CLOUDSDK_AUTH_ACCESS_TOKEN`. There is no `.firebaserc`.
2. **Route A never pumps `AdminScreen`.** Its `_Connecting` would initialise Firebase with the live options (`admin/admin_screen.dart:71-77`; `lib/data/firebase/firebase_bootstrap.dart:25-32`). The camera asserts `FirebaseBootstrap.initialized == false` in `setUpAll` and again in `tearDownAll`.
3. **Route C only talks to `127.0.0.1:{5055,8080,9099}`.** The four guards are in step S9. The run is discarded if any live host was even attempted.
4. **No lock-file churn.**
   - Every `flutter` command takes `--no-pub`.
   - After each HEAVY step, `git status --porcelain` may show only the files the step is meant to write.
   - If `pubspec.lock`, `windows/flutter/generated_plugin_registrant.cc` or `windows/flutter/generated_plugins.cmake` changed, restore them with `git checkout -- <file>` (BL-baseline.md:10, :44).
5. **Fixtures and sample data live in `tool/shots/` only.** No file under `lib/` changes except the commit-6 deletions. There is no new dependency and no pubspec edit. Do not add `tool/flutter_test_config.dart`, which would also wrap `campaign_shot_test.dart`, and do not edit `test/flutter_test_config.dart`.
6. **Never pass `--update-goldens`; never write to `test/goldens/`.**
7. **HEAVY steps only when the machine is free** (section 9).

---

## 4. Working copy and variables

```sh
REPO=/home/user/Mavensflymainwebsitenew
WT=/home/user/mf-console-b01                    # git worktree, outside the main checkout
FL=/root/flutter-sdk/flutter/bin/flutter         # flutter is not on PATH
SCR=/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/console/b01
FB=$SCR/tools/firebase/node_modules/.bin/firebase   # installed in step S7
BASE=<commit chosen for the integration branch; default: the HEAD of claude/homepage-travel-redesign-lceb3b when work starts>
```

---

## 5. Steps in order

Legend: **light** means seconds of CPU, file edits, git and node source checks. **HEAVY** means it waits for a free machine (section 9).

### S0. Preflight and worktree (light)

```sh
cd $REPO && git status --porcelain && git log --oneline -1
git merge-base --is-ancestor f99db3c $BASE && echo "density marker on base"   # else: Q1, cherry-pick f99db3c
git worktree add -b console/batch-0.1 $WT $BASE
mkdir -p $WT/.dart_tool && cp $REPO/.dart_tool/package_config.json $REPO/.dart_tool/package_graph.json $REPO/.dart_tool/version $WT/.dart_tool/
cd $WT && node tool/build/check_density.mjs        # expect: "7 wide-padded surface(s), all 7 acknowledged"
```

- `package_config.json` uses `rootUri: "../"` for the app, so the copy resolves in the worktree.
- Fallback: `$FL pub get --offline` in `$WT`, then restore the three files (rule 4).
- Done when the worktree exists, `git status` is clean, and density exits 0.

### S1. Rule pins record (light), commit 1

- Copy `$SCR/work/build-rule-pins.mjs` to `tool/enterprise_audit/admin/rule_pins.mjs`. The folder already holds the audit's generators. Point its inputs at `docs/admin-redesign/plan/D3-screens.json` and `docs/admin-redesign/audit/G*.json`.
- Run it:
  ```sh
  cd $WT && node tool/enterprise_audit/admin/rule_pins.mjs --out docs/admin-redesign/plan/RP-rule-pins.json --md docs/admin-redesign/plan/RP-rule-pins.md
  ```
- It must report 76 rigs, 16 console-reading rigs, 12 in-plan files, 179 in-plan pins (236 in total) and "all hold". Finish the one unevaluated pin, the `FIELD_SYNONYMS` list in `lib/data/sheets/sheets_sync.dart`, so the record says "all hold" with no exception.
- The markdown has one table per file: rig, verbatim pattern, kind (required, forbidden, count, slice, order, window with used/allowed), the rig line, and today's match line. It also has a "fragile pins" section (from `$SCR/work/fragile.md`) and the correction "the desk file is read by 12 rigs; e2e.test.mjs:232 is a comment".
- Commit: `Console batch 0.1: required strings the rigs read from every file the plan touches (RP)`.

### S2. Offline camera code (light: writing), commit 2

Files and what each holds:

| File | Holds |
|---|---|
| `tool/shots/admin_console_shot_test.dart` | Entry point. It reads `SHOT_SET` (default `scratch`, which writes to git-ignored `build/shots/admin/`), `SHOT_COMMIT`, `SHOT_ONLY` (section numbers), `SHOT_STATES` and `SHOT_FIXTURES`. In `setUpAll` it sets `GoogleFonts.config.allowRuntimeFetching = false` and registers the 10 TTFs under `<Family>_<weight>` and the bare family, plus Roboto = Nunito-Regular (`tool/shots/campaign_shot_test.dart:47-77`, `pubspec.yaml:101-104`). It loads MaterialIcons and **throws** if it is missing. It primes google_fonts (copy of `test/flutter_test_config.dart:77-105`) and asserts that Firebase is not initialised. It then generates one `testWidgets` per picture from `sections.dart`. |
| `tool/shots/admin/sections.dart` | The 37-row table: nn, exact rail label, slug, route (A, A-composed or C), the providers that drive each state, flags (`flattens`, `builtInList` for Visas, `needsFinAccounts` for Finance Dashboard), and notes. At run time it checks the table against `tester.widget<AdminSidebar>(...).items` and fails loudly on any mismatch. |
| `tool/shots/admin/frame.dart` | The production-faithful root (section 5.2), and the composed Quotations frame: the real `AdminSidebar` and `AdminTopBar`, `Divider`, then `AdminQuotationModule(viewer:, adapter: ShotQuotationAdapter)` under the same `ValueListenableBuilder`/`consoleTheme` wrapper as `admin_dashboard.dart:359-365`. |
| `tool/shots/admin/camera.dart` | Viewport through `tester.view` (1440x900 @1, 780x1688 @2, `addTearDown(tester.view.reset)`). Dark by tapping the tooltip 'Switch to dark' after mounting. Reduced motion through `FakeAccessibilityFeatures(disableAnimations: true, reduceMotion: true)`. Navigation: rail `scrollUntilVisible` plus a tap scoped to `AdminSidebar`; on the phone, `Icons.menu` then the drawer. A fixed pump schedule (`pump()`, then 1,100 ms in 50 ms steps; never `pumpAndSettle`). A `FlutterError.onError` collector: overflows are recorded, any other error fails the shot. `captureImage(MaterialApp element)` then PNG inside `runAsync`. The SAMPLE band. sha256, and the per-picture manifest row. |
| `tool/shots/admin/demo_staff.dart` | `kDemoStaff` (section 2.5). |
| `tool/shots/admin/shot_quotation_adapter.dart` | `ShotQuotationAdapter implements QuotationAdapter`, on the `_GoldenFake` pattern (`test/phase1_goldens_test.dart:35-94`). Loading uses a `Completer` gate. Error throws `FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')`. Empty returns `[]`. |

State overrides (offline-camera.md §4):
- loading: `p.overrideWithValue(const AsyncValue.loading())`.
- error-connection: `p.overrideWithValue(AsyncValue.error(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable', message: ...), StackTrace.empty))`.
- error-no-access: the same with `code: 'permission-denied'`.
- `ProviderScope(retry: (_, _) => null)` on every frame, because Riverpod 3.3.2 retries errors.
- Finance Dashboard: always override `finAccountsProvider` with `kDefaultAccounts` (`lib/data/finance_providers.dart:387`), so its empty state is "fresh books" and no seed write is attempted.

Commit: `Console batch 0.1: offline camera for every console section (tool/shots, outside the app)`.

### S3. Analyzer and trial (HEAVY, about 3 min)

```sh
cd $WT && $FL analyze --no-pub                                   # must say "No issues found"
$FL test tool/shots/admin_console_shot_test.dart --no-pub -r expanded \
   --dart-define=SHOT_SET=scratch --dart-define=SHOT_ONLY=01,02,14,35 --dart-define=SHOT_COMMIT=$(git rev-parse --short HEAD)
git status --porcelain                                           # only build/ output (ignored) expected
```

- The trial covers Dashboard (proven), Quotations (composed), Finance Dashboard (seed override) and Email & AI (health GET). It measures the real seconds per picture and the PNG sizes.
- Look at the 4 × 2 × 2 × 3 = 48 pictures by eye in `build/shots/admin/`: real fonts, icons present, dark really dark.
- Done when there are no throws and the estimate holds: 1-2 s per picture. If it is slower than 3 s, report before the full run.

### S4. Route A before set (HEAVY, about 10-16 min)

```sh
cd $WT && $FL test tool/shots/admin_console_shot_test.dart --no-pub -r expanded \
   --dart-define=SHOT_SET=before --dart-define=SHOT_COMMIT=$(git rev-parse --short HEAD) \
   > $SCR/runs/route-a-before.log 2>&1
```

- Expect 476 pictures: 36 sections × 2 widths × 2 themes × 3 states = 432, plus 36 reduced-motion, plus about 8 shell extras (phone drawer open, collapsed rail, notification centre, at both themes).
- Output: the `docs/admin-redesign/screenshots/before/<W>x<H>-<theme>[-reduced-motion]/` folders plus `before/manifest-route-a.json`.
- Run on the same calendar day as the S11 verification run (clock text, section 1).
- Done when there are 0 throws and every row of `sections.dart` with route A has its 12 pictures plus one reduced-motion picture. Overflows are recorded, not failed.

### S5. SAMPLE fixtures and populated pictures (light writing, then HEAVY about 4-6 min), commit 3

- `tool/shots/admin/fixtures.dart`: about 27 typed models and about 10 settings maps (list in offline-camera.md §5.1). Examples: about 40 `QuotationRow` and `AdminBooking` rows for S1's scroll defect, and leads with `followUpAt: null`.
- Never override `finAccountsProvider` with an empty list.
- Run:
  ```sh
  $FL test tool/shots/admin_console_shot_test.dart --no-pub --dart-define=SHOT_SET=before --dart-define=SHOT_STATES=populated --dart-define=SHOT_FIXTURES=on --dart-define=SHOT_COMMIT=$(git rev-parse --short HEAD)
  ```
- That gives 144 more pictures: 36 × 2 × 2.
- Commit the fixtures as `Console batch 0.1b: SAMPLE data for populated pictures, kept in tool/shots`.

### S6. Browser camera code (light: writing), commit 4

| File | Holds |
|---|---|
| `tool/shots/admin_console_browser.mjs` | The driver, run inside `firebase emulators:exec`. Preflight greps on `build/web-shots`. Clears the emulator (`DELETE http://127.0.0.1:8080/emulator/v1/projects/mavensfly/databases/(default)/documents`, as `tool/rules/fresh.mjs:47-58` does). Seeds, starts the static server and API stub on 127.0.0.1:5055, drives Chromium through every frame in section 6.3, composes the SAMPLE band, writes the PNGs and `before/manifest-route-c.json`, and exits non-zero on any guard failure. |
| `tool/shots/browser/seed.mjs` | SAMPLE Auth users through the Auth emulator REST (shape to verify on the first run; fallback firebase-admin from `server/node_modules`) and Firestore docs through REST with `Bearer owner`. Contents per browser-route.md §2.2-2.7. `settings/marketing` keeps `metaPixelId` and `gtmId` empty, and leads have no `followUpAt`. |
| `tool/shots/browser/stub.mjs` | Static server for `build/web-shots` plus the API stub: `/healthz`, `/healthz/reads`, `/admin/gateway`, with ok and down modes. No side effects. |
| `tool/shots/browser/guard.mjs` | Chromium args, the context route allow-list, the blocked-request log, the live-host verdict and the emulator-banner assertion. |
| `tool/shots/browser/rules-variant.mjs` | At run time, builds the test-only rules: real `firestore.rules` plus a self-`get` on `/staff/{email}`, for "Awaiting access" (G01-S11). It writes them **only to the emulator** (`PUT /emulator/v1/projects/mavensfly:securityRules`, shape to verify), then restores the real rules. No rules file is written to the repository. |

- Playwright is imported from `/opt/node22/lib/node_modules/playwright/index.mjs`, which is symlinked to the installed 1.63.0. Browsers come from `PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers`.
- Commit: `Console batch 0.1: browser camera for the seven surfaces the offline camera cannot draw (local emulators only)`.

### S7. Tools: firebase-tools and the emulator jar (network, moderate CPU, about 1-3 min)

```sh
npm view firebase-tools version                                  # record it as the pin
mkdir -p $SCR/tools/firebase && npm install --prefix $SCR/tools/firebase firebase-tools@<pin> --no-audit --no-fund
env -u GOOGLE_APPLICATION_CREDENTIALS -u FIREBASE_TOKEN $FB --version
env -u GOOGLE_APPLICATION_CREDENTIALS -u FIREBASE_TOKEN $FB setup:emulators:firestore   # caches the jar in ~/.cache/firebase/emulators
```

- It is installed into the scratchpad, not globally.
- If the Java version check trips on the "Picked up JAVA_TOOL_OPTIONS" lines, rerun that one process with `env -u JAVA_TOOL_OPTIONS`. Keep `_JAVA_OPTIONS`.
- If the npm registry or the jar cannot be fetched, try `npx --yes firebase-tools@<pin>` once. Then go to section 10.2 (fallback).

### S8. Rigs starting state (HEAVY, estimated 5-15 min plus 1-2 min npm ci)

```sh
cd $WT && (cd tool/rules && npm ci --no-audit --no-fund) && (cd server && npm ci --no-audit --no-fund)
env -u GOOGLE_APPLICATION_CREDENTIALS -u FIREBASE_TOKEN -u CLOUDSDK_AUTH_ACCESS_TOKEN \
  NODE_PATH=$WT/server/node_modules \
  $FB emulators:exec --only firestore --project mavensfly-rules-test \
  "cd tool/rules && node --test --test-concurrency=1 --test-reporter=tap --test-reporter-destination=$SCR/runs/rigs-start.tap --test-reporter=spec --test-reporter-destination=stdout *.test.mjs" \
  > $SCR/runs/rigs-start.log 2>&1; echo "exit $?"
```

- This is `deploy.yml:313-321` exactly, plus two reporters.
- The node_modules folders are git-ignored (`.gitignore:53`, `:60`).
- Node is 22.23.5 here; CI uses 20 (Q6).
- Record per rig: pass, fail or skip, duration and the first failure line. This goes into `docs/admin-redesign/audit/RB-rigs-baseline.md` and `RB-rigs-baseline.json`.
- **"Done" here means recorded, not green.** Its purpose is the starting state (PLAN.md:1204). Any failing rig is listed with its cause, and is not fixed in 0.1.
- If `singleProjectMode` refuses the rigs' own project ids (for example `mavensfly-costing-test`, `costingprivacy.test.mjs:83`), record that as a finding. It is also what CI would hit.

### S9. Route C build and run (HEAVY, build about 2-4 min, run about 30-40 min)

```sh
cd $WT && $FL build web --release --no-pub --no-web-resources-cdn --output "$WT/build/web-shots" \
  --dart-define=FIRESTORE_EMULATOR=127.0.0.1:8080 --dart-define=AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=API_BASE=http://127.0.0.1:5055 --dart-define=FORCE_SEMANTICS=true
# post-build guards (the driver repeats them and refuses to start):
grep -q '127.0.0.1:8080' build/web-shots/main.dart.js && grep -q '127.0.0.1:9099' build/web-shots/main.dart.js
grep -lq '127.0.0.1:5055' build/web-shots/*.js && ! grep -lq 'api.mavensflytravel.com' build/web-shots/*.js
test -f build/web-shots/vendor/firebase/firebase-app.js && test -d build/web-shots/canvaskit
git status --porcelain     # rule 4
env -u GOOGLE_APPLICATION_CREDENTIALS -u FIREBASE_TOKEN -u CLOUDSDK_AUTH_ACCESS_TOKEN \
  $FB emulators:exec --only firestore,auth --project mavensfly \
  "node tool/shots/admin_console_browser.mjs --set before --commit $(git rev-parse --short HEAD)" \
  > $SCR/runs/route-c-before.log 2>&1; echo "exit $?"
```

The four guards (browser-route.md §1.4):

| Guard | What it does |
|---|---|
| Build | The defines above and the vendored SDK. Never `build/web`. |
| Chromium | `--no-proxy-server --host-resolver-rules="MAP * ~NOTFOUND, EXCLUDE 127.0.0.1" --no-sandbox --lang=en-US --enable-unsafe-swiftshader`. This also stops the `index.html` preconnects, which Playwright cannot see. |
| Playwright | `serviceWorkers: 'block'`; `context.route('**/*')` lets only `http://127.0.0.1:{5055,8080,9099}` through and logs and aborts everything else. |
| Driver rules | A fresh context per identity, width and theme. Never reload or `goto` a signed-in page. Never tap "Forgot password?", "Preview / open live page", "Send to vendors now", any Save, or an approve confirm. Desktop user agent only: a plain viewport, never a device descriptor. |

Verdict:
- Exit non-zero and delete the run's PNGs if any blocked URL matches `*.googleapis.com`, `*.firebaseapp.com`, `*.web.app`, `*mavensflytravel.com` or `www.gstatic.com/(firebasejs|flutter-canvaskit)`.
- Also fail if the Auth emulator banner is absent after sign-in. Hide the banner with CSS before the screenshot.
- Also fail if "The console failed to render" appears (`lib/core/routing/app_router.dart:695-760`); that is the throw check.
- GTM and font aborts are expected and only counted.

Theme: an init script sets `localStorage['mf.console.dark'] = '1'` (`lib/core/design/console_palette.dart:215-238`). Reduced motion: `reducedMotion: 'reduce'` on one 390 px light pass.

### S10. Index, checker and review (light), commit 5

```sh
cd $WT && node tool/shots/build_index.mjs --set before     # merges manifest-route-a.json + manifest-route-c.json
```

`tool/shots/build_index.mjs` writes `before/index.json` and `before/INDEX.md` (section 6). It exits non-zero unless all of these hold:
- (a) every one of the 37 sections has the 3 counted states at both widths in light. For Settings, Route C's `empty`, `populated` and `connection-lost` count.
- (b) no row has `threw: true`.
- (c) the Route C live-host attempts are 0.
- (d) every file on disk is in the index and every index row has a file.

Then:
- Review all 390 px pictures by eye. This is check 9 as a baseline: record overflows and sideways scroll as today's state, not as failures.
- Commit the PNGs, the manifests, `index.json`, `INDEX.md`, `RB-rigs-baseline.*` and `build_index.mjs`: `Console batch 0.1: before pictures of every console screen (index), rigs starting state`.

### S11. Deletions (light edit), commit 6, then the standard nine (HEAVY, about 15-25 min)

Edits:
- `git rm lib/features/admin/design/admin_tokens.dart`.
- In `lib/features/admin/widgets/admin_responsive.dart`, delete lines 148-216 and the import lines 19 and 21, and update the header comment (section 2.3).
- AppMeter is untouched.
- Commit: `Console batch 0.1: delete unused console tokens, MoneyText and ResponsivePage (nothing staff see changes)`.

Then run section 8's checks on this commit, in this order: 1, 3, 4 (sources), 5, 2, 6, 7, the verification camera, then 4 (rigs).

The verification camera (check 8's "after" for a batch that changes nothing on screen):
```sh
$FL test tool/shots/admin_console_shot_test.dart --no-pub --dart-define=SHOT_SET=after-0.1 --dart-define=SHOT_COMMIT=$(git rev-parse --short HEAD) --dart-define=SHOT_THEMES=light
node tool/shots/build_index.mjs --set after-0.1 --compare before
```
- This is 36 × 2 × 3 = 216 light pictures (about 5 min).
- Every sha256 must equal its before twin. The allowed exceptions are 01-dashboard (the greeting changes by the hour) and the top bar date if the run crosses midnight; the comparer reports these by name.
- The after-0.1 pictures are **not** committed: they equal before. Commit only the comparison report in the batch notes.

### S12. Notes, changelog and owner page (light), commit 7

- `docs/admin-redesign/batches/0.1/NOTES.md` holds:
  - the check table with commands, exit codes and counts;
  - the bundle sizes (main and the console part);
  - picture counts per route;
  - the before/after hash comparison;
  - the rigs starting state summary;
  - the deviations (12 vs 13 rigs; GR §4.6 corrections; the AppMeter gap; Route C caveats: the S11 rules variant and the 390 resize fallback for the desk dialogs);
  - the one-sentence changelog: "Nothing you can see changes. We set up the camera that photographs every console screen at computer and phone width, took the 'before' pictures, and tidied unused code."
- The owner page: section 11.
- Commit and stop. Do not merge or push; the orchestrator decides.

---

## 6. How the before pictures are named and indexed

### 6.1 Folder and file names (both routes)

```
docs/admin-redesign/screenshots/<set>/<W>x<H>-<theme>[-reduced-motion]/<nn>-<slug>[.<surface>]--<state>.png
```

| Part | Values |
|---|---|
| `<set>` | `before`. Later sets: `after-<batch>`; `scratch` goes to `build/shots/admin/` |
| `<W>x<H>` | `1440x900` or `390x844`: logical viewport. The pixel size is in the index |
| `<theme>` | `light` or `dark` |
| `<nn>-<slug>` | live rail order for a super admin, checked at run time against `AdminSidebar.items`. `00-shell` covers sign-in, lockout, drawer, collapsed rail and notification centre |
| `.<surface>` | absent for a section's first screen. Otherwise one of `detail`, `documents`, `routing`, `diagnostics`, `send`, `approve`, `vendor-sheet`, `sign-in`, `lockout`, `drawer`, `rail-collapsed`, `notifications` |
| `<state>` | `empty`, `loading`, `error-connection`, `error-no-access`, `populated`, and for Route C surfaces `form`, `checking`, `could-not-check`, `awaiting-access`, `stub-ok`, `stub-down`, `connection-lost`, `no-services`, `routed`, `none` |

The 37 slugs: 01-dashboard, 02-quotations, 03-leads-and-crm, 04-crm-insights, 05-booking-crm, 06-marketing-pages, 07-google-sheets, 08-invoices-and-receipts, 09-packages-and-services, 10-group-tickets, 11-services-and-rates, 12-visas, 13-procurement-desk, 14-finance-dashboard, 15-chart-of-accounts, 16-journal-entry, 17-bank-reconciliation, 18-customers, 19-vendors, 20-statements, 21-posting-center, 22-vouchers, 23-bank-and-cash, 24-file-costing, 25-service-costing, 26-reports-and-statements, 27-tax-and-charges, 28-document-branding, 29-finance-users, 30-website-content, 31-user-management, 32-whatsapp-templates, 33-vendor-wa-templates, 34-twilio-whatsapp-setup, 35-email-and-ai-setup, 36-system-logs, 37-settings.

The order comes from `admin_dashboard.dart:115-251` with Quotations inserted second (:477-483). If the live list differs, the run stops and the table is fixed.

Examples:
- `before/1440x900-light/03-leads-and-crm--loading.png`
- `before/390x844-dark/37-settings--connection-lost.png` (Route C)
- `before/390x844-light-reduced-motion/05-booking-crm--loading.png`
- `before/1440x900-light/13-procurement-desk.approve--populated.png` (Route C)
- `before/390x844-light/00-shell.lockout--could-not-check.png` (Route C)

The 17 legacy PNGs at the root of `before/` stay where they are. The index lists them with `set: "legacy"` and the GR §4.2 caution.

### 6.2 `before/index.json`: one row per picture

```json
{
  "set": "before", "commit": "<short sha of commit 4>", "flutter": "3.50.1", "dart": "3.14.0",
  "route_a_run": "2026-12-xxTHH:MM:SSZ", "route_c_run": "...", "firebase_tools": "<pin>", "chromium": "153.0.8010.12",
  "pictures": [
    {
      "file": "1440x900-light/03-leads-and-crm--loading.png",
      "route": "A",                     // A | A-composed | C
      "section": 3, "label": "Leads & CRM", "slug": "leads-and-crm", "surface": null,
      "width": 1440, "viewport": "1440x900", "pixels": "1440x900", "dpr": 1,
      "theme": "light", "reducedMotion": false,
      "state": "loading", "counts_for_222": true,
      "data": "none",                    // none | SAMPLE
      "overrides": ["staffSelfProvider=data(demo)", "leadsProvider=loading"],
      "identical_to": [],                // other files with the same sha256 (exposes states that flatten)
      "overflows": 0, "threw": false,
      "notes": [],                       // composed | flattens | built-in list | rules-variant | resize-fallback | stub-down
      "blocked_hosts": [],               // Route C only
      "sha256": "..."
    }
  ],
  "totals": { "by_route": {}, "by_state": {}, "rule_222": { "sections_ok": 37, "missing": [] } }
}
```

`INDEX.md` is the same data for people. It has one table per section, with rows for state and columns for 1440 light, 1440 dark, 390 light, 390 dark and RM. Each cell links to its picture and shows route and data. A summary on top gives the totals, the 222 check, the overflow count per section at 390, and the sections whose loading or error pictures equal empty.

### 6.3 Expected counts

| Part | Pictures |
|---|---|
| Route A: 36 × 2 widths × 2 themes × {empty, loading, error-connection} | 432 |
| Route A reduced motion (390, light, loading) | 36 |
| Route A shell extras | about 8 |
| Route A populated, SAMPLE (0.1b) | 144 |
| Route C Settings × 2 × 2 × {empty, populated, connection-lost} | 12 |
| Route C surfaces × 2 × 2: sign-in, lockout ×3, booking detail ×2, lead detail/documents ×3, routing ×2, diagnostics ×2, send, approve, vendor sheet | about 64 |
| Route C reduced motion (390 light) | about 19 |
| **Total** | **about 715** (the 222 rule needs 37 × 2 × 3 in light) |

Estimated size: about 45-60 MB of PNGs (1x console PNGs today are 21-93 KB; phone pictures are 780x1688). The repository pack is 32.9 MB today (offline-camera.md §6). See open question Q4.

---

## 7. Files added or changed

| Path | Change | Commit |
|---|---|---|
| `tool/enterprise_audit/admin/rule_pins.mjs` | add (pin extractor, read-only over lib and tool/rules) | 1 |
| `docs/admin-redesign/plan/RP-rule-pins.json`, `RP-rule-pins.md` | add | 1 |
| `tool/shots/admin_console_shot_test.dart` | add | 2 |
| `tool/shots/admin/{sections,frame,camera,demo_staff,shot_quotation_adapter}.dart` | add | 2 |
| `tool/shots/admin/fixtures.dart` | add (SAMPLE only) | 3 |
| `tool/shots/admin_console_browser.mjs`, `tool/shots/browser/{seed,stub,guard,rules-variant}.mjs` | add (SAMPLE seed only) | 4 |
| `tool/shots/build_index.mjs` | add | 5 |
| `docs/admin-redesign/screenshots/before/<W>x<H>-<theme>[-reduced-motion]/*.png`, `manifest-route-a.json`, `manifest-route-c.json`, `index.json`, `INDEX.md` | add | 5 |
| `docs/admin-redesign/audit/RB-rigs-baseline.md`, `.json` | add | 5 |
| `lib/features/admin/design/admin_tokens.dart` | **delete** (whole file; fallback: lines 16-186) | 6 |
| `lib/features/admin/widgets/admin_responsive.dart` | delete :148-216 and imports :19, :21; header comment | 6 |
| `lib/features/admin/quotation/quotation_new_flow.dart:139` | none (marker already on the base); cherry-pick f99db3c only if the base is `main` | — |
| `docs/admin-redesign/batches/0.1/NOTES.md` | add | 7 |
| `lib/features/admin/widgets/admin_ui.dart` (AppMeter), `test/**`, `pubspec.*`, `analysis_options.yaml`, `firestore.rules`, `tool/demo/*`, plan documents | **unchanged** | — |

---

## 8. The batch's checks: how each is run and what counts as done

All commands run in `$WT` on commit 6 unless stated.

| # | Check | Command | Done when |
|---|---|---|---|
| 1 | Analyzer | `$FL analyze --no-pub` | "No issues found" (this covers `tool/shots/`) |
| 2 | Tests | `$FL test --no-pub --exclude-tags golden` | 0 failures. The count is recorded; BL had 1,318 at its commit, and the round-2 commits may have added tests. `tool/shots/` is outside `test/`, so it is not picked up |
| 3 | Five guards | `for c in glyphs toolbars contrast motion package_consistency; do node tool/build/check_$c.mjs || echo FAIL $c; done` | all exit 0 |
| 4a | Ten pipeline checks | `for c in density dialog_actions glossary vouchers deadfields owner_docs campaign_fields sharing intake indexes; do node tool/build/check_$c.mjs || echo FAIL $c; done` | all exit 0; density prints "all 7 acknowledged" |
| 4b | 76 rigs | the S8 command again, written to `rigs-end.tap` | same results as `rigs-start` (0.1 touches no file a rig reads). Any difference is explained, or the batch is not done |
| 5 | Routes | `node tool/build/check_routes_parity.mjs && node tool/build/check_spa_fallback.mjs` | both exit 0 |
| 6 | Release build | `$FL build web --release --no-pub --no-web-resources-cdn` (in the worktree's own `build/web`) | builds, then `git status` is clean (rule 4) |
| 7 | Size | `node tool/build/precompress.mjs && node tool/build/check_bundle_size.mjs`, then `for f in build/web/main.dart.js_*.part.js; do grep -q 'Procurement Desk' "$f" && stat -c '%n %s' "$f.br"; done` | the script passes; `main.dart.js.br` ≤ 1,007,011 B, and the console part ≤ 394,518 B (D2-Q3 (a); the 20 KB allowance is for 0.3 and 0.4 only). If main exceeds 1,007,011 because the base moved, build the base once to attribute it |
| 8 | Pictures | S4, S5, S9, S10 and the S11 verification | `build_index.mjs` exits 0 for `before`; the after-0.1 hashes equal before, apart from the named clock exceptions |
| 9 | Look by eye at 390 | review in S10 | every 390 picture viewed, and overflows and sideways scroll recorded as baseline |
| B1 | Before set | S10 checker | (a)-(d) in S10 |
| B2 | Density | check 4a | exit 0 |
| B3 | Required strings | S1 | RP file committed: 12 files, 179 pins, all hold |
| B4 | Deletions | checks 1 and 2 on commit 6 | no analyzer issue; AppMeter kept (section 2.1) |
| B5 | Rigs starting state | S8 | RB file committed with 76 rows |

Batch done = every row green, plus the owner page ready (section 11).

---

## 9. Heavy steps and when they may run

The gate before every HEAVY step:

```sh
uptime                                                     # 1-minute load < 1.0
pgrep -fa 'lighthouse|chrome|chromium|flutter_tester|dart |java|firebase' || echo quiet
ss -ltn '( sport = :8080 or sport = :9099 or sport = :5055 )'   # must be empty
```

Run a HEAVY step only with the orchestrator's word that the page-speed job has finished. Run one HEAVY step at a time.

| Step | Kind | Estimated time |
|---|---|---|
| S3 analyzer and trial | compile, render | about 3 min |
| S4 Route A before | render (one core busy) | 10-16 min |
| S5 populated | render | 4-6 min |
| S7 tools | network, npm | 1-3 min |
| S8 rigs | npm ci, JVM emulator, 76 rigs | 7-17 min |
| S9 build web-shots | dart2js | 2-4 min |
| S9 Route C run | Chromium SwiftShader, JVM | 30-40 min |
| S11 checks 1, 2, 6, 7, verification, 4b | analyzer, test suite (4.2 min in BL), build, render, rigs | 25-45 min |
| **Total** | | **about 1.5-2.5 h of machine time**; plan 3-4 h with first-run fixes |

Light, any time: S0, S1, all writing in S2, S5, S6, S10 and S12, and the node checks 3, 4a and 5 (each well under 1 s).

---

## 10. Risks, and the fallback if the emulator cannot be downloaded

### 10.1 Risks

| Risk | Containment |
|---|---|
| A deduced Route A section throws offline. Only Dashboard and the Quotations pieces are proven | Fix it in the harness with more overrides. Never in `lib/`. If it cannot be fixed, move the section to Route C and record why. The trial (S3) catches the worst early |
| Overflows at 390 fail shots | Collector: record them, do not fail. Say in the pack that the stripes are debug-only |
| Error pictures show the skeleton | `overrideWithValue` plus `ProviderScope(retry: (_, _) => null)` |
| Finance Dashboard seed write | Always override `finAccountsProvider` with `kDefaultAccounts` |
| Follow-up reminder write | Constant overrides; no `followUpAt` in samples, Route A or Route C |
| The composed Quotations frame drifts from the shell | Mark it `A-composed`; compare its chrome pixels with the in-shell error picture |
| Clock text breaks the hash comparison | Same-day runs; named exceptions |
| `flutter_tester` text differs from CanvasKit | Before and after both use Route A; Route C is the browser check |
| pub rewrites the lock | `--no-pub`; `git status` guard; restore |
| Route C reaches a live host | Four guards, the verdict, no credentials, no `.firebaserc`, a fresh context, no reload, no "Forgot password?", desktop user agent |
| The Auth REST or rules PUT shape differs from memory | Verify on the first run; fallback firebase-admin from `server/node_modules` (after S8's npm ci) |
| `singleProjectMode` versus the rigs' own project ids | Record it; it is CI's behaviour too |
| `server.test.mjs:324` probes `/healthz/net` (unknown) | Run S8 with `HTTPS_PROXY=HTTP_PROXY=http://127.0.0.1:9` for the rig process, after npm ci and the jar are cached. If a rig then fails only for network, record it as such (Q7) |
| Node 22 locally versus Node 20 in CI | Record it; a difference only matters if a rig fails |
| 390 Procurement Desk cannot scroll (G05-P9) | Open the dialog at 1440, resize to 390, note `resize-fallback` in the index and caption |
| "Awaiting access" is unreachable under the real rules | Show S9 and S10 as the truthful before; S11 only with the emulator-only rules variant, captioned |
| About 50-60 MB added to git | Q4; PNGs at 1x/2x only |
| Ports 8080 or 9099 taken by another job | The gate; wait |
| A fragile rig pin (for example the `_gwBusy` count of 10) | 0.1 touches no rig-read file; RP lists them for later batches |
| AppMeter gap | Section 2.1 |

### 10.2 Fallback if firebase-tools or the emulator jar cannot be had

1. Try `npm install` (S7), then `npx --yes firebase-tools@<pin>` once. Do not look for other download sources.
2. There is **no** browser fallback. Without the emulators the build would either talk to live Firebase (forbidden) or wait on "Connecting to the backend…" (`admin_screen.dart:26-39`, `:94-155`).
3. Still deliver:
   - all of Route A (476 + 144);
   - S1;
   - the deletions with checks 1, 2, 3, 4a, 5, 6 and 7;
   - the verification hashes.
4. Record Settings and the six surfaces in the index as `not photographed: needs the emulator`, with no picture and no fake. `build_index.mjs` then reports `rule_222.missing = ["37-settings"]`.
5. Record check 4b and B5 as "not run: emulator unavailable".
6. Report batch 0.1 as **not done**: the 222 rule is short by Settings (36 × 2 × 3 = 216 per theme), and the rigs starting state is missing. Do not add a code seam to draw Settings, because D3-Q3 (a) excludes it.

---

## 11. What the owner will be shown

A short private page, published by the orchestrator, readable on a phone. It holds six to eight before pictures, each with one line in business words:

1. `390x844-light/01-dashboard--empty`: "Today's home screen on a phone."
2. `390x844-light/03-leads-and-crm--loading`: "What staff see while enquiries load."
3. `390x844-light/05-booking-crm--error-connection`: "What staff see when the connection drops."
4. `390x844-light/02-quotations--populated`: "Quotations list with invented SAMPLE data; on a phone it cannot scroll past the first screen today." This is the S1 defect.
5. `390x844-light/13-procurement-desk--empty`: "Supplier requests on a phone."
6. `390x844-light/37-settings--populated` (Route C): "Settings, photographed in a real browser against a test database."
7. `1440x900-dark/14-finance-dashboard--empty`: "Today's dark mode on a computer."
8. Optional: `390x844-light/00-shell.lockout--could-not-check`: "What a brand-new staff member sees today."

Under the pictures:
- the counts (pictures per route; all 37 sections photographed);
- "nothing you can see changed": the after-0.1 pictures are identical to the before set;
- "nothing touched the live system";
- that SAMPLE data is invented and stays with the camera;
- that the full index is available on request.

No file names in the owner's text.

---

## 12. What could not be determined

- Real seconds per picture, compile time and PNG sizes: S3 measures them.
- Whether all 34 deduced Route A sections build offline without throwing.
- Whether the npm registry answers today, and which emulator jar version a current firebase-tools fetches.
- The Auth emulator admin-create and the Firestore rules-PUT REST shapes (from memory).
- Whether firebase-tools' Java check tolerates the "Picked up …" lines.
- Whether `singleProjectMode` refuses the rigs' own project ids.
- What `server.test.mjs:324`'s `/healthz/net` probes.
- The current remote `main` and its CI history; this clone's `main` refs are stale.
- How many 390 px first screens overflow today.
- Whether production shows the skeleton for about 38 s before an error (Riverpod retry, deduced only).

## 13. Open questions

- **Q1.** Which base is the redesign integration branch cut from? From `claude/homepage-travel-redesign-lceb3b`, f99db3c is already there and density needs no change. From `main`, cherry-pick f99db3c. PLAN.md:1198 does not say.
- **Q2.** May batch 0.3 be named as the batch that re-points `test/golden_console_test.dart:124` and deletes AppMeter, recorded in `plan/PLAN-corrections.md`? Until a batch is named, PLAN's "deleted in that same commit" has no commit.
- **Q3.** Does D3-Q2 (a), which speaks of "after" pictures, also cover populated **before** pictures? This plan reads yes. They are outside the 222, so a "no" only deletes them.
- **Q4.** Where should about 50-60 MB of before PNGs live? The pack is 32.9 MB today and `docs/` is in the Docker build context. Options: commit all; commit only light plus the reduced-motion pictures; or keep the PNGs outside git and commit only index.json with hashes.
- **Q5.** Delete `admin_tokens.dart` whole (recommended; also removes its unused duplicate `AdminBreakpoints`), or only lines 16-186?
- **Q6.** Is Node 22 acceptable for the rigs' starting state, or must Node 20 be fetched to mirror CI?
- **Q7.** Should the rigs run with outbound network blocked, given `/healthz/net` is unknown? If a rig then fails only for network, is "recorded" enough?
- **Q8.** Are these Route C caveats acceptable as before pictures, each captioned and marked in the index: "Awaiting access" shown only under an emulator-only rules variant; 390 desk dialogs reached by resizing from 1440; SAMPLE API stub answers on the Diagnostics panel?
- **Q9.** The D2-Q3 console-part limit is approved, but no batch adds it to `check_bundle_size.mjs`. Does 0.1 only measure and record it, as this plan does, or should 0.1 add the check?
- **Q10.** Should the plan documents be corrected (12 rigs not 13 at PLAN.md:1267, D3:1028 and GR:27 and GR:313; GR §4.6's frame; PLAN.md:2195 on triggers), and in which commit? 0.1 records them in its notes only.
