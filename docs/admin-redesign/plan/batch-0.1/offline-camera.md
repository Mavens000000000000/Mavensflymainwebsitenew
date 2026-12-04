# Batch 0.1 study: the offline camera (Route A)

Read-only study, 4 December 2026, branch `claude/homepage-travel-redesign-lceb3b` (HEAD moved from 7247603 to 4ddf951 while I read; nothing I cite changed). Nothing was edited, built, run or rendered. No `flutter` command was run. Every timing and size below is an estimate from existing logs and files, and says so.

Paths: `lib/features/admin/` is shortened to `admin/`. "bl_test.log" is the baseline test log at `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/bl_test.log` (BL run of 3 Dec).

---

## 0. Answers in brief

1. **"3 states" are content states, not themes.** GR defines the 222 as "37 sections x 2 widths x at least 3 states (empty, loading or error, populated) = 222 images minimum per set, **before dialogs and dark mode**" (GR-guardrails-tests-screenshots.md:552). D3 and PLAN say that without D3-Q2 only "empty, loading and error" could be photographed (D3-screens-and-batches.md:1819; PLAN.md:2091). Light and dark is a separate axis (D3:937, PLAN:1208). Reduced motion is a third, smaller axis that only PLAN adds: "plus one 390 px picture per screen with reduced motion emulated" (PLAN:1208, PLAN:185). D3-Q2 is now (a) (console-decisions.json:14-19), so the three are empty, loading-or-error and populated; loading and error are both free to take, so take both.
2. **37 sections**: table in section 2. One demo identity with `department: Department.superAdmin` passes every gate. Settings throws offline in every state. Finance Dashboard throws offline in its empty state unless one more provider is overridden (new finding). Quotations shows only its error state inside the real shell.
3. **Rendering recipe**: section 3. Two GR corrections. Production wraps the console in `AppTheme.console`, not `AppTheme.light`. Dark mode must be switched on after mounting, not before.
4. **Loading and error**: section 4. Use `overrideWithValue(AsyncValue.loading()/AsyncValue.error(...))` and `ProviderScope(retry: (_, _) => null)`. GR's `Stream.error(...)` recipe would photograph the skeleton instead of the error, because Riverpod 3.3.2 retries errors automatically (new finding).
5. **Fixtures**: about 27 typed models plus about 10 settings maps (GR's list of 23 misses several). They belong in batch 0.1, as a second commit after the camera; reasons in section 5.
6. **Time and count**: about 1 to 2 s per picture. The minimum Route A set is 468 pictures (about 10 to 16 min). With populated pictures it is 612 (about 13 to 21 min). That is about 30 to 55 MB of PNGs per full set. Section 6.

---

## 1. What "3 states" means (question 1)

| Source | Words | Reading |
|---|---|---|
| GR:552 | "37 sections x 2 widths x at least 3 states (empty, loading or error, populated) = 222 images minimum per set, before dialogs and dark mode" | 3 content states; dark mode is extra |
| GR:540-550 | state table: empty, loading, error: no access, error: connection, populated, primary dialog open, department view | 5 content states plus 2 extras are on offer |
| D3:1028 / PLAN:1267 | "at least 222 images: 37 sections x 2 widths x 3 states" | same number, no definition |
| D3:1030 | "Populated pictures wait for the sample-data convention (D3-Q2)" | populated was the gated one |
| D3:1819, PLAN:2091 | without D3-Q2: "only empty, loading and error states are photographed" | fallback 3 = empty, loading, error |
| console-decisions.json:14-19 | D3-Q2 "(a) Yes" (3 Dec) | populated allowed, SAMPLE-marked, `tool/shots` only |
| D3:937, PLAN:1208 | check 8: "1440x900 and 390x844, light and dark" | light and dark doubles every picture |
| PLAN:1208, PLAN:185 | "plus one 390 px picture per screen with reduced motion emulated" | +1 picture per screen (PLAN only; D3 §2.0 does not have it; PLAN:2188 says it was added deliberately) |

Wording to check: D3-Q2's text says "after" pictures (console-decisions.json:16). A before/after pair of a filled screen needs the same sample data on both sides. PLAN:2091's option (b) ("only empty, loading and error states are photographed") implies that option (a) covers populated pictures in both sets. I read it that way. It is listed under open questions.

**Minimum per set**: 37 x 2 widths x 3 states x 2 themes = 444, plus 37 reduced-motion pictures = 481. Settings cannot be drawn by Route A (section 2, row 37), so Route A gives 432 + 36 = 468 and the rest comes from Route C.

---

## 2. The 37 sections (question 2)

Live order comes from `allSections` (admin/admin_dashboard.dart:477-483: Dashboard, then the Quotations insert, then `_sections.skip(1)`). The gates are in `_sections` (admin_dashboard.dart:115-251). `kAdminNavItems` (admin/widgets/admin_nav_config.dart:72-301) is **not** the live order: it puts Quotations last in OPERATIONS (:146-153), while the live rail has it second. The only users of `kAdminNavItems` are the golden test (test/admin_redesign_golden_test.dart:113,131) and `kAdminNavGroups` in the sidebar (admin_sidebar.dart:105). The camera should read the live list from the pumped rail (`tester.widget<AdminSidebar>(find.byType(AdminSidebar)).items`; `items` is public) and fail loudly if its own table disagrees.

**Identity.** Use `StaffMember(email: 'demo@example.invalid', name: 'Demo User', department: Department.superAdmin)` (the demo identity at test/admin_redesign_golden_test.dart:32-37). `enabled` defaults to true (data/models/cms_models.dart:149). A super admin passes every gate:
- `_perm` goes through `staffCan`, which returns true for superAdmin (data/models/permissions.dart:458-460).
- `_superOnly` (admin_dashboard.dart:87), `_serviceDepts` (:91-92), `_visaDept` (:97-98), `_userAdmins` (:104-105), `_accountsDept` (:111-112) and `_any` (:79) all pass.
- `finPermsProvider` gives superAdmin `admin: true` (admin/admin_providers.dart:111-113).
- Tax & Charges and Document Branding show real content only to the superAdmin *department* (admin/admin_finance_saas.dart:657-661, 922-926). So `role: 'systemAdmin'` in another department is not enough.

Do **not** copy the drawer test's identity (`ceo@mavensflytravel.com`, test/admin_menu_drawer_test.dart:31-36). It is a real-looking address, and it would show in the rail's identity card and the account chip.

Override `staffSelfProvider` with `overrideWithValue(const AsyncValue.data(demo))`, not `Stream.value`. With a stream, the first frame is the "Checking your access…" spinner (admin_dashboard.dart:374-390).

Legend for the "Offline empty" column: *proven* means an existing test builds it; *deduced* means it follows from the `FirebaseBootstrap.initialized` gates, not run. "Flattens" means the section reads `.value ?? const []` or similar, so its loading and error states look exactly like empty. The pictures will show that, which is evidence for the redesign.

| # | Sidebar label | Widget, file:line | Gate (admin_dashboard.dart) | What drives loading/error ("Could not load <what>") | Offline empty (Route A) | Extra needs |
|---|---|---|---|---|---|---|
| 1 | Dashboard | `AdminDashboardHome`, admin/admin_dashboard_home.dart:25 | `_any` :116-118 | `leadsProvider` → 'your dashboard' (admin_dashboard_home.dart:43-46) | empty, **proven** at 960x700 (test/admin_menu_drawer_test.dart:38-78) | greeting depends on the hour (:123-126) |
| 2 | Quotations | `AdminQuotationModule`, admin/widgets/admin_quotation_button.dart:30 | `_any`, inserted at :477-483 | no provider; `QuotationAdapter`, `LiveQuotationAdapter()` by default (admin_quotation_button.dart:31-35; const, quotation_adapter.dart:1170-1189) | in the shell: **error only** ("Could not load quotations", GR:431) | empty, loading and populated need a fake adapter in a composed frame (section 3.8); loading uses a Completer gate (test/phase1_goldens_test.dart:217-226); the table skeleton appears after 200 ms (admin/widgets/admin_ui.dart:476,499) |
| 3 | Leads & CRM | `AdminLeadsSection`, admin/admin_leads.dart:56 | `_perm('crm.view')` :119-121 | `leadsProvider` → 'the leads' (:265-268) | empty (deduced) | |
| 4 | CRM Insights | `AdminCrmInsights`, admin/admin_crm_insights.dart:23 | `_perm('crm.insights')` :122-124 | `leadsProvider` → 'the CRM insights' (:31-34) | empty | |
| 5 | Booking CRM | `AdminBookingCrmSection`, admin/admin_booking_crm.dart:216 | `_perm('bookings.view')` :128-130 | `confirmedBookingsProvider` → 'the booking list' (:236-239) | empty | |
| 6 | Marketing Pages | `AdminMarketingSection`, admin/admin_marketing.dart:65 | `_perm('marketing.view')` :131-135 | `marketingPagesProvider` → 'the campaign list' (:99-102) | empty | never open the routing panel (ungated stream, GR:465) |
| 7 | Google Sheets | `AdminSheetsSection`, admin/admin_sheets.dart:26 | `_perm('sheets.view')` :136-147 | `sheetConnectionsProvider` → 'the connected sheets' (:200-203) | empty | `initState` starts a 5-minute `Timer.periodic` auto-sync (:57-61), cancelled on dispose; never pump 5 fake minutes |
| 8 | Invoices & Receipts | `AdminInvoicesSection`, admin/admin_invoices.dart:51 | `_perm('invoices.view')` :148-150 | `invoicesProvider` → 'the invoices' (:110-113) | empty | |
| 9 | Packages & Services | `AdminPackagesSection`, admin/admin_packages.dart:40 | `_perm('packages.view')` :151-153 | `adminPackagesProvider` → 'the packages' (:63-66) | empty | |
| 10 | Group Tickets | `AdminGroupTicketsSection`, admin/admin_group_tickets.dart:36 | `_perm('groupTickets.view')` :154-156 | `groupTicketsProvider` → 'the group tickets' (:57-60) | empty | |
| 11 | Services & Rates | `AdminServicesCms`, admin/admin_services_cms.dart:18 | `_serviceDepts` :157-159 | flattens: three lists read `.value ?? const []` (:33-37) | empty | |
| 12 | Visas | `AdminVisasScreen`, admin/admin_visas.dart:17 | `_visaDept` :160-162 | `visaProductsProvider` → 'the visa list' (:27-30) | **not empty**: offline it shows the built-in country list (data/cms_providers.dart:103-118) | GR:471 says "empty" |
| 13 | Procurement Desk | `AdminHotelDesk`, admin/admin_hotel_desk.dart:474 | `_perm('procurement.view')` :163-165 | `hotelRequestsProvider` → 'the desk queue' (:2122-2125) | empty | sub-dialogs are Route C (GR:472) |
| 14 | Finance Dashboard | `FinanceDashboardScreen`, admin/admin_finance.dart:41 | `_accountsDept` :167-169 | `finTxnsProvider` → 'the finance dashboard' (:223-226) | **throws** if `finAccountsProvider` is empty: `build` schedules `Future.microtask(seedDefaultAccounts)` (:53-58), an **ungated write** (data/finance_providers.dart:544-556) | override `finAccountsProvider` with the app's own default chart `kDefaultAccounts` (finance_providers.dart:387, 26 accounts), so the empty state is "fresh books"; loading and error are safe (`hasValue` is false) |
| 15 | Chart of Accounts | `ChartOfAccountsScreen` :92 → `_AccountsTab` :2780 | `_accountsDept` :170-172 | `finTxnsProvider` → 'the chart of accounts' (:2789-2792) | empty | |
| 16 | Journal Entry | `JournalEntryScreen`, admin/admin_journal.dart:33 | :173-175 | flattens: `finAccountsProvider` `.value ?? const []` (:170) | empty form | |
| 17 | Bank Reconciliation | `BankReconcileScreen`, admin/admin_reconcile.dart:20 | :176-178 | flattens (:43-46) | empty | |
| 18 | Customers | `FinPartiesScreen(type: 'customer')` :76 → `_PartiesTab` :1492 | :184-186 | `finTxnsProvider` → 'the party ledgers' (:1513-1516) | empty | |
| 19 | Vendors | `FinPartiesScreen(type: 'vendor')` :76 | :187-189 | same as 18 | empty | |
| 20 | Statements | `PartyStatementsScreen`, admin/finance_statement.dart:23 | :190-192 | `finTxnsProvider` → 'party statements' (:109-112) | empty | |
| 21 | Posting Center | `PostingCenterScreen`, admin/admin_finance_saas.dart:59 | :193-195 | none (`finPermsProvider` only, :64) | static | |
| 22 | Vouchers | `VouchersScreen` :66 → `_VouchersTab` :418 | :201-203 | `finTxnsProvider` → 'the voucher register' (:445-448) | empty | |
| 23 | Bank & Cash | `BankCashScreen`, admin/admin_finance.dart:108 | :204-206 | `finTxnsProvider` → 'bank & cash' (:118-121) | empty | |
| 24 | File Costing | `FileCostingScreen` :85 → `_FilesTab` :2091 | :207-209 | flattens: `bookingFilesProvider` (:2346) | empty | |
| 25 | Service Costing | `ServiceCostingScreen`, admin_finance_saas.dart:264 | :210-212 | flattens (:281-283) | empty | |
| 26 | Reports & Statements | `FinanceReportsScreen` :99 → `_ReportsTab` :3067 | :213-215 | none (static report tiles, :3072-3095) | static | |
| 27 | Tax & Charges | `TaxChargesScreen`, admin_finance_saas.dart:631 | :216-218 | flattens: `pricingSettingsProvider` `.value` (:663) | defaults | superAdmin department only (:657-661) |
| 28 | Document Branding | `DocBrandingScreen`, admin_finance_saas.dart:878 | :219-221 | flattens: `docSettingsProvider` (:928) | defaults | superAdmin only (:922-926) |
| 29 | Finance Users | `FinanceUsersScreen`, admin_finance_saas.dart:1275 | :222-224 | flattens (:1282-1283) | empty | |
| 30 | Website Content | `AdminContentCms`, admin/admin_content_cms.dart:17 (first tab: Reviews) | `_perm('content.edit')` :230-231 | `reviewsProvider` → 'the reviews list' (:295-297, :442-443) | empty | |
| 31 | User Management | `AdminStaffSection`, admin/admin_staff.dart:64 | `_userAdmins` :232-233 | `staffListProvider` → 'the staff list' (:81-84) | empty | |
| 32 | WhatsApp Templates | `AdminWhatsAppTemplates`, admin/admin_whatsapp_templates.dart:20 | `_superOnly` :234-236 | loading shows a bare `CircularProgressIndicator` (:90-94); an error falls through to defaults | defaults | |
| 33 | Vendor WA Templates | `AdminVendorWaTemplates`, admin/admin_wa_vendor_templates.dart:68 | `_perm('procurement.manage')` :237-239 | `vendorWaTemplatesProvider` → 'the WhatsApp templates' (:496-499) | empty | |
| 34 | Twilio / WhatsApp Setup | `AdminTwilioSetup`, admin/admin_twilio.dart:23 | `_superOnly` :240-242 | flattens: `notificationSettingsProvider` (:175) | defaults | |
| 35 | Email & AI Setup | `AdminEmailAiSetup`, admin/admin_email_ai.dart:28 | `_superOnly` :243-245 | flattens (:201) | defaults; the health card shows a failed check | `initState` sends `http.get('$kApiBase/healthz')` to the **live API** (:51-55, :69-84; data/api_base.dart:12-15). In `flutter test` the binding's mock HttpClient answers 400 and nothing leaves the machine (section 7). GR:494 lists only the action-time call |
| 36 | System Logs | `AdminSystemLogs`, admin/admin_logs.dart:63 (first tab: EMAIL) | `_superOnly` :246-248 | `emailLogProvider` → 'the email log' (:200-203) | empty | |
| 37 | Settings | `AdminSettingsSection`, admin/admin_settings.dart:243 | `_superOnly` :249-250 | n/a | **throws in every state**: `_MarketingTrackingCard` is always mounted (:388) and its `initState` calls `FirebaseFirestore.instance` (:741-747); with no Firebase app that getter throws synchronously (cloud_firestore-6.7.1/lib/src/firestore.dart:27-31 → firebase_core_platform_interface-8.0.0/.../method_channel_firebase.dart:229) | Route C (D3-Q3 (a)) |

**Totals.**
- 24 sections show a real loading or error state: 1-10, 12-15, 18-20, 22, 23, 30-33, 36. Section 2 does this through its adapter; section 32 shows a spinner.
- 12 flatten loading and error to empty or defaults: 11, 16, 17, 21, 24-29, 34, 35.
- Settings (37) is not possible in Route A.
- Route A covers 36 sections. Finance Dashboard needs the extra `finAccountsProvider` override. Quotations needs the composed frame for every state except error.

**Shell surfaces beyond the 37** (for batches 8-12), with what each needs:
- Phone drawer open (390): tap `Icons.menu`.
- Collapsed rail (1440): `_CollapseToggle`.
- Notification centre: tap the bell. Empty copy is "Nothing yet — leads, bookings, …" (admin_dashboard.dart:674).
- "My notifications" sheet: also override `myNotifyPrefsProvider`. It is not gated and calls Firestore whenever a staff member is set (admin/admin_notify_matrix.dart:442-449).
- Lockout (admin_dashboard.dart:452 reads `FirebaseAuth.instance`) and the sign-in gate: Route C only.

---

## 3. Rendering recipe (question 3)

### 3.1 Root frame: copy production, not GR §4.6

Production wraps the console like this:
- `MaterialApp.router(theme: AppTheme.light, scaffoldMessengerKey: rootMessengerKey, locale: Locale(lang.name), supportedLocales: […], localizationsDelegates: [GlobalMaterial…, GlobalWidgets…, GlobalCupertino…])` (lib/main.dart:105-119);
- then `/admin` adds **`Theme(data: AppTheme.console, child: admin.AdminScreen())`** (lib/core/routing/app_router.dart:94-97).

The router's own comment says that without it the console wears "57px buttons, 62px fields, 24px card radius" (app_router.dart:88-92). GR's proposed frame is `MaterialApp(theme: AppTheme.light, … home: const AdminDashboard())` (GR:533-534). The golden test's frame is the same (test/admin_redesign_golden_test.dart:93-104; its comment "exactly what the app applies in production" is out of date). Both would photograph a console no staff member sees.

Frame to use:

```dart
ProviderScope(
  retry: (_, _) => null,                         // section 4.2
  overrides: [staffSelfProvider.overrideWithValue(const AsyncValue.data(kDemoStaff)), ...stateOverrides],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,                        // main.dart:109
    scaffoldMessengerKey: rootMessengerKey,       // core/utils/app_messenger.dart:11
    locale: const Locale('en'),
    supportedLocales: const [Locale('en')],
    localizationsDelegates: const [GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
    home: Theme(data: AppTheme.console, child: const AdminDashboard()),  // app_router.dart:94-97
  ),
)
```

- Pump `AdminDashboard` directly. **Never pump `AdminScreen`**: its `_Connecting.initState` runs `FirebaseBootstrap.retryUntilUp()` (admin/admin_screen.dart:71-77). That calls `Firebase.initializeApp` with the **live project's** options (lib/data/firebase/firebase_bootstrap.dart:25-32, 92-108).
- `AdminDashboard` applies its own `Theme(consoleTheme(cc, Theme.of(context)))` (admin_dashboard.dart:359-365). In light mode that returns its base unchanged, which is `AppTheme.console` (lib/core/design/console_palette.dart:255-256).

### 3.2 Fonts and icons

The rig lives under `tool/`, so `test/flutter_test_config.dart` does **not** apply to it. flutter_tools looks for the config only from the test file's folder upwards and stops at the folder that holds `pubspec.yaml` (flutter_tools/lib/src/test/test_config.dart:17-36). In its own `setUpAll` the rig must:

1. Set `GoogleFonts.config.allowRuntimeFetching = false` (campaign_shot_test.dart:83).
2. Register the 10 bundled TTFs (assets/google_fonts/) with `FontLoader` under `<Family>_<weight>` and under the bare family (campaign_shot_test.dart:47-68; golden_console_test.dart:226-253). google_fonts asks for `Montserrat_700`, not `Montserrat` (campaign_shot_test.dart:34-46).
3. Register **`Roboto` = Nunito-Regular.ttf** (campaign_shot_test.dart:69-76). Production does the same (pubspec.yaml:101-104). In dark mode the console theme is built from `ThemeData.dark()` (console_palette.dart:257), whose text theme asks for Roboto. Without this, every Material label in the dark pictures paints as test-font boxes. Do this instead of golden_console_test's `textTheme.apply(fontFamily: 'Nunito_400')` (:137-143), which changes the theme.
4. Load `MaterialIcons-Regular.otf` and **throw if it is missing**; today's tests skip it silently (golden_console_test.dart:273-285). Paths to try:
   - `$FLUTTER_ROOT/bin/cache/artifacts/material_fonts`. `bin/internal/shared.sh:197` exports `FLUTTER_ROOT`, and the test process inherits it (flutter_tools/lib/src/test/flutter_tester_device.dart:134-150, parent environment kept).
   - `$HOME/flutter-sdk/bin/…` (golden_console_test.dart:276-277).
   - `$HOME/flutter-sdk/flutter/bin/…` (phase1_goldens_test.dart:150).

   All three exist on this machine. There are two identical 3.50.1 SDK checkouts, `/root/flutter-sdk` and `/root/flutter-sdk/flutter`, both with framework ae9b586f34. `flutter` is not on PATH.
5. Prime google_fonts once: create the 10 styles and `await GoogleFonts.pendingFonts(faces)` (copy test/flutter_test_config.dart:77-105). This avoids the teardown race that file documents (:1-45), where a `fontsChange` arrives after the last pump.
6. Logo: `BrandLogo` falls back to `Image.asset('assets/images/logo.png')`, because `brandingProvider` is gated (lib/core/widgets/brand_logo.dart:20-49; admin_providers.dart:442-443). Precache it in `tester.runAsync(() => precacheImage(...))` in each test (admin_redesign_golden_test.dart:39-50). flutter_test does not clear the image cache between tests (no `imageCache` reset in flutter_test/lib/src/binding.dart). There is only one `logo.png` and no resolution variants.

### 3.3 Viewport

Use `tester.view`, never `setSurfaceSize` alone. `setSurfaceSize` alone leaves `MediaQuery` at 800 (test/responsive_overflow_test.dart:19-39). The setters are in flutter_test/lib/src/window.dart:1050, 1130, 1294.
- Desktop: `view.devicePixelRatio = 1.0; view.physicalSize = Size(1440, 900)`. Logical 1440x900, so the rail is inline (`width >= 980`, admin_dashboard.dart:488).
- Phone: `view.devicePixelRatio = 2.0; view.physicalSize = Size(780, 1688)`. Logical 390x844, so the rail becomes a `Drawer(width: 264)` (:530-532) and the top bar is narrow (`> 760`, admin/widgets/admin_topbar.dart:78).
- Always `addTearDown(tester.view.reset)`.

The output is then 1440x900 for desktop and 780x1688 for phone: about 1.3 megapixels each, and a crisp phone picture.

### 3.4 Light and dark

- `AdminDashboard.initState` calls `loadConsoleBrightness()` (admin_dashboard.dart:314). On the test VM, `readLocal` returns null (lib/core/storage/local_store_stub.dart), so the call **resets** `consoleBrightness` to false (console_palette.dart:221-228). GR's "`consoleBrightness.value = true`" (GR:520) only works if it is set **after** the first pump.
- The faithful path is to tap the top bar's toggle: `find.byTooltip('Switch to dark')` (admin_topbar.dart:193-201; present at both widths). It calls `setConsoleBrightness` (admin_dashboard.dart:563-564). `writeLocal` is a no-op stub on the VM, so nothing persists.
- Add `addTearDown(() => consoleBrightness.value = false)` (golden_console_test.dart:303-304). `AdminDashboard.dispose` also resets it (:329).
- Expect today's dark console to lose `AppTheme.console`'s density, because `consoleTheme` builds dark from `ThemeData.dark()` (console_palette.dart:255-313). That is the real "before" (batch 0.2 changelog, D3:955).

### 3.5 Reduced motion

```dart
tester.platformDispatcher.accessibilityFeaturesTestValue =
    const FakeAccessibilityFeatures(disableAnimations: true, reduceMotion: true);
addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
```

The APIs are at flutter_test/lib/src/window.dart:23-39 and 768-778. `MediaQuery.fromView` reads them (flutter/lib/src/widgets/media_query.dart:324-326).

The console's only reduced-motion branch today is the skeleton: `MediaQuery.maybeDisableAnimationsOf` makes it static (admin_ui.dart:422-423, 515-516). So take the reduced-motion picture in the **loading** state, at 390 px, light; otherwise it is identical to the normal picture. `ConsoleMotion.reduced` (PLAN:185) does not exist yet.

### 3.6 Pumping and navigation

- Never use `pumpAndSettle`. The skeleton repeats forever (admin_ui.dart:407-410), and WhatsApp Templates shows a spinner. Use a fixed schedule as campaign_shot_test.dart:155-159 and admin_menu_drawer_test.dart:74-78 do: for example `pump()`, then 1,100 ms in 50 ms steps. A fixed total also makes the skeleton's pulse land on the same frame in before and after (controller 1,100 ms, reverse repeat, opacity 0.45-0.80, admin_ui.dart:407-410, 456-457). The quotation table skeleton needs at least 200 ms (admin_ui.dart:476, 499).
- **Desktop**: the rail is a lazy `ListView` (admin/widgets/admin_sidebar.dart:81-87) of 44 px rows (:224). About 16 rows fit at 900 px, so most labels are not built yet.
  - Use `scrollUntilVisible(find.descendant(of: find.byType(AdminSidebar), matching: find.text(label)), 120, scrollable: <the rail's Scrollable>)`, then `tap`.
  - Scope every finder to `AdminSidebar`, because the top bar title repeats the label (admin_dashboard.dart:543).
  - Fallback: call the public `AdminSidebar.onSelect(i)`, which runs the dashboard's `_go(i)` (:513-519).
- **Phone**: tap `find.byIcon(Icons.menu)` (admin_topbar.dart:103-108), pump 400 ms, scroll inside the drawer's `AdminSidebar`, and tap the label. `onSelect` closes the drawer with `maybePop` (:518). Pump 400 ms before capture.

### 3.7 Writing PNGs (outside the golden mechanism)

- Use `captureImage(find.byType(MaterialApp).evaluate().single)`. It is exported by package:flutter_test (flutter_test.dart:65; implementation at _matchers_io.dart:26-35). It climbs to the nearest repaint boundary above the app, which is the RenderView. So it captures the **whole view at physical resolution, including dialogs and drawers**. Proof: golden_console's capture of `MaterialApp` at 1440x900 and 3x is 4320x2700 (docs/admin-redesign/screenshots/before/console-booking-list.png).
- Run `image.toByteData(format: png)` and `File.writeAsBytesSync` inside `tester.runAsync`, as flutter_test's own golden matcher does (_matchers_io.dart:99-108). Call `image.dispose()` afterwards.
- campaign_shot_test.dart:161-178 instead hunts the *first* `RenderRepaintBoundary` depth-first. That can be a route's page boundary, which would leave dialogs out. Do not copy that part.
- Do **not** use `matchesGoldenFile`:
  - without `--update-goldens` it compares and fails on a missing or changed file (the 9 failures in BL, docs/admin-redesign/audit/BL-baseline.md:17);
  - with it, it is golden-mechanism state, and the binding forbids changing `autoUpdateGoldenFiles` (flutter_test/lib/src/binding.dart:2096).

### 3.8 Quotations: composed frame (no seam allowed, D3-Q3 (a))

Inside the real shell, Quotations always gets `LiveQuotationAdapter()` (admin_dashboard.dart:479-480), so offline it shows only the error state. For empty, loading and populated, build a composed frame from the real public widgets:
- `AdminSidebar(items: <live items read from a pumped AdminDashboard>, selected: <Quotations' index>, …)`;
- `AdminTopBar(title: 'Quotations', group: 'OPERATIONS', …, onBack: () {})`; the real shell has Back enabled after one navigation;
- `Divider(height: 1)`;
- `Expanded(AdminQuotationModule(viewer: demo, adapter: ShotQuotationAdapter(...)))` (the constructor parameter, admin_quotation_button.dart:31-35);
- all wrapped in the same `ValueListenableBuilder` and `Theme(consoleTheme(...))` as admin_dashboard.dart:359-365.

The fake copies `_GoldenFake` (test/phase1_goldens_test.dart:35-94; 12 members). Its loading uses a `Completer` gate (:217-226).

Risk: this duplicates about 25 lines of the dashboard's private `_console`. Mitigation: the manifest marks these pictures "composed". The harness can also compare the chrome pixels of a composed picture with the in-shell Quotations error picture; they must match outside the content area.

### 3.9 Catching throws without hiding defects

flutter_test keeps one pending exception and turns several into "Multiple exceptions (N)…" (binding.dart:1785-1810; `takeException` at :1641-1646). Phone layouts overflow today: D3 has 48 rows marked "Today: breaks", though many of those are dialogs, not first screens. Overflows are reported during painting as FlutterErrors and would fail the shot. responsive_overflow_test.dart:41-58 explains why overflow assertions are unreliable.

In each shot:
- set `FlutterError.onError` to a collector, run the pumps, and restore it in `finally`;
- record "RenderFlex overflowed" errors in the manifest, but do not fail on them. The yellow and black stripes are debug-only markers that staff never see; say so in the pack;
- fail the shot on any other error;
- uncaught async errors, such as the Finance Dashboard seed, still fail the test through the zone. That is correct, because they are write attempts.

---

## 4. Forcing loading and error (question 4)

### 4.1 Overrides

For each "What drives" provider in the table:

| State | Override | What it shows |
|---|---|---|
| loading | `p.overrideWithValue(const AsyncValue.loading())` (riverpod-3.3.2: stream_provider.dart:20, future_provider.dart:19, provider.dart:114 for `leadsProvider`, which is a `Provider<AsyncValue<…>>`, admin_providers.dart:333) | `AsyncSection` → `_ConsoleSkeleton` keyed `ValueKey('console-skeleton')` (admin_ui.dart:360; pinned by test/console_states_test.dart:38-47) |
| error: connection | `p.overrideWithValue(AsyncValue.error(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable', message: '<Firestore's own text>'), StackTrace.empty))` | "Could not load <what>" + "A connection problem, not lost data. [cloud_firestore/unavailable] …" + **Try again** (admin_ui.dart:368-381) |
| error: no access | same with `code: 'permission-denied', message: 'Missing or insufficient permissions.'` | "…does not have access… Ask an admin to grant it under User Management." (admin_ui.dart:371-373; console_states_test.dart:49-65) |
| empty | no override; offline providers return empty (GR:446). Exception: Finance Dashboard (row 14) | |
| Quotations | fake adapter: `listGate` Completer (loading) / throw `FirebaseException` (error) / `rows = []` (empty) | |

`FirebaseException` can be built with no Firebase app (firebase_core_platform_interface-8.0.0/lib/src/firebase_exception.dart:19,30; its `toString` is `[plugin/code] message`, :69-70). With it the picture shows the exact words staff would see. GR's `Exception('unavailable')` would print "Exception: unavailable", which no staff member ever sees.

### 4.2 Riverpod 3.3.2 retries errors automatically (GR does not account for this)

- When a stream emits an `Exception`, the provider goes through `triggerRetry` (riverpod-3.3.2/lib/src/core/element.dart:275, 758-790).
- With the default retry (provider_container.dart:940-956: 10 retries, 200 ms doubling to 6.4 s, not for `Error` or `ProviderException`), the state becomes `AsyncLoading` that carries the error with `retrying: true`.
- `AsyncValue.when` treats that as reloading and returns `loading()` (async_value.dart:86, 97, 247-266).
- So GR's `Stream.error(...)` recipe (GR:545-547) would photograph **the skeleton**, roughly 38 s of fake time, before the error appears.

Two fixes, both harness-only:
1. use `overrideWithValue`, whose value providers have `retry: null` (override_with_value.dart:16);
2. pass `ProviderScope(retry: (_, _) => null)` (flutter_riverpod-3.3.2/lib/src/core/provider_scope.dart:79, 111-115).

Side observation, deduced from source and not run: the app's own `ProviderScope` sets no retry (lib/main.dart:96). In production a denied or failed Firestore stream may therefore show the skeleton for about 38 s before "Could not load …". Worth a check in Route C; it is outside this study.

### 4.3 Ways to run a state set

- **One test per picture.** Fresh `ProviderScope`, navigate, capture. Isolated and simple; the cost is one shell build per picture (section 6). Recommended.
- **One test per (state, width, theme) that walks all 36 sections.** All main providers are overridden at once. This is about 16 tests and faster, but one throw stops the walk. `finAccountsProvider` must then be non-empty for the whole walk, which changes the empty state of Chart of Accounts, Journal, Reconciliation and Bank & Cash to "fresh books".

---

## 5. Sample data (question 5)

### 5.1 Types needed for each section's first screen

Every type has a public const constructor; the counts are from a scan of the constructors. GR:554 lists 23 types; it **misses** `SheetConnection`, `CampaignRouting`, `Review`, the quotation rows (`QuotationRow`, `AdminBooking`, `MasterRow`) and `HotelProfile` (Hotels tab, admin_hotel_desk.dart:7864).

Typed models:
- `Lead` (cms_models.dart:920, 7 required, no fromMap)
- `ActivityEntry` (:1081)
- `StaffMember` (:144)
- `AppNotification` (data/notifications.dart:25)
- `ConfirmedBooking` (data/models/booking_crm.dart:710)
- `InvoiceDoc` (cms_models.dart:687)
- `MarketingPage` (data/models/marketing_page.dart:17)
- `CampaignRouting` (:329)
- `SheetConnection` (data/models/sheet_connection.dart:41)
- `TravelPackage` (data/models/travel_package.dart:47)
- `GroupTicket` (data/models/group_ticket.dart:87)
- `ServiceCategory` / `ServiceItem` / `RateOption` (cms_models.dart:266/306/346)
- `VisaCountry`: optional, the built-in list is already there
- `HotelRequest` (data/models/hotel_procurement.dart:57, 41 fields)
- `VendorQuote` (:326)
- `Vendor` (data/models/vendor.dart:27)
- `DeskMetrics` (features/procurement/desk_metrics.dart:17); derived from requests, or override as the drawer test does
- `FinTxn` / `FinAccount` / `Party` / `BookingFile` / `ServiceCost` / `FinanceUser` (data/models/finance_models.dart:236/43/112/557/396/462)
- `Review` (cms_models.dart:386)
- `QuotationRow` (admin/quotation/admin_quotation_list.dart:35) and `AdminBooking` (admin/quotation/admin_quotation_bookings.dart:31), through the fake adapter

That is about 27 typed models. On top come settings maps: payment, doc, pricing, site, hero, bot, notification, integration, WhatsApp templates, vendor template docs, the four log tails, and FX and margin defaults.

### 5.2 Rules (D3-Q2 (a) + GR:442)

- Names like "Sample Customer A…"; obviously round amounts; reference numbers in the real format but in a reserved range (`MFLY-UMR-2026-0001…` as the tests already use); phone numbers such as `0300-0000000`.
- No real names, phones, staff emails or production figures; credentials boxes left empty.
- A "SAMPLE DATA" caption on populated pictures only. Compose it **below** the captured frame with `dart:ui` after capture (for example 1440x900 becomes 1440x928), so the app's viewport and layout are untouched.
- Files under `tool/shots/` only, never imported by `lib/`.
- Hazards:
  - **Never** let sample leads trigger `sendFollowUpReminders`. It writes `followupNotified` and pushes notifications for every open lead whose follow-up is due (admin_providers.dart:918-952). It fires from the shell's `ref.listen(leadsProvider…)` on a *change* (admin_dashboard.dart:352-358). A constant `overrideWithValue` never changes, so it never fires; also give sample leads `followUpAt` null or in the future.
  - Do not override `finAccountsProvider` with an empty list (row 14).

### 5.3 Batch 0.1 or later?

**Batch 0.1, as a second commit (0.1b) after the camera (0.1a).** Reasons:
- (i) D3 said populated pictures wait only for D3-Q2 (D3:1030), and D3-Q2 was answered (a) on 3 December.
- (ii) The *before* set must show today's code; the design-system batches 0.2-0.4 change every screen (D3:955-957).
- (iii) S1 runs straight after 0.1 (PLAN:243, 1217). It repairs "quotation and booking lists cannot scroll past the first screen" (G04-P1, G04-P2; PLAN:1227). That defect shows only with more rows than one screen holds, so S1's before pictures need populated fixtures: about 40 `QuotationRow` and `AdminBooking` through the fake adapter, the cheapest fixtures there are.
- (iv) The 222 minimum is met without fixtures (empty, loading and error), so 0.1a can finish on its own.

---

## 6. Time and file count (question 6)

**Evidence.** The baseline full `flutter test` ran 1,331 tests in 4 min 10.6 s wall (user 3:40.9, sys 0:42.9) on this 4-core machine (bl_test.log:2178-2180). The log shows no interleaving between files: 81 files, never returning to an earlier one (checked with a script), so per-test timestamps are sequential. They have 1 s resolution.
- Full `AdminDashboard` shell at 960x700, a few pumps, drawer tap and a 300 ms pump: about 2 s (bl_test.log:1633-1635, 02:11 to 02:13).
- 5 widget renders at 1440x900, 1x, with golden comparison: about 4 s including `setUpAll` font loading (bl_test.log:580-599, 00:59 to 01:04).
- 3 renders at 4320x2700 (3x) with failure diff images: 12 s (bl_test.log:1981-2047).
- 9 mixed 3x renders: about 10 s (bl_test.log:622-915).

**Estimate for the camera, not measured.**
- About 1 to 1.5 s per 1440x900 at 1x picture: shell pump with real fonts, rail scroll and tap, about 1.1 s of fake-time pumps, capture and PNG.
- About 1.5 to 2 s per 390x844 at 2x picture (drawer open and close).
- Plus a one-off compile of a file that imports the whole console. Not measured; probably tens of seconds.
- One `flutter_tester` process, mostly one core busy for the whole run. Not CPU-light: run it only when the page-speed job is finished.

| Set | Pictures | Time (est.) | PNG size (est.) |
|---|---|---|---|
| 0.1a minimum Route A: 36 sections x {empty, loading, error-connection} x {1440, 390} x {light, dark} | 432 | | |
| + reduced motion (390, light, loading) | 36 | | |
| + shell extras (drawer open, collapsed rail, notification centre, x themes) | about 8 | | |
| **0.1a total** | **about 476** | **about 10-16 min** | **about 30-40 MB** |
| 0.1b + populated (36 x 2 x 2) | +144 → **about 620** | about 13-21 min | about 40-55 MB |
| optional + error-no-access for the 24 sections with a real error state (x2 x2) | +96 | | |
| Route C (other study): Settings + 7 surfaces x 2 widths x 2 themes | about 32-44 | | |

**Size basis.** Existing 1440x900 at 1x console PNGs are 21-93 KB (`docs/admin-redesign/screenshots/before/phase1-*.png`); 3x ones are 383-466 KB (`console-booking-*.png`). Rendering 1440 at 2x instead (GR:523) would roughly triple the 1440 half, to about 75 MB for 300 images: use 1x at 1440.

The repository pack is 32.9 MB today (`git count-objects -vH`). A full set adds about 40-55 MB. `docs/` is inside the Docker build context (Dockerfile:40 `COPY . .`; .dockerignore does not exclude it) but is not served (Dockerfile:243 serves only `build/web`). For later batches, photograph only screens in scope (PLAN:1208).

---

## 7. File layout and command

```
tool/shots/
  admin_console_shot_test.dart     entry (name fixed by PLAN:1208/D3:937); setUpAll (fonts, icons, google_fonts priming,
                                   optional deny-and-record HttpOverrides); builds one testWidgets per picture from the table
  admin/sections.dart              the 37 rows: nn, exact sidebar label, slug, route (A|C), per-state override builders,
                                   notes (flattens / composed / built-in list); checked against AdminSidebar.items at runtime
  admin/frame.dart                 production-faithful root (3.1) + composed Quotations frame (3.8)
  admin/camera.dart                viewport, brightness, reduced motion, navigation, fixed pump schedule, error collector,
                                   captureImage + PNG + caption band, sha256, manifest writer
  admin/fixtures.dart              SAMPLE data builders per model + settings maps (0.1b)
  admin/shot_quotation_adapter.dart  ShotQuotationAdapter implements QuotationAdapter (copy of _GoldenFake pattern)
  admin/demo_staff.dart            demo identity (+ optional department identity for a "reduced rail" picture)
```

Output: `docs/admin-redesign/screenshots/<set>/<WxH>-<light|dark>[-reduced-motion]/<nn>-<slug>--<state>.png`, for example `before/1440x900-light/03-leads-and-crm--empty.png`, plus `docs/admin-redesign/screenshots/<set>/manifest.json`. The manifest records, per picture:
- section, state, width, theme, route (A, or "composed" for Quotations);
- overrides used;
- sha256, and which other pictures have the same hash (this exposes states that "flatten");
- overflow errors recorded.

For the whole run it records the git commit, the Flutter version, and the run date and time. The date matters because the top bar shows the real date (admin_topbar.dart:82) and the Dashboard greets by hour (admin_dashboard_home.dart:123-126). `testWidgets` fakes timers, not `DateTime.now()`, so run before and after on the same day.

The default `SHOT_SET=scratch` writes to `build/shots/admin/`, which git ignores (.gitignore:33), so trial runs never dirty `docs/`. Leave the 17 legacy PNGs in `before/` as they are; GR:426-434 explains why they are unreliable.

Command (run from the repository root; `flutter` is not on PATH):

```
cd /home/user/Mavensflymainwebsitenew && \
/root/flutter-sdk/flutter/bin/flutter test tool/shots/admin_console_shot_test.dart \
  --no-pub \
  --dart-define=SHOT_SET=before \
  --dart-define=SHOT_COMMIT=$(git rev-parse --short HEAD) \
  -r expanded
# subset:   add  --plain-name '03-leads-and-crm'   (or --name '390x844-dark')
# fixtures: add  --dart-define=SHOT_FIXTURES=on    (0.1b)
```

`--no-pub` matters. BL records that `flutter pub get` on this SDK rewrites the tracked `pubspec.lock` and two Windows plugin files (BL-baseline.md:10, 44). `.dart_tool/package_config.json` already exists (3 Dec 15:16). Never pass `--update-goldens`.

---

## 8. What would change what staff see, and network safety (it must not)

Route A cannot reach anything live:
- No Firebase app exists in `flutter test`, so every `FirebaseFirestore.instance` and `FirebaseAuth.instance` throws synchronously (firestore.dart:27-31; method_channel_firebase.dart:229).
- `adminGateway` reads `FirebaseAuth.instance` before any HTTP (lib/data/admin_api.dart:29-33).
- Every `dart:io` HttpClient is replaced by flutter_test's mock, which answers 400 with "no network request will actually be made" (flutter_test/lib/src/_binding_io.dart:26-27, 75-101; installed at binding.dart:1191, 1296-1297). That covers the Email & AI health GET to https://api.mavensflytravel.com (admin_email_ai.dart:51-84). Optionally layer a deny-and-record `HttpOverrides` and list the attempts in the manifest.

Things that **would** break "nothing changes for staff", and so must not happen:
- Anything placed in `lib/`: fixtures, the fake adapter, or injection seams such as a quotation-adapter provider or `firestoreProvider`. D3-Q2 and D3-Q3 (a) forbid it, and it would enter the bundle.
- New dev dependencies, which change `pubspec.yaml` and the lock file.
- Edits to `test/flutter_test_config.dart`.
- A new `tool/flutter_test_config.dart`, which would also wrap `campaign_shot_test.dart`.
- Excluding `tool/` from `analysis_options.yaml`.
- Writing into `test/goldens/`.
- Pumping `AdminScreen` (section 3.1).

The camera is compiled by `flutter analyze`, because `analysis_options.yaml:16-21` excludes only build and platform folders. It therefore becomes a **compile-time pin**, as admin_redesign_golden_test.dart is (GR:373). Any batch that changes the constructors it uses (`AdminSidebar`, `AdminTopBar`, `AdminQuotationModule`, providers, models) must update it in the same commit. Keep it on public APIs only. The source guards scan `lib/` only (check_glyphs.mjs:22, check_motion.mjs:23, check_toolbars.mjs:37, check_density.mjs:36, check_dialog_actions.mjs:46), so sample-data text cannot trip them.

Route C hand-off, one line: block `api.mavensflytravel.com` and every non-emulator host in the browser, and give the build a dead `API_BASE`. The Email & AI screen calls `/healthz` as soon as it opens.

---

## 9. Corrections to GR §4.4-4.6 found here

1. Theme frame: production uses `AppTheme.console` over `AppTheme.light` (app_router.dart:94-97, main.dart:109), not `AppTheme.light` alone (GR:533).
2. Finance Dashboard empty state: it writes through `seedDefaultAccounts` (admin_finance.dart:53-58; finance_providers.dart:544-556) and throws offline. GR:473 says "none at build".
3. Error state: Riverpod 3 auto-retry turns `Stream.error` into a skeleton (section 4.2); use `overrideWithValue` and `retry: null`.
4. Email & AI calls the live `/healthz` when it opens (admin_email_ai.dart:51-55). GR:494 lists only the action-time call.
5. Visas offline is the built-in list, not empty (cms_providers.dart:103-118).
6. Dark mode must be switched on after mounting (console_palette.dart:221-228 resets it at mount).
7. A rig under `tool/` does not get `test/flutter_test_config.dart` (flutter_tools test_config.dart:17-36). GR:518 notes the fetching flag but not the font priming.
8. The live sidebar order is not `kAdminNavItems`. Quotations is second (admin_dashboard.dart:477-483 vs admin_nav_config.dart:146-153).
9. Phone-width overflow errors fail a shot unless collected (binding.dart:1785-1810).
10. The model list is about 27 types, not 23 (section 5.1).
11. Capture: copy flutter_test's `captureImage` of the whole view, not campaign_shot_test's first-boundary hunt, which can leave dialogs out (section 3.7).

Plan-text conflict, outside this study, recorded as asked:
- D3 §2.2 deletes AppMeter in 0.1 (D3:1028).
- PLAN keeps it until the batch that re-points test/golden_console_test.dart:124 (PLAN:1267).
- `:124` is `cell: (_, b) => AppMeter(b.done)`.
- PLAN is the approved document (PLAN.md:1-3), so keep AppMeter. The camera does not use it.

---

## 10. What I could not determine

- Whether 34 of the 36 Route A sections actually build without throwing. This is deduced from gates and from reading for build-time side effects. I grepped every `initState`, `addPostFrameCallback`, `Future.microtask`, `ref.listen`, `Timer.periodic` and `kApiBase` call site in `admin/`. Only Dashboard and the Quotations pieces are proven by existing tests.
- Real per-picture time, compile time and PNG sizes. All are estimates (section 6).
- How many phone first screens overflow today. D3's 48 "Today: breaks" rows include dialogs.
- Whether D3-Q2's "after" wording is meant to cover populated *before* pictures. I read it as yes (section 1).
- Whether Route C can force loading or error on Settings. If not, the literal "37 x 2 x 3" cannot be met for Settings; the total count is far above 222 in any case.
- Production's roughly 38 s skeleton before an error (section 4.2) is deduced from Riverpod source and was not observed.
- How closely `flutter_tester` text rasterisation matches CanvasKit for these fonts. GR:558 already flags small differences.
