# Batch 0.1 study: housekeeping and pins (read-only)

Repository `/home/user/Mavensflymainwebsitenew`, branch `claude/homepage-travel-redesign-lceb3b`, HEAD `4ddf951` (4 December 2026). Working tree clean for `lib/` and `tool/rules/`.

**What was run.** `git show/log/branch/for-each-ref`, `grep`, file reads, and Python scripts that read files only. Node ran twice, each time a short read-only script, once each: `node tool/build/check_density.mjs` (0.05 s) and my pin evaluator `work/build-rule-pins.mjs` (0.06 s; it reads repo files and writes only to the scratchpad). One `curl -sI` to the Firestore emulator download host. Nothing in the repository was edited. No flutter, npm, emulator or browser was started, and nothing was pushed or fetched.

**Outputs.**
- `rule-pins.json` (this folder): 236 pins on 21 `lib/` files. Each pin has its rig, the rig line, the verbatim pattern, the polarity or scope, whether it holds today, and where possible the line it matches and the nearest screen and batch.
- `work/` holds the scripts and intermediate files (`plan-files.json`, `per-batch-files.json`, `table-plan-files.md`, `fragile.md`).

---

## 1. Density marker (commit f99db3c)

**The commit.** `f99db3c` (Thu 3 Dec 2026 15:16 UTC) changes one line in `lib/features/admin/quotation/quotation_new_flow.dart`:

```diff
-          padding: const EdgeInsets.all(AppSpace.lg),
+          padding: const EdgeInsets.all(AppSpace.lg), // density: generous
```

The commit message says "comment only: compiled output and layout are unchanged" and "Not on main".

**Is it on this branch? Yes.**
- `git branch -a --contains f99db3c` lists only `claude/homepage-travel-redesign-lceb3b` and `remotes/origin/claude/homepage-travel-redesign-lceb3b`.
- `git merge-base --is-ancestor f99db3c HEAD` is true.
- `git log --oneline -1 -- lib/features/admin/quotation/quotation_new_flow.dart` returns `f99db3c`. The two commits before it on that file are `6e315e1` and `504019a`.
- HEAD has the marker at `quotation_new_flow.dart:139`.

**Not on main.** In this clone, line 139 of `main` and `origin/main` still lacks the marker. Both refs point to `ea65b25` (3 Dec 02:50 +0500). These refs are stale: the last fetch (`.git/FETCH_HEAD`) fetched only the working branch, and the 3 December release merges `f30e1bc`, `2760f15` and `c00bbbf` are not objects in this clone. So **the current remote `main` could not be checked from here.** BL-baseline.md says the latest runs on main stop at the density check.

**Would `tool/build/check_density.mjs` pass? Yes, on this branch.**
- How the check works: it walks `lib/features/admin` (`check_density.mjs:36`).
  - Rule 1 (`:62-71`): every line matching `EdgeInsets.all(AppSpace.(lg|xl|xxl))` must contain `density: generous`.
  - Rule 2 (`:80-87`): a bare `AppType.h2()` needs `fontSize:` on the same or the next line, or the marker.
- Rule 1 by grep: 7 lines, all carrying the marker:
  - `admin_finance.dart:680`
  - `quotation/quotation_new_flow.dart:139`
  - `admin_dashboard.dart:401` and `:440`
  - `admin_finance_saas.dart:32`
  - `admin_screen.dart:557` and `:687`
- Rule 2 by grep: 9 `AppType.h2()` lines. Six have `.copyWith(fontSize: …)`: `admin_hotel_desk.dart:2173`, `admin_reconcile.dart:87`, `admin_journal.dart:181` and `:203`, `widgets/admin_ui.dart:78`, `booking_detail.dart:140`. Three carry the marker: `admin_dashboard.dart:409` and `:447`, `admin_screen.dart:697`.
- Ran once: exit 0, output `density check: 7 wide-padded surface(s), all 7 acknowledged; section titles at h2Page`.

**What this means for batch 0.1.**
- If the redesign integration branch is cut from this branch, the density item is already met and needs no new change.
- If it is cut from `main`, `f99db3c` must be cherry-picked.
- PLAN.md 6.1 says batches merge into "a redesign integration branch, never into `main`" (`PLAN.md:1198`) but does not say which base that branch is cut from. **Not determined.**

## 2. The unused design classes

Definitions and every reference in `lib/`, `test/` and `tool/` (`grep -w`). Outside `docs/`, no other file in the repo mentions these names: `functions/`, `server/`, `web/` and `.github/` have none.

| Class | Defined at | Users in code | Lines a deletion removes |
|---|---|---|---|
| `AdminColors` | `lib/features/admin/design/admin_tokens.dart:20-82` (doc :19) | only `AdminType` in the same file (`:131-174`) | 19-82 |
| `AdminSpacing` | `admin_tokens.dart:85-100` (doc :84) | none | 84-100 |
| `AdminRadius` | `admin_tokens.dart:103-110` (doc :102) | none | 102-110 |
| `AdminShadow` | `admin_tokens.dart:113-123` (doc :112) | none | 112-123 |
| `AdminType` | `admin_tokens.dart:128-186` (doc :125-127) | none | 125-186 |
| `ResponsivePage` | `lib/features/admin/widgets/admin_responsive.dart:154-182` (doc :148-153) | none | 148-182 |
| `MoneyText` | `admin_responsive.dart:190-216` (doc :184-189) | none | 184-216 |
| `AppMeter` | `lib/features/admin/widgets/admin_ui.dart:189-248` (doc :179-188) | **`test/golden_console_test.dart:124`** `cell: (_, b) => AppMeter(b.done),` | 179-249 |

**Side effects a deletion must handle. Without these, `flutter analyze` is not clean.**
- `analysis_options.yaml:8-22` overrides only `deprecated_member_use`. `deploy.yml:90-91` runs `flutter analyze`, which exits 1 on warnings and infos.

1. **`admin_tokens.dart`: nothing imports it.**
   - The only other mention is a comment at `test/flutter_test_config.dart:19`.
   - Removing the five classes leaves the library doc (`:1-14`), two imports (`:16` material, `:17` google_fonts) and `AdminBreakpoints` (`:188-194`).
   - `AdminBreakpoints` uses no Flutter or google_fonts type, so both imports become unused: two `unused_import` warnings and a red analyzer.
   - Two clean options:
     - (a) delete the whole file. Nothing imports it, and its `AdminBreakpoints` is an unused duplicate of `widgets/admin_responsive.dart:24`. D2 `:782` asks for "one `ConsoleBreakpoints`"; DS1 item 19 / step 0 (`DS1:775`) asks to rename one of the two.
     - (b) also delete `:16-17`.
   - Side notes:
     - GR §2.2 cites `admin_tokens.dart:3-6` as where `typography.dart` is named byte-locked. The brand directive itself stays in `lib/core/design/tokens.dart:13-16`.
     - The comment at `test/flutter_test_config.dart:19` would then name a deleted file. It is a comment only, so the analyzer is not affected.
2. **`admin_responsive.dart`.** The file stays: `booking_reports_panel.dart:28` imports it for `DualPane` (`:118`), and `admin_whatsapp_templates.dart:17` for `AdaptiveRow` (`:186`).
   - Deleting `ResponsivePage` and `MoneyText` leaves two imports unused, which must be deleted too:
     - `import '../../../core/design/console_palette.dart';` (`:19`). Its only use is `cc.textPrimary` at `:212`.
     - `import '../../../core/design/typography.dart';` (`:21`). Its only use is `AppType.body()` at `:210`; `:186` is a doc comment.
   - `:20` (tokens.dart, `AppSpace` at `:51`, `:114`) stays.
   - `isCompact` (`:37`) and `AdminBreakpoints.compact` (`:29`) lose their only user (`ResponsivePage`, `:166`). They are public, so there is no analyzer finding, but they become dead code.
   - The file's header text (`:5-7`, `:11-14`, "tabular money text, and adaptive page padding", "Imports only the three canonical token sources") becomes stale.
3. **`AppMeter`.** Its only user is in the golden-tagged test (`test/golden_console_test.dart:17` `@Tags(['golden'])`). CI excludes that test from running (`deploy.yml:96`), but `flutter analyze` still analyses `test/` (`analysis_options.yaml:16-21` excludes only build/android/ios/web/windows).
   - So deleting `AppMeter` alone gives an analyzer **error** (undefined name) at `test/golden_console_test.dart:124`.
   - Re-pointing that line (for example, drop `cell:` so the column shows its `text:` `'${b.done}%'` at `:123`) changes the three `console-booking-*` golden PNGs, which are local-only.
   - No import in `admin_ui.dart` becomes unused: outside `:179-248` it still uses `AppRadius` 13 times, `cc.` 38 times and `AppType.` 16 times.

**Does any test or rig read these names as text? No.**
- No test, `tool/build` guard or `tool/rules` rig reads any of the eight names, or opens `admin_tokens.dart`, `admin_responsive.dart` or `admin_ui.dart` as text.
- The only hits in test/, tool/, .github/, Dockerfile and deploy.sh are comments: `test/flutter_test_config.dart:19` and `test/console_states_test.dart:32`.
- The density, toolbar, dialog-actions and glyph guards scan the folder in general; they would simply see fewer lines.

**Bundle size.** dart2js tree-shakes unused classes, so I expect no change to `main.dart.js.br` or the console part. This was **not measured**, because there was no build.

**The AppMeter conflict.**
- **PLAN.md** (`:1267`, batch 0.1) says MoneyText, ResponsivePage and the five token classes are deleted. "AppMeter is kept until the batch that re-points test/golden_console_test.dart:124 (a golden test the analyzer still compiles), and is deleted in that same commit". `plan/D3-screens.json:9867` (`batches[0].verify[12]`) says the same.
- **D3 markdown** (`plan/D3-screens-and-batches.md:1028`) and **D2** (`plan/D2-design-system-v2.md:754` "0 each … deleted"; `:782` step 0 "delete … `AppMeter`") delete it in batch 0.1.
- PLAN.md says the plan wins and names the D3 markdown's "AppMeter deletion" as superseded draft text (`:2204`). The correction is C6 in `plan/PLAN-corrections.md:41-43`, and the evidence is repeated at `PLAN.md:2196`.
- **Gap:** no batch in PLAN.md 6.3 or `D3-screens.json` re-points `golden_console_test.dart:124`. The test file appears only at `PLAN.md:1267`, `:2196` and `D3-screens.json:9867`. So under PLAN, AppMeter has no scheduled deletion.
- Batch 56 "Trim" ("Old code is deleted", `PLAN.md:1854-1859`) is the natural home, but it does not name AppMeter. Batch 0.3 restyles `AppTable`, `StatusPill` and `SectionToolbar`, which the same golden test pumps (GR §3.2). It would be the earliest batch that re-renders those goldens anyway.
- The batch needs to be named. Otherwise the batch 0.1 check "AppMeter … deleted in that same commit" has no commit to point to.

## 3. Rule pins (tool/rules)

**Counts.**
- `tool/rules` has **76** `*.test.mjs` rigs (`ls` and `git ls-files` agree).
- 26 of them mention a `.dart` path, 21 read a `lib/` file in code, and **16 read `lib/features/admin/` source as text**: apigates, b2cspeed, bookingvoucher, campaignlead, centrallead, costingprivacy, driveattach, leadsync, migratetab, partymatch, quotedoc, sharing, sheetcreate, vendorhealth, voucherperm, wavariables.
- I also swept every rig for `lib/…dart` literals outside comments, `'lib'` path segments, `readdirSync` and walkers. No rig builds a path or walks `lib/`, so this list is complete.
- `check_sharing.mjs` scans `lib/` only when invoked directly (`check_sharing.mjs:114-116`). `sharing.test.mjs:14` only imports its function.

**`admin_hotel_desk.dart` is read by 12 rigs, not 13.**
- 13 rigs *name* it. `e2e.test.mjs:232` names it in a comment, and e2e imports no `fs` at all.
- The 12 that read it: apigates `:39`, b2cspeed `:112`, bookingvoucher `:262`, centrallead `:276`, costingprivacy `:31-32`, driveattach `:201`/`:209`, migratetab `:226-227`, quotedoc `:212-213`, sharing `:103-104`, sheetcreate `:30-31`, vendorhealth `:30-31`, voucherperm `:30-31`.
- GR item 13 (`GR:27`), `PLAN.md:1267` and `D3-screens-and-batches.md:1028` say 13. GR's own table (`GR:313-325`) lists 12.
- GR's table also lists `sharing.test.mjs` as opening `admin_sheets.dart` (`GR:324`), but that is only a comment (`sharing.test.mjs:58`). The rigs that read `admin_sheets.dart` are apigates (`:40`) and leadsync (`:256`).

**Which `lib/` files the plan touches.**
- Each batch's screen ids come from `D3-screens.json` (`batches[].scope` plus `batches[].also_touches`; screens map one to one to batches, with no mismatches). Each screen id maps to `screens[].where` (`file:line`) in `audit/G01..G14-*.json`. All 369 screens resolve.
- Result: 61 `lib/` files (list in `work/plan-files.json`).
- Only **12** of the 61 are read by any rig. The batch texts also name shared files that no screen is located in (`admin_ui.dart`, `app_table.dart`, `tokens.dart`, `typography.dart`, `app_theme.dart`, `app_router.dart`, `print_language.dart`); **no rig reads any of them**.
- `admin_providers.dart` is in the console folder and read by 2 rigs (22 pins), but `PLAN.md` 7.1 says "`admin_providers.dart` is not touched".

**Pins per file.** All 236 hold on HEAD today; the FIELD_SYNONYMS list was not evaluated. These are source pins only; no rig was run.

| File | In plan (batches) | Rigs | Pins |
|---|---|---|---|
| `lib/features/admin/admin_hotel_desk.dart` | 0.3, 24, 25, 26, 27, 28, 30, 31, 34, S4 | **12**: apigates 13, b2cspeed 4, bookingvoucher 2, centrallead 7, costingprivacy 4, driveattach 3, migratetab 6, quotedoc 2, sharing 4, sheetcreate 20, vendorhealth 45, voucherperm 5 | 115 |
| `lib/features/admin/admin_sheets.dart` | 54, S5 | 2: apigates 4, leadsync 6 | 10 |
| `lib/features/admin/admin_marketing.dart` | 48, 49, S2 | 2: b2cspeed 3, campaignlead 3 | 6 |
| `lib/features/admin/admin_finance.dart` | 0.2, 35, 36, 38, 39, 40, 41, S3 | 1: partymatch 13 | 13 |
| `lib/features/admin/admin_leads.dart` | 0.2, 0.3, 14, 15, S2 | 1: b2cspeed 11 | 11 |
| `lib/features/admin/admin_invoices.dart` | 0.3, 16, 17, S3 | 1: b2cspeed 9 | 9 |
| `lib/features/procurement/new_request_dialog.dart` | 0.2, 29 | 1: centrallead 6 | 6 |
| `lib/features/admin/admin_dashboard.dart` | 8, 9, 10, 12, S5 (and 0.2 by name) | 1: b2cspeed 2 | 2 |
| `lib/features/admin/admin_finance_saas.dart` | 36, 40, 41, S3 | 1: partymatch 2 | 2 |
| `lib/features/admin/admin_wa_vendor_templates.dart` | 53 | 1: wavariables 2 | 2 |
| `lib/features/admin/booking_detail.dart` | 20, 22, S2 | 1: bookingvoucher 2 | 2 |
| `lib/features/admin/voucher_action.dart` | 2 | 1: bookingvoucher 1 | 1 |
| *`lib/features/admin/admin_providers.dart`* | not touched (PLAN 7.1) | 2: b2cspeed 16, partymatch 6 | 22 |
| *non-console files* (`permissions.dart`, `sheets_sync.dart`, `marketing_page.dart`, `vendor.dart`, `finance_models.dart`, `booking_crm.dart`, `cms_models.dart`, `admin_api.dart`) | outside scope | apigates, leadsync, voucherperm, b2cspeed, campaignlead, vendorhealth, partymatch, bookingvoucher | 35 |

In-plan total: **179 pins on 12 files**. Five more rigs read other `lib/` files outside the plan's scope, and their pins are not in the JSON: guidesections (`guides_data.dart`), leadsheet (`sheets_sync.dart`, `admin_api.dart`), notifyevents (`notify_events.dart`), phone (`hotel_request.dart`, `service_request.dart`, `booking_screen.dart`) and server (`hotel_request.dart`). b2cspeed also reads 10 public-site files, and those pins are not extracted either.

**Where the desk pins land (approximate).** Each pin's current match line was mapped to the nearest screen anchor above it (G05/G06/G07 `where`).
- By batch: 30 Suppliers: 46; 34: 12; 25: 11; S4: 11; 26: 7; 24: 3; 28: 2; 27: 1; not located: 33 (mostly in-slice or negative pins).
- Batch 30 (the vendor dialog, `class _VendorDialogState` at `admin_hotel_desk.dart:6283`) carries most of vendorhealth, sheetcreate and apigates section 5.

**The fragile kinds of pin.** These matter more than plain wording.
- **Crash anchors.** The rig does `.exec(…)[0]`, so a missing match throws TypeError and the whole rig stops:
  - `Future<void> _createSheet() async {…\n  }` (sheetcreate `:73`; today at desk `:7021`)
  - `Future<void> _rememberVerify(…\n  }` (vendorhealth `:80`; desk `:6824`)
  - `Future<String?> partyIdFor(…\n  }` (partymatch `:96`; in `admin_providers.dart`)

  All of them, and `_syncTabs`/`_verifyLayout` (sheetcreate `:123`, vendorhealth `:67`), require the method to close with `}` at **two-space indent**. Moving them into another class or nesting level breaks the rig. `_confirmDeleteRequest` must stay a **top-level** function, closing `}` in column 0 (b2cspeed `:113`; desk `:3757`).
- **Slices.**
  - apigates section 5 reads only from `class _VendorDialogState` to end of file (`:164`). The gateway buttons must stay below that class in the same file.
  - voucherperm reads from `Widget _voucherRow(HotelRequest r)` (desk `:4315`) to the first `\n  }`. It needs `staffCan(me, 'vouchers.issue')`, `staffCan(me, 'procurement.manage')` and `issued.isNotEmpty ||`.
  - The **set** of `staffCan(me, '…')` permissions in that block must equal the quoted permissions in the server route `/admin/voucher/:id` (today both are `procurement.manage` and `vouchers.issue`; voucherperm `:102-109`). Adding a third check inside `_voucherRow` breaks it.
  - campaignlead reads 2,600 characters from the first `doc('saudi-promo-tickets')` (`admin_marketing.dart:566`). Today 2,184 are used (slack 416).
- **Exact counts.**
  - `_gwBusy || !_canUseGateway ? null :` at least 10 times. **Today exactly 10, no slack** (apigates `:170`).
  - `onPressed: _gwBusy ? null :` must not appear at all (`:170`).
  - `_otpBusy || !_canUseGateway ? null :` exactly 2 times (`:173`).
  - `showVoucherDialog(… VoucherType.sale, …)` exactly 6 times in `admin_finance_saas.dart`, each with `partyType: 'customer'` (partymatch `:131-134`).
  - `_gwBegin('[A-Z]` at least 5 times (vendorhealth `:122`; today 7).
  - `.timeout(const Duration((seconds|minutes): N))` at least 2 times (migratetab `:243`; today 12).
  - Replacing the vendor dialog's ten ternaries with a shared button helper breaks apigates.
- **Forbidden strings.** 14 negative pins, for example:
  - `/'apply': false/` (migratetab `:237`)
  - `/on VoucherNotReady catch/` (desk and booking_detail)
  - `/B2B agent billing/` (invoices)
  - `/Route \(From → To\): Lahore → Jeddah/` (WA vendor templates)
  - `'Agents', () => const FinPartiesScreen(type: 'agent')` (dashboard)
  - the old `DropdownButtonFormField<String>(\n initialValue: _partyId` and one-day `lastDate` (finance)

  Full list in `work/fragile.md`.
- **Bounded windows** (`[\s\S]{0,N}`), with characters used today out of the allowed window:
  - `admin_finance.dart`: `if (sel != null && t != sel)` … `_partyId = null`, 46/80 (partymatch `:114`)
  - costingprivacy parent update 43/120 (`:59`)
  - `canReach(ref, 'crm.edit')` … `Booking Data` and `'crm.edit')` … `Central Leads`, 212/300 (apigates `:145`, `:147`; desk `:2251`, `:2238`)
  - `_gwBusy ? Row(` … `CircularProgressIndicator`, 172/300 (vendorhealth `:125`)
  - `_can('procurement.manage')` … `'action': 'emailQuote'`, 501/900 (apigates `:156`)

  Wrapping one of these buttons in a new component with more parameters between the permission check and the label can push it past the window. Each pin's numbers are in the JSON (`window`).
- **Format-sensitive regexes** (they encode a line break or indentation): `_gwStatusStrip(),\n Flexible(\n child: SingleChildScrollView` (vendorhealth `:145`), `_gwTicker?.cancel();\n _name.dispose()` (`:156`), `_searchDebounce?.cancel();\n super.dispose()` (b2cspeed `:59`), `void _newDocument(BuildContext context) {\n showInvoiceEditor(context, ref, partyType: 'b2c');` (`:271`), `CampaignRouting(…).toMap(),\n SetOptions(merge: true))` (campaignlead `:299`), and the `toMap() => {\n        'serviceKey'` anchor (campaignlead `:276-278`, exactly 8 spaces). A `dart format` reflow can break them.
- **A comment pinned as text:** `HISTORICAL agent vouchers keep\n// rendering` in `admin_dashboard.dart:181-182` (b2cspeed `:266`). Batch 10 rewrites the sidebar table in this file and must keep the comment.
- **Widget types pinned:**
  - `CircularProgressIndicator` inside the `_gwBusy ? Row(` strip (vendorhealth `:125`). It clashes with a "skeletons, not spinners" sweep.
  - `InteractiveViewer` (centrallead `:283`), `SelectableText(_gwResult` (`:131`, `:160` with `maxHeight: 170`), `Autocomplete<Party>` (partymatch `:106`), `Timer.periodic(const Duration(seconds: 1)` (`:154`), `tooltip: 'Delete',` (b2cspeed `:330`), `label: 'Delete',` and `confirms: false,` (`:84`, `:93`).
- **Order checks that pass vacuously** when the first string disappears (`-1 < n`):
  - b2cspeed `:122` (`collection('documents')` before `batch.commit()`)
  - vendorhealth `:149` (`_gwStatusStrip(),` before `Supplies which services?`; it *fails* if the second string is reworded)
  - leadsync `:258` (`serverSyncConnection(c.id)` before `.syncConnection(c)`)
  - b2cspeed `:77` (in admin_providers)
- **Weak pin:** centrallead `:283` `/base64Decode/` is satisfied by the import on `admin_hotel_desk.dart:1` alone.
- **Copy the redesign must keep word for word,** or re-point the rig in the same commit (PLAN.md 7.1):
  - "Booking Data", "Central Leads", "Diagnostics", "Need booking", "Payment received", "Procurement · Manage permission"
  - "Send test row", "Everything submitted", "'Vendor sheet privacy'", "PUBLIC LINK on", "Make private", "ORPHAN"
  - "SYNC FAILING", "press again; the seconds above are still counting", "up to two minutes", "${_gwSeconds}s elapsed", "still counting", "no result recorded"
  - "Plan migration (dry run)", "DRY RUN — nothing was changed", "STILL RUNNING after seven minutes", "this is the browser giving up, NOT the script failing"
  - "Create sheet FAILED", "NOT shared", "before pressing again", "Sync failed: $msg"
  - "Load older leads", "passport / CNIC", "needs the Super Admin account", "you are signed in as $who"
  - "receivables and revenue go back", "its receipt is a separate", "B2B — Travel Agent", "is not a number"
  - "VERIFIED fact, not a saved form", "'connected'", "'never synced'", "'sync error'"
  - "Lead source", "Campaign (optional)", "'Lead destination'", "Register only"

**Keep-list cross-check.** Many of these pins are already keep items (KP-067, -068, -069, -074, -075, -079, -080, -085, -086, -089, -090, -098, -099, -111, -116, -118, -128, -148, -151, -155). Three rigs are not cited:
- **KP-091** says "no test", but `sheetcreate.test.mjs:73-94` pins exactly that behaviour (`'sheetId': id` before `reshareVendorSheet`, `_sheetId.text = id;`).
- **KP-131** cites only `rules.test.mjs:381`. `campaignlead.test.mjs:291-299` and `b2cspeed.test.mjs:177-181` also pin it.
- **KP-062** does not cite `voucherperm.test.mjs:87-109` (the permission pair and `issued.isNotEmpty ||`).

**Which rigs need the emulator.** Of the 16 console-reading rigs, only **costingprivacy** needs the Firestore emulator (`initializeTestEnvironment`; project `mavensfly-costing-test`, `:83`). The other 15 are pure source checks or local sandboxes. Seven of the 76 rigs use the emulator directly: bookingdocs, costingprivacy, quotationnative5, quotationnumber, rules, server and voucherroute.
- partymatch imports `server/triggers.js` and leadsync requires `server/sheets-import.js`, so those two need `server/node_modules` (NODE_PATH).
- So a per-batch pre-check of the 15 is cheap: `node tool/rules/<rig>.test.mjs`, given the npm dependencies.

### The table: file -> rig -> required string (in-plan files)

**lib/features/admin/admin_hotel_desk.dart** — 12 rig(s), 115 pins; touched by batches 0.3, 24, 25, 26, 27, 28, 30, 31, 34, S4

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| apigates.test.mjs | `/sheets\.fetchRows\(SheetConnection\(/` L309 [:125]<br>`/canReach\(ref, 'crm\.edit'\)[\s\S]{0,300}?Booking Data/` L2251 (window 212/300) [:145]<br>`/'crm\.edit'\)[\s\S]{0,300}?Central Leads/` L2238 (window 212/300) [:147]<br>`/canReach\(ref, 'procurement\.manage'\)[\s\S]{0,400}?Diagnostics/` L2218 (window 79/400) [:149]<br>`/_can\('procurement\.manage'\)[\s\S]{0,400}?Need booking/` L4110 (window 221/400) [:153]<br>`/_can\('procurement\.manage'\)[\s\S]{0,700}?Payment received/` L4132 (window 213/700) [:154]<br>`/_can\('procurement\.manage'\)[\s\S]{0,900}?'action': 'emailQuote'/` L4996 (window 501/900) [:156]<br>ANCHOR `class _VendorDialogState` L6283 [:164]<br>in slice: `/_canUseGateway => canReach\(ref, 'procurement\.manage'\)/` L6289 [:166]<br>COUNT >= 10: `/_gwBusy \\|\\| !_canUseGateway \? null :/g` L7650 [:170]<br>COUNT == 0 (forbidden): `/onPressed: _gwBusy \? null :/g` [:170]<br>COUNT == 2 exactly: `/_otpBusy \\|\\| !_canUseGateway \? null :/g` L7489 [:173]<br>in slice: `/Procurement · Manage permission/` [:175] |
| b2cspeed.test.mjs | `/Future<void> _confirmDeleteRequest\([\s\S]*?\n\}/` L3757 [:113]<br>in slice: `/collection\('hotelRequests'\)\s*\n?\s*\.doc\(r\.id\)\s*\n?\s*\.collection\('documents'\)/` [:117]<br>ORDER `indexOf("collection('documents')") < indexOf('batch.commit()')` [:122]<br>in slice: `/you are signed in as \$who/` L3819 [:124] |
| bookingvoucher.test.mjs | `/issueAndOpenVoucher\(/` L4375 [:266]<br>NOT `/on VoucherNotReady catch/` [:267] |
| centrallead.test.mjs | `/_showCentralLeads/` L599 [:278]<br>`/Send test row/` L734 [:278]<br>`/_showFullSubmission/` L3566 [:280]<br>`/Everything submitted/` L3671 [:280]<br>`/_documentTile/` L3686 [:281]<br>`/InteractiveViewer/` L3740 [:283]<br>`/base64Decode/` L1 [:283] |
| costingprivacy.test.mjs | `/\.collection\('private'\)\s*\n?\s*\.doc\('costing'\)[\s\S]{0,300}?'costPkr'/` L5215 (window 58/300) [:53]<br>`/\.doc\('costing'\)[\s\S]{0,400}?'marginPkr'/` L5216 (window 109/400) [:57]<br>`/\.doc\(r\.id\)\s*\n?\s*\.update\(\{\s*\n?\s*'sellingPkr'[\s\S]{0,120}?\}\)/` L5225 (window 43/120) [:59]<br>NOT in slice: `/costPkr\|marginPkr\|marginSource/` [:63] |
| driveattach.test.mjs | `/'floating-image'/` L4791 [:208]<br>`/FLOATING over/` L4798 [:209]<br>`/q\.extractNote/` L5406 [:211] |
| migratetab.test.mjs | `/'action': 'planMigration',[\s\S]{0,200}'services': _tabsForServices\(\)/` L6638 (window 43/200) [:234]<br>NOT `/'apply': false/` [:237]<br>`/'action': 'planMigration',[\s\S]{0,300}\.timeout\(const Duration\(minutes: \d\)\)/` L6638 (window 83/300) [:240]<br>COUNT >= 2: `/\.timeout\(const Duration\((seconds\|minutes): \d+\)\)/g` L978 [:243]<br>`/STILL RUNNING after seven minutes/` L6774 [:246]<br>`/this is the browser giving up, NOT the script failing/` L6775 [:248] |
| quotedoc.test.mjs | `/confirmedRatePkr: rate,/` L4090 [:221]<br>`/'sellingPkr': confirmedRatePkr,/` L260 [:222] |
| sharing.test.mjs | `/'Vendor sheet privacy'/` L1425 [:114]<br>`/PUBLIC LINK on/` L1431 [:114]<br>`/\['public'\] != false/` L1422 [:116]<br>`/Make private/` L1433 [:130] |
| sheetcreate.test.mjs | `/Future<void> _createSheet\(\) async \{[\s\S]*?\n  \}/` L7021 [:73]<br>ORDER `indexOf("'sheetId': id") !== -1 && indexOf('reshareVendorSheet') !== -1 && persist < share` [:77]<br>in slice: `/_sheetId\.text = id;/` [:81]<br>in slice: `/if \(id\.isEmpty\)/` [:84]<br>in slice: `/timeout\(const Duration\(seconds: 10\)\)/` [:86]<br>in slice: `/NOT shared/` L7118 [:88]<br>in slice: `/_gwResult = 'Create sheet FAILED/` L7134 [:90]<br>in slice: `/before pressing again/` L7136 [:92]<br>in slice: `/orphans/ OR /duplicatesInFolder/` [:94]<br>`/ORPHAN/` L1450 [:109]<br>`/\$\{o\['name'\]\}\s*\$\{o\['id'\]\}/ OR /o\['id'\]/` L1454 [:111]<br>`/Future<void> _createSheet\([^)]*\) async \{[\s\S]*?\n  \}/` L7021 [:125]<br>in slice: `/_gwResult =/` [:127]<br>in slice: `/finally \{/` [:129]<br>`/Future<void> _syncTabs\([^)]*\) async \{[\s\S]*?\n  \}/` L6732 [:125]<br>in slice: `/_gwResult =/` [:127]<br>in slice: `/finally \{/` [:129]<br>`/Future<void> _verifyLayout\([^)]*\) async \{[\s\S]*?\n  \}/` L6850 [:125]<br>in slice: `/_gwResult =/` [:127]<br>in slice: `/finally \{/` [:129] |
| vendorhealth.test.mjs | `/bool _enabledTouched = false;/` L6329 [:43]<br>`/_enabledTouched = true;/` L7585 [:45]<br>`/if \(widget\.existing != null && !_enabledTouched\) \{\s*\n?\s*doc\.remove\('enabled'\);/` L6506 [:47]<br>`/final doc = vendor\.toMap\(\);[\s\S]{0,1200}?saveDoc\(/` L6500 (window 727/1200) [:55]<br>`/Future<void> _syncTabs\([^)]*\) async \{[\s\S]*?\n  \}/` L6732 [:69]<br>in slice: `/_rememberVerify\(false,/` [:71]<br>NOT in slice: `/'enabled'/ and /_enabled\b/` [:73]<br>in slice: `/Sync failed: \$msg/` [:76]<br>`/Future<void> _rememberVerify\([\s\S]*?\n  \}/` L6824 [:80]<br>in slice: `/'syncHealthy': ok/` L6838 [:81]<br>in slice: `/'lastSyncError'/` [:82]<br>in slice: `/'lastTabSyncAt'/` [:83]<br>in slice: `/SetOptions\(merge: true\)/` [:88]<br>NOT in slice: `/'enabled'/ and /'includeInFanout'/` [:85]<br>`/SYNC FAILING/` L1309 [:100]<br>`/message: v\.lastSyncError\.isEmpty/` L5715 [:102]<br>`/pull \$\{_dt\(v\.lastSyncAt\)\}/` L5730 [:114]<br>`/tabs \$\{_dt\(v\.lastTabSyncAt\)\}/` L5731 [:115]<br>`/String _gwOperation = ''/` L6343 [:120]<br>`/_gwBusy\s*\n?\s*\? Row\([\s\S]{0,300}CircularProgressIndicator/` L7253 (window 172/300) [:125]<br>`/press again; the seconds above are still counting/` L7265 [:127]<br>`/up to two minutes/` L7264 [:129]<br>`/SelectableText\(_gwResult/` L7286 [:131]<br>`/_gwStatusStrip\(\),\s*\n\s*Flexible\(\s*\n\s*child: SingleChildScrollView/` L7323 [:145]<br>`/\$\{_gwSeconds\}s elapsed/` L7263 [:151]<br>`/Timer\.periodic\(const Duration\(seconds: 1\)/` L6422 [:154]<br>`/_gwTicker\?\.cancel\(\);\s*\n\s*_name\.dispose\(\)/` L6395 [:156]<br>`/still counting/` L7265 [:158]<br>`/maxHeight: 170[\s\S]{0,400}SelectableText\(_gwResult/` L7282 (window 210/400) [:160]<br>`/'lastGatewayAttemptAt': FieldValue\.serverTimestamp\(\)/` L6434 [:169]<br>`/'lastGatewayAction': operation/` L6435 [:171]<br>`/\.catchError\(\(_\) \{\}\)/` L427 [:173]<br>`/String _unfinishedGateway\(Vendor v\)/` L7848 [:176]<br>`/no result recorded/` L7860 [:177]<br>`/if \(done != null && !done\.isBefore\(started\)\) return '';/` L7852 [:179]<br>`/Duration\(hours: 6\)/` L7854 [:181]<br>`/Plan migration \(dry run\)/` L7223 [:200]<br>`/'action': 'planMigration'/` L6638 [:202]<br>`/DRY RUN — nothing was changed/` L6672 [:203]<br>`/disabled > 0 \? ' · \$disabled disabled'/` L1248 [:217]<br>NOT `/where\(\(v\) => v\.syncHealthy\)/ and /syncHealthy == true\)/` [:106]<br>COUNT >= 5: `/_gwBegin\('[A-Z]/g` L6626 [:122]<br>ORDER `indexOf('_gwStatusStrip(),') < indexOf('Supplies which services?')` [:149]<br>`/event'\s*\n?\s*'\$\{covered\.length == 1/ OR /covered\.join\(', '\)/` L1243 [:208]<br>NOT `/'\$newReq live for new requests'/ and /\$newReq live for new/` [:213] |
| voucherperm.test.mjs | ANCHOR `Widget _voucherRow(HotelRequest r)` L4315 [:85]<br>in slice: `/staffCan\(me, 'vouchers\.issue'\)/` L4342 [:88]<br>in slice: `/staffCan\(me, 'procurement\.manage'\)/` L4343 [:91]<br>in slice: `/issued\.isNotEmpty \\|\\|/` L4341 [:98]<br>SET `sorted staffCan(me, '<perm>') in the _voucherRow block == sorted quoted perms in server/app.js route /admin/voucher/:id` [:106] |

**lib/features/admin/admin_marketing.dart** — 2 rig(s), 6 pins; touched by batches 48, 49, S2

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| b2cspeed.test.mjs | `/doc\('_index'\)/` L543 [:178]<br>`/FieldValue\.arrayUnion\(\[slug\]\)/` L544 [:179]<br>`/d\.id != '_index'/` L60 [:181] |
| campaignlead.test.mjs | ANCHOR `doc('saudi-promo-tickets')` L566 [:292]<br>in slice: `/collection\('campaignRouting'\)\.doc\('saudi-promo-tickets'\)/` L602 [:294]<br>in slice: `/CampaignRouting\([\s\S]{0,200}\)\.toMap\(\),\s*\n\s*SetOptions\(merge: true\)\)/` L603 (window 2184/2600) [:299] |

**lib/features/admin/admin_sheets.dart** — 2 rig(s), 10 pins; touched by batches 54, S5

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| apigates.test.mjs | `/_canSync[\s\S]{0,400}?'crm\.edit'/ OR /'crm\.edit'[\s\S]{0,400}?_canSync/` L44 [:86]<br>`/_canSync[\s\S]{0,400}?'sheets\.sync'/ OR /'sheets\.sync'[\s\S]{0,400}?_canSync/` L44 [:86]<br>`/_canSync[\s\S]{0,400}?'sheets\.manage'/ OR /'sheets\.manage'[\s\S]{0,400}?_canSync/` L44 [:86]<br>`/_canManage =>[\s\S]{0,160}?'sheets\.manage'/` L53 (window 52/160) [:92] |
| leadsync.test.mjs | ORDER `indexOf('serverSyncConnection(c.id)') < indexOf('.syncConnection(c)')` [:258]<br>`/_testConnection\(c\)/` L351 [:261]<br>`/'connected'/` L325 [:263]<br>`/'never synced'/` L323 [:263]<br>`/'sync error'/` L321 [:263]<br>`/VERIFIED fact, not a saved form/` L318 [:266] |

**lib/features/admin/admin_dashboard.dart** — 1 rig(s), 2 pins; touched by batches 10, 12, 8, 9, S5

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| b2cspeed.test.mjs | NOT `/'Agents',\s*\n\s*\(\) => const FinPartiesScreen\(type: 'agent'\)/` [:263]<br>`/HISTORICAL agent vouchers keep\s*\n\s*\/\/ rendering/` L181 [:266] |

**lib/features/admin/admin_finance_saas.dart** — 1 rig(s), 2 pins; touched by batches 36, 40, 41, S3

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| partymatch.test.mjs | COUNT == 6 exactly: `/showVoucherDialog\([^;]*?VoucherType\.sale,[^;]*?\)/gs` L75 [:131]<br>in slice: `/partyType: 'customer'/` [:134] |

**lib/features/admin/admin_finance.dart** — 1 rig(s), 13 pins; touched by batches 0.2, 35, 36, 38, 39, 40, 41, S3

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| partymatch.test.mjs | `/Autocomplete<Party>/` L979 [:106]<br>`/p\.nameKey\.contains\(q\)/` L996 [:107]<br>`/p\.phoneKey\.contains\(digits\)/` L998 [:109]<br>`/if \(sel != null && t != sel\)[\s\S]{0,80}_partyId = null/` L1031 (window 46/80) [:114]<br>`/Future<String\?> showPartyDialog/` L1832 [:119]<br>`/return showDialog<String>\(/` L1844 [:120]<br>`/Navigator\.pop\(context, id\)/` L1955 [:121]<br>`/final id = await showPartyDialog\([\s\S]{0,400}_partyId = id/` L1079 (window 224/400) [:125]<br>`/lastDate: DateTime\(DateTime\.now\(\)\.year \+ 2\)/` L959 [:142]<br>`/double\.tryParse\(typed\)\?\.round\(\)/` L1389 [:145]<br>`/is not a number/` L1394 [:148]<br>NOT `/DropdownButtonFormField<String>\(\s*\n\s*initialValue: _partyId/` [:111]<br>NOT `/lastDate: DateTime\.now\(\)\.add\(const Duration\(days: 1\)\),\s*\n\s*\)/` [:141] |

**lib/features/admin/admin_invoices.dart** — 1 rig(s), 9 pins; touched by batches 0.3, 16, 17, S3

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| b2cspeed.test.mjs | `/void _newDocument\(BuildContext context\) \{\s*\n\s*showInvoiceEditor\(context, ref, partyType: 'b2c'\);/` L444 [:271]<br>`/isB2b \? 'B2B — Travel Agent' : 'B2C — Customer'/` L596 [:274]<br>`/tooltip: 'Delete',/` L289 [:330]<br>`/_confirmDeleteDoc\(context, d\)/` L293 [:331]<br>`/receivables and revenue go back/` L351 [:333]<br>`/its receipt is a separate/` L357 [:335]<br>`/needs the Super Admin account/` [:339]<br>`/you are signed in as \$who/` [:341]<br>NOT `/B2B agent billing/` [:343] |

**lib/features/admin/admin_leads.dart** — 1 rig(s), 11 pins; touched by batches 0.2, 0.3, 14, 15, S2

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| b2cspeed.test.mjs | `/Load older leads/` L416 [:53]<br>`/all\.length >= ref\.watch\(leadsWindowProvider\)/` L363 [:54]<br>`/_searchDebounce = Timer\(const Duration\(milliseconds: 250\)/` L702 [:57]<br>`/_searchDebounce\?\.cancel\(\);\s*\n\s*super\.dispose\(\)/` L209 [:59]<br>`/label: 'Delete',/` L600 [:84]<br>`/_confirmDeleteLeads\(context, leads\)/` L610 [:90]<br>`/confirms: false,/` L608 [:93]<br>`/inquir\$\{inquiries == 1 \? 'y' : 'ies'\}/` L452 [:95]<br>`/passport \/ CNIC/` L464 [:97]<br>`/needs the Super Admin account/` [:101]<br>`/you are signed in as \$who/` [:104] |

**lib/features/admin/admin_wa_vendor_templates.dart** — 1 rig(s), 2 pins; touched by batches 53

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| wavariables.test.mjs | NOT `/Route \(From → To\): Lahore → Jeddah/` [:203]<br>`/'service': _testService/` L95 [:205] |

**lib/features/admin/booking_detail.dart** — 1 rig(s), 2 pins; touched by batches 20, 22, S2

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| bookingvoucher.test.mjs | `/issueAndOpenVoucher\(/` L379 [:266]<br>NOT `/on VoucherNotReady catch/` [:267] |

**lib/features/admin/voucher_action.dart** — 1 rig(s), 1 pins; touched by batches 2

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| bookingvoucher.test.mjs | `/VoucherNotReady/` L41 [:260] |

**lib/features/procurement/new_request_dialog.dart** — 1 rig(s), 6 pins; touched by batches 0.2, 29

| Rig | Required from this file (verbatim; Lnnn = where it matches today; [:nn] = rig line) |
|---|---|
| centrallead.test.mjs | `/_customerName/` L51 [:287]<br>`/Lead source/` L332 [:287]<br>`/Campaign \(optional\)/` L290 [:288]<br>`/'Lead destination'/` L349 [:290]<br>`/Register only/` L356 [:290]<br>`/'routing': \{'vendors': _destination\}/` L176 [:292] |

## 4. How the GitHub pipeline runs the rigs (`.github/workflows/deploy.yml`)

**Triggers and order.**
- Triggers: `push` to `main`/`master` (`:23-27`), `pull_request` to `main`/`master` (`:37-40`), and `workflow_dispatch` (`:41`). Runs on `ubuntu-latest` (`:49`), with `concurrency: firebase-deploy`, `cancel-in-progress: false` (`:43-45`).
- Steps run in order and stop at the first failure:
  1. analyze (`:90-91`)
  2. tests (`:93-96`)
  3. five guards (`:111-117`)
  4. routes parity (`:127`) and SPA fallback (`:136`)
  5. build (`:138-145`)
  6. **Node 20** via `actions/setup-node@v5` (`:147-149`)
  7. bundle size (`:161-164`) and API smoke (`:172-173`)
  8. glossary (`:181`), indexes (`:196`), sharing (`:205`), intake (`:214`), vouchers (`:225`), deadfields (`:235`), dialog actions (`:244`), **density (`:246-247`)**, campaign fields (`:258`), owner docs (`:274`)
  9. `npm install -g firebase-tools` (`:276-277`, **version not pinned**)
  10. **JDK 21** Temurin via `actions/setup-java@v4` (`:286-290`)
  11. **rigs (`:313-321`)**
  12. then the deploys (`:325+`)
- Because density fails first on `main`, CI has not reached the rigs there recently (BL: the latest three runs stop at density, the two before at toolbars). When they last ran in CI is **not determined** from the repo.

**The rigs step, exactly** (`deploy.yml:313-321`):
```yaml
- name: Every rig under tool/rules, against the Firestore emulator
  env:
    NODE_PATH: ${{ github.workspace }}/server/node_modules
  run: |
    (cd tool/rules && npm ci --no-audit --no-fund --silent)
    (cd server && npm ci --no-audit --no-fund --silent)
    firebase emulators:exec --only firestore \
      --project mavensfly-rules-test \
      "cd tool/rules && node --test --test-concurrency=1 *.test.mjs"
```

**Emulator settings and dependencies.**
- From `firebase.json`: Firestore on `127.0.0.1:8080`; Auth defined on `127.0.0.1:9099` but not started (`--only firestore`); UI disabled; `singleProjectMode: true`. No `.firebaserc`, no `--import`.
- Each emulator rig picks its own project id and clears it first (`tool/rules/fresh.mjs:20-25`, `:47-58`), using `FIRESTORE_EMULATOR_HOST`, which `emulators:exec` sets.
- Lockfiles: `tool/rules` has `@firebase/rules-unit-testing` 4.0.1 and `firebase` 11.10.0; `server` has `firebase-admin` 12.7.0, `pdfkit` 0.17.2 and `express` 4.22.2, with `engines.node >=20`. `server/Dockerfile:12,17` uses `node:20-alpine`.
- Note: the five guards, routes parity and SPA fallback (`:111-136`) run **before** `setup-node`, on the runner image's own Node, whose version the workflow does not pin.

**To mirror it locally for the starting-state run** (not executed):
- Node **20** (this machine has only `v22.23.5`, at `/opt/node22/bin/node` and `/usr/local/bin/node`).
- JDK 21 (present: `/usr/lib/jvm/java-21-openjdk-amd64`).
- `firebase-tools` (not installed). The Firestore emulator JAR is not cached (`~/.cache/firebase/emulators` is absent). Its download host `storage.googleapis.com` is reachable through the proxy (one `curl -sI`: CONNECT 200, then a GCS 404 for the bare folder).
- `npm ci` in `tool/rules` and `server` (no `node_modules` in either today).
- `NODE_PATH=$PWD/server/node_modules`, and the same `firebase emulators:exec …` line, from the repo root.

**Safety notes for that run.**
- The project id is `mavensfly-rules-test`, not the live `mavensfly`. Run with no `firebase login`, `FIREBASE_TOKEN` or `GOOGLE_APPLICATION_CREDENTIALS`.
- **Never use `workflow_dispatch`** to get a CI run. The deploy steps are gated only by `github.event_name != 'pull_request'` (`:54`, `:326`, `:339`, `:352`, `:419`, `:462`). A manual dispatch on *any* branch would therefore deploy Hosting and publish `firestore.rules` to project `mavensfly` (`:351-411`).
- A pull request to `main` would run every check, including the rigs, without deploying. But it needs a push, which this work forbids.
- Every rig `fetch` I found targets `127.0.0.1` or a local sandbox. `server.test.mjs:324` calls the local server's `/healthz/net`. **I could not determine what that endpoint probes:** a read of the server source was refused by a privacy filter, and I did not retry. Blocking outbound network during the run, except the npm registry and the one-time JAR download, would remove the doubt.
- `newsprerender.test.mjs:36` uses `https://mavensflytravel.com` only as a base-URL string; it does not fetch it.

**PLAN.md is wrong on triggers.** `PLAN.md:2195` says the workflow "triggers only on pushes to `main` and `master`". It also runs on pull requests to them and on manual dispatch (`deploy.yml:37-41`). GR §1.0 has this right.

## 5. The other pipeline checks (D3 2.0 item 4)

All ten exist under `tool/build/`. None runs in the Dockerfile. `deploy.sh:24` runs every `tool/build/check_*.mjs` in a loop, so it covers all ten.

| Check | File (lines) | deploy.yml step (line): command |
|---|---|---|
| check_density | `tool/build/check_density.mjs` (116) | "The console stays dense" (`:246-247`): `node tool/build/check_density.mjs` |
| check_dialog_actions | `check_dialog_actions.mjs` (95) | "No dialog puts a Flex child where there is no Flex" (`:243-244`) |
| check_glossary | `check_glossary.mjs` (60) | "Glossary covers every status the backend writes" (`:180-181`) |
| check_vouchers | `check_vouchers.mjs` (142) | "Every companion voucher can retract itself" (`:224-225`) |
| check_deadfields | `check_deadfields.mjs` (164) | "No stored field is read by nothing in silence" (`:234-235`) |
| check_owner_docs | `check_owner_docs.mjs` (240) | "The owner's instructions match the app" (`:273-274`) |
| check_campaign_fields | `check_campaign_fields.mjs` (169) | "Every campaign form field reaches somebody" (`:257-258`) |
| check_sharing | `check_sharing.mjs` (142) | "No copy tells anyone to publish a sheet" (`:204-205`) |
| check_intake | `check_intake.mjs` (364) | "Intake fields, vendor columns and sheet headers agree" (`:213-214`) |
| check_indexes | `check_indexes.mjs` (407) | "Composite queries have declared indexes" (`:195-196`) |

Every command has the form `node tool/build/<name>.mjs`.
- The pipeline also runs `sh tool/build/smoke_server.sh` ("API smoke test", `:172-173`), between the bundle-size and glossary steps. It is not in D3's item 4 list, and BL skipped it on purpose (server code). It still runs before the rigs in CI.
- The `Dockerfile:230` hit for `check_spa_fallback` is a comment; the Dockerfile runs the `.sh` variant.
- D3 2.0 item 4 (`D3-screens-and-batches.md:933`) says "the 16 `tool/rules/*.test.mjs` rigs". PLAN 6.1 check 4 (`PLAN.md:1204`) corrects this to all 76. Batch 0.1's starting-state run should follow PLAN.

## What I could not determine

- The current remote `main` content and its CI history. This clone's `main`/`origin/main` refs are stale, and I did not fetch.
- Which base the redesign integration branch is cut from, and so whether `f99db3c` must be cherry-picked.
- Whether `singleProjectMode: true` makes the emulator warn or refuse when rigs use their own project ids. firebase-tools is not installed here, so its source could not be read.
- Whether Node 22 (local) and Node 20 (CI) give the same rig outcomes.
- Which firebase-tools version CI last used.
- What `/healthz/net` probes (read refused).
- The starting state of the rigs' runtime and emulator parts. Only the source-text pins were evaluated, and all hold.
