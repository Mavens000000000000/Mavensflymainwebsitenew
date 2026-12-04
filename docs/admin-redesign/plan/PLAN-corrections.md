# Corrections to the redesign plan

3 December 2026. Two skeptics reviewed [PLAN.md](../PLAN.md), [PLAN-owner-summary.md](../PLAN-owner-summary.md) and [D3-screens.json](D3-screens.json) and raised 30 objections. Each one was checked against its cited evidence (the file and line, or a recomputation) before anything was changed.

**Result: 29 applied, 1 applied in part, 0 rejected.** Three new owner questions came out of the check: **PQ-2** (which money goes on an invoice raised from a quotation booking), **PQ-3** (where a receipt posts when the Cash account is switched off), **PQ-4** (may batch 56 touch two shared files outside the console). PLAN.md now ends with section 10, "How this plan was checked".

Nothing was built, run or compiled. Only these three files were edited, plus this file. The drafts D1, D2 and `D3-screens-and-batches.md` were left as they are, and PLAN.md §10 lists where they now differ.

Each entry below gives the verdict, what the evidence check found, and where the change was made. "As given" means the skeptic's replacement text was used word for word. "Refined" means its substance was kept with a stated adjustment.

---

## Applied

**C1 · S2 seed button and BF-75** (breaks-constraint) · **applied as given, with knock-ons**
- Evidence held. BF-75's question (`audit/BF-business-flags.md:1933-1941`) is word for word "should the seed refuse to run when the campaign already exists?", and G12-S20 lists BF-75 under "Waits for". "Seed only when the page does not exist" therefore answered BF-75 (a) without the owner.
- The confirmation that stays matches BF-75 option (b). It is kept because the request itself requires "destructive actions always confirm". Option (a), refusing, stays with the owner.
- Changed: the S2 row; §5.6 text; the G12-S20 row in §4 (PLAN) and the G12-S20 `primary_action` (JSON).

**C2 · Quotation booking › invoice prefill** (breaks-constraint) · **applied, refined**
- Evidence held. FA F10 shows no route exists today. The invoice form (`admin_invoices.dart:1095-1120`) has its own Discount %, Discount PKR, Margin / charges and "Tax / fees" boxes. KP-015 puts the discount types, including Round To Total, on the whole quotation. So "one line per block" was a new money rule.
- Refined: the prefill reuses what the Bookings record already passes (`booking_detail.dart:295-298`: name, phone, department, first item), with the quotation number as the first item's description and no amounts. That way no new field is invented.
- New question **PQ-2** in §9.5 (batch 2).
- Changed: §2.7 row; §5.1 flow row 11 and its "Waits for"; batch 2 "Shapes it later" (PLAN and JSON).

**C3 · G10-P4 cash or bank box** (breaks-constraint) · **applied, refined**
- Evidence held. `admin_finance.dart:1110-1123` shows the first enabled cash account while `_cashAccountId` stays `kCashId`. Posting uses `_cashAccountId` (`:1424-1427`). Both "Choose…" and the audit's own fix would change where money posts.
- Refined: `cashAccounts` is `isCash && enabled` (`:125-126`), so the Cash account drops out in two cases: switched off, or no longer marked as cash or bank. The label names both cases.
- New question **PQ-3** in §9.5.
- Changed: the S3 row; the G10-S8 row "Waits for"; batches S3 and 36 "Shapes it later"; the S3 changelog; G10-S8 `states.error` and `waits_for` (JSON).

**C4 · D3-Q4 and the keep items it could break** (breaks-keep) · **applied as given, with a knock-on**
- Evidence held. KP-067 says "disabled, not hidden". KP-062 says "'Open voucher' stays visible without either voucher right (pinned)". KP-038 says write actions are hidden, pinned by `booking_lens_test.dart:267`. GR §5.1 #15 says permission-gated controls are hidden.
- Changed: D3-Q4 text in §9.3; a one-line plain version in the owner summary, item 5.
- Knock-on: the G06-S4 `success` state in the JSON now says 'Open voucher' stays visible until BF-54 names it (KP-062).

**C5 · Rates tab hidden before D3-Q4** (breaks-keep) · **applied as given, with knock-ons**
- Evidence held. §2.8 says "Until answered, today's visibility stays". G04-S16 had "Waits for: none". KP-027 is the three-tab module.
- Changed: §2.5 item 2; the G04-S16 row (waits D3-Q4); batch 3's staff notice, "Shapes it later" (D3-Q4) and keeps (KP-027) (PLAN and JSON); G04-S16 `success`, `waits_for` and `keeps` (JSON).

**C6 · AppMeter is not unused** (wrong) · **applied as given**
- Evidence held. `test/golden_console_test.dart:17` has `@Tags(['golden'])` and `:124` calls `AppMeter(b.done)`. `analysis_options.yaml` excludes only build, android, ios, web and windows. The other six classes have no user outside their own files (grep).
- Changed: batch 0.1 checks (PLAN and JSON).

**C7 · Control edge on the selected-row ground** (breaks-constraint) · **applied as given**
- Recomputed with the formula in `check_contrast.mjs:25`: #6991B8 on #E8F2FC = 2.92 (fails 3:1); on white 3.31; on #F2F6FC 3.05; #3F5875 on #E8F2FC = 6.47.
- D2 §2.1's pair table has no `selected` column value for `borderControl`.
- Changed: §3.1 colour table.

**C9 · Scope outside the console folder** (breaks-constraint) · **applied as given, with a new question**
- Evidence held. `app_router.dart:96` reads `AppTheme.console` in the public router. `console_theme_test.dart:38` reads it. `check_owner_docs.mjs:47` lists the two owner documents. The harness lives in `tool/shots/`.
- New question **PQ-4** in §9.4, and in §1's "Then…" line.
- Changed: §7.1 Scope; batch 56 "Answer first" and checks (PLAN and JSON).

**C10 · "the first file does not grow by a byte"** (unclear) · **applied as given**
- Evidence held. D2 §5.8 itself says the core design files are imported by the first-loaded file, and D2-Q2 (a) adds a block to one of them. The headroom is 42,989 B (BL).
- Changed: §3.7 Size.

**C11 · Reduced motion incomplete and unchecked** (missing) · **applied as given**
- Evidence held. `check_motion.mjs:27` has `SKIP = /^lib\/(features\/admin|features\/account)\//`. D2 §2.6 includes the press scale.
- Changed: §3.3; check 8 in §6.1; the screenshot item in every batch's `verify` (JSON, 65 batches).

**C12 · "machine-checked again"** (wrong) · **applied as given**
- Evidence held. `check_motion.mjs:25-26` says "The admin console ... is out of scope here".
- Changed: §3.7 Guards.

**C13 · Sentence case vs pinned capitals** (breaks-keep) · **applied as given**
- Pins confirmed: `vendorhealth.test.mjs:100` ("SYNC FAILING") and `:203` ("DRY RUN — nothing was changed"); `sharing.test.mjs:114` ("PUBLIC LINK on"); `migratetab.test.mjs:246` ("STILL RUNNING after seven minutes"); `request_state_test.dart:46` ("NO VENDOR MATCHED").
- Literals confirmed: 'WHERE THIS LEAD CAME FROM' (`admin_leads.dart:1116`), "MUTED" (`admin_settings.dart:634`), 'RECEIPT' (`admin_invoices.dart:412`).
- D2 §2.2 rule 2 exempts only the KPI labels.
- Changed: §3.2.

**C14 · Blanket "restyled, never removed"** (unclear) · **applied as given**
- Each exception is confirmed in the plan: KP-161 toggle moved (§2.4); KP-168 constructor change (batch 9 checks); KP-162 dialog becomes a panel (§2.8); KP-155 labels (N1); KP-017 capitals; KP-027 (C5); KP-001 (C15).
- Changed: §7.2 intro; a plain line in the owner summary under "What never changes".

**C15 · S1 "autosave unchanged"** (unclear) · **applied as given**
- Evidence held. KP-001: "autosaved every 4 seconds when it changed". The repair holds autosave while a stored draft awaits a choice.
- Changed: the S1 row.

**C16 · N9 needs a database-rule change** (breaks-constraint) · **applied as given**
- Evidence held. The `match` list in `firestore.rules` has no reconciliation or statement collection. Ticks live on `finTxns` (KP-123).
- Changed: N9 in §9.5.

**C17 · Rollback and stored values** (wrong) · **applied as given, extended**
- Evidence held. D3-Q5, BF-142, N3, N8 and BF-31 all write or keep stored values.
- Extended to PQ-1 (its option (a) changes what is saved) and PQ-3 (b).
- Each affected batch's rollback line now says so: batches S4, S5, 20, 30, 35, 36 and 49 (PLAN and JSON). PQ-1 is added to batch 49's "Shapes it later", where §9.5 already placed it.
- Changed: §6.1 Rollback; those batch lines.

**C18 · Toast hides received codes and job ids** (breaks-keep) · **applied as given, with a knock-on**
- Evidence held. KP-060: "shown as received". KP-100: "a failed job keeps its message and job id".
- Changed: §3.6 Toast row. Knock-on: §7.1 "Error codes" no longer says "the code behind Details".

**C19 · "85,000 can never again be saved as 0"** (unclear) · **applied as given, with knock-ons**
- Evidence held. D3-Q6 (b) leaves the boxes as they are.
- Changed: the owner summary bullet; the same claim in PLAN §1. Knock-on: batch S2 and S3 staff notices and changelogs now start "With your yes to D3-Q6" (PLAN and JSON).

**C20 · What the 43 clicks measure** (wrong) · **applied as given**
- Evidence held. `AUDIT.md:940` and `FA-flow-sales.md:13` both say "before any service line is entered", with 4 sidebar sections and 16 surfaces.
- Changed: §2 "In plain words".

**C21 · 76 rule rigs, not 16** (wrong) · **applied as given, extended**
- `ls tool/rules/*.test.mjs` = 76; `grep -l features/admin` = 16. `deploy.yml:313-321` runs every rig under the emulator.
- Extended: the pipeline triggers only on `main`/`master` (`deploy.yml:23-27`), and batches no longer merge there (C23). BL never ran the rigs. So batch 0.1 now runs all 76 once to record their starting state.
- Changed: check 4 in §6.1; batch 0.1 (PLAN and JSON); the rig item in every batch's `verify` (JSON).

**C22 · Public-site checks left out without a reason** (unclear) · **applied as given**
- Evidence held. The Dockerfile runs `check_links` (`:121`), `check_meta` (`:129`) and `check_schema` (`:136`). AUDIT §3 marks them "outside scope".
- Changed: check 4 in §6.1; the JSON rig item.

**C23 · Which branch batches merge into** (missing) · **applied as given**
- Evidence held. BL (line 32) and AUDIT §3 say the density repair f99db3c must stay off `main` until the owner decides about the rules. Batch 0.1 carries that repair.
- Changed: §6.1 "In plain words"; one line in the owner summary.

**C24 · Wrong section and batch range for BF-145 to BF-159** (wrong) · **applied as given**
- Evidence held. The §9.6 rows give BF-153 batches 14, 18, 48 and BF-154 batches 18, 48. §9.5 holds the N questions and PQ-1.
- Changed: §3.8.

**C25 · N1 also holds batch 14** (wrong) · **applied as given**
- Evidence held. §6.3 batch 14: "Answer first: N1". The JSON batch 14 `other_decisions` is ["N1"].
- Changed: §9.4; §1's "Then…" line; the owner summary's "Later…" line.

**C26 · §1 item 6 mixes safety items with other questions** (wrong) · **applied as given**
- Evidence held. D3-Q3 and D2-Q3 are in §9.1; D2-Q2 and D2-Q4 are in §9.3.
- Changed: §1 items 6 and 7 (the owner summary already had this split).

**C27 · Six bold BF questions missing from §9** (missing) · **applied as given**
- A script found BF-35, 45, 51, 52, 53 and 55 absent from §9.
- Their batches were confirmed from §6.3: 36; 37; S5 and 8; S5 and 50; 10 and 50; 41 and 50. The options were confirmed against `BF-business-flags.md:87-131`.
- Changed: six rows after BF-57 in §9.6.

**C28 · BF questions only pointed to §6.3** (unclear) · **applied, extended**
- The list was regenerated independently from the "Answer first / Shapes it later / Held" lines of §6.3 and matched the skeptic's list exactly.
- Extended: the regeneration also showed that **BF-02 (batch 7) and BF-144 (batch 39)** were missing from both lists. The old wording "BF-02 to BF-159" had made them look present to the counting script. Both are added.
- §9 now names all 159 BF ids.

**C29 · "tests kept green: ."** (unclear) · **applied as given**
- 8 occurrences confirmed at the cited lines. §7.2 marks every one of those keep items "no test: pictures and review".
- Changed: all 8.

**C30 · 22 batches with no checks line** (unclear) · **applied, extended**
- A script found the same 22 batches.
- Applied: the §6.3 intro.
- Extended: each of the 22 batches also gets "*Checks:* the standard nine only (section 6.1)", so a single entry read on its own is complete. All 65 entries now state their checks.

---

## Applied in part

**C8 · Size allowance for the console's part** (breaks-constraint)
- **What held:**
  - An end state of up to +10 KB breaks D2-Q3's own budget (394,518 B, "never raised").
  - The plan had dropped D2 §5.8's condition that the allowance is "paid back by the end of step 5".
- **Applied:**
  - The target end state is at or below 394,518 B.
  - Any batch that ends above its budget is not done.
  - The allowance only shrinks after batch 0.4.
  - Batch 56 is not done until the target is met.
  - If a batch cannot keep within the remaining allowance, the batches are reordered so each upgrade deletes before it adds.
  - Changed in §3.7 Size and in D2-Q3 (§9.1).
- **Not applied: "paid back before batch 1 starts".**
  - D2's own estimate is +5 to +20 KB after the foundation steps. It says the deletions that pay it back (−10 to −19 KB) arrive only as screens move to the shared parts, which is step 5, the screen batches.
  - A before-batch-1 deadline would stop batch 1 on the expected outcome, and reordering the foundation cannot bring screen deletions forward.
  - D2's deadline, "by the end of the last screen batch", is restored instead.
  - Two further protections remain: the allowance is written into D2-Q3 for the owner to approve, and it can only shrink.

---

## Rejected

None.

---

## Batch 0.1 corrections (4 December 2026)

Found while carrying out batch 0.1 (branch `console/batch-0.1`; notes in [batches/batch-0.1.md](../batches/batch-0.1.md)) and in its three studies (`plan/batch-0.1/`). The plan documents themselves are not edited here (Q10); each entry says what is wrong and what holds instead.

**B01-1 · AppMeter is deleted in batch 0.3, not 0.1** (lead's Q2)
- PLAN.md:1267 keeps AppMeter "until the batch that re-points `test/golden_console_test.dart:124`", but no batch was named. D3-screens-and-batches.md:1028 (and D2:754, :782) delete it in 0.1, which cannot be done without editing a golden test the analyzer compiles.
- Holds now: **batch 0.3** re-points `golden_console_test.dart:124` (drop `cell:`, so the column shows its `text:`), deletes AppMeter (`admin/widgets/admin_ui.dart:179-249`) and regenerates the `console-booking-*` goldens it already re-renders, all in one commit. Batch 0.1 kept AppMeter.

**B01-2 · The console-part size limit: toolchain caveat, a merge prerequisite** (lead's Q9)
- Batch 0.1 added the limit to `tool/build/check_bundle_size.mjs` (commit 428f889): `CONSOLE_PART_BASE` 394,518 B brotli, allowance 0. On the batch head the console part (`main.dart.js_1.part.js`) measures 394,518 B and `main.dart.js.br` 1,007,011 B.
- The base was measured with Flutter 3.50.1 / Dart 3.14.0 in a local release build. CI (`deploy.yml:72`, `channel: stable`) and the production image run an unpinned stable Flutter, and both run the check (`deploy.yml:164`, `Dockerfile:162`). Once stable moves, compiler drift alone can push the part over a limit with no allowance and stop the deploy or the image build.
- **Before batch 0.1 reaches `main`:** build the base commit on the pipeline's toolchain and confirm or re-set `CONSOLE_PART_BASE`.

**B01-3 · `admin_hotel_desk.dart` is read by 12 rigs, not 13**
- 13 rigs name it, but `tool/rules/e2e.test.mjs:230-233` names it only in a comment and reads no file. Wrong in PLAN.md:1267, D3-screens-and-batches.md:1028, GR:27 and GR:313. Recorded with the pins in `plan/RP-rule-pins.md`.
- Same kind: GR:324 lists `sharing.test.mjs` as opening `admin_sheets.dart`; it only mentions it in a comment (`sharing.test.mjs:58`).

**B01-4 · Check 4 runs all 76 rigs, not 16**
- D3:933 says "16 rigs"; PLAN.md:1204 says all 76 (`ls tool/rules/*.test.mjs` gives 76). PLAN holds. 16 is the number that read console source.

**B01-5 · The test count for check 2 is 1,311**
- PLAN.md:1202 says "today 1,318 pass". That figure is BL's run of the whole suite (1,318 passed, 13 failed). With the pipeline's `--exclude-tags golden`, the 20 tests in the four golden-tagged files (7 of which passed in BL) are not run: **1,311** pass on the base and on the batch 0.1 head.

**B01-6 · The deploy workflow's triggers**
- PLAN.md:2195 says `deploy.yml` runs only on pushes to `main` and `master`. `deploy.yml:37-41` also triggers on `pull_request` (main, master) and `workflow_dispatch`. A dispatch deploys Hosting and publishes the rules from any branch.

**B01-7 · GR §4.6's camera frame is wrong in three places**
- `AppTheme.light` alone, `Stream.error` for the error state and `consoleBrightness` set before the pump do not give the console's real frame (`admin_dashboard.dart:314` resets the brightness at mount). The camera (`tool/shots/admin/frame.dart`, `camera.dart`) uses the production root, `overrideWithValue(AsyncValue.loading/error)` with `ProviderScope(retry: (_, _) => null)`, and switches to dark after mounting, finishing the switch in one frame and rebuilding the screen once (without that, widgets that never redraw keep their light colours).
- GR §4.5 row 6 says the campaign routing panel throws offline; `campaignRequestsStream` is called nowhere. It stays in Route C anyway, because D3-Q3 lists it.

**B01-8 · Outbound network on the build machine**
- The plan blocks the rigs' and the browser camera's network with `HTTPS_PROXY=HTTP_PROXY=http://127.0.0.1:9`. Direct internet egress is open on this machine, and Node's `fetch` ignores proxy variables. Every rigs run and every browser-camera run therefore also used a loopback-only network namespace (`unshare -n`). Later batches must do the same.

**B01-9 · Live-host guard: one probe allowed (accepted by the lead, 4 December)**
- The vendored Firestore SDK loads `www.google.com/images/cleardot.gif` as a connectivity test when a request fails; the Settings connection-lost picture cannot be taken without it. `tool/shots/browser/guard.mjs` now classes exactly that URL shape, as a GET image request, as "probe": aborted, never answered, counted per frame. Anything else on google.com still discards the run. The live-host list is otherwise wider than plan S9 (it adds google.com, www.gstatic.com, appspot.com, firebasestorage.app, run.app and cloudfunctions.net).

**B01-10 · Smaller facts the plan assumed**
- `singleProjectMode` does not refuse the rigs' own project ids; emulator v1.22.0 warns and serves them.
- Node 22.23.5 ran the rigs; CI uses Node 20 (lead's Q6).
- The before pictures were taken on 15a33fa (Route A) and ef168c6 / 8e50c4b (Route C), not on "commit 4"; `lib/` on all of them is identical to the base.
- 0.1b's SAMPLE data arrived in its own commit (4ca5833) after the camera commit (ff962d5), not inside it.
- Populated pictures: 140 of the planned 144 in Route A. Packages & Services and Services & Rates at 390 cannot be drawn offline (the app's ListTile layout assertion), and are listed as not photographed.
- The before set is 124.6 MB of PNGs, not the planned 45-60 MB (lead's Q4 was answered on the estimate).
- The batch notes live at `batches/batch-0.1.md`, not `batches/0.1/NOTES.md` (plan S12).

**B01-11 · Two rig faults found, not fixed**
- `gatewaycontract.test.mjs` check 2 fails on the base: six quotation actions are accepted by the API and routed by nobody the rig knows. The rig (last changed 0edec56, 1 Oct) most likely lags `functions/quotation-channel.js` (a083558, 24 Nov). A later batch must decide which side is wrong; it will fail the deploy once the earlier failing checks are repaired.
- `voucher.test.mjs` is clock-dependent: it checks that the voucher model's JSON contains no "630" (the supplier's tax line), but the model carries `issuedOn: new Date().toISOString()` (`functions/voucher-model.js:341`). Whenever the timestamp contains "630" the rig fails. It failed in one of the four times all 76 rigs ran on 4 December and passed in the other three. Fix by passing a fixed `now` in the rig, in the batch that owns it.

**B01-12 · firebase-tools fetches a message of the day from Google** (found by the safety review)
- Every firebase-tools command run outside CI fetches `https://firebase-public.firebaseio.com/cli.json` without credentials (`lib/fetchMOTD.js`, `auth: false`; skipped when `CI` is set). In batch 0.1 this happened once, during S7 (the emulator jar download, 03:04:03 UTC, outside the namespace); `*.firebaseio.com` is on the batch's own live-host list. No credentials or project were involved, and no rigs or Route C run was affected (all inside `unshare -n`).
- Holds from now on: after the one download step, run every firebase-tools command inside `unshare -n` (or with `CI=1`). The plan's S7 does not say this.

**B01-13 · The live-host rule and the font hosts**
- Plan S9 discards a run on any `*.googleapis.com` and also says font requests are expected to be aborted. These disagree for `fonts.googleapis.com`.
- Holds: `fonts.googleapis.com` and `fonts.gstatic.com` are expected hosts, aborted and counted, never a reason to discard (`guard.mjs:276`, `build_index.mjs` `isLiveHost`). No kept run in batch 0.1 requested either (only `www.googletagmanager.com` was aborted). B01-9's cleardot.gif probe was accepted by the lead (see B01-17).

**B01-14 · A comment in `test/flutter_test_config.dart` names the deleted `admin_tokens.dart`**
- Line 19 says the type comes "via lib/core/design/typography.dart and lib/features/admin/design/admin_tokens.dart"; the second file was deleted in 33ba655. Only a comment, nothing breaks. Batch 0.1 may not edit that file; the next batch allowed to touch it removes the mention.

**B01-15 · Breakpoint names left without users**
- After 33ba655, `isCompact` and `AdminBreakpoints.compact` (`admin_responsive.dart:28-33`) have no user, and the doc line on `compact` ("page padding tightens one more step") describes what `ResponsivePage` used to do. PLAN section 2.2 leaves them for batch 56 (Trim); that batch's list must include both names and the doc line.

**B01-16 · Text with no font family in the offline camera**
- A few app styles name no font family (the Quotations row buttons, `admin_quotation_list.dart:832` and `:855`; `admin_quotation_bookings.dart:347`, `:360`). Under `flutter test` such text paints as boxes, and loading fonts cannot change it. The camera (78fe922) redraws it in the production default face and fails a shot that still has any. GR's camera notes do not mention this. Batches that restyle those buttons should name the family (or inherit the theme's), which also removes the camera's workaround for them.

**B01-17 · The lead's rulings on the open batch 0.1 points (4 December)**
- B01-9 accepted: the Firestore SDK's `www.google.com/images/cleardot.gif` connectivity probe, made only in the connection-lost frames, is aborted inside the browser and never leaves the machine; it is counted as a probe, not as a live attempt. Every other request to a live host still discards the run.
- B01-12 accepted as recorded: the one message-of-the-day fetch happened outside the namespace while the emulator was downloaded, without credentials or project; from now on every firebase-tools command runs inside `unshare -n` (or with `CI=1`).
- B01-13 confirmed: aborted font requests are expected and never a reason to discard a run.
- Pictures from now on: the before set of batch 0.1 (711 pictures, about 125 MB) is kept once as the reference. Later batches commit only the pictures shown to the owner plus an index with the sha256 of every picture they took; the full sets are taken again on demand, from the base and the batch commit with the same Flutter version (the offline camera gives byte-identical pictures on the same version), so before and after are always drawn alike. `docs/admin-redesign/screenshots/` is kept out of the Docker build context (`.dockerignore`): no build step reads it.


## Batch S1 corrections (4 December 2026)

Found while carrying out safety batch S1 (branch `console/batch-S1`; notes in [batches/batch-S1.md](../batches/batch-S1.md)). As for batch 0.1, the plan documents themselves are not edited here; each entry says what is wrong or new and what holds instead.

**B-S1-1 · Console-part allowance used early: 849 B**
- The S1 repairs grew the console part from 394,518 B to 395,367 B brotli (Flutter 3.50.1 / Dart 3.14.0, local release build). No honest trim was found in the touched files.
- With the lead's leave, `CONSOLE_PART_ALLOWANCE` in `tool/build/check_bundle_size.mjs` is 849 (exactly the measured growth), with a dated comment naming batch S1; the rule comment above it now says S1 used part of the owner's written allowance (D2-Q3 (a), at most 20,000 B across all batches) early. 19,151 B remain. It is paid back by the end of the last screen batch, as the rule says.
- main.dart.js.br is 1,006,617 B on the S1 head (base 1,007,011 B). It moves with any console change because dart2js names and deferred-part hashes are whole-program (only those differ); on the intermediate commit c9f5ddb it was 1,007,034 B. Measure the head that is merged.

**B-S1-2 · "Header fixed" on the S1 lists means the page header** (D-1)
- G04-P1's fix text says "table body scrolls, header and toolbar stay" (G04 md:222). S1 keeps the Quotations page header (title, Status/Type/Client filters, Refresh, New quotation) fixed; the KPI strip, continue card, numbering notice and the table, including its own search and Columns bar and column titles, scroll together. On Confirmed bookings the tab's intro sentence and its Refresh scroll with the table (about six lines at 390 px); the module header and the tab bar stay. Sticky column titles are Table v2 (batch 0.3, `app_table.dart`).

**B-S1-3 · The leave check covers the app-bar back arrow and Esc on step 1 only** (D-3)
- D3's G03-S5 row says "Esc and browser Back". The builder is pushed without an address, so the browser's Back (also a phone's back button: the console is web-only) is handled by the router without asking the page. Catching it needs `lib/core/routing/app_router.dart` (main.dart.js) and is batch 9's job ("addresses, top bar, account menu, leave check").

**B-S1-4 · Wording of the draft choice and of the leave note** (D-2)
- PLAN §6.2 words the choice "Continue the draft for <customer>" / "Start new (replaces that draft)"; PLAN §6.3 item 2, D3 §2.2 and `quotation_phase2_test.dart:587-591` keep "Restore draft". Holds: the banner sentence names the customer ("You have an autosaved draft for <customer> (<type>, saved <age>). This quotation is not autosaved until you choose."), and the buttons read "Start new (replaces that draft)" and "Restore draft".
- PLAN §2.8's shared leave wording says "Your draft is kept". S1's note is "Your autosaved draft for <customer> is kept." on purpose: it names whose draft.

**B-S1-5 · The save result is moved to the top, not also shown there** (D-4)
- D3's G03-S27 row says the result is "also shown at the top". Tests pin one copy of "Saved. Quotation number: …", "Not saved." and "Retry save with the SAME number" (`phase1_wizard_test.dart`, `quotation_console_phase1_test.dart`), so the box is moved above the step content; a toast confirms in other words.

**B-S1-6 · KP-001's "slot cleared on save", refined** (D-6)
- A save clears the autosave slot only when the slot is this quotation's own draft: not while a stored draft is still being offered, and never from a builder opened on a saved quotation (Open / Edit, or a booking's "Open quotation"). The second case was a defect the audit did not list: saving an existing quotation deleted the person's unfinished new draft (`_finishAutosave` cleared the slot on every successful save). For a new quotation with nothing pending, the slot is cleared on save exactly as before.

**B-S1-7 · BF-01-now: recorded "Yes", held by the lead**
- `console-decisions.json` records BF-01-now ("may the screen say under the Save button 'Saving these changes gives this quotation a new number'?") as answered "Yes" (3 December 2026). The lead's instruction for S1 holds G03-P1 for BF-01. S1 did not build the line. The lead reconciles the two; if the answer stands, the line is a small separate commit with its own test.

**B-S1-8 · The 4-second autosave now also notices payload-less header fields** (new, from the S1 critique)
- The autosave tick compared only `QuotationDraft.toJson()`, which does not carry remarks, agent, agent code or document title (the draft store keeps them separately as `headerExtras`), nor theme and language. A change to any of those alone was never autosaved, not even on close. The tick now compares the same fingerprint the leave check uses. Only when the tick writes changes; the slot key, envelope, 4-second timing, on-close write and slot clearing do not. It is its own commit (4780f3d) so the lead can drop it alone.

**B-S1-9 · Review fixes: allowance raised by their measured growth, 296 B (total 1,145 B)**
- The three S1 reviews (behaviour, checks, pictures) found faults in S1's own new UI. The fixes (no leaving while a save runs; the restore offer, Sheets notice and save result scrolling in their own box once the step would keep less than 200 px, or two thirds of a region under 300 px; the save toast floating above the action bar; the console's dark theme for the leave dialog, the restore offer and the save result; the full voucher number in the booking-row tooltip) grew the console part from 395,367 B to 395,663 B brotli (+296 B; same toolchain, local release build). No honest trim was found.
- `CONSOLE_PART_ALLOWANCE` is now 1,145 (849 + 296), with a dated comment naming batch S1's review fixes; the rule comment above it now says "0 except as recorded next to the constant". 18,855 B of the owner's 20,000 B remain. main.dart.js.br on this build: 1,006,473 B (base 1,007,011 B).

**B-S1-10 · `admin_redesign_golden_test.dart` cannot be "kept green"** (from the S1 checks review)
- PLAN §6.3 item 2 lists the admin_redesign golden tests among the tests S1 keeps green. The file's 9 reference images (`goldens/redesign-*.png`) do not exist, so all 9 fail on the base and on every head alike and detect nothing. The other 4 golden failures are pixel differences of 0.02-0.11%, identical on base and head. Holds: the S1 kept-green list counts `phase1_goldens_test.dart` (passes) and not `admin_redesign_golden_test.dart`; the lead decides whether a later batch renders its references on the pinned SDK (`--update-goldens`) or drops the file.

**B-S1-11 · Two behaviours the plan did not spell out, added by the S1 review fixes**
- While a quotation save is running, the builder does not close by its back arrow or by Esc on step 1; it shows "Still saving. You can leave once the result shows at the top of the page." until the save answers (the gateway's own limit is 30 seconds). Before, a new quotation closed and lost the work since the last autosave tick, and a saved one claimed the changes "will be lost" although the save still landed.
- `confirmDialog` (shared, `widgets/admin_ui.dart`) builds its dialog under `consoleTheme(cc, …)`. In light, and anywhere inside the console, that is the theme the dialog already had; in the console's dark mode a confirmation opened from a page pushed above the console (today the quotation builder) is now dark like the console's own instead of light with pale text. The builder's restore offer and save result take the same theme. This is the console's existing dark theme applied where it was missing, not a new look; the rest of the builder's dark-mode faults stay with batch 0.2.

**B-S1-12 · G03-P1 built under BF-01-now (B-S1-7 settled)**
- The hold recorded in B-S1-7 was a mistake: `console-decisions.json` records BF-01-now as "Yes" (3 December 2026), and PLAN §6.2 gives the repair. Built in a07303a: "Saving these changes gives this quotation a new number." directly under "Save quotation", on the step that has it, in the builder's small-note style (`AppType.bodySmall`, `cc.warning`), right-aligned with the button.
- What the plan left open, and what holds: the line shows whenever the quotation has a number (opened with one, or saved in this sitting, from the moment the save succeeds), because every press of "Save quotation" then takes a new number (FA step 5, both engines). It does not show on a new quotation before its first save lands, also not while a same-number retry waits after `upsert_failed` (that retry reuses the issued number, and the quotation has none yet); it shows once the retry lands. It does not show on the other steps, which have no "Save quotation" (Ctrl+S and the three-dot menu still save from there; the save result at the top shows the number taken). Words only; BF-01 itself stays open.

**B-S1-13 · G03-P1: allowance raised by its measured growth, 15 B (total 1,160 B)**
- The line grew the console part from 395,663 B to 395,678 B brotli (+15 B; raw 1,879,020 to 1,879,191 B; Flutter 3.50.1 / Dart 3.14.0, local release build). `CONSOLE_PART_ALLOWANCE` is now 1,160 with a dated comment; 18,840 B of the owner's 20,000 B remain. main.dart.js.br on this build: 1,006,337 B (base 1,007,011 B).

## Batch S2 corrections (4 December 2026)

Found while carrying out safety batch S2 (branch `console/batch-S2`; notes in [batches/batch-S2.md](../batches/batch-S2.md)). As for batches 0.1 and S1, the plan documents themselves are not edited here; each entry says what is wrong or new and what holds instead.

**B-S2-1 · The stop sentence: double quotes, and said once, under its box** (S2 plan D-1, critique 8)
- PLAN §6.2 and D3 print the stop sentence with single quotes round the typed text; the lead's instruction and D2 §3.6 as given for S2 use double quotes. Holds: `This box would save Rs 0 for "85,000". Type it as 85000.`
- The sentence is shown once, under the box that stops (in the service dialog's three-box row, one line per stopping box, prefixed with the box's name: `Selling: This box would save Rs 0 for "45,000". Type it as 45000.`). The dialog's own problem line then says "Not saved: check the numbers marked above." D2 §3.6 does not say where the dialog-level line goes; this is where it goes for S2, S3 and S4.
- Endings the plan did not word (S2 plan D-2, D-3, critique 7): decimals end "Type whole rupees only, without paisa, for example 85000."; text with no figures, Urdu or Arabic-Indic digits, `1e3` and `25k` end "Type the amount in figures only, for example 85000." (money) or "Type figures only, for example 2." (count); a decimal with more than 15 significant digits says "This box cannot check a number as long as "…". Type at most 15 digits."; a reading that typing plainly would not save either ends "This box cannot store it as typed."
- Corrected after the S2 review (this entry first said `0x10` was "the one input that saved before and stops now"; that was untrue). As first built, the box also stopped 16-digit whole numbers below 2^53 (`1234567890123456`, saved exactly before, in the browser too) and every hex form (`0x10` saved 16, `-0x10` saved -16): ten of the review's 225 cases. Fixed in 830a938 and 134c568: a whole number is compared digit for digit with the screen's own parse at any length (the digits written out without BigInt), and a hex whole number up to 2^53 - 1 is read as its value. So `0x10` now agrees ("Will be saved as Rs 16"), `-0x10` "(Rs 16)", `1234567890123456` "Rs 1,234,567,890,123,456". Still stopped, because they do not save what was typed: a number the browser cannot hold exactly (`9007199254740993` is read there as 9007199254740992), a number too long for today's parse (20 digits, saved 0), and a hex number above 2^53 - 1. The review's matrix (45 formats x 5 boxes) re-run on the fixed head against 0c489da: 85 save exactly what 0c489da saves, 140 stop, and each of the 140 is a value 0c489da stores wrongly (mostly 0); none stops that saved correctly (Dart VM; the browser case is covered by a test that hands the box the browser's reading).
- Blank is not stopped (S2 plan D-9, a deviation from D2 §3.6 step 4 "blank is never 0"): D3-Q6's answer says nothing that saves correctly today changes, so a blank refund still saves 0, and the line says so ("Will be saved as Rs 0: no refund owed").

**B-S2-2 · The S2 before pictures of the booking dialogs come from 0c489da, not 5b02e42**
- The base has no way to open the service dialog, "Cancel this booking?", Add booking's save, the document viewer or the costing panel's write offline: the booking page builds `FirebaseFirestore.instance` while it draws (`booking_detail.dart:82` at 5b02e42), the two dialogs are private to it, and the other three write through a repository built on the live database. Commit 0c489da adds four test entry points (the same dialogs, with the write handed in) and changes nothing staff see; frames F1-F8 are drawn with `lib/` at 0c489da. The enquiry frames F9-F13 need no entry point and are drawn with `lib/` at 5b02e42. Recorded in `screenshots/after-S2/INDEX.md` per picture.

**B-S2-3 · Add booking ignores a second press while it saves** (critique 4)
- `_save` in `booking_quick_add.dart` now starts `if (_saving) return;`, as every new S2 save handler does with `_busy`. A double tap could make two bookings with two numbers.
- Corrected after the S2 review (this entry first said the double-tap tests "pass with and without the guards"; that was not what was measured). What holds (the review measured it): T1b, T7b and T20b fail when the guards are removed at the head, so they guard the new code; they also pass on the old code at 0c489da, so they show no fault there. T13b, as first written, guarded nothing (its second tap missed the disabled button). It now presses Save & New's own handler twice before any redraw: it fails without the guard ("Expected: <1> Actual: <2>", two bookings) and fails on 0c489da the same way, and passes with the guard (de25fb5). So for Add booking the double booking is now shown on the old code and shown fixed.

**B-S2-4 · Console-part allowance raised by S2's measured growth: 4,119 B (total 5,279 B)**
- Release builds here, same toolchain (Flutter 3.50.1 / Dart 3.14.0): `lib/` at 5b02e42 gives a console part of 395,678 B brotli (raw 1,879,191 B); the S2 head (d9bd583's `lib/`) 399,797 B (raw 1,899,150 B), measured twice. `CONSOLE_PART_ALLOWANCE` 1,160 → 5,279 with a dated comment naming batch S2 (7396d5c). 14,721 B of the owner's 20,000 B remain; paid back by the end of the last screen batch.
- The S2 plan set its own stop line at 4,000 B of growth (D-7, "stop and report before raising"). The measured growth is 119 B above it. The allowance was raised as the lead's batch instruction says (by the measured growth), in a commit of its own that can be dropped alone; the lead decides whether S2 must trim first.
- main.dart.js.br on the head: 1,006,342 B (limit 1,007,011 B; base build 1,006,337 B).

**B-S2-5 · Held for open owner questions, and a code comment left wrong**
- G08-P20 (empty service dropdowns silently set to their first option) is not built: BF-116 is open (`answer: null`). `_choices[f.key] = v.isEmpty ? f.choices.first : v;` is unchanged (`booking_detail.dart:1035` on the head, `:850` at 5b02e42).
- G12-P1's refusal when the Saudi campaign already exists is not built: BF-75 is not in `console-decisions.json`. The filtered-empty message and the confirmation before the seed are built; after a yes the seed still writes and resets an existing campaign, and the confirmation says so.
- The comment above the seed's routing write (`admin_marketing.dart`) says the merge never overwrites routing somebody has configured. That is untrue (the merge writes every key `toMap` produces). It sits inside the 2,600-character slice that `campaignlead.test.mjs` reads, so S2 does not edit it; it goes with BF-75.

**B-S2-6 · Pre-existing faults seen while testing and taking the S2 pictures (not S2's)**
- Add booking, wide window, debug build: once the sitting list has a row, "RenderViewport does not support returning intrinsic dimensions" (the ListView inside the AlertDialog). Seen in the S2 test run at 0c489da and in the before pictures; release behaviour not checked. For batch 22.
- Add booking opened by a Super Admin with no department in the prefill: the department dropdown's value (`super`) is not one of its items, and a debug build asserts. The S2 harness passes the lead's department, as a lead does. For batch 22.
- Overflow stripes recorded per picture in `screenshots/after-S2/INDEX.md` (sources under `lib/`), with which are on both sets.

**B-S2-7 · Two things the look found in S2's own lines (both fixed after the review)**
- Add booking at 390: the notice "This lead already has booking … Nothing new was saved." sat in the form column, which is 80 px wider than the dialog at that width (`booking_quick_add.dart:240`, the same overflow at 5b02e42, `:236`), so the end of the sentence was drawn past the dialog's right edge; the booking number was also split at its hyphen ("MF-" / "BKG-…"). Fixed in de25fb5: the notice is three lines ("This lead already has booking" / the number / "Nothing new was saved."), each of which fits inside the dialog at 390, and the number is never split. The form's own 80 px overflow is unchanged (batch 22).
- "Cancel this booking?": the read-back line under the penalty box ("Will be saved as Rs 0: no supplier penalty") touched the refund box's floating label, not only at 390 in light mode as first written here, but at every width and in both themes (the line had 4 px above it and none below). Fixed in de25fb5 with the console's small gap (`AppSpace.sm`) under the penalty box; the retaken F4, F4b and F5 pictures show the gap at 1440 and 390, light and dark.

**B-S2-8 · Console-part allowance raised by the S2 review fixes' measured growth: 358 B (total 5,637 B)**
- Release builds here, same toolchain (Flutter 3.50.1 / Dart 3.14.0): the S2 head b34ca96 gives a console part of 399,797 B brotli (raw 1,899,150 B); after the review fixes (134c568's `lib/`, the same at e70ac41) 400,155 B (raw 1,900,322 B). `CONSOLE_PART_ALLOWANCE` 5,279 → 5,637 with a dated comment naming batch S2 (e70ac41). 14,363 B of the owner's 20,000 B remain.
- main.dart.js.br: 1,006,753 B, under the 1,007,011 B limit (258 B to spare; 1,006,342 B at b34ca96; raw main.dart.js 4,648,959 B against 4,648,955 B, so +4 B raw and +411 B brotli from dart2js's whole-program renaming, B-S1-1).
- A first version of the number-box fix used BigInt: it brought dart2js's big-integer code into the build (main.dart.js.br 1,007,133 B, over the limit; console part 403,513 B). It was replaced before any allowance was raised (134c568).

**B-S2-9 · What else the S2 review changed, and what it left**
- Service and cancel dialogs: "Not saved: check the numbers marked above." now goes as soon as every box agrees again, instead of staying until the next press (de25fb5; T1 and T7 check it).
- Removing a cost line now says "Cost removed." once the write lands, as plan R7 says (de25fb5; T15). One departure from R7 remains and is recorded here: the question's message reads "Courier · TCS, PKR 1500, comes off this booking's costs, and the total cost and the gross profit change by that amount. To put it back, add the cost again." rather than R7's "…and the gross profit changes by the same amount." (the built words name the total cost as well as the gross profit; both change).
- The Saudi seed's question now names everything the merge write resets: also the name, who created the page (cleared), the supplier limit and the last sync (cleared), and the lead alerts, WhatsApp and sheet switches (turned back on) (e0c5fbb; T23). The write is unchanged.
- Left, with reasons: (1) a browser that blocks the new tab makes `window.open` return null without throwing, so the viewer's "The browser did not open the file. Try the other button." appears only when the call throws; the open runs inside the press, which popup blockers allow, and reporting the null would change `lib/core/utils/export/pdf_open_web.dart`, which the quotation PDFs share and S2 does not touch (batch 21). (2) "Rs" and its figure can still be split across lines in the read-back line, as `rs()` can anywhere in the console; a no-break space only here would change the words the tests and S3/S4 read, so it goes with the shared money format (D2, batch 21). (3) The seed question's path can break after "/promo/saudi-" at 390; the glyph-safe no-break characters were not tried (cosmetic).
- Pictures retaken in full with the harness at 5e9da54 (160, 16 pairs committed): new frames F3b (service dialog after 21 s with no answer), F4b (the cancel dialog typed, nothing pressed: the like-for-like pair) and F11b (DEAL VALUE saved, G12-P20); the touch cursor's handle is hidden after typing. Captions corrected: the before pictures F1, F3, F3b, F4 and F5 are the closed page (one picture at 390 light), what was stored is in the recorded writes; F6's before clears the customer and price, not the service fields. INDEX.md lists the built repairs that have no picture and the test that covers each.

## 4 December 2026: the size of the unpublished rule change (B-REL-1)

PLAN.md section 1 (D3-Q1), the risk table row 1, section 9.1 and PLAN-owner-summary.md say that today's deploy "would also publish two
months of unpublished database rules". Checked on 4 December against git: the last successful deploy was 266e489 on main (2 October,
GitHub run "Deploy to Firebase"), and firestore.rules on origin/main differs from 266e489's by one commit, 24 November, "Quotation wizard:
firestore rules — quotations mirror", which adds 18 lines. The risk the answer to D3-Q1 guards against is unchanged: the live rules are
unknown (they may have been edited outside git) until they are read and compared. What has not reached the live console in two months is
the app itself: origin/main has 256 commits since 266e489, 97 files under lib/, web/ and pubspec.yaml.

