# GX: Completeness check of the console inventory

Group GX, "Completeness check: screens the group audits missed". Data file: `GX-gaps.json` (validator prints `OK GX-gaps.json: 0 screens, 0 problems, 21 refuted`).

## In one paragraph

Nothing is missing. Every dialog the script flagged, all 37 sidebar sections, every tab inside them, the console's one web address and every Dart file under `lib/features/admin` already has an entry in the audit. The file that sits outside the groups, `admin_tokens.dart`, is covered by the design-system study DS1. It draws nothing on screen. So GX adds no screens and no problems. It records each "missing" suspicion with the entry that covers it. Three small points about screens that are already covered are noted at the end, for the plan. One tooling gap affects step 5: the aggregator does not read a file named `GX-…`, so INDEX.json does not list GX. This changes no count, because GX has no screens or problems (see "Step 5").

## What was checked, and how

| Check | Method | Result |
|---|---|---|
| 1. The 19 candidate dialogs, sheets and pickers | Opened the code at each line, found what it shows (title, builder class, the button that opens it), then looked it up in INDEX.json by file, builder line and title | 19 of 19 covered |
| 1b. A wider scan of my own | Every `showDialog`, `showModalBottomSheet`, `showDatePicker`, `showDateRangePicker`, `showTimePicker`, `PopupMenuButton<`, `MenuAnchor(` and `MaterialPageRoute(` in `lib/features/admin` (141 hits), matched against every `path:line` in INDEX.json, including line numbers quoted inside the text of screens, problems, must-keeps and backend calls, within 60 lines | Two not matched: `app_table.dart:704` (already a candidate) and `app_table.dart:580`, the "Columns" chooser. Both covered (see below) |
| 1c. Other kinds of overlay | grep for `showAdaptiveDialog`, `DialogRoute`, `OverlayEntry`, `showCupertino…`, `showSearch`, `Overlay.of`, `DropdownMenu<`, `Autocomplete` | 4 hits, all inside dialogs that are already in the inventory (voucher form party search `admin_finance.dart:979` = G10-S28; `admin_packages.dart:771`; `vendor_pipeline_dialogs.dart:114` and `:957` inside G07-S5 and G07-S6) |
| 2. Sidebar | The 37 entries in G01's `nav_gates`, compared with the code (`admin_dashboard.dart:115-251`, 36 `_Section(` entries, plus 'Quotations' added at `:479`) and with the landing screen in INDEX.json | 37 of 37 have a landing entry |
| 2b. Tabs inside sections | Every `TabBar` / `DefaultTabController` / `TabController` / view-switching `SegmentedButton` in `lib/features/admin` | Every tab has an entry |
| 2c. Console routes | `lib/core/routing/app_router.dart` | One console route, `/admin`. Its three states are covered |
| 3. Files | Every one of the 84 Dart files under `lib/features/admin` compared with `groups[].files` in INDEX.json | 83 in some group; `design/admin_tokens.dart` covered by DS1 |
| 3b. Files that draw UI but have no screen entry | Files with `Widget build(` or a dialog and zero screens whose `where` names them | Two: `widgets/admin_ui.dart` and `widgets/app_table.dart`. Both are shared kits, described in DS1, and their dialogs and panels are listed on the screens that use them |
| 3c. Code outside `lib/features/admin` that the console opens | Followed the console's own imports into `lib/`. Looked for files with dialogs or pickers | Three: `core/utils/export/import_preview.dart` (G13), `core/utils/export/print_language.dart` (G04), `features/procurement/new_request_dialog.dart` (G07). All three are in a group's file list |

## 1. The 19 candidates, item by item

| # | Candidate | What it shows (from the code) | Verdict |
|---:|---|---|---|
| 1 | `admin_finance.dart:1614` (showDialog) | `_PartyStatementDialog(party: p)`, opened by tapping a row on Customers or Vendors. The row subtitle ends 'tap for ledger & aging'. Its title is `'${party.name} — Ledger'` (`:2004`) | Covered by **G10-S13** "<party name> — Ledger" |
| 2 | `admin_finance.dart:2415` (showDialog) | `_FileDialog(existing: f)`, opened by tapping a file row on File Costing. Built at `:2533` | Covered by **G10-S16** "New Booking File / File <file no>" (its reached_from: "tapping a file row on File Costing") |
| 3 | `admin_hotel_desk.dart:1462` (showDialog) | The 'Diagnostics' dialog (title `:1482`) with the 'Copy report' button and the live check rows ('API server', 'Email channel', 'Sheet Gateway' …). This is the display step of `_showDiagnostics` (`:1080`) | Covered by **G05-S10** "Diagnostics" (cites `:1080`) |
| 4 | `admin_hotel_desk.dart:1850` (showDialog) | `title: const Text('Margins & currency')` (`:1884`), the body of `_editMargins` (`:1724`) | Covered by **G05-S12** "Margins & currency" |
| 5 | `admin_hotel_desk.dart:2483` (showDialog) | `_RequestDialog(requestId: r.id)` (class `:3849`), the `onOpen` of the REQUESTS table | Covered by **G05-S16** (request dialog) |
| 6 | `admin_hotel_desk.dart:3632` (showDialog) | `'${r.number} — complete submission'` (`:3644`), the body of `_showFullSubmission` (`:3566`) | Covered by **G05-S17** |
| 7 | `admin_hotel_desk.dart:5674` (showDialog) | `_VendorDialog()` from the 'Add vendor' button on the VENDORS tab (class `:6275`) | Covered by **G06-S18** "Add vendor / Edit vendor — {name}" (cites ':5673') |
| 8 | `admin_hotel_desk.dart:5780` (showDialog) | `_VendorDetailDialog` from the row icon with tooltip 'View details' (class `:6063`) | Covered by **G06-S16** (vendor details; cites ':5778') |
| 9 | `admin_hotel_desk.dart:5790` (showDialog) | `_VendorDialog(existing: v)` from the row icon with tooltip 'Edit' | Covered by **G06-S18** (cites ':5788') |
| 10 | `admin_marketing.dart:621` (showDialog) | `_CampaignEditor(existing: existing)` with `barrierDismissible: false`. The comment explains why: "this is a ~60-field editor, and one click on the dim background used to discard everything typed". Built at `:1093` | Covered by **G12-S23** "New campaign / Edit — <slug>" |
| 11 | `booking_detail.dart:1009` (showDatePicker) | The standard date picker, then a time picker (`:1020`). It sits behind the 15 px calendar icon of the start and end date rows (`_dateRow`, `:992`, used at `:915` and `:918`) inside the service dialog | Covered by **G08-S18** (service dialog). The icon is **G08-P43** (cites `:1007`). The dismissed time picker saving 00:00 is **G08-P55** |
| 12 | `booking_quick_add.dart:114` (showDialog) | `_QuickAddDialog`, 'Add booking' (built at `:211`), opened by `showNewBooking` once the `bookings.update` check passes | Covered by **G08-S20** "Add booking" |
| 13 | `vendor_pipeline_dialogs.dart:96` (showDialog) | `title: const Text('Services registry')` (`:100`), body of `showServiceRegistryDialog` (`:33`) | Covered by **G07-S5** |
| 14 | `vendor_pipeline_dialogs.dart:347` (showDialog) | `title: const Text('Vendor pipeline')` (`:351`), body of `showVendorPipelineDialog` (`:282`) | Covered by **G07-S3** |
| 15 | `vendor_pipeline_dialogs.dart:939` (showDialog) | `title: const Text('Vendor notification pipelines')` (`:943`), body of `showNotificationPipelinesDialog` (`:869`) | Covered by **G07-S6** |
| 16 | `quotation/quotation_new_flow.dart:489` (showDatePicker) | The standard date picker behind the 'Travel from' and 'Travel to' buttons ('Pick a date' until chosen). `_dateField`, used at `:370-371` in the second popup | Covered by **G03-S4** "Who is this quotation for?" (its purpose names "travel dates") and **G03-P18** (cites `:370`). See observation A below |
| 17 | `widgets/admin_ui.dart:720` (showDialog) | The shared `confirmDialog` (`:715-740`): message, 'Cancel', and a red confirm button labelled 'Delete' unless the caller names the action | Covered. The component is described in DS1 (its §5, "20 call sites in 16 files"). All 20 call sites have their own entry: G12-S17, G05-S20 / G06-S2, G10-S17, G13-S18, G13-S15, G14-S27, G13-S4, G13-S5, G11-S6, G11-S7, G13-S9, G13-S34, G07-S15, G11-S15, G11-S17, G12-S21, G07-S13, G14-S4, G14-S5, G08-S16 |
| 18 | `widgets/app_table.dart:704` (showDialog) | The shared table's bulk confirm: `'${a.label} ${chosen.length} row(s)?'` / 'This applies to every selected row, including any the current filter is not showing.' It appears only for a bulk action that is both `destructive` and `confirms` | Covered by DS1 (its line 544, which also notes the confirm button is navy, not red). **No staff member can see it today.** The only table with bulk actions is Leads & CRM (`admin_leads.dart:399`). Its one destructive action, 'Delete', sets `confirms: false` (`admin_leads.dart:599-608`) and uses its own dialog, G12-S9 "Delete N leads?". See observation B |
| 19 | `widgets/app_table.dart:985` (showModalBottomSheet) | The table's 'Quick view' as a bottom sheet (82% of the height) on windows narrower than 1180 px. At 1180 px and wider it is a side panel | Covered by **G05-S5** (its reached_from names "bottom sheet below that"), **G08-S5**, **G11-S3** and **G12-S4** (the four tables that pass a `quickView`) |

Found by the wider scan (not in the script's list):

| # | Place | What it shows | Verdict |
|---:|---|---|---|
| 20 | `widgets/app_table.dart:580` (PopupMenuButton) | The 'Columns' chip (tooltip 'Choose columns'). It opens a tick list of columns and then reads 'Columns · N hidden' | Covered by DS1 (its line 542) and named in **G08-S4** "Bookings table (search …, Columns, Export)". G08-P13 is about this chip. The G05 must-keep "Table state key 'desk-requests' (saved search, sort, hidden columns)" protects what it saves |

## 2. Sidebar, tabs and routes

**Sidebar (37 sections, all covered).** The code has 36 `_Section(` entries in `_sections` (`admin_dashboard.dart:115-251`). 'Quotations' is added in front of the rest at `:479` (gate `_any`). That makes 37, the same as G01's `nav_gates`.

| Group | Section › landing entry |
|---|---|
| OPERATIONS | Dashboard › G02-S1 · Quotations › G03-S1 · Leads & CRM › G12-S1 · CRM Insights › G02-S16 · Booking CRM › G08-S1 · Marketing Pages › G12-S18 · Google Sheets › G14-S21 · Invoices & Receipts › G11-S1 · Packages & Services › G13-S1 · Group Tickets › G13-S6 · Services & Rates › G13-S10 · Visas › G13-S16 · Procurement Desk › G05-S1 |
| ACCOUNTING | Finance Dashboard › G10-S1 · Chart of Accounts › G10-S18 · Journal Entry › G11-S25 · Bank Reconciliation › G11-S28 · Customers › G10-S9 · Vendors › G10-S10 · Statements › G11-S21 · Posting Center › G11-S9 · Vouchers › G10-S3 · Bank & Cash › G10-S2 · File Costing › G10-S14 · Service Costing › G11-S11 · Reports & Statements › G10-S21 · Tax & Charges › G11-S13 · Document Branding › G11-S18 · Finance Users › G11-S19 |
| MANAGE | Website Content › G13-S19 · User Management › G14-S1 · WhatsApp Templates › G07-S14 · Vendor WA Templates › G07-S10 · Twilio / WhatsApp Setup › G07-S16 · Email & AI Setup › G14-S16 · System Logs › G02-S21 · Settings › G14-S8 |

The shell around them is also covered: the expanded rail G01-S13, the collapsed rail G01-S14, the phone and tablet drawer G01-S15 (`admin_dashboard.dart:530`), the top bar G01-S17, the account menu G01-S18, notifications G01-S19 and G01-S20.

**Tabs (all covered).**

| Where the tabs are | Tab › entry |
|---|---|
| Quotations (`admin_quotation_button.dart:47-54`) | QUOTATIONS › G04-S1 · BOOKINGS & VOUCHERS › G04-S7 · MASTERS › G04-S12 |
| Bookings & vouchers (`admin_quotation_bookings.dart:148-156`) | CONFIRMED BOOKINGS › G04-S8 · VOUCHERS › G04-S9 |
| Rate masters (`admin_quotation_masters.dart:143-155`) | HOTEL, VISA, TRANSPORT + ZIYARAT, SERVICE CATALOG › G04-S13 · QUOTATION TYPES › G04-S14 · RATE CHANGE LOG › G04-S15 |
| Procurement Desk (`admin_hotel_desk.dart:2380-2389`) | REQUESTS › G05-S4 · VENDORS › G06-S13 · DELIVERY › G02-S26 · HOTELS › G06-S23 |
| Procurement settings (`procurement_settings.dart:195-198`) | 'Where things live' › G07-S1 · 'What the words mean' › G07-S2 |
| Website Content (`admin_content_cms.dart:26-40`) | Reviews › G13-S20 · FAQs › G13-S22 · Offers › G13-S23 · News/Blog › G13-S24 · Airlines › G13-S25 · Booking Docs › G13-S27 · Pricing › G13-S28 · AI Bot › G13-S29 · Hero › G13-S31 · Contact & Footer › G13-S32 |
| System Logs (`admin_logs.dart:102-115`) | EMAIL › G02-S22 · GATEWAY JOBS › G02-S23 · NOTIFICATIONS › G02-S24 · INTERNAL QUEUE › G02-S25 |
| Booking CRM 'List' / 'Calendar' switch (`admin_booking_crm.dart:298-309`) | List › G08-S1 and G08-S4 · Calendar › G09-S6 |

The other `SegmentedButton`s are filters or form fields inside screens that are already listed, not separate views. They are: File Costing 'All / Open / Closed' (`admin_finance.dart:2366`, G10-S14), Statements 'Customers / B2B Agents' (`finance_statement.dart:286`, G11-S21), the journal line 'Debit / Credit' (`admin_journal.dart:253`, G11-S25), the new-quotation client type (`quotation_new_flow.dart:298`, G03-S4) and the calendar span (`booking_calendar_view.dart:62`, G09-S6).

**Routes (all covered).** `app_router.dart` has one console route, `/admin` (`:83-114`). Its loading screen 'Opening the MavensFly console…' is G01-S1. 'The console failed to load' is G01-S2. 'The console failed to render' is G01-S3. Sections have no web address of their own. That is already raised as G01-P6 ("The address bar always reads /admin…"). The other routes in the file belong to the public site, which this redesign does not touch.

## 3. Files

- 84 Dart files under `lib/features/admin`. 83 appear in some group's `files`.
- `lib/features/admin/design/admin_tokens.dart` (194 lines) is in no group. **DS1 covers it**: §1.5 "AdminColors — defined, unused (admin_tokens.dart:20-82)", §2.4, §3.5 "AdminType — defined, unused", and finding 19 ("Dead and duplicate code presents as a second design system"). I re-checked two of DS1's claims:
  - No file in `lib/` or `test/` imports it. A grep finds only a comment at `test/flutter_test_config.dart:19`.
  - `textTertiary = Color(0xFF98A2B6)` (`admin_tokens.dart:46`) on white works out to 2.57:1, as DS1 says.
  
  It draws nothing on screen, so it needs no screen entry. GX lists it in `files` so the file check closes mechanically.
- 26 files have no screen entry. 24 of them draw no UI: models, providers, repositories, PDF engines, the draft store, the validity rules and the unused nav list. The other two are the shared kits `widgets/admin_ui.dart` and `widgets/app_table.dart`. Both are described component by component in DS1 (§5, and its lines 26 and 29). Their dialogs and panels are listed where they are used (items 17 to 20 above).

## 4. Audit of what was missing

Nothing was missing, so there are no new screens or problems. The JSON has empty `screens` and `problems`, and the 21 suspicions are in `refuted` with the entry that covers each one.

### Observations on covered screens (for the plan; not new entries)

These are not in the group files in these words. GX cannot attach a problem to another group's screen, so they are written here.

- **A. Quotation popup dates (G03-S4).** 'Travel from' and 'Travel to' each open their own picker with fixed limits `firstDate: DateTime(2024)` and `lastDate: DateTime(2032)` (`quotation_new_flow.dart:491-493`). 'Travel to' is not limited by 'Travel from', so a return date before departure is accepted and passed to the builder as `takeOff` / `returnDate` (`:117-118`). The builder's own pickers run from 2020 to 2100 (`admin_quotation_builder.dart:3096-3097`). G03-P35 already reports the builder side ("a return date before take-off gives a negative 'Trip days'"). The redesign should apply the same date rule in both places. The date check belongs to the form; nothing here touches numbering or pricing.
- **B. AppTable's bulk confirm cannot be reached today (`app_table.dart:704`).** If the redesign gives bulk actions to more tables (Invoices, Booking CRM, Quotations all use AppTable), this generic dialog will appear for the first time. Its confirm button is the default navy, not red like `confirmDialog` (DS1, its line 544). Its text names neither the records nor what is lost. Design it with the other confirmations rather than inheriting it.
- **C. Service dialog date window (G08-S18, `booking_detail.dart:1009-1013`).** The picker allows one year back (`DateTime.now().subtract(const Duration(days: 365))`) to two years ahead. When a service's saved date is older than a year, the picker is opened with a start date outside its own range. I did not run this, so I do not claim what staff see. It should be checked on the screenshot rig before the date fields are restyled.

## 5. Step 5: the aggregator

I ran `python3 tool/enterprise_audit/admin/aggregate_audit.py`. The aggregator only reads files whose names match `G[0-9][0-9]-*.json` (`tool/enterprise_audit/admin/aggregate_audit.py:36`), so it does not pick up `GX-gaps.json`. INDEX.json still lists 14 groups. GX has no screens, problems, flags, must-keeps or backend calls, so every count in INDEX.json, INVENTORY.md and PROBLEMS.md is already correct. The only difference is that `groups[]` lacks a GX row, and with it the record that `admin_tokens.dart` was checked. To include GX, one character class needs to change in that glob, for example to `G[0-9X]*-*.json`. That file is outside what this task may write, so I left it unchanged.
