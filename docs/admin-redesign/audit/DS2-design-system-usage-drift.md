# DS2 — Design-system usage and drift across the admin console

Scope: all 84 Dart files under `lib/features/admin/` plus `lib/features/procurement/new_request_dialog.dart` and `lib/core/utils/export/import_preview.dart` (86 files, 61,461 lines). Read-only audit, measured 2026-12-03 on the working tree.

## Summary for synthesis

Scope measured: 86 files, 61,461 lines. 63 are UI (50,015 lines), 7 are PDF document designs (not to be touched), 16 are data. All numbers below are for the 63 UI files.

**The headline: there are not two systems in use. There is one, plus hand-written numbers.**

1. The older system carries the console: `cc.*` 1,115 uses, `AppSpace.*` 971, `AppType.*` 830, `AppRadius.*` 128.
2. The newer "Mavens Live" tokens are dead code. `lib/features/admin/design/admin_tokens.dart` is imported by no file; `AdminColors` / `AdminSpacing` / `AdminRadius` / `AdminShadow` / `AdminType` have 0 uses outside it. Its values disagree with the live ones, and four of its colour pairs sit below the thresholds the contrast guard enforces (for example `textTertiary` 2.57:1 on white against a 4.5:1 minimum).
3. The files built in that redesign (sidebar, top bar, `dashboard/*`, `quotation/*`) are the furthest from any system: they use literals and static `AppColors`. `widgets/admin_sidebar.dart` is 80% raw values; `quotation/admin_quotation_builder.dart` holds 131 raw values.
4. Console-wide, 29% of visual values are raw (1,241 raw against 3,057 token uses). Two files hold 28% of them: `admin_hotel_desk.dart` (218) and the quotation builder (131).

**What staff trip over, in order (full table in section 10).**

5. Loading and error states: 106 data reads fall back to "empty" silently; only 25 places use the designed skeleton + "Try again". A slow or failed load looks like "no customers".
6. Feedback: 157 snackbars, 126 with no success/error colour, 48 printing the raw exception; the shared helper itself shows `'Failed: $e'`. 0 offer Undo. No shared toast helper (129 written inline).
7. Phone (390 px): every table scrolls sideways (6 `AppTable` screens, 3 `DataTable`s); 26 of 63 UI files have no responsive logic, including the 3,833-line quotation builder; 47 fixed-width fields of 100 px or more; quotation row actions sit in a fixed 520 px slot; no dialog becomes a full-screen sheet. A responsive kit exists (`widgets/admin_responsive.dart`) and has 2 call sites.
8. Forms: 257 text inputs, 10 `validator:` and 6 `errorText:`. Inline validation has to be designed from nothing.
9. Type: `fontSize:` hand-written 375 times in 28 sizes (8 to 40 px); 179 below 12 px, 62 below 11 px; screen titles are 19, 22 or 24 px depending on the screen (32 px on the access messages), dialog titles 16 to 18 px. Cause: the base style `AppType.bodySmall` is 14.5 px and gets shrunk by hand (508 uses).
10. Destructive actions: 11 act immediately with no confirmation (pause or archive a live campaign page, suspend a user, remove a booking cost, delete the company logo, discard an autosaved quotation draft); 30 do confirm, through two implementations and 11 different button wordings.
11. Icon-only actions: 148 `IconButton`s, 22 with no tooltip (listed in 5.2), tap targets down to 32 px, 1 semantic label in the whole console.
12. Dark mode is half-built: the "Switch to dark" button leaves the Dashboard KPI cards white with pale figures, turns 12 primary buttons near-white, and drops the console's button / field / card theme for Material defaults. Decide: finish it or remove it.
13. Components are duplicated: 3 card recipes + 136 hand-drawn boxes, 10 KPI-tile builders, 11 status-pill builders, 6 empty-state builders, 107 dialogs in 3 shells and 19 widths.
14. Buttons: Filled 142 / Outlined 100 / Text 158 with no primary rule; 38 style overrides; 3 sizes; delete styled 3 ways.
15. Copy: 223 strings carry technical words; 49 on everyday screens ("B2B / B2C" in the first step of a new quotation, "backend", "slug"); 174 on setup screens that share the sidebar ("Gateway", "token", "Apps Script", "fan-out"). 138 labels are typed in capitals and 42 more are upper-cased in code. 143 empty-state style strings use about 12 different phrasings.

**What is already sound and should be the base of v2.**

16. Fonts: only Montserrat and Nunito, through `AppType`; no other family, no `Theme.of(context).textTheme`.
17. Colour: 86% through one palette object; Material colours limited to white and transparent; 22 raw hex values in live UI files.
18. Radius and shadow: 128 token uses to 31 literals; cards 16, buttons 8, pills 999.
19. Patterns worth keeping and making universal: `SectionToolbar` (17 screens), `AsyncSection`, `EmptyState`, `confirmDialog`, `runGuarded`, `dialogWidth`, `AppTable`.
20. All four build guards pass today (glyphs, toolbars, contrast, motion). No U+2192 anywhere in scope.

**Decisions the plan must make before any screen is restyled.**

21. One token source. Either delete `admin_tokens.dart` or make it the source and migrate; today its `AdminBreakpoints` class collides by name with the one in `widgets/admin_responsive.dart`.
22. One accent blue. Brand ice blue `#0E7BDA` is used 9 times; the console paints its accent with `#0063BE` (75) and `#0052A6` (58), still named `gold600` / `gold700`.
23. A console type scale with real steps at 11, 12, 13, 14 and a 24 px page title, so the 375 overrides can go.
24. One breakpoint set (10 different numbers are in use: 400, 560, 640, 760, 900, 940, 980, 1080, 1180 plus 420).
25. Hard-constraint cautions: document numbers are generated inside screen files (`admin_invoices.dart:38-39`, `admin_finance.dart:1434`, `:2241`, `admin_journal.dart:91`); the 7 PDF files must be excluded from any token sweep; the two "Discard draft" buttons belong to a KEEP feature and need a confirm or Undo, not removal.

---

## 0. How this was measured

All numbers come from three small Python scripts kept outside the repo, in the session scratch folder `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/`. Nothing in the repo was changed.

| script | what it does |
|---|---|
| `ds2_measure.py` | Reads the 86 files. A small Dart scanner blanks out comments and masks string bodies (so a commented-out `Color(0x…)` or a word inside a message is not counted), then counts each pattern per file with regular expressions and balanced-bracket matching (used to read the whole argument list of an `IconButton(`, `SnackBar(`, `EdgeInsets.…(`, `AlertDialog(`). Writes `ds2_metrics.json`. |
| `ds2_tables.py` | Turns the JSON into the per-file tables and histograms below. |
| `ds2_drift.py`, `ds2_snack.py`, `ds2_destructive.py` | The drift score, the snackbar tone / raw-error count and the destructive-action candidate list. |

Commands run (all read-only):

```
ls -la docs/admin-redesign/audit/DS2-design-system-usage-drift.md      # no earlier file
find lib/features/admin -name '*.dart' | wc -l                          # 84
python3 ds2_measure.py && python3 ds2_tables.py && python3 ds2_drift.py
python3 ds2_snack.py ; python3 ds2_destructive.py
grep -rn "admin_tokens.dart" lib/                                       # no output: nothing imports it
grep -rc "AdminColors\.\|AdminSpacing\.\|AdminType\.\|AdminRadius\.\|AdminShadow\." lib/ | grep -v ":0$"
                                                                        # only lib/features/admin/design/admin_tokens.dart:11
grep -rn "AdminBreakpoints\." lib | awk -F: '{print $1}' | sort | uniq -c   # 3, all in widgets/admin_responsive.dart
grep -rn "\.styleFrom(" lib/features/admin ...                          # 38 button style overrides, read one by one
grep -rnE "\.(value|valueOrNull)\s*\?\?|\.asData\?\.value" lib/features/admin | wc -l   # 106
grep -rn -A6 "AsyncSection<" lib/features/admin | grep -c "onRetry:"    # 24 of 25 call sites
node tool/build/check_glyphs.mjs ; check_toolbars.mjs ; check_contrast.mjs ; check_motion.mjs   # all four pass today
```

The key patterns (Python `re`, applied to comment-stripped, string-masked source):

```
raw colour        (?<![A-Za-z_])Color\(0x          Material   (?<![A-Za-z_])Colors\.(\w+)
older palette     (?<![A-Za-z_.])cc\.\w+           static     AppColors\.      newer  AdminColors\.
type              (?<![A-Za-z_.])TextStyle\(   fontSize:\s*(\d+(\.\d+)?)   FontWeight\.(w\d00|bold|normal)
                  GoogleFonts\.(\w+)\(   AppType\.   AdminType\.   letterSpacing:\s*(-?\d+(\.\d+)?)   \.toUpperCase\(\)
spacing           EdgeInsets(Directional)?\.(all|symmetric|only|fromLTRB)( … )  -> number literals inside the call
                  SizedBox\(\s*(height|width):\s*<number>     AppSpace\.     AdminSpacing\.
radius / shadow   (BorderRadius|Radius)\.circular\(<number>\)   AppRadius\.   AdminRadius\.   BoxShadow\(   elevation:\s*<number>
buttons           FilledButton(\.icon)?\(   FilledButton\.tonal(Icon)?\(   OutlinedButton(\.icon)?\(   TextButton(\.icon)?\(
                  IconButton(\.filled|…)?\(  -> "no tooltip" = no `tooltip:` anywhere inside the call and no Tooltip( wrapper
feedback          SnackBar\(   showDialog(<…>)?\(   AlertDialog\(   Dialog\(   SimpleDialog\(   confirmDialog\(   runGuarded\(
states            CircularProgressIndicator   LinearProgressIndicator   \w*Skeleton\w*\(   AsyncSection(<…>)?\(   \.when\(   EmptyState\(
layout            \b(width|minWidth|maxWidth)\s*:\s*<number>  (>360 listed)   scrollDirection:\s*Axis\.horizontal
                  (maxWidth|width|…)\s*(<=|>=|<|>)\s*<number>  -> breakpoint literals     dialogWidth\(
```

Limits, stated so nobody over-reads the numbers:

- These are counts of source patterns, not of pixels. A helper that is called 40 times counts once where it is written.
- "No confirm" and "jargon" lists were produced by a pattern, then every listed line was opened and read; anything I could not confirm by reading is left out.
- The 7 `PDF` files draw with `pw.*` widgets and `PdfColor`. They are counted separately and are not part of any "raw value" total: the document designs must not change.
- Whether text overflows at 390 px cannot be proven from code alone; section 8 lists the code facts that make it likely and where.

### 0.1 File classification (86 files)

`UI` = imports `package:flutter/material.dart` (63 files, the tables below). `PDF` = imports `package:pdf/` (7 files: the document designs, which the redesign must not touch). `data` = neither (16 files: providers, repos, models, adapters).

| file | kind | lines |
|---|---|---:|
| admin_booking_crm.dart | UI | 747 |
| admin_content_cms.dart | UI | 1147 |
| admin_crm_insights.dart | UI | 278 |
| admin_dashboard.dart | UI | 787 |
| admin_dashboard_home.dart | UI | 909 |
| admin_delivery.dart | UI | 429 |
| admin_email_ai.dart | UI | 434 |
| admin_finance.dart | UI | 3652 |
| admin_finance_saas.dart | UI | 1511 |
| admin_group_tickets.dart | UI | 894 |
| admin_hotel_desk.dart | UI | 8145 |
| admin_invoices.dart | UI | 1246 |
| admin_journal.dart | UI | 364 |
| admin_leads.dart | UI | 1734 |
| admin_logs.dart | UI | 430 |
| admin_marketing.dart | UI | 1544 |
| admin_notify_matrix.dart | UI | 452 |
| admin_packages.dart | UI | 834 |
| admin_providers.dart | data | 1922 |
| admin_reconcile.dart | UI | 228 |
| admin_screen.dart | UI | 745 |
| admin_services_cms.dart | UI | 616 |
| admin_settings.dart | UI | 880 |
| admin_sheets.dart | UI | 756 |
| admin_staff.dart | UI | 943 |
| admin_twilio.dart | UI | 378 |
| admin_visas.dart | UI | 330 |
| admin_wa_vendor_templates.dart | UI | 892 |
| admin_whatsapp_templates.dart | UI | 239 |
| booking_calendar.dart | data | 276 |
| booking_calendar_view.dart | UI | 298 |
| booking_costing.dart | UI | 301 |
| booking_detail.dart | UI | 1173 |
| booking_documents.dart | data | 256 |
| booking_documents_panel.dart | UI | 331 |
| booking_providers.dart | data | 219 |
| booking_quick_add.dart | UI | 678 |
| booking_repo.dart | data | 358 |
| booking_reports.dart | data | 684 |
| booking_reports_panel.dart | UI | 318 |
| booking_service_form.dart | UI | 225 |
| campaign_form_panel.dart | UI | 431 |
| campaign_routing_panel.dart | UI | 516 |
| dashboard/dashboard_kpi_card.dart | UI | 110 |
| dashboard/dashboard_panel.dart | UI | 61 |
| dashboard/dashboard_progress_bar.dart | UI | 39 |
| dashboard/dashboard_section_header.dart | UI | 51 |
| design/admin_tokens.dart | UI | 194 |
| finance_statement.dart | UI | 704 |
| firestore_health.dart | UI | 145 |
| marketing_perf.dart | data | 154 |
| procurement_settings.dart | UI | 365 |
| quotation/admin_quotation_bookings.dart | UI | 822 |
| quotation/admin_quotation_builder.dart | UI | 3833 |
| quotation/admin_quotation_list.dart | UI | 939 |
| quotation/admin_quotation_masters.dart | UI | 350 |
| quotation/admin_quotation_models.dart | data | 686 |
| quotation/document/document_models.dart | data | 543 |
| quotation/document/document_pdf.dart | PDF | 41 |
| quotation/document/document_pdf_fonts.dart | PDF | 137 |
| quotation/document/document_pdf_theme.dart | PDF | 648 |
| quotation/document/document_samples.dart | data | 489 |
| quotation/document/document_strings.dart | PDF | 641 |
| quotation/document/document_wiring.dart | data | 490 |
| quotation/document/quotation_pdf_premium.dart | PDF | 819 |
| quotation/document/quotation_pdf_simple.dart | PDF | 516 |
| quotation/document/render_sample_pdfs.dart | data | 54 |
| quotation/document/voucher_pdf.dart | PDF | 301 |
| quotation/quotation_adapter.dart | data | 1720 |
| quotation/quotation_draft_store.dart | data | 185 |
| quotation/quotation_new_flow.dart | UI | 685 |
| quotation/quotation_pdf_actions.dart | UI | 324 |
| quotation/quotation_step_validity.dart | data | 141 |
| request_state.dart | data | 166 |
| vendor_pipeline_dialogs.dart | UI | 1172 |
| voucher_action.dart | UI | 73 |
| widgets/admin_nav_config.dart | UI | 301 |
| widgets/admin_quotation_button.dart | UI | 126 |
| widgets/admin_responsive.dart | UI | 216 |
| widgets/admin_sidebar.dart | UI | 433 |
| widgets/admin_topbar.dart | UI | 373 |
| widgets/admin_ui.dart | UI | 1030 |
| widgets/app_table.dart | UI | 1047 |
| widgets/voucher_pdf_button.dart | UI | 46 |
| (procurement)/new_request_dialog.dart | UI | 418 |
| (core/export)/import_preview.dart | UI | 343 |

---

## 1. Colour

**What the numbers say.** Across the 63 UI files colour is read 1,292 times: `cc.*` 1,115 (86%), `AppColors.*` 72, `Colors.*` 48, raw `Color(0x…)` 46, `AdminColors.*` 11. Opacity is hand-applied 74 times (`.withValues(alpha: …)` and friends).

Findings a staff member can see:

1. **The "newer" palette is not in use anywhere.** All 11 `AdminColors.*` references and 24 of the 46 raw `Color(0x…)` literals are inside `lib/features/admin/design/admin_tokens.dart` itself. No file imports it (`grep -rn "admin_tokens.dart" lib/` prints nothing). The files the brief calls "Mavens Live" import the older tokens instead: `dashboard/dashboard_kpi_card.dart:10-11`, `dashboard/dashboard_panel.dart:9-10`, `widgets/admin_sidebar.dart:26-27`, `widgets/admin_topbar.dart:25-27` all import `core/design/tokens.dart` and `typography.dart`. So today there is one working palette (`cc`) and one unused file whose values disagree with it (for example error `#B3261E` at `admin_tokens.dart:55` against `AppColors.error` `#B3442E` at `lib/core/design/tokens.dart:99`; text secondary `#6B778C` at `admin_tokens.dart:45` against `#2E425C`).
2. **Two ways of reading the same palette, and only one follows the dark switch.** The top bar has a light/dark button (`widgets/admin_topbar.dart:194`, tooltip "Switch to dark"). `cc.*` changes with it (`lib/core/design/console_palette.dart:316`); `AppColors.*` and `Colors.white` do not. The four dashboard widgets paint with the static set: `dashboard/dashboard_kpi_card.dart:33` and `:53` (`color: AppColors.surface`, i.e. white), `dashboard/dashboard_panel.dart:28`, `dashboard/dashboard_progress_bar.dart:24`, `dashboard/dashboard_section_header.dart:32`. The KPI number on that white card uses `AppType.price()` (`dashboard_kpi_card.dart:78`), whose default colour is `cc.textPrimary` (`lib/core/design/typography.dart:177-184`) and turns near-white in dark mode. Result: after pressing "Switch to dark" the Dashboard KPI cards stay white and their figures go pale on white. `import_preview.dart:219-297` (the CSV import preview) has the same mix (6 `AppColors.*`).
3. **Stale hex copies of tokens.** `Color(0x221E8E5A)` / `Color(0x111E8E5A)` (the old success green; the token is now `#1A7A4C`, `tokens.dart:98`) is still used for "paid/confirmed" tints at `admin_hotel_desk.dart:3829`, `:4679`, `admin_journal.dart:329`, `admin_reconcile.dart:143`. `Color(0xFFC9D9EC)` and `Color(0xFF9DB6D4)` at `admin_dashboard_home.dart:238`, `:247`, `:254` are the nav colours that `tokens.dart:122-128` says were replaced for failing contrast. `Color(0xFFB26A00)` at `admin_marketing.dart:1370` is a warning amber that is not `cc.warning`.
4. **Status colour is carried by slot name, not by meaning.** The most-used slots are `cc.error` (203), `cc.textTertiary` (169), `cc.success` (118), `cc.gold600` (73). `cc.warning` is used 21 times and `cc.info` once, so "needs attention" is usually drawn in error red or accent blue. The accent is still spelled `gold600` / `gold700` (129 uses) although it is blue (`tokens.dart:36-42`).
5. **The WhatsApp preview bubble has its own three colours** (`admin_whatsapp_templates.dart:207`, `:218`, `:223`) and `admin_wa_vendor_templates.dart:200` a fourth. These imitate WhatsApp on purpose; keep them as a named exception.

`Colors.*` is only ever `Colors.white` (43) and `Colors.transparent` (5). No `Colors.red`, `Colors.grey` and so on anywhere in the console.

Other palette classes: `ConsoleDark.*` is referenced 0 times from the 63 files (only through `cc`), `Theme.of(context).colorScheme` 0 times, `Color.fromARGB` / `fromRGBO` 0 times. `PdfColor` / `PdfColors` appear only in the PDF files (1.4).

### 1.1 Per-file table (63 UI files)

| file | lines | Color(0x…) | Colors.* | cc.* | AppColors.* | AdminColors.* | .withOpacity/.withValues/.withAlpha |
|---|---:|---:|---:|---:|---:|---:|---:|
| admin_booking_crm.dart | 747 | 0 | 0 | 26 | 0 | 0 | 0 |
| admin_content_cms.dart | 1147 | 0 | 0 | 9 | 0 | 0 | 0 |
| admin_crm_insights.dart | 278 | 0 | 0 | 11 | 0 | 0 | 0 |
| admin_dashboard.dart | 787 | 0 | 0 | 10 | 0 | 0 | 0 |
| admin_dashboard_home.dart | 909 | 3 | 6 | 26 | 3 | 0 | 3 |
| admin_delivery.dart | 429 | 2 | 0 | 31 | 0 | 0 | 0 |
| admin_email_ai.dart | 434 | 0 | 0 | 11 | 0 | 0 | 0 |
| admin_finance.dart | 3652 | 0 | 2 | 72 | 2 | 0 | 9 |
| admin_finance_saas.dart | 1511 | 0 | 0 | 24 | 1 | 0 | 0 |
| admin_group_tickets.dart | 894 | 0 | 0 | 13 | 0 | 0 | 1 |
| admin_hotel_desk.dart | 8145 | 3 | 1 | 157 | 1 | 0 | 12 |
| admin_invoices.dart | 1246 | 0 | 0 | 20 | 0 | 0 | 0 |
| admin_journal.dart | 364 | 2 | 0 | 11 | 0 | 0 | 0 |
| admin_leads.dart | 1734 | 0 | 0 | 25 | 0 | 0 | 0 |
| admin_logs.dart | 430 | 1 | 0 | 14 | 0 | 0 | 0 |
| admin_marketing.dart | 1544 | 1 | 0 | 23 | 0 | 0 | 5 |
| admin_notify_matrix.dart | 452 | 0 | 0 | 20 | 0 | 0 | 0 |
| admin_packages.dart | 834 | 0 | 0 | 13 | 0 | 0 | 1 |
| admin_reconcile.dart | 228 | 1 | 0 | 10 | 0 | 0 | 0 |
| admin_screen.dart | 745 | 0 | 4 | 0 | 33 | 0 | 2 |
| admin_services_cms.dart | 616 | 0 | 0 | 6 | 0 | 0 | 0 |
| admin_settings.dart | 880 | 0 | 0 | 19 | 1 | 0 | 3 |
| admin_sheets.dart | 756 | 0 | 0 | 18 | 0 | 0 | 1 |
| admin_staff.dart | 943 | 0 | 0 | 20 | 0 | 0 | 0 |
| admin_twilio.dart | 378 | 0 | 0 | 10 | 0 | 0 | 0 |
| admin_visas.dart | 330 | 0 | 0 | 7 | 0 | 0 | 0 |
| admin_wa_vendor_templates.dart | 892 | 1 | 0 | 19 | 0 | 0 | 0 |
| admin_whatsapp_templates.dart | 239 | 3 | 0 | 4 | 0 | 0 | 0 |
| booking_calendar_view.dart | 298 | 0 | 0 | 15 | 0 | 0 | 1 |
| booking_costing.dart | 301 | 0 | 0 | 12 | 0 | 0 | 0 |
| booking_detail.dart | 1173 | 0 | 0 | 38 | 0 | 0 | 0 |
| booking_documents_panel.dart | 331 | 0 | 0 | 13 | 0 | 0 | 0 |
| booking_quick_add.dart | 678 | 0 | 0 | 9 | 0 | 0 | 0 |
| booking_reports_panel.dart | 318 | 0 | 0 | 9 | 0 | 0 | 0 |
| booking_service_form.dart | 225 | 0 | 0 | 1 | 0 | 0 | 0 |
| campaign_form_panel.dart | 431 | 0 | 0 | 7 | 0 | 0 | 1 |
| campaign_routing_panel.dart | 516 | 0 | 0 | 23 | 0 | 0 | 1 |
| dashboard/dashboard_kpi_card.dart | 110 | 0 | 0 | 0 | 5 | 0 | 4 |
| dashboard/dashboard_panel.dart | 61 | 0 | 0 | 0 | 4 | 0 | 1 |
| dashboard/dashboard_progress_bar.dart | 39 | 0 | 0 | 0 | 3 | 0 | 0 |
| dashboard/dashboard_section_header.dart | 51 | 0 | 1 | 0 | 2 | 0 | 0 |
| design/admin_tokens.dart | 194 | 24 | 0 | 0 | 0 | 11 | 0 |
| finance_statement.dart | 704 | 0 | 0 | 14 | 0 | 0 | 0 |
| firestore_health.dart | 145 | 0 | 0 | 5 | 0 | 0 | 1 |
| procurement_settings.dart | 365 | 0 | 0 | 11 | 0 | 0 | 0 |
| quotation/admin_quotation_bookings.dart | 822 | 0 | 0 | 27 | 0 | 0 | 0 |
| quotation/admin_quotation_builder.dart | 3833 | 1 | 6 | 111 | 0 | 0 | 12 |
| quotation/admin_quotation_list.dart | 939 | 0 | 1 | 21 | 0 | 0 | 1 |
| quotation/admin_quotation_masters.dart | 350 | 0 | 0 | 19 | 0 | 0 | 0 |
| quotation/quotation_new_flow.dart | 685 | 0 | 3 | 41 | 0 | 0 | 1 |
| quotation/quotation_pdf_actions.dart | 324 | 0 | 0 | 3 | 0 | 0 | 0 |
| vendor_pipeline_dialogs.dart | 1172 | 0 | 0 | 8 | 0 | 0 | 0 |
| voucher_action.dart | 73 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_nav_config.dart | 301 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_quotation_button.dart | 126 | 0 | 3 | 5 | 0 | 0 | 0 |
| widgets/admin_responsive.dart | 216 | 0 | 0 | 1 | 0 | 0 | 0 |
| widgets/admin_sidebar.dart | 433 | 3 | 16 | 0 | 10 | 0 | 7 |
| widgets/admin_topbar.dart | 373 | 1 | 1 | 25 | 1 | 0 | 0 |
| widgets/admin_ui.dart | 1030 | 0 | 4 | 44 | 0 | 0 | 3 |
| widgets/app_table.dart | 1047 | 0 | 0 | 23 | 0 | 0 | 2 |
| widgets/voucher_pdf_button.dart | 46 | 0 | 0 | 1 | 0 | 0 | 0 |
| (procurement)/new_request_dialog.dart | 418 | 0 | 0 | 0 | 0 | 0 | 0 |
| (core/export)/import_preview.dart | 343 | 0 | 0 | 0 | 6 | 0 | 2 |
| **TOTAL** | **50015** | **46** | **48** | **1115** | **72** | **11** | **74** |

### 1.2 Which palette slots are used

- `cc.<slot>` (older console palette, brightness-aware): error×203, textTertiary×169, success×118, gold600×73, textPrimary×71, line×71, textSecondary×70, gold700×56, ink500×56, ink800×51, surface×33, warning×21, ink700×20, mist×19, gold100×17, ink50×14, paper×10, onAccent×8, gold500×7, gold300×7, ink100×6, ink900×4, dark×2, ink200×2, ink600×2, gold200×1, info×1, gold400×1, ink400×1, lineStrong×1
- `AppColors.<slot>` (static brand tokens, light-only): error×9, inkGradient×6, line×6, ink800×5, textTertiary×5, goldGradient×3, gold300×3, surface×3, navGroup×3, gold500×2, textSecondary×2, gold600×2, textPrimary×2, ink400×2, paper×2, ink300×2, gold700×2, ink500×2, navIcon×2, navItem×2, ink950×1, textOnDarkMuted×1, textOnDarkFaint×1, ink100×1, navSelectedGradient×1, ink900×1, success×1
- `Colors.<name>` (Material): white×43, transparent×5

### 1.3 Every raw `Color(0x…)` literal in a UI file

- `lib/features/admin/admin_dashboard_home.dart:238` `Color(0xFFC9D9EC)`
- `lib/features/admin/admin_dashboard_home.dart:247` `Color(0xFF9DB6D4)`
- `lib/features/admin/admin_dashboard_home.dart:254` `Color(0xFF9DB6D4)`
- `lib/features/admin/admin_delivery.dart:334` `Color(0x0BB3442E)`
- `lib/features/admin/admin_delivery.dart:377` `Color(0x0BB3442E)`
- `lib/features/admin/admin_hotel_desk.dart:3827` `Color(0x22B3442E)`
- `lib/features/admin/admin_hotel_desk.dart:3829` `Color(0x221E8E5A)`
- `lib/features/admin/admin_hotel_desk.dart:4679` `Color(0x111E8E5A)`
- `lib/features/admin/admin_journal.dart:329` `Color(0x221E8E5A)`
- `lib/features/admin/admin_journal.dart:330` `Color(0x22B3442E)`
- `lib/features/admin/admin_logs.dart:155` `Color(0x0BB3442E)`
- `lib/features/admin/admin_marketing.dart:1370` `Color(0xFFB26A00)`
- `lib/features/admin/admin_reconcile.dart:143` `Color(0x221E8E5A)`
- `lib/features/admin/admin_wa_vendor_templates.dart:200` `Color(0xFFF2F6FA)`
- `lib/features/admin/admin_whatsapp_templates.dart:207` `Color(0xFFE7FFDB)`
- `lib/features/admin/admin_whatsapp_templates.dart:218` `Color(0xFFB8E6A6)`
- `lib/features/admin/admin_whatsapp_templates.dart:223` `Color(0xFF1F2C34)`
- `lib/features/admin/design/admin_tokens.dart:22` `Color(0xFF102748)`
- `lib/features/admin/design/admin_tokens.dart:23` `Color(0xFF0B1D36)`
- `lib/features/admin/design/admin_tokens.dart:24` `Color(0xFF004577)`
- `lib/features/admin/design/admin_tokens.dart:25` `Color(0xFF00365E)`
- `lib/features/admin/design/admin_tokens.dart:26` `Color(0xFFE3EEF7)`
- `lib/features/admin/design/admin_tokens.dart:37` `Color(0xFFF7F9FC)`
- `lib/features/admin/design/admin_tokens.dart:38` `Color(0xFFE9EEF5)`
- `lib/features/admin/design/admin_tokens.dart:39` `Color(0xFFFFFFFF)`
- `lib/features/admin/design/admin_tokens.dart:40` `Color(0xFFDEE5EE)`
- `lib/features/admin/design/admin_tokens.dart:41` `Color(0xFFB7C2D4)`
- `lib/features/admin/design/admin_tokens.dart:44` `Color(0xFF102748)`
- `lib/features/admin/design/admin_tokens.dart:45` `Color(0xFF6B778C)`
- `lib/features/admin/design/admin_tokens.dart:46` `Color(0xFF98A2B6)`
- `lib/features/admin/design/admin_tokens.dart:47` `Color(0xFFFFFFFF)`
- `lib/features/admin/design/admin_tokens.dart:48` `Color(0xFFB9C8DE)`
- `lib/features/admin/design/admin_tokens.dart:51` `Color(0xFF157A46)`
- `lib/features/admin/design/admin_tokens.dart:52` `Color(0xFFE3F3E9)`
- `lib/features/admin/design/admin_tokens.dart:53` `Color(0xFF9A6B12)`
- `lib/features/admin/design/admin_tokens.dart:54` `Color(0xFFFBF1DC)`
- `lib/features/admin/design/admin_tokens.dart:55` `Color(0xFFB3261E)`
- `lib/features/admin/design/admin_tokens.dart:56` `Color(0xFFF9E4E2)`
- `lib/features/admin/design/admin_tokens.dart:115` `Color(0x0F102748)`
- `lib/features/admin/design/admin_tokens.dart:118` `Color(0x14102748)`
- `lib/features/admin/design/admin_tokens.dart:121` `Color(0x1F102748)`
- `lib/features/admin/quotation/admin_quotation_builder.dart:3664` `Color(0x14004577)`
- `lib/features/admin/widgets/admin_sidebar.dart:67` `Color(0x1FFFFFFF)`
- `lib/features/admin/widgets/admin_sidebar.dart:115` `Color(0x14FFFFFF)`
- `lib/features/admin/widgets/admin_sidebar.dart:237` `Color(0x40000000)`
- `lib/features/admin/widgets/admin_topbar.dart:95` `Color(0x0F004577)`

### 1.4 PDF files (out of redesign scope — recorded so nobody "tokenises" them)

| file | lines | PdfColor(s) | pw.TextStyle( |
|---|---:|---:|---:|
| quotation/document/document_pdf.dart | 41 | 0 | 0 |
| quotation/document/document_pdf_fonts.dart | 137 | 0 | 0 |
| quotation/document/document_pdf_theme.dart | 648 | 54 | 7 |
| quotation/document/document_strings.dart | 641 | 0 | 1 |
| quotation/document/quotation_pdf_premium.dart | 819 | 69 | 0 |
| quotation/document/quotation_pdf_simple.dart | 516 | 27 | 0 |
| quotation/document/voucher_pdf.dart | 301 | 14 | 0 |
| **TOTAL** | **3103** | **164** | **8** |

---

## 2. Typography

**What the numbers say.** `AppType.*` is called 830 times, `GoogleFonts.*(` 13 times (all inside the unused `admin_tokens.dart`), `Theme.of(context).textTheme` 0 times. Fonts are therefore always Montserrat or Nunito. The drift is in size and weight, applied by hand on top of the scale:

- `fontSize:` is written as a number **375 times in 52 of 63 UI files, in 28 different sizes** from 8 to 40. Only 137 of the 375 land on a size the scale defines (9, 11.5, 12, 14.5, 16.5, 18, 24, 26, 32). 238 do not.
- **179 of them are below 12 px and 62 are below 11 px** (8, 8.5, 9, 9.5, 10, 10.5), on top of 21 uses of `AppType.labelSmall` (9 px, `typography.dart:146`).
- `.copyWith(` appears 488 times next to 830 `AppType` calls. `AppType.bodySmall` alone is used 508 times and is 14.5 px (`typography.dart:124`), which is why screens shrink it by hand: 11.5 px ×64, 11 ×53, 12 ×44.
- Bare `TextStyle(` is built 61 times (24 in `admin_hotel_desk.dart`), mostly `const Text('Approve', style: TextStyle(fontSize: 12))` inside buttons (`admin_hotel_desk.dart:5082`, `:5306`, `procurement_settings.dart:350`, `quotation/admin_quotation_list.dart:832`).
- `FontWeight.*` literals: w700 ×72, w600 ×38, w500 ×10, w800 ×6, w400 ×4.

Findings a staff member can see:

1. **The page title changes size from screen to screen.** `SectionToolbar` sets 24 px (`widgets/admin_ui.dart:278`, `AppType.h2Page()`), used by 17 screens. Others set their own: `admin_journal.dart:203` "Compound Journal Entry" 24 px via `h2().copyWith`, `admin_hotel_desk.dart:2173` and `admin_reconcile.dart:87` 24 px the same way, `booking_detail.dart:140` (the booking's customer name) 19 px, `admin_journal.dart:181` ("Journal … posted") 22 px; the full-screen access messages use the 32 px marketing `h2` (`admin_dashboard.dart:409` "Could not check your access", `:447` "Awaiting access"); dialog titles are the theme's 18 px `h3` or hand-set smaller (`admin_hotel_desk.dart:3644-3645` 16 px, `:3933-3934` 17 px). The finance screens open with no `SectionToolbar` at all (0 uses in `admin_finance.dart` and `admin_finance_saas.dart`).
2. **Very small type in working screens.** 8 to 8.5 px labels at `widgets/admin_topbar.dart:363` (8 px, the role under the user name), `widgets/admin_topbar.dart:187`, `widgets/admin_ui.dart:174` (inside `StatusPill`, so every status pill in the console), `admin_finance.dart:362`, `:766`, `admin_hotel_desk.dart:3838`, `:4716`, `:4738`, `:5358`, `admin_visas.dart:96`, `admin_reconcile.dart:222`, `finance_statement.dart:693`.
3. **Uppercase, letter-spaced labels are everywhere and each one is tuned by hand.** `AppType.eyebrow` (12 px, `letterSpacing: 3.0`, `typography.dart:156-162`, written for the public site's "OUR SERVICES" label) is used 92 times in the console; 19 of those override the tracking with one of eight values (1, 1.1, 1.2, 1.3, 1.4, 1.6, 2.2, 2.8), the rest keep 3.0 even at 9 px (`admin_group_tickets.dart:679-683`, "SEGMENT 1"). See section 9.2.
4. **Money is not set consistently.** Tabular figures appear 8 times; the `MoneyText` helper (`widgets/admin_responsive.dart:190`) is defined and never used by a screen (its only match is its own constructor). Amounts are otherwise plain `Text(rs(…))` in whatever style the row has.

### 2.1 Per-file table

| file | TextStyle( | fontSize: literal | distinct sizes | FontWeight.* | GoogleFonts.*( | AppType.* | .copyWith( | Theme.of( | textTheme | letterSpacing: | .toUpperCase() |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| admin_booking_crm.dart | 0 | 1 | 1 | 2 | 0 | 8 | 3 | 0 | 0 | 0 | 0 |
| admin_content_cms.dart | 0 | 3 | 3 | 0 | 0 | 11 | 3 | 0 | 0 | 0 | 0 |
| admin_crm_insights.dart | 0 | 2 | 2 | 1 | 0 | 9 | 4 | 0 | 0 | 0 | 1 |
| admin_dashboard.dart | 0 | 1 | 1 | 2 | 0 | 7 | 2 | 1 | 0 | 0 | 1 |
| admin_dashboard_home.dart | 1 | 10 | 7 | 2 | 0 | 18 | 12 | 0 | 0 | 1 | 1 |
| admin_delivery.dart | 0 | 18 | 6 | 2 | 0 | 19 | 18 | 0 | 0 | 0 | 0 |
| admin_email_ai.dart | 0 | 0 | 0 | 0 | 0 | 8 | 0 | 0 | 0 | 0 | 0 |
| admin_finance.dart | 1 | 33 | 13 | 4 | 0 | 61 | 38 | 0 | 0 | 3 | 4 |
| admin_finance_saas.dart | 0 | 14 | 6 | 1 | 0 | 48 | 15 | 0 | 0 | 0 | 0 |
| admin_group_tickets.dart | 0 | 4 | 3 | 0 | 0 | 6 | 4 | 0 | 0 | 0 | 0 |
| admin_hotel_desk.dart | 24 | 85 | 16 | 16 | 0 | 126 | 76 | 0 | 0 | 5 | 11 |
| admin_invoices.dart | 3 | 1 | 1 | 4 | 0 | 12 | 5 | 0 | 0 | 0 | 3 |
| admin_journal.dart | 0 | 7 | 6 | 0 | 0 | 10 | 7 | 0 | 0 | 1 | 0 |
| admin_leads.dart | 2 | 3 | 3 | 2 | 0 | 15 | 4 | 0 | 0 | 0 | 0 |
| admin_logs.dart | 0 | 3 | 3 | 0 | 0 | 4 | 3 | 0 | 0 | 0 | 0 |
| admin_marketing.dart | 3 | 9 | 5 | 4 | 0 | 13 | 9 | 0 | 0 | 0 | 2 |
| admin_notify_matrix.dart | 1 | 7 | 5 | 0 | 0 | 14 | 6 | 0 | 0 | 0 | 2 |
| admin_packages.dart | 0 | 2 | 1 | 0 | 0 | 5 | 2 | 0 | 0 | 0 | 0 |
| admin_reconcile.dart | 0 | 8 | 8 | 0 | 0 | 10 | 8 | 0 | 0 | 2 | 1 |
| admin_screen.dart | 0 | 11 | 8 | 0 | 0 | 22 | 12 | 0 | 0 | 2 | 1 |
| admin_services_cms.dart | 0 | 2 | 2 | 0 | 0 | 8 | 2 | 0 | 0 | 0 | 0 |
| admin_settings.dart | 1 | 9 | 3 | 3 | 0 | 25 | 9 | 0 | 0 | 0 | 1 |
| admin_sheets.dart | 0 | 2 | 2 | 2 | 0 | 13 | 6 | 0 | 0 | 0 | 0 |
| admin_staff.dart | 2 | 5 | 5 | 0 | 0 | 9 | 3 | 0 | 0 | 0 | 2 |
| admin_twilio.dart | 0 | 1 | 1 | 0 | 0 | 8 | 1 | 0 | 0 | 0 | 0 |
| admin_visas.dart | 1 | 2 | 2 | 0 | 0 | 4 | 2 | 0 | 0 | 0 | 0 |
| admin_wa_vendor_templates.dart | 0 | 6 | 3 | 0 | 0 | 14 | 6 | 0 | 0 | 0 | 0 |
| admin_whatsapp_templates.dart | 0 | 3 | 3 | 0 | 0 | 4 | 3 | 0 | 0 | 0 | 0 |
| booking_calendar_view.dart | 0 | 2 | 2 | 1 | 0 | 7 | 3 | 0 | 0 | 0 | 0 |
| booking_costing.dart | 0 | 5 | 3 | 0 | 0 | 11 | 6 | 0 | 0 | 0 | 1 |
| booking_detail.dart | 2 | 11 | 9 | 0 | 0 | 29 | 10 | 0 | 0 | 0 | 1 |
| booking_documents_panel.dart | 3 | 6 | 4 | 0 | 0 | 9 | 3 | 0 | 0 | 0 | 0 |
| booking_quick_add.dart | 0 | 2 | 2 | 2 | 0 | 8 | 3 | 0 | 0 | 0 | 0 |
| booking_reports_panel.dart | 0 | 3 | 3 | 3 | 0 | 10 | 4 | 0 | 0 | 0 | 1 |
| booking_service_form.dart | 2 | 2 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| campaign_form_panel.dart | 0 | 0 | 0 | 0 | 0 | 9 | 7 | 0 | 0 | 0 | 0 |
| campaign_routing_panel.dart | 2 | 2 | 1 | 5 | 0 | 19 | 18 | 0 | 0 | 0 | 0 |
| dashboard/dashboard_kpi_card.dart | 0 | 2 | 2 | 0 | 0 | 2 | 2 | 0 | 0 | 1 | 1 |
| dashboard/dashboard_panel.dart | 0 | 1 | 1 | 1 | 0 | 1 | 1 | 0 | 0 | 1 | 1 |
| dashboard/dashboard_progress_bar.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| dashboard/dashboard_section_header.dart | 0 | 1 | 1 | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 0 |
| design/admin_tokens.dart | 0 | 13 | 9 | 13 | 13 | 0 | 0 | 0 | 0 | 4 | 0 |
| finance_statement.dart | 0 | 7 | 2 | 2 | 0 | 14 | 8 | 0 | 0 | 1 | 1 |
| firestore_health.dart | 0 | 0 | 0 | 1 | 0 | 1 | 1 | 0 | 0 | 0 | 0 |
| procurement_settings.dart | 2 | 9 | 4 | 1 | 0 | 11 | 7 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_bookings.dart | 2 | 2 | 1 | 3 | 0 | 16 | 3 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_builder.dart | 0 | 10 | 6 | 21 | 0 | 53 | 81 | 0 | 0 | 1 | 0 |
| quotation/admin_quotation_list.dart | 2 | 2 | 1 | 4 | 0 | 8 | 5 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_masters.dart | 0 | 0 | 0 | 2 | 0 | 12 | 2 | 0 | 0 | 0 | 0 |
| quotation/quotation_new_flow.dart | 0 | 1 | 1 | 14 | 0 | 20 | 13 | 0 | 0 | 0 | 0 |
| quotation/quotation_pdf_actions.dart | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| vendor_pipeline_dialogs.dart | 4 | 17 | 4 | 0 | 0 | 18 | 13 | 0 | 0 | 0 | 0 |
| voucher_action.dart | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_nav_config.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_quotation_button.dart | 0 | 1 | 1 | 1 | 0 | 1 | 1 | 0 | 0 | 0 | 0 |
| widgets/admin_responsive.dart | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 0 |
| widgets/admin_sidebar.dart | 0 | 7 | 6 | 3 | 0 | 8 | 7 | 0 | 0 | 3 | 2 |
| widgets/admin_topbar.dart | 1 | 5 | 5 | 2 | 0 | 10 | 5 | 0 | 0 | 1 | 2 |
| widgets/admin_ui.dart | 0 | 7 | 7 | 2 | 0 | 17 | 10 | 0 | 0 | 2 | 2 |
| widgets/app_table.dart | 1 | 0 | 0 | 3 | 0 | 12 | 4 | 0 | 0 | 0 | 0 |
| widgets/voucher_pdf_button.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| (procurement)/new_request_dialog.dart | 1 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| (core/export)/import_preview.dart | 0 | 4 | 2 | 1 | 0 | 8 | 6 | 0 | 0 | 0 | 0 |
| **TOTAL** | **61** | **375** | **199** | **130** | **13** | **830** | **488** | **1** | **0** | **28** | **42** |

### 2.2 Histograms (63 UI files)

- `fontSize:` literal values (size×count): 8×1, 8.5×11, 9×14, 9.5×5, 10×14, 10.5×17, 11×53, 11.5×64, 12×44, 12.5×22, 13×23, 13.5×12, 14×24, 14.5×4, 15×36, 16×4, 17×4, 18×6, 19×1, 20×1, 21×1, 22×3, 24×4, 28×1, 30×1, 32×1, 34×3, 40×1
- `FontWeight.*`: w700×72, w600×38, w500×10, w800×6, w400×4
- `GoogleFonts.<family>(`: nunito×8, montserrat×5
- `AppType.<style>`: bodySmall×508, h3×122, eyebrow×92, body×41, labelSmall×21, bodyDense×14, h2×10, price×8, h2Page×7, button×3, h1×2, display×2
- `letterSpacing:` literals: -0.5×1, -0.25×1, 0.4×1, 1×4, 1.1×3, 1.2×5, 1.3×1, 1.4×7, 1.6×3, 2.2×1, 2.8×1

---

## 3. Spacing

**What the numbers say.** `AppSpace.*` is used 971 times (md 16 ×456, sm 8 ×359, lg 24 ×87). `AdminSpacing.*` is used 0 times. Literal numbers are still common:

- 258 of 501 `EdgeInsets` calls contain a number literal; 347 literals in total. 307 of them equal an `AppSpace` step anyway (8 ×69, 12 ×54, 4 ×48, 10 ×44), so they are the token written as a number. 40 are off the scale (3 ×12, 5 ×6, 7 ×5, 14 ×5, 9 ×3, 28 ×2, 1 ×2, 2.5, 15, 18, 30, 40).
- `SizedBox(height/width: <number>)` is written 414 times against 600 with an `AppSpace` token. Of the 345 that are gaps (48 or less), 307 match a scale step and 38 do not (14 ×10, 3 ×5, 5 ×5 and 13 one-off values).
- `spacing:` / `runSpacing:` literals: 43 (6 ×18, 4 ×12, 8 ×12).

Where it concentrates: the files written for the 2026-10-30 redesign use numbers, not tokens. `quotation/admin_quotation_builder.dart` 61 of 69 `EdgeInsets` calls and 45 literal `SizedBox` gaps against 3 tokenised; `quotation/admin_quotation_bookings.dart` 11 of 12 and 22 against 0; `quotation/admin_quotation_masters.dart` 10 of 10; `widgets/admin_sidebar.dart` 10 of 10 with 0 `AppSpace`; `campaign_form_panel.dart` 5 of 5 and 11 literal gaps with 0 `AppSpace`; `campaign_routing_panel.dart` 18 literal gaps against 1. `admin_hotel_desk.dart` is half and half (62 literal gaps, 61 tokenised).

What staff see: page padding is not one value. Section bodies use `EdgeInsets.all(AppSpace.md)` (16) in most screens (`admin_settings.dart:312`), 24 in others, and `ResponsivePage` (`widgets/admin_responsive.dart:154`, which would give 16 on phones and more on desktop) is used by no screen. Card inner padding is `AppSpace.md` (16) in `AdminPanel`, `AppSpace.md + 4` (20) in `dashboard/dashboard_panel.dart:33` and `dashboard_kpi_card.dart:55`, `AppSpace.md + 2` (18) at `admin_finance_saas.dart:211`.

### 3.1 Per-file table

| file | EdgeInsets calls | …with a number literal | AppSpace inside EdgeInsets | SizedBox(h/w: literal) | SizedBox(h/w: AppSpace) | AppSpace.* (all) | AdminSpacing.* | spacing:/runSpacing: literal |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| admin_booking_crm.dart | 3 | 1 | 2 | 2 | 16 | 20 | 0 | 2 |
| admin_content_cms.dart | 9 | 0 | 9 | 5 | 12 | 21 | 0 | 0 |
| admin_crm_insights.dart | 4 | 0 | 4 | 0 | 8 | 14 | 0 | 0 |
| admin_dashboard.dart | 2 | 0 | 2 | 4 | 8 | 10 | 0 | 0 |
| admin_dashboard_home.dart | 7 | 2 | 4 | 4 | 19 | 35 | 0 | 0 |
| admin_delivery.dart | 7 | 3 | 4 | 7 | 6 | 10 | 0 | 0 |
| admin_email_ai.dart | 5 | 0 | 5 | 0 | 18 | 25 | 0 | 0 |
| admin_finance.dart | 27 | 12 | 14 | 12 | 56 | 78 | 0 | 0 |
| admin_finance_saas.dart | 15 | 2 | 13 | 13 | 39 | 57 | 0 | 0 |
| admin_group_tickets.dart | 5 | 1 | 5 | 10 | 17 | 26 | 0 | 0 |
| admin_hotel_desk.dart | 61 | 34 | 22 | 62 | 61 | 93 | 0 | 12 |
| admin_invoices.dart | 7 | 3 | 4 | 11 | 18 | 28 | 0 | 0 |
| admin_journal.dart | 5 | 3 | 3 | 7 | 6 | 16 | 0 | 0 |
| admin_leads.dart | 5 | 1 | 2 | 5 | 24 | 37 | 0 | 2 |
| admin_logs.dart | 4 | 1 | 3 | 1 | 3 | 6 | 0 | 0 |
| admin_marketing.dart | 13 | 8 | 2 | 11 | 6 | 8 | 0 | 2 |
| admin_notify_matrix.dart | 10 | 7 | 13 | 7 | 3 | 18 | 0 | 0 |
| admin_packages.dart | 5 | 1 | 4 | 7 | 24 | 30 | 0 | 0 |
| admin_reconcile.dart | 3 | 2 | 1 | 3 | 3 | 8 | 0 | 0 |
| admin_screen.dart | 8 | 5 | 5 | 11 | 22 | 27 | 0 | 0 |
| admin_services_cms.dart | 1 | 0 | 1 | 2 | 10 | 13 | 0 | 0 |
| admin_settings.dart | 14 | 0 | 11 | 2 | 37 | 50 | 0 | 2 |
| admin_sheets.dart | 4 | 1 | 3 | 5 | 11 | 14 | 0 | 0 |
| admin_staff.dart | 8 | 3 | 5 | 6 | 17 | 22 | 0 | 2 |
| admin_twilio.dart | 5 | 0 | 5 | 0 | 14 | 19 | 0 | 0 |
| admin_visas.dart | 4 | 1 | 3 | 1 | 4 | 7 | 0 | 0 |
| admin_wa_vendor_templates.dart | 12 | 4 | 7 | 6 | 19 | 26 | 0 | 0 |
| admin_whatsapp_templates.dart | 4 | 0 | 4 | 1 | 2 | 6 | 0 | 0 |
| booking_calendar_view.dart | 5 | 4 | 0 | 3 | 2 | 5 | 0 | 1 |
| booking_costing.dart | 3 | 1 | 2 | 2 | 3 | 8 | 0 | 0 |
| booking_detail.dart | 14 | 4 | 9 | 6 | 17 | 28 | 0 | 2 |
| booking_documents_panel.dart | 5 | 2 | 3 | 3 | 5 | 8 | 0 | 0 |
| booking_quick_add.dart | 4 | 2 | 4 | 3 | 8 | 12 | 0 | 0 |
| booking_reports_panel.dart | 6 | 3 | 10 | 2 | 4 | 15 | 0 | 0 |
| booking_service_form.dart | 2 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| campaign_form_panel.dart | 5 | 5 | 0 | 11 | 0 | 0 | 0 | 2 |
| campaign_routing_panel.dart | 6 | 2 | 0 | 18 | 1 | 1 | 0 | 4 |
| dashboard/dashboard_kpi_card.dart | 1 | 1 | 4 | 0 | 2 | 6 | 0 | 0 |
| dashboard/dashboard_panel.dart | 1 | 1 | 1 | 0 | 2 | 3 | 0 | 0 |
| dashboard/dashboard_progress_bar.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| dashboard/dashboard_section_header.dart | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 0 |
| design/admin_tokens.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| finance_statement.dart | 8 | 5 | 5 | 6 | 5 | 14 | 0 | 0 |
| firestore_health.dart | 1 | 1 | 0 | 2 | 0 | 0 | 0 | 0 |
| procurement_settings.dart | 4 | 2 | 2 | 8 | 7 | 9 | 0 | 0 |
| quotation/admin_quotation_bookings.dart | 12 | 11 | 1 | 22 | 0 | 1 | 0 | 1 |
| quotation/admin_quotation_builder.dart | 69 | 61 | 22 | 45 | 3 | 27 | 0 | 3 |
| quotation/admin_quotation_list.dart | 10 | 7 | 1 | 10 | 2 | 5 | 0 | 0 |
| quotation/admin_quotation_masters.dart | 10 | 10 | 0 | 6 | 0 | 0 | 0 | 2 |
| quotation/quotation_new_flow.dart | 10 | 6 | 6 | 10 | 16 | 28 | 0 | 0 |
| quotation/quotation_pdf_actions.dart | 2 | 1 | 0 | 1 | 0 | 0 | 0 | 2 |
| vendor_pipeline_dialogs.dart | 14 | 1 | 2 | 8 | 11 | 17 | 0 | 2 |
| voucher_action.dart | 1 | 1 | 0 | 0 | 1 | 1 | 0 | 0 |
| widgets/admin_nav_config.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_quotation_button.dart | 2 | 2 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_responsive.dart | 1 | 0 | 0 | 0 | 0 | 5 | 0 | 0 |
| widgets/admin_sidebar.dart | 10 | 10 | 0 | 9 | 0 | 0 | 0 | 0 |
| widgets/admin_topbar.dart | 6 | 5 | 1 | 9 | 0 | 1 | 0 | 0 |
| widgets/admin_ui.dart | 12 | 9 | 3 | 8 | 18 | 23 | 0 | 0 |
| widgets/app_table.dart | 15 | 2 | 14 | 4 | 6 | 25 | 0 | 0 |
| widgets/voucher_pdf_button.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| (procurement)/new_request_dialog.dart | 2 | 2 | 0 | 8 | 0 | 0 | 0 | 0 |
| (core/export)/import_preview.dart | 2 | 1 | 1 | 5 | 3 | 4 | 0 | 2 |
| **TOTAL** | **501** | **258** | **251** | **414** | **600** | **971** | **0** | **43** |

### 3.2 Histograms (63 UI files)

- Number literals inside `EdgeInsets.*(…)` (value×count): 0×12, 1×2, 2×31, 2.5×1, 3×12, 4×48, 5×6, 6×27, 7×5, 8×69, 9×3, 10×44, 12×54, 14×5, 15×1, 16×17, 18×1, 24×5, 28×2, 30×1, 40×1
- `SizedBox(height: <literal>)`: 2×17, 3×5, 4×41, 6×48, 7×1, 8×31, 10×2, 12×16, 14×3, 16×8, 20×1, 36×1, 44×1, 48×9, 52×1, 90×1, 260×1, 300×1, 320×1, 420×1
- `SizedBox(width: <literal>)`: 2×1, 4×6, 5×5, 6×54, 7×1, 8×49, 9×2, 10×11, 12×7, 13×1, 14×7, 15×2, 16×4, 18×1, 19×1, 22×1, 26×1, 28×1, 32×2, 36×1, 38×2, 48×1, 52×1, 60×1, 62×1, 64×1, 70×1, 74×1, 84×2, 88×1, 90×3, 92×3, 96×1, 108×1, 110×5, 118×1, 120×5, 130×3, 140×2, 150×6, 160×4, 170×3, 190×1, 200×1, 220×2, 260×2, 280×2, 300×1, 320×2, 380×2, 420×1, 460×1, 520×1, 760×1
- `spacing:` / `runSpacing:` literals: 0×1, 4×12, 6×18, 8×12
- `AppSpace.<step>`: md×456, sm×359, lg×87, xl×25, smd×19, xs×13, sm2×9, xs2×2, xxl×1

---

## 4. Radius, shadow, elevation

**What the numbers say.** `AppRadius.*` 128 uses (sm 12 ×45, md 16 ×37, pill ×25, xs 8 ×19, lg 24 ×2); literal `circular(n)` 31 (8 ×18, 3 ×4, 999 ×3, 6 ×2, 20 ×2, 1, 2); `AdminRadius.*` 0. Shadows: `AppShadows.*` 13, hand-built `BoxShadow(` 3 outside the unused token file (`widgets/admin_sidebar.dart:237`, `widgets/admin_topbar.dart:95`, `quotation/admin_quotation_builder.dart:3664`); `AdminShadow.*` 0. `elevation:` literals 10 (0 ×9, 3 ×1).

Radius and shadow are the most consistent part of the console. The gaps:

1. **Three card recipes.** `AdminPanel` (`widgets/admin_ui.dart:693-711`: `cc.surface`, radius 16, `cc.line`, `AppShadows.rest`), `DashboardPanel` / `DashboardKpiCard` (`dashboard/dashboard_panel.dart:27-31`: `AppColors.surface`, radius 16, `AppColors.line`, `AppShadows.e1`) and Material `Card(` (33 uses; themed to radius 16 with a `lineStrong` border and no shadow, `lib/core/theme/app_theme.dart:230-235`). On top of that, 136 `Container(` + `BoxDecoration` blocks draw their own boxes, and `admin_finance.dart:387` has a private `_PanelCard`. `AdminPanel` has 29 call sites, so most boxes on screen are not it.
2. **The same 8 px radius is written as `8` 18 times** in the quotation files (`quotation/admin_quotation_builder.dart` ×7, `admin_quotation_bookings.dart` ×3, `admin_quotation_masters.dart` ×3, `admin_quotation_list.dart` ×2) and the campaign panels (`campaign_form_panel.dart` ×2, `campaign_routing_panel.dart` ×3) instead of `AppRadius.xs`.
3. **Buttons are radius 8, inputs follow the theme, pills are 999, cards are 16, dialogs are 16** (`lib/core/theme/app_theme.dart:182`, `:273-282`). That is a coherent set; the redesign can keep the numbers and only has to make every surface use them.

### 4.1 Per-file table (files with at least one hit)

| file | circular(literal) | AppRadius.* | AdminRadius.* | BoxShadow( | AppShadows.* | AdminShadow.* | elevation: literal |
|---|---:|---:|---:|---:|---:|---:|---:|
| admin_content_cms.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_dashboard_home.dart | 0 | 2 | 0 | 0 | 1 | 0 | 0 |
| admin_delivery.dart | 0 | 4 | 0 | 0 | 0 | 0 | 0 |
| admin_finance.dart | 0 | 10 | 0 | 0 | 2 | 0 | 1 |
| admin_finance_saas.dart | 0 | 2 | 0 | 0 | 0 | 0 | 0 |
| admin_group_tickets.dart | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| admin_hotel_desk.dart | 3 | 11 | 0 | 0 | 0 | 0 | 0 |
| admin_journal.dart | 0 | 2 | 0 | 0 | 0 | 0 | 0 |
| admin_logs.dart | 0 | 2 | 0 | 0 | 0 | 0 | 0 |
| admin_marketing.dart | 3 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_reconcile.dart | 0 | 2 | 0 | 0 | 0 | 0 | 0 |
| admin_screen.dart | 0 | 5 | 0 | 0 | 0 | 0 | 0 |
| admin_settings.dart | 0 | 3 | 0 | 0 | 0 | 0 | 0 |
| admin_visas.dart | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| admin_wa_vendor_templates.dart | 0 | 2 | 0 | 0 | 0 | 0 | 0 |
| admin_whatsapp_templates.dart | 1 | 3 | 0 | 0 | 0 | 0 | 0 |
| booking_calendar_view.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| campaign_form_panel.dart | 2 | 0 | 0 | 0 | 0 | 0 | 0 |
| campaign_routing_panel.dart | 3 | 0 | 0 | 0 | 0 | 0 | 0 |
| dashboard/dashboard_kpi_card.dart | 0 | 2 | 0 | 0 | 1 | 0 | 0 |
| dashboard/dashboard_panel.dart | 0 | 1 | 0 | 0 | 1 | 0 | 0 |
| dashboard/dashboard_progress_bar.dart | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| design/admin_tokens.dart | 0 | 0 | 0 | 3 | 0 | 0 | 0 |
| finance_statement.dart | 0 | 2 | 0 | 0 | 0 | 0 | 0 |
| procurement_settings.dart | 0 | 2 | 0 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_bookings.dart | 3 | 2 | 0 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_builder.dart | 7 | 22 | 0 | 1 | 3 | 0 | 8 |
| quotation/admin_quotation_list.dart | 2 | 2 | 0 | 0 | 1 | 0 | 0 |
| quotation/admin_quotation_masters.dart | 3 | 0 | 0 | 0 | 0 | 0 | 1 |
| quotation/quotation_new_flow.dart | 0 | 10 | 0 | 0 | 0 | 0 | 0 |
| vendor_pipeline_dialogs.dart | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_quotation_button.dart | 2 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_sidebar.dart | 0 | 4 | 0 | 1 | 0 | 0 | 0 |
| widgets/admin_topbar.dart | 0 | 4 | 0 | 1 | 0 | 0 | 0 |
| widgets/admin_ui.dart | 0 | 14 | 0 | 0 | 3 | 0 | 0 |
| widgets/app_table.dart | 0 | 9 | 0 | 0 | 1 | 0 | 0 |
| (core/export)/import_preview.dart | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| **TOTAL** | **31** | **128** | **0** | **6** | **13** | **0** | **10** |

### 4.2 Histograms

- `BorderRadius.circular(<literal>)` / `Radius.circular(<literal>)`: 1×1, 2×1, 3×4, 6×2, 8×18, 20×2, 999×3
- `AppRadius.<step>`: sm×45, md×37, pill×25, xs×19, lg×2
- `elevation:` literals: 0×9, 3×1
- `blurRadius:` literals: 8×2, 10×1, 16×1, 18×1, 28×1

---

## 5. Buttons and icon-only actions

**What the numbers say (63 UI files).** `FilledButton` 142, `FilledButton.tonal` 3, `OutlinedButton` 100, `TextButton` 158, `IconButton` 148, `ElevatedButton` 0, `GoldButton` 1 (`admin_screen.dart:727`, the public site's button, on the forced password-change screen), `PopupMenuButton` 9, `SegmentedButton` 6, `FilterChip` 10, `ChoiceChip` 5, `ActionChip` 2. 38 calls override the theme with `.styleFrom(`.

Findings:

1. **No rule for which button is the primary one.** Filled, outlined and text buttons are picked per screen. The theme already makes every `FilledButton` navy (`lib/core/theme/app_theme.dart:51-58`), yet 13 call sites restate it with `FilledButton.styleFrom(backgroundColor: cc.ink800)` (`admin_hotel_desk.dart:2314`, `:4094`, `:4553`, `:5303`, `:5577`, `:5678`, `:7893`, `admin_journal.dart:188`, `:352`, `procurement_settings.dart:296`, `widgets/admin_quotation_button.dart:96`, `:104`, `admin_screen.dart:438`). In dark mode `cc.ink800` is the light heading colour (`lib/core/design/tokens.dart:332`, `ink800 = textPrimary; // heading navy ⇄ heading white`), so those 12 console buttons are painted near-white while the rest take the dark theme's accent.
2. **Three sizes of the same button.** Theme default is 16×10 padding (`app_theme.dart:177-180`). The quotation list and bookings rows shrink theirs to 10×8 with `minimumSize: Size.zero` and 12.5 px text (`quotation/admin_quotation_list.dart:828-832`, `:851-855`, `quotation/admin_quotation_bookings.dart:342-346`, `:355-359`); the hotel desk uses `VisualDensity.compact` plus 12 px text (`admin_hotel_desk.dart:4094-4096`, `:5303-5307`); `AppTable` sets a 38 px control height (`widgets/app_table.dart:564-568`); `admin_journal.dart:352-355` enlarges to 24×15.
3. **Destructive buttons are styled three ways.** Red filled (`FilledButton.styleFrom(backgroundColor: cc.error)`, 8 places incl. `widgets/admin_ui.dart:731`, `admin_hotel_desk.dart:3773`, `:5945`, `:7201`, `admin_invoices.dart:372`, `admin_leads.dart:477`, `booking_detail.dart:529`), red text button (`admin_hotel_desk.dart:5081`), red icon only (`Icon(Icons.delete_outline, color: cc.error)` in 10 list rows), and the table's own bulk confirm with a default navy button (`widgets/app_table.dart:716-718`).
4. **148 icon-only buttons.** 126 carry a `tooltip:`; a tooltip needs hover or a long press, so on a phone none of the 148 has a visible name. 22 have no tooltip at all (5.2). 9 more actions sit behind `PopupMenuButton` icons. Only 1 `Semantics`/`semanticLabel` exists in the 63 files.
5. **Tap targets below 44 px.** `IconButton(iconSize: 16)` with default constraints is used for row actions throughout (`admin_content_cms.dart:342-349`, `admin_finance.dart:1673`); `widgets/app_table.dart:522` and `:898` set `minWidth: 34` and `32`; the shrunken row buttons in point 2 use `MaterialTapTargetSize.shrinkWrap`. Only the quotation builder's "Remove line" buttons ask for 44×44 (`quotation/admin_quotation_builder.dart:1559-1566`).
6. **Dark mode is a second, unstyled component set.** `consoleTheme()` (`lib/core/design/console_palette.dart:255-314`, applied at `admin_dashboard.dart:362`) returns `ThemeData.dark().copyWith(...)` with colours, dialog, popup, tooltip and snackbar entries only. None of the console's own button, text-field, card, tab or list-tile themes (`lib/core/theme/app_theme.dart:168-320`: 8 px button radius, 16×10 padding, dense fields, focus ring) are carried over. After "Switch to dark", buttons and fields fall back to Material defaults, so the same screen has different button shapes and field heights in the two modes.

### 5.1 Per-file table (files with at least one hit)

| file | ElevatedButton | FilledButton | FilledButton.tonal | OutlinedButton | TextButton | IconButton | GoldButton | PopupMenuButton | InkWell | GestureDetector | SegmentedButton | ChoiceChip | FilterChip | ActionChip | styleFrom | IconButton w/ tooltip | IconButton NO tooltip |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| admin_booking_crm.dart | 0 | 1 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_content_cms.dart | 0 | 8 | 0 | 2 | 4 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 3 | 2 |
| admin_crm_insights.dart | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 |
| admin_dashboard.dart | 0 | 1 | 0 | 1 | 2 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 1 | 0 |
| admin_dashboard_home.dart | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| admin_email_ai.dart | 0 | 2 | 0 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_finance.dart | 0 | 10 | 0 | 4 | 17 | 17 | 0 | 1 | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 14 | 3 |
| admin_finance_saas.dart | 0 | 7 | 0 | 3 | 3 | 3 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 3 |
| admin_group_tickets.dart | 0 | 3 | 0 | 3 | 2 | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 3 | 1 |
| admin_hotel_desk.dart | 0 | 27 | 1 | 26 | 45 | 25 | 0 | 1 | 2 | 0 | 0 | 3 | 1 | 1 | 16 | 22 | 3 |
| admin_invoices.dart | 0 | 4 | 0 | 3 | 6 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 4 | 1 |
| admin_journal.dart | 0 | 2 | 0 | 1 | 1 | 1 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 2 | 1 | 0 |
| admin_leads.dart | 0 | 4 | 0 | 12 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| admin_logs.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| admin_marketing.dart | 0 | 4 | 0 | 0 | 4 | 8 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 8 | 0 |
| admin_notify_matrix.dart | 0 | 2 | 0 | 0 | 2 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| admin_packages.dart | 0 | 3 | 0 | 3 | 2 | 6 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 5 | 1 |
| admin_screen.dart | 0 | 2 | 0 | 0 | 2 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 0 |
| admin_services_cms.dart | 0 | 4 | 0 | 2 | 3 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 5 | 0 |
| admin_settings.dart | 0 | 5 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| admin_sheets.dart | 0 | 5 | 0 | 2 | 4 | 6 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 6 | 0 |
| admin_staff.dart | 0 | 4 | 0 | 2 | 3 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 5 | 0 |
| admin_twilio.dart | 0 | 3 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_visas.dart | 0 | 2 | 0 | 0 | 2 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| admin_wa_vendor_templates.dart | 0 | 2 | 0 | 2 | 2 | 6 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 6 | 0 |
| admin_whatsapp_templates.dart | 0 | 1 | 0 | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| booking_calendar_view.dart | 0 | 0 | 0 | 0 | 2 | 2 | 0 | 0 | 1 | 0 | 1 | 0 | 1 | 0 | 0 | 2 | 0 |
| booking_costing.dart | 0 | 1 | 0 | 0 | 2 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| booking_detail.dart | 0 | 4 | 0 | 1 | 11 | 4 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 2 | 2 |
| booking_documents_panel.dart | 0 | 0 | 0 | 0 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| booking_quick_add.dart | 0 | 1 | 0 | 2 | 1 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 |
| booking_reports_panel.dart | 0 | 1 | 0 | 1 | 0 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| booking_service_form.dart | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 |
| campaign_form_panel.dart | 0 | 0 | 0 | 0 | 1 | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 3 | 0 |
| campaign_routing_panel.dart | 0 | 0 | 0 | 2 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| finance_statement.dart | 0 | 3 | 1 | 2 | 2 | 1 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 0 | 0 | 1 | 0 |
| firestore_health.dart | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| procurement_settings.dart | 0 | 1 | 0 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| quotation/admin_quotation_bookings.dart | 0 | 3 | 0 | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 1 | 0 |
| quotation/admin_quotation_builder.dart | 0 | 3 | 0 | 8 | 2 | 7 | 0 | 2 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 7 | 0 |
| quotation/admin_quotation_list.dart | 0 | 4 | 0 | 1 | 1 | 3 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 3 | 0 |
| quotation/admin_quotation_masters.dart | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| quotation/quotation_new_flow.dart | 0 | 2 | 0 | 2 | 2 | 3 | 0 | 0 | 1 | 0 | 1 | 0 | 0 | 0 | 1 | 1 | 2 |
| quotation/quotation_pdf_actions.dart | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| vendor_pipeline_dialogs.dart | 0 | 4 | 0 | 0 | 8 | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 3 | 0 |
| voucher_action.dart | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_quotation_button.dart | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| widgets/admin_sidebar.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_topbar.dart | 0 | 0 | 0 | 0 | 0 | 5 | 0 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 5 | 0 |
| widgets/admin_ui.dart | 0 | 2 | 0 | 0 | 1 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| widgets/app_table.dart | 0 | 2 | 1 | 2 | 3 | 5 | 0 | 1 | 2 | 0 | 0 | 0 | 0 | 0 | 3 | 5 | 0 |
| widgets/voucher_pdf_button.dart | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| (procurement)/new_request_dialog.dart | 0 | 1 | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| (core/export)/import_preview.dart | 0 | 2 | 0 | 1 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **TOTAL** | **0** | **142** | **3** | **100** | **158** | **148** | **1** | **9** | **15** | **0** | **6** | **5** | **10** | **2** | **38** | **126** | **22** |

### 5.2 Every `IconButton` with no `tooltip:` (22)

Each line was opened and read. "What it does" is from the `onPressed` body.

| path:line | icon | what it does | visible label nearby |
|---|---|---|---|
| `lib/features/admin/admin_content_cms.dart:342` | `edit_outlined` | opens the item editor | none |
| `lib/features/admin/admin_content_cms.dart:349` | `delete_outline` | deletes a review / FAQ / offer (asks first, "Delete this item?") | none |
| `lib/features/admin/admin_finance.dart:1673` | `edit_outlined` | edits a customer / vendor | none |
| `lib/features/admin/admin_finance.dart:2676` | `close` | removes a vendor-cost row in the file dialog | none |
| `lib/features/admin/admin_finance.dart:2848` | `edit_outlined` | edits a bank / cash account | none |
| `lib/features/admin/admin_finance_saas.dart:560` | `close` | removes a cost line | none |
| `lib/features/admin/admin_finance_saas.dart:733` | `edit_outlined` | edits a custom charge | none |
| `lib/features/admin/admin_finance_saas.dart:739` | `delete_outline` | removes a custom charge (asks first, "Remove charge?") | none |
| `lib/features/admin/admin_group_tickets.dart:685` | `close` | removes a flight segment | none |
| `lib/features/admin/admin_hotel_desk.dart:3646` | `close` | closes the "complete submission" dialog | none |
| `lib/features/admin/admin_hotel_desk.dart:3937` | `close` | closes the request dialog | none |
| `lib/features/admin/admin_hotel_desk.dart:7927` | `edit_outlined` | edits a published hotel | none |
| `lib/features/admin/admin_invoices.dart:1072` | `close` | removes an invoice line | none |
| `lib/features/admin/admin_notify_matrix.dart:100` | `close` | closes "Notification events" | none |
| `lib/features/admin/admin_packages.dart:819` | `close` | removes a row in the package editor | none |
| `lib/features/admin/booking_detail.dart:1006` | `calendar_today_outlined` | opens the date picker | none (its neighbour has tooltip "Clear") |
| `lib/features/admin/booking_detail.dart:1064` | `delete_outline` | removes a deadline | none |
| `lib/features/admin/booking_quick_add.dart:214` | `close` | closes "Add booking" | none |
| `lib/features/admin/booking_reports_panel.dart:108` | `close` | closes "Booking reports" | none |
| `lib/features/admin/booking_service_form.dart:196` | `calendar_today_outlined` | opens the date picker | none (its neighbour has tooltip "Clear") |
| `lib/features/admin/quotation/quotation_new_flow.dart:533` | `remove` | passenger count minus | the count between the two buttons |
| `lib/features/admin/quotation/quotation_new_flow.dart:541` | `add` | passenger count plus | the count between the two buttons |

The close-a-dialog button itself is inconsistent: five dialogs have an unlabelled X in the title row (above), most `AlertDialog`s have only a "Cancel" text button, and `admin_dashboard.dart` uses a tooltipped X.

### 5.3 Custom button-like classes

- `lib/features/admin/campaign_form_panel.dart`: _Pill
- `lib/features/admin/quotation/admin_quotation_builder.dart`: _ActionBar
- `lib/features/admin/quotation/quotation_pdf_actions.dart`: QuotationPdfActions
- `lib/features/admin/widgets/admin_quotation_button.dart`: AdminQuotationButton
- `lib/features/admin/widgets/admin_topbar.dart`: _TrailButton
- `lib/features/admin/widgets/admin_ui.dart`: StatusPill
- `lib/features/admin/widgets/app_table.dart`: AppBulkAction
- `lib/features/admin/widgets/voucher_pdf_button.dart`: VoucherPdfDownloadButton

---

## 6. Feedback: snackbars, dialogs, confirmations

**What the numbers say (63 UI files).** 157 `SnackBar(`, 113 `showDialog(`, 92 `AlertDialog(`, 11 `Dialog(`, 4 `SimpleDialog(`, 1 `showModalBottomSheet(` (`widgets/app_table.dart:985`), 21 `confirmDialog(` (20 call sites + the definition), 41 `runGuarded(` (40 call sites), 12 date pickers, 0 `MaterialBanner`. There is no toast helper for the whole console: three files define a private `_snack(` (28 calls: `admin_wa_vendor_templates.dart` 13, `admin_email_ai.dart` 9, `admin_twilio.dart` 6), the other 129 snackbars are written inline as `ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(…)))`.

Findings:

1. **Success and failure look the same most of the time.** Of 157 snackbars, 29 set the error colour (`backgroundColor: cc.error`), 2 pick a colour conditionally, 0 set a success colour and 126 use the default navy bar (`lib/core/theme/app_theme.dart:302-311`). A failed save and "Saved" are the same bar in, for example, `admin_staff.dart` (8 snackbars, 0 coloured), `admin_finance_saas.dart` (4, 0), `(procurement)/new_request_dialog.dart` (4, 0), `quotation/admin_quotation_builder.dart` (5, 0).
2. **48 snackbars print the raw exception.** The shared helper does it too: `widgets/admin_ui.dart:769` shows `'Failed: $e'` for every non-permission error from all 40 `runGuarded` call sites. Other examples staff will read: `admin_screen.dart:53` `'Auth error: $e'` (a full-screen message, not a snackbar); `admin_leads.dart:624` `'Delete failed: $e — you are signed in as $who; deleting leads needs the Super Admin account.'`; `admin_hotel_desk.dart:3819` and `admin_invoices.dart:394` the same pattern; `admin_content_cms.dart:186`, `:887`, `:1132`, `admin_finance_saas.dart:797`, `:1071`, `admin_hotel_desk.dart:6522`, `:8015`, `vendor_pipeline_dialogs.dart:270`, `:1162` `'Nothing was saved: $e'`; `admin_staff.dart:283` `'Could not send the reset email: $e'`; `admin_hotel_desk.dart:994` `'The Gateway refused it: $e'`. In all 63 files, 133 string literals interpolate `$e` / `$err` / `$error`. Per-file counts of raw-error snackbars: `admin_hotel_desk.dart` 13, `vendor_pipeline_dialogs.dart` 6, `admin_content_cms.dart` 3, `admin_finance.dart` 3, `admin_invoices.dart` 3, `admin_staff.dart` 3.
3. **No snackbar offers Undo or any action** (0 of 157 have `action:`), including after deletes and discards.
4. **Silent success.** `runGuarded` only confirms when a `success:` text is passed (`widgets/admin_ui.dart:755-758`; its doc comment at `:742` says "success is quiet"). Immediate toggles such as Suspend (`admin_staff.dart:287-301`), Disable (`admin_sheets.dart:386-395`, `admin_services_cms.dart:567-575`) and the logo "Reset to default" (`admin_settings.dart:299-307`, which writes its result into a text line below the buttons instead of a snackbar) give no toast.
5. **Two confirmation patterns.** `confirmDialog()` (`widgets/admin_ui.dart:715-740`: title, message, "Cancel" + red confirm button whose default label is "Delete") has 20 call sites. 10 more confirmations are hand-built `AlertDialog`s with their own wording and button styles: `admin_finance.dart:815` ("Void this voucher?"), `admin_hotel_desk.dart:3761`, `:4857` ("Remove media?"), `:5921`, `:7166`, `:7192`, `admin_invoices.dart:339`, `admin_leads.dart:443`, `booking_detail.dart:492-493` ("Cancel this booking?"), `widgets/app_table.dart:706` (bulk actions: "Delete 4 rows?").
6. **Dialog shells vary.** 92 `AlertDialog`, 11 `Dialog`, 4 `SimpleDialog` (the lead-status and assign pickers, `admin_leads.dart:563`, `:1690`, `:1709`, and `admin_invoices.dart:831`). Titles are `Text` in the theme's 18 px `h3` or hand-set at 16 or 17 px (`admin_hotel_desk.dart:3644-3645`, `:3933-3934`); five dialogs add their own X (5.2), the rest close with "Cancel" (60 "Cancel" labels in the 63 files).

### 6.1 Per-file table (files with at least one hit)

| file | ScaffoldMessenger | SnackBar | showDialog | AlertDialog | Dialog | SimpleDialog | showModalBottomSheet | confirmDialog | runGuarded | showDatePicker | dialogWidth |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| admin_content_cms.dart | 8 | 8 | 4 | 4 | 0 | 0 | 0 | 1 | 4 | 0 | 4 |
| admin_dashboard.dart | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| admin_dashboard_home.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_email_ai.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_finance.dart | 11 | 11 | 15 | 10 | 1 | 0 | 0 | 1 | 3 | 3 | 8 |
| admin_finance_saas.dart | 4 | 4 | 3 | 3 | 0 | 0 | 0 | 2 | 4 | 0 | 3 |
| admin_group_tickets.dart | 1 | 1 | 1 | 1 | 0 | 0 | 0 | 1 | 2 | 0 | 1 |
| admin_hotel_desk.dart | 35 | 39 | 33 | 26 | 3 | 0 | 0 | 1 | 2 | 0 | 14 |
| admin_invoices.dart | 5 | 5 | 4 | 3 | 0 | 1 | 0 | 2 | 1 | 0 | 2 |
| admin_journal.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| admin_leads.dart | 7 | 7 | 9 | 4 | 2 | 3 | 0 | 1 | 8 | 1 | 3 |
| admin_marketing.dart | 10 | 10 | 2 | 2 | 0 | 0 | 0 | 1 | 0 | 0 | 2 |
| admin_notify_matrix.dart | 0 | 0 | 2 | 1 | 1 | 0 | 0 | 0 | 2 | 0 | 2 |
| admin_packages.dart | 3 | 3 | 1 | 1 | 0 | 0 | 0 | 2 | 1 | 0 | 1 |
| admin_screen.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_services_cms.dart | 1 | 1 | 3 | 3 | 0 | 0 | 0 | 1 | 3 | 0 | 3 |
| admin_settings.dart | 9 | 9 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_sheets.dart | 3 | 3 | 4 | 4 | 0 | 0 | 0 | 1 | 4 | 0 | 4 |
| admin_staff.dart | 6 | 8 | 3 | 3 | 0 | 0 | 0 | 2 | 1 | 0 | 2 |
| admin_twilio.dart | 1 | 1 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_visas.dart | 1 | 1 | 1 | 1 | 0 | 0 | 0 | 1 | 1 | 0 | 1 |
| admin_wa_vendor_templates.dart | 2 | 2 | 2 | 2 | 0 | 0 | 0 | 1 | 0 | 0 | 2 |
| admin_whatsapp_templates.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| booking_costing.dart | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 0 | 1 | 0 | 1 |
| booking_detail.dart | 1 | 1 | 5 | 6 | 0 | 0 | 0 | 1 | 1 | 2 | 6 |
| booking_documents_panel.dart | 2 | 2 | 1 | 0 | 1 | 0 | 0 | 0 | 1 | 0 | 0 |
| booking_quick_add.dart | 1 | 1 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 2 |
| booking_reports_panel.dart | 0 | 0 | 1 | 0 | 1 | 0 | 0 | 0 | 1 | 0 | 1 |
| booking_service_form.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| finance_statement.dart | 0 | 0 | 3 | 2 | 1 | 0 | 0 | 0 | 0 | 1 | 2 |
| procurement_settings.dart | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| quotation/admin_quotation_builder.dart | 5 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| quotation/admin_quotation_list.dart | 2 | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| quotation/quotation_new_flow.dart | 0 | 0 | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 1 | 0 |
| quotation/quotation_pdf_actions.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| vendor_pipeline_dialogs.dart | 13 | 13 | 5 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| voucher_action.dart | 1 | 2 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_ui.dart | 2 | 2 | 1 | 1 | 0 | 0 | 0 | 1 | 1 | 0 | 1 |
| widgets/app_table.dart | 1 | 1 | 1 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| (procurement)/new_request_dialog.dart | 4 | 4 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| (core/export)/import_preview.dart | 3 | 3 | 2 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **TOTAL** | **148** | **157** | **113** | **92** | **11** | **4** | **1** | **21** | **41** | **12** | **71** |

### 6.2 Destructive actions and whether they confirm

Method: every on-screen label or tooltip containing Delete / Remove / Void / Cancel / Clear / Revoke / Reset / Archive / Discard / Disable / Suspend / Reject / Disconnect / Sign out was listed (166 strings; 60 of them are the "Cancel" button of a dialog), and every handler was opened and read.

**A. Saved the moment it is pressed, with NO confirmation (11).**

| path:line | label staff see | what the press does |
|---|---|---|
| `lib/features/admin/booking_costing.dart:176-181` then `:210-214` | X icon, tooltip "Remove this cost" | `_removeCost` saves the booking without that cost line straight away; no confirm, no success message |
| `lib/features/admin/admin_staff.dart:287-301` | toggle icon, tooltip "Suspend" / "Activate" | `repo.saveDoc('staff', u.email, {'enabled': !u.enabled})`; a colleague loses access on one tap, no confirm, no toast |
| `lib/features/admin/admin_marketing.dart:363-368` then `:391` | pause icon, tooltip `Pause (page shows "promotion ended")` | `_setStatus(p, 'paused')` takes a live ad landing page down at once (Publish, just above at `:349-359`, does ask) |
| `lib/features/admin/admin_marketing.dart:375-385` | archive icon, tooltip "Archive" / "Restore" | `_setStatus(p, 'archived')` at once |
| `lib/features/admin/admin_settings.dart:366-369` then `:299-307` | "Reset to default" | deletes the uploaded company logo (`saveBranding({'logoData': null})`) at once |
| `lib/features/admin/admin_sheets.dart:386-395` | toggle icon, tooltip "Disable" / "Enable" | stops a Google Sheets lead import at once |
| `lib/features/admin/admin_services_cms.dart:567-575` | eye icon, tooltip "Disable (hide from site)" | hides a service / rate from the public website at once |
| `lib/features/admin/admin_content_cms.dart:329-341` | eye icon (visibility toggle) | hides a review / FAQ / offer from the public website at once |
| `lib/features/admin/quotation/admin_quotation_builder.dart:1118-1124` | "Discard" (autosaved-draft banner) | `_draftStore.clear(...)`: the autosaved draft is gone, no confirm, no undo |
| `lib/features/admin/quotation/admin_quotation_list.dart:768-774` then `:325-328` | "Discard draft" (red text) | same: clears the autosaved draft at once |
| `lib/features/admin/admin_dashboard.dart:459`, `:566` (via `widgets/admin_topbar.dart:326`), `admin_screen.dart:734` | "Sign out" | signs out at once (low risk: the quotation builder autosaves) |

The two draft rows touch a KEEP item ("autosave drafts with restore"): keep the feature, add a confirm or an Undo.

**B. Removes a row inside an open form; nothing is saved until the form's own Save, but typed data is lost with no undo (19).**
`admin_finance.dart:2676` (cost row), `admin_finance.dart:1304` ("Remove attachment"), `admin_finance_saas.dart:560` (cost line), `admin_group_tickets.dart:685` (flight segment), `admin_invoices.dart:1072` (invoice line), `admin_packages.dart:819` (row), `admin_journal.dart:297-303` ("Remove line"), `admin_marketing.dart:1437` ("Remove tier"), `:1484` ("Remove FAQ"), `admin_hotel_desk.dart:1833` ("Remove this deal"), `booking_detail.dart:1064` (deadline), `campaign_form_panel.dart:302` ("Remove this question"), `campaign_routing_panel.dart:485-490` ("Disconnect" the campaign sheet), `quotation/admin_quotation_builder.dart:1559-1570`, `:1722`, `:1839`, `:2014` ("Remove line" for hotel / visa / transport / service lines), `:2504-2510` ("Remove payment"), `admin_whatsapp_templates.dart:176` ("Reset this template"), `admin_notify_matrix.dart:158-162` ("Reset all to defaults").

**C. Confirmed before acting (the pattern to keep), 30 found.**

Through `confirmDialog()` (20 call sites): `admin_content_cms.dart:355` ("Delete this item?"), `admin_finance.dart:2703` ("Delete file {no}?"), `admin_finance_saas.dart:747` ("Remove charge?"), `:1135` ("Move {amount} out of Sales?"), `admin_group_tickets.dart:303` ("Delete group ticket?"), `admin_hotel_desk.dart:4173` ("Cancel {number}?"), `admin_invoices.dart:747` ("Cancel {number}?"), `:781` ("Delete {number}?"), `admin_leads.dart:1438` ("Delete lead?"), `admin_marketing.dart:349` ("Publish /promo/{slug}?"), `admin_packages.dart:287` (`Delete "{title}"?`), `:699` ("Save with no price?"), `admin_services_cms.dart:588`, `admin_sheets.dart:401` ("Remove sheet connection?"), `admin_staff.dart:309` ("Delete {email}?"), `:441` ("Create development test users?"), `admin_visas.dart:231` ("Reset {country} to defaults?"), `admin_wa_vendor_templates.dart:864` ("Delete this template?"), `admin_whatsapp_templates.dart:114` ("Reset all templates?"), `booking_detail.dart:233` ("Refund handed back?").

Through hand-built dialogs (10): `admin_finance.dart:815` ("Void this voucher?"), `admin_hotel_desk.dart:3761` ("Delete {number}?"), `:4857` ("Remove media?"), `:5921` ("Delete {vendor}?", button "Delete permanently"), `:7166` ("Revoke this vendor's access?"), `:7192` (`Turn off "{what}" for {name}?`), `admin_invoices.dart:339`, `admin_leads.dart:443` (bulk delete), `booking_detail.dart:492-493` ("Cancel this booking?"), `widgets/app_table.dart:703-720` (any destructive bulk action).

Wording is not uniform: confirm buttons read "Delete", "Delete permanently", "Remove", "Void", "Revoke", "Turn it off", "Cancel request", "Cancel invoice", "Cancel booking", "Reset", "Reset all"; and "Cancel" is both the dismiss button of every dialog and the name of a destructive action on bookings, invoices and requests (`booking_detail.dart:124`, `:531`; `admin_invoices.dart:743`, `:767`).

---

## 7. Loading, error and empty states

**What the numbers say (63 UI files).**

| pattern | count | where |
|---|---:|---|
| `AsyncSection` (skeleton while loading, "Could not load …" + "Try again" on error) | 25 call sites in 17 files | the standard, defined at `widgets/admin_ui.dart:339-389` |
| `ConsoleTableSkeleton` used directly | 2 | `quotation/admin_quotation_list.dart:488`, `quotation/admin_quotation_bookings.dart:273` |
| `CircularProgressIndicator` | 25 | 6 are a bare centred spinner for a whole page or dialog; 19 are busy marks inside buttons, in two stroke widths (2 and 2.5) |
| `LinearProgressIndicator` | 8 | `quotation/admin_quotation_builder.dart:528`, `:2680`, `:3365`; `quotation/admin_quotation_list.dart:730`; `quotation/admin_quotation_bookings.dart:727`; `admin_dashboard_home.dart:551` (activity feed); `admin_leads.dart:1404` (lead notes); `widgets/admin_ui.dart:230` (`AppMeter`) |
| `.when(` written by hand | 4 | `admin_dashboard_home.dart:550`, `admin_leads.dart:1401`, `admin_screen.dart:49-53`, and inside `AsyncSection` |
| Provider read that falls back silently: `ref.watch(x).value ?? const []` and the like | 106 | `admin_finance.dart` 34, `admin_hotel_desk.dart` 29, then 23 other files |
| `EmptyState` widget | 14 call sites in 12 files | `widgets/admin_ui.dart:644-690` |
| `FutureBuilder` / `StreamBuilder` | 2 / 2 | `admin_hotel_desk.dart`, `admin_leads.dart`, `booking_detail.dart` |

Findings:

1. **Most data on screen has no loading or error state at all.** 106 reads take the value "or an empty list". While the data is still loading, and also when the read fails, the screen shows whatever it shows for "nothing there". Examples: `admin_finance.dart:114`, `:216` (`ref.watch(finAccountsProvider).value ?? const []`), `:230-231`, `:452-453`, `:922-923`. In those two files a slow or failed load of customers, vendors or accounts looks like an empty company. Only 25 places use the designed loading / error pair.
2. **Six whole-page or whole-dialog loads show a bare spinner instead of the skeleton**: `admin_screen.dart:51` (app start), `admin_leads.dart:1543` (lead documents), `admin_hotel_desk.dart:3319`, `quotation/admin_quotation_masters.dart:198`, `admin_whatsapp_templates.dart:93`, `booking_detail.dart:68`.
3. **Error text is written per place and usually ends with the raw error.** `AsyncSection` itself renders "Could not load {what}" then `'A connection problem, not lost data. $e'` (`widgets/admin_ui.dart:367-373`). The hand-written ones: `admin_dashboard_home.dart:552-556` ("Your account cannot read the activity feed." / "Could not load the activity feed — …"), `admin_leads.dart:1405-1409`, `admin_screen.dart:53` (`'Auth error: $e'` on an otherwise blank page). 24 of the 25 `AsyncSection` call sites pass `onRetry`, so "Try again" exists there; no hand-written error has a retry.
4. **Six empty-state builders plus loose text.** `EmptyState` (icon, title, message, optional action; 14 uses), `AppTable`'s own (`widgets/app_table.dart:207` "Nothing here yet", `:946` `Nothing matches "{search}"`, `:970` "Clear the search"), `_DashboardEmpty` (`admin_dashboard_home.dart:872`), `_emptyBlock` (`quotation/admin_quotation_builder.dart`), `_emptyNote` (`admin_logs.dart`), `_empty` (`admin_delivery.dart`), and plain `Text('No … yet')` everywhere else (7.3). Only the `EmptyState` and `AppTable` versions can carry a "what to do next" button; 7 of the 14 `EmptyState` uses pass an `action`.

### 7.1 Per-file table (files with at least one hit)

| file | CircularProgressIndicator | LinearProgressIndicator | Skeleton | AsyncSection | when | maybeWhen | EmptyState | FutureBuilder | StreamBuilder | hasError | isLoading | valueOrNull |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| admin_booking_crm.dart | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_content_cms.dart | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_crm_insights.dart | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_dashboard.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 0 |
| admin_dashboard_home.dart | 0 | 1 | 0 | 1 | 1 | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| admin_finance.dart | 0 | 0 | 0 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_group_tickets.dart | 0 | 0 | 0 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| admin_hotel_desk.dart | 8 | 0 | 0 | 2 | 0 | 0 | 1 | 1 | 1 | 1 | 1 | 0 |
| admin_invoices.dart | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_journal.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_leads.dart | 1 | 1 | 0 | 1 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| admin_logs.dart | 0 | 0 | 0 | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_marketing.dart | 0 | 0 | 0 | 1 | 0 | 0 | 1 | 0 | 0 | 1 | 0 | 0 |
| admin_packages.dart | 0 | 0 | 0 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| admin_screen.dart | 3 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_sheets.dart | 1 | 0 | 0 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| admin_staff.dart | 0 | 0 | 0 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| admin_visas.dart | 0 | 0 | 0 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| admin_wa_vendor_templates.dart | 4 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_whatsapp_templates.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| booking_calendar_view.dart | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| booking_detail.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 2 | 0 | 0 |
| booking_documents_panel.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| booking_reports_panel.dart | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| campaign_routing_panel.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| finance_statement.dart | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_bookings.dart | 0 | 1 | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_builder.dart | 0 | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_list.dart | 1 | 1 | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_masters.dart | 1 | 0 | 0 | 0 | 0 | 0 | 3 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_ui.dart | 0 | 1 | 5 | 1 | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| (core/export)/import_preview.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **TOTAL** | **25** | **8** | **7** | **26** | **4** | **0** | **15** | **2** | **2** | **7** | **3** | **0** |

### 7.2 Every `.when(` and what its `loading:` / `error:` renders

- `lib/features/admin/admin_dashboard_home.dart:550` loading: `() => const LinearProgressIndicator()` · error: `(e, _) => Text( e.toString().contains('permission-denied') ? 'Your account cannot read the ' 'activity feed.' : 'Could not load the activity feed — ' `
- `lib/features/admin/admin_leads.dart:1401` loading: `() => const Padding( padding: EdgeInsets.all(8), child: LinearProgressIndicator())` · error: `(e, _) => Text( e.toString().contains('permission-denied') ? 'Your account cannot read this lead\'s notes.' : 'Could not load the notes — a connection`
- `lib/features/admin/admin_screen.dart:41` loading: `() => const Scaffold(body: Center(child: CircularProgressIndicator()))` · error: `(e, _) => Scaffold(body: Center(child: Text('Auth error: $e')))`
- `lib/features/admin/widgets/admin_ui.dart:355` loading: `() => const _ConsoleSkeleton(key: ValueKey('console-skeleton'))` · error: `(e, _) => Center( child: ConstrainedBox( constraints: const BoxConstraints(maxWidth: 420), child: Column(mainAxisSize: MainAxisSize.min, children: [ I`

### 7.3 Ad-hoc empty-state strings

Every string literal in the 63 UI files that starts with "No ", "Nothing", "None" or contains the word "yet" (143). Not all are empty states: some are status values ("No invoice yet", "Nothing paid"), validation or result messages ("Nothing was saved: $e", 9 times) and tooltips ("Nothing to go back to"). They are listed together because the redesign needs one voice for all of them.

Wording families in use today for the same idea: "No {things} yet" (about 30), "No {things} yet — {what to do}" (about 12), "Nothing yet." / "Nothing yet — …" (5), "Nothing here" / "Nothing here yet" (2), "None recorded." / "None attached." (3), "No data yet." (1), "No entries yet" (2), "No {things} found." (3), "Nothing matches …" (2), "Nothing due — clear desk!" (1), "No failed emails on record. 🎉" (1, an emoji that depends on a runtime font download).

- `lib/features/admin/admin_booking_crm.dart:65` "No invoice yet"
- `lib/features/admin/admin_booking_crm.dart:66` "Nothing paid"
- `lib/features/admin/admin_booking_crm.dart:101` "No travel date"
- `lib/features/admin/admin_booking_crm.dart:364` "Nothing needs attention"
- `lib/features/admin/admin_booking_crm.dart:365` "Nothing here"
- `lib/features/admin/admin_booking_crm.dart:367` "No confirmed booking has an overdue task, a"
- `lib/features/admin/admin_booking_crm.dart:370` "No booking matches this view."
- `lib/features/admin/admin_booking_crm.dart:410` "no supplier reference yet"
- `lib/features/admin/admin_content_cms.dart:186` "Nothing was saved: $e"
- `lib/features/admin/admin_content_cms.dart:301` "Nothing yet — the site shows its built-in"
- `lib/features/admin/admin_content_cms.dart:586` "No logo yet — a monogram badge is shown instead"
- `lib/features/admin/admin_content_cms.dart:887` "Nothing was saved: $e"
- `lib/features/admin/admin_content_cms.dart:1132` "Nothing was saved: $e"
- `lib/features/admin/admin_crm_insights.dart:145` "No CRM activity yet today."
- `lib/features/admin/admin_crm_insights.dart:237` "No data yet."
- `lib/features/admin/admin_dashboard.dart:451` "department yet. Ask the Super Admin to add"
- `lib/features/admin/admin_dashboard.dart:673` "Nothing matches that filter."
- `lib/features/admin/admin_dashboard.dart:674` "Nothing yet — leads, bookings, deadlines,"
- `lib/features/admin/admin_dashboard_home.dart:480` "No leads yet — campaigns that"
- `lib/features/admin/admin_dashboard_home.dart:524` "Nothing due — clear desk!"
- `lib/features/admin/admin_dashboard_home.dart:583` "No activity yet."
- `lib/features/admin/admin_delivery.dart:195` "No suppliers yet. Add them under Vendors."
- `lib/features/admin/admin_delivery.dart:210` "Nothing distributed yet. This fills in once the Cloud"
- `lib/features/admin/admin_delivery.dart:225` "No pulls recorded yet. The server pulls on the"
- `lib/features/admin/admin_delivery.dart:258` "No sheet endpoint set — requests reach them by WhatsApp only,"
- `lib/features/admin/admin_delivery.dart:281` "Configured, not yet contacted"
- `lib/features/admin/admin_finance.dart:305` "No sales vouchers this month yet."
- `lib/features/admin/admin_finance.dart:600` "No vouchers yet — use "New Voucher" to record"
- `lib/features/admin/admin_finance.dart:1592` "No vendors yet — add your airlines,"
- `lib/features/admin/admin_finance.dart:1596` "No agents yet — add your B2B sub-agents"
- `lib/features/admin/admin_finance.dart:1599` "No customers yet. Customers appear"
- `lib/features/admin/admin_finance.dart:2051` "No entries yet"
- `lib/features/admin/admin_finance.dart:2121` "No website bookings yet."
- `lib/features/admin/admin_finance.dart:3035` "No entries yet"
- `lib/features/admin/admin_finance_saas.dart:371` "No packages or rates found."
- `lib/features/admin/admin_finance_saas.dart:720` "No custom charges yet — e.g. "Service Fee 2%","
- `lib/features/admin/admin_finance_saas.dart:797` "Nothing was saved: $e"
- `lib/features/admin/admin_finance_saas.dart:1071` "Nothing was saved: $e"
- `lib/features/admin/admin_finance_saas.dart:1196` "Nothing was changed: $_error"
- `lib/features/admin/admin_finance_saas.dart:1208` "Nothing to repair. ${plan.alreadyCorrect}"
- `lib/features/admin/admin_finance_saas.dart:1314` "No finance sub-users configured yet."
- `lib/features/admin/admin_group_tickets.dart:183` "No group tickets yet"
- `lib/features/admin/admin_hotel_desk.dart:352` "No "Request No" column. Found:"
- `lib/features/admin/admin_hotel_desk.dart:648` "Not set up yet. Create the sheet (one"
- `lib/features/admin/admin_hotel_desk.dart:832` "Not set up yet. Nothing is lost while it"
- `lib/features/admin/admin_hotel_desk.dart:1123` "Google Gateway fallback (no SMTP vault yet)"
- `lib/features/admin/admin_hotel_desk.dart:2469` "No requests here yet."
- `lib/features/admin/admin_hotel_desk.dart:2490` "No requests here yet."
- `lib/features/admin/admin_hotel_desk.dart:2727` "none yet"
- `lib/features/admin/admin_hotel_desk.dart:3093` "No result after ${_waitFor.inSeconds}s. The send WAS"
- `lib/features/admin/admin_hotel_desk.dart:3132` "No enabled vendor covers "${r.service}". Add one"
- `lib/features/admin/admin_hotel_desk.dart:3217` "Nothing reached any vendor."
- `lib/features/admin/admin_hotel_desk.dart:3277` "No eligible vendor for ${r.service} — configure one"
- `lib/features/admin/admin_hotel_desk.dart:3387` "No fan-out record yet"
- `lib/features/admin/admin_hotel_desk.dart:3401` "No vendor WhatsApp recorded"
- `lib/features/admin/admin_hotel_desk.dart:3424` "No quotation yet"
- `lib/features/admin/admin_hotel_desk.dart:3442` "Not yet delivered to the customer"
- `lib/features/admin/admin_hotel_desk.dart:3683` "None attached."
- `lib/features/admin/admin_hotel_desk.dart:4046` "No quotations yet. Sync vendor sheets or"
- `lib/features/admin/admin_hotel_desk.dart:4326` "No customer voucher issued yet"
- `lib/features/admin/admin_hotel_desk.dart:4842` "not filed yet"
- `lib/features/admin/admin_hotel_desk.dart:4984` "No customer email on this request"
- `lib/features/admin/admin_hotel_desk.dart:5316` "no flight details yet"
- `lib/features/admin/admin_hotel_desk.dart:5332` "no flight details yet"
- `lib/features/admin/admin_hotel_desk.dart:5687` "No vendors yet — add your first supplier."
- `lib/features/admin/admin_hotel_desk.dart:5855` "No endpoint URL saved for this vendor."
- `lib/features/admin/admin_hotel_desk.dart:5930` "This supplier has given no quotations yet."
- `lib/features/admin/admin_hotel_desk.dart:6048` "in yet, or is quoting against old references."
- `lib/features/admin/admin_hotel_desk.dart:6522` "Nothing was saved: $e"
- `lib/features/admin/admin_hotel_desk.dart:6671` "No service tabs found on this sheet."
- `lib/features/admin/admin_hotel_desk.dart:6779` "where it got to. Do NOT press Sync tabs again yet."
- `lib/features/admin/admin_hotel_desk.dart:7390` "No owner"
- `lib/features/admin/admin_hotel_desk.dart:7623` "No sheet yet. "Create sheet" builds one with a"
- `lib/features/admin/admin_hotel_desk.dart:7902` "No hotels published yet."
- `lib/features/admin/admin_hotel_desk.dart:8015` "Nothing was saved: $e"
- `lib/features/admin/admin_hotel_desk.dart:8104` "No sync failures recorded."
- `lib/features/admin/admin_invoices.dart:296` "No documents yet"
- `lib/features/admin/admin_leads.dart:401` "No leads match the filters"
- `lib/features/admin/admin_leads.dart:584` "None of the selected leads can be changed"
- `lib/features/admin/admin_leads.dart:1547` "No documents were uploaded with this booking."
- `lib/features/admin/admin_logs.dart:211` "No failed emails on record. 🎉"
- `lib/features/admin/admin_logs.dart:212` "No emails attempted yet. Quotation emails land here the"
- `lib/features/admin/admin_logs.dart:254` "No failed Gateway jobs on record."
- `lib/features/admin/admin_logs.dart:255` "No Gateway actions run yet. Every admin button that talks"
- `lib/features/admin/admin_logs.dart:307` "No failed staff notification deliveries on record."
- `lib/features/admin/admin_logs.dart:308` "No staff notifications delivered yet. Each event\'s"
- `lib/features/admin/admin_logs.dart:366` "not processed yet"
- `lib/features/admin/admin_logs.dart:414` "No failed internal messages on record."
- `lib/features/admin/admin_marketing.dart:156` "No campaigns yet"
- `lib/features/admin/admin_packages.dart:152` "No packages in the backend yet"
- `lib/features/admin/admin_reconcile.dart:155` "No entries on this account yet."
- `lib/features/admin/admin_screen.dart:124` "— nothing is wrong yet."
- `lib/features/admin/admin_services_cms.dart:529` "Nothing yet — add one."
- `lib/features/admin/admin_settings.dart:548` "Needs the mobile app — not live yet."
- `lib/features/admin/admin_settings.dart:648` "Nothing is delivered for "${ev.label}"."
- `lib/features/admin/admin_settings.dart:803` "No Meta Pixel"
- `lib/features/admin/admin_sheets.dart:177` "Nothing was written — this test is read-only."
- `lib/features/admin/admin_sheets.dart:251` "No sheets connected yet"
- `lib/features/admin/admin_staff.dart:179` "No users yet"
- `lib/features/admin/admin_staff.dart:276` "${u.email} has no login yet — create the"
- `lib/features/admin/admin_visas.dart:61` "No visas configured yet"
- `lib/features/admin/admin_wa_vendor_templates.dart:292` "Nothing to create — every event already has an"
- `lib/features/admin/admin_wa_vendor_templates.dart:319` "Saved. Meta has not approved it yet — it will be"
- `lib/features/admin/admin_wa_vendor_templates.dart:693` "No customer name, phone or email is ever"
- `lib/features/admin/admin_wa_vendor_templates.dart:705` "Nothing registered yet. Approve a template in"
- `lib/features/admin/booking_calendar_view.dart:248` "Nothing on this day"
- `lib/features/admin/booking_calendar_view.dart:249` "No service starts, no deadline and no task falls here."
- `lib/features/admin/booking_costing.dart:124` "None recorded."
- `lib/features/admin/booking_costing.dart:146` "estimate — no invoice yet"
- `lib/features/admin/booking_detail.dart:275` "No invoice raised yet. The figures below are"
- `lib/features/admin/booking_detail.dart:279` "Nothing is owed on it — the figures"
- `lib/features/admin/booking_detail.dart:363` "Nothing recorded yet. Add the flight, hotel or visa that"
- `lib/features/admin/booking_detail.dart:766` "Nothing yet."
- `lib/features/admin/booking_detail.dart:1056` "None recorded."
- `lib/features/admin/booking_reports_panel.dart:258` "Nothing in this report"
- `lib/features/admin/campaign_routing_panel.dart:237` "No vendors found. Add them in Procurement Desk › Vendors."
- `lib/features/admin/campaign_routing_panel.dart:336` "No staff accounts to assign to yet."
- `lib/features/admin/finance_statement.dart:378` "No ${_visasOnly ? 'visa ' : ''}vouchers for"
- `lib/features/admin/procurement_settings.dart:76` "WE picked their price to quote the customer. Nothing is sold yet —"
- `lib/features/admin/quotation/admin_quotation_bookings.dart:321` "No bookings yet"
- `lib/features/admin/quotation/admin_quotation_bookings.dart:671` "that does not exist yet."
- `lib/features/admin/quotation/admin_quotation_bookings.dart:774` "No confirmed quotations match — type the number below."
- `lib/features/admin/quotation/admin_quotation_builder.dart:535` "loaded here yet, so the fields below start blank."
- `lib/features/admin/quotation/admin_quotation_builder.dart:1522` "No hotel lines yet — add the first below."
- `lib/features/admin/quotation/admin_quotation_builder.dart:1697` "No visa lines yet."
- `lib/features/admin/quotation/admin_quotation_builder.dart:1814` "No transport lines yet."
- `lib/features/admin/quotation/admin_quotation_builder.dart:1989` "No service lines yet."
- `lib/features/admin/quotation/admin_quotation_builder.dart:2489` "No payments added yet — add the first one below."
- `lib/features/admin/quotation/admin_quotation_builder.dart:3211` "No master rows loaded — type the name by hand below."
- `lib/features/admin/quotation/admin_quotation_builder.dart:3254` "Sample rows — not real workbook rates yet. The live"
- `lib/features/admin/quotation/admin_quotation_list.dart:344` "cannot be duplicated here yet. Open it to work on the"
- `lib/features/admin/quotation/admin_quotation_list.dart:512` "No quotations"
- `lib/features/admin/quotation/admin_quotation_list.dart:590` "No PDF yet"
- `lib/features/admin/quotation/admin_quotation_list.dart:604` "No PDF yet"
- `lib/features/admin/quotation/admin_quotation_list.dart:801` "PDF not stored yet — save the PDF to Drive first"
- `lib/features/admin/quotation/admin_quotation_masters.dart:224` "No rows in this master yet. Rows are edited in the"
- `lib/features/admin/quotation/quotation_pdf_actions.dart:122` "PDF not stored yet — save the PDF to Drive first"
- `lib/features/admin/vendor_pipeline_dialogs.dart:270` "Nothing was saved: $e"
- `lib/features/admin/vendor_pipeline_dialogs.dart:1162` "Nothing was saved: $e"
- `lib/features/admin/widgets/admin_topbar.dart:111` "Nothing to go back to"
- `lib/features/admin/widgets/admin_topbar.dart:116` "Nothing ahead"
- `lib/features/admin/widgets/app_table.dart:207` "Nothing here yet"
- `lib/features/admin/widgets/app_table.dart:946` "Nothing matches "${_m.search.trim()}""

---

## 8. Layout risk at 390 px

The console was built desktop-first with a few later patches. The code facts that decide what happens at 390 px:

1. **Lists scroll sideways on a phone; none turns into cards.** `AppTable` (6 screens: Booking CRM, Procurement Desk, Invoices, Leads, Quotations list, Confirmed bookings) lays rows out as fixed-width cells and, below the width its columns need, wraps the whole table in a horizontal scroller (`widgets/app_table.dart:440-468`). The three `DataTable`s (`admin_crm_insights.dart:242`, `booking_reports_panel.dart:276`, `import_preview.dart:262`) are each inside a horizontal scroller too; the trial balance is a raw `Table` (`admin_finance.dart:3614`). Every other list is `ListTile`s or cards (about 96 `ListTile(` in 29 files).
2. **The quotation row actions (a KEEP item) live in a fixed 520 px slot.** `quotation/admin_quotation_list.dart:839-844` puts Open / Edit / Download / Print / WhatsApp / Duplicate in `SizedBox(width: 520, child: FittedBox(fit: BoxFit.scaleDown …))`; the bookings list does the same at 380 px (`quotation/admin_quotation_bookings.dart:330-334`). On a phone they are reached only by scrolling the table sideways, and when the slot is squeezed the buttons are scaled down rather than re-flowed.
3. **26 of the 63 UI files contain no responsive logic at all** (no `LayoutBuilder`, `MediaQuery`, `AdaptiveRow`, `DualPane`, `dialogWidth`). The largest: `quotation/admin_quotation_builder.dart` (3,833 lines; its step bar is a horizontal scroller at `quotation/admin_quotation_builder.dart:3472-3474` and its layout relies on 3 `Wrap`s), `quotation/admin_quotation_list.dart`, `quotation/admin_quotation_bookings.dart`, `quotation/admin_quotation_masters.dart`, `admin_booking_crm.dart`, `admin_settings.dart`, `admin_journal.dart`, `admin_reconcile.dart`, `admin_delivery.dart`, `admin_logs.dart`, `admin_email_ai.dart`, `admin_twilio.dart`, `admin_crm_insights.dart`, `campaign_form_panel.dart`, `campaign_routing_panel.dart`, the four `dashboard/*.dart` widgets and `widgets/admin_sidebar.dart`.
4. **The responsive kit exists and is almost unused.** `widgets/admin_responsive.dart` defines `AdaptiveRow` (1 call site: `admin_whatsapp_templates.dart:186`), `DualPane` (1: `booking_reports_panel.dart:118`), `ResponsivePage` (0) and `context.isNarrow` / `context.isCompact` (0 uses outside that file).
5. **47 fixed-width boxes of 100 px or more sit inside rows of form fields.** `admin_hotel_desk.dart` 9 (up to 220), `admin_finance.dart` 5 (up to 320), `vendor_pipeline_dialogs.dart` 5 (up to 190), `admin_journal.dart` 3 (up to 320: account, debit, credit columns), `admin_reconcile.dart` 2 (280), `admin_finance_saas.dart` 2 (300), `finance_statement.dart` 2 (260), `quotation/admin_quotation_builder.dart` 3 (140 to 170). A row of two such fields plus a label does not fit 358 px of usable width.
6. **Toolbars** are safe where `SectionToolbar` is used (17 screens; it stacks the title above the actions below 640 px, `widgets/admin_ui.dart:300-312`) and `tool/build/check_toolbars.mjs` passes today ("350 Rows … no Row pushes buttons off the screen with a Spacer"). 27 `Spacer(` remain in the 63 files.
7. **Shell breakpoints**: the sidebar is fixed until the window is narrower than 980 px (`admin_dashboard.dart:488`), the top bar drops its date and breadcrumb group at 760 px (`widgets/admin_topbar.dart:78`). Detail is in the shell audit (G01).

### 8.1 Per-file table (files with at least one hit)

| file | DataTable | Table | AppTable | LayoutBuilder | MediaQuery | AdaptiveRow | DualPane | ResponsivePage | Wrap | Spacer | SectionToolbar | AdminPanel | StatCard | StatusPill | Card | Container | horizontal scroll | width/min/maxWidth literal >360 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| admin_booking_crm.dart | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 1 | 0 | 1 | 5 | 0 | 0 | 1 | 0 |
| admin_content_cms.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 2 |
| admin_crm_insights.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 2 | 7 | 0 | 0 | 0 | 1 | 0 |
| admin_dashboard.dart | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 2 | 1 | 1 | 2 |
| admin_dashboard_home.dart | 0 | 0 | 0 | 2 | 1 | 0 | 0 | 0 | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 3 | 0 | 0 |
| admin_delivery.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 4 | 0 | 0 |
| admin_email_ai.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 1 | 4 | 0 | 2 | 0 | 0 | 0 | 1 |
| admin_finance.dart | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 4 | 3 | 0 | 0 | 0 | 0 | 6 | 9 | 0 | 1 |
| admin_finance_saas.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 3 | 0 | 0 | 0 | 0 | 5 | 1 | 0 | 2 |
| admin_group_tickets.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 1 | 1 | 1 | 4 | 3 | 0 | 2 | 0 | 0 |
| admin_hotel_desk.dart | 0 | 0 | 1 | 0 | 1 | 0 | 0 | 0 | 9 | 4 | 0 | 0 | 0 | 0 | 0 | 14 | 0 | 2 |
| admin_invoices.dart | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 2 | 1 | 1 | 0 | 3 | 4 | 0 | 0 | 0 | 0 |
| admin_journal.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| admin_leads.dart | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 4 | 0 | 1 | 0 | 6 | 6 | 0 | 0 | 0 | 0 |
| admin_logs.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| admin_marketing.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 1 | 1 | 0 | 0 | 0 | 3 | 0 | 0 |
| admin_notify_matrix.dart | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_packages.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 1 | 0 | 3 | 0 | 1 | 0 | 0 |
| admin_reconcile.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| admin_screen.dart | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 1 | 3 | 0 | 3 |
| admin_services_cms.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| admin_settings.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 6 | 3 | 0 | 0 |
| admin_sheets.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 4 | 0 | 1 | 0 | 0 |
| admin_staff.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 1 | 0 | 4 | 0 | 0 | 0 | 0 |
| admin_twilio.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 3 | 0 | 1 | 0 | 0 | 0 | 1 |
| admin_visas.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 0 |
| admin_wa_vendor_templates.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 4 | 0 | 2 | 0 | 2 | 0 | 1 |
| admin_whatsapp_templates.dart | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 1 | 0 | 1 | 0 | 0 |
| booking_calendar_view.dart | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 1 | 0 | 1 | 0 | 3 | 0 | 0 |
| booking_costing.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| booking_detail.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 3 | 0 | 5 | 0 | 4 | 0 | 0 | 0 | 0 |
| booking_documents_panel.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 0 | 2 | 0 | 0 | 0 | 0 |
| booking_quick_add.dart | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| booking_reports_panel.dart | 1 | 0 | 0 | 0 | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 1 | 1 | 0 |
| campaign_form_panel.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| campaign_routing_panel.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 3 | 0 | 0 |
| dashboard/dashboard_kpi_card.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 4 | 0 | 0 |
| dashboard/dashboard_panel.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| dashboard/dashboard_progress_bar.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| dashboard/dashboard_section_header.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| finance_statement.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 1 |
| firestore_health.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| procurement_settings.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |
| quotation/admin_quotation_bookings.dart | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 3 | 0 | 1 |
| quotation/admin_quotation_builder.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 3 | 1 | 0 | 0 | 0 | 0 | 7 | 15 | 1 | 1 |
| quotation/admin_quotation_list.dart | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 0 | 4 | 0 | 0 | 4 | 0 | 1 |
| quotation/admin_quotation_masters.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 0 | 0 | 0 | 2 | 2 | 0 | 0 |
| quotation/quotation_new_flow.dart | 0 | 0 | 0 | 2 | 1 | 0 | 0 | 0 | 2 | 1 | 0 | 0 | 0 | 0 | 0 | 9 | 0 | 1 |
| quotation/quotation_pdf_actions.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| vendor_pipeline_dialogs.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| widgets/admin_responsive.dart | 0 | 0 | 0 | 0 | 2 | 1 | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| widgets/admin_sidebar.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 4 | 0 | 0 |
| widgets/admin_topbar.dart | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 6 | 0 | 0 |
| widgets/admin_ui.dart | 0 | 0 | 0 | 1 | 3 | 0 | 0 | 0 | 1 | 0 | 1 | 1 | 1 | 1 | 0 | 9 | 0 | 2 |
| widgets/app_table.dart | 0 | 0 | 1 | 1 | 2 | 0 | 0 | 0 | 2 | 1 | 0 | 0 | 0 | 0 | 0 | 4 | 1 | 1 |
| (procurement)/new_request_dialog.dart | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| (core/export)/import_preview.dart | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 2 |
| **TOTAL** | **3** | **1** | **7** | **7** | **18** | **2** | **2** | **1** | **67** | **27** | **18** | **30** | **26** | **44** | **33** | **136** | **7** | **26** |

### 8.2 Every literal `width:` / `minWidth:` / `maxWidth:` above 360

26 literals. `maxWidth:` is a cap and shrinks on a phone (20 of them). A plain `width:` is a demand (6); inside an `AlertDialog` Flutter clamps it to the dialog's own maximum, so the content is squeezed rather than cut, but it was laid out for the larger number.

| path:line | value | what it sizes | at 390 px |
|---|---|---|---|
| `lib/features/admin/quotation/admin_quotation_list.dart:840` | `width: 520` | the row-action slot of the quotations table | only reachable by sideways scroll; buttons scale down |
| `lib/features/admin/quotation/admin_quotation_bookings.dart:331` | `width: 380` | the row-action slot of the bookings table | same |
| `lib/features/admin/widgets/app_table.dart:482` | `width: 380` | the quick-view side panel | not shown below 1180 px (a bottom sheet is used instead, `:985-996`) |
| `lib/features/procurement/new_request_dialog.dart:273` | `width: 460` | content of "New procurement request" | squeezed to about 310 px |
| `lib/core/utils/export/import_preview.dart:80` | `width: 420` | content of the import dialog | squeezed |
| `lib/core/utils/export/import_preview.dart:208` | `width: 760` | content of "Preview — {title}" (holds a `DataTable`) | squeezed; the table scrolls sideways |
| `lib/features/admin/finance_statement.dart:44` | `maxWidth: 960` | statement dialog | shrinks |
| `lib/features/admin/admin_hotel_desk.dart:3925` | `maxWidth: 900` | request dialog | shrinks |
| `lib/features/admin/quotation/admin_quotation_builder.dart:1203` | `maxWidth: 880` | builder body column | shrinks |
| `lib/features/admin/admin_wa_vendor_templates.dart:543` | `maxWidth: 860` | page body | shrinks |
| `lib/features/admin/admin_email_ai.dart:211`, `lib/features/admin/admin_twilio.dart:186`, `lib/features/admin/quotation/quotation_new_flow.dart:135` | `maxWidth: 760` | page body / new-quotation dialog | shrinks |
| `lib/features/admin/admin_hotel_desk.dart:3637` | `maxWidth: 680` | "complete submission" dialog | shrinks |
| `lib/features/admin/admin_content_cms.dart:1078`, `lib/features/admin/admin_finance_saas.dart:947` | `maxWidth: 640` | settings form column | shrinks |
| `lib/features/admin/admin_finance_saas.dart:676` | `maxWidth: 620` | Tax & Charges column | shrinks |
| `lib/features/admin/admin_content_cms.dart:823` | `maxWidth: 560` | pricing form column | shrinks |
| `lib/features/admin/admin_dashboard.dart:398`, `:437`, `lib/features/admin/admin_screen.dart:684` | `maxWidth: 440` | blocked / awaiting-access / password-change cards | shrinks |
| `lib/features/admin/admin_finance.dart:1045`, `lib/features/admin/admin_screen.dart:109`, `lib/features/admin/widgets/admin_ui.dart:363` | `maxWidth: 420` | autocomplete list, connecting card, error block | shrinks |
| `lib/features/admin/admin_screen.dart:355`, `lib/features/admin/widgets/admin_ui.dart:662` | `maxWidth: 380` | sign-in form, `EmptyState` block | shrinks |

Not in this list because they are 360 or less but still wide for a phone: KPI / shortcut cards of `width: 320` (`admin_finance.dart:3173`) and `width: 300` (`admin_finance_saas.dart:204`), and the navigation drawer at 264 (`admin_dashboard.dart:532`).

### 8.3 Horizontal scrollers

7 `scrollDirection: Axis.horizontal`:

| path:line | what scrolls sideways |
|---|---|
| `lib/features/admin/widgets/app_table.dart:467` | every `AppTable` when the window is narrower than its columns |
| `lib/features/admin/admin_booking_crm.dart:397` | Booking CRM view chips |
| `lib/features/admin/admin_crm_insights.dart:241` | the CRM Insights `DataTable` |
| `lib/features/admin/admin_dashboard.dart:651` | notification-centre filter chips |
| `lib/features/admin/booking_reports_panel.dart:274` | the report `DataTable` |
| `lib/features/admin/quotation/admin_quotation_builder.dart:3473` | the quotation step bar |
| `lib/core/utils/export/import_preview.dart:261` | the import preview `DataTable` |

### 8.4 Breakpoints

`LayoutBuilder` 7, `MediaQuery.` 18 in the 63 files. Width comparisons written as numbers (16 comparisons, 9 different numbers):

| number | count | where |
|---:|---:|---|
| 400 | 1 | `quotation/quotation_new_flow.dart:193` (service cards: 1, 2 or 3 columns) |
| 560 | 1 | `quotation/quotation_new_flow.dart:431` |
| 640 | 4 | `widgets/admin_ui.dart:307` (`SectionToolbar`), `admin_dashboard_home.dart:322`, `:679`, `quotation/quotation_new_flow.dart:193` |
| 760 | 1 | `widgets/admin_topbar.dart:78` |
| 900 | 2 | `admin_dashboard_home.dart:322`, `:679` |
| 940 | 1 | `admin_screen.dart:333` (sign-in: side panel shown) |
| 980 | 1 | `admin_dashboard.dart:488` (sidebar fixed vs drawer) |
| 1080 | 1 | `booking_quick_add.dart:202` |
| 1180 | 4 | `admin_dashboard_home.dart:322`, `:679`, `widgets/app_table.dart:405`, `:981` |

Named breakpoints: two classes are both called `AdminBreakpoints`. `widgets/admin_responsive.dart:24-30` has `narrow = 640` and `compact = 420` (3 references, all inside that file). `design/admin_tokens.dart:189-194` has `mobile = 720` and `tablet = 1100` (0 references). No breakpoint in use sits at or just above 390 px except the 400 in the new-quotation dialog.

### 8.5 Dialogs and `dialogWidth()`

107 dialog constructors (`AlertDialog` 92, `Dialog` 11, `SimpleDialog` 4). `dialogWidth(context, ideal)` (`widgets/admin_ui.dart:566-569`: the ideal width, never wider than the screen minus 48) is called 70 times and covers 45 of the 107.

- The ideal widths passed to it are 19 different numbers: 380 ×5, 400, 420 ×4, 440 ×3, 460 ×12, 480 ×7, 500, 520 ×10, 540, 560 ×7, 600, 620 ×4, 640 ×6, 680, 700, 720 ×2, 760, 900, 1100.
- 55 dialogs set no width (plain `AlertDialog`; Material sizes them 280 to 560 px and keeps them on screen). Those are the confirmations and short forms.
- 7 dialogs set their own width without `dialogWidth()`:

| path:line | width | dialog |
|---|---|---|
| `lib/features/procurement/new_request_dialog.dart:270-273` | `SizedBox(width: 460)` | "New procurement request" |
| `lib/core/utils/export/import_preview.dart:77-80` | `SizedBox(width: 420)` | import source dialog |
| `lib/core/utils/export/import_preview.dart:205-208` | `SizedBox(width: 760)` | "Preview — {title}" |
| `lib/features/admin/admin_hotel_desk.dart:3634-3637` | `maxWidth: 680` | "{number} — complete submission" |
| `lib/features/admin/admin_hotel_desk.dart:3922-3925` | `maxWidth: 900` | request detail |
| `lib/features/admin/finance_statement.dart:40-44` | `maxWidth: 960` | statement |
| `lib/features/admin/quotation/quotation_new_flow.dart:128-135` | `maxWidth: 760` | new quotation (the popup-guided flow, a KEEP item) |

No dialog becomes a full-screen sheet on a phone. The only bottom sheet in the console is the table quick view (`widgets/app_table.dart:985`). Dialog bodies are mostly a `Column` of `TextField`s inside a `SingleChildScrollView`; the ones that put two or three fields side by side in a `Row` (voucher, invoice, journal, vendor dialogs; see 8 point 5) are the ones to check first at 390 px.

Full list of the 62 dialogs that do not call `dialogWidth()`:

- `lib/features/admin/admin_finance.dart:673` Dialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_finance.dart:815` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_finance.dart:938` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_finance.dart:1754` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_finance.dart:1846` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_finance.dart:2004` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_finance.dart:2533` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_finance.dart:3023` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_finance_saas.dart:488` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:3120` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:3300` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:3634` Dialog · dialogWidth(): NO · widths: ['maxWidth: 680']
- `lib/features/admin/admin_hotel_desk.dart:3739` Dialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:3761` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:3922` Dialog · dialogWidth(): NO · widths: ['maxWidth: 900']
- `lib/features/admin/admin_hotel_desk.dart:4062` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:4404` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:4491` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:4574` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:4857` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:5012` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:5029` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:5398` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:5895` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:5921` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:6184` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:6578` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:7166` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:7192` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:7304` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_hotel_desk.dart:8032` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_invoices.dart:339` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_invoices.dart:831` SimpleDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_invoices.dart:919` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_leads.dart:443` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_leads.dart:563` SimpleDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_leads.dart:1241` Dialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_leads.dart:1578` Dialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_leads.dart:1690` SimpleDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_leads.dart:1709` SimpleDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_marketing.dart:1095` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_packages.dart:492` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_sheets.dart:135` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_sheets.dart:495` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_sheets.dart:671` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_staff.dart:541` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_staff.dart:917` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_twilio.dart:85` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/admin_visas.dart:161` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/booking_detail.dart:868` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/booking_documents_panel.dart:298` Dialog · dialogWidth(): NO · widths: —
- `lib/features/admin/finance_statement.dart:40` Dialog · dialogWidth(): NO · widths: ['maxWidth: 960']
- `lib/features/admin/finance_statement.dart:641` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/quotation/quotation_new_flow.dart:128` Dialog · dialogWidth(): NO · widths: ['maxWidth: 760']
- `lib/features/admin/vendor_pipeline_dialogs.dart:531` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/vendor_pipeline_dialogs.dart:1100` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/voucher_action.dart:45` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/widgets/admin_ui.dart:722` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/admin/widgets/app_table.dart:706` AlertDialog · dialogWidth(): NO · widths: —
- `lib/features/procurement/new_request_dialog.dart:270` AlertDialog · dialogWidth(): NO · widths: ['width: 460', 'width: 8', 'width: 8']
- `lib/core/utils/export/import_preview.dart:77` AlertDialog · dialogWidth(): NO · widths: ['width: 420']
- `lib/core/utils/export/import_preview.dart:205` AlertDialog · dialogWidth(): NO · widths: —

### 8.6 Forms and validation

| file | InputDecoration | TextField | TextFormField | Dropdown | FilterDropdown | Form | validator | errorText |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| admin_booking_crm.dart | 0 | 0 | 0 | 0 | 5 | 0 | 0 | 0 |
| admin_content_cms.dart | 10 | 9 | 0 | 1 | 0 | 0 | 0 | 0 |
| admin_email_ai.dart | 7 | 7 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_finance.dart | 36 | 25 | 0 | 12 | 0 | 0 | 0 | 0 |
| admin_finance_saas.dart | 21 | 19 | 0 | 2 | 0 | 0 | 0 | 0 |
| admin_group_tickets.dart | 18 | 15 | 0 | 3 | 2 | 0 | 4 | 0 |
| admin_hotel_desk.dart | 28 | 24 | 0 | 7 | 0 | 0 | 0 | 3 |
| admin_invoices.dart | 18 | 16 | 0 | 2 | 3 | 0 | 0 | 0 |
| admin_journal.dart | 2 | 2 | 0 | 1 | 0 | 0 | 0 | 0 |
| admin_leads.dart | 11 | 9 | 0 | 5 | 6 | 0 | 0 | 0 |
| admin_marketing.dart | 16 | 16 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_notify_matrix.dart | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| admin_packages.dart | 20 | 19 | 0 | 1 | 1 | 0 | 2 | 0 |
| admin_reconcile.dart | 1 | 1 | 0 | 1 | 0 | 0 | 0 | 0 |
| admin_screen.dart | 3 | 3 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_services_cms.dart | 9 | 8 | 0 | 1 | 0 | 0 | 1 | 0 |
| admin_settings.dart | 7 | 7 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_sheets.dart | 7 | 5 | 0 | 2 | 0 | 0 | 0 | 0 |
| admin_staff.dart | 10 | 7 | 0 | 3 | 0 | 0 | 0 | 1 |
| admin_twilio.dart | 4 | 4 | 0 | 0 | 0 | 0 | 0 | 0 |
| admin_visas.dart | 1 | 0 | 1 | 0 | 0 | 1 | 3 | 0 |
| admin_wa_vendor_templates.dart | 6 | 3 | 0 | 3 | 0 | 0 | 0 | 0 |
| admin_whatsapp_templates.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| booking_costing.dart | 3 | 3 | 0 | 0 | 0 | 0 | 0 | 0 |
| booking_detail.dart | 15 | 10 | 0 | 5 | 0 | 0 | 0 | 0 |
| booking_quick_add.dart | 9 | 7 | 0 | 2 | 0 | 0 | 0 | 0 |
| booking_reports_panel.dart | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| booking_service_form.dart | 2 | 1 | 0 | 1 | 0 | 0 | 0 | 0 |
| campaign_form_panel.dart | 2 | 0 | 2 | 2 | 0 | 0 | 0 | 0 |
| campaign_routing_panel.dart | 5 | 0 | 3 | 2 | 0 | 0 | 0 | 0 |
| finance_statement.dart | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_bookings.dart | 2 | 2 | 0 | 0 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_builder.dart | 2 | 0 | 6 | 3 | 0 | 0 | 0 | 0 |
| quotation/admin_quotation_list.dart | 0 | 0 | 0 | 0 | 3 | 0 | 0 | 0 |
| quotation/quotation_new_flow.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| vendor_pipeline_dialogs.dart | 18 | 12 | 3 | 3 | 0 | 0 | 0 | 1 |
| widgets/admin_ui.dart | 1 | 1 | 0 | 1 | 1 | 0 | 0 | 0 |
| widgets/app_table.dart | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| (procurement)/new_request_dialog.dart | 8 | 4 | 0 | 4 | 0 | 0 | 0 | 1 |
| **TOTAL** | **307** | **242** | **15** | **69** | **22** | **1** | **10** | **6** |

**Inline validation is close to absent.** 257 text inputs (`TextField` 242, `TextFormField` 15) and 69 dropdowns, against 1 `Form(`, 10 `validator:` and 6 `errorText:` in all 63 files. Required fields are marked by a `*` typed into the label (`admin_finance.dart:1008` "Customer *" / "Vendor *", `admin_visas.dart:194` "URL slug * (e.g. uae — cannot change later)"), and a missing value is reported after pressing Save, by a snackbar or a line of red text. `InputDecoration(` is built 307 times, with `isDense: true` repeated by hand 118 times although the theme already sets it (`lib/core/theme/app_theme.dart:248`).

---

## 9. Copy: jargon, uppercase labels, glyphs

### 9.1 Jargon and internal terms shown on screen

Method: every string literal in the 63 UI files that contains a space was tested against a list of technical terms (after removing `${…}` code). 223 strings contain at least one. Each "everyday" hit below was read in context; two false hits (a `case 'INVALID_LOGIN_CREDENTIALS':` label and "Payment gateway settings") were removed.

| term | strings containing it |
|---|---:|
| Gateway | 47 |
| token | 33 |
| API | 18 |
| SID | 18 |
| B2B / B2C | 16 |
| raw code | 13 |
| backend | 12 |
| vault | 12 |
| slug | 12 |
| endpoint | 11 |
| Apps Script | 11 |
| SMTP | 9 |
| deploy | 7 |
| fan-out | 7 |
| Sheet ID | 7 |
| allow-list | 4 |
| Firestore | 3 |
| collection | 2 |
| function | 2 |
| HTTP | 2 |
| webhook | 1 |
| **strings with at least one term** | **225** |

Note on this table: it counts before the two removals above, and "raw code" includes file names and `/exec` URL fragments shown in help text.

**A. Screens every agent uses (49 strings).** These are the ones to rewrite first.

- `lib/features/admin/admin_content_cms.dart:297` [collection] "the $collection list"
- `lib/features/admin/admin_dashboard_home.dart:280` [backend] "in the backend."
- `lib/features/admin/admin_finance.dart:1596` [B2B / B2C] "No agents yet — add your B2B sub-agents"
- `lib/features/admin/admin_finance.dart:2227` [backend] "Backend cost (Service Costing)"
- `lib/features/admin/admin_finance.dart:3123` [B2B / B2C] "B2B vs B2C Sales"
- `lib/features/admin/admin_finance.dart:3440` [B2B / B2C] "B2B (agents)"
- `lib/features/admin/admin_finance.dart:3441` [B2B / B2C] "B2C (customers)"
- `lib/features/admin/admin_finance.dart:3464` [B2B / B2C] "B2B vs B2C Sales ({…} – {…})"
- `lib/features/admin/admin_finance_saas.dart:363` [backend] "Departments only ever see selling prices. Backend costs"
- `lib/features/admin/admin_finance_saas.dart:466` [backend] "Backend cost"
- `lib/features/admin/admin_group_tickets.dart:307` [backend] "removed from the backend and the website."
- `lib/features/admin/admin_invoices.dart:249` [B2B / B2C] "B2C — Customers"
- `lib/features/admin/admin_invoices.dart:250` [B2B / B2C] "B2B — Agents"
- `lib/features/admin/admin_invoices.dart:596` [B2B / B2C] "B2B — Travel Agent"
- `lib/features/admin/admin_invoices.dart:596` [B2B / B2C] "B2C — Customer"
- `lib/features/admin/admin_marketing.dart:123` [deploy] "Campaign landing pages, managed without a deploy."
- `lib/features/admin/admin_marketing.dart:124` [slug] "Ads land on /promo/<slug>; leads carry the campaign and"
- `lib/features/admin/admin_marketing.dart:453` [slug] "New page URL (slug)"
- `lib/features/admin/admin_marketing.dart:455` [slug] "this becomes /promo/<slug> in the ad link."
- `lib/features/admin/admin_marketing.dart:484` [slug] ""$slug" already exists — pick another slug"
- `lib/features/admin/admin_marketing.dart:550` [slug] "Duplicated as $slug (draft) — edit and publish"
- `lib/features/admin/admin_marketing.dart:918` [slug] "A slug is required — it is the"
- `lib/features/admin/admin_marketing.dart:919` [slug] "ad URL: /promo/<slug>"
- `lib/features/admin/admin_marketing.dart:1012` [slug] "a campaign with the url "$slug" already"
- `lib/features/admin/admin_marketing.dart:1014` [slug] "different slug"
- `lib/features/admin/admin_marketing.dart:1069` [slug] "Publish from the card when ready — /promo/$slug"
- `lib/features/admin/admin_marketing.dart:1200` [B2B / B2C] "hero, booking window, passport-in-advance, B2B tiers,"
- `lib/features/admin/admin_marketing.dart:1525` [deploy] "can navigate to — and the deploy\'s SEO check"
- `lib/features/admin/admin_packages.dart:152` [backend] "No packages in the backend yet"
- `lib/features/admin/admin_packages.dart:290` [backend] "The package is removed from the backend and"
- `lib/features/admin/admin_screen.dart:101` [backend] "This build has no backend configured."
- `lib/features/admin/admin_screen.dart:119` [backend] "Connecting to the backend…"
- `lib/features/admin/admin_screen.dart:132` [backend] "Could not reach the backend"
- `lib/features/admin/admin_services_cms.dart:600` [collection] "$collection "{…}" deleted"
- `lib/features/admin/admin_settings.dart:526` [API] "Delivery runs on the API server (the outbox listener"
- `lib/features/admin/admin_settings.dart:866` [deploy] "GTM go live without another app deploy. Empty ="
- `lib/features/admin/admin_staff.dart:445` [raw code] "created (see docs/TESTING_CREDENTIALS.md for the list)."
- `lib/features/admin/admin_visas.dart:194` [slug] "URL slug * (e.g. uae — cannot change later)"
- `lib/features/admin/campaign_routing_panel.dart:69` [slug] "named after its slug."
- `lib/features/admin/campaign_routing_panel.dart:86` [Gateway, Sheet ID] "the Gateway returned no sheet id"
- `lib/features/admin/campaign_routing_panel.dart:444` [Sheet ID] "sheet id below."
- `lib/features/admin/campaign_routing_panel.dart:454` [Sheet ID] "Sheet ID"
- `lib/features/admin/finance_statement.dart:293` [B2B / B2C] "B2B Agents"
- `lib/features/admin/quotation/admin_quotation_builder.dart:2601` [backend] "admin-only backend setting (Premium); this overrides it for"
- `lib/features/admin/quotation/admin_quotation_masters.dart:248` [B2B / B2C] "Adult / Child / Infant × B2B / B2C (6 rate columns) and a"
- `lib/features/admin/quotation/admin_quotation_masters.dart:282` [B2B / B2C] "B2C adult: {…} {…} ·"
- `lib/features/admin/quotation/admin_quotation_masters.dart:283` [B2B / B2C] "B2B adult: {…} {…}"
- `lib/features/admin/quotation/quotation_new_flow.dart:303` [B2B / B2C] "B2C — Direct customer"
- `lib/features/admin/quotation/quotation_new_flow.dart:308` [B2B / B2C] "B2B — Travel agent"

Reading these: "B2B" / "B2C" is the customer-type choice in the first step of a new quotation (`quotation/quotation_new_flow.dart:303`, `:308`), on invoices and in finance reports (16 strings); "backend" is used for "saved in the system" (12 strings, including the app-start messages "Connecting to the backend…" and "Could not reach the backend" at `admin_screen.dart:119`, `:132`); "slug" is used for the web address of a campaign or visa page (12 strings).

**B. Setup and diagnostics screens (174 strings).** Procurement Desk's vendor and delivery tabs, Vendor pipeline dialogs, Email & AI Setup, Twilio / WhatsApp Setup, Vendor WA Templates, Google Sheets, System Logs.

- `admin_hotel_desk.dart`: 74 strings
- `vendor_pipeline_dialogs.dart`: 32 strings
- `admin_email_ai.dart`: 21 strings
- `admin_twilio.dart`: 14 strings
- `admin_wa_vendor_templates.dart`: 13 strings
- `admin_sheets.dart`: 8 strings
- `admin_logs.dart`: 7 strings
- `admin_delivery.dart`: 3 strings
- `procurement_settings.dart`: 2 strings

The vocabulary here is "Gateway", "Sheet Gateway URL", "token", "SHARED_TOKEN", "Apps Script", "/exec", "allow-listed", "fan-out", "endpoint", "SMTP", "vault", "Content SID", "API key". These screens are used by whoever set the system up, but they sit in the same sidebar as daily work and some of the words leak into daily screens: the request dialog a sales agent opens shows "No fan-out record yet" (`admin_hotel_desk.dart:3387`) and a failed send says "… fan-out. Check Recent distributions, or Diagnostics if the backend looks down" (`admin_hotel_desk.dart:3095-3096`). Full list:

- `lib/features/admin/admin_hotel_desk.dart:343` [Gateway] "Gateway-managed sheet — quotes arrive through the"
- `lib/features/admin/admin_hotel_desk.dart:994` [Gateway] "The Gateway refused it: $e\n\nNothing was"
- `lib/features/admin/admin_hotel_desk.dart:1083` [API] "API server"
- `lib/features/admin/admin_hotel_desk.dart:1086` [Gateway] "Sheet Gateway"
- `lib/features/admin/admin_hotel_desk.dart:1086` [Gateway] "asking the Gateway itself…"
- `lib/features/admin/admin_hotel_desk.dart:1087` [Gateway] "Gateway config"
- `lib/features/admin/admin_hotel_desk.dart:1095` [Firestore] "Firestore reads"
- `lib/features/admin/admin_hotel_desk.dart:1095` [API] "asking the API…"
- `lib/features/admin/admin_hotel_desk.dart:1114` [API] "API server"
- `lib/features/admin/admin_hotel_desk.dart:1120` [SMTP] "CONNECTED — company mailbox (SMTP), verified"
- `lib/features/admin/admin_hotel_desk.dart:1123` [Gateway, SMTP, vault] "Google Gateway fallback (no SMTP vault yet)"
- `lib/features/admin/admin_hotel_desk.dart:1130` [API] "API server"
- `lib/features/admin/admin_hotel_desk.dart:1131` [API] "unknown (API unreachable)"
- `lib/features/admin/admin_hotel_desk.dart:1132` [API] "unknown (API unreachable)"
- `lib/features/admin/admin_hotel_desk.dart:1150` [Firestore] "Firestore reads"
- `lib/features/admin/admin_hotel_desk.dart:1158` [Firestore] "Firestore reads"
- `lib/features/admin/admin_hotel_desk.dart:1166` [Gateway] "Sheet Gateway"
- `lib/features/admin/admin_hotel_desk.dart:1169` [token] "CONNECTED — version {…}, token valid"
- `lib/features/admin/admin_hotel_desk.dart:1173` [Gateway] "Sheet Gateway"
- `lib/features/admin/admin_hotel_desk.dart:1187` [Gateway] "Gateway config"
- `lib/features/admin/admin_hotel_desk.dart:1190` [token] "CONFIGURED — URL + token stored, pull every"
- `lib/features/admin/admin_hotel_desk.dart:1192` [Gateway] "Gateway URL"
- `lib/features/admin/admin_hotel_desk.dart:1193` [token] "sheet token"
- `lib/features/admin/admin_hotel_desk.dart:1207` [Gateway] "Gateway config"
- `lib/features/admin/admin_hotel_desk.dart:1377` [Gateway] "Gateway can reach the vendor sheets"
- `lib/features/admin/admin_hotel_desk.dart:1380` [Gateway, deploy] "Could not ask the Gateway — is it deployed?"
- `lib/features/admin/admin_hotel_desk.dart:1384` [allow-list] "allow-listed by ID"
- `lib/features/admin/admin_hotel_desk.dart:1386` [Gateway] "REFUSED — the Gateway will not touch these:\n"
- `lib/features/admin/admin_hotel_desk.dart:1387` [allow-list] "not in the Vendors folder and not allow-listed"
- `lib/features/admin/admin_hotel_desk.dart:1620` [Gateway] "Sheet Gateway URL"
- `lib/features/admin/admin_hotel_desk.dart:1625` [token] "Sheet access token"
- `lib/features/admin/admin_hotel_desk.dart:3095` [fan-out] "fan-out. Check Recent distributions, or Diagnostics if"
- `lib/features/admin/admin_hotel_desk.dart:3096` [backend] "the backend looks down; the result appears there when it"
- `lib/features/admin/admin_hotel_desk.dart:3387` [fan-out] "No fan-out record yet"
- `lib/features/admin/admin_hotel_desk.dart:5738` [token] "· token not updated in sheet"
- `lib/features/admin/admin_hotel_desk.dart:5819` [endpoint] "Sheet endpoint"
- `lib/features/admin/admin_hotel_desk.dart:5855` [endpoint] "No endpoint URL saved for this vendor."
- `lib/features/admin/admin_hotel_desk.dart:5872` [Apps Script] "the Apps Script with "Who has access: Anyone"."
- `lib/features/admin/admin_hotel_desk.dart:5874` [token] "Reachable but UNAUTHORISED — the sheet\'s SHARED_TOKEN"
- `lib/features/admin/admin_hotel_desk.dart:5875` [Apps Script] "does not match. Open the sheet\'s Apps Script and paste the"
- `lib/features/admin/admin_hotel_desk.dart:5876` [token] "current token."
- `lib/features/admin/admin_hotel_desk.dart:5992` [endpoint] "Outbound: no sheet endpoint. New requests will NOT reach this"
- `lib/features/admin/admin_hotel_desk.dart:5993` [endpoint, deploy, raw code] "vendor. Deploy tool/sheets/mavensfly-sheet-endpoint.gs on their"
- `lib/features/admin/admin_hotel_desk.dart:5994` [raw code] "sheet and paste the /exec URL into Edit."
- `lib/features/admin/admin_hotel_desk.dart:5998` [endpoint] "Outbound: that endpoint does not look like a published Apps"
- `lib/features/admin/admin_hotel_desk.dart:6000` [raw code] "end in /exec."
- `lib/features/admin/admin_hotel_desk.dart:6002` [endpoint] "Outbound: endpoint configured."
- `lib/features/admin/admin_hotel_desk.dart:6139` [endpoint] "Sheet endpoint"
- `lib/features/admin/admin_hotel_desk.dart:6936` [Gateway, token] "Verified just now: Gateway reachable, token valid"
- `lib/features/admin/admin_hotel_desk.dart:6938` [Gateway, token] "Gateway reachable but the token is $auth — rotate"
- `lib/features/admin/admin_hotel_desk.dart:6939` [token] "or re-save the token in Vendor pipeline."
- `lib/features/admin/admin_hotel_desk.dart:6940` [Gateway] "The server could not reach the Gateway:"
- `lib/features/admin/admin_hotel_desk.dart:6967` [Sheet ID, raw code] "Sheet ID) first - the id migrates, the /exec does not."
- `lib/features/admin/admin_hotel_desk.dart:6970` [Gateway] "Migrating to the Gateway"
- `lib/features/admin/admin_hotel_desk.dart:6980` [Gateway, allow-list] "Migrated: sheet allow-listed and the Gateway"
- `lib/features/admin/admin_hotel_desk.dart:6981` [token] "verified (token valid). Save the vendor to finish -"
- `lib/features/admin/admin_hotel_desk.dart:6982` [Gateway] "deliveries then use the Gateway with dedupe and"
- `lib/features/admin/admin_hotel_desk.dart:6985` [Gateway, allow-list] "Sheet allow-listed, but the Gateway test says the"
- `lib/features/admin/admin_hotel_desk.dart:6986` [token] "token is $auth - fix that before relying on it."
- `lib/features/admin/admin_hotel_desk.dart:7007` [Gateway, Sheet ID] "That is the Gateway TOKEN, not a Sheet ID. The Sheet ID"
- `lib/features/admin/admin_hotel_desk.dart:7046` [Sheet ID] "The server returned no sheet id. Nothing has been"
- `lib/features/admin/admin_hotel_desk.dart:7264` [Apps Script] "Apps Script can take up to two minutes. Do not"
- `lib/features/admin/admin_hotel_desk.dart:7437` [endpoint, raw code] "Sheet endpoint URL (…/exec)"
- `lib/features/admin/admin_hotel_desk.dart:7441` [Apps Script] "Apps Script Web App — new requests append"
- `lib/features/admin/admin_hotel_desk.dart:7563` [fan-out] "Include in auto fan-out"
- `lib/features/admin/admin_hotel_desk.dart:7570` [fan-out] "Include in auto fan-out"
- `lib/features/admin/admin_hotel_desk.dart:7596` [Gateway] "Sheet Gateway"
- `lib/features/admin/admin_hotel_desk.dart:7603` [Sheet ID] "Vendor Sheet ID"
- `lib/features/admin/admin_hotel_desk.dart:7605` [Gateway] "sheet URL, between /d/ and /edit. NOT the Gateway"
- `lib/features/admin/admin_hotel_desk.dart:7626` [Apps Script] "no Apps Script, no copying. For a LEGACY vendor,"
- `lib/features/admin/admin_hotel_desk.dart:7628` [Gateway] "here) and press "Migrate to Gateway"."
- `lib/features/admin/admin_hotel_desk.dart:7629` [Gateway] "Gateway will deliver to sheet {…}."
- `lib/features/admin/admin_hotel_desk.dart:7708` [Gateway] "Migrate to Gateway"
- `lib/features/admin/admin_hotel_desk.dart:7857` [Gateway] "a gateway call"
- `lib/features/admin/vendor_pipeline_dialogs.dart:106` [fan-out] "One row per service. Disabled = no fan-out and hidden"
- `lib/features/admin/vendor_pipeline_dialogs.dart:362` [raw code] "minutes. See docs/VENDOR-PIPELINE.md for the"
- `lib/features/admin/vendor_pipeline_dialogs.dart:381` [fan-out] "Auto fan-out on new request"
- `lib/features/admin/vendor_pipeline_dialogs.dart:391` [Gateway, raw code] "Sheet Gateway URL (.../exec)"
- `lib/features/admin/vendor_pipeline_dialogs.dart:396` [Apps Script, raw code] "Must be an Apps Script Web App /exec URL"
- `lib/features/admin/vendor_pipeline_dialogs.dart:399` [Apps Script] "The ONE company Apps Script Web App"
- `lib/features/admin/vendor_pipeline_dialogs.dart:400` [Gateway, raw code] "(tool/sheets/mavensfly-gateway.gs). Vendor"
- `lib/features/admin/vendor_pipeline_dialogs.dart:406` [token] "token match?"
- `lib/features/admin/vendor_pipeline_dialogs.dart:424` [Gateway] "Gateway NOT reachable"
- `lib/features/admin/vendor_pipeline_dialogs.dart:427` [Gateway] "Gateway reachable,"
- `lib/features/admin/vendor_pipeline_dialogs.dart:428` [token] "token VALID."
- `lib/features/admin/vendor_pipeline_dialogs.dart:429` [Gateway] "Gateway reachable"
- `lib/features/admin/vendor_pipeline_dialogs.dart:430` [token] "but the token is"
- `lib/features/admin/vendor_pipeline_dialogs.dart:433` [token] "SHARED_TOKEN."
- `lib/features/admin/vendor_pipeline_dialogs.dart:475` [fan-out] "Fan-out cap - protects goodwill"
- `lib/features/admin/vendor_pipeline_dialogs.dart:494` [token] "Sheet token"
- `lib/features/admin/vendor_pipeline_dialogs.dart:495` [token] "Must match SHARED_TOKEN in every"
- `lib/features/admin/vendor_pipeline_dialogs.dart:496` [Apps Script] "sheet\'s Apps Script, exactly"
- `lib/features/admin/vendor_pipeline_dialogs.dart:509` [token] "Copy token"
- `lib/features/admin/vendor_pipeline_dialogs.dart:516` [token] "Token copied."
- `lib/features/admin/vendor_pipeline_dialogs.dart:527` [token] "Rotate token"
- `lib/features/admin/vendor_pipeline_dialogs.dart:532` [token] "Rotate the sheet token?"
- `lib/features/admin/vendor_pipeline_dialogs.dart:534` [token] "A new token is generated NOW, but every"
- `lib/features/admin/vendor_pipeline_dialogs.dart:536` [token] "until its SHARED_TOKEN is updated by"
- `lib/features/admin/vendor_pipeline_dialogs.dart:539` [Apps Script] "Apps Script\n"
- `lib/features/admin/vendor_pipeline_dialogs.dart:540` [token] "2. Replace SHARED_TOKEN with the new"
- `lib/features/admin/vendor_pipeline_dialogs.dart:543` [token] "“token not updated” until their next successful"
- `lib/features/admin/vendor_pipeline_dialogs.dart:553` [token] "Generate new token"
- `lib/features/admin/vendor_pipeline_dialogs.dart:591` [endpoint, raw code] "Your master sheet endpoint (…/exec)"
- `lib/features/admin/vendor_pipeline_dialogs.dart:771` [Gateway, Apps Script] "Gateway URL must be an Apps Script"
- `lib/features/admin/vendor_pipeline_dialogs.dart:772` [raw code] "/exec URL - not saved."
- `lib/features/admin/vendor_pipeline_dialogs.dart:950` [deploy] "very next request — no deploy. Sheet and WhatsApp are"
- `lib/features/admin/admin_email_ai.dart:92` [SMTP] "The SMTP host looks wrong — Hostinger uses"
- `lib/features/admin/admin_email_ai.dart:97` [SMTP] "The SMTP user is the full mailbox address, e.g."
- `lib/features/admin/admin_email_ai.dart:126` [vault] "Mailbox saved to the secure vault. The server picks it up"
- `lib/features/admin/admin_email_ai.dart:139` [API] "An Anthropic API key starts with "sk-ant-" — create one at"
- `lib/features/admin/admin_email_ai.dart:140` [API] "console.anthropic.com › API Keys."
- `lib/features/admin/admin_email_ai.dart:159` [vault] "AI key saved to the secure vault. New quote screenshots"
- `lib/features/admin/admin_email_ai.dart:249` [SMTP] "the company mailbox (SMTP)"
- `lib/features/admin/admin_email_ai.dart:249` [Gateway] "the Google Gateway fallback"
- `lib/features/admin/admin_email_ai.dart:269` [SMTP] "COMPANY MAILBOX (SMTP)"
- `lib/features/admin/admin_email_ai.dart:274` [vault] "password is stored in a write-only vault readable"
- `lib/features/admin/admin_email_ai.dart:286` [SMTP] "SMTP host"
- `lib/features/admin/admin_email_ai.dart:303` [SMTP] "Mailbox address (SMTP user)"
- `lib/features/admin/admin_email_ai.dart:331` [vault] "Save to secure vault"
- `lib/features/admin/admin_email_ai.dart:375` [API] "Create a key at console.anthropic.com › API Keys"
- `lib/features/admin/admin_email_ai.dart:377` [vault] "the same write-only vault."
- `lib/features/admin/admin_email_ai.dart:384` [API] "Anthropic API key (sk-ant-…)"
- `lib/features/admin/admin_email_ai.dart:401` [vault] "Save to secure vault"
- `lib/features/admin/admin_email_ai.dart:416` [SMTP] "1. Company mailbox (SMTP) — used whenever the"
- `lib/features/admin/admin_email_ai.dart:417` [vault] "vault above is filled.\n"
- `lib/features/admin/admin_email_ai.dart:418` [Gateway, Apps Script] "2. Google Gateway — the Apps Script fallback;"
- `lib/features/admin/admin_email_ai.dart:421` [webhook] "3. Legacy master-sheet webhook — old setups"
- `lib/features/admin/admin_twilio.dart:59` [SID] "The Account SID should start with "AC" (from the Twilio"
- `lib/features/admin/admin_twilio.dart:64` [token] "That Auth Token looks too short — copy it from the"
- `lib/features/admin/admin_twilio.dart:129` [vault] "Twilio saved to the secure vault — WhatsApp is armed."
- `lib/features/admin/admin_twilio.dart:151` [SID] "Sent — Twilio accepted it (SID {…},"
- `lib/features/admin/admin_twilio.dart:152` [HTTP] "HTTP {…}). Check the CEO"
- `lib/features/admin/admin_twilio.dart:198` [SID] "configured · SID …$sidTail"
- `lib/features/admin/admin_twilio.dart:220` [vault] "vault is write-only."
- `lib/features/admin/admin_twilio.dart:258` [vault] "stored in a write-only vault readable only by"
- `lib/features/admin/admin_twilio.dart:265` [SID] "Account SID (starts with AC…)"
- `lib/features/admin/admin_twilio.dart:272` [token] "Auth Token"
- `lib/features/admin/admin_twilio.dart:306` [vault] "Save to secure vault"
- `lib/features/admin/admin_twilio.dart:324` [SID] "Console dashboard shows the Account SID and Auth"
- `lib/features/admin/admin_twilio.dart:325` [token] "Token — paste them above."
- `lib/features/admin/admin_twilio.dart:336` [function] "Usage & billing) so the delivery function"
- `lib/features/admin/admin_wa_vendor_templates.dart:101` [SID] "— Twilio accepted it (SID {…})."
- `lib/features/admin/admin_wa_vendor_templates.dart:124` [SID] "Template is live: SID found and Meta-approved"
- `lib/features/admin/admin_wa_vendor_templates.dart:127` [SID] "SID exists but WhatsApp approval is"
- `lib/features/admin/admin_wa_vendor_templates.dart:192` [SID] "template (SID {…}). At"
- `lib/features/admin/admin_wa_vendor_templates.dart:362` [SID] "The SID comes from Twilio Console › Content"
- `lib/features/admin/admin_wa_vendor_templates.dart:378` [SID] "Twilio Content SID (HX…)"
- `lib/features/admin/admin_wa_vendor_templates.dart:443` [SID] "A Twilio Content SID starts with "HX""
- `lib/features/admin/admin_wa_vendor_templates.dart:551` [SID] "messages. Database-driven: register a Content SID"
- `lib/features/admin/admin_wa_vendor_templates.dart:707` [SID] "press "Register template" and paste its HX… SID."
- `lib/features/admin/admin_wa_vendor_templates.dart:760` [SID] "SID NOT FOUND"
- `lib/features/admin/admin_wa_vendor_templates.dart:814` [SID] "Validate against Twilio — does the SID"
- `lib/features/admin/admin_wa_vendor_templates.dart:829` [SID] "Copy Content SID"
- `lib/features/admin/admin_wa_vendor_templates.dart:834` [SID] "SID copied."
- `lib/features/admin/admin_sheets.dart:102` [API] "API said: $serverError)."
- `lib/features/admin/admin_sheets.dart:222` [API] "API key set"
- `lib/features/admin/admin_sheets.dart:223` [API] "Add API key"
- `lib/features/admin/admin_sheets.dart:428` [API] "Google Sheets API key"
- `lib/features/admin/admin_sheets.dart:437` [Gateway] "the Gateway. Gateway-managed vendor sheets never need"
- `lib/features/admin/admin_sheets.dart:443` [API] "link. A free Google Cloud API key (Sheets API"
- `lib/features/admin/admin_sheets.dart:450` [API] "API key"
- `lib/features/admin/admin_sheets.dart:466` [API] "Google Sheets API key saved."
- `lib/features/admin/admin_logs.dart:90` [Gateway] "Every email attempt, Gateway action, and staff"
- `lib/features/admin/admin_logs.dart:244` [Gateway] "the Gateway job log"
- `lib/features/admin/admin_logs.dart:254` [Gateway] "No failed Gateway jobs on record."
- `lib/features/admin/admin_logs.dart:255` [Gateway] "No Gateway actions run yet. Every admin button that talks"
- `lib/features/admin/admin_logs.dart:256` [token] "to Google Sheets (create sheet, sync tabs, rotate token,"
- `lib/features/admin/admin_logs.dart:270` [Gateway] "Gateway answers."
- `lib/features/admin/admin_logs.dart:350` [HTTP] "HTTP {…}"
- `lib/features/admin/admin_delivery.dart:189` [endpoint] "exact reason if it is not. A supplier with no endpoint looks"
- `lib/features/admin/admin_delivery.dart:211` [deploy, function] "Functions are deployed and a request comes in."
- `lib/features/admin/admin_delivery.dart:258` [endpoint] "No sheet endpoint set — requests reach them by WhatsApp only,"
- `lib/features/admin/procurement_settings.dart:136` [Gateway, token] "The Sheet Gateway URL and shared token"
- `lib/features/admin/procurement_settings.dart:235` [Gateway, token] "Read-only: the Gateway URL and shared token"

**C. Raw error text.** 133 string literals interpolate `$e`, `$err` or `$error`, 48 of them inside snackbars (section 6, finding 2). What `$e` prints is the exception as the SDK words it, for example `[cloud_firestore/permission-denied] …`. Ten places test `e.toString().contains('permission-denied')` to swap in a readable sentence (`widgets/admin_ui.dart:762`, `:371`, `admin_dashboard_home.dart:553`, `admin_leads.dart:1406`); the sign-in screen maps every auth code to a sentence (`admin_screen.dart:188-210`) and is the model to copy.

**D. Collection names and ids.** `admin_services_cms.dart:600` shows `'$collection "{name}" deleted'` and `admin_content_cms.dart:297` "the $collection list", where `$collection` is the database collection name. `admin_staff.dart:445` points staff at `docs/TESTING_CREDENTIALS.md`.

### 9.2 Uppercase, letter-spaced labels

- `.toUpperCase()` is called 42 times in the 63 files: `admin_crm_insights.dart:216`, `admin_dashboard.dart:750`, `admin_dashboard_home.dart:202`, `admin_finance.dart:357`, `admin_finance.dart:727`, `admin_finance.dart:2445`, `admin_finance.dart:2818`, `admin_hotel_desk.dart:362`, `admin_hotel_desk.dart:376`, `admin_hotel_desk.dart:1865`, `admin_hotel_desk.dart:2045`, `admin_hotel_desk.dart:2442`, `admin_hotel_desk.dart:2759`, `admin_hotel_desk.dart:3596`, `admin_hotel_desk.dart:3836`, `admin_hotel_desk.dart:5265`, `admin_hotel_desk.dart:6041`, `admin_hotel_desk.dart:7006`, `admin_invoices.dart:91`, `admin_invoices.dart:412`, `admin_invoices.dart:528`, `admin_marketing.dart:241`, `admin_marketing.dart:282`, `admin_notify_matrix.dart:136`, `admin_notify_matrix.dart:366`, `admin_reconcile.dart:220`, `admin_screen.dart:283`, `admin_settings.dart:760`, `admin_staff.dart:215`, `admin_staff.dart:763`, `booking_costing.dart:188`, `booking_detail.dart:331`, `booking_reports_panel.dart:162`, `dashboard/dashboard_kpi_card.dart:65`, `dashboard/dashboard_panel.dart:42`, `finance_statement.dart:691`, `widgets/admin_sidebar.dart:326`, `widgets/admin_sidebar.dart:329`, `widgets/admin_topbar.dart:283`, `widgets/admin_topbar.dart:361`, `widgets/admin_ui.dart:69`, `widgets/admin_ui.dart:170`
- 138 string literals are typed in capitals (not counting the 60 sidebar group names in `widgets/admin_nav_config.dart` and `admin_dashboard.dart`, or codes such as "MF-VCH-BK"):

- `lib/features/admin/admin_crm_insights.dart:137` "TEAM ACTIVITY — TODAY"
- `lib/features/admin/admin_dashboard_home.dart:200` "CEO · SUPER ADMIN"
- `lib/features/admin/admin_email_ai.dart:269` "COMPANY MAILBOX (SMTP)"
- `lib/features/admin/admin_email_ai.dart:359` "AI TICKET EXTRACTION"
- `lib/features/admin/admin_email_ai.dart:412` "HOW DELIVERY CHOOSES A CHANNEL"
- `lib/features/admin/admin_finance.dart:283` "CASH & BANK BALANCES"
- `lib/features/admin/admin_finance.dart:297` "SALES BY DEPARTMENT · THIS MONTH"
- `lib/features/admin/admin_finance.dart:764` "PENDING"
- `lib/features/admin/admin_finance.dart:2627` "VENDOR COSTS"
- `lib/features/admin/admin_finance.dart:3269` "COST OF SALES"
- `lib/features/admin/admin_finance.dart:3272` "OPERATING EXPENSES"
- `lib/features/admin/admin_finance.dart:3274` "NET PROFIT"
- `lib/features/admin/admin_finance.dart:3332` "LIABILITIES"
- `lib/features/admin/admin_finance.dart:3342` "LIABILITIES + EQUITY"
- `lib/features/admin/admin_finance_saas.dart:69` "SALES POSTING"
- `lib/features/admin/admin_finance_saas.dart:122` "RECEIPTS (MONEY IN)"
- `lib/features/admin/admin_finance_saas.dart:138` "PURCHASES & PAYMENTS (MONEY OUT)"
- `lib/features/admin/admin_finance_saas.dart:161` "GENERAL VOUCHERS"
- `lib/features/admin/admin_finance_saas.dart:512` "COST BREAKDOWN"
- `lib/features/admin/admin_finance_saas.dart:708` "CUSTOM CHARGES"
- `lib/features/admin/admin_finance_saas.dart:1349` "· DISABLED"
- `lib/features/admin/admin_finance_saas.dart:1458` "PERMISSIONS"
- `lib/features/admin/admin_group_tickets.dart:662` "FLIGHT SEGMENTS"
- `lib/features/admin/admin_group_tickets.dart:678` "OUTBOUND"
- `lib/features/admin/admin_group_tickets.dart:679` "SEGMENT ${i + 1}"
- `lib/features/admin/admin_hotel_desk.dart:1124` "ERROR — ${h['emailError'] ?? h['email']}"
- `lib/features/admin/admin_hotel_desk.dart:1127` "CONFIGURED"
- `lib/features/admin/admin_hotel_desk.dart:1130` "UNREACHABLE — $e"
- `lib/features/admin/admin_hotel_desk.dart:1174` "ERROR — ${e.toString().replaceFirst('Exception: ', '')}"
- `lib/features/admin/admin_hotel_desk.dart:1192` "MISSING — ${gw ? '' : 'Gateway URL '}"
- `lib/features/admin/admin_hotel_desk.dart:1900` "HOUSE DEFAULT"
- `lib/features/admin/admin_hotel_desk.dart:2385` "REQUESTS"
- `lib/features/admin/admin_hotel_desk.dart:2386` "VENDORS"
- `lib/features/admin/admin_hotel_desk.dart:2387` "DELIVERY"
- `lib/features/admin/admin_hotel_desk.dart:2586` "NO VENDOR MATCHED"
- `lib/features/admin/admin_hotel_desk.dart:2632` "NO VENDOR MATCHED"
- `lib/features/admin/admin_hotel_desk.dart:3385` "GOOGLE SHEET DELIVERY"
- `lib/features/admin/admin_hotel_desk.dart:3399` "VENDOR WHATSAPP"
- `lib/features/admin/admin_hotel_desk.dart:3422` "QUOTATIONS RECEIVED"
- `lib/features/admin/admin_hotel_desk.dart:3440` "CUSTOMER DELIVERY"
- `lib/features/admin/admin_hotel_desk.dart:4714` "BEST VALUE"
- `lib/features/admin/admin_hotel_desk.dart:4736` "CHEAPEST"
- `lib/features/admin/admin_hotel_desk.dart:5341` "AI EXTRACTED"
- `lib/features/admin/admin_hotel_desk.dart:5342` "REVIEWED"
- `lib/features/admin/admin_hotel_desk.dart:5343` "NEEDS REVIEW"
- `lib/features/admin/admin_hotel_desk.dart:5344` "EXTRACT FAILED"
- `lib/features/admin/admin_hotel_desk.dart:5345` "AI OFF"
- `lib/features/admin/admin_hotel_desk.dart:5346` "MEDIA REMOVED"
- `lib/features/admin/admin_hotel_desk.dart:5347` "PROCESSING"
- `lib/features/admin/admin_hotel_desk.dart:5719` "SYNC FAILING"
- `lib/features/admin/admin_hotel_desk.dart:6088` "INACTIVE"
- `lib/features/admin/admin_hotel_desk.dart:6155` "RECENT QUOTES"
- `lib/features/admin/admin_hotel_desk.dart:6646` "${t['tab']}: ERROR ${t['error']}"
- `lib/features/admin/admin_hotel_desk.dart:7922` "· HIDDEN"
- `lib/features/admin/admin_hotel_desk.dart:8110` "RECENT SYNC FAILURES"
- `lib/features/admin/admin_invoices.dart:412` "RECEIPT"
- `lib/features/admin/admin_invoices.dart:528` "RECEIPT"
- `lib/features/admin/admin_invoices.dart:612` "LINE ITEMS"
- `lib/features/admin/admin_invoices.dart:1037` "LINE ITEMS"
- `lib/features/admin/admin_journal.dart:335` "BALANCED"
- `lib/features/admin/admin_journal.dart:336` "OUT BY ${_rs((_drTotal - _crTotal).abs())}"
- `lib/features/admin/admin_leads.dart:1116` "WHERE THIS LEAD CAME FROM"
- `lib/features/admin/admin_leads.dart:1124` "FORM QUESTIONS & ANSWERS"
- `lib/features/admin/admin_leads.dart:1330` "CUSTOMER REQUIREMENTS"
- `lib/features/admin/admin_leads.dart:1346` "DEAL VALUE (PKR)"
- `lib/features/admin/admin_leads.dart:1365` "FINAL RESULT"
- `lib/features/admin/admin_leads.dart:1374` "HISTORY & NOTES"
- `lib/features/admin/admin_logs.dart:110` "GATEWAY JOBS"
- `lib/features/admin/admin_logs.dart:111` "NOTIFICATIONS"
- `lib/features/admin/admin_logs.dart:112` "INTERNAL QUEUE"
- `lib/features/admin/admin_marketing.dart:204` "NO ROUTING"
- `lib/features/admin/admin_marketing.dart:238` "SHOWS $name FORM — RE-SAVE"
- `lib/features/admin/admin_marketing.dart:240` "NO FORM — WHATSAPP ONLY"
- `lib/features/admin/admin_marketing.dart:279` "SCHEDULED / WINDOW"
- `lib/features/admin/admin_marketing.dart:281` "ARCHIVED"
- `lib/features/admin/admin_reconcile.dart:146` "RECONCILED"
- `lib/features/admin/admin_screen.dart:563` "STAFF PORTAL"
- `lib/features/admin/admin_staff.dart:736` "PERMISSION PROFILE"
- `lib/features/admin/admin_twilio.dart:252` "CREDENTIALS"
- `lib/features/admin/admin_twilio.dart:317` "SETUP GUIDE"
- `lib/features/admin/admin_visas.dart:93` "POPULAR"
- `lib/features/admin/admin_wa_vendor_templates.dart:755` "META-APPROVED"
- `lib/features/admin/admin_wa_vendor_templates.dart:758` "AWAITING META APPROVAL"
- `lib/features/admin/admin_wa_vendor_templates.dart:759` "REJECTED BY META"
- `lib/features/admin/admin_wa_vendor_templates.dart:760` "SID NOT FOUND"
- `lib/features/admin/admin_wa_vendor_templates.dart:761` "CHECK FAILED"
- `lib/features/admin/admin_wa_vendor_templates.dart:762` "NOT VALIDATED"
- `lib/features/admin/booking_costing.dart:80` "COSTING & PROFIT"
- `lib/features/admin/booking_costing.dart:100` "PER SERVICE"
- `lib/features/admin/booking_costing.dart:114` "OTHER COSTS"
- `lib/features/admin/booking_detail.dart:160` "READY TO TRAVEL"
- `lib/features/admin/booking_detail.dart:166` "TRAVELS TODAY"
- `lib/features/admin/booking_detail.dart:351` "SERVICES"
- `lib/features/admin/booking_detail.dart:436` "CUSTOMER & LINKS"
- `lib/features/admin/booking_detail.dart:661` "OVERDUE"
- `lib/features/admin/booking_detail.dart:751` "HISTORY"
- `lib/features/admin/booking_detail.dart:1042` "DEADLINES"
- `lib/features/admin/booking_documents_panel.dart:54` "DOCUMENTS"
- `lib/features/admin/booking_documents_panel.dart:63` "${missing.length} MISSING"
- `lib/features/admin/booking_documents_panel.dart:65` "COMPLETE"
- `lib/features/admin/booking_documents_panel.dart:83` "ALSO ON FILE"
- `lib/features/admin/booking_quick_add.dart:240` "CUSTOMER"
- `lib/features/admin/booking_quick_add.dart:282` "SERVICE"
- `lib/features/admin/booking_quick_add.dart:482` "ADDED IN THIS SITTING"
- `lib/features/admin/booking_quick_add.dart:494` "ADDED IN THIS SITTING · ${_added.length}"
- `lib/features/admin/campaign_form_panel.dart:145` "EDITED FOR THIS CAMPAIGN"
- `lib/features/admin/campaign_form_panel.dart:147` "DEFAULT FOR THIS SERVICE"
- `lib/features/admin/campaign_routing_panel.dart:81` "CAMPAIGN ${widget.slug}"
- `lib/features/admin/campaign_routing_panel.dart:265` "INACTIVE"
- `lib/features/admin/procurement_settings.dart:67` "AWAITING VENDOR RESPONSE"
- `lib/features/admin/procurement_settings.dart:71` "RECEIVED"
- `lib/features/admin/procurement_settings.dart:75` "QUOTATION SELECTED"
- `lib/features/admin/procurement_settings.dart:80` "QUOTATION LOST"
- `lib/features/admin/procurement_settings.dart:85` "QUOTATION WON — CONFIRMED"
- `lib/features/admin/procurement_settings.dart:90` "NEED BOOKING"
- `lib/features/admin/procurement_settings.dart:95` "BOOKING RECEIVED"
- `lib/features/admin/procurement_settings.dart:100` "PAYMENT RECEIVED — PLEASE ISSUE"
- `lib/features/admin/procurement_settings.dart:105` "REQUEST CANCELLED"
- `lib/features/admin/procurement_settings.dart:253` "WHAT THE SUPPLIER\'S SHEET SAYS"
- `lib/features/admin/procurement_settings.dart:259` "WHAT THE CUSTOMER SEES"
- `lib/features/admin/quotation/admin_quotation_bookings.dart:154` "CONFIRMED BOOKINGS"
- `lib/features/admin/quotation/admin_quotation_bookings.dart:155` "VOUCHERS"
- `lib/features/admin/quotation/admin_quotation_builder.dart:2204` "GROSS TOTAL (SAR)"
- `lib/features/admin/quotation/admin_quotation_builder.dart:2260` "GROSS TOTAL (PKR)"
- `lib/features/admin/quotation/admin_quotation_builder.dart:2348` "NET TOTAL (PKR)"
- `lib/features/admin/quotation/admin_quotation_builder.dart:2362` "NET (SAR) ${p.netTotalSar.toStringAsFixed(0)} ·"
- `lib/features/admin/quotation/admin_quotation_builder.dart:2587` "NET TOTAL"
- `lib/features/admin/quotation/admin_quotation_masters.dart:151` "TRANSPORT + ZIYARAT"
- `lib/features/admin/quotation/admin_quotation_masters.dart:152` "SERVICE CATALOG"
- `lib/features/admin/quotation/admin_quotation_masters.dart:153` "QUOTATION TYPES"
- `lib/features/admin/quotation/admin_quotation_masters.dart:154` "RATE CHANGE LOG"
- `lib/features/admin/quotation/admin_quotation_masters.dart:176` "SERVICE CATALOG"
- `lib/features/admin/widgets/admin_quotation_button.dart:52` "QUOTATIONS"
- `lib/features/admin/widgets/admin_quotation_button.dart:53` "BOOKINGS & VOUCHERS"
- `lib/features/admin/widgets/admin_quotation_button.dart:54` "MASTERS"
- `lib/features/admin/widgets/admin_sidebar.dart:185` "CONSOLE"
- `lib/features/admin/widgets/admin_sidebar.dart:328` "CEO · SUPER ADMIN"
- `lib/features/admin/widgets/admin_topbar.dart:360` "CEO / SUPER ADMIN"

- They are drawn with `AppType.eyebrow` (92 uses; 12 px Montserrat bold, tracking 3.0) or `AppType.labelSmall` (21 uses; 9 px, tracking 0.8), then resized by hand. Tracking literals in use: 1 ×4, 1.1 ×3, 1.2 ×5, 1.3, 1.4 ×7, 1.6 ×3, 2.2, 2.8.
- Three uses of capitals carry meaning and need a real component instead: status badges ("NEEDS REVIEW", "EXTRACT FAILED", "SYNC FAILING", "NO VENDOR MATCHED", "AWAITING META APPROVAL"), section headings inside cards and dialogs ("CUSTOMER REQUIREMENTS", "LINE ITEMS", "DEADLINES"), and tab labels ("REQUESTS", "VENDORS", "DELIVERY", "GATEWAY JOBS"). Role is also shouted: "CEO · SUPER ADMIN" (`widgets/admin_sidebar.dart:328`, `admin_dashboard_home.dart:200`) and "CEO / SUPER ADMIN" (`widgets/admin_topbar.dart:360`), spelled two ways.

### 9.3 Glyphs

`node tool/build/check_glyphs.mjs` passes today: "every rendered character is covered by the 10 bundled fonts". There is no U+2192 arrow in the 86 files. Non-ASCII characters in rendered code, with counts: em dash `—` 616, middle dot `·` 280, ellipsis `…` 116, right chevron `›` 73, en dash `–` 34, bullet `•` 26, multiplication `×` 7, curly quotes `“ ”` 3 each, left chevron `‹` 2, minus `−` 2, `»` 1, `÷` 1, `≈` 1. All are in both Montserrat and Nunito.

Two things the guard does not cover and the redesign should know:

- **Emoji** are exempt in the guard and are drawn from a font downloaded at run time from fonts.gstatic.com (`tool/build/check_glyphs.mjs`, the `delegated` rule and its comment). Five are rendered in the console: `admin_content_cms.dart:445` 📷, `:446` 🎬, `:583` 🖼 (markers in list labels), `admin_logs.dart:211` 🎉 ("No failed emails on record. 🎉"), and `vendor_pipeline_dialogs.dart:1105` 🧾 (inside a WhatsApp message preview). On an office network that blocks that host they show as boxes.
- **Urdu text** appears in the UI layer once: `quotation/admin_quotation_builder.dart:2641` (the document-language option labelled "Urdu — اردو"). It belongs to the Urdu/English language choice and must stay; all other Arabic-script text is in the PDF document files.

The em dash is the console's main punctuation (616 uses): titles ("{number} — complete submission"), empty states, tooltips and placeholders for a missing value (`'—'`, `widgets/admin_ui.dart:1014`). A redesigned copy style should decide on one use for it.

---

## 10. The 15 biggest consistency gaps, ranked

Ranked by how often a staff member meets the problem and how much it costs them. Each line gives the measure, where it is worst, and the section that holds the detail.

| # | gap | measure | worst in | detail |
|---:|---|---|---|---|
| 1 | **Most data has no loading or error state** | 106 provider reads fall back to "empty" silently; 25 use the designed `AsyncSection`; 6 page-level bare spinners | `admin_finance.dart` 34, `admin_hotel_desk.dart` 29 | 7 |
| 2 | **Failure and success look alike, and failures print code** | 157 snackbars: 126 uncoloured, 48 show the raw exception, 0 have an action; shared helper prints `'Failed: $e'`; 133 strings interpolate `$e` | `admin_hotel_desk.dart` 13 raw, `vendor_pipeline_dialogs.dart` 6 | 6 |
| 3 | **Phone layout is sideways scrolling** | 6 `AppTable` screens + 3 `DataTable`s scroll horizontally; 26 of 63 UI files have no responsive logic; 47 fixed-width fields of 100 px or more; row actions in fixed 520 / 380 px slots; 0 dialogs become sheets | `quotation/admin_quotation_builder.dart` (3,833 lines, 0 hooks), finance and procurement dialogs | 8 |
| 4 | **Inline validation is missing** | 257 text inputs, 10 `validator:`, 6 `errorText:`, 1 `Form` | every form dialog | 8.6 |
| 5 | **The type scale is overridden by hand** | 375 `fontSize:` literals, 28 sizes, 238 off-scale; 179 below 12 px, 62 below 11 px; screen title 19 / 22 / 24 px; 488 `.copyWith(` | `admin_hotel_desk.dart` 85 literals in 16 sizes, `admin_finance.dart` 33 in 13 | 2 |
| 6 | **Destructive actions are not handled one way** | 11 act at once with no confirm (2 of them discard an autosaved quotation draft); 30 confirm, through 2 implementations and 11 different button wordings; 0 undo | `admin_marketing.dart` (Pause / Archive), `admin_staff.dart` (Suspend), `booking_costing.dart` | 6.2 |
| 7 | **Icon-only actions** | 148 `IconButton`s (22 with no tooltip) + 9 popup menus; 1 semantic label in 63 files; row icons at 16 px with shrunken tap targets | list rows in finance, CMS, procurement | 5 |
| 8 | **One palette, three spellings, and a broken dark mode** | `cc.*` 1,115, static `AppColors.*` 72, unused `AdminColors` file; dark switch leaves Dashboard KPI cards white with pale figures, recolours 12 buttons, and drops the console's button / field / card theme | `dashboard/*.dart`, `import_preview.dart`, 12 `styleFrom(backgroundColor: cc.ink800)` | 1, 5 |
| 9 | **The same component built many times** | cards: 3 recipes + 136 hand-drawn `Container` boxes; KPI tiles: `StatCard`, `DashboardKpiCard`, `_Kpi`, `_kpi`, `_stat`, `_kpiStrip`, `_kpiRow`, `_KpiWrap`, `_tiles`, `_fig`; status pills: `StatusPill` + 10 private builders (`_statusPill` ×2, `_routingPill`, `_deskPill`, `_extractBadge`, `_chip` ×3, `_Pill`, `_choiceChip`); empty states: 6 builders | `admin_hotel_desk.dart`, `admin_finance.dart`, `admin_marketing.dart` | 4, 7 |
| 10 | **No button hierarchy** | Filled 142 / Outlined 100 / Text 158 chosen per screen; 38 `.styleFrom(` overrides; 3 button sizes; destructive styled 3 ways | `admin_hotel_desk.dart` 16 overrides | 5 |
| 11 | **Technical words on screen** | 223 strings with a technical term; 49 on everyday screens ("B2B / B2C" 16, "backend" 12, "slug" 12); 174 on setup screens that share the sidebar | `admin_hotel_desk.dart` 74, `vendor_pipeline_dialogs.dart` 32 | 9.1 |
| 12 | **Shouted labels** | 138 strings typed in capitals + 42 `.toUpperCase()`; 92 `AppType.eyebrow` at tracking 3.0 with 8 hand-tuned alternatives; type down to 8 px | status badges and section heads in `admin_hotel_desk.dart` (30), `procurement_settings.dart` (11), `admin_finance.dart` (10) | 9.2 |
| 13 | **Empty states have no single voice** | 143 "No … / Nothing … / … yet" strings in about 12 wording families; `EmptyState` used 14 times, 7 with a next-step button | everywhere | 7.3 |
| 14 | **Dialogs come in many shapes** | 107 dialogs: 3 shells, 19 different widths through `dialogWidth()`, 7 with their own width, 5 with an unlabelled X, 60 "Cancel" buttons; 129 snackbars written inline with no shared helper | `admin_hotel_desk.dart` 29 dialogs, `admin_finance.dart` 11 | 6, 8.5 |
| 15 | **Spacing and radius written as numbers in the newest files** | 258 of 501 `EdgeInsets` and 414 `SizedBox` gaps use literals (about 80 off the scale); radius `8` typed 18 times; page padding 16 or 24, card padding 16 / 18 / 20 | `quotation/*.dart`, `widgets/admin_sidebar.dart`, `campaign_*.dart` | 3, 4 |

What is already consistent and worth keeping as the base: fonts (only Montserrat and Nunito, 0 other families, 0 `Theme.of(context).textTheme`); colour (86% through `cc`, only `Colors.white` / `transparent` from Material, 22 raw hex in live UI files); radius (128 token uses to 31 literals); `SectionToolbar` on 17 screens; `AsyncSection`'s skeleton + retry where it is used; `confirmDialog` and `runGuarded` as ideas; all four build guards green.

---

## 11. Per-file drift table

One row per UI file that draws anything, sorted by the share of raw values. Columns:

- **token uses** = `cc.*` + `AppSpace.*` + `AppType.*` + `AppRadius.*` + `AppShadows.*` (the older system; the newer one has 0 uses anywhere).
- **raw** = `Color(0x…)` + `Colors.*`; `fontSize:` literals + bare `TextStyle(` + `letterSpacing:` literals; `EdgeInsets` calls holding a number + literal `SizedBox` gaps of 48 or less + literal `spacing:`; literal `circular(n)` + `BoxShadow(`.
- **raw share** = raw / (raw + token uses). **shared-kit uses** = `SectionToolbar`, `AdminPanel`, `StatCard`, `StatusPill`, `AppTable`, `FilterDropdown`, `EmptyState`, `AsyncSection`, `confirmDialog`, `runGuarded`, `dialogWidth`. **responsive hooks** = `LayoutBuilder`, `MediaQuery`, `AdaptiveRow`, `DualPane`, `ResponsivePage`, `dialogWidth`.

| file | lines | token uses (cc+AppSpace+AppType+AppRadius+AppShadows) | static AppColors/AdminColors | raw colour | raw type (fontSize/TextStyle/letterSpacing) | raw spacing | raw radius/shadow | raw total | raw share % | raw per 100 lines | shared-kit widget uses | responsive hooks |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| design/admin_tokens.dart | 194 | 0 | 11 | 24 | 17 | 0 | 3 | 44 | 100 | 22.7 | 0 | 0 |
| (procurement)/new_request_dialog.dart | 418 | 0 | 0 | 0 | 2 | 9 | 0 | 11 | 100 | 2.6 | 0 | 0 |
| booking_service_form.dart | 225 | 1 | 0 | 0 | 4 | 1 | 0 | 5 | 83 | 2.2 | 0 | 0 |
| widgets/admin_sidebar.dart | 433 | 12 | 10 | 19 | 10 | 17 | 1 | 47 | 80 | 10.9 | 0 | 0 |
| widgets/admin_quotation_button.dart | 126 | 6 | 0 | 3 | 1 | 2 | 2 | 8 | 57 | 6.3 | 0 | 0 |
| campaign_form_panel.dart | 431 | 16 | 0 | 0 | 0 | 18 | 2 | 20 | 56 | 4.6 | 0 | 0 |
| quotation/quotation_pdf_actions.dart | 324 | 4 | 0 | 0 | 0 | 4 | 0 | 4 | 50 | 1.2 | 0 | 0 |
| dashboard/dashboard_section_header.dart | 51 | 2 | 2 | 1 | 1 | 0 | 0 | 2 | 50 | 3.9 | 0 | 0 |
| quotation/admin_quotation_bookings.dart | 822 | 46 | 0 | 0 | 4 | 33 | 3 | 40 | 47 | 4.9 | 3 | 0 |
| admin_marketing.dart | 1544 | 44 | 0 | 1 | 12 | 20 | 3 | 36 | 45 | 2.3 | 7 | 2 |
| campaign_routing_panel.dart | 516 | 43 | 0 | 0 | 4 | 24 | 3 | 31 | 42 | 6.0 | 0 | 0 |
| (core/export)/import_preview.dart | 343 | 13 | 6 | 0 | 4 | 5 | 0 | 9 | 41 | 2.6 | 0 | 0 |
| quotation/admin_quotation_masters.dart | 350 | 31 | 0 | 0 | 0 | 18 | 3 | 21 | 40 | 6.0 | 4 | 0 |
| procurement_settings.dart | 365 | 33 | 0 | 0 | 11 | 10 | 0 | 21 | 39 | 5.8 | 1 | 1 |
| quotation/admin_quotation_builder.dart | 3833 | 216 | 0 | 7 | 11 | 105 | 8 | 131 | 38 | 3.4 | 0 | 0 |
| vendor_pipeline_dialogs.dart | 1172 | 44 | 0 | 0 | 21 | 6 | 0 | 27 | 38 | 2.3 | 4 | 4 |
| widgets/admin_topbar.dart | 373 | 40 | 1 | 2 | 7 | 14 | 1 | 24 | 38 | 6.4 | 0 | 1 |
| quotation/admin_quotation_list.dart | 939 | 37 | 0 | 1 | 4 | 16 | 2 | 23 | 38 | 2.4 | 10 | 0 |
| admin_screen.dart | 745 | 54 | 33 | 4 | 13 | 15 | 0 | 32 | 37 | 4.3 | 0 | 1 |
| admin_hotel_desk.dart | 8145 | 387 | 1 | 4 | 114 | 97 | 3 | 218 | 36 | 2.7 | 21 | 15 |
| dashboard/dashboard_panel.dart | 61 | 6 | 4 | 0 | 2 | 1 | 0 | 3 | 33 | 4.9 | 0 | 0 |
| firestore_health.dart | 145 | 6 | 0 | 0 | 0 | 3 | 0 | 3 | 33 | 2.1 | 0 | 0 |
| admin_delivery.dart | 429 | 64 | 0 | 2 | 18 | 10 | 0 | 30 | 32 | 7.0 | 0 | 0 |
| admin_reconcile.dart | 228 | 30 | 0 | 1 | 10 | 3 | 0 | 14 | 32 | 6.1 | 0 | 0 |
| booking_documents_panel.dart | 331 | 30 | 0 | 0 | 9 | 5 | 0 | 14 | 32 | 4.2 | 4 | 0 |
| admin_whatsapp_templates.dart | 239 | 17 | 0 | 3 | 3 | 1 | 1 | 8 | 32 | 3.3 | 4 | 1 |
| admin_journal.dart | 364 | 39 | 0 | 2 | 8 | 7 | 0 | 17 | 30 | 4.7 | 0 | 0 |
| booking_calendar_view.dart | 298 | 28 | 0 | 0 | 2 | 8 | 1 | 11 | 28 | 3.7 | 3 | 1 |
| dashboard/dashboard_kpi_card.dart | 110 | 11 | 5 | 0 | 3 | 1 | 0 | 4 | 27 | 3.6 | 0 | 0 |
| admin_notify_matrix.dart | 452 | 52 | 0 | 0 | 8 | 10 | 0 | 18 | 26 | 4.0 | 5 | 4 |
| admin_dashboard_home.dart | 909 | 82 | 3 | 9 | 12 | 6 | 0 | 27 | 25 | 3.0 | 1 | 3 |
| voucher_action.dart | 73 | 3 | 0 | 0 | 0 | 1 | 0 | 1 | 25 | 1.4 | 0 | 0 |
| admin_staff.dart | 943 | 51 | 0 | 0 | 7 | 9 | 0 | 16 | 24 | 1.7 | 13 | 2 |
| finance_statement.dart | 704 | 44 | 0 | 0 | 8 | 5 | 0 | 13 | 23 | 1.8 | 3 | 2 |
| widgets/admin_ui.dart | 1030 | 101 | 0 | 4 | 9 | 16 | 0 | 29 | 22 | 2.8 | 10 | 5 |
| admin_group_tickets.dart | 894 | 46 | 0 | 0 | 4 | 9 | 0 | 13 | 22 | 1.5 | 17 | 1 |
| admin_finance.dart | 3652 | 223 | 2 | 2 | 37 | 19 | 0 | 58 | 21 | 1.6 | 17 | 8 |
| booking_detail.dart | 1173 | 95 | 0 | 0 | 13 | 12 | 0 | 25 | 21 | 2.1 | 17 | 6 |
| admin_wa_vendor_templates.dart | 892 | 61 | 0 | 1 | 6 | 9 | 0 | 16 | 21 | 1.8 | 11 | 2 |
| booking_costing.dart | 301 | 31 | 0 | 0 | 5 | 3 | 0 | 8 | 21 | 2.7 | 3 | 1 |
| admin_visas.dart | 330 | 19 | 0 | 0 | 3 | 2 | 0 | 5 | 21 | 1.5 | 5 | 1 |
| admin_invoices.dart | 1246 | 60 | 0 | 0 | 4 | 11 | 0 | 15 | 20 | 1.2 | 18 | 2 |
| booking_reports_panel.dart | 318 | 34 | 0 | 0 | 3 | 5 | 0 | 8 | 19 | 2.5 | 5 | 3 |
| booking_quick_add.dart | 678 | 29 | 0 | 0 | 2 | 5 | 0 | 7 | 19 | 1.0 | 2 | 4 |
| admin_logs.dart | 430 | 26 | 0 | 1 | 3 | 2 | 0 | 6 | 19 | 1.4 | 5 | 0 |
| admin_finance_saas.dart | 1511 | 131 | 1 | 0 | 14 | 13 | 0 | 27 | 17 | 1.8 | 9 | 3 |
| quotation/quotation_new_flow.dart | 685 | 99 | 0 | 3 | 1 | 16 | 0 | 20 | 17 | 2.9 | 0 | 3 |
| admin_content_cms.dart | 1147 | 41 | 0 | 0 | 3 | 4 | 1 | 8 | 16 | 0.7 | 10 | 4 |
| admin_dashboard.dart | 787 | 27 | 0 | 0 | 1 | 4 | 0 | 5 | 16 | 0.6 | 2 | 2 |
| admin_settings.dart | 880 | 97 | 1 | 0 | 10 | 4 | 0 | 14 | 13 | 1.6 | 0 | 0 |
| admin_leads.dart | 1734 | 77 | 0 | 0 | 5 | 7 | 0 | 12 | 13 | 0.7 | 33 | 3 |
| admin_packages.dart | 834 | 48 | 0 | 0 | 2 | 5 | 0 | 7 | 13 | 0.8 | 12 | 1 |
| admin_sheets.dart | 756 | 45 | 0 | 0 | 2 | 5 | 0 | 7 | 13 | 0.9 | 17 | 4 |
| admin_services_cms.dart | 616 | 27 | 0 | 0 | 2 | 2 | 0 | 4 | 13 | 0.6 | 7 | 3 |
| admin_booking_crm.dart | 747 | 54 | 0 | 0 | 1 | 5 | 0 | 6 | 10 | 0.8 | 14 | 0 |
| widgets/app_table.dart | 1047 | 70 | 0 | 0 | 1 | 4 | 0 | 5 | 7 | 0.5 | 1 | 3 |
| admin_crm_insights.dart | 278 | 34 | 0 | 0 | 2 | 0 | 0 | 2 | 6 | 0.7 | 11 | 0 |
| admin_twilio.dart | 378 | 37 | 0 | 0 | 1 | 0 | 0 | 1 | 3 | 0.3 | 5 | 0 |
| admin_email_ai.dart | 434 | 44 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0.0 | 7 | 0 |
| dashboard/dashboard_progress_bar.dart | 39 | 1 | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 0.0 | 0 | 0 |
| widgets/admin_responsive.dart | 216 | 7 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0.0 | 0 | 5 |
| widgets/voucher_pdf_button.dart | 46 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0.0 | 0 | 0 |
| **TOTAL** | **50015** | **3057** | **83** | **94** | **464** | **646** | **37** | **1241** | **29** | **2.5** | **321** | **101** |

Reading the table:

1. **Console-wide, 29% of visual values are raw** (1,241 raw against 3,057 token uses), about 2.5 per 100 lines.
2. **The files furthest from the system are the newest ones.** `widgets/admin_sidebar.dart` (80% raw: 0 `cc`, 0 `AppSpace`, 16 `Colors.white`, 10 static `AppColors`), `widgets/admin_quotation_button.dart` (57%), `quotation/admin_quotation_bookings.dart` (47%), `quotation/admin_quotation_masters.dart` (40%), `quotation/admin_quotation_builder.dart` (38%, 131 raw values, the second-highest count), `quotation/admin_quotation_list.dart` (38%), `widgets/admin_topbar.dart` (38%), the `dashboard/*.dart` widgets (27 to 50%, all on static `AppColors`). The "Mavens Live" work did not move these to the new tokens; it wrote numbers.
3. **By volume, two files hold 28% of all raw values**: `admin_hotel_desk.dart` 218 (8,145 lines; 85 font-size literals, 24 bare `TextStyle`s, 62 literal gaps) and `quotation/admin_quotation_builder.dart` 131.
4. **Outside both systems entirely**: `(procurement)/new_request_dialog.dart` (0 token uses; Material defaults plus literals), `booking_service_form.dart` (1 token use), `campaign_form_panel.dart` and `campaign_routing_panel.dart` (no `AppSpace`, literal gaps and radius).
5. **Closest to one system**: `admin_email_ai.dart` (0 raw), `admin_twilio.dart` (3%), `admin_crm_insights.dart` (6%), `widgets/app_table.dart` (7%), `admin_booking_crm.dart` (10%), `admin_leads.dart`, `admin_packages.dart`, `admin_sheets.dart`, `admin_services_cms.dart`, `admin_settings.dart` (13%).
6. **21 UI files with widgets use none of the shared kit** and build their own boxes, pills and headers: `quotation/admin_quotation_builder.dart`, `quotation/quotation_new_flow.dart`, `admin_settings.dart`, `admin_journal.dart`, `admin_reconcile.dart`, `admin_delivery.dart`, `admin_screen.dart`, `campaign_form_panel.dart`, `campaign_routing_panel.dart`, `booking_service_form.dart`, `firestore_health.dart`, `quotation/quotation_pdf_actions.dart`, the four `dashboard/*.dart`, and the shell widgets.

`design/admin_tokens.dart` shows 100% raw because it is a token definition file; it is in the table only so its 24 colours and 13 type styles are not mistaken for live usage.

---

## 12. Things that touch the hard constraints

Facts from this audit that the redesign plan must carry because they sit on a hard constraint.

**Numbering formats are produced inside screen files.** A UI-only restyle of these files must leave these lines alone: `admin_invoices.dart:38-39` (`docNumber('MF-INV${b2b ? '-B2B' : ''}')`), `admin_finance.dart:1434` (`docNumber('MF-VCH')`), `:2195` and `:2741` (`'MF-FILE'`), `:2241` (`stableImportRef('MF-VCH-BK', …)`), `admin_journal.dart:91` (`docNumber('JV', on: _date)`), `finance_statement.dart:614` (`'MF-IMP'`). On-screen copy also quotes formats and must stay accurate: "MFLY-BKG-YYYY-NNNN" (`quotation/admin_quotation_bookings.dart:300`, `:324`), "(MFLY-<TYPE>-<YEAR>-<NNNN>)" (`quotation/admin_quotation_list.dart:467`).

**Document designs.** The 7 `PDF` files (`quotation/document/document_pdf.dart`, `document_pdf_fonts.dart`, `document_pdf_theme.dart`, `document_strings.dart`, `quotation_pdf_premium.dart`, `quotation_pdf_simple.dart`, `voucher_pdf.dart`; 3,103 lines, 164 `PdfColor` references) have their own colours and type sizes. They are deliberately outside every total in this report. A token sweep must exclude `lib/features/admin/quotation/document/`.

**Urdu / English.** The only Arabic-script text in the UI layer is the option label "Urdu — اردو" at `quotation/admin_quotation_builder.dart:2641`. The glyph guard exempts that range; keep the label as it is.

**KEEP items and what this audit found on each.**

| KEEP item | where | finding to carry |
|---|---|---|
| Autosave drafts with restore | `quotation/admin_quotation_builder.dart:1054` (`_autosaveChip`), `:1105-1140` (restore banner), `quotation/admin_quotation_list.dart:325-328`, `:760-775` | "Discard" and "Discard draft" delete the draft at once with no confirm and no undo (6.2 A) |
| Popup-guided quotation creation | `quotation/quotation_new_flow.dart:128-135` | a `Dialog` capped at 760 px with its own breakpoints 400 / 560 / 640; first step asks "B2C — Direct customer" / "B2B — Travel agent" (`:303`, `:308`); passenger +/- buttons have no tooltip (`:533`, `:541`) |
| Validity indicator | `quotation/admin_quotation_builder.dart:3523-3560` (step chips), `quotation/quotation_step_validity.dart` | step bar is a horizontal scroller (`:3473`); chip uses a literal 160 ms `Duration` and a 30 px circle |
| List KPI strip | `quotation/admin_quotation_list.dart:446`, `:627` (`_kpiStrip`) | built from `StatCard`; one of 10 KPI-tile builders in the console (gap 9) |
| Per-row Open / Edit / Download / Print / WhatsApp / Duplicate | `quotation/admin_quotation_list.dart:820-900`, `quotation/quotation_pdf_actions.dart` | fixed 520 px slot with scale-down; shrunken buttons (10×8 padding, 12.5 px text, `shrinkWrap` tap target); reached on a phone only by sideways scroll |
| Voucher picker | `quotation/admin_quotation_bookings.dart:437` onward (`_VouchersTab`), `:774` | empty text "No confirmed quotations match — type the number below." |

**Brand colours.** Navy `#102748` is `ink800` and blue `#004577` is `ink500` (`lib/core/design/tokens.dart:21`, `:24`): used 56 and 58 times through `cc` / `AppColors`. Ice blue `#0E7BDA` is `gold500` (`tokens.dart:38`) and is used only 9 times; the interactive accent the console actually paints with is `gold600` `#0063BE` (75 uses) and `gold700` `#0052A6` (58). The plan should say which of the three blues is "the" accent.

**Fonts.** Only Montserrat and Nunito are requested (`AppType`, 830 uses; the theme aliases the family named "Roboto" to Nunito, `pubspec.yaml:75-102`). No file in scope asks for another family, so the redesign adds no font weight to the bundle by staying on `AppType`.

**Build guards (status today, run read-only).**

| guard | today | what the redesign must watch |
|---|---|---|
| `check_glyphs.mjs` | pass | no U+2192 in scope; 5 emoji are rendered and depend on a run-time font download (9.3) |
| `check_toolbars.mjs` | pass ("350 Rows across lib/features/admin") | 27 `Spacer(` remain; new toolbars should use `SectionToolbar` / `Wrap` |
| `check_contrast.mjs` | pass | it checks `AppColors` / `ConsoleDark`. The unused `AdminColors` values would not pass if adopted as they are: `textTertiary` `#98A2B6` on white is 2.57:1, `textSecondary` `#6B778C` on `background` `#F7F9FC` is 4.29:1, `warning` on `warningBg` 4.17:1, `border` `#DEE5EE` on white 1.27:1 (computed with the WCAG formula) |
| `check_motion.mjs` | pass | 16 literal `Duration(milliseconds: …)` in `lib/features/admin` and 0 `AppMotion.*` references there |
| bundle budget | not measured (no build was run) | deleting or adopting `design/admin_tokens.dart` changes nothing today because nothing imports it |

**Two definitions with the same name.** `AdminBreakpoints` exists in `widgets/admin_responsive.dart:24` (640 / 420) and in `design/admin_tokens.dart:189` (720 / 1100). Importing both files into one screen will not compile without a prefix. Decide which survives before any screen is touched.
