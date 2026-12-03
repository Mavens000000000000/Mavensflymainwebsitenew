# DS1 — Design system today: tokens and shared components

Phase 0 audit, read-only. Written 2026-12-03 from the working tree at commit bdcd975.
STATUS: complete (sections 0 to 10).

File legend (every file name below is unique in the repo):
`tokens.dart` = lib/core/design/tokens.dart · `typography.dart` = lib/core/design/typography.dart · `console_palette.dart` = lib/core/design/console_palette.dart · `app_theme.dart` = lib/core/theme/app_theme.dart (the only file in lib/core/theme/) · `admin_tokens.dart` = lib/features/admin/design/admin_tokens.dart · `admin_ui.dart`, `app_table.dart`, `admin_responsive.dart`, `admin_sidebar.dart`, `admin_topbar.dart` = lib/features/admin/widgets/… · `dashboard_*.dart` = lib/features/admin/dashboard/… · other `admin_*.dart`, `booking_*.dart` = lib/features/admin/… · guards = tool/build/check_*.mjs.

Counts are grep counts over lib/features/admin (84 Dart files, 60,700 lines), excluding the PDF code in quotation/document/ unless stated. Contrast ratios are WCAG 2.x relative-luminance ratios computed with the same formula as tool/build/check_contrast.mjs:25-32.

## Summary for synthesis

1. **There is one live token set, not two.** `admin_tokens.dart` (AdminColors, AdminSpacing, AdminRadius, AdminShadow, AdminType, AdminBreakpoints; "Mavens Live", commit 28954ce, 2026-10-30) is imported by no file in lib/ or test/. Sidebar, top bar, dashboard cards and every quotation screen import `tokens.dart` + `typography.dart` (+ `console_palette.dart`). Treat AdminColors as an unused proposal. Its text greys fail contrast (textTertiary #98A2B6 = 2.57:1 on white, textSecondary #6B778C = 4.29:1 on its own page ground).
2. **Live system = `cc` (ConsolePalette) over AppColors**, plus AppSpace / AppRadius / AppShadows / AppMotion / AppType and the `AppTheme.console` Material theme. About 1,120 `cc.*` colour reads and 822 `AppType.*` calls in the console.
3. **Ice blue #0E7BDA exists** as `AppColors.gold500` (tokens.dart:38) and is `ColorScheme.secondary` (app_theme.dart:25). It measures 4.32:1 on white and white on it is 4.32:1, so it cannot carry body-size text or small white labels. The console's working interactive blue is gold600 #0063BE (5.95:1), reached as `cc.accent`.
4. **No gold exists.** `gold100…gold700` are a blue ramp since the owner directive of 2026-07-07 (tokens.dart:31-42). The only conflict is the name: `cc.gold600` is read 73 times and means "accent blue".
5. **"Byte-locked" is a convention, not a checksum.** Nothing hashes tokens.dart or typography.dart. What breaks if they change: test/console_theme_test.dart (30+ exact values, lines 44-198), check_contrast.mjs (parses tokens.dart by regex and fails the build under 4.5:1 / 3:1), check_motion.mjs (needs the literal `AppMotion.reduced(`), golden PNGs, and the remaining public Flutter routes that paint from the same constants. New tokens can be added beside them; existing values and declaration syntax should not move.
6. **The type scale is the marketing site's.** The scale offers 12 styles; the console overrides the size 370 times with 28 distinct values (8 to 40). `AppType.bodySmall` (Nunito 14.5/1.65 w500) is 503 of 822 calls. Unstyled text and text typed into fields fall back to the site body style, Nunito 16.5px at 1.75 line height (typography.dart:119-122, app_theme.dart:42).
7. **Smallest type on screen:** 8px (role under the user name, admin_topbar.dart:363), 8.5px (every StatusPill, admin_ui.dart:174; the bell badge, admin_topbar.dart:187), 9px (AppTable column headers, row count and pager; top-bar breadcrumb and date). 61 literal sizes are below 11px.
8. **Faces:** Montserrat for headings, eyebrows, pills, button labels, column headers and money (`AppType.price`); Nunito for body. Bundled weights 400/500/600/700/800 of each (assets/google_fonts). The Material fallback family "Roboto" is aliased to Nunito-Regular (pubspec.yaml:101-104). No monospace face is bundled; one screen asks for one (admin_wa_vendor_templates.dart:209).
9. **Spacing** AppSpace 2/4/6/8/10/12/16/24/32/48 (tokens.dart:172-197); used mostly as md=16 (454) and sm=8 (357); 253 raw EdgeInsets numbers remain. **Radius** AppRadius 8/12/16/24/32/40/pill; in use sm 12 (44), md 16 (37), pill (25), xs 8 (19), plus 18 literal `circular(8)`. **Shadows** e1/e2/e3 tinted #004577; shared cards still use the heavier marketing `AppShadows.rest` (StatCard, AdminPanel).
10. **Borders are two strengths at once.** Theme-drawn controls (inputs, outlined buttons, dialogs, dividers, chips) use lineStrong #6991B8 = 3.31:1; hand-drawn containers (AdminPanel, StatCard, FilterDropdown, AppTable frame and rows) use `cc.line` #C9D7E9 = 1.46:1 (71 reads against 1 read of `cc.lineStrong`).
11. **Motion:** `AppMotion.uiFast` 110ms and `uiBase` 160ms exist (tokens.dart:473-474) and are used only by the theme's button styles. No console file reads AppMotion; they hard-code 160ms + Curves.easeOut (4 places), a 1100ms skeleton pulse and a 250ms search debounce. Section changes have no transition. check_motion.mjs skips lib/features/admin (line 27).
12. **Dark console is partial.** `cc` flips about 1,120 colour reads correctly, but `consoleTheme()` builds dark from `ThemeData.dark()` (console_palette.dart:257) and so loses every `AppTheme.console` override: compact buttons and fields, 8px radii, focus rings, tab, snackbar, list-tile and chip themes, and the Montserrat/Nunito text theme. Shared pieces that hard-code white or AppColors break: ConsoleSelectCard selected state = white on #E8EFF7, 1.16:1 (admin_ui.dart:859,878); the four dashboard widgets paint white cards under light text, 1.16:1; the dashboard greeting name drops to 1.66:1. Decide in the plan: finish dark or remove the toggle.
13. **Contrast guard coverage:** check_contrast.mjs reads tokens.dart only. It does not see admin_tokens.dart, alpha tints other than the three StatusPill pairs, literals, or any call site. It passes today. Unchecked failures found by hand: Dashboard KPI label ink300 at 90% on white = 2.77:1 at 10px (dashboard_kpi_card.dart:68-71); StatusPill "good" on a selected or page-ground row = 3.94 to 4.38:1; avatar initial on the light end of goldGradient = 3.01:1.
14. **Shared components that exist and are used:** dialogWidth (70 call sites / 23 files), DetailRow (59/5), StatusPill (45/17), runGuarded (40/17), AdminPanel (29/16), StatCard (25/6), AsyncSection (25/17), FilterDropdown (21/7), confirmDialog (20/16), SectionToolbar (17/17), EmptyState (14/12), InfoHint (12/9), AppTable (6/6), ToolbarSearch (5/5), ConsoleSelectCard (4/2), ConsoleTableSkeleton (2/2). **Unused:** AppMeter, MoneyText, ResponsivePage, AdminQuotationButton.
15. **There is no shared button, text field, select, dialog shell, tabs, toast, page header or form-validation component.** Screens call Material directly: 139 FilledButton, 99 OutlinedButton, 155 TextButton, 147 IconButton, 238 TextField, 299 InputDecoration, 56 DropdownButtonFormField, 112 showDialog, 89 AlertDialog, about 150 snackbars, 7 TabBar, 6 SegmentedButton. Styling comes from `AppTheme.console`, with 38 local `styleFrom` overrides.
16. **Three KPI cards, three panels, three empty states, four table styles** live side by side (StatCard / DashboardKpiCard / finance `_Kpi`; AdminPanel / DashboardPanel / finance `_PanelCard`; EmptyState / AppTable empty / `_DashboardEmpty`; AppTable / finance `_ReportTable` / DataTable ×2 / ListTile lists in 24 files).
17. **AppTable is the strongest asset:** search with 250ms debounce, sort, column chooser, bulk select with honest counts, CSV export of what is on screen, 50-row pages, quick-view panel (side panel at ≥1180px, bottom sheet below), per-session memory. Only 6 screens use it. On a phone it scrolls sideways; rows are 38px with 32px icon buttons.
18. **Feedback rules today:** `runGuarded` is silent on success unless the caller passes a message, and prints `Failed: $e` (the raw exception) on failure (admin_ui.dart:747-774). Of 150 snackbars, 116 are the default navy bar, 30 are red (`cc.error`), 1 is green; 43 print an exception's text to staff. Inline validation barely exists: 5 `errorText:` and 11 `validator:` against 253 text fields.
19. **Breakpoints are not a system:** 400, 420, 560, 640, 760, 900, 940, 980, 1080, 1180 all appear as literals; two different classes are both named `AdminBreakpoints` (admin_tokens.dart:189, unused; admin_responsive.dart:24). 19 different dialog widths are passed to `dialogWidth` (380 to 1100).
20. **Guards a v2 must keep green:** glyphs (passes), toolbars (passes, 350 Rows), dialog actions (passes, 109 lists), contrast (passes), motion (passes; console exempt), and density. **check_density.mjs fails in this working tree** on quotation/quotation_new_flow.dart:139 (`EdgeInsets.all(AppSpace.lg)` with no `// density: generous` marker).
21. **Cheapest migration:** keep `cc` and AppType as the engine and add a v2 semantic layer that aliases them; fix the theme once (text theme, snackbar variants, dark built from the console theme); build about 12 missing components; then migrate screen by screen. Do not adopt AdminSpacing/AdminRadius names: `md`, `lg`, `xl` mean different numbers there than in AppSpace/AppRadius.

---

## 0. Corrections to the brief, and how the console is wired

**0.1 The "newer Mavens Live tokens" are not in use.**
- `grep -rn "admin_tokens" lib test tool` returns one hit, a comment (test/flutter_test_config.dart:19). `grep -rn "AdminColors\|AdminType\|AdminSpacing\|AdminRadius\|AdminShadow" lib test` returns nothing outside admin_tokens.dart itself.
- The files the brief lists as using the newer tokens import the older ones: admin_sidebar.dart:26-27 (`tokens.dart`, `typography.dart`), admin_topbar.dart:25-27 (adds `console_palette.dart`), dashboard_kpi_card.dart:10-11, dashboard_panel.dart:9-10, dashboard_progress_bar.dart:9, dashboard_section_header.dart:8-9, and all of quotation/*.dart (for example admin_quotation_list.dart:13-15).
- So "two visual systems side by side" is true visually (the 2026-10-30 chrome looks different from older screens) but both are painted from the same constants. The differences are in how each file overrides sizes and which components it rolls for itself.

**0.2 Theme wiring (three layers).**
1. `MaterialApp.router(theme: AppTheme.light)` (lib/main.dart:109): the public site's theme.
2. The `/admin` route wraps `AdminScreen` in `Theme(data: AppTheme.console)` (lib/core/routing/app_router.dart:95-97). `AppTheme.console` is `light.copyWith(...)` (app_theme.dart:168-331).
3. `AdminDashboard.build` wraps the signed-in console in `Theme(data: consoleTheme(cc, Theme.of(context)))` inside a `ValueListenableBuilder` on `consoleBrightness` (admin_dashboard.dart:359-365). In light, `consoleTheme` returns the inherited theme untouched (console_palette.dart:256). In dark it returns a new theme built from `ThemeData.dark()` (console_palette.dart:257-313).

**0.3 `cc` is a global, not an inherited value.** `ConsolePalette get cc => consoleBrightness.value ? ConsolePalette.night : ConsolePalette.light` (console_palette.dart:316-317). Any widget can read it without a BuildContext; the console root rebuilds when it changes. `AppType` colour defaults also resolve through `cc` (typography.dart:61 and every style after it), so a style called with no colour follows the console brightness.

---

## 1. Palettes

Four sources of colour reach the screen: (a) AppColors, read through `cc` or directly; (b) ConsoleDark, read through `cc` in dark; (c) Material ColorScheme tones generated by the theme; (d) raw literals. A fifth, AdminColors, is defined and unused.

### 1.1 AppColors — the light palette (tokens.dart:17-169). `ConsolePalette.light` aliases it slot for slot (console_palette.dart:135-167).

| Token | Hex | Line | Role in the console | `cc.` reads |
|---|---|---|---|---|
| ink950 | #05101F | 19 | darkest stop of the rail gradient | 0 |
| ink900 | #0A1B33 | 20 | tooltip ground on the rail; bulk-bar text | 4 |
| ink800 | #102748 | 21 | brand navy; headings; primary button fill; snackbar ground | 52 |
| ink700 | #0C325B | 22 | secondary heading / icon | 20 |
| ink600 | #063C69 | 23 | primary button hover (app_theme.dart:55) | 2 |
| ink500 | #004577 | 24 | brand blue; links and figures; focus ring on ConsoleSelectCard | 57 |
| ink400 | #2E6B9C | 25 | icons | 1 |
| ink300 | #6D94BA | 26 | decorative only (guard exempts it, check_contrast.mjs:109) | 0 via cc; 2 via AppColors |
| ink200 | #A8BFD8 | 27 | site outlined-button border; `navGroup` | 2 |
| ink100 | #D6E1EE | 28 | progress-bar track (dashboard_progress_bar.dart:24) | 6 |
| ink50 | #E9F0F9 | 29 | tinted fill | 14 |
| gold700 | #0052A6 | 36 | "accentStrong"; `info`; count pill text; sort arrow | 56 |
| gold600 | #0063BE | 37 | "accent"; input focus; tab indicator; StatCard default; EmptyState icon | 73 |
| gold500 | #0E7BDA | 38 | **ice blue**; ColorScheme.secondary; route-loading spinner | 7 |
| gold400 | #3D99EC | 39 | light stop of goldGradient (avatar) | 1 |
| gold300 | #7FBFF6 | 40 | snackbar action text; hero eyebrow | 7 |
| gold200 | #BFDFFA | 41 | hero greeting name | 1 |
| gold100 | #E8F2FC | 42 | count pill, bulk bar, peeked row, EmptyState circle | 17 |
| paper | #F2F6FC | 47 | page ground (Scaffold, admin_dashboard.dart:527) | 10 |
| surface | #FFFFFF | 48 | cards, tables, top bar, dialogs | 33 |
| mist | #E2EAF6 | 49 | table header band, chips, skeleton bars, selected row | 19 |
| line | #C9D7E9 | 50 | hairline; hand-drawn card and table borders | 71 |
| lineOnDark | white 18% | 51 | not used in console | 0 |
| lineStrong | #6991B8 | 69 | "frame you can see": theme borders, AppTable header rule | 1 (plus 8 in app_theme.dart) |
| textPrimary | #102748 | 74 | = ink800 | 71 |
| textSecondary | #2E425C | 75 | default body colour of AppType.body/bodySmall/bodyDense | 70 |
| textTertiary | #3F5875 | 83 | muted labels, captions, InfoHint icon, labelSmall default | 169 |
| textOnDark / Muted / Faint | white / 91% / 75% | 84-86 | sign-in panel only (admin_screen.dart) | 0 |
| whatsapp | #1FAD53 | 89 | not reachable through `cc`; not used in console | 0 |
| success | #1A7A4C | 98 | paid / won / confirmed | 118 |
| error | #B3442E | 99 | failed / lost / destructive; the most-read colour in the console | 203 |
| warning | #8A5A00 | 105 | "awaiting a person" | 22 |
| info | = gold700 | 106 | defined, almost unused | 1 |
| navGroup | = ink200 #A8BFD8 | 122 | rail group headers | AppColors only |
| navItem | #DCE8F5 | 125 | rail labels | AppColors only |
| navIcon | #B9CFE6 | 128 | rail icons | AppColors only |
| navSelected | = gold600 | 138 | named for the guard; the rail paints the gradient | — |

Gradients (all `const LinearGradient`, top-left to bottom-right): `navSelectedGradient` gold600 → gold700 → ink500 (139-143); `inkGradient` ink950 → ink800 → ink500 (147-152), the rail and the sign-in panel; `goldGradient` gold400 → gold500 → ink500 (155-159), the top-bar avatar (admin_topbar.dart:343) ; `bandGradient` #E6EFFA → #D7E5F5 (164-168), site only. The dashboard hero uses its own inline gradient ink950 → ink800 → gold500 (admin_dashboard_home.dart:154-163).

`BrandColors` (app_theme.dart:10-18) is a seven-name facade over AppColors (`gold = gold500`). No console file uses it (27 uses, all in three public screens).

### 1.2 ConsoleDark — the dark palette (tokens.dart:274-349). `ConsolePalette.night` aliases it (console_palette.dart:169-201).

| Slot | Hex | Line | | Slot | Hex | Line |
|---|---|---|---|---|---|---|
| paper | #0A1420 | 276 | | ink950 | #F2F7FC | 330 |
| surface | #121F30 | 279 | | ink900 | #EDF3FA | 331 |
| mist | #1A2A3D | 282 | | ink800 | = textPrimary #E8EFF7 | 332 |
| line | #24374D | 285 | | ink700 | #CBDEF3 | 333 |
| lineStrong | #6D8FBB | 290 | | ink600 | #B1D0EE | 334 |
| textPrimary | #E8EFF7 | 292 | | ink500 | = accentStrong #93CBF8 | 335 |
| textSecondary | #B4C6DA | 293 | | ink400 | = accent #6FB4F2 | 336 |
| textTertiary | #8FA6BF | 294 | | ink300 | #4E8FC9 | 337 |
| accent | #6FB4F2 | 297 | | ink200 | #3A5F85 | 338 |
| accentStrong | #93CBF8 | 298 | | ink100 | #1E3550 | 339 |
| success | #5FD39B | 302 | | ink50 | #17293E | 340 |
| error | #FF9483 | 303 | | gold700 | #93CBF8 | 342 |
| warning | #E9B44C | 304 | | gold600 | #6FB4F2 | 343 |
| info | #93CBF8 | 305 | | gold500 | #5FA6E8 | 344 |
| | | | | gold400 | #4A90D6 | 345 |
| | | | | gold300 | #2E67A2 | 346 |
| | | | | gold200 | #204B78 | 347 |
| | | | | gold100 | #16314D | 348 |

The ramps are inverted on purpose: a high ink number is still "the heading colour", a low one is still "a faint fill" (tokens.dart:307-328). `cc.onAccent` is white in light and `ConsoleDark.paper` in dark (console_palette.dart:206).

Consequence that matters for components: in dark, `cc.ink800` used as a **fill** becomes near-white (#E8EFF7). Any widget that paints "navy fill + `Colors.white` content" inverts into white on near-white. See §6.

### 1.3 Material ColorScheme tones (not in any token file)

- Light console: `ColorScheme.fromSeed(seedColor: ink800, primary: ink800, secondary: gold500, surface: surface, error: error)` (app_theme.dart:22-28). Only those five roles are pinned. `primaryContainer`, `secondaryContainer`, `tertiary`, `outline`, `outlineVariant`, `surfaceContainer*`, `onSurfaceVariant` are generated by Material 3 from the navy seed. They paint whatever the theme does not override: `FilledButton.tonal` (3 uses), SegmentedButton selected fill (6 uses), FilterChip/ChoiceChip selected fill (15 uses), Switch (37) and Checkbox (11) tracks, date pickers (15), popup-menu surfaces (9), `LinearProgressIndicator` tracks (8), disabled states.
- Dark console: `ThemeData.dark().colorScheme.copyWith(primary: accent, onPrimary: onAccent, surface, onSurface, secondaryContainer: gold200, onSecondaryContainer: accentStrong, error, onError, outline: lineStrong)` (console_palette.dart:258-277). Every other role is Material's default dark baseline (purple-grey family), with no navy tint.
- A v2 should pin the full ColorScheme in both brightnesses so no Material widget shows a colour that is not a token.

### 1.4 Raw literals in console screens (light-only, invisible to `cc` and to the contrast guard)

| Where | Literal | What it paints |
|---|---|---|
| admin_hotel_desk.dart:3827, 3829, 4679 | 0x22B3442E, 0x221E8E5A, 0x111E8E5A | private status pill and row tints; #1E8E5A is the pre-fix success green that tokens.dart:90-98 retired |
| admin_journal.dart:329-330; admin_reconcile.dart:143 | 0x221E8E5A, 0x22B3442E | balanced / unbalanced strip |
| admin_logs.dart:155; admin_delivery.dart:334, 377 | 0x0BB3442E | failed-row tint |
| admin_whatsapp_templates.dart:207, 218, 223 | #E7FFDB, #B8E6A6, #1F2C34 | WhatsApp bubble mock-up (intentional imitation) |
| admin_wa_vendor_templates.dart:200 | #F2F6FA | preview box; text inside follows `cc` and is unreadable in dark |
| admin_dashboard_home.dart:238, 247, 254 | #C9D9EC, #9DB6D4 | hero body text and date; these are the old rail colours that tokens.dart:124-127 replaced with navItem / navIcon |
| admin_marketing.dart:1370 | #B26A00 | a warning text; 4.24:1 on white; `cc.warning` exists for this |
| admin_quotation_builder.dart:3664; admin_topbar.dart:95 | 0x14004577, 0x0F004577 | inline copies of AppShadows.e2 / e1 |
| admin_sidebar.dart:67, 115, 237 | white 12%, white 8%, black 25% | rail dividers and active-row shadow |
| admin_tokens.dart | 24 literals | unused file |

`Colors.white` appears 43 times in console screens, mostly as text or icons on a navy fill (see §6 for which invert in dark).

### 1.5 AdminColors — defined, unused (admin_tokens.dart:20-82)

| Token | Hex | Line | Closest live token | Same? |
|---|---|---|---|---|
| navy | #102748 | 22 | ink800 | identical |
| navyDeep | #0B1D36 | 23 | ink900 #0A1B33 | no |
| blue | #004577 | 24 | ink500 | identical |
| blueStrong | #00365E | 25 | ink600 #063C69 | no |
| blueSoft | #E3EEF7 | 26 | mist #E2EAF6 / gold100 #E8F2FC | no |
| background | #F7F9FC | 37 | paper #F2F6FC | no (lighter, greyer) |
| backgroundSecondary | #E9EEF5 | 38 | mist #E2EAF6 | no |
| surface | #FFFFFF | 39 | surface | identical |
| border | #DEE5EE | 40 | line #C9D7E9 | no (fainter: 1.27:1 vs 1.46:1 on white) |
| borderStrong | #B7C2D4 | 41 | lineStrong #6991B8 | no (1.80:1 vs 3.31:1) |
| textPrimary | #102748 | 44 | textPrimary | identical |
| textSecondary | #6B778C | 45 | textSecondary #2E425C | no (4.52:1 vs 10.24:1 on white) |
| textTertiary | #98A2B6 | 46 | textTertiary #3F5875 | no (2.57:1 vs 7.33:1) |
| textOnNavy / Muted | #FFFFFF / #B9C8DE | 47-48 | white / navIcon #B9CFE6 | near |
| success / successBg | #157A46 / #E3F3E9 | 51-52 | success #1A7A4C / 9% tint #EAF3EF | no |
| warning / warningBg | #9A6B12 / #FBF1DC | 53-54 | warning #8A5A00 / 10% tint #F3EFE6 | no |
| error / errorBg | #B3261E / #F9E4E2 | 55-56 | error #B3442E / 9% tint #F8EEEC | no |
| info / infoBg | = blue / = blueSoft | 57-58 | info = gold700 #0052A6 | no |
| brandGradient | navy → blue | 30-34 | inkGradient (three stops from ink950) | no |

`AdminColors.statusColors(String)` (61-81) maps status words to a foreground/background pair: confirmed, fully paid, paid closed, approved, active → success; sent, follow-up, partially paid, pending → warning; cancelled, expired, rejected → error; anything else → info. The live system does the same job with `StatusTone` (admin_ui.dart:108-135), which has six tones and no background tokens (the pill computes a 9% tint). The two disagree on what "sent" and "pending" look like (AdminColors: amber; StatusTone: caller's choice, usually `waiting` = accent blue).

No ice blue, no dark column, no accent ramp in AdminColors.

### 1.6 Overlaps and conflicts between palettes

1. Navy #102748 and blue #004577 agree everywhere (ink800/ink500, AdminColors.navy/blue, textPrimary). Brand colours are safe.
2. Ice blue #0E7BDA exists only as `gold500`. AdminColors does not have it. In the console it is read 7 times through `cc` and paints the right-hand end of the dashboard hero.
3. Accent blue is `gold600` #0063BE in the live system and `blue` #004577 in AdminColors. A v2 must pick one interactive blue; #0063BE is the only one of the three (0063BE, 0E7BDA, 004577) that both passes 4.5:1 on white and is visibly different from heading navy.
4. `info` means #0052A6 (live) or #004577 (AdminColors). `StatusTone.working` uses ink500 #004577 and `StatusTone.waiting` uses gold600 #0063BE (admin_ui.dart:128-129): two blues one step apart carry two different meanings in the same table.
5. Status greens, ambers and reds differ by a few points in every palette (live, AdminColors, the retired #1E8E5A still in five literals).
6. Page ground: #F2F6FC (live) vs #F7F9FC (AdminColors). Borders: the live `line` is already too faint for structure (1.46:1) and AdminColors.border is fainter (1.27:1).
7. Dark: only the live system has it.

---

## 2. Contrast

### 2.1 What tool/build/check_contrast.mjs checks, exactly

- Input: tokens.dart only (line 23). It finds `static const <name> = Color(0x(FF)?RRGGBB)` by regex and follows `static const a = b;` aliases up to four deep (lines 49-63). A class-scoped lookup is used for ConsoleDark (lines 37-42, 49).
- Thresholds: 4.5:1 for anything tagged `text`, 3.0:1 for `icon` (lines 160, 184, 196, 259).
- Block 1, site foregrounds against seven light grounds (lines 67-71, 96-104): textPrimary, textSecondary, textTertiary, gold700, ink500 as text; gold600, ink400, ink300 as icon; against #FFFFFF, the four paper-grade samples #F4F3EF / #E5EBF1 / #C8D7EB / #BACDE6, and the band #E6EFFA / #D7E5F5. ink300 is exempt as decorative (line 109).
- Block 2, fixed pairs (lines 123-137): navGroup, navItem (text) and navIcon (icon) on ink500; white on navSelected; white on ink800; success, error on their own 9% tint over white; warning on its own 10% tint over white.
- Block 3, console foregrounds (lines 80-92): success, error, warning as text and lineStrong as icon, against #FFFFFF and #F2F6FC.
- Block 4, dark console (lines 221-271): 22 ConsoleDark foregrounds (textPrimary, textSecondary, textTertiary, accent, accentStrong, success, error, warning, info, ink950…ink400, gold700…gold500 as text; ink300, gold400, lineStrong as icon) against six dark grounds (paper, surface, mist, ink50, ink100, gold100).
- It exits 1 with a list of failures, 0 with "all pass". CI runs it (.github/workflows/deploy.yml:114).

What it does not check: admin_tokens.dart; `cc.mist`, `gold100` or `ink50` as light grounds; any `withValues(alpha:)` tint other than the three pill pairs; white or `onAccent` on any fill except navSelected and ink800; gold500; literals; the dashboard hero; the avatar gradient; any dark pair involving a light-locked surface.

Its output today (run read-only on this tree): all pass. Worst light figures: textTertiary 4.53:1 on the paper-grade corner, gold700 4.70:1, lineStrong 3.05:1 on #F2F6FC, success on its tint 4.72:1. Worst dark figures: dark.ink300 3.63:1, dark.gold400 3.72:1, dark.lineStrong 3.75:1, dark.gold500 4.82:1, dark.textTertiary 4.98:1 (all on `ink100`).

### 2.2 Live palette, light — computed

Text and icon colours on the five grounds the console actually paints:

| Foreground | on surface #FFFFFF | on paper #F2F6FC | on mist #E2EAF6 | on gold100 #E8F2FC | on ink50 #E9F0F9 |
|---|---|---|---|---|---|
| textPrimary / ink800 #102748 | 14.94 | 13.77 | 12.33 | 13.19 | 13.01 |
| textSecondary #2E425C | 10.24 | 9.45 | 8.46 | 9.04 | 8.93 |
| textTertiary #3F5875 | 7.33 | 6.76 | 6.05 | 6.47 | 6.39 |
| ink500 #004577 | 9.92 | 9.14 | 8.19 | 8.75 | 8.64 |
| ink400 #2E6B9C | 5.68 | 5.23 | 4.69 | 5.01 | 4.95 |
| ink300 #6D94BA | 3.18 | **2.94** | **2.63** | **2.81** | **2.77** |
| gold700 #0052A6 | 7.62 | 7.02 | 6.29 | 6.72 | 6.64 |
| gold600 #0063BE (accent) | 5.95 | 5.49 | 4.91 | 5.25 | 5.19 |
| gold500 #0E7BDA (ice blue) | **4.32** | **3.98** | **3.56** | **3.81** | **3.76** |
| gold400 #3D99EC | 3.01 | **2.78** | **2.49** | **2.66** | **2.63** |
| success #1A7A4C | 5.34 | 4.92 | **4.41** | 4.71 | 4.65 |
| error #B3442E | 5.55 | 5.12 | 4.58 | 4.90 | 4.84 |
| warning #8A5A00 | 5.93 | 5.47 | 4.89 | 5.23 | 5.16 |
| line #C9D7E9 (border) | 1.46 | 1.35 | 1.21 | 1.29 | 1.27 |
| lineStrong #6991B8 (border) | 3.31 | 3.05 | **2.73** | **2.92** | **2.88** |

Bold = below 4.5:1 for text or below 3:1 for a boundary.

White (or `cc.onAccent`) on fills: ink800 14.94 · ink600 11.30 · ink500 9.92 · gold700 7.62 · gold600 5.95 · error 5.55 · warning 5.93 · success 5.34 · **gold500 4.32** · **gold400 3.01** · **whatsapp 2.93**.

StatusPill (text at 8.5px bold on a 9% tint of itself, admin_ui.dart:154, 173-174), by what the pill sits on:

| Tone → token | pill on white card | pill on paper | pill on mist (selected row) |
|---|---|---|---|
| waiting → gold600 | 5.21 | 4.83 | **4.35** |
| working → ink500 | 8.48 | 7.85 | 7.06 |
| needsReview → warning | 5.21 | 4.84 | **4.35** |
| good → success | 4.72 | **4.38** | **3.94** |
| bad → error | 4.87 | 4.51 | **4.06** |
| idle → textTertiary | 6.42 | 5.95 | 5.34 |

On a peeked AppTable row (ground gold100, app_table.dart:833-834) the "good" pill is 4.19:1. The guard only measures the white-card column.

Rail (always navy): navGroup on ink500 5.25 (on ink800 7.90, on ink950 10.10) · navItem on ink500 7.98 · navIcon on ink500 6.20 · white on gold600 5.95. The comments in tokens.dart:125 and 128 say 7.85 and 6.14; the guard prints 7.98 and 6.20.

Snackbar (app_theme.dart:302-311): white on ink800 14.94; action text gold300 on ink800 7.60; `runGuarded` error variant white on #B3442E 5.55.

Other pairs found in shared components:
- Dashboard KPI label: ink300 at 90% alpha on white = **2.77:1**, 10px bold caps (dashboard_kpi_card.dart:68-71).
- Top-bar avatar initial: white on goldGradient = **3.01:1** at the gold400 corner, 4.32 mid, 9.92 at the ink500 corner; 14px bold (admin_topbar.dart:342-348).
- Dashboard hero: body literal #C9D9EC on ink500 6.90; date literal #9DB6D4 on ink500 4.76; white on the gold500 end of the gradient 4.32 (admin_dashboard_home.dart:154-163, 238, 247).
- Count pill: gold700 on gold100 6.72 (admin_ui.dart:285-290). Bulk bar: ink900 on gold100 15.23 (app_table.dart:644, 659).
- Primary button keyboard focus: a 2px ink800 border on an ink800 fill = **1.00:1** (app_theme.dart:194-197). The comment says the ring is drawn outside the button; a `side` is drawn on the button's own edge, so on a navy button it cannot be seen. Needs a browser check, but by the numbers the primary button has no visible focus ring.
- Input focus border gold600 on white 5.95, 1.5px (app_theme.dart:251). Outlined-button focus ink800 2px against lineStrong 1.2px rest (app_theme.dart:209-221).

### 2.3 Live palette, dark — computed

| Foreground | paper #0A1420 | surface #121F30 | mist #1A2A3D | ink50 #17293E | ink100 #1E3550 | gold100 #16314D | gold200 #204B78 |
|---|---|---|---|---|---|---|---|
| textPrimary #E8EFF7 | 15.98 | 14.33 | 12.56 | 12.73 | 10.78 | 11.46 | 7.75 |
| textSecondary #B4C6DA | 10.61 | 9.51 | 8.34 | 8.45 | 7.16 | 7.61 | 5.14 |
| textTertiary #8FA6BF | 7.39 | 6.62 | 5.81 | 5.88 | 4.98 | 5.30 | **3.58** |
| accent #6FB4F2 | 8.37 | 7.50 | 6.58 | 6.67 | 5.65 | 6.00 | **4.06** |
| accentStrong #93CBF8 | 10.71 | 9.60 | 8.41 | 8.53 | 7.22 | 7.68 | 5.19 |
| success #5FD39B | 9.95 | 8.92 | 7.82 | 7.92 | 6.71 | 7.13 | 4.82 |
| error #FF9483 | 8.66 | 7.76 | 6.80 | 6.90 | 5.84 | 6.21 | **4.20** |
| warning #E9B44C | 9.79 | 8.78 | 7.69 | 7.80 | 6.60 | 7.02 | 4.74 |
| ink300 #4E8FC9 | 5.38 | 4.82 | 4.23 | 4.28 | 3.63 | 3.86 | 2.61 |
| ink200 #3A5F85 | 2.78 | 2.50 | 2.19 | 2.22 | 1.88 | 2.00 | 1.35 |
| gold500 #5FA6E8 | 7.15 | 6.41 | 5.62 | 5.70 | 4.82 | 5.13 | 3.47 |
| gold400 #4A90D6 | 5.51 | 4.94 | 4.33 | 4.39 | 3.72 | 3.96 | 2.67 |
| gold300 #2E67A2 | 3.16 | 2.83 | 2.48 | 2.51 | 2.13 | 2.26 | 1.53 |
| line #24374D (border) | 1.52 | 1.37 | 1.20 | 1.21 | 1.03 | 1.09 | 1.35 |
| lineStrong #6D8FBB (border) | 5.55 | 4.98 | 4.37 | 4.42 | 3.75 | 3.98 | 2.69 |

The gold200 column is not in the guard; it is the fill of a tonal button in dark (console_palette.dart:272) and holds accentStrong text at 5.19. StatusPill in dark, on a 9% tint over dark surface: waiting 6.41 · working 7.96 · needsReview 7.46 · good 7.47 · bad 6.67 · idle 5.72. `onAccent` (dark paper) on accent 8.37, on error 8.66.

Dark-mode pairs that fail because a component is not palette-aware (see §6): white on `cc.ink800` fill **1.16** · light text on a hard-coded white card **1.16** · `cc.gold200` text on the navy hero **1.66** · `cc.gold300` on the navy hero **2.55** · light text on the #F2F6FA literal box **1.07 to ~1.6**.

### 2.4 AdminColors — computed (unused, recorded so nobody adopts it as is)

| Foreground | surface #FFFFFF | background #F7F9FC | backgroundSecondary #E9EEF5 | blueSoft #E3EEF7 |
|---|---|---|---|---|
| textPrimary #102748 | 14.94 | 14.16 | 12.81 | 12.69 |
| textSecondary #6B778C | 4.52 | **4.29** | **3.88** | **3.84** |
| textTertiary #98A2B6 | **2.57** | **2.43** | **2.20** | **2.18** |
| blue #004577 | 9.92 | 9.40 | 8.51 | 8.42 |
| blueStrong #00365E | 12.43 | 11.79 | 10.66 | 10.56 |
| success #157A46 | 5.38 | 5.10 | 4.61 | 4.57 |
| warning #9A6B12 | 4.68 | **4.44** | **4.02** | **3.98** |
| error #B3261E | 6.54 | 6.20 | 5.61 | 5.55 |
| border #DEE5EE | 1.27 | 1.20 | 1.09 | 1.08 |
| borderStrong #B7C2D4 | 1.80 | 1.70 | 1.54 | 1.53 |

Status pairs: success on successBg 4.68 · warning on warningBg **4.17** · error on errorBg 5.36 · info on infoBg 8.42. On navy: white 14.94, textOnNavyMuted 8.81; on blue: white 9.92, muted 5.85.

The file's header calls the status colours "accessible on white" (admin_tokens.dart:50). That holds on white only; `AdminType.caption` uses textTertiary at 11px (admin_tokens.dart:157-160), which is 2.57:1.

---

## 3. Typography

### 3.1 AppType — the live scale (typography.dart:49-199). All styles are functions `({Color? color})` returning a `GoogleFonts` style; the colour default resolves through `cc`.

| Style | Family | Size | Weight | Line height | Tracking | Default colour | Line | Console calls |
|---|---|---|---|---|---|---|---|---|
| display | Montserrat | 60 | 800 | 1.04 | −1.4 | textPrimary | 50-62 | 2 (sign-in) |
| displayMobile | Montserrat | 34 | 800 | 1.14 | −0.7 | textPrimary | 64-66 | 0 |
| h1 | Montserrat | 42 | 800 | 1.1 | −1.0 | textPrimary | 68-75 | 2 |
| h2 | Montserrat | 32 | 700 | 1.15 | −0.6 | textPrimary | 77-84 | 10 |
| h2Page | Montserrat | 24 | 700 | 1.25 | −0.3 | textPrimary | 105-112 | 7 |
| h3 | Montserrat | 18 | 700 | 1.3 | −0.1 | textPrimary | 86-93 | 122 |
| body | Nunito | 16.5 | 500 | 1.75 | — | textSecondary | 119-122 | 39 |
| bodySmall | Nunito | 14.5 | 500 | 1.65 | — | textSecondary | 124-127 | 503 |
| bodyDense | Nunito | 11.5 | 500 | 1.4 | — | textSecondary | 135-138 | 14 |
| labelSmall | Montserrat | 9 | 700 | 1.3 | 0.8 | textTertiary | 146-153 | 21 |
| eyebrow | Montserrat | 12 | 700 | (none) | 3.0 | gold600 | 156-162 | 91 |
| button | Montserrat | 14.5 | 700 | (none) | 0.3 | (none) | 164-168 | 3 (plus every themed button) |
| price | Montserrat | 26 | 800 | (none) | −0.5 | textPrimary, tabular figures | 177-184 | 8 |

`AppType.textTheme()` (186-198) starts from `GoogleFonts.nunitoTextTheme()` and sets displayLarge = display, displayMedium = h1, headlineMedium = h2, titleLarge = h3, bodyLarge = bodyMedium = body, bodySmall = bodySmall, labelLarge = button. All other Material slots (titleMedium, titleSmall, labelMedium, labelSmall, headlineSmall…) are Nunito at Material's default sizes.

### 3.2 What the console theme does with it (app_theme.dart:168-331)

- headlineMedium → h2Page 24 (line 329). Everything else in the text theme is inherited from the site.
- Buttons: label = AppType.button (Montserrat 14.5 bold), padding 16 × 10 (lines 178-180, 203-205).
- Fields: label and hint = bodySmall 14.5 (246-247), content padding 12 × 10, `isDense` (244-248). The typed text takes Material's default for a field, `bodyLarge`, which is AppType.body: **Nunito 16.5px with 1.75 line height**. Nothing in the console theme sets it. AppTable's search overrides it to bodyDense 11.5 (app_table.dart:513).
- Dialog title = h3 18; dialog body = bodySmall 14.5 (282-283). `confirmDialog` overrides the body to `AppType.body()` 16.5 (admin_ui.dart:724), so a confirmation reads larger than any other dialog.
- Tabs: selected bodySmall bold in ink800, unselected bodySmall in textTertiary, indicator gold600 sized to the label (285-296).
- Snackbar text: bodySmall white (304). List tile: title bodySmall textPrimary, subtitle bodyDense (316-317). Chip label: bodyDense textPrimary (323).
- A bare `Text('…')` with no style inherits `bodyMedium` = 16.5/1.75 Nunito 500 in textSecondary. 60 raw `TextStyle(...)` in console files set only size or colour and inherit the rest the same way.

### 3.3 How the scale is really used

- 370 literal `fontSize:` values in console files; 261 of them are `.copyWith(fontSize: …)` on an AppType style. Distribution (size × count): 8×1 · 8.5×11 · 9×14 · 9.5×4 · 10×14 · 10.5×17 · 11×50 · 11.5×63 · 12×44 · 12.5×22 · 13×23 · 13.5×12 · 14×24 · 14.5×4 · 15×36 · 16×4 · 17×4 · 18×6 · 19×1 · 20×1 · 21×1 · 22×3 · 24×4 · 28×1 · 30×1 · 32×1 · 34×3 · 40×1.
- So the real working sizes are 11, 11.5, 12, 12.5, 13 and 15, none of which is the token most called (bodySmall 14.5). `bodyDense` 11.5 was added for this and is called 14 times while 11.5 is hand-written 63 times.
- `eyebrow` (12px, tracking 3.0, accent blue) is called 91 times and almost always re-sized: 8.5 for pills, 9 for StatCard labels, 10 for the KPI card and report-table headers, 11 for rail group headers and panel titles. It is the de facto "small caps label" with five sizes.
- Weights set by hand: w700 ×72, w600 ×37, w500 ×10, w800 ×6, w400 ×4. Tracking set by hand: 12 different values from −0.5 to 2.8.
- Tabular figures: 8 places in 7 files, plus `AppType.price` and AppTable numeric cells (app_table.dart:873-877). Most money in lists is not tabular unless it goes through AppTable with `numeric: true`.

### 3.4 Smallest sizes and where staff meet them

| Size | Where | Cite |
|---|---|---|
| 8 | role under the name in the top bar, e.g. "CEO / SUPER ADMIN" | admin_topbar.dart:362-363 |
| 8.5 | every StatusPill; bell unread count; finance KPI labels; procurement status pills | admin_ui.dart:174 · admin_topbar.dart:187 · admin_finance.dart:362 · admin_hotel_desk.dart:3838 |
| 9 | AppTable column headers, "N rows", "1–50 of N", "1 / 3", "Quick view"; top-bar group crumb and date; StatCard label; rail "Collapse"; user-card role | app_table.dart:550, 788, 917, 924, 1015 · admin_topbar.dart:128, 156 · admin_ui.dart:73 · admin_sidebar.dart:424, 374 |
| 10 to 10.5 | KPI card label; StatCard caption; report-table headers | dashboard_kpi_card.dart:71 · admin_ui.dart:85 · admin_finance.dart:3629 |
| 11.5 | AppTable cell text; DetailRow label | app_table.dart:873-879 · admin_ui.dart:818 |

12 of the 8/8.5 sites: admin_hotel_desk.dart:3838, 4716, 4738, 5358 · admin_finance.dart:362, 766 · admin_visas.dart:96 · admin_reconcile.dart:222 · finance_statement.dart:693 · admin_ui.dart:174 · admin_topbar.dart:187, 363.

### 3.5 AdminType — defined, unused (admin_tokens.dart:128-186). Getters, colours hard-coded to AdminColors (so not dark-aware).

| Style | Family | Size | Weight | Line height | Tracking | Colour | Nearest live style |
|---|---|---|---|---|---|---|---|
| h1 | Montserrat | 28 | 700 | 1.2 | −0.5 | textPrimary | none (h2Page 24, h2 32) |
| h2 | Montserrat | 20 | 700 | 1.25 | −0.25 | textPrimary | none (h3 18, h2Page 24) |
| h3 | Montserrat | 16 | 600 | 1.3 | — | textPrimary | h3 is 18/700 |
| title | Montserrat | 14 | 600 | 1.35 | — | textPrimary | none |
| body | Nunito | 14 | 400 | 1.5 | — | textPrimary | bodySmall is 14.5/500/1.65 |
| bodySecondary | Nunito | 14 | 400 | 1.5 | — | textSecondary | — |
| small | Nunito | 12 | 400 | 1.45 | — | textSecondary | bodyDense is 11.5/500 |
| caption | Nunito | 11 | 500 | 1.4 | 0.4 | textTertiary | labelSmall is Montserrat 9/700 |
| label | Nunito | 13 | 600 | 1.4 | — | textPrimary | none |
| money | Nunito | 22 | 700 | 1.2 | — | navy, tabular | price is Montserrat 26/800 |
| moneySmall | Nunito | 14 | 700 | 1.3 | — | textPrimary, tabular | none |
| navItem | Nunito | 13.5 | 600 | 1.3 | — | (none) | rail uses bodySmall at 13.5, w500 / w700 (admin_sidebar.dart:260-269) |
| navSection | Montserrat | 11 | 700 | 1.4 | 1.0 | (none) | rail uses eyebrow at 11, tracking 1.4 (admin_sidebar.dart:126-129) |

AdminType is the closer fit for a dense console (14/13/12/11 steps with sensible line heights) and lines up with what the code hand-writes. Its money styles are Nunito where the live `price` is Montserrat: a decision the plan must make once.

### 3.6 Duplicates and gaps

- Two definitions of every role (page title 24 vs 28, section title 18 vs 20/16, body 14.5 vs 14, caption 9/11.5 vs 11/12).
- Missing in the live scale and hand-written instead: a 12 to 13px body (hand-written 89 times at 12/12.5/13), a 15px sub-heading (36 times, all `h3().copyWith(fontSize: 15)` style), an 11px label (50 times), a tabular money style below 26px, a field-input style, a table-header style, a badge style.
- Line height is undefined on eyebrow, button and price, so every pill and button takes the font's natural leading.
- No style is defined for links, code/monospace, or helper/error text under a field.

### 3.7 Font bundle constraints

- Bundled: Montserrat Regular/Medium/SemiBold/Bold/ExtraBold and Nunito Regular/Medium/SemiBold/Bold/ExtraBold, subset to Latin + punctuation + arrows + maths ranges (assets/google_fonts/README.md). No italics. The dashboard hero asks for `FontStyle.italic` on the user's first name (admin_dashboard_home.dart:219-221); with no italic face bundled this is a synthesized slant.
- tool/build/check_glyphs.mjs fails the build if any character in a Dart string is missing from every bundled font; it passes today ("every rendered character is covered by the 10 bundled fonts"). U+2192 is not in Nunito; use U+203A.
- test/flutter_test_config.dart:90-101 pre-loads exactly these ten faces and turns runtime fetching off; a v2 that adds a weight (for example 300 or 900) must bundle the TTF and add it there.

---

## 4. Spacing, radius, elevation, borders, motion, density

### 4.1 Spacing

| AppSpace (tokens.dart:172-197) | px | Console uses | | AdminSpacing (admin_tokens.dart:85-100, unused) | px |
|---|---|---|---|---|---|
| xxs | 2 | 0 | | — | |
| xs | 4 | 13 | | xs | 4 |
| xs2 | 6 | 2 | | — | |
| sm | 8 | 357 | | sm | 8 |
| sm2 | 10 | 9 | | — | |
| smd | 12 | 19 | | **md** | 12 |
| md | 16 | 454 | | **lg** | 16 |
| lg | 24 | 88 | | **xl** | 24 |
| xl | 32 | 25 | | **xxl** | 32 |
| xxl | 48 | 1 | | xxxl | 48 |
| section / sectionMobile | 64 / 44 | 0 | | cardGap 16; `page(compact)` = 16 or 24 all round | |

The two scales use the same names for different numbers from `md` upward. Anyone moving code between them by name changes every gap.

Raw numbers still carry much of the layout: 253 `EdgeInsets` with literal numbers in 40 files; `EdgeInsets.all(16)` ×10, `all(12)` ×5, `all(10)` ×4; SizedBox gaps of 2, 3, 5, 6, 7, 10 are common in the shared kit itself (admin_ui.dart:60, 80, 239, 296, 676).

Page padding is each screen's own job: the shell gives the section the whole area under the top bar with no padding (admin_dashboard.dart:567). `EdgeInsets.all(AppSpace.md)` appears 104 times and is the de facto page and card padding. `ResponsivePage` (16/24/32 by width, max 1440) exists for this and has no callers (admin_responsive.dart:154-182).

### 4.2 Radius

| AppRadius (tokens.dart:209-220) | px | Console uses | | AdminRadius (admin_tokens.dart:103-110, unused) | px |
|---|---|---|---|---|---|
| xs | 8 | 19 | | sm | 8 |
| sm | 12 | 44 | | md (`card`) | 12 |
| md | 16 | 37 | | lg | 16 |
| lg | 24 | 2 | | — | |
| xl / xxl | 32 / 40 | 0 | | — | |
| pill | 999 | 25 | | pill | 999 |

Same naming trap (AppRadius.md = 16, AdminRadius.md = 12). Literals: `circular(8)` ×18, `circular(3)` ×4, `circular(999)` ×3, `circular(6)` ×2, `circular(20)` ×2.

What gets which radius today: buttons, fields, snackbars, list tiles 8 (app_theme.dart:182, 206, 309, 319, 335) · AppTable toolbar controls, FilterDropdown, rail rows, quick-view panel 12 (app_table.dart:539, 569, 605; admin_ui.dart:594; admin_sidebar.dart:233) · cards, panels, dialogs, AppTable frame 16 (app_theme.dart:232, 279; admin_ui.dart:51, 705; app_table.dart:429) · dashboard hero 24 · pills and ConsoleSelectCard 999. A 38px search field with a 12px radius sits next to themed fields with 8px.

### 4.3 Elevation

| Token | Layers (colour alpha, blur, y) | Line | Console uses |
|---|---|---|---|
| AppShadows.e1 "attached" | #004577 6%, 10, 2 | tokens.dart:378-380 | 7 (among them AppTable frame, DashboardKpiCard, DashboardPanel, ConsoleSelectCard selected) |
| AppShadows.e2 "lifted" | 8%, 18, 5 + 4%, 4, 1 | 382-385 | 1 (quotation builder total card) |
| AppShadows.e3 "over" | 14%, 44, 18 + 8%, 12, 4 | 387-390 | 0 |
| AppShadows.rest (marketing card) | 8%, 8, 3 + 12%, 20, 8 | 392-395 | 5 (StatCard, AdminPanel, finance `_Kpi` and `_PanelCard`, dashboard hero) |
| AppShadows.hover / goldGlow | marketing | 397-404 | 0 |
| Dialog | Material elevation 18 with shadowColor #004577 20% | app_theme.dart:276-277 | all dialogs (light only) |
| Inline copies | #004577 6% blur 10 y 2 (top bar); #004577 8% (builder); black 25% blur 8 y 2 (active rail row) | admin_topbar.dart:93-99 · admin_quotation_builder.dart:3664 · admin_sidebar.dart:236-240 | |
| AdminShadow e1/e2/e3 (unused) | #102748 6% / 8% / 12%, blur 8 / 16 / 28, y 2 / 4 / 10 | admin_tokens.dart:113-123 | 0 |

The comment at tokens.dart:365-369 defines the tiers by what the thing is (table = e1, menu = e2, dialog = e3). The shared `AdminPanel` and `StatCard` do not follow it: they use `rest`, the two-layer marketing shadow the same comment calls "far too heavy for a data table" (tokens.dart:357). So a KPI card (rest) visibly floats higher than the table beneath it (e1), and the dashboard's own KPI card (e1) sits flatter than the leads KPI card (rest).

### 4.4 Borders

- Theme-drawn: 0.8px lineStrong on cards, dialogs, dividers, chips (app_theme.dart:233, 237-238, 280, 326); 1px lineStrong on fields, 1.5px gold600 focused, error red for errors (249-253); 1.2px lineStrong on outlined buttons, gold600 on hover, 2px ink800 on focus (209-221).
- Hand-drawn in the kit: 1px `cc.line` on AdminPanel, StatCard, FilterDropdown, AppTable frame, quick-view panel, top-bar bottom edge, Columns chip (admin_ui.dart:52, 593, 706; app_table.dart:430, 606, 1001; admin_topbar.dart:92); 0.6px `cc.line` between AppTable rows (app_table.dart:839); `cc.lineStrong` once, under the AppTable header (app_table.dart:744).
- Result: a field or an outlined button has a border you can see (3.31:1); the card it sits in, and the lines between table rows, are 1.46:1 on white and 1.21:1 on a selected row. In dark the same split is 4.98:1 against 1.37:1.

### 4.5 Motion

Tokens (tokens.dart:407-499):
- `AppMotion.ambient = false` (428): the site's motion switch. With it off, `fast`, `base` and `slow` are 1ms (461-464).
- `AppMotion.ui = true` (443): console feedback. `uiFast` = 110ms, `uiBase` = 160ms (473-474). `easeOut` = Curves.easeOutCubic (465).
- `AppMotion.reduced(context)` = `!ambient || MediaQuery.disableAnimations` (497-498). Because `ambient` is false it is **always true**. Any console animation gated on it would never run.

Use in the console: `AppMotion.*` appears 0 times in lib/features/admin. The theme uses `uiFast` for button state changes (app_theme.dart:198, 222). Everything else is literal:

| What moves | Duration / curve | Cite |
|---|---|---|
| Rail row hover and selection; collapse toggle hover | 160ms, Curves.easeOut | admin_sidebar.dart:222-223, 406 |
| ConsoleSelectCard select | 160ms, Curves.easeOut | admin_ui.dart:873-874 |
| Skeleton pulse (both skeletons) | 1100ms repeat, opacity 0.45 to 0.80 | admin_ui.dart:407-410, 457, 495-498, 556 |
| Table skeleton appears after | 200ms | admin_ui.dart:476 |
| AppTable search debounce | 250ms | app_table.dart:278 |
| Tooltip wait | 250ms (InfoHint), 300ms (collapsed rail) | admin_ui.dart:788 · admin_sidebar.dart:303 |
| Page route change | fade + 1.2% rise, easeOutCubic, Material's default route duration | app_theme.dart:342-364 |
| Section change inside the console | none: the builder's widget is swapped in place | admin_dashboard.dart:567 |
| Dialog open, menu open, snackbar | Material defaults | — |

Only 4 `AnimatedContainer` and 2 `AnimatedBuilder` exist in the console. The skeletons read `MediaQuery.maybeDisableAnimationsOf` directly (admin_ui.dart:422-423, 515-516), which is correct given the `reduced` trap above.

What tool/build/check_motion.mjs enforces (lines 22-60): for every Dart file under lib/ **except** lib/features/admin and lib/features/account (SKIP, line 27), if the file contains `.repeat(`, `repeat: true` or `repeat(reverse:` (line 31) it must also contain `AppMotion.reduced(` or a comment with `reduced-motion-exempt:` (lines 36-37, 57). It passes today on 3 public files. For the console it enforces nothing; a v2 that adds a looping animation in lib/features/admin is not checked, and one added in lib/core (for example a shared spinner) is.

### 4.6 Density markers (tool/build/check_density.mjs)

Scans every Dart file under lib/features/admin (line 36) for two things:
1. A line matching `EdgeInsets.all(AppSpace.(lg|xl|xxl))` (line 62). It must carry the text `density: generous` on the same line (line 37, 64) or the build fails with "panel padded at AppSpace.lg or wider".
2. A line with a bare `AppType.h2()` (line 80) where neither that line nor the next has `fontSize:` (lines 81-82) and no `density: generous`. Fails with "bare AppType.h2() is 32px. A console section title is AppType.h2Page() (24)".

It does not look at `EdgeInsets.symmetric`, `fromLTRB`, `only`, literal numbers, or other type styles. The former rail-padding check was removed on 2026-11-09 (lines 91-101).

Markers present today (9): admin_finance.dart:680 · admin_dashboard.dart:401, 409, 440, 447 · admin_finance_saas.dart:32 · admin_screen.dart:557, 687, 697.

**State today: the guard fails.** `node tool/build/check_density.mjs` exits 1 with: `lib/features/admin/quotation/quotation_new_flow.dart:139  panel padded at AppSpace.lg or wider.` The line is `padding: const EdgeInsets.all(AppSpace.lg),` inside the new-quotation dialog. CI runs this guard (.github/workflows/deploy.yml:247), so either the tree differs from what last built or the next deploy is red. Flag for whoever owns the build.

A v2 that renames the spacing scale must keep this regex meaningful or the guard silently stops guarding.

### 4.7 Control heights and touch targets (what the numbers produce)

| Control | Height | Cite |
|---|---|---|
| Top bar | 52 | admin_topbar.dart:86 |
| Rail row / collapse toggle / brand header | 44 / 48 / 76 | admin_sidebar.dart:224, 407, 156 |
| Rail width expanded / collapsed / drawer | 248 / 72 / 264 | admin_sidebar.dart:72 · admin_dashboard.dart:530 |
| AppTable toolbar controls (search, Columns, Export, bulk buttons) | 38 | app_table.dart:500, 510, 565, 673 |
| AppTable row (dense default / not dense) | min 38 / 46 | app_table.dart:729, 831 |
| AppTable row "Open" icon button | 32 × 32 | app_table.dart:897-898 |
| Themed button | 10px vertical padding + 14.5px label: about 40 | app_theme.dart:178-180 |
| Themed field | 10px vertical padding + 16.5px text at 1.75: about 49 | app_theme.dart:244-245 |
| ConsoleSelectCard | min 44 | admin_ui.dart:875 |
| StatusPill | 2.5px padding + 8.5px text: about 16 | admin_ui.dart:152 |
| InfoHint icon | 15px icon + 4px side padding, no minimum target | admin_ui.dart:790-793 |

At 390px, the only controls that meet a 44px touch target by construction are rail rows and ConsoleSelectCard.

---

## 5. Component inventory

Shared console components live in six files: admin_ui.dart (1,030 lines), app_table.dart (1,047), admin_responsive.dart (216), admin_sidebar.dart (433), admin_topbar.dart (373), dashboard_*.dart (261 in four files), plus admin_quotation_button.dart and voucher_pdf_button.dart. From lib/core the console also uses `BrandLogo` (admin_settings, admin_screen, admin_sidebar), `GoldButton` and `GeometricPattern` (sign-in only), `package_card.dart` (admin_visas, admin_services_cms, admin_packages, admin_invoices) and `external_links.dart` (6 files). "Call sites / files" exclude the defining file and comments.

### 5.1 Buttons — no shared component

- Screens call Material directly: `FilledButton` / `.icon` 139 in 38 files; `OutlinedButton` 99 in 32; `TextButton` 155 in 36; `IconButton` 147 in 35 (140 `tooltip:` strings in 34 files); `FilledButton.tonal` 3; `ElevatedButton` 0.
- Look comes from `AppTheme.console` (app_theme.dart:176-224): Filled = ink800 fill, ink600 on hover, white Montserrat 14.5 bold label, padding 16×10, radius 8, no elevation, state change 110ms. Outlined = ink800 label, 1.2px lineStrong border, gold600 border on hover, same padding and radius. Text = ink800 label, 6% gold500 overlay (app_theme.dart:96-104, inherited from the site).
- 38 local `styleFrom(...)` overrides in 15 files change this per call: recolour to `cc.error` for destructive, to `cc.ink800` (already the default), `visualDensity: compact`, own padding and radius 12 in AppTable (app_table.dart:564-571, 672-680, 686-694), radius 8 hard-coded in AdminQuotationButton (admin_quotation_button.dart:96-111).
- Button labels with a raw `TextStyle(fontSize: 12)` are common in the procurement desk (admin_hotel_desk.dart:4098-4099, 5306-5307), so buttons on one screen have 12px Nunito labels and on the next 14.5px Montserrat.
- No size variants, no loading state, no destructive variant, no icon-only variant with an enforced tooltip and target. Spinners are hand-made in 12 files at nine different small sizes (13, 14, 15, 16, 18, 19, 22, 26, 28px; stroke 2, 2.2 or 2.5).
- `GoldButton` (lib/core/widgets/gold_button.dart:9-27; label, onPressed, icon, compact) is the site's gradient CTA and appears once, on the sign-in screen (admin_screen.dart). It is the only button in the console with a proper Semantics label and FocusableActionDetector.
- `AdminQuotationButton({onOpen, compact})` (admin_quotation_button.dart:79-125): navy button labelled "Quotation" with a request_quote icon. No caller in lib/ (only a golden test). The file's real export is `AdminQuotationModule`, the three-tab host "QUOTATIONS / BOOKINGS & VOUCHERS / MASTERS" (lines 30-69).
- `VoucherPdfDownloadButton({txn, debit, credit, partyName})` (voucher_pdf_button.dart:19-45): 16px download icon in `cc.ink500`, tooltip "Download voucher PDF". One caller (admin_finance.dart).

### 5.2 Inputs, selects, search, filters — one filter and one search wrapper; everything else raw

- `TextField(` 238 in 29 files, `TextFormField(` 15 in 5, `InputDecoration(` 299 in 35, `labelText:` 273, `helperText:` 55, `hintText:` 34. Look comes from the theme (app_theme.dart:243-254): white fill, 1px lineStrong border radius 8, 1.5px gold600 focused, `cc.error` when in error, content padding 12×10, label and hint 14.5px. Typed text is 16.5px/1.75 (see §3.2).
- Validation: `errorText:` 5 times in 3 files, `validator:` 11 in 5 files, one `Form(`. There is no shared field that owns label, required mark, helper, error text and character or number formatting. Most forms validate on Save and report through a snackbar.
- Selects: `DropdownButtonFormField` 56 in 22 files, `DropdownButton<` 10 in 6. Pickers: date/time pickers 15 in 8 files, all Material default. Toggles: Switch/SwitchListTile 37 in 15 files, Checkbox 11 in 9, Radio 1, SegmentedButton 6 in 6 files, FilterChip 10, ChoiceChip 5, ActionChip 2.
- `FilterDropdown<T>({label, value, items, display, onChanged})` (admin_ui.dart:572-615). A bordered box (1px `cc.line`, radius 12, white, 10px side padding) around a dense `DropdownButton` with no underline. Every option reads "Label: value" in bodySmall 14.5 textPrimary (line 607). No fixed height, no "clear" affordance, no multi-select. 21 call sites in 7 files: admin_leads (6), admin_booking_crm (5), admin_invoices (3), admin_quotation_list (3), admin_group_tickets (2), admin_packages (1), booking_reports_panel (1).
- `ToolbarSearch({hint, onChanged, width = 230})` (admin_ui.dart:618-641). A 230px themed TextField with a search icon (18px) and `isDense`. No clear button, no debounce, no controller (so it cannot show a remembered query). 5 call sites: admin_group_tickets, admin_invoices, admin_leads, admin_packages, admin_staff.
- AppTable has its own, better search (app_table.dart:508-544): 260×38, 11.5px text, radius 12, clear button with tooltip "Clear search", 250ms debounce, remembered text. So screens that use both a SectionToolbar search and an AppTable can show two search boxes with different sizes, radii and behaviour.

### 5.3 Tables and lists

**`AppTable<T>`** (app_table.dart:190-259). Constructor: `rows`, `columns` (List<AppColumn<T>>), `rowId`, optional `stateKey`, `onOpen`, `quickView`, `rowActions`, `actionsWidth = 76`, `bulkActions = []`, `searchHint = 'Search'`, `initialSortId`, `initialAscending = true`, `pageSize = 50`, `exportName`, `emptyTitle = 'Nothing here yet'`, `emptyHint = ''`, `toolbarExtras = []`, `dense = true`.
`AppColumn<T>` (50-90): `id`, `label`, `text` (plain-text extractor used by search, sort fallback and export), optional `cell` (rich widget), `width`, `flex = 1`, `numeric`, `hiddenByDefault`, `sortKey`, `searchable = true`.
`AppBulkAction<T>` (93-117): `label`, `icon`, `onRun`, `destructive`, `confirms = true`.

Features, as staff see them:
- Toolbar (502-576), a Wrap so it folds on narrow widths: search box; a count in 9px caps, "12 rows" or "3 of 12" (545-551); any `toolbarExtras`; a "Columns" chip that opens a tick list and reads "Columns · 2 hidden" (578-615); an "Export" outlined button when `exportName` is set, disabled when no rows (554-573).
- Export writes `<name>-YYYY-MM-DD.csv` of the filtered rows and visible columns, then a snackbar: "Exported 12 rows and 6 columns — exactly what is on screen, not the whole list." (379-395).
- Bulk bar when rows are ticked (619-700): full-width gold100 band, "3 selected" or "3 selected (1 not shown by this filter)", "Clear", then one button per action (tonal, or outlined red for destructive). A destructive action with `confirms` opens "Delete 3 rows?" / "This applies to every selected row, including any the current filter is not showing." / "Cancel" + the action label (702-725). That confirm button is the default navy, not red, unlike `confirmDialog`.
- Header band (737-773): `cc.mist` fill, lineStrong rule under it, select-all checkbox (selects the filtered set only), column labels in Montserrat 9px bold textSecondary, a 12px gold700 arrow on the sorted column. Click a header to sort; click again to reverse (369-377).
- Rows (804-909): min height 38 (46 when `dense: false`), 0.6px `cc.line` rule, hover tint mist 55%, selected = mist, peeked = gold100. Cell text bodyDense 11.5 textPrimary, tabular figures and right-aligned when `numeric`. Trailing slot of `actionsWidth` holds `rowActions` plus a 32×32 "Open" icon button (tooltip "Open"). Single click opens the quick view if there is one, otherwise calls `onOpen`. There is deliberately no double-click (809-821).
- Pager when more than one page (911-933): "1–50 of 312", previous/next chevrons with tooltips, "1 / 7".
- Empty (935-976): 28px inbox icon, `emptyTitle` in h3, `emptyHint`. When a search hides everything: search_off icon, 'Nothing matches "khan"', "312 rows are loaded — the search is hiding them, nothing is missing.", and a "Clear the search" text button.
- Quick view (980-1046): at window width ≥ 1180 a 380px panel beside the table headed "Quick view" with a close button and a filled "Open" button; below 1180 a bottom sheet at 82% height.
- Narrow widths (451-470): if the table needs more width than it has (fixed columns + 120px per flexible column + action slot + 38 for the checkbox, 329-339) it keeps that width and scrolls sideways inside its frame. There is no stacked "card per row" layout for phones.
- Memory (173-188, 280-299): with a `stateKey`, search text, sort, hidden columns, page and selection survive leaving the section, for the session only (not saved to disk, by design).
- Frame (426-437): white, 1px `cc.line`, radius 16, shadow e1.
- No loading state of its own (callers wrap it in AsyncSection or show ConsoleTableSkeleton), no column resize or reorder, no sticky header (the table is a Column inside the page scroll), no row-density toggle in the UI, no per-column filters, no totals row.

Used by 6 screens: admin_leads.dart, admin_invoices.dart, admin_booking_crm.dart, admin_hotel_desk.dart, quotation/admin_quotation_list.dart, quotation/admin_quotation_bookings.dart. Tests: test/app_table_widget_test.dart, booking_crm_table_test.dart, invoice_table_test.dart.

**Everything else that shows rows rolls its own:**
- Finance `_ReportTable({headers, rows})` (admin_finance.dart:3605-3651): a Flutter `Table` with a navy (`cc.ink800`) header row, 10px caps header text in `cc.onAccent`, 12px body, no sort, search, export, alignment or tabular figures. Used across statements and reports.
- `DataTable(` twice: admin_crm_insights.dart:242 and booking_reports_panel.dart:276 (Material default look).
- `ListTile(` 53 times in 24 files (admin_finance 8, quotation_pdf_actions 6, admin_quotation_builder 6, booking_detail 4…) and `Card(` 33 times in 10 files (admin_quotation_builder 7, admin_finance 6, admin_settings 6, admin_finance_saas 5): lists of cards with their own row layout. Finance has `_VoucherTile` (admin_finance.dart:702), booking detail has `_ComponentTile` and `_TaskTile` (booking_detail.dart:561, 626).
- So a staff member sees four table grammars: AppTable (white header band, 9px caps), report table (navy header band), Material DataTable, and card lists.

### 5.4 Cards, panels, KPI cards — three of each

| Component | API | Spec | Used by |
|---|---|---|---|
| `AdminPanel({child, padding})` admin_ui.dart:693-712 | padding defaults to none | white, 1px `cc.line`, radius 16, shadow `rest` | 29 call sites / 16 files (booking_detail 5, admin_email_ai 4, admin_wa_vendor_templates 4, admin_twilio 3, admin_crm_insights 2, …) |
| `DashboardPanel({title, child, trailing})` dashboard_panel.dart:12-60 | — | white (hard-coded `AppColors.surface`), 1px `AppColors.line`, radius 16, shadow e1, padding 20; title in caps Montserrat 11px bold gold700 tracking 1.3, then a 1px rule | 4 call sites, admin_dashboard_home.dart only |
| finance `_PanelCard({title, child})` admin_finance.dart:387-411 | — | white, `cc.line`, radius 16, shadow `rest`, padding 16; title is a raw `AppType.eyebrow` (12px, tracking 3.0, gold600), not upper-cased | finance overview |
| Material `Card(` | — | theme: white, 0.8px lineStrong, radius 16, no shadow (app_theme.dart:230-235) | 33 uses / 10 files |
| `StatCard({label, value, icon, color, caption, onTap})` admin_ui.dart:18-92 | colour defaults to `cc.gold600` | fixed width 190, padding 16, radius 16, `cc.line`, shadow `rest`; 17px icon in a 10% tinted radius-12 square; label caps Montserrat 9px tracking 1.2 textTertiary; value Montserrat 24 bold; caption Nunito 10.5 | 25 call sites / 6 files: admin_crm_insights 7, admin_leads 6, admin_group_tickets 4, admin_quotation_list 4 (the quotation list KPI strip, a KEEP item), admin_invoices 3, admin_booking_crm 1 |
| `DashboardKpiCard({label, value, color, icon})` dashboard_kpi_card.dart:13-109 | all required | flexible width; 4px top bar, gradient navy → `color`; label caps 10px tracking 1.2 in ink300 at 90% (2.77:1); value `AppType.price` at 32; 44px circular icon chip, gradient tint + 30% border; radius 16, `AppColors.line`, e1 | admin_dashboard_home.dart via `_KpiWrap` (5/4/3/2 columns at ≥1180 / ≥900 / ≥640 / below, lines 661-700) |
| finance `_Kpi(label, value, icon, color)` admin_finance.dart:330-385 | positional | fixed width 250, padding 18, radius 16, `cc.line`, `rest`; label caps 8.5px; value `AppType.price` at 21; 36px circular icon chip | finance overview |

Same job, three sets of numbers: value at 24 / 32 / 21px; label at 9 / 10 / 8.5px; icon chip square 31px / circle 44px / circle 36px; shadow rest / e1 / rest; width fixed 190 / fluid / fixed 250. None has a trend, a comparison, a loading state or an empty state. `StatCard` takes `onTap` but shows no hover or pressed cue beyond the ink ripple.

### 5.5 Badges, chips, pills

- `StatusPill(text, color)` and `StatusPill.tone(text, StatusTone)` (admin_ui.dart:138-177). Pill radius, padding 8×2.5, fill = colour at 9%, border = colour at 40%, text upper-cased, Montserrat 8.5px bold tracking 1, one line with ellipsis. 45 call sites in 17 files. Only 2 use `.tone(...)` directly; 28 more pass `StatusTone.x.color` by hand (6 files); the rest pass a raw `cc.` colour chosen at the call site, which is what `StatusTone` was written to stop (admin_ui.dart:94-107).
- `StatusTone` (108-135): waiting → gold600, working → ink500, needsReview → warning, good → success, bad → error, idle → textTertiary.
- Private pills: procurement `_statusPill` (admin_hotel_desk.dart:3825-3840), padding 10×5, solid tint from literals, 8.5px tracking 1.1; `_Pill` (campaign_form_panel.dart:404-417), radius 3, padding 6×1, raw eyebrow at 12px tracking 3.0. Count pill inside SectionToolbar (admin_ui.dart:281-291): gold100 fill, gold700 Montserrat 12 bold.
- Material chips: FilterChip 10 uses in 9 files, ChoiceChip 5 in 3, ActionChip 2, Chip 2; theme gives 11.5px label, 0.8px lineStrong border, mist fill, pill shape (app_theme.dart:322-327, 115-122). The quotation type chips restyle ChoiceChip to a navy fill with a white 13px label (admin_quotation_builder.dart:3297-3312).
- `ConsoleSelectCard({label, selected, onSelected, leading, stretch = true})` (admin_ui.dart:839-936): the "selectable button" grammar. Min height 44, pill radius, padding 14×10; selected = `cc.ink800` fill, white 13px bold label, e1 shadow; unselected = white, 1px `cc.line`, 13px textSecondary label; keyboard focus = 2px `cc.ink500` ring; 160ms transition; Semantics with label, button and selected state. With `onSelected: null` it is display-only and shows a trailing check_circle or radio_button_unchecked icon. 4 call sites: admin_quotation_builder (3), admin_quotation_bookings (1).

### 5.6 Dialogs and `dialogWidth`

- `showDialog` 112 in 29 files; `AlertDialog(` 89 in 26; `Dialog(` 11 in 8; `SimpleDialog(` 4; one `showModalBottomSheet` (AppTable's quick view). Biggest users: admin_hotel_desk 33, admin_finance 16, admin_leads 9.
- Look comes from the theme (app_theme.dart:273-284): white, radius 16, 0.8px lineStrong border, elevation 18 with a #004577 20% shadow, title h3 18, body bodySmall 14.5. There is no shared dialog shell: no standard header with a close button, no sticky footer, no scroll rule, no full-screen form on phones.
- `double dialogWidth(BuildContext, double ideal)` (admin_ui.dart:566-569) returns `ideal`, capped at viewport width − 48 and never below 280. 70 call sites in 23 files (admin_hotel_desk 14, admin_finance 8, booking_detail 6, …). 19 different ideals are in use: 380×5, 400, 420×4, 440×3, 460×12, 480×7, 500, 520×10, 540, 560×7, 600, 620×4, 640×6, 680, 700, 720×2, 760, 900, 1100. Dialogs that skip it rely on AlertDialog's own limits or set constraints by hand (quotation_new_flow.dart:134-137: maxWidth 760, maxHeight 92%).
- `Future<bool> confirmDialog(context, {title, message, confirmLabel = 'Delete', destructive = true})` (admin_ui.dart:715-740): AlertDialog with the message at 16.5px, "Cancel" text button, and a filled confirm button that is red (`cc.error`) when destructive. 20 call sites in 16 files. Labels in use besides the default "Delete": "Cancel invoice", "Cancel request", "Remove", "Reset", "Reset all", "Publish", "Mark paid", "Create test users", "Save at PKR 0", "Re-post N". 4 calls pass `destructive: false`.
- tool/build/check_dialog_actions.mjs (lines 39-78) fails the build if `Spacer(` or `Expanded(` is a direct child of any `actions: [` list anywhere in lib/. Passes today over 109 lists.
- The notification centre is a private dialog in admin_dashboard.dart:590-600.

### 5.7 Toasts / snackbars

- 150 `SnackBar(...)` constructions in 31 files. No wrapper other than `runGuarded`.
- Theme (app_theme.dart:302-311): floating, navy ink800, white 14.5px, radius 8, no shadow, action text gold300. Default Material duration (4s) and position (bottom).
- Grounds, counted inside each `SnackBar(...)`: 116 take the theme's navy, 30 set `cc.error`, 1 sets `cc.success`, 3 choose by a condition. So "Saved", "Copied" and most failures are the same navy bar; only one success in the console is green. 43 snackbars interpolate a caught exception (`$e`) into the text staff read.
- `Future<bool> runGuarded(context, op, {denied, success})` (admin_ui.dart:747-774): runs a write; on success shows a snackbar only if `success:` was passed (23 of 40 call sites pass one, 17 give no confirmation); on failure shows a red snackbar, either the permission sentence "Your account does not have permission for this action. Ask an admin to grant it under User Management." or `Failed: <exception text>`. 40 call sites in 17 files (admin_leads 8, admin_content_cms 4, admin_finance_saas 4, admin_sheets 4, …).
- No success/warning/info variants, no icon, no "Undo", no persistent error banner, no queue rule. `FirestoreHealthBanner` (firestore_health.dart) is the one persistent banner and sits above the top bar (admin_dashboard.dart:537).

### 5.8 Empty, loading and error states

| Component | Spec | Used |
|---|---|---|
| `EmptyState({icon, title, message, action})` admin_ui.dart:644-690 | centred, max 380 wide; 34px icon in a gold100 circle; title h3 18; message bodySmall textTertiary; optional action widget | 14 call sites / 12 files |
| AppTable empty (app_table.dart:935-976) | 28px plain icon, h3 title, hint; search-aware copy and a "Clear the search" button | every AppTable |
| `_DashboardEmpty({icon, message})` admin_dashboard_home.dart:872-909 | 24px icon in a 52px mist circle, one line of bodySmall, no title, no action | dashboard panels |
| `AsyncSection<T>({value, builder, onRetry, what = 'this section'})` admin_ui.dart:339-388 | loading → `_ConsoleSkeleton`; error → cloud_off icon 36, "Could not load {what}", then either the permission sentence or "A connection problem, not lost data. {exception text}", and a filled "Try again" if `onRetry` is given | 25 call sites / 17 files; 24 pass `onRetry` |
| `_ConsoleSkeleton` admin_ui.dart:393-463 | one 220×18 bar, three 86px blocks, one 120px block, mist fill radius 8, pulsing; the same shape for every screen (a table screen shows three KPI-shaped blocks while loading) | via AsyncSection only |
| `ConsoleTableSkeleton({rows = 8, delay = 200ms})` admin_ui.dart:472-562 | header row + 8 rows of five mist bars; appears only after 200ms; pulsing; static under reduced motion | 2 call sites: admin_quotation_list, admin_quotation_bookings |
| Bare spinners | `CircularProgressIndicator` 24 uses in 12 files; `LinearProgressIndicator` 8 in 6 | — |

Screens with a large surface and no shared loading/empty/error treatment: admin_settings, admin_finance_saas, admin_journal, admin_reconcile, admin_services_cms, admin_twilio, admin_email_ai, admin_notify_matrix, admin_quotation_builder, booking_detail (none of them calls AsyncSection). The error state prints the raw exception to staff in every case.

### 5.9 Page headers, section headers, tabs

- The top bar already shows the section name (h3 at 15px, admin_topbar.dart:135-137) and the group crumb. Many screens then repeat a title in the page.
- `SectionToolbar({title, subtitle, count, actions = []})` (admin_ui.dart:251-332): title h2Page 24; optional count pill; optional subtitle bodySmall textTertiary; actions in a Wrap on the right, stacking under the title below 640px of available width. 17 call sites in 17 files: admin_booking_crm, admin_crm_insights, admin_email_ai, admin_group_tickets, admin_invoices, admin_leads, admin_logs, admin_marketing, admin_packages, admin_sheets, admin_staff, admin_twilio, admin_wa_vendor_templates, admin_whatsapp_templates, admin_quotation_bookings, admin_quotation_list, admin_quotation_masters.
- Screens that write their own page title: `AppType.h2Page()` by hand in admin_services_cms.dart:57 ("Services & Rates"), admin_settings.dart:316 ("Settings"), admin_notify_matrix.dart:90, booking_reports_panel.dart:99, finance_statement.dart:190, admin_invoices.dart:584; `h2().copyWith(fontSize: 24)` in admin_hotel_desk.dart:2173, admin_reconcile.dart:87, admin_journal.dart:203; 22px in admin_journal.dart:181; 19px in booking_detail.dart:140. admin_finance.dart and admin_finance_saas.dart (the 17 accounting sections) have no h2-level title in the page at all; they rely on the top bar and on tabs.
- `DashboardSectionHeader({icon, title, trailing})` (dashboard_section_header.dart:11-50): 32px navy-gradient circle with a white 16px icon, title h3 at 17px, optional trailing widget. 1 call site (admin_dashboard_home.dart, "Procurement Pulse").
- Tabs: `TabBar` in 7 files, no wrapper. Theme: label-width gold600 indicator, 14.5px, selected bold navy (app_theme.dart:285-296). The quotation module overrides indicator to `cc.ink500` and unselected colour to textSecondary (admin_quotation_button.dart:48-50). Label casing differs by screen: ALL CAPS in quotations, procurement desk and system logs ("QUOTATIONS", "REQUESTS", "GATEWAY JOBS"; admin_quotation_button.dart:52-54, admin_hotel_desk.dart:2385-2388, admin_logs.dart:109-112), Title Case in Website Content ("Reviews", "FAQs", "Contact & Footer"; admin_content_cms.dart:31-40), sentence case in procurement settings ("Where things live"; procurement_settings.dart:196-197). Website Content has 10 tabs in one bar. `SegmentedButton` is used as a second tab-like control in 6 files.

### 5.10 Small helpers

- `InfoHint(message)` (admin_ui.dart:779-797): 15px info icon in textTertiary with a tooltip (250ms wait, max 340 wide). 12 call sites / 9 files. Hover on desktop, long-press on touch; the target is about 23px wide.
- `DetailRow(label, value)` (admin_ui.dart:800-828): 150px label column in 11.5px textTertiary, selectable value in 14.5px textPrimary; renders nothing when the value is empty. 59 call sites / 5 files (admin_invoices 20, admin_leads 19, booking_detail 10, admin_booking_crm 6, admin_hotel_desk 4). At 390px the fixed 150px label leaves about half the dialog for the value.
- `AppMeter(percent, {width = 44, tone})` (admin_ui.dart:189-248): 5px progress bar plus "60%" in 9px tabular figures; green at 100, navy at ≥50, amber below. No callers.
- `DashboardProgressBar({value})` (dashboard_progress_bar.dart:11-38): 6px bar, ink100 track, navy → blue gradient fill, hard-coded AppColors. 1 call site.
- Formatters (admin_ui.dart:991-1030): `rs(int)` → "Rs 45,000" and "(Rs 45,000)" for negatives; `rsBare(int)`; `dayOf(DateTime?)` → "21 Aug 2026"; `momentOf(DateTime?)` → "21 Aug, 14:30"; `momentOfRaw(Object?)`; null → "—". Adoption is thin: `rs` in 4 console files, `dayOf` in 4, `momentOf` in 1, `rsBare` in 1. The comment at 971-989 records that money was printed three ways; that is still largely true outside those files. (These are display helpers, not pricing math; leave the numbers they print alone.)

### 5.11 Shell components

- `AdminSidebar({items, selected, onSelect, collapsed, onToggleCollapse, isDrawer = false, me})` (admin_sidebar.dart:34-144). Always navy (`AppColors.inkGradient`), 248 wide or a 72px icon rail, or a 264px drawer below 980px window width (admin_dashboard.dart:488, 528-530). Brand header 76 high with the white logo and "CONSOLE" (11px caps). Groups from `kAdminNavGroups` with 11px caps headers and 8% white dividers. Rows 44 high, radius 12, 20px icon, 13.5px label; active = navSelectedGradient + white bold + shadow; hover = 6% white over 160ms; collapsed rows get a navy tooltip. Foot: identity card (initial, name, role in 9px caps) and a "Collapse" toggle. There is no search, no favourites, no badge counts, no nested levels: up to 37 flat rows, depending on the person's permissions.
- `AdminTopBar({title, group, me, showMenuButton, onMenuPressed, onBack, onForward, onGroup, dueCount, onOpenNotifications, isDark, onToggleBrightness, onViewWebsite, onSignOut})` (admin_topbar.dart:32-220). 52 high, white, `cc.line` bottom edge. Left: menu button below 980, back and forward arrows (tooltips "Back" / "Nothing to go back to", "Forward" / "Nothing ahead"), group crumb in 9px, title in 15px Montserrat, date chip "Thu, 3 Dec 2026" in 9px (crumb and date only above 760px). Right: bell with red count, light/dark toggle ("Switch to dark"), "View website", account chip (gradient avatar, name 12.5px, role 8px caps) opening a menu with "View website" and "Sign out". No global search, no "create" button, no help. At 390px the fixed controls take roughly 380px by their own sizes (menu 48, two compact arrows about 80, bell 48, two dividers 26, two icon buttons 96, avatar chip 50, padding 24), which leaves the page title almost no room (estimate from the code, not measured in a browser).
- `AdminNavItem` and `kAdminNavGroups` (OPERATIONS, ACCOUNTING, MANAGE) live in widgets/admin_nav_config.dart:41-64 and are used by the sidebar. The same file's `kAdminNavItems` list (line 72 onward, described in its header as "the single source of truth" for navigation) is read by no file in lib/: the dashboard builds the rail from its own `_sections` table (admin_dashboard.dart:476-512). Two copies of the section list exist and only one is live. (Navigation structure itself is G01's subject.)

### 5.12 Responsive helpers (admin_responsive.dart)

- `AdminBreakpoints.narrow = 640`, `.compact = 420`; `context.isNarrow`, `context.isCompact` (24-38). No caller uses the extension outside the file.
- `AdaptiveRow({children, spacing = 16, crossAxisAlignment, mainAxisAlignment})` (47-99): a Row that becomes a full-width Column below 640, unwrapping Expanded/Flexible. 1 call site (admin_whatsapp_templates).
- `DualPane({side, main, sideWidth = 250, sideCollapsedHeight = 220, spacing = 16})` (107-146): side + main, stacked below 640. 1 call site (booking_reports_panel).
- `ResponsivePage({child, maxWidth = 1440})` (154-182): 16 / 24 / 32 page padding. 0 call sites.
- `MoneyText(value, {style, align = right, color})` (190-216): tabular figures, right-aligned, defaults to `AppType.body` (16.5px). 0 call sites.
- Breakpoints actually used across the console: 400 and 560 (LayoutBuilder), 640 (SectionToolbar admin_ui.dart:307; KPI wrap), 760 (top bar admin_topbar.dart:78; dashboard hero), 900, 940, 980 (rail vs drawer), 1080, 1180 (AppTable quick view app_table.dart:405, 981; KPI wrap). test/responsive_overflow_test.dart and test/console_states_test.dart:121-127 exercise 390 and 300px for some widgets.

### 5.13 What has no shared component at all

Button, icon button, link, text field, number/money field, date field, select, multi-select, checkbox/switch row, form section, form-level error summary, dialog shell, drawer/side sheet, tabs, segmented control, toast, inline alert/banner, tooltip style (light console uses Material's default tooltip; only the rail styles its own), avatar, breadcrumb, pagination outside AppTable, stepper (the quotation wizard draws its own, quotation_new_flow.dart:566-586 and admin_quotation_builder.dart:3538-3558), file-upload row, timeline/activity log, key-value grid, stat-with-trend, chart container, skeleton variants per layout, command palette, keyboard-shortcut hints (shortcuts exist in exactly one file).

---

## 6. The dark console: how it works and who honours it

**Mechanism.** `consoleBrightness` is a global `ValueNotifier<bool>` (console_palette.dart:213), saved in localStorage under `mf.console.dark` (215, 233-238). `AdminDashboard.initState` loads it before first paint (admin_dashboard.dart:314); `dispose` resets the live value to light so the public site never inherits it (329). The top bar's moon/sun button calls `setConsoleBrightness(!cc.dark)` (admin_dashboard.dart:563-564). The root rebuilds through a `ValueListenableBuilder` and wraps the console in `Theme(data: consoleTheme(cc, Theme.of(context)))` (359-365).

**What follows the switch.**
- Every `cc.*` read (about 1,120) and every `AppType` style called without a colour (the default resolves through `cc`, typography.dart:8-21).
- Material surfaces through `consoleTheme` in dark: scaffold, canvas, card, divider, dialog and popup-menu backgrounds, menus, tooltip ground, icon colour, snackbar ground and text, and the ColorScheme roles listed in §1.3 (console_palette.dart:278-313).

**What does not follow it.**
1. **The whole `AppTheme.console` layer is dropped in dark.** `consoleTheme` starts from `ThemeData.dark()` (console_palette.dart:257) and copies only colours. Lost: compact button padding, 8px button radius and focus borders (app_theme.dart:176-224); dense fields with lineStrong borders and the gold600 focus border (243-254); dialog shape, border and title style (273-284); tab styling (285-296); floating snackbar with radius 8 (302-311); dense list tiles (312-321); chip styling (322-327); the card border (230-235); and the text theme (`dark.textTheme` at Material's default sizes and family, console_palette.dart:304-307; this build registers the fallback family "Roboto" as Nunito Regular, pubspec.yaml:101-104, so unstyled text should still draw in Nunito, but button labels lose Montserrat and the tuned weights). By the code, in dark: buttons take Material 3's pill shape and default padding, fields lose the white fill, the visible border and the compact padding and fall back to Material's default decoration unless the call site sets its own border, dialogs get Material's 28px corners and lose their border. The console changes shape as well as colour. (Read from the theme code; not observed in a browser.)
2. **Sign-in and the rail are light-locked on purpose.** admin_screen.dart reads AppColors 33 times and `cc` never; brightness is not loaded until the dashboard mounts. admin_sidebar.dart reads AppColors only (documented at lines 5-9). Both are navy in either mode.
3. **The four dashboard widgets are light-locked by accident.** dashboard_kpi_card.dart:33-35, 53, dashboard_panel.dart:28-30, dashboard_progress_bar.dart:24, 31 and dashboard_section_header.dart:32 hard-code `AppColors.surface`, `AppColors.line`, `AppColors.ink100`. Their text uses AppType defaults, which do flip. In dark the Dashboard shows white cards with #E8EFF7 figures and titles on them: 1.16:1 (dashboard_kpi_card.dart:78, dashboard_section_header.dart:44). The content placed inside DashboardPanel by admin_dashboard_home.dart uses `cc.*` and has the same problem.
4. **Navy fill + hard-coded white.** In dark `cc.ink800` is #E8EFF7, so these become white on near-white (1.16:1): ConsoleSelectCard selected state (admin_ui.dart:859, 878, 894, 908); quotation type chips (admin_quotation_builder.dart:3302, 3309-3310); the wizard's current-step number (quotation_new_flow.dart:576-584; admin_quotation_builder.dart:3540-3556); the edit icon tile on the quotation list (admin_quotation_list.dart:708-711); the service icon tile in the new-quotation dialog (quotation_new_flow.dart:263-266); the "NET TOTAL (PKR)" band, a `cc.ink800 → cc.ink500` gradient with white figures (admin_quotation_builder.dart:2335-2365), where the most important number on the step is white on #E8EFF7 to #93CBF8.
5. **`cc` ramp colours on a fixed navy ground.** The dashboard hero keeps a fixed navy gradient (admin_dashboard_home.dart:154-163) but colours the user's first name with `cc.gold200` (line 221) and the role line with `cc.gold300` (196, 205). In dark those are #204B78 and #2E67A2: 1.66:1 and 2.55:1 on the navy.
6. **Literal light boxes** (see §1.4): the template preview box #F2F6FA with palette-following text (admin_wa_vendor_templates.dart:200-209).
7. **Top bar shadow** is an inline light-tinted literal (admin_topbar.dart:93-99); harmless, but not a token.

**Which screens honour it.** By colour reads alone, every section screen is `cc`-based. Of the 72 non-PDF console files only 11 read AppColors directly: admin_screen (33), admin_sidebar (11), the four dashboard_*.dart (14 together), admin_dashboard_home (3), admin_finance (2), and one read each in admin_finance_saas, admin_hotel_desk, admin_settings and admin_topbar. So lists, forms and dialogs built from `cc` + AppType read correctly in dark: Leads, Booking CRM, Invoices, Group Tickets, Packages, Staff, Sheets, Logs, the finance module, the procurement desk. The screens that are visibly broken in dark are the Dashboard (points 3 and 5) and the Quotations flow (point 4), which are the two newest and most-used. Every screen changes control shape in dark (point 1).

**Test coverage.** One golden, test/goldens/console-booking-dark.png (test/golden_console_test.dart:305-314), covers the Booking CRM list. Goldens are tagged and excluded from CI (.github/workflows/deploy.yml:93-96). check_contrast.mjs proves the palette, not the components.

**For the plan.** Dark mode is not a hard constraint and not on the KEEP list. Either scope it out of v2 (remove the toggle, keep `cc` as the indirection) or make it a first-class requirement: build dark from the console theme, forbid `Colors.white` and `AppColors.*` in console widgets, and add `onFill` tokens.

---

## 7. "Byte-locked": what it means and what breaks

The phrase appears once, in admin_tokens.dart:5-6 ("it does not modify the shared brand files (`tokens.dart`, `typography.dart` — both byte-locked)"). tokens.dart itself says "BRAND-LOCKED (owner directive, 2026-07-03)" about ink800, ink500 and the fonts (tokens.dart:13-16), and assets/google_fonts/README.md:3 says typography.dart is "brand-locked to Montserrat for display and Nunito for body".

There is no checksum. `grep -rn -i "sha256\|sha1\|md5\|byte-lock"` over tool/, test/ and .github/ finds no hash of either file. Both files were last changed by commit e1c5d53 ("A dark console, and the theme polish under it", #215), so they are edited when there is a reason.

What actually holds them in place:

| Mechanism | What it pins | Cite |
|---|---|---|
| test/console_theme_test.dart, run in CI by `flutter test --exclude-tags golden` | exact values: site button vertical padding 38, console 20; field padding 36 / 20; card radius = AppRadius.lg / md; AppType.h2 = 32, h3 = 18, h2Page = 24; dialog radius and title 18; tab indicator = gold600, tab label = ink800; snackbar ground = ink800, floating; list tile dense; card and divider borders = lineStrong (console) and line (site); `AppColors.line` = #C9D7E9; `AppMotion.ambient` false, fast/base = 1ms, `ui` true, uiFast < 160, uiBase < 240; AppSpace xxs 2, xs2 6, sm2 10, smd 12; AppRadius.xs 8; bodyDense 11.5; labelSmall 9, w700, tracking > 0.5; ink800 #102748, ink950 #05101F, ink500 #004577, paper #F2F6FC; gold700 #0052A6, gold600 #0063BE, gold500 #0E7BDA, gold400 #3D99EC; console primary = site primary; console body family = site body family | lines 44-198 |
| tool/build/check_contrast.mjs, run in CI | reads tokens.dart by regex: needs `abstract final class <Name> {` … `\n}` (line 39) and `static const <name> = Color(0x…)` or `static const <name> = <other>;` (lines 51-60). Renaming or removing any of textPrimary, textSecondary, textTertiary, gold700, gold600, ink500, ink400, ink300, success, error, warning, lineStrong, navGroup, navItem, navIcon, navSelected, ink800, or any of the 28 ConsoleDark names it lists, throws "token … not found". Changing a value fails if a ratio drops under 4.5 or 3.0 | lines 23-63, 67-137, 221-254 |
| tool/build/check_motion.mjs, run in CI | public files with a looping animation must contain the literal `AppMotion.reduced(` | lines 31-37 |
| tool/build/check_density.mjs, run in CI | regexes on the names `AppSpace.lg/xl/xxl` and `AppType.h2()` | lines 62, 80 |
| Golden PNGs (local only) | test/goldens: console-booking-list, -dark, -peek; phase1-builder-step7, -list-rows, -list-skeleton, -pdf-actions-panel, -vouchers-tab. Any token change re-renders them. test/admin_redesign_golden_test.dart also names nine `redesign-*.png` files (lines 124-269) that are not in test/goldens | — |
| Shared use | tokens.dart and typography.dart are imported by 52 and 56 console files and by every remaining public Flutter screen; `AppTheme.light` is still the MaterialApp theme (lib/main.dart:109). `ConsolePalette.light` is a `const` alias of AppColors (console_palette.dart:135-167), so a value change moves the site and the console together | — |
| tool/audit/README.md:215-219 | documents planting a contrast violation in tokens.dart as the way to prove the guard works | — |

Practical reading for v2: adding new tokens or new styles to these files, or in a new console-only file, breaks nothing. Changing an existing value or name has a known, finite blast radius listed above; the tests would have to change in the same commit and the public pages would move too. The PDF themes do not read these files (quotation/document/document_pdf_theme.dart has its own colours), so the document designs are not coupled to console tokens.

---

## 8. Inconsistencies, ranked

Ranked by how much each would confuse staff today or slow the redesign. "Staff" = what a travel agent trips over; "Build" = what slows the work.

1. **No shared form field and almost no inline validation** (Staff, Build). 253 text fields, 66 dropdowns, 5 `errorText:`, 11 `validator:`. Errors arrive as a snackbar after Save, often as `Failed: <exception>` (admin_ui.dart:769) or "A connection problem, not lost data. <exception>" (admin_ui.dart:374); 43 of the 150 snackbars print exception text. The redesign's "inline validation with human-readable messages" has nothing to stand on.
2. **Silent success** (Staff). `runGuarded` shows nothing after a successful write unless the caller adds a message; 17 of 40 call sites do not. Outside `runGuarded`, success and neutral messages are the same navy bar (116 of 150 snackbars); one is green. "Immediate feedback after every action" needs a toast component with variants.
3. **Four table grammars, and the good one is on 6 screens** (Staff, Build). AppTable vs finance `_ReportTable` vs DataTable vs card lists. Search, sort, export and paging exist on Leads, Invoices, Booking CRM, Procurement, Quotations and Bookings/Vouchers, and nowhere in the 17 accounting sections.
4. **Type is too small where staff read most** (Staff). Status pills at 8.5px, table headers and counts at 9px, table cells at 11.5px, while a confirmation dialog body is 16.5px and typed field text is 16.5px with 1.75 leading. 61 literal sizes are under 11px.
5. **Three KPI cards, three panels, three empty states** (Staff, Build). §5.4, §5.8. The Dashboard, Leads and Finance show "the same card" at three sizes with three label sizes and two shadow weights.
6. **Page title is different on every family of screens** (Staff). SectionToolbar 24px on 17 screens; hand-written 24, 22 or 19 on 11 more; nothing on the accounting screens; and the top bar repeats the name at 15px on all of them.
7. **Dark mode changes the shape of controls and breaks the Dashboard and Quotations** (Staff). §6. A staff member who presses the moon button gets differently shaped buttons and fields, white KPI cards with invisible figures, and an invisible NET TOTAL.
8. **Borders: visible on controls, nearly invisible on containers and table rows** (Staff). lineStrong 3.31:1 vs line 1.46:1 (§4.4). Row separation in the main tables is 0.6px at 1.46:1.
9. **Status colour is still chosen at the call site** (Staff). `StatusTone` exists; most pills pass a raw colour. Two near-identical blues mean "waiting" and "working". Procurement and campaign screens have private pills with different padding, radius and tint. A third, unused mapping (`AdminColors.statusColors`) disagrees with both.
10. **Tab labels: three casings; tabs vs SegmentedButton for the same job** (Staff). §5.9.
11. **Destructive confirmation is inconsistent** (Staff). `confirmDialog` makes the confirm button red and labels it by action; AppTable's bulk confirm uses the default navy button (app_table.dart:715-717); 89 AlertDialogs are hand-built with their own button order and wording.
12. **19 dialog widths, no dialog shell** (Build, Staff). No shared header, close button, footer or phone behaviour; long forms in AlertDialogs on a 390px screen are 342px wide with 49px-high fields.
13. **Two search boxes and two filter styles** (Staff). ToolbarSearch (230px, radius 8, no clear, no debounce) vs AppTable search (260×38, radius 12, clear, debounce). FilterDropdown repeats its label inside every option ("Status: All").
14. **Shadow tiers are defined and not followed** (Build). AdminPanel and StatCard use the marketing `rest` shadow; tables and the newer dashboard cards use e1.
15. **Radii disagree inside one toolbar** (Staff, minor). Themed buttons and fields 8; AppTable's controls and FilterDropdown 12; cards 16.
16. **Money and dates** (Staff). The shared `rs`/`dayOf`/`momentOf` formatters are used in a handful of files; tabular figures in 7 files. Columns of money outside AppTable do not align.
17. **Primary button has no visible keyboard focus** (Staff with keyboards). 2px ink800 border on an ink800 fill (app_theme.dart:194-197). Needs a browser check.
18. **Breakpoints are ad hoc** (Build). Ten literal widths; the rail switches at 980, the top bar at 760, the toolbar at 640, the quick view at 1180; two classes named `AdminBreakpoints`.
19. **Dead and duplicate code presents as a second design system** (Build). admin_tokens.dart (194 lines), AppMeter, MoneyText, ResponsivePage, AdminQuotationButton and the `kAdminNavItems` list in admin_nav_config.dart are unused in lib/; `AdminSpacing.md` ≠ `AppSpace.md`, `AdminRadius.md` ≠ `AppRadius.md`. Anyone reading the repo believes there are two live systems (the brief did).
20. **Motion tokens unused; `AppMotion.reduced` is a trap** (Build). §4.5.
21. **Token names lie** (Build). `gold*` is blue; `AppColors.info` is "gold700"; `eyebrow` is used as a generic small-caps label at five sizes.
22. **Unpinned Material tones** (Staff, minor). Switches, tonal buttons, segmented buttons, chips and date pickers take seed-generated colours no token names (§1.3); in dark they take Material's purple-grey baseline.
23. **The density guard is red** (Build). quotation_new_flow.dart:139 (§4.6).
24. **Hard-coded light literals** (Build, minor). 20-odd `Color(0x…)` in screens (§1.4), five of them the retired success green.

---

## 9. What design system v2 needs

### 9.1 Decisions the plan must take first

1. One interactive blue. By the numbers: #0063BE (5.95:1 on white, white on it 5.95:1) is the only brand-family blue that works for links, focus, selected states and small labels. Ice blue #0E7BDA (4.32:1) is safe for large display type (≥ 24px, or ≥ 18.66px bold), icons, charts, illustration and fills under navy text of 18px or more; not for body text, not under small white text. Navy #102748 stays text and primary-button fill; #004577 stays the brand gradient partner and a "figure that matters" colour.
2. Dark mode: in or out (§6).
3. Money face: Montserrat (`AppType.price`, live) or Nunito (`AdminType.money`, unused). Tabular figures either way.
4. Base text size for a dense console. The code already votes: 13 to 14px body, 12px secondary, 11 to 12px table cells, nothing under 11px.
5. Page-title rule: either the top bar carries the title and pages start with actions, or pages carry it and the top bar carries only the breadcrumb. Today both do.

### 9.2 Missing tokens

- **Semantic colour roles** (today: raw ramp steps at call sites): text.primary / secondary / muted / disabled / onFill / link; surface.page / card / raised / sunken / overlay; border.subtle / default / strong / focus; action.primary / hover / pressed / disabled, action.secondary, action.danger; selection.fill / border; per status (success, warning, danger, info, neutral, brand): fg, bg, border, solid, onSolid, with every fg-on-bg pair in the contrast guard. Hover, pressed, focus-ring, disabled and scrim colours do not exist as tokens today.
- **Full ColorScheme pin** for both brightnesses so Material widgets cannot introduce un-named colours (§1.3).
- **Type scale for an application**: page title 22 to 24, section title 16 to 18, card title 14 to 15, body 14, body-small 13, caption 12, label/overline 11 to 12 with modest tracking, table header 12, table cell 13, button 13 to 14, input 14, helper/error 12, badge 11, money (large, medium, cell) with tabular figures, numeric code style for references (quotation, booking and voucher numbers must stay unambiguous: tabular, no letter-spacing tricks; the number formats themselves are a hard constraint and are not touched). Explicit line height on every style. Floor of 11px.
- **Spacing**: the 4pt scale is fine (2, 4, 6, 8, 10, 12, 16, 24, 32, 48). Add named layout tokens: page gutter (desktop 24, phone 16), card padding (16 / 12), section gap, form row gap, toolbar gap, table cell padding, control heights (32 compact, 36 or 40 default, 44 touch).
- **Radius**: three steps are enough (6 or 8 control, 12 card, 16 dialog) + pill. Today 8, 12 and 16 are all used for controls.
- **Elevation**: keep e1/e2/e3, retire `rest` from the console, add a focus-ring token and a sticky-header shadow.
- **Border widths**: one hairline (1px) and one strong (1.5 to 2px focus); today 0.6, 0.8, 1, 1.2, 1.4, 1.5, 1.6, 2 all occur.
- **Motion**: durations 110 (hover, press), 160 (select, expand), 220 (dialog, drawer, toast); one standard curve, one emphasised curve; a reduced-motion helper that reads only `MediaQuery.disableAnimations` (not `AppMotion.reduced`).
- **Breakpoints**: one set, for example phone < 640, tablet 640 to 1023, desktop ≥ 1024, wide ≥ 1280, used by rail, top bar, toolbars, tables and dialogs alike. Note the three current switches (640, 760, 980, 1180) are baked into tests (test/app_table_widget_test.dart:443, 469; test/console_states_test.dart:121-127).
- **Z-order / layering** names (sticky header, drawer, dialog, toast, tooltip).
- **Icon sizes**: 16 (inline, the current mode: 143 uses), 18 or 20 (buttons, nav), 24 (empty states). Today 13 to 44 in 13 steps.
- **Density markers**: keep `// density: generous` working, or replace check_density's two regexes in the same change.

### 9.3 Missing components (build once, in one console-only library)

Priority A, needed by every screen: Button (primary, secondary, ghost, danger; sizes; loading; icon-only with required tooltip and 44px touch target on phones) · TextField, NumberField/MoneyField, DateField, Select (searchable), each with label, required mark, helper, inline error · FormSection and form-level error summary · Dialog shell (title, close, scroll body, sticky footer; full-screen below 640) and ConfirmDialog (danger variant, action-named button) · Toast (success, error, warning, info; optional action such as Undo; plain-language error with details behind a "Details" control) · PageHeader (title, count, one primary action, secondary actions in an overflow menu, filters row) · Tabs (one casing, scrollable, with counts) · StatusBadge driven only by tone (minimum 11px text) · EmptyState, ErrorState, Skeleton variants (table, form, cards, detail).

Priority B, for the data screens: DataTable v2 = today's AppTable features kept (search, sort, columns, bulk, export-what-you-see, pager, quick view, memory) plus built-in loading/error, sticky header, a row-action menu that keeps per-row Open / Edit / Download / Print / WhatsApp / Duplicate reachable (KEEP list), and a phone layout (card per row with the two or three key columns and the action menu) in place of sideways scroll · FilterBar (chips with clear-all, saved in the same per-session memory) · KpiCard and a KPI strip (one card; the quotation list KPI strip is a KEEP item and restyles onto it) · Card/Panel (one) · DetailList (label/value grid that stacks on phones) · Drawer/side sheet (the quick view generalised) · Stepper (for the popup-guided quotation flow, KEEP) · Validity indicator, autosave/"draft restored" banner and voucher picker as named components so the KEEP behaviours are restyled, not rebuilt (their logic lives in quotation/quotation_step_validity.dart, quotation_draft_store.dart, voucher_action.dart and stays as is) · Avatar · Breadcrumb · Inline alert/banner · Tooltip theme · Money and Date text widgets wrapping `rs`, `dayOf`, `momentOf`.

Priority C: command palette / global search, keyboard-shortcut hints, chart container, timeline/activity log, file-upload row.

### 9.4 Constraints every v2 component must respect

- Faces: Montserrat and Nunito only, weights 400 to 800, no italics, no monospace (none bundled). Any new character must exist in both faces (check_glyphs.mjs); use U+203A, never U+2192.
- Layout: no `Row` with a `Spacer` plus two or more intrinsic-width buttons and no Expanded/Flexible/Wrap (check_toolbars.mjs:63-81 counts FilledButton, OutlinedButton, TextButton, ElevatedButton, SegmentedButton, DropdownButton by name; a v2 `AppButton` wrapper would not be counted, so either keep "Button" detectable or extend the guard). No `Spacer`/`Expanded` directly in a dialog's `actions:` (check_dialog_actions.mjs).
- Contrast: every new foreground/background pair should be added to check_contrast.mjs, which today can only read tokens.dart. If v2 tokens live in a new file the guard needs a second input path, or the new tokens need to be declared in tokens.dart in the syntax it parses.
- Bundle: main.dart.js.br ≤ 1,050,000 bytes (check_bundle_size.mjs:30); the last recorded CI build was 1,014,180 (same file, line 21-22), so headroom was about 36 KB brotli as of that 18 Nov 2026 note (not re-measured here; no build was run). A component library adds code; retiring admin_tokens.dart, the unused helpers and the three duplicate KPI/panel/empty implementations gives some back. No new packages for UI (no icon packs, no animation libraries, no chart library without measuring).
- Tests: test/console_theme_test.dart pins the current theme values (§7). Changing `AppTheme.console` means updating that file in the same change. Golden files re-render.
- UI layer only; English only; PDF themes and the print-language gate (lib/core/utils/export/print_language.dart) untouched. Nothing in this audit's scope reads or writes POST /admin/gateway payloads.

### 9.5 Cheapest migration path from `cc` / AppType to one token set

Step 0, housekeeping (no visual change): delete or quarantine admin_tokens.dart and the unused AppMeter, MoneyText, ResponsivePage, AdminQuotationButton and `kAdminNavItems` (or mark them deprecated; check test/ first, AdminQuotationButton has a golden test); rename one of the two `AdminBreakpoints`; add the `// density: generous` marker or change the padding at quotation_new_flow.dart:139 so the guard is green.

Step 1, add the v2 token layer as aliases (no visual change). Keep `cc` as the resolution mechanism (it is context-free, already at 1,120 call sites, and already dark-capable). Add semantic getters on `ConsolePalette` next to `accent`/`accentStrong` (console_palette.dart:128-129 shows the pattern): `border => line`, `borderStrong => lineStrong`, `brand => ink800`, `link => gold600`, `fillSubtle => mist`, `fillAccent => gold100`, `onFill => onAccent`, status fg/bg pairs. Add console type styles as new functions in a console-only file that call `GoogleFonts` exactly as typography.dart does and default their colour through `cc`. Nothing existing is renamed, so tokens.dart and typography.dart keep their values and the pinned tests stay green.

What can be aliased one-to-one:
- Colours: every `cc.inkNNN` / `cc.goldNNN` read maps to a role by position (ink800 → text.primary or brand fill; ink500 → brand.secondary; gold600 → accent; gold700 → accent.strong; gold100 → fillAccent; mist → fillSubtle; line → border.subtle). The awkward ones are ink800 and ink500 used as *fills* under white content (the sites in §6 point 4); those need `onFill` instead of `Colors.white`, by hand.
- Spacing and radius: AppSpace and AppRadius already are the scale; only names would change. Not worth renaming.
- Shadows: `AppShadows.rest` → e1 in AdminPanel, StatCard, `_Kpi`, `_PanelCard` (4 edits).
- Type: `AppType.h2Page` → pageTitle; `h3` → sectionTitle; `labelSmall` → overline; `bodyDense` → tableCell. Alias, then change the alias's numbers once.

What must be rewritten (cannot be aliased):
- The 370 `fontSize:` overrides. Each is a local decision; they collapse to about ten roles but each call site has to be re-pointed. A script can do the unambiguous ones (`AppType.eyebrow(...).copyWith(fontSize: 8.5…` → badge style; `h3().copyWith(fontSize: 15)` → cardTitle).
- `AppTheme.console` and `consoleTheme`: set bodyLarge/bodyMedium/titleMedium/labelLarge for the console, pin the full ColorScheme, add snackbar variants, and build the dark theme from the console theme instead of `ThemeData.dark()`. This is one file each and fixes every raw Material widget at once, which is the largest visual gain per line changed. It also changes values that test/console_theme_test.dart pins.
- The components in §9.3. The existing kit can be upgraded in place for the ones with stable APIs: StatusPill (size and tone only), EmptyState, AdminPanel, SectionToolbar → PageHeader, AsyncSection (plain-language error, layout-aware skeleton), confirmDialog, runGuarded (always confirm success; humanise failure), FilterDropdown, ToolbarSearch (merge with AppTable's), AppTable (phone layout, sticky header). Because 16 shared components already sit behind 400-odd call sites (§5 counts), upgrading them in place restyles large parts of Leads, Booking CRM, Invoices, Packages, Staff, Sheets and Quotations with no screen edits.
- Screens that bypass the kit: the finance module (admin_finance.dart 3,652 lines, admin_finance_saas.dart 1,511, admin_journal, admin_reconcile, finance_statement) with its own KPI, panel, tile and report table; the procurement desk (admin_hotel_desk.dart 8,145 lines, 33 dialogs, private pills, 12 sub-11px sizes); admin_settings, admin_content_cms, admin_services_cms. These are per-screen work.
- The 250-odd text fields and 112 dialogs: mechanical but large. A shared field that accepts the same `InputDecoration` arguments lets most be moved by search-and-replace.

Suggested order: Step 0 → Step 1 → theme fix → upgrade the 16 existing shared components → new Priority A components → migrate screens by family, starting with the six AppTable screens (highest reuse), then quotations (KEEP list to honour), then finance and procurement (most bespoke).

---

## 10. Hard-constraint touchpoints found in this scope

- **Brand colours**: navy #102748 and blue #004577 are `AppColors.ink800` / `ink500` and are asserted by test/console_theme_test.dart:180-183. Ice blue #0E7BDA is `gold500`, asserted at line 189. Contrast limits for ice blue are in §2.2 and §9.1.
- **Fonts**: only the ten bundled TTFs; see §3.7. No italic, no monospace.
- **Guards**: glyphs, toolbars, dialog actions, contrast and motion pass on this tree; density fails (§4.6). check_toolbars detects buttons by Material class name (§9.4). check_contrast reads tokens.dart only (§2.1, §9.4). check_motion exempts the console (§4.5).
- **Bundle**: about 36 KB brotli of headroom at the last recorded build, 18 Nov 2026 (§9.4).
- **KEEP items that sit on shared components**: the quotation list KPI strip is four `StatCard`s (admin_quotation_list.dart:644-666); the list skeleton is `ConsoleTableSkeleton`; the "Voucher scope" selector (admin_quotation_bookings.dart:587-593) and the builder's selectors are `ConsoleSelectCard`; the list and bookings tables are `AppTable` with `rowActions`. Restyling these four components restyles the KEEP items; these components are referenced by test/quotation_console_phase1_test.dart, test/console_states_test.dart, test/app_table_widget_test.dart and test/golden_console_test.dart, so renaming them or changing their keys (`console-skeleton`, `console-table-skeleton`) means updating those tests.
- **Formatters**: `rs`, `rsBare`, `dayOf`, `momentOf` in admin_ui.dart are display-only helpers. They are not the numbering or pricing code; document strings and PDF formatting live separately under quotation/document/ and lib/core/utils/export/.
- **Not touched by anything above**: POST /admin/gateway actions and payloads, numbering formats, voucher money rules, error codes, PDF themes, the print-language gate, server/, firestore.rules, tool/seo, public routes, the staff Android app.
