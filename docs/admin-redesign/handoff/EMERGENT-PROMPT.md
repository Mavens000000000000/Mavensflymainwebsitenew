# Prompt for Emergent: finish the MavensFLY staff-console work

Paste everything below the line into Emergent.

---

You are continuing work on the staff console of MavensFLY Travel & Tours, a travel agency in Lahore, Pakistan
(Pakistan time, UTC+5). The owner is not technical: report to them in plain words, with pictures. Another AI
agent did the work so far and was stopped by a usage limit. Your job is to finish it safely.

## 1. The system and how it goes live

- GitHub repository: `mavens000000000000/mavensflymainwebsitenew`.
- Staff console: a Flutter web app (`lib/`, Dart 3.12 or newer; the live image builds with `cirruslabs/flutter:stable`).
  Server program: Node 22 (`server/`), which shares code in `functions/`. Database: Firebase Firestore, with its
  permission rules in `firestore.rules`.
- **Pushing to `main` puts it live.** Coolify on the owner's Hostinger server rebuilds the console
  (admin.mavensflytravel.com) and the server program from `main` a few seconds after every push. The branch
  `staging-console-fixes` builds a staging copy the same way.
- The GitHub "Deploy to Firebase" job deliberately stops at its `flutter analyze` step (39 old issues on `main`).
  That keeps it from ever publishing `firestore.rules`. Keep the analyzer at exactly those 39 issues.

## 2. Rules you must never break

1. Never push to `main`, merge into `main`, deploy, or publish database rules without the owner's clear OK, given
   after they have seen pictures of the change. Work on your own branches.
2. Never write to the live database, the live API or the live site. Test only against the local Firestore and Auth
   emulators. Reading the live site with GET requests is fine.
3. Never delete anything in Google Drive, Firebase or Firestore.
4. Do not change these files: `firestore.rules`, `firestore.indexes.json`, `functions/booking-alerts.js`,
   `functions/booking-voucher.js`, `functions/voucher-model.js`, `functions/voucher-pdf.js`,
   `functions/booking-mirror.js`, `functions/notify-outbox.js`, `server/triggers.js`, `Dockerfile`,
   `server/Dockerfile`, `.github/workflows/deploy.yml`, `tool/build/check_*.mjs`,
   `lib/features/admin/admin_providers.dart`, `lib/features/admin/booking_providers.dart`,
   `lib/features/admin/widgets/app_table.dart`.
5. The owner's order "agents (B2B) inside quotations keep it": the B2B (travel agent) choice in quotations must keep
   working exactly as it does today. Nothing under `lib/features/admin/quotation/` changes except what the approved
   multi-currency design (part B) says, and the B2B pin test must stay green.
6. Do not change numbering formats, pricing maths (except as the approved currency design says), voucher money rules,
   error codes, API contracts, or document and PDF designs.
7. Privacy: never print, log, copy or screenshot the owner's email addresses (they are in `kSuperAdminEmails`).
   Customer personal data never goes to vendors, sheets or WhatsApp. Use sample people in tests
   (`@example.test` addresses).
8. Never run `flutter pub get` or `pub upgrade` in a way that changes `pubspec.lock` or the generated files in
   `windows/`, `linux/`, `macos/`, `ios/` or `android/`. Add no `// ignore:` comments.
9. Visible text is plain English, exactly as the design gives it. Never use the arrow character "→" (U+2192);
   use "›".
10. Never say something is done unless you ran it and it passed. Quote the result lines.

## 3. Where the work is

Design papers, on the branch `claude/homepage-travel-redesign-lceb3b`, folder `docs/admin-redesign/handoff/`:

- `boards/DESIGN.md`: the two boards. Sections 9.x, 9.y and 9.z (lead decisions) override earlier text.
- `boards/expected-on-main/`: the results of every check on today's `main` (`2f8aa30c`), to compare against.
- `multicurrency/PROPOSAL.md` (what the owner approved) and `multicurrency/DESIGN-STEP1.md` (the build design;
  sections 10.1, 10.2 and the Review log override earlier text).
- `agent-accounts/PROPOSAL.md` and `screens.md`: a proposal still waiting for the owner's answers. Do not build it.

Code branches, all starting from `main` at `2f8aa30c`:

| Branch | What it holds | State |
|---|---|---|
| `claude/boards-ops-lceb3b` (`392d8cb6`) | Transport dispatch board and Hotel check-ins board, all parts joined | Built and reviewed; most checks pass (part A) |
| `claude/mc-step1-r1-lceb3b` (`9ea430e1`) | Currency rate table (stream R1) | Finished and tested |
| `claude/mc-step1-r2-wip-lceb3b` | Settings › Currencies and rates screen (stream R2) | Unfinished, never tested |
| `claude/mc-step1-q-wip-lceb3b` | Quotations in several currencies (stream Q); its first commit `53c1fe0a` is the B2B pin test, green on the old code | Unfinished, never tested |
| `claude/mc-step1-d-wip-lceb3b` | Procurement desk and server rates (stream D) | Unfinished, never tested |

## 4. Tools and checks (run them yourself; do not skip any)

You need Flutter (Dart 3.12+), Node 22, Java 21 and firebase-tools 15.38.1 (used only to run local emulators;
never run `firebase login` or `firebase deploy`). If your environment cannot run `flutter test` or the Firestore
emulator, stop and tell the owner. Do not replace the tests with guesses.

- Tests: `flutter test --exclude-tags golden`, run twice: `TZ=UTC` and `TZ=Asia/Karachi`. Goldens are excluded on
  purpose.
- Analyzer, compared without line numbers:
  `flutter analyze | grep -E "^\s*(info|warning|error)" | sed -E 's/:[0-9]+:[0-9]+ •/ •/' | sort`
  must equal `boards/expected-on-main/analyze.norm` (39 issues).
- Guards: `for c in tool/build/check_*.mjs; do node $c; done`. The exit codes must equal
  `expected-on-main/guards.sum`. `check_density` must list exactly the 68 old findings in `density.norm`.
  `check_bundle_size` fails until a web build exists.
- Plain rigs: `NODE_PATH=$PWD/server/node_modules node tool/rules/<rig>.test.mjs`. Emulator rigs:
  `firebase emulators:exec --only firestore --project mavensfly-rules-test "node tool/rules/<rig>.test.mjs"`.
  Each must give the same result as `expected-on-main/rigs.txt` and `rigs-emulator.txt` (some fail on `main` too:
  b2cspeed, drivestorage, gatewaycontract, leadsync, partymatch, quotationadapter, quotationnative, vendorhealth,
  and 2 cases of `rules`). New rigs must pass. If two emulators collide ("port taken"), run the rig again on its
  own; a run that never started is not a result.
- Release build: `flutter build web --release --no-web-resources-cdn`, then `node tool/build/precompress.mjs` and
  `node tool/build/check_bundle_size.mjs`, which must pass.

## Part A: finish the two boards (approved by the owner)

The owner's words: "Approve: build both boards as recommended finish and complete the work and push it."

Already proven on `claude/boards-ops-lceb3b` at `392d8cb6`: 2,736 tests pass with 0 failures in both time zones;
the analyzer is identical to `main`; the protected files and the quotation folder are unchanged; all 20 guards
match `main`.

Still to do, in order:

1. Make a branch from `claude/boards-ops-lceb3b`. Apply the lead decisions in DESIGN.md section 9.z: L7, L8, L9, L10,
   L11, L12, L15, L16 and L18. L13, L14, L17 and L19 need no change; L20 is done. For each decision, first write a
   test that fails on `392d8cb6`, then make the smallest fix, then show that the test passes. Run the full checks of
   section 4 afterwards.
2. Run the release checks of DESIGN.md 6.7 that have not run yet: the plain and emulator rigs; the `boardwrites`
   rig twice (once with the repository rules, once with `RULES_FILE` set to the output of
   `git show 266e489:firestore.rules`); `node tool/build/check_indexes.mjs`, which must say
   "0 needing a composite index"; the release build and bundle size.
3. Run the end-to-end test of DESIGN.md 6.6. It uses local emulators only, under both rule files, and drives a real
   browser through every numbered step. Take pictures of both boards at widths 1440, 1366, 1024, 820 and 390, in
   light and dark, in every view, plus the main dialogs. The owner's login is never pictured.
4. Show the owner the pictures, the deliberate differences from the approved pictures (the opening paragraph of
   DESIGN.md section 5) and the owner notes (R7, R16, R20, R21, R22 and R24, and the owner line in 9.3). Wait for
   their OK.
5. Only after that OK, release as DESIGN.md 7.7 and 7.8 say:
   - take a snapshot of the Hostinger server;
   - prepare an undo commit that keeps the two notification catalogue entries;
   - push to `staging-console-fixes` first and check it;
   - then fast-forward `main` (never force-push);
   - make read-only checks on the live site;
   - tell staff to reload open console tabs;
   - tell the owner what the first day looks like.

## Part B: multi-currency, step 1 (approved by the owner)

The owner's words: "approve all about currency", with every decision in `PROPOSAL.md` as recommended. Decision 13
was not answered, so build nothing for foreign-currency bank or cash accounts.

1. Finish streams R2, Q and D, each on its own branch based on `claude/mc-step1-r1-lceb3b`, exactly as
   `DESIGN-STEP1.md` says. The WIP branches were never tested: check every changed line against the design, then
   keep it, fix it or redo it. Keep the B2B pin test green.
2. Have each stream reviewed by a separate reviewer. Ask one to check the money: old quotations and invoices must
   show exactly the same totals as before. Ask the other to check B2B and the screens. Fix what they find.
3. Join R1, R2, Q and D on one branch and run all the checks of section 4. Run the `fxwrites` and `fxrates` rigs under
   both rule files.
4. Show the owner pictures from a test copy. After the boards are live, bring the branch up to date with the new
   `main`, test it again, and release it the same way as part A (staging first, owner's OK, fast-forward).
5. On day one the owner types the first rates. No new database rule goes live without the owner's go-ahead.

Steps 2 to 4 of the currency plan come later, each shown to the owner before it is built: booking lines and invoices;
supplier bills and payments with exchange gain or loss; month-end check and reports.

## Part C: travel-agent accounting (waiting for the owner)

`agent-accounts/PROPOSAL.md` covers opening a travel-agent account, how payments post (one payment across several
invoices, any extra kept on the agent's account), how every booking event posts, and the agent's statement. It has
17 decisions for the owner. Decision 1b asks whether agents use the separate system mavensflyagents.com. Do not build
any of it until the owner answers. Then build it together with currency steps 2 and 3, because they change the same
invoice and receipt screens.

## How to report

After each part, tell the owner in plain words what changed for their staff. Show pictures. Label every feature as
one of: Fully operational, Partially operational, Interface only, Not implemented, or Awaiting approval.
