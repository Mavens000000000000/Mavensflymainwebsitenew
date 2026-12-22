# Console polish audit, 22 December 2026

The owner asked for every screen of the staff console to be used one by one
and polished as we went: a Close wherever one is needed, View and Edit doors
where they were hidden, narrations and descriptions that read in full, broken
layouts repaired, a professional and premium finish, on a laptop and on a
phone. This is the record of that audit: what was found on each screen, what
was fixed and what was not (and why), the test that covers each fix, and the
pictures before and after.

- Fixes: branch `claude/console-polish-20261222` (73 commits on
  `8b73a48`, the live `main` of 22 Dec). Nothing was pushed to `main`.
- Pictures and this report: branch `claude/console-polish-pictures-20261222`,
  folder `tool/polish-pictures/` (`<area>/<screen>-<before|after>-<width>.png`).
- Checks on the fixes branch, Flutter 3.44.0 (the version CI and the hosting
  server build with): `flutter analyze lib test` clean; all 19 Source rules
  (`tool/build/check_*.mjs`) green; the Node tests beside the Dart suite
  green; the whole Dart suite in the three CI shards: 1,431 + 1,263 + 1,364 tests passed (4,058), one pre-existing skip, 0 failures. The
  baseline on `8b73a48` before any change was the same: analyzer clean,
  Source rules green, shard 1 green (1,155 tests).

## How the work was done

Six agents, one per area, each in its own git worktree and branch, each
driving every screen of its area in widget tests with in-memory providers
(the repository's own pattern), at 1280 px (laptop) and 390 px and 360 px
(phones), opening every dialog and sheet, taking a picture before any fix
and again after, and fixing root causes with a test for each fix. A sixth
agent swept all 37 menu destinations plus the department doors at the
three widths and walked the phone drawer. A reviewer per area then tried
to break the fixes (capability lost, text cut, overflow at other widths,
flaky or toothless tests, rule breaks); every area went through a repair
round where the reviewer found something. The lead merged the branches,
pruned the sweep harness so it now enforces every landed fix, and ran the
whole suite.

Areas and their shots tests (each one a real test that fails on the old
code and stays in the suite):

| Area | Scope | Test | Pictures |
|---|---|---|---|
| 1 | Accounts & Finance | `test/polish_finance_shots_test.dart` | `finance/` |
| 2 | Invoices, Quotations, Receipts, Credit notes, Documents | `test/polish_invoices_shots_test.dart` | `invoices/` |
| 3 | Booking CRM, Travellers, Register, Visas, boards, ticketing | `test/polish_bookings_shots_test.dart` | `bookings/` |
| 4 | Vendors and CEO Service Costing | `test/polish_vendors_shots_test.dart` | `vendors/` |
| 5 | Dashboard, entrance, navigation, Settings, Users, notifications | `test/polish_console_shots_test.dart` | `console/` |
| 6 | Every screen at 360 / 390 / 1280, drawer walk | `test/polish_every_screen_test.dart`, `test/admin_panel_test.dart` | `sweep/` |

## Rules kept

- Nothing was removed: no button, screen, menu entry, field or function.
  Where something moved (for example "Mark all read" from the notification
  centre's title to its footer) it is still one control and still there at
  every width.
- No money logic, rounding, posting, voiding, rate, allocation or permission
  changed anywhere; `admin_finance.dart` got layout-only edits. Profit
  figures are still visible only to the CEO and the authorised Accounts
  Manager (gates byte-identical, checked by the reviewers).
- The excluded files were not touched: the Posting Center
  (`service_posting_screen.dart`, `widgets/recent_entries.dart`,
  `imported_traveller_picker.dart`, `functions/service-posting.js`),
  `admin_journal.dart`, `statement_pdf.dart`, `vendor_paper.dart`,
  `vendor_payables.dart`, `vendor_payment_dialog.dart`,
  `cost_entry_steps.dart`, `invoice_allocation.dart`, `search_picker.dart`,
  `vendor_field.dart`, `firestore.rules`, `firestore.indexes.json`,
  `server/app.js`, `server/index.js`, `admin_providers.dart`. Findings in
  them are listed below for the lead.
- Tests and pictures use made-up data only (ZZ names, `ZZ000000n`
  passports, `example.test` addresses, `+92 300 0000000` numbers).

## The headline findings, fixed

- Voucher view popup was unusable on a phone (heading one letter per line,
  footer 68 px past the bottom, money columns 72 px over): rebuilt under
  560 px, laptop unchanged.
- The shared finance report table widened every column to a share of the
  window, so a ledger with a 350 px narration column ran 860 px in a 640 px
  popup: Credit cut, Balance invisible, no scrollbar. Words now wrap at a
  share of the window; a cash book fits the popup; a visible scrollbar.
- Group Tickets list failed to lay out on a phone for the owner (the whole
  list threw); fixed at 360 and 390.
- Booking detail at 390 was unreadable (service names one letter per line);
  Add booking popup body was 80 px wider than its dialog on a phone.
- Invoice detail footer stacked its 15 actions one per line on a phone and
  overflowed 46 px at 1280 for a part-paid invoice; the Status filter and
  title pill showed raw lower-case keys.
- "Invoices not in the ledger" and "Bookings without an invoice" on the
  Finance Dashboard opened a bare 980 px dialog with no Close; every queue
  now opens in the console's frame with a Close.
- Create / Edit user: Department and Role dropdowns overflowed 188 px at
  390; the Temporary password label was cut; staff rows overflowed between
  600 and 640 px.
- CEO "Company overview" tiles overflowed their fixed box by 2 px on the
  first screen a CEO sees, laptop and phone.
- Nine screens put a list row straight inside the shared panel, whose white
  hid the row's hover and press; the panel now carries a see-through
  Material (one fix, every screen).
- Many narrations, descriptions and names were ellipsised where they must
  be read in full (notification bodies, event descriptions, "Needs doing"
  in the Booking CRM, voucher narrations on phone cards, statement rows):
  they read in full now.

## Not fixed on purpose (for the lead to schedule)

- Shared `SectionToolbar`: the Invoices toolbar has 18 actions; at 1280×800
  they wrap into five rows. The right fix is a shared "More" overflow menu
  (MenuAnchor idiom already in the console); nothing may be removed, so
  this is a shared-component change for a release of its own.
- Shared `AlertDialog` footers stack their buttons one per line on a phone
  (Material OverflowBar); platform-wide, out of scope.
- Shared `StatCard` rows stack to a full phone screen above some lists;
  shared `ConsoleTabBar` scrolls sideways at 390 without an affordance.
- Vendor rows carry two doors to the statement (the labelled "Statement"
  button and the older "Open statement" icon): the owner's rule forbids
  removing either; the lead may hide the icon for vendors.
- `admin_staff.dart` "Create test users (dev)" button on the live toolbar
  (debug-only by its own comment): left in place; recorded.
- Two Settings and booking-detail cards read Firestore directly in the
  widget tree (no provider): behaviour, not layout; recorded.
- Two pre-existing test fixtures carry real-looking names or a staff e-mail
  literal (`test/vendor_ledger_access_test.dart`,
  `test/admin_menu_drawer_test.dart`); our agents did not touch those files,
  so they were left for the lead to replace.
- The quotation module prints ISO dates where the console prints
  "1 Dec 2026"; the B2C/B2B segmented labels in Add booking break mid-word
  at 390 (wording).

## Checkpoint messages

The two checkpoint messages to session_01CCsGJbXHVxJsPDu6oq8C2V could not be
delivered: the harness refuses cross-session delivery from this session
("credential accepted only for its own work"). The branches are the record,
as the task allowed; the checkpoint texts are in this report's history.

## Reading the per-area sections

Each area section below is the agent's own findings file, verbatim, followed
by its reviewer's report. Per screen: the finding, its status (fixed in
`<sha>` or not fixed and why), and the test that covers it.

## Findings in excluded files (for the release lead)

Collected from every area. Nothing in these files was changed.

### From area 1 (Accounts & Finance)

- `lib/features/admin/admin_journal.dart` footer (phone): the status pill
  wraps under the totals at 390 — consider placing the pill on its own row
  above the totals when the width is under 560 px.
- Area 4 (vendor side of `admin_finance.dart` `_PartiesTab`, ~line 4010):
  a vendor row shows both the labelled "Statement" OutlinedButton and the
  "Open statement" icon action — two doors for one job; drop the icon for
  vendors (keep it for customers, where it is the only door).
- Dropdowns without `isExpanded` in dialogs (not proven to overflow with
  today's labels, left alone): `transaction_panel.dart:710` "Paid by",
  `fx_payment_dialog.dart:259` "Received by", `management_reports.dart:559`
  "Email this report", `daily_roe.dart:178/587/718`.

### From area 2 (Invoices, Quotations, Receipts, Credit notes, Documents)

- `lib/features/admin/widgets/admin_ui.dart:457` SectionToolbar — the
  Invoices toolbar carries 18 actions; past ~8 the wide layout wraps into
  five rows and pushes the table off a 1280×800 screen. Suggested fix: a
  shared "More" overflow menu (MenuAnchor, the console already uses it in
  admin_hotel_desk.dart:2628) for actions past N on wide layouts; nothing
  removed. (Shared component — left to the lead to schedule.)
- `lib/features/admin/invoice_costs_dialog.dart` (costing mechanism): a
  Transport line on an Umrah invoice is labelled "Hotel" in SERVICES ON
  THIS INVOICE (service detection by invoice dept, not by line heading).
- `lib/features/admin/quotation/admin_quotation_builder.dart` Summary
  card: the "Valid until" row is covered by the Continue/Save draft
  buttons at 1280×800 (see quotation-builder-before-1280.png).
- `lib/features/admin/widgets/admin_ui.dart` StatCard rows: five cards
  stack to a full phone screen above the Quotation list.

### From area 3 (Booking CRM, Travellers, Traveller Register, Visa tracking, boards, ticketing)

- `lib/features/admin/widgets/admin_ui.dart:984` AdminPanel — ListTile ink swallowed (fixed by area 6; not duplicated here).
- `lib/features/admin/booking_costing.dart` (area 4, not touched): in `booking-detail-owner-after-390.png` the COSTING & PROFIT header still shows the overflow stripes on this branch (area 4's Wrap is on the merge), and the PER SERVICE rows cut their amount to "Rs" at 390 (Visa · ZZ Visa Centre … "Rs" / Hotel … "Rs 0") — worth a look by area 4 after the merge.
- `lib/features/admin/booking_detail.dart:1322` — the HISTORY panel reads Firestore straight from the widget tree (no provider): a test cannot mount the booking detail without a Firebase app, and the "no-app" error path shows "The history could not be loaded" in words. Suggested: a `StreamProvider.family` like `bookingDocumentsProvider`. Not changed (behaviour, not layout).

### From area 4 (Vendors and CEO Service Costing)

- `test/vendor_ledger_access_test.dart:34,46,61,73` — a real-looking
  vendor name and staff e-mail domain in test data — replace with ZZ
  names and `example.test` addresses.
- `lib/features/admin/admin_finance.dart` (vendor row) — duplicate
  statement door, see above; the lead may hide the icon for vendors.

### From area 5 (Dashboard, entrance, navigation, Settings, User Management, Permissions, notifications)

- none in `admin_providers.dart`, the Posting Center or the other excluded files from this area.
- `test/support/ops_sample_days.dart` (shared test support, not changed):
  `sampleStaff()` includes `opsOwner` whose address is `kSuperAdminEmails.first`,
  the owner's real address; any picture test that renders the staff list
  from it shows that address. Suggested: give the sample owner a made-up
  `@example.test` address, if the owner-door tests can be satisfied another way.

### From area 6 (Phone pass (360 / 390) and laptop pass (1280) over every screen)

- `admin_journal.dart` (Journal Entry): no layout error at 360/390/1280
  in the sweep; nothing to report.
- `service_posting_screen.dart` (Import & Posting / Posting Center):
  not mounted by this harness (needs the whole posting server faked);
  the Posting Center screen (admin_finance_saas.dart) lays out cleanly
  in its error state at all three widths.
- `dashboard/accounts_queue.dart:137` — "Unposted entries" opens the
  Posting Center in a `Dialog.fullscreen` with no Close of its own on a
  phone (the screen's own header is relied on).

## Reviewer verdicts

Each area was reviewed by a second agent that tried to break the fixes (capability lost, truncation, overflow at other widths, flaky tests, rule breaks). Repairs were made on the area branch before the merge.

| Area | Verdict before repairs | Repair round |
|---|---|---|
| 1 Accounts & Finance | READY | yes |
| 2 Invoices, Quotations, Receipts, Credit notes, Documents | READY | not needed |
| 3 Booking CRM, Travellers, Traveller Register, Visa tracking, boards, ticketing | NEEDS REPAIR | yes |
| 4 Vendors and CEO Service Costing | READY | not needed |
| 5 Dashboard, entrance, navigation, Settings, User Management, Permissions, notifications | NEEDS REPAIR | yes |
| 6 Phone pass (360 / 390) and laptop pass (1280) over every screen | no separate review (harness area) | not needed |


---

## Area 1: Accounts & Finance

Pictures: `tool/polish-pictures/finance/`.

### Area 1 — Accounts & Finance: audit list

Worktree `/home/user/wt/area1`, branch `polish/area1`. Every screen below was
mounted at 1280, 390 and 360 px with made-up books (ZZ names) by
`test/polish_finance_shots_test.dart`; pictures under
`build/test-output/polish/area1/<screen>-<before|after>-<width>.png`.

##### Finance Dashboard (`lib/features/admin/admin_finance.dart`, `_OverviewTab`)
- Finding: at 390 the page overflowed by 8.4 px and at 360 by 38 px on the
  right: in the "Cash & bank balances" panel the `_row` helper put the
  account name and its balance in a rigid Row, so a long bank-account name
  pushed the figure past the edge (yellow/black stripe).
  Status: fixed in a405adf — the name wraps (Expanded), the figure keeps its width.
  Test: `test/polish_finance_shots_test.dart` "finance dashboard at 390/360"
- Finding: band, two headline tiles, waiting-for-accounts chips, six stat
  tiles and both panels are correct at 1280 and stack cleanly on a phone.
  Status: no change.

##### Chart of Accounts (`admin_finance.dart`, `_AccountsTab`)
- Finding: row actions (ledger / edit / disable / delete) are icon-only but
  each carries a tooltip via `RowActions`, and they fold into one kebab
  menu on a phone. Header, totals and type groups are right at 390.
  Status: no change.

##### Account ledger popup (`admin_finance.dart`, `_LedgerDialog` + `_ReportTable`)
- Finding (1280): the Credit column was cut and Balance was out of sight:
  `_ReportTable` drew every cell on one line (`softWrap: false`), so a
  voucher narration widened the table past the 640 px window, and nothing
  told the reader the table scrolled sideways.
  Status: fixed in 6415c14 at the root in `_ReportTable` (shared by every finance
  report popup): a column of words wraps at 360 px, figures still stand on
  one line, and the sideways scroll shows a visible bar.
  Test: "chart of accounts at 1280, its ledger popup and new account"
  (Balance header inside the dialog; Scrollbar present)
- Finding (390/360): the title Row folded "ZZ Bank — Main Account 0000001 —
  Ledger" onto four lines beside the balance.
  Status: fixed in 6415c14 — under 560 px the balance sits under the name.
  Test: same test at 390/360 (no overflow, picture)
- Finding: Excel / PDF / Close present at every width.

##### New Account popup (`admin_finance.dart`, `_showAccountDialog`)
- Finding: overflowed 15 px at 390 and 45 px at 360: the "Sub-head for"
  and "Type" dropdowns were as wide as their longest item ("Customers and
  travel agents") instead of the dialog.
  Status: fixed in 51eaf51 — `isExpanded: true` on both.
  Test: "chart of accounts at 390/360 … new account" (no overflow)
- Finding: Cancel / Save present; the opening-balance helper reads well.

##### General Ledger (`lib/features/admin/general_ledger.dart`)
- Finding: filters, three stat panes, table with sticky totals; on a phone
  the filter card is long but every control is reachable, and each row opens
  the full entry (`_detail` → `showLedgerEntry`). No overflow at any width.
  Status: no change.

##### Bank Reconciliation (`lib/features/admin/admin_reconcile.dart`)
- Finding: no overflow; the figures strip wraps to two rows on a phone; the
  picker lists only cash/bank accounts; view-only desks cannot tick.
  Status: no change.

##### Customers / Travel Agents (`admin_finance.dart`, `_PartiesTab`)
- Finding: the row subtitle read "CU-0001 · +92 … · note ·  · tap for
  ledger & aging" — an empty segment (a sub-head name the chart does not
  carry) was joined between the dots.
  Status: fixed in 3addd7f — empty segments are dropped before joining.
  Test: "customers at 1280/390/360" (no "·  ·" anywhere)
- Finding: the row actions (statement / edit / disable / delete) carry
  tooltips and fold to a kebab on a phone (`asPhoneMenu`).
- Finding (for area 4): a vendor row shows BOTH a labelled "Statement"
  button and the icon "Open statement" — two doors for one job. Left to
  area 4 (vendor side), see "Findings for the lead".

##### New Customer / New Agent popup (`admin_finance.dart`, `showPartyDialog`)
- Finding: overflowed 0.6 px at 390 and 31 px at 360 at the "Sub-head in
  Chart of Accounts" dropdown (not `isExpanded`, unlike "Dealt by" above it).
  Status: fixed in 51eaf51 — `isExpanded: true`.
  Test: "customers at 390/360 and the new customer window" (no overflow)

##### Statements (`lib/features/admin/finance_statement.dart`, `PartyStatementsScreen`)
- Finding: the list, the agent statement (toolbar: Import / Excel / Send by
  email / WhatsApp / Download) and the entry popup (Close) lay out at 1280
  and on a phone with no overflow; the filter row wraps to several lines on
  a phone but every filter is reachable.
  Status: no change (the statement PDF generator is excluded).

##### Vouchers (`admin_finance.dart`, `_VouchersTab`, `_VoucherTile`)
- Finding (390/360): the type tag on a phone card was cut to "CUSTOMER
  RECE…": `Flexible(TypeTag)` beside a `Spacer()` shared the free width in
  halves, so the tag never had the line.
  Status: fixed in b320180 — the tag has the line (Expanded + Align), the amount keeps
  its width.
  Test: "vouchers at 390/360, the view popup and a new payment" (tag's
  RenderParagraph does not exceed its one line)
- Finding: the register's narration is one line with an ellipsis in the
  table, but every row and the (i) button open the full popup where the
  narration is printed whole. Accepted.

##### Voucher view popup (`admin_finance.dart`, `_VoucherDetailDialog`)
- Finding (390/360): BROKEN on a phone — the title Row kept the type tag,
  the status chip and the close button beside the heading, so "Vendor Bill
  · MF-INV-…" was squeezed to a sliver that wrapped letter by letter down
  the whole screen and the buttons ran 68 px past the bottom; inside the
  window the entry table's two 130 px money columns overflowed their
  232 px by 72 px.
  Status: fixed in 48bf37b — under 560 px the heading has the line with the
  close button, the tags wrap under it, and each entry line carries its own
  amount under one AMOUNT heading (the Dr / Cr pill still says the side).
  A laptop is unchanged.
  Test: "vouchers at 390/360, the view popup and a new payment"
- Finding: close icon in the header and Close in the footer; Print voucher,
  Costs and vendors, Edit invoice, Void entry present. On a phone the five
  footer buttons stack one per line (Material OverflowBar) — long but
  usable; not changed in this pass.
  Status: no change.

##### New voucher window (`_VoucherDialog`, EntryDialogShell)
- Finding: X in the header and Cancel in the footer; sections lay out at
  390 and 360. Status: no change.

##### Bank & Cash (`admin_finance.dart`, `BankCashScreen`)
- Finding: hero band, account cards (3/2/1 columns), recent movements as a
  table at ≥820 px and as tiles on a phone; Transfer / Pay out / Receive
  money open the shared EntryDialogShell. No overflow.
  Status: no change.

##### Reports & Statements (`admin_finance.dart`, `_ReportsTab`, `_showReport`)
- Finding: 16 report tiles, each opening an AlertDialog with Excel / PDF /
  Close. The report table had the same root problem as the ledger popup
  (words on one line widen the table; no visible scroll bar).
  Status: fixed in 6415c14 by the shared `_ReportTable` change above.
  Test: "finance reports at … and the trial balance"
- Finding (390/360): the three footer buttons stack vertically (Material
  OverflowBar) — usable, not pretty. Not fixed: changing AlertDialog's own
  footer behaviour is a platform-wide change outside this surgical pass.

##### Tax & Charges (`lib/features/admin/admin_finance_saas.dart`, `TaxChargesScreen`)
- Finding: form, charge list with edit/delete tooltips, "Add charge" dialog
  (Cancel / Save) and the sticky Save bar lay out at every width.
  Status: no change.

##### Document Branding (`admin_finance_saas.dart`, `DocBrandingScreen`)
- Finding: the two four-line fields ("Terms & conditions", "Quotation terms
  & conditions") floated their label in the vertical middle of the empty
  box instead of at its top.
  Status: fixed in 29c1778 — `alignLabelWithHint: true`.
  Test: "document branding at …" (decoration asserted)

##### Currency rates (`lib/features/admin/currency_rates_screen.dart`)
- Finding: already covered by `test/currency_rates_screen_test.dart` at
  computer and phone widths (band, table, history, dialogs with Cancel).
  Not re-pictured in this pass.
  Status: no change.

##### Reports hub / management reports (`reports_hub.dart`, `management_reports.dart`)
- Finding: the report panel has a Close icon with tooltip; the save-view
  dialog has Cancel; filter chips carry tooltips (`_filterLabels`).
  Status: no change (code review; covered by `test/visa_travel_report_test.dart`).

##### Smaller finance windows (code review)
- `agent_statement.dart` Dialog: Close icon with tooltip. OK.
- `sales_performance.dart` Dialog: Close icon with tooltip. OK.
- `speed_report.dart` AlertDialog: Close button. OK.
- `daily_roe.dart`: main dialog Close icon; rate and currency dialogs Cancel. OK.
- `fx_payment_dialog.dart`: Done / Cancel. OK.
- `transaction_panel.dart`: TransactionDialog and PaymentQueueDialog Close
  icons with tooltips; SubmitPaymentDialog and the reason dialog Cancel. OK.
- `widgets/voucher_pdf_button.dart`: tooltip "Download voucher PDF". OK.

##### Journal Entry (`lib/features/admin/admin_journal.dart`) — EXCLUDED, findings only
- Finding: no overflow at 1280/390/360. At 390 the sticky footer wraps the
  red "PICK AN ACCOUNT ON EVERY LINE" pill under the totals and the Post
  button — readable, but the footer grows to three rows.
  Status: not fixed — excluded file.

#### Repair round (reviewer READY + phone sweep), 22 Dec

##### Voucher register table (`admin_finance.dart`, `kVoucherCols`, `_VoucherTile` table mode)
- Finding (1024, also 1280 for a cost reference): TYPE cut "CUSTOMER RECEI…" and
  VOUCHER # cut "MF-INV-20261218-0001…" — the same cut the phone card had.
  Status: fixed in 8f13915 — Type 150 px, Voucher # 200 px in both column sets, and
  a reference longer than the column folds onto a second line.
  Test: "voucher register at 1024: the type tag and the reference are read in
  full"; "vouchers at 1280" (reference `didExceedMaxLines` false)

##### Report popups (`_ReportTable`), second pass
- Finding (1280): the fixed 360 px cap left Cash Book (766 px) and Bank Book
  (758 px) wider than the 640 px window with In/Out off the edge, and the
  Accounts Receivable ledger at 646.8 px (Balance's last digit under the edge).
  Status: fixed in 05788fd — a words column (cell > 12 chars, not a date / figure /
  dash / %) gets the window less 100 px per other column, shared among the word
  columns, clamped 120–360 px. Layout only.
  Test: "chart of accounts at 1280 …" now also opens `account-row-ar` (the long
  narration) and asserts the table ≤ 640 px; the ledger title fold at 390 is
  asserted (balance Text below the title Text), not only pictured.

##### Vouchers phone card and Statements row meta line
- Finding (390): the card narration was ellipsised after two lines; the
  Statements row meta line was cut on one line ("… 0 entries · ta…").
  Status: fixed in d077a2d — no line cap on the card narration; the meta line may
  take two lines. All four card icons already carried tooltips (View voucher
  details / View attachment / Download voucher PDF / Files / Void voucher).
  Test: "vouchers at 390/360" and "statements at 390/360" (`didExceedMaxLines`
  false on the narration and on the meta line)

##### Voucher popup heading (cosmetic)
- Finding (390): "Vendor Bill · MF-INV-…" broke the reference mid-token.
  Status: fixed in 04d3f76 — under 560 px the reference is its own line
  (`voucher-detail-ref`).
  Test: "vouchers at 390/360 … view popup" (key present on a phone, absent at 1280)

##### Reports dashboard (`reports_hub.dart`)
- Finding (390): cards stopped ~80 px short of the right edge (fixed 292 px).
  Status: fixed in f0adb9f — where only one card fits a row it takes the whole
  width; 292 px side by side on a desk.
  Test: "reports dashboard at 390/360" (card wider than width − 60)

#### Commits on `polish/area1` (base 8b73a48)
- a405adf Finance dashboard: a long bank name wraps instead of pushing its balance off a phone (+ the shots test)
- 51eaf51 New Account and New Customer windows: the dropdowns fill the dialog on a phone
- 3addd7f Customer and agent rows: no empty gap between the dots
- b320180 Voucher card: the type tag is read in full on a phone
- 48bf37b Voucher popup: the tags sit under the heading and the entry fits a phone
- 6415c14 Ledger and report popups: words wrap, figures stay in view, the sideways scroll shows its bar
- 29c1778 Document Branding: a four-line field keeps its label at the top
Repair round:
- 8f13915 Voucher register: the type tag and a cost reference are read whole on a 1024 laptop (+ test growth)
- 05788fd Report popups: a column of words takes a share of the window, so a cash book fits 640 px
- d077a2d Phone lists: a voucher narration and a statement row's meta line are read whole
- 04d3f76 Voucher popup: the reference stands on its own line on a phone
- f0adb9f Reports dashboard: a card fills a phone's width

#### Findings in excluded files (for the lead)
- `lib/features/admin/admin_journal.dart` footer (phone): the status pill
  wraps under the totals at 390 — consider placing the pill on its own row
  above the totals when the width is under 560 px.
- Area 4 (vendor side of `admin_finance.dart` `_PartiesTab`, ~line 4010):
  a vendor row shows both the labelled "Statement" OutlinedButton and the
  "Open statement" icon action — two doors for one job; drop the icon for
  vendors (keep it for customers, where it is the only door).
- Dropdowns without `isExpanded` in dialogs (not proven to overflow with
  today's labels, left alone): `transaction_panel.dart:710` "Paid by",
  `fx_payment_dialog.dart:259` "Received by", `management_reports.dart:559`
  "Email this report", `daily_roe.dart:178/587/718`.

#### Pictures
`build/test-output/polish/area1/` — for each of 1280, 390 and 360, before
and after (plus vouchers-after-1024, account-ledger-popup-ar-after-*,
reports-hub-after-*): finance-dashboard, chart-of-accounts, account-ledger-popup,
new-account-popup, general-ledger, bank-reconciliation-empty,
bank-reconciliation, customers, new-customer-popup, travel-agents,
statements-list, statement-agent, statement-entry-popup, vouchers,
voucher-view-popup, voucher-new-payment, bank-cash, bank-transfer-popup,
finance-reports, report-trial-balance, tax-charges, tax-charge-popup,
document-branding, journal-entry.


### Reviewer report, area 1

#### Review — Area 1 (Accounts & Finance), branch `polish/area1` (7 commits on 8b73a48)

**Verdict: READY** — no regression, no lost capability, no rule break found. Four
should-fix items (two missed siblings, two weak spots in the test), all safe to
take in a follow-up commit on the same branch.

Checked: every lib hunk read (`git diff 8b73a48..HEAD -- lib/`: only
`lib/features/admin/admin_finance.dart` and `lib/features/admin/admin_finance_saas.dart`),
the agent's test run twice (20 s, green both times), each of the seven fixes
reverted one at a time with the test re-run, a throwaway probe test at 320 / 414 /
600 / 768 / 1024 / 1280 / 1920 covering the dashboard, chart + Accounts-Receivable
ledger popup (the long narration), New Account, Customers + the party statement
dialog + New Customer, Vouchers + the view popup of the long-narration sale, all
13 report popups (the 6 without a date picker and the 7 with one, Save pressed),
Bank & Cash + Transfer — run once on the branch and once on the base lib files for
comparison. Probe deleted; `git status` clean. `flutter analyze lib test`: no
issues. All `tool/build/check_*.mjs` (except bundle size): pass.

##### Must fix

None.

##### Should fix

1. **Missed sibling — the register's TYPE column cuts the tag on a 1024 laptop.**
   `lib/features/admin/admin_finance.dart` ~1479–1560 (the desktop `_VouchersTab`
   table). The agent fixed "CUSTOMER RECE…" on the phone card (b320180) but the
   laptop table shows the same cut at 1024 px: `RenderParagraph.didExceedMaxLines`
   is true for "CUSTOMER RECEIPT" (probe `tag cut at 1024`, picture
   `build/test-output/polish/review-area1/vouchers-1024.png`: TYPE shows
   "CUSTOMER RECEI…", VOUCHER # shows "MF-INV-20261218-0001…"). Pre-existing (base
   fails the same probe), but it is the very pattern the branch fixed, in the same
   file, at a common laptop width. Fine at 1280.

2. **`_ReportTable.maxWordsWidth` is a fixed 360 px, so two reports still hide
   their figures on a laptop and the AR ledger loses 7 px of Balance.**
   `admin_finance.dart:7300` (`static const double maxWordsWidth = 360`). Measured
   table widths inside the 640 px window at 1280 (branch / base):
   - Cash Book 766.0 / 766.0 and Bank Book 758.3 / 758.3 — unchanged: the
     Account (~200 px) and Voucher (~330 px) word columns are each under the cap,
     so **In and Out are off the right edge** until the reader scrolls (picture
     `build/test-output/polish/review-area1/cash-book-1280.png` shows Date,
     Account, Voucher and a scrollbar, no figures). The new visible bar makes it
     discoverable, but the commit message's "figures stay in view" is not true
     for these two.
   - Accounts Receivable ledger 646.8 / 1713.8 — a huge improvement, but still
     6.8 px wider than the window: the Balance column's last digit sits under the
     edge (`build/test-output/polish/review-area1/ar-ledger-1280.png`).
   - Improved and now fitting: Trial Balance 640 / 693.8, Payables Aging
     640 / 647.6, customer statement 620 / 650.5; all others 640 / 640.
   Suggested: cap a words column at a share of the window instead of 360
   (e.g. `(box.maxWidth - 8 * 2 * columns) / wordColumns`, or simply
   `min(360, box.maxWidth * 0.45)` for ≥ 2 word columns) so a 5-column book fits
   640 at 1280. Layout only; no figure changes.

3. **Weak test — the wrap at 360 px is never exercised.**
   `test/polish_finance_shots_test.dart` "chart of accounts at 1280, its ledger
   popup and new account" opens `account-row-bank_main`, whose longest voucher
   text ("Customer Receipt — Bank transfer received · Ref: ZZ-7781", ~330 px) is
   under the cap, so the `≤ 640` assertion only proves the flex removal, not the
   `ConstrainedBox(maxWidth: 360)` wrap. Open `account-row-ar` instead (or as
   well): its ledger carries `_longNarration` (t1). Note that today that table
   measures 646.8 px, so the assertion would fail until item 2 is done — which is
   the point.

4. **Weak test — the ledger title fix on a phone is pictured, not asserted.**
   6415c14 moves the balance under the account name below 560 px
   (`admin_finance.dart:6552–6568`); reverting only that part would not fail any
   assertion (the old Row did not overflow, it folded the name onto four lines).
   A one-line check that the balance `Text` sits below the title `Text` at 390
   (`getTopLeft(balance).dy > getBottomLeft(title).dy`) would pin it.

##### Notes

- **Capability:** nothing removed. Voucher popup keeps close icon + Close, Print
  voucher, Costs and vendors, Edit invoice, Void entry (probe found Close / Print
  voucher / Void entry and the close icon inside the dialog at 320–1920; pictures
  `voucher-view-popup-after-{1280,390}.png`). Under 420 px of entry width the
  table shows one AMOUNT (PKR) column; each line still carries its own amount and
  the Dr / Cr pill (`admin_finance.dart:1946–1960`, unchanged) says the side, so
  nothing is lost: probe found "Dr", "Cr" once each and the amount 3× (two lines
  + total) when narrow, 4× (plus two "—") when wide; DEBIT (PKR) / CREDIT (PKR)
  return at 600 and 768. Ledger popup keeps Excel / PDF / Close at every width.
- **Money logic:** every hunk is layout/wording. The three places that moved an
  expression (`_rs(accountDisplayBalance(account, txns))` into `balance`,
  `_n.format(t.amountPkr)` into `amounts(...)`, the subtitle `join`) carry the
  same expression; `where((s) => s.isNotEmpty)` only drops empty strings. No
  permission, gate or profit visibility touched (`finPermsProvider`,
  `canEditStatementEntries` untouched).
- **Other widths:** no overflow at 414 / 600 / 768 / 1024 / 1280 / 1920 on any
  probed screen or popup (New Account and New Customer included, which the base
  overflowed by 71 px at 320). At 320 (below the brief's 360) the dashboard still
  overflows by 6.4 px somewhere outside the fixed `_row`; the base overflowed
  twice there (78 px + 6.4 px) — the fix removed the 78 px one.
- **Dark palette:** the diff uses only `cc.*` colours (`cc.ink800`,
  `cc.textTertiary`, `cc.line`, `cc.onAccent`); nothing hardcoded
  (`ConsolePalette.light` / `.night` in `lib/core/design/console_palette.dart`).
- **Test quality:** each commit reverted alone fails exactly its tests —
  a405adf → dashboard 390/360; 51eaf51 → chart 390/360 + customers 390/360;
  3addd7f → customers 1280/390/360; b320180 → vouchers 390/360; 48bf37b →
  vouchers 390/360; 6415c14 → chart 1280/390/360; 29c1778 → document branding
  ×3. Two green runs, 16–20 s. Dates are fixed (Dec 2026); the only `DateTime.now()`
  on screen (dashboard "As of", "this month" figures, aging) is not asserted.
  Fonts from `assets/google_fonts/`, pictures under `build/test-output/polish/area1/`.
  Bounded `_settle` (12 × 50 ms) instead of `pumpAndSettle` — good.
- **Rules:** no excluded file touched (`git diff --stat`: 2 lib files + 1 test);
  made-up data only (`ZZ …`, `example.test`, `+92 300 000000x`, `ZZ0000001`);
  trailers exactly as the brief (`Co-Authored-By: Claude Fable 5.1 …` +
  `Claude-Session: …session_01CCsGJbXHVxJsPDu6oq8C2V`); no model identifier in
  code, comments or file names; commit messages in the repository's voice.
- **Cosmetic:** at 390 the popup heading "Vendor Bill · MF-INV-20261218-0001-COST-1"
  breaks the reference mid-token ("MF-IN / V-20261218-0001 / -COST-1",
  `voucher-view-popup-after-390.png`) — readable and far better than before,
  but the reference could go on its own line in `AppType.h3()`.
- **Design decision, not a defect:** a Travel Agent row does not open the
  statement dialog (`admin_finance.dart:3757–3761`, owner 20 Dec); my probe
  first mistook that for a missing door.
- The agent's "not fixed" list is reasonable: the AlertDialog footer stacking on
  a phone is platform-wide; the register's one-line narration opens whole in the
  popup; the other `isExpanded`-less dropdowns are in other areas' files.


---

## Area 2: Invoices, Quotations, Receipts, Credit notes, Documents

Pictures: `tool/polish-pictures/invoices/`.

### Area 2 — Invoices, Quotations, Receipts, Credit notes, Documents

Branch `polish/area2`, worktree `/home/user/wt/area2`. Shots test:
`test/polish_invoices_shots_test.dart` (57 pictures, BEFORE taken).
Commits on `polish/area2` (oldest first): 148f540 invoice detail wraps +
Status filter + DetailRow; 9eed40c combined receipt; 9786fef shared numbers;
2c2ca98 costs box; 3aba68a badge row; 45a1e5b bookings buttons; 5c38127
masters plural + builder type name; 8379881 documents; 2d9fb69 send email;
f0e0a63 the shots test. Every fix's test lives in
`test/polish_invoices_shots_test.dart` (the test named per screen below).

#### Screens audited

##### Invoice list (`lib/features/admin/admin_invoices.dart` AdminInvoicesSection)
- Finding: the Status filter shows the raw status keys ("Status: unpaid",
  "partial", "cancelled") where every other filter reads in sentence case.
  Status: fixed in 148f540
  Test: `test/polish_invoices_shots_test.dart` "invoice detail dialog at …"
- Finding (1280×800): eighteen toolbar buttons wrap into five rows and,
  with the Accounts "Waiting for Accounts" card, push the table below the
  fold on a small laptop. Nothing may be removed, and SectionToolbar is a
  shared component other areas also rely on. Status: not fixed — recorded
  for the lead; a "Reports and tools" overflow menu in SectionToolbar for
  past-N actions would be the one root-cause fix, and it touches a shared
  component mid-audit.
- Finding (390/360): the toolbar strip + New Invoice + posting-queue card
  take the first two screens before the table; same cause as above.
  Status: not fixed — same reason.
- Finding: "raised by unknown" in the posting queue when `createdBy` is
  empty: wording is acceptable (data missing), not a layout fault.
  Status: no change.

##### Invoice detail dialog (`admin_invoices.dart` _InvoiceDetailDialog)
- Finding: the title pill prints the raw status ("partial", "unpaid") in
  lower case while the list and the peek print it in capitals.
  Status: fixed in 148f540
- Finding (390): fifteen actions (icon tools + text buttons) in
  `AlertDialog.actions`; the OverflowBar stacks them one per line on a
  phone, so the footer is taller than the content. Status: fixed in 148f540 — the
  icon tools go into one Wrap child so they share lines; nothing removed.
- Finding: DetailRow hides empty values, so "Payment method"/"Against
  invoice" vanish when empty rather than printing blank — good.
- Finding (390): DetailRow (shared, `widgets/admin_ui.dart`) keeps a 150 px
  label column on a phone, leaving the value 110 px: the invoice number
  broke in two ("MF-INV-202612 / 16-0005"). Status: fixed in 148f540, then
  REPAIRED in 1a2db17 (review round): the LayoutBuilder was an intrinsic-size trap and
  narrowed every desktop quick view's label; the row now reads the window
  (150 px on a laptop and in the desktop peek, 96 px under 420, label above
  the value under 300). Test: "DetailRow lays out inside IntrinsicWidth at …".
- Finding (320): line items `Row(Expanded(title), price)` overflowed by
  7/33 px (review round). Status: fixed in 080a3a4 — on a phone the price sits under
  the title. Test: "invoice detail dialog at 390.0" (price one line).
- Finding (1280): with the action Wraps the dialog stretched to the screen
  edge (a Wrap takes all the width an OverflowBar offers). Status: fixed —
  both Wraps are held to dialogWidth(560).

##### Receipt detail (same dialog, kind = receipt)
- Same as above; Edit is offered and explains when Accounts must do it.

##### Invoice editor (`admin_invoices.dart` showInvoiceEditor)
- Fine at 1280 and 390: close icon in the header, Cancel/Save in the
  footer, totals pinned. No fault found.

##### Receive payment (`receive_payment_dialog.dart`)
- Fine at both widths (EntryDialogShell: close icon + Cancel). The balance
  line reads "PKR —" until an amount is typed; acceptable placeholder.

##### Receipt edit (`receipt_edit_dialog.dart`)
- Fine; Cancel/Save present, fixed 420 width is clamped by the dialog.

##### Receive for several invoices (`combined_receipt_dialog.dart`)
- Finding (390): each invoice row is `Row(checkbox, Expanded(number), 128px
  share field)`; on a phone the number wraps mid-word
  ("MF-INV-20261219-000 / 2"). Status: fixed in 9eed40c — number line gets room
  (share field below the text on narrow widths via the console's
  AdaptiveRow idiom).

##### Excess Amount (`excess_allocation_dialog.dart`)
- Fine; Close present. Date printed as 19/12/2026 while the console
  elsewhere prints "19 Dec 2026" — minor, not changed (money narration
  text is read by Accounts; a wording-only change, low value).

##### Shared numbers (`invoice_duplicates_dialog.dart`)
- Finding: a ledger entry with no reference prints "sale null · PKR …"
  (raw `null`); the status prints raw ("unpaid"). Status: fixed in 9786fef
- Finding: fixed `width: 760` content instead of `dialogWidth`; clamped by
  the dialog so no overflow, but made consistent. Status: fixed in 9786fef

##### Costs and vendors (`invoice_costs_dialog.dart`) — layout only
- Finding (390): the "Cost every service … in one go" box is a Row with
  the explanatory text squeezed to one character per line beside the
  "Enter all costs at once" button. Status: fixed in 2c2ca98 — AdaptiveRow (text
  above the button on narrow widths).
- Finding (390): each service card is `Row(Expanded(text), Add cost)`; the
  title wraps to five lines beside the button. Readable, so not changed
  (the row has conditional button sets; a stacked variant is a larger
  change than the audit's budget allowed). Recorded.
- Finding: a transport line on an Umrah invoice shows category "Hotel" in
  the services list (costing mechanism's service detection) — not mine;
  recorded for the lead (costing mechanism is out of scope).

##### Service form (`invoice_service_form.dart`)
- Fine at both widths; Cancel/Add to invoice present.

##### Add travellers to the invoice (`traveller_invoice.dart` BillTravellersDialog)
- Fine; "Go back" closes. Large empty list area at 1280 (fixed-height
  list) — cosmetic, not changed.

##### Travel details (`invoice_travel_details.dart`)
- Collapsed card; fine.

##### Quotation list (`quotation/admin_quotation_list.dart`)
- Finding (390/360): RenderFlex overflow (13–85 px) in the row badges:
  `QuotationBadgeRow` with `max` set uses a Row, which cannot give on a
  phone card. Status: fixed in 3aba68a in `quotation_detail.dart` (Wrap).
- Finding (390): five StatCards stack to a full screen before the first
  row; shared StatCard behaviour, not changed (recorded).
- Row actions: a labelled "Actions" menu with Open, detail, PDF, share —
  View/Edit discoverable. Good.

##### Bookings & vouchers (`quotation/admin_quotation_bookings.dart`)
- Finding (390 and 1280): the three row buttons sit in
  `SizedBox(width: 520, FittedBox(scaleDown, Row))`; on a phone card they
  shrink to illegible slivers, and the FittedBox also breaks their text in
  the table. Status: fixed in 45a1e5b — a Wrap of the three buttons.
- Finding: the same three buttons set a bare `TextStyle(fontSize: 12.5)`,
  dropping the font family: their labels printed in the browser's default
  face beside Inter everywhere else (glyph boxes in the test picture).
  Status: fixed in c112fbc.
  Test: `test/polish_invoices_shots_test.dart` "bookings & vouchers tab at …"

##### Rate masters (`quotation/admin_quotation_masters.dart`)
- Finding: "1 rows in this system". Status: fixed in 5c38127 (plural).

##### Quotation builder (`quotation/admin_quotation_builder.dart`)
- Finding (390): the quotation type name is cut to "Umrah …" (maxLines 1)
  in the type card, the one line that says what is being quoted.
  Status: fixed in 5c38127 (two lines allowed).
- Finding (1280): the Summary card's "Valid until" row is hidden under
  the Continue/Save draft buttons. Status: not fixed — the 8,300-line
  builder's summary panel needs a careful read; recorded for the lead
  with file:line below.

##### Quotation detail (`quotation/quotation_detail.dart`)
- Fine at both widths: close icon, refresh, badges wrap, tabs scroll.
- Finding: dates print as ISO (2026-12-01) rather than "1 Dec 2026" as
  the rest of the console. Not changed (module-wide convention; many
  places, low value, risk of inconsistency within the module).

##### Vendor costs to post (`quotation_detail.dart` QuotationWorkDialog)
- Fine; close icon present.

##### Quotation profit (`quotation/quotation_profit.dart`)
- Finding: the row title ellipsises the customer ("ZZ Noo…") at 1280 to
  keep one line. Minor; not changed (column width trade-off, CEO-only).

##### Quotation conversion (`quotation/quotation_conversion.dart`)
- The "By employee" table scrolls sideways with no visible scrollbar at
  1280 (last column cut at the dialog edge). Minor; not changed.

##### Confirm quotation (`quotation/quotation_confirm.dart`)
- Fine: "Not yet" closes before, "Done" after. No change.

##### New quotation flow, New agent dialog, Agent picker, PDF actions
- Fine at both widths. Compact PDF actions is a tooltipped menu button.

##### Document library (`documents/document_library.dart`, `document_widgets.dart`)
- Finding: the Drive card says "2048.0 MB of 15360.0 MB used" — sizes
  over a gigabyte print in megabytes. Status: fixed in 8379881 (`docSize` gains GB).
- Finding: a row's line repeats the party ("… invoice MF-INV-… · ZZ Ahmed
  Test · ZZ Ahmed Test") because the link label already ends with the
  party name. Status: fixed in 8379881
- Finding (390): the audit-trail rows are `Row(150px, 150px, Expanded)`;
  on a phone the text column has no width. Status: fixed in 8379881 (stack).
- Finding (390): file names ellipsise to one line ("passport-zz000000…");
  the name is the record's identity. Status: fixed in 8379881 (two lines on a
  phone).

##### Send by email / Bulk send (`widgets/send_email_dialog.dart`, `bulk_send_email_dialog.dart`)
- Finding (390): the first field's floating label ("To") is clipped by the
  top of the scroll view. Status: fixed in 2d9fb69 (top padding in the scroll).
- Close is "Go back" in both — the console's own word; fine.

##### File viewer (`widgets/file_viewer.dart`)
- Fine: close icon, zoom, download, WhatsApp. (The BEFORE picture shows a
  decode error because the test's sample PNG was invalid; test fixed to
  use a real asset.)

##### File ready sheet (`core/utils/export/file_ready_sheet.dart`)
- Four actions stack one per line on a phone by design
  (`actionsOverflowDirection: down`, fresh-tap buttons). Not changed.

##### PDF menu button (`widgets/pdf_menu_button.dart`)
- Fine; tooltip, three labelled entries.

#### Review round (lead's repair list)
1. DetailRow window-based (see above) — fixed in 1a2db17.
2. BEFORE pictures of invoice/receipt detail regenerated at 8b73a48 in a
   throw-away worktree (`invoice-detail-before-*`, `receipt-detail-before-*`),
   and the fix assertions now follow the shot — fixed.
3. Line items at 320 — fixed in 080a3a4.
4. Assertions strengthened: To label on screen, two-line file name and the
   stacked trail row (with `document-trail-*` pictures), receipt-detail fix
   assertions, DetailRow intrinsic test — done in 40e4414 (befores regenerated in the same round).
Nits: trail-row comment corrected; no leading " · " on a bare ledger line — d3b842e.

#### Findings in excluded files (for the lead)
- `lib/features/admin/widgets/admin_ui.dart:457` SectionToolbar — the
  Invoices toolbar carries 18 actions; past ~8 the wide layout wraps into
  five rows and pushes the table off a 1280×800 screen. Suggested fix: a
  shared "More" overflow menu (MenuAnchor, the console already uses it in
  admin_hotel_desk.dart:2628) for actions past N on wide layouts; nothing
  removed. (Shared component — left to the lead to schedule.)
- `lib/features/admin/invoice_costs_dialog.dart` (costing mechanism): a
  Transport line on an Umrah invoice is labelled "Hotel" in SERVICES ON
  THIS INVOICE (service detection by invoice dept, not by line heading).
- `lib/features/admin/quotation/admin_quotation_builder.dart` Summary
  card: the "Valid until" row is covered by the Continue/Save draft
  buttons at 1280×800 (see quotation-builder-before-1280.png).
- `lib/features/admin/widgets/admin_ui.dart` StatCard rows: five cards
  stack to a full phone screen above the Quotation list.

#### Pictures
`build/test-output/polish/area2/` — `<screen>-<stage>-<width>.png` for
stage before/after; screens: invoices-list (1280/390/360), invoice-detail,
receipt-detail, invoice-editor, receive-payment, receipt-edit,
combined-receipt, excess-allocation, shared-numbers, invoice-costs,
service-form-visa, bill-travellers, travel-details, quotation-list
(1280/390/360), quotation-bookings, quotation-masters, quotation-builder,
quotation-detail, quotation-confirm, quotation-new-flow, new-agent,
quotation-pdf-actions, quotation-work, quotation-profit,
quotation-conversion, quotation-agent-picker, document-library, send-email,
bulk-send-email, file-viewer, file-ready-sheet, pdf-menu-button (1280 only
where noted).


### Reviewer report, area 2

#### Review — Area 2 (Invoices, Quotations, Receipts, Credit notes, Documents)

**Verdict: READY** (no regression, no lost capability, no rule break; four
Should-fix items, the first two cheap and worth doing before the owner sees it).

Branch `polish/area2`, worktree `/home/user/wt/area2`, 11 commits on 8b73a48
(148f540 … c112fbc). Worktree left clean; probes deleted; the agent's AFTER
pictures were regenerated at HEAD by the last run.

##### What I ran (evidence)

- `flutter analyze lib test` → No issues. Every `tool/build/check_*.mjs`
  (bundle size excepted) → green.
- `flutter test test/polish_invoices_shots_test.dart` at HEAD, twice:
  61/61 passed, 29 s and 25 s (not slow, not flaky; env var POLISH_STAGE
  only; writes under build/ only; no clock/locale/host paths).
- Same test with `lib/` reverted to 8b73a48: 18 failed / 43 passed. The 18
  are exactly the fix tests (invoice detail 1280+390, shared numbers ×2,
  combined receipt 390, invoice costs 390, quotation list 390+360, bookings
  ×2, masters ×2, builder ×2, document library ×2, send by email ×2). Every
  fix has a test that fails without it.
- Action census probe (invoice/receipt detail dialog, every fixture state:
  partial, unpaid, paid, cancelled, SAR unpaid, receipt; widths 1280 and
  390), HEAD vs 8b73a48: the set of buttons and their enabled state is
  IDENTICAL in all 12 cells (7 icon tools + Attach file + Payments and
  status / Quotation record / Costs and vendors / Edit / Receive payment /
  Cancel invoice / Delete / Close, each gated the same way). At base the
  dialog overflowed by 2–107 px at 390 in four states and by 46 px at 1280
  for the partial invoice; at HEAD no fault in any cell.
- Other widths (320, 414, 600, 768, 1024, 1920) through a copy of the
  agent's test: 163 passed; the 4 failures are at 320 (two pre-existing,
  see Should fix 3) and two probe-assertion artefacts (blurb > 200 px at a
  192 px dialog; "no FittedBox" at 600 where the table is still a table).
- DetailRow mechanism probe: under a tight-width `SizedBox` the label is
  96 px at 300 px and 150 px at 500 px, no fault; under `IntrinsicWidth`,
  `IntrinsicHeight`, `Table(IntrinsicColumnWidth)` and a bare
  `AlertDialog(content: Column([DetailRow…]))` it THROWS (LayoutBuilder
  has no intrinsics). Every current caller checked, see Should fix 1.
- Regression set, 38 existing test files touching the changed files and
  every DetailRow caller (invoice_table, combined_receipt, duplicates,
  bulk/send email, quotation_detail/phase1/phase2, hotel/transport dialogs,
  visa_travel_report, lead_ownership, booking_crm_table, console_dashboards,
  app_table_widget, general_entry_voucher, lists_phone, booking_documents,
  …): 736 passed, 1 skipped, 0 failed (240 s).
- `golden_console_test`: fails identically with `lib/` at 8b73a48 and at
  HEAD (list 66.10 % both; dark 8.66 % vs 8.69 %; peek 66.86 % vs 66.87 %)
  — environment-pinned, not counted. The ~1,900 px delta in the peek
  golden is the DetailRow label change inside the 380 px quick-view panel
  (Should fix 1).
- Rules: `git diff --stat 8b73a48..HEAD` touches 13 lib files + 1 test, none
  on the exclusion list; every lib hunk is layout/wording (read all); no
  amount/rounding/posting/permission expression changed; no visibility
  widened; no `Colors.*`/`Color(0x` added (dark palette safe); test data
  all ZZ names, `example.test`, `+92 300 000000x`, `ZZ000000x`; all 11
  commits end with the two exact trailer lines; no model identifier in code
  or file names.

##### Must fix

None found.

##### Should fix

1. **DetailRow's LayoutBuilder is an intrinsic-size trap and it also changes
   every desktop quick view** — `lib/features/admin/widgets/admin_ui.dart:1131-1150`.
   Evidence: the probe above throws under IntrinsicWidth/IntrinsicHeight/
   intrinsic Table/bare AlertDialog column (in release it would instead
   report 0 intrinsic width and let an IntrinsicWidth dialog collapse).
   No current caller is hit: every AlertDialog host wraps DetailRows in a
   tight-width box (admin_leads.dart:1421, admin_finance.dart:2065,
   visa_travel_report.dart:660, management_reports.dart:244,
   finance_statement.dart:2079, lead_ownership_widgets.dart:111,
   booking_detail.dart:145, ops/transport_dialogs.dart:370,
   ops/hotel_dialogs.dart:186/283/437), and the peeks live in a 380 px
   side panel (app_table.dart:684) or a bottom sheet. But that 380 px panel
   (inner ≈ 356 px < 420) now gets the 96 px label on EVERY desktop quick
   view — bookings CRM, leads, hotel desk, invoices — a visible change
   outside area 2 made through a shared leaf widget (hence the peek-golden
   delta). Suggested: read the window instead of the box, with the
   console's own idiom `context.isCompact` (`AdminBreakpoints.compact` is
   already 420, admin_responsive.dart:50): same phone result, no intrinsic
   hazard, desktop peeks unchanged. If the LayoutBuilder stays, say so in
   a doc comment on DetailRow and keep the threshold under 340.
2. **No BEFORE picture of the headline fix.** `build/test-output/polish/area2/`
   has `invoice-detail-after-*` and `receipt-detail-after-*` only (every
   other screen has its pair). Cause: `test/polish_invoices_shots_test.dart:938-946`
   asserts the Status filter wording before `_shot`, so a `POLISH_STAGE=before`
   run fails before the picture is written; the receipt test shares the
   `Open` path at base. The owner is to see staff-visible changes in
   pictures first; the biggest one (15 footer actions) has no before.
   Move the fix assertions after the shot (as every other test does) and
   regenerate the two befores at 8b73a48.
3. **320 px, same dialog the agent reworked (pre-existing, not a regression):**
   `admin_invoices.dart:1397-1416` line-item `Row(Expanded(title), Text(price,
   softWrap: false))` overflows right by 6.7 px (invoice) and 33 px (receipt)
   at 320 (content 192 px); and the DetailRow value is 96 px there so the
   number still breaks ("MF-INV-2026 / 1216-0005"). A `Flexible` on the
   price text (or wrapping qty × price on a second line) and stacking the
   label above the value under ~300 px would finish the job. 360/390/414
   are clean.
4. **Weak or missing assertions** in `test/polish_invoices_shots_test.dart`:
   send by email (1446-1455) asserts only `scroll.padding.top >= 8`, not that
   the "To" label is on screen (I confirmed it is, from the HEAD picture —
   assert the label's top >= the scroll view's top instead); the document
   trail-row stack and two-line file name (8379881) have no assertion, only
   "no fault" (`document_widgets.dart:693`, `document_library.dart:401`);
   receipt detail has no fix assertion at all.

##### Notes

- Invoice detail at 1280 is ~950 px wide, not 560: `AlertDialog.actions` is
  an OverflowBar and lays the two Wraps side by side when they fit, and the
  dialog's IntrinsicWidth sums them (tools ≈ 336 + actions clamped 560).
  Before it was ~1200 px (stretched to the screen). The content is
  DetailRows, line items and totals — no table columns, nothing hidden —
  titles just wrap sooner. The footer reads icons bottom-left, named
  actions in two right-aligned rows (see `invoice-detail-after-1280.png`).
  The commit's "held to the document's width" is true per Wrap only.
  Between ~1000 and 1024 px the bar flips to two stacked rows; probe clean
  at 1024, 768, 600, 414, 1920.
- Status filter: `items` are still the raw keys and `_status` is compared
  raw (`admin_invoices.dart:213-215`), so filtering works for every status;
  only `display` changed. No test or owner doc expected "Status: unpaid"
  (grep of test/, docs/, tool/); check_glossary is green. Title pill now
  `RECEIPT` / `UPPERCASE`, matching the list (1145) and peek (862).
- docSize (`lib/data/document_vault.dart:41`): exactly 1 GiB → "1.0 GB"
  (>=, correct); 1 GiB − 1 B prints "1024.0 MB" (cosmetic). No existing
  test referenced docSize; three other callers unchanged in meaning.
- "1 row" plural: correct; test asserts both forms.
- Bookings & vouchers buttons: `AppType.button().copyWith(fontSize: 12.5)`
  (Inter w600). In the table the slot is an unbounded Row inside
  `SizedBox(actionsWidth: 560)` → the old 520 px FittedBox path, unchanged;
  on the phone card the slot is AppTable's own Wrap (app_table.dart:1485)
  → finite width → the new Wrap. LayoutBuilder there is safe (no intrinsic
  parent). At 600 the table scrolls sideways to the actions, as before.
- QuotationBadgeRow is now always a Wrap: at 1280 the fixture renders
  pixel-identical before/after; in a narrow desktop cell many badges will
  now take two lines (row taller) instead of overflowing the cell clip.
- document_library.dart:401 comment says time and name "share a line"; the
  AdaptiveRow Column actually stacks all three (time / name / words). The
  result is fine; the comment is wrong.
- invoice_duplicates_dialog.dart:54: when both `voucher` and `refNo` are
  empty the entry line starts with " · ". Edge case only.
- Quotation builder "Valid until" (agent's not-fixed item): it sits in a
  pinned-actions scroll region by design (builder 2196-2208, 2026-12-06),
  so it is reachable, not hidden; a `Scrollbar` or `_summaryTop` first in a
  shorter rail would make that visible. Leaving it was reasonable.
- Agent's other not-fixed items (18-button toolbar in SectionToolbar,
  StatCard stack on phones, ISO dates in quotation detail, profit title
  ellipsis, conversion table scrollbar) are correctly recorded for the lead;
  none has a one-line safe fix inside this area.
- Bulk send dialog: no first-field floating label (its body starts with
  text), so the send-email padding fix has no missed sibling there.


---

## Area 3: Booking CRM, Travellers, Traveller Register, Visa tracking, boards, ticketing

Pictures: `tool/polish-pictures/bookings/`.

### Area 3 — Booking CRM, Travellers, Traveller Register, Visa tracking, operations boards, ticketing desk

Worktree `/home/user/wt/area3`, branch `polish/area3`.
Shots test: `test/polish_bookings_shots_test.dart` — every screen and dialog of the area at 1280
and 390 (the CRM table, the two boards and group tickets also at 360), with invented ZZ data and
no database. It records every layout error, requires a Close on every dialog, and writes
`build/test-output/polish/area3/<screen>-<stage>-<width>.png`.
Commits on `polish/area3` (one topic each):
- 461e7c8 Booking CRM: what needs doing is read in full, the number whole, the pills wrap (+ the shots test)
- 8ea46d7 Booking detail reads on a phone: service names whole, buttons under the words
- aef6eb0 Add booking fits a phone's dialog; Close says Close (+ reports dialog tooltip)
- e4d8b2c Missing travel dates: the sentence whole on a phone; titles and card labels in two lines
- 3ff93a4 Visa rows read on a phone; the editor's switches show their press
- c3b245b Group tickets lay out on a phone
- 780d888 The timeline lane sheet has a Close
- 30a8fce Traveller Register rows say the account on a phone
Repair round (reviewer verdict NEEDS REPAIR), commits listed in the final report.
The shots test's Firestore query stub and its event channel are removed in `tearDownAll`.
Status lines below: "fixed" = in the commit of that file's topic above.

##### Booking CRM list (`lib/features/admin/admin_booking_crm.dart`)
- Finding: "Needs doing" narration ellipsised in the table (1280 "Ticketing time limit PA…") and in the phone card (390 "Ticketing time limit PAS…"); the cell forced one line and had no tooltip, so on a phone it could never be read.
  Status: fixed — 3 lines in the card, 2 in the table, whole text as a tooltip. REPAIR ROUND: the tooltip only on rows with more than one problem (one problem fits its lines).
  Test: shots test "W 390.0 / 1280.0: the list, needs attention and all bookings" (paragraph not cut, tooltip present).
- Finding: Booking number column cut to "MF-BKG-261…" at 1280 (flex column; `minWidth` only sets the floor before the table scrolls, not the share).
  Status: fixed — REPAIR ROUND: the first fix (150 px) left five of six numbers cut, Inter's digits being proportional. Now 168 px, tabular digits, one line in the table and two in a phone card.
  Test: shots test, both lenses, every number on the screen asserted whole (`numbersWhole`).
- Reviewer: the "no sideways scroll at 1280" claim was false (the table scrolls regardless). Assertion dropped; Travel date back to 104.
- Finding: Actions column header read "Acti…" when the login cannot delete (width 56).
  Status: fixed — width 72 (80 and a 168 number column pushed the laptop table into a sideways scroll; 72 + 150 keep it on one screen, asserted at 1280).
  Test: same test at 1280 ("Actions header cut").
- Finding (also forwarded by the lead, #3): Status cell is a Row of two pills; in the phone card the stage pill was cut to "CONFI…"/"CO…" beside READY at 390/360.
  Status: fixed — REPAIR ROUND: the Wrap is used only under 600 px (the phone card); in the table the cell keeps its specified Row with the Flexible stage pill inside 228 px (`test/booking_days_local_test.dart` is that contract and passes unchanged).
  Test: shots test ("status pill cut") + booking_days_local_test.
- OK as is: header icon buttons carry tooltips; the phone filter sheet has a drag handle and a "Show bookings" button.

##### Booking detail dialog (`lib/features/admin/booking_detail.dart`)
- Finding: at 390 the dialog was unusable — each service ListTile's trailing button row (Voucher, Umrah voucher, e-mail, edit) took the width, the service name wrapped one letter per line ("A i r t i c k e t") with overflow stripes; the title Row (name + pills) overflowed 20–24 px on every line; the SERVICES header's button Row overflowed 59 px.
  Status: fixed — title is a Wrap; below 600 px the actions go under the words (no ListTile trailing); header buttons in a Wrap.
  Test: shots test "W 390.0: the booking detail dialog" (no layout error, service name wider than 50 px).
- Finding: the way to edit a service line is a tap on the tile, hinted only by a bare 15 px pencil with no tooltip.
  Status: fixed — tooltip "Edit this service".
  Test: same test (`find.byTooltip('Edit this service')`).
- Finding: deadline editor icon buttons had no tooltip (pick a date, remove).
  Status: fixed — "Pick a date", "Remove deadline". REPAIR ROUND: the detail test now opens the service editor from the tile and asserts both tooltips (picture `booking-service-editor`).
- Finding (reviewer, must fix): for a booking WITHOUT an invoice at 390 the MONEY panel laid "No invoice raised yet…" one letter per line beside "Raise customer invoice"; at 360 the Row overflowed 15 px.
  Status: fixed — `_SentenceAndButton`: below 560 px the button goes under the sentence (same pattern as the banner).
  Test: shots test "the booking detail for the owner, no invoice yet" at 1280/390/360 (sentence wider than 150 px, button present).
- Finding (reviewer, must fix): the DOCUMENTS header (title + "Pass all N" + pill + Spacer) overflowed 85 px at 390 / 115 px at 360 inside the dialog (~290 px).
  Status: fixed — Wrap (`booking_documents_panel.dart`).
  Test: same owner test ("Pass all N" present, no layout error).
- Reviewer: the COSTING header (`booking_costing.dart:165`) overflow is area 4's Wrap on the merged branch; not touched here. The owner test sets that file's errors aside by name and says so.
- Detail dialog now also pictured at 360.
- Finding: the HISTORY panel listens to Firestore directly (no provider), so no test could mount the dialog without a Firebase app. Not a user-facing defect; noted for the lead. The shots test answers the query channel with a silent stream.

##### Add booking (quick add) (`lib/features/admin/booking_quick_add.dart`)
- Finding (also forwarded by the lead, #2): at 390 and 360 the form column is a fixed `SizedBox(width: dialogWidth(context, 620))` inside a Row while the AlertDialog content only has the window less 40+40 insets and 24+24 padding → 80 px overflow, every field cut on the right. (An Expanded is not possible: the AlertDialog measures its content with IntrinsicWidth.)
  Status: fixed — the width is the smaller of `dialogWidth` and the room the dialog really has.
  Test: shots test "W 390.0: the quick-add form" (no layout error).
- Finding: the header close icon had no tooltip.
  Status: fixed — "Close". Test: same test (`find.byTooltip('Close')`).
- Finding: at 390 the B2C/B2B segmented buttons break their labels mid-word ("B2C · Cu / stomer").
  Status: fixed — REPAIR ROUND: under 400 px the two segment icons go; the labels are unchanged. Test: quick-add scene, "B2C · Customer" not cut at 390/360.
- Reviewer: the service form's Class dropdown (`booking_service_form.dart:131`, 1.3 px at 360) is `isExpanded` on the merged branch (5dfb101, the lead); not re-applied here. The quick-add scene now runs at 360 too and sets that file's error aside by name.

##### Reports dialog (`booking_reports_panel.dart`)
- Finding: the close icon had no tooltip (the only way out of a `Dialog`).
  Status: fixed. Test: shots test "the reports dialog" (`_expectClose`).

##### Calendar, Departures, Documents panel, Missing travel dates badge
- No layout error at 1280/390; pictures taken. Departures opens in its own dialog (`showBookingDepartures`) with Close.

##### Missing travel dates banner (`widgets/missing_travel_dates_alert.dart`)
- Finding: on a phone the banner's button took the width and the sentence ("… have NO TRAVEL DATES — open the row …") was laid out one letter per line (seen on Visa Travel & Return Tracking at 390).
  Status: fixed — below 560 px the button goes under the sentence.
  Test: shots test "W 390.0: visa travel tracking and a traveller" (sentence wider than 180 px).

##### Section titles (`widgets/admin_ui.dart` SectionToolbar — shared)
- Finding: the title Text has `overflow: ellipsis` and no `maxLines`, which the engine renders as ONE line, so "Visa Travel & Return Tracking" (and any long section title) ends in dots on a phone.
  Status: fixed — `maxLines: 2` (4-line change; area 6's AdminPanel change in the same file is NOT on this branch).
  Test: same visa travel test ("title cut").

##### Panels and ListTile ink (`widgets/admin_ui.dart` AdminPanel — shared)
- Finding: every ListTile inside an AdminPanel reports "ink splashes may be invisible" (the panel's coloured box sits between the tile and the Material): hover/press feedback swallowed; in debug the Group Tickets list cascaded into "RenderBox was not laid out" at 390.
  Status: fixed by area 6 (admin_ui.dart AdminPanel). My shots test sets that one debug report aside by its own words, as `test/currency_rates_screen_test.dart` does, so it is green before the merge.
- The visa editor's `_sectionCard` (admin_visas.dart) had the same pattern for its two SwitchListTiles: fixed there with the same see-through Material. REPAIR ROUND: the visa editor scene counts the ink report (filter off) and asserts none comes from a SwitchListTile.

##### Traveller Register, traveller lists, pilgrims panel/editor, traveller timeline
- No layout errors at 1280/390; every dialog has Close/Cancel/Go back; pictures taken.
- Finding: a register row's second line ("Male · ZZ Noor Travels · Umrah visa · Invoice … · Booking …") was one line with dots at 390.
  Status: fixed — REPAIR ROUND: four lines under 600 px (two were not enough for the invoice and booking numbers). Test: shots test "the Traveller Register" at 390 (`_cut` false on that line).
- Note: the traveller lists dialog's account picker is a search field (`widgets/search_picker.dart`, excluded), so the shots test pictures the dialog before an account is chosen.

##### Visa tracking (`admin_visas.dart`)
- Finding: at 390 a visa row's title Row (country + POPULAR + Visible) overflowed 43 px and the three trailing buttons left the country no room ("Unit…", "Processing: 3 to …").
  Status: fixed — title Wrap; below 600 px the buttons go under the words and the two description lines may take two lines.
  Test: shots test "W 390.0: visa tracking and the visa editor" (no layout error).

##### Visa travel tracking (`visa_travel_report.dart`)
- Banner and title findings above. Rows and the traveller dialog: no layout error; dialog has Close.
- Finding: the 148 px stat cards cut their label ("Returning within 7 d…").
  Status: fixed — two lines. Test: shots test "W 390.0: visa travel tracking…" ("card label cut").

##### Transport dispatch, trip dialog, drivers, hotel check-ins, stay dialog (`ops/*`)
- No layout errors at 1280/390/360; dialogs have Close/Go back.
- Finding: the timeline lane sheet (`ops/transport_timeline.dart` `showTimelineLaneSheet`, phone Calendar view) had no Close — swiping down or back was the only way out.
  Status: fixed — Close icon in its header.
  Test: shots test "W 390.0: transport dispatch, a trip and the drivers" (opens the lane, `find.byTooltip('Close')`, closes it; picture `transport-lane-sheet`).

##### Group tickets (`admin_group_tickets.dart`)
- Finding (lead #1, highest): at 360/390 the ticket ListTile fails to lay out — "Trailing widget consumes the entire tile width" (owner: price + 5 buttons), title Row overflow 132 px, seats Row 133 px.
  Status: fixed — headline + chips in a Wrap; seats meter Flexible; below 600 px the price column and the buttons go under the words (no trailing).
  Test: shots test "W 360.0 / 390.0: group tickets and the editor" (owner login; no layout error).
- Finding: the meta line ("Departs … · Returns 2027-01-…") was one line with dots on a phone.
  Status: fixed — two lines under 600 px.
- Finding: in the editor at 360 the "Class" dropdown overflowed 1.6 px (not `isExpanded`).
  Status: fixed — both dropdowns `isExpanded`.
- Lead #4 (segment "×" remove icons without tooltip): checked — `IconButton(tooltip: 'Remove segment', …)` is already there (admin_group_tickets.dart ~1059); nothing to change. If the lead saw a different "×", it is not in this file.

##### Ticket issue, ticket changes, Umrah voucher
- No layout errors at 1280/390; dialogs have Go back / Close.

#### Findings in excluded files (for the lead)
- `lib/features/admin/widgets/admin_ui.dart:984` AdminPanel — ListTile ink swallowed (fixed by area 6; not duplicated here).
- `lib/features/admin/booking_costing.dart` (area 4, not touched): in `booking-detail-owner-after-390.png` the COSTING & PROFIT header still shows the overflow stripes on this branch (area 4's Wrap is on the merge), and the PER SERVICE rows cut their amount to "Rs" at 390 (Visa · ZZ Visa Centre … "Rs" / Hotel … "Rs 0") — worth a look by area 4 after the merge.
- `lib/features/admin/booking_detail.dart:1322` — the HISTORY panel reads Firestore straight from the widget tree (no provider): a test cannot mount the booking detail without a Firebase app, and the "no-app" error path shows "The history could not be loaded" in words. Suggested: a `StreamProvider.family` like `bookingDocumentsProvider`. Not changed (behaviour, not layout).

#### Pictures
- `build/test-output/polish/area3/*-before-{1280,390,360}.png` and `*-after-{1280,390,360}.png`
  for: booking-crm, booking-crm-all, booking-detail, booking-quick-add, booking-calendar,
  booking-departures, booking-reports, booking-documents, missing-dates-banner,
  traveller-register, traveller-lists, pilgrims-panel, pilgrims-editor, traveller-timeline,
  visa-tracking, visa-editor, visa-travel-tracking, visa-travel-traveller, transport-dispatch,
  transport-trip, transport-lane-sheet (after only — it needed the Close), transport-drivers,
  hotel-checkins, hotel-stay, group-tickets, group-ticket-editor, ticket-issue, ticket-changes,
  ticket-change-editor, umrah-voucher.


### Reviewer report, area 3

#### Review — area 3 (`polish/area3`, 8 commits on 8b73a48)

**Verdict: NEEDS REPAIR** — two of the headline fixes are incomplete (the Booking
number is still cut for five of six numbers; the booking detail at 390 is still
unreadable for a booking without an invoice and still overflows for the CEO
login). Everything else on the branch is sound: no capability lost, no money
logic, no gate widened, no excluded file touched, source rules and
`flutter analyze lib test` green, trailers exact, no real-looking data, the
shots test green in 19–30 s and 15 of its 44 tests fail against the pre-fix
lib (so the fixes they cover are real).

How I checked: read every lib hunk; ran the agent's test on the branch (44/44,
29 s) and against `git checkout 8b73a48 -- lib/` (15 fail, 29 pass); mounted the
CRM, quick-add, booking detail, group tickets, SectionToolbar and the banner in
two throwaway probe tests (deleted; `git status` clean) at 320/360/390/414/
599/600/768/1024/1080/1280/1920 with Inter loaded, for the sales login, a
login that can delete, a ticket desk without cost rights and the owner;
pictures under `build/test-output/polish/review3/` (not committed).

##### Must fix

1. **Booking number still cut at 150 px** — `lib/features/admin/admin_booking_crm.dart:1474`
   (`AppColumn(id: 'number', … width: 150)`). Inter's digits are proportional:
   only `MF-BKG-261213-123001` (the one number the test asserts) fits; the
   agent's own picture `booking-crm-after-1280.png` shows the first row as
   `MF-BKG-261215-1230…`. Probe at 1024/1280/1920: attention lens
   `cutNumbers=[MF-BKG-261215-123002]`; "All bookings" lens cuts 5 of 6
   (`…123002, …123003, …123004, …123005, …123006`). The 150 was chosen "to keep
   the laptop table on one screen", but the table scrolls sideways at 1024 and
   1280 regardless (probe: a horizontal `SingleChildScrollView` is present and
   the `Done` header's right edge is x=1464 for the sales login, 1606 for the
   owner — it was 1422 before the branch, so nothing was gained). Fix: width
   168 (the agent's first choice) or `fontFeatures: [FontFeature.tabularFigures()]`
   plus `softWrap: false` with the width that fits the widest digits; and
   assert `_cut` on every number in both lenses, not one.
   The test's "no sideways scroll" assertion
   (`test/polish_bookings_shots_test.dart:~935`, `getRect(find.text('Selling (PKR)')).right <= 1280`)
   is non-discriminating — Selling sits at x≈1232 inside the scroller; the two
   columns after it are off-screen. Assert on the horizontal scroller (absent) or
   on the last header (`Done`) instead, or drop the claim.

2. **Booking detail at 390 is still unusable in the two cases the agent did not
   mount.** The shots test opens `_umrah`, which carries an invoice, with the
   sales login. Probe with a booking that has no invoice (the normal state of a
   new booking) and/or the owner login:
   - `lib/features/admin/booking_detail.dart:379` MONEY panel —
     `Row([Expanded(Text('No invoice raised yet…')), FilledButton.icon('Raise customer invoice')])`:
     at 390 the sentence is laid out ONE LETTER PER LINE beside the button
     (picture `review3/detail2-owner-390.png`; no exception, so a "no layout
     error" test cannot see it); at 360 the Row overflows 15 px, at 320 55 px.
     Same pattern the agent fixed in `missing_travel_dates_alert.dart` (button
     under the sentence below ~560 px) — apply it here.
   - `lib/features/admin/booking_costing.dart:165` (COSTING header, shown to
     the CEO/Accounts): `Row(mainAxisSize: min, [Text('COSTING & PROFIT'), status pill])`
     inside a Wrap overflows 34 px at 390, 10 px at 414, 64 px at 360.
   - `lib/features/admin/booking_documents_panel.dart:65` (DOCUMENTS header,
     owner login: `Pass all N` button + pill + Spacer): overflows 85 px at 390,
     61 px at 414, 115 px at 360. The standalone panel test at 390 passes
     because it has the full window; inside the dialog it has ~290 px.
   Red stripes are visible at the bottom of `detail2-owner-390.png`. The brief
   names the CEO as a reader of profit figures, i.e. of exactly these panels.
   Add a detail test with the owner login and a booking without an invoice at
   390 and 360.

##### Should fix

3. **Add booking still overflows at 360** (the findings file says 360 is fixed;
   the shots test only runs 1280/390): `lib/features/admin/booking_service_form.dart:131`
   `DropdownButtonFormField` without `isExpanded: true` — 1.3 px at 360, 41 px
   at 320. It is the same sibling the agent fixed in the group-ticket editor
   (`admin_group_tickets.dart:996,1019`). One line. (At 320 also
   `widgets/fx_convert.dart:408` Row, 15 px — shared widget, note only.) Run the
   quick-add test at 360 as well.

4. **Fix without a test**: `lib/features/admin/traveller_register.dart:289`
   (two-line subtitle under 600 px, commit 30a8fce) — the Traveller Register
   test passes against the pre-fix lib; nothing asserts `_cut` on
   `'Male · ZZ Noor Travels · Umrah visa'`. Likewise the deadline-editor
   tooltips `booking_detail.dart:1851,1910` are never opened in a test, and the
   visa editor `_sectionCard` Material (`admin_visas.dart:654`) is a debug-only
   report that the test's `_watch` filter sets aside, so it can neither fail
   nor regress visibly. Add the assertions (open one service editor; check the
   two tooltips; check the register subtitle is not cut at 390).

5. **Pigeon stub hygiene** (`test/polish_bookings_shots_test.dart:882–896`):
   the `FirebaseFirestoreHostApi.querySnapshot` message handler and the
   `…/query/polish/area3/query` stream handler are installed in `setUpAll` and
   never removed. They cannot leak into other test FILES (each file is its own
   isolate) and I saw no leak, but the lead asked for install-and-remove: add a
   `tearDownAll` that sets both handlers to `null`
   (`setMockMessageHandler(name, null)`, `setMockStreamHandler(channel, null)`).
   `test/booking_quick_add_duplicate_test.dart:202–211` has the same
   setUpAll-only shape, so this is the repository's precedent, not a new fault.

6. **Quick-add segmented buttons** (`booking_quick_add.dart:318–327`,
   not fixed by the agent): "B2C · Cu / stomer" at 390, "B2 / C · / Cu / sto / me / r"
   at 320 (`review3/quick-add-320.png`). A safe, wording-neutral fix: below
   ~400 px drop the two segment icons (decoration, not a function) or give the
   `SegmentedButton` a compact `padding` style; the labels stay as they are.

7. **"Needs doing" tooltip on every cell** (`admin_booking_crm.dart:1527`):
   the Tooltip wraps the text even when it is not cut, so at 1280 hovering any
   row pops the same words it already shows. Wrap only when
   `didExceedMaxLines` cannot be known at build time — acceptable, but consider
   `Tooltip` only for rows with more than one problem, or leave as is and note
   it. Minor.

##### Notes

- Capability: every action survives the restructures. Booking detail probe at
  390/599/600/768/1024/1280 with the owner: `pass: 2, voucher: 4, umrah: 4,
  edit: 4, import: 5, passAll: 1` identical at every width, the tap-to-edit
  door opens `_ComponentEditor` at every width. Group tickets at 320/360/390/
  599/600/1280: price 1, Edit 1, Fare sheet PDF 1, Hide 1, Delete (owner) 1,
  cost line 1 for the owner and 0 for a ticket desk with edit rights only; the
  gate `if (seesCost && t.costPrice > 0)` (`admin_group_tickets.dart:420`) and
  `seesCost` (`:69`) are byte-identical to 8b73a48. No profit figure newly
  visible anywhere on the branch.
- CRM at 1024/1280/1920: no layout exception; `Actions`, `Travel date` and all
  headers whole; the 100 px travel-date column holds "25 Dec 2026". Login with
  `bookings.delete` (Actions 96) rendered the empty "Nothing needs attention"
  state in my fixture (department scoping), so the 96 variant was not measured;
  it only adds 24 px to a table that already scrolls.
- Quick-add width formula (`booking_quick_add.dart:301`): no exception at
  414/600/768/1024/1080/1280; at 600 the form is exactly the room the dialog
  has (472 px). The 360/320 overflows above come from the service form, not the
  formula. Close tooltip present (1) at every width.
- `SectionToolbar` `maxLines: 2` (`widgets/admin_ui.dart:486`): at 1024/1280/
  1920 the title 'Visa Travel & Return Tracking' with five actions measures
  30 px = one line of h2Page, so no laptop toolbar grows and no other section's
  picture changes; it only takes effect under 640 px where the title block
  stacks above the actions. Every SectionToolbar title in `lib/` is short.
- Missing-dates banner: no exception at 320/559/560/600/1920; the button goes
  under the sentence below 560. Its two call sites
  (`service_posting_screen.dart:805`, `visa_travel_report.dart:334`) are plain
  Columns — no `IntrinsicWidth/Height` parent, so the new `LayoutBuilder` is
  safe.
- Transport lane sheet: the Close icon is the only Close in the sheet
  (the test asserts `findsOneWidget`); `Navigator.of(sheet).pop()` uses the
  sheet's own context. Not a duplicate.
- Visa `_sectionCard`: `Material(type: transparency)` sits inside the
  decorated Container, same as area 6's AdminPanel — correct order for ink.
- Dark theme: no new hard-coded colour; `Colors.white` on the banner's warning
  icon is moved code, not new.
- Clock: the CRM reads `DateTime.now()` (`admin_booking_crm.dart:418`) while the
  fixture is anchored to 22 Dec 2026, but the asserted facts (a PASSED
  ticketing limit keeps a confirmed booking in "Needs attention":
  `booking_crm.dart:292,974–996`) hold for any later date, so the test will not
  go red by itself. The ops boards use the injected clock. Locale: dates are
  formatted by the app's own `dayOf`. Output only under `build/`.
- Test quality: 44 tests, 19–30 s for the file, two clean runs identical;
  against the pre-fix lib 15 fail (CRM ×3, detail ×2, quick-add ×2, reports ×2,
  visa tracking 390, visa travel ×2, transport 390, group tickets 390/360) —
  each failure is the overflow or the missing tooltip the commit fixed.
- Rules: `git diff --stat 8b73a48..HEAD` touches no excluded file; no hunk in
  `lib/` changes an amount, rate, permission or posting path; every commit ends
  with the two exact trailer lines; the diff carries no model identifier; test
  data are ZZ names, `ZZ000000n` passports, `example.test` addresses,
  `+92 300 0000000`.
- Source rules: all `tool/build/check_*.mjs` green (bundle-size excluded);
  `flutter analyze lib test`: No issues found.
- The agent's own "not fixed" items: the HISTORY panel's direct Firestore read
  (`booking_detail.dart:1322`) is rightly left alone (behaviour). The B2C/B2B
  label break has a safe fix (item 6).


---

## Area 4: Vendors and CEO Service Costing

Pictures: `tool/polish-pictures/vendors/`.

### Area 4 — Vendors and CEO Service Costing: audit list

Branch `polish/area4`, worktree `/home/user/wt/area4`. Shots test:
`test/polish_vendors_shots_test.dart` (every screen and dialog of the
area at 1280 and 390, lists and the cost-link dialog at 360 too).
Pictures: `build/test-output/polish/area4/<screen>-<stage>-<width>.png`.
Statuses are updated as fixes land.

##### Vendors list (`lib/features/admin/admin_finance.dart`, `_PartiesTab` row)
- Finding: at 390 and 360 the row's trailing block (balance, the
  Statement button, the actions menu) takes nearly the whole tile; the
  vendor name is drawn one letter per line and the Supplies chips are
  crushed to slivers. No exception, so nothing caught it. Root cause: a
  ListTile `trailing` Row that cannot give way on a phone.
  Status: fixed in 37fcaf0 — below 600px the balance and the buttons
  take a line of their own under the name (desktop unchanged).
  Test: `test/polish_vendors_shots_test.dart` "the vendor list at 390"
  and "at 360" (the name's width is asserted > 150 px)
- Finding (reviewer): with the fold at 600 the desktop row came back at
  exactly 600 and left the vendor name 80 px wide until about 700.
  Status: fixed in 76dc7ed — vendor rows fold under 720 (the General
  Ledger's cut); customer and agent rows keep 600.
  Test: `test/polish_vendors_shots_test.dart` "the vendor list at …"
  (the fold itself is a width switch; the 390/360 assertions hold).
- Finding: the subtitle shows an empty segment (" ·  · tap for statement
  & ledger") when the sub-head name is not in the chart.
  Status: fixed in 37fcaf0 — empty segments are dropped before joining.
  Test: `test/polish_vendors_shots_test.dart` "the vendor list at 1280"
  (picture; no empty segment)
- Finding: two doors to the same statement on every vendor row: the
  labelled "Statement" button (owner, 22 Dec) and the older icon-only
  "Open statement" beside it (in the actions menu on a phone).
  Status: not fixed — the brief says not to remove an existing door;
  the lead may hide the icon on vendor rows (`admin_finance.dart`,
  the `(null, Icons.description_outlined, 'Open statement', …)` tuple).

##### New / Edit Vendor dialog (`admin_finance.dart`, `showPartyDialog`)
- Finding: none. Cancel and Save present; lays out at 1280 and 390.

##### Vendor ledger popup (`admin_finance.dart`, `_PartyStatementDialog`)
- Finding: at 390 the Amount and Balance columns are out of view; the
  table scrolls sideways but shows no scrollbar, so nothing says so.
  Status: not fixed — `_ReportTable` is shared with the customer ledger
  popup (area 1); a `Scrollbar(thumbVisibility: true)` with its own
  controller around the horizontal scroller is the suggested fix.

##### Vendor statement (`finance_statement.dart`, `showPartyStatementDialog`)
- Finding: none blocking. "Close statement" at the top, "Bills and
  bookings" door present, table becomes cards on a phone. The title
  "Statement — <vendor>" is ellipsised on a phone (shared
  SectionToolbar); the subtitle carries the full name.
  Status: not fixed — shared component, cosmetic.

##### Statement entry popup (`finance_statement.dart`, `_StatementEntryDialog`)
- Finding: opens from the row; Close, View PDF, Download, Costs and
  vendors, Edit invoice, Void entry present. At 390 the five action
  buttons stack and leave the entry's details about a third of the
  screen (the shared AlertDialog actions bar).
  Status: not fixed — shared dialog pattern, scrolls; cosmetic.

##### Service Costing — Missing costs (`admin_finance_saas.dart`)
- Finding: none. Cards wrap cleanly at 390/360; "Enter costs" door on
  each invoice; bookings and imported entries sections present.

##### Service Costing — Standard costs (`admin_finance_saas.dart`)
- Finding: at 360 the row throws "Trailing widget consumes the entire
  tile width"; at 390 the figures block leaves the package name a few
  letters ("Executive Umr…") and the first row's name disappears.
  Root cause: the same ListTile `trailing` pattern (figures + pencil +
  delete).
  Status: fixed in 1ac6305 — below 600px the figures go under the name;
  the icons keep the right.
  Test: `test/polish_vendors_shots_test.dart` "Standard costs at 390/360"
  (name width > 150 px; no exception at 360)
- Finding (reviewer nit): the row's `phoneRow` lacked the
  `!kMobileBefore &&` guard the vendor and staff rows use.
  Status: fixed in b324dbf — same guard; no effect in production.
- Finding: the edit door is a bare pencil icon with no tooltip.
  Status: fixed in 1ac6305 — tooltip "Edit costing"; the tile tap stays
  the door.
  Test: `test/polish_vendors_shots_test.dart` "Standard costs at …"
  (`find.byTooltip('Edit costing')`)
- Finding: "Save Costing" is title case; the console says "Save".
  Status: fixed in 1ac6305 — "Save costing".
  Test: `test/polish_vendors_shots_test.dart` "the costing editor at …"

##### Costing editor dialog (`admin_finance_saas.dart`, `_editCost`)
- Finding: at 390 the title Row puts the full "Margin Rs … (…%)" beside
  the name, which is squeezed to 2–3 letters per line.
  Status: fixed in 1ac6305 — under 560px the margin goes under the name
  (window width, not a LayoutBuilder: a dialog title is measured
  intrinsically).
  Test: `test/polish_vendors_shots_test.dart` "the costing editor at 390"
  (title width > 150 px)
- Finding: at 390 the vendor field in a cost line is a few pixels wide
  (amount column fixed at 170 beside it).
  Status: fixed in 1ac6305 — each field has its own line below 520px.
  Test: `test/polish_vendors_shots_test.dart` "the costing editor at 390"
  (vendor field width > 120 px)

- Finding (reviewer): the "COST BREAKDOWN" Row (eyebrow + Spacer +
  "Add line") overflowed by 0.2 px at 360 and 40 px at 320.
  Status: fixed in f8d4eda — a Wrap, spaced between; the button drops under
  the eyebrow when short of room. The editor test now runs at 360 too.
  Test: `test/polish_vendors_shots_test.dart` "the costing editor at 360"

##### Remove / Delete everywhere dialog (`costing_delete_dialog.dart`)
- Finding: none. Cancel present, the long button wraps under it on a phone.

##### Removed rows dialog (`costing_delete_dialog.dart`)
- Finding: none. Close present.

##### Costing report and Uncosted report (`uncosted_report.dart`)
- Finding: none. Close, Excel, PDF present; By account / By invoice.

##### Booking costing panel (`booking_costing.dart`)
- Finding: at 390 the header Row (eyebrow + status pill + hint)
  overflows by 40 px (`booking_costing.dart:165`).
  Status: fixed in be2b54f — the Row is a Wrap.
  Test: `test/polish_vendors_shots_test.dart` "the booking costing panel
  at 390" (no overflow)

##### Vendor and cost for a service (`booking_cost_link.dart`)
- Finding: content width is a fixed 620 (others use `dialogWidth`);
  harmless because AlertDialog clamps it.
- Finding: with a bill picked, the allocation Row (220-px field +
  "Link this bill") overflowed by 78 px at 390 and 108 px at 360.
  Status: fixed in be2b54f — a Wrap; the button drops under the field.
  Test: `test/polish_vendors_shots_test.dart` "vendor and cost for a
  service at 390/360" (picked state, no overflow)

##### Vendor bill trail (`vendor_bill_trail.dart`)
- Finding: none. Close present; chips to the bookings.

##### Service Rate Management (`service_rate_management.dart`)
- Finding: none blocking. Add rate / Import / Template; table becomes
  cards on a phone. Add-rate dialog has Cancel and Save.

##### Rate picker (`service_rate_picker.dart`)
- Finding: every row's trailing Column (price over basis) overflows by
  5 px at every width (`service_rate_picker.dart:337`).
  Status: fixed in 63f72a8 — the two lines are set tighter.
  Test: `test/polish_vendors_shots_test.dart` "the rate picker at 1280/390"

##### Service Catalogue (`service_catalogue.dart`)
- Finding: none blocking. Cards, detail dialog (close icon), compare
  dialog (close icon). The "Brochures & posters" segment label wraps to
  two lines at 390 — cosmetic.

##### Procurement settings hub (`procurement_settings.dart`)
- Finding: at 390 the second tab "What the words mean" is clipped; the
  shared ConsoleTabBar scrolls sideways but gives no hint of it.
  Status: not fixed — shared component, scrolls.

##### Services registry / Notification pipelines (`vendor_pipeline_dialogs.dart`)
- Finding: none. Cancel and Save present.

##### Vendor pipeline dialog (`vendor_pipeline_dialogs.dart`)
- Finding: eight framework assertions "ListTile background color or ink
  splashes may be invisible" — ListTiles inside a decorated Container
  with no Material of their own (debug-only assertion; in release the
  ink is simply hidden).
  Status: fixed in 19b4fd9 — `_premiumSection` carries a transparent
  Material (the vendor row pattern).
  Test: `test/polish_vendors_shots_test.dart` "Vendor pipeline at 1280/390"
  (no assertion thrown)

##### Vendor spend (`vendor_spend_report.dart`)
- Finding: none. Close, Excel, PDF.

##### Costs and vendors of an invoice (`invoice_costs_dialog.dart`)
- Finding: at 390 the intro panel's sentence is crushed to syllables
  beside the "Enter all costs at once" button (`invoice_costs_dialog.dart`
  ~1095: a Row with the button at natural width).
  Status: fixed in 31bfce5 — the button sits under the sentence when the
  panel is under 480px wide (layout only).
  Test: `test/polish_vendors_shots_test.dart` "Costs and vendors of an
  invoice at 390" (sentence width > 200 px)
- Finding: at 390 each service line's title ("Hotel Makkah · 3 nights
  quad") was drawn a word a line beside its Edit and Remove buttons
  (`_lineRow`).
  Status: fixed in 31bfce5 — the buttons sit under the words below 560px.
  Test: the same test (title width > 150 px)

##### Pay a vendor (`vendor_payment_dialog.dart`, EXCLUDED)
- Finding: none at 1280/390. Close icon and Cancel present.

#### Findings in excluded files (for the lead)
- `test/vendor_ledger_access_test.dart:34,46,61,73` — a real-looking
  vendor name and staff e-mail domain in test data — replace with ZZ
  names and `example.test` addresses.
- `lib/features/admin/admin_finance.dart` (vendor row) — duplicate
  statement door, see above; the lead may hide the icon for vendors.

#### Pictures
`build/test-output/polish/area4/<screen>-<stage>-<width>.png`, stage
`before` (taken before any fix, with `POLISH_STAGE=before`) and `after`
(final code). Screens, each at 1280 and 390 unless noted:
vendors (also 360), vendor-dialog, vendor-ledger-popup, statement-vendor,
statement-entry-vendor (after only: the BEFORE run could not reach the
row), service-costing-missing (also 360), service-costing-standard (also
360; the BEFORE at 360 is the thrown tile), costing-edit-dialog,
costing-delete-dialog, costing-removed-rows, costing-report,
uncosted-report, booking-cost-link (also 360), booking-cost-link-picked
(also 360; after only), costing-edit-dialog at 360 (after only), booking-costing-panel, vendor-bill-trail,
service-rates, rate-edit-dialog, rate-picker, service-catalogue,
catalogue-detail, catalogue-compare (after only at 390), procurement-
settings, procurement-glossary, services-registry, vendor-pipeline,
notification-pipelines, vendor-spend, invoice-costs, pay-vendor.
123 files in all.


### Reviewer report, area 4

#### Review — Area 4 (Vendors and CEO Service Costing), branch `polish/area4`

**Verdict: READY** — no regression, no lost capability, no rule break. Three should-fix items (one missed sibling at 360, one breakpoint band, one test width) the lead may take or defer.

Reviewed: 6 commits on 8b73a48 (37fcaf0, be2b54f, 63f72a8, 19b4fd9, 31bfce5, 1ac6305); diff touches 7 files under `lib/features/admin/` and `test/polish_vendors_shots_test.dart` only. Probe tests were written, run and deleted; `git status` is clean.

##### Must fix

None.

##### Should fix

1. **Costing editor still overflows at 360 and 320 — a sibling Row the agent left** (`lib/features/admin/admin_finance_saas.dart:1162`, the `Row([Text('COST BREAKDOWN'), Spacer(), OutlinedButton.icon('Add line')])`). Probe (editor opened from Standard costs): "A RenderFlex overflowed by 0.234 pixels on the right" at 360 and "by 40 pixels" at 320, error-causing widget `admin_finance_saas.dart:1162:21`. Pre-existing (the Row is not in the diff; before the branch the 360 tile threw so the editor could not even be reached there), but it sits in the same dialog whose other two Rows commit 1ac6305 fixed, and 360 is one of the two phone widths the brief requires. Same breakpoint treatment (stack or shrink the eyebrow below ~400 px of content width) would close it.

2. **Vendor row breakpoint leaves a squeeze band at 600–~700 px** (`admin_finance.dart:3916`, `phoneRow = width < 600`). Probe of the vendor name's width: 320→206, 360→246, 390→276, 414→300, **600→80**, 768→248, 1024→504 px. At exactly 600 the desktop layout (balance + Statement + 4 icons) is back and "ZZ Makkah Towers Hotel" is 80 px wide. Identical to the pre-branch figure at 600 (80 px), so not a regression, but the fold could start higher for vendor rows (they carry the extra Statement button) — e.g. `< 720`, matching `general_ledger.dart:1409`.

3. **The costing editor test runs at 1280 and 390 only** (`test/polish_vendors_shots_test.dart` "the costing editor at …" uses `_laptopAndPhone`). Adding 360 would have caught item 1; do so with the fix.

##### Notes

- **Costing mechanism unchanged (checked hunk by hunk).** `admin_finance_saas.dart`: the row's figures Column moves into the subtitle below 600 px with the same strings, the same `profitVisibleProvider` gate ("cost set" vs "Margin …") and colours; the editor title keeps `ProfitOnly` round the margin; the cost-line `LayoutBuilder` keeps the same three controllers, `MoneyField(allowNegative: true, parseMoneyInput…)`, remove handler and `box.maxWidth < 520` branch; "Save costing" is label only. `booking_costing.dart` Row→Wrap, `booking_cost_link.dart` Row→Wrap with the same `_link(_picked!)` and `cost-link-save` key, `invoice_costs_dialog.dart` two Rows rebuilt as Row/Column with identical children and keys. No "infant" text in the diff; nothing about amounts, rounding, posting, voiding, permissions.
- **Customers and agents rows kept every element.** Probe at 320/360/390/414/600/768/1024/1280/1920: name, `owes us`/`we owe` + `Rs` balance (customers), hint text, `party-edit-c1`/`party-toggle-c1`/`party-delete-c1` as icons at ≥600 and inside `party-actions-menu` below; agents by design show no balance/hint (`accountOnly`, owner 20 Dec) and keep edit/toggle/delete. Vendors also keep `vendor-statement-v1`, the `Open statement` icon/menu entry and the supplies chips at every width. The 1280 AFTER picture of Vendors is the BEFORE picture minus the empty " ·  · " segment.
- **"Save Costing" → "Save costing":** `grep -rn "Save Costing"` over dart/md/mjs/js/json/html finds nothing outside the branch; `docs/` has no reference; `tool/build/check_owner_docs.mjs` checks navigation labels in `docs/OWNER-TODO.md` and `docs/COWORK-OWNER-TASKS.md` only and passes.
- **Vendor pipeline transparent Material:** `MaterialType.transparency` adds no size, padding or clip, so the 1280 layout is unchanged; the BEFORE picture at 1280 showed eight debug error boxes where the switches should be (the assertion replaces the tiles in debug builds), the AFTER shows the switches. Cosmetic only: ink splashes are no longer clipped to the card's rounded corners.
- **Dark theme:** no literal colours added anywhere in the diff (all `cc.*`/`AppType.*`). Probe with `ConsolePalette.night` on the vendor list, Standard costs, the costing editor and Costs-and-vendors at 390 and 1280: no exception.
- **Test quality:** 52 tests, 22 s and 21 s on two runs, both green (no flake); 15 of them fail on the pre-branch `lib/` (vendor list 390/360, Standard costs 1280/390/360, costing editor 1280/390, cost link 390/360, costing panel 390, rate picker 1280/390, vendor pipeline 1280/390, invoice costs 390) — every new assertion is load-bearing. Fixed dates in the fakes, fonts from `assets/google_fonts/`, output only under `build/test-output/polish/area4/` (122 PNGs). Made-up data only (ZZ names, `example.test`, `+92 300 0000000`).
- **Rules:** no excluded file touched (diff stat); all six commit messages end with the exact two trailer lines; no model identifier in code or file names; source rules (`check_*.mjs` minus bundle size) all green; `flutter analyze lib test` clean; `git status` clean.
- **Pre-existing, not fixed, worth knowing:** on a 390 phone the vendor subtitle (code · phone · address · note · hint) is one ellipsised line ("…Makkah · Quad and t…") — `maxLines: 1` was there before; the full note is in the Edit dialog.
- **Findings-file nits:** the intro-panel breakpoint is written as "below 560px" but the code uses the panel's own width (`box.maxWidth < 480`, LayoutBuilder); the Standard-costs `phoneRow` omits the `!kMobileBefore &&` guard that `admin_finance.dart:3916` and `admin_staff.dart:240` use (debug-only define, no effect in production).
- Byte-comparing BEFORE/AFTER pictures at 1280 is not a usable signal: dialogs with text fields and the untouched catalogue screens differ run to run (cursor/nondeterminism).


---

## Area 5: Dashboard, entrance, navigation, Settings, User Management, Permissions, notifications

Pictures: `tool/polish-pictures/console/`.

### Area 5 — Dashboard, entrance, navigation, Settings, User Management, Permissions, notifications, Website Leads, CRM Insights

Branch `polish/area5`, worktree `/home/user/wt/area5`. Pictures:
`build/test-output/polish/area5/<scene>-<before|after>-<width>.png`, made by
`test/polish_console_shots_test.dart` (44 scenes: every screen of the area and
its main dialogs at 1280 and 390, each asserting no layout exception and a
labelled way out of every dialog).

Status key: fixed in <sha> | not fixed — <why>.

##### Entrance: department gateway, sign-in dialog, chooser, wrong department, access problem (`lib/features/admin/portal/department_portal.dart`, `staff_access_problem.dart`)
- Finding: none. Three doors stack on a phone, the sign-in dialog has a close
  icon, Wrong department offers the right door and Sign out, the unverified
  login screen offers Send verification / Check again / Sign out at 390.
  Status: no change needed
  Test: `test/polish_console_shots_test.dart` "department gateway at …", "sign-in dialog at …", "department chooser at …", "wrong department at …", "staff access problem at …"

##### Console shell: sidebar, drawer, top bar (`lib/features/admin/admin_dashboard.dart`, `widgets/admin_sidebar.dart`, `widgets/admin_topbar.dart`)
- Finding: none on the rail, drawer (390) or top bar; badges, New tags, the
  identity card and Switch department all draw. Permission predicates untouched.
  Status: no change needed
  Test: `test/polish_console_shots_test.dart` "CEO console at …"

##### Notification centre dialog (`lib/features/admin/admin_dashboard.dart` `_NotificationCentre`)
- Finding: at 390 the title "Notifications" is squeezed to one or two letters a
  line because the title row also holds the mute toggle, the preferences icon
  and the "Mark all read" button.
  Status: fixed in 76dca4a — "Mark all read" moved to the footer beside
  Close (same button, same behaviour); the title keeps the two icons.
  Test: `test/polish_console_shots_test.dart` "CEO console at 390.0" (title on one line, Mark all read present)
- Finding: a notification's title is cut with an ellipsis on one line
  ("New website l…", "Invoice MF…") beside its priority pill, so the sentence
  that says what happened cannot be read on a phone.
  Status: fixed in 76dca4a — the title may take three lines; the pill wraps
  beside or under it.
  Test: `test/polish_console_shots_test.dart` "CEO console at 390.0" (the long title is not cut)

##### Dashboard home — Company overview tiles (`lib/features/admin/dashboard/ceo_overview.dart`)
- Finding: every tile that carries a note line ("Today Rs 0", "After … posted
  cost", "N unpaid invoices") overflows its fixed 96 px box by 2 px — yellow
  and black stripes across the CEO's first screen, at 1280 and at 390.
  Status: fixed in 93a7a64 — the tile takes the height of its three lines
  (minimum 96) instead of a fixed height; every tile keeps the note line so a
  row stays level.
  Test: `test/polish_console_shots_test.dart` "CEO console at …" (no layout exception); `test/console_dashboards_test.dart` still green

##### Settings (`lib/features/admin/admin_settings.dart`)
- Finding (390): the card headers "Bank Transfer Details" and "WhatsApp & Push
  Notifications" sit in a Row beside a wide Save button, so the title breaks
  mid-word ("Not ifications") and wraps to three lines.
  Status: fixed in 6ecbe84 — one `_CardHeader` for the three cards: title
  and button on one line where there is room, the button under the title
  where there is not.
  Test: `test/polish_console_shots_test.dart` "Settings at 390.0"
- Finding: `_MarketingTrackingCard` reads `settings/marketing` straight from
  Firestore in `initState` (admin_settings.dart:1100) rather than through a
  provider, so it is the one Settings card that cannot be drawn without a live
  database (an error box in the picture).
  Status: not fixed — data access, not layout; no staff-visible defect.
  Test: none
- Finding: Notification events matrix dialog (`admin_notify_matrix.dart`
  `_NotifyMatrixDialog`) at 390: the footer sentence "0 event(s) overridden…"
  is laid out one word per line beside Reset and Save, and the list above is
  left about 140 px tall.
  Status: fixed in 2ca6825 — below 560 px the footer stacks (sentence, then
  the buttons).
  Test: `test/polish_console_shots_test.dart` "notification matrix at 390.0"
- Finding: My notifications dialog (`_MyNotifyDialog`): each channel cell is
  84 px wide but a checkbox (48) plus "WhatsApp" needs ~98, so every row
  overflows by 15 px at every width; at 390 the event label is one letter per
  line.
  Status: fixed in 2ca6825 — cells are 100 px; under 520 px the label takes
  the first line and the three channels wrap on the next.
  Test: `test/polish_console_shots_test.dart` "my notifications at …"
- Finding: Backup, Lead lock, Department records, Erase data cards and their
  dialogs: Close/Cancel present, no overflow.
  Status: no change needed
  Test: "erase data confirmation at …"

##### User Management (`lib/features/admin/admin_staff.dart`)
- Finding: Create / Edit user dialog at 390: the Department and Role dropdowns
  share a Row and overflow by 188 px and 137 px (stripes across "Department
  and role").
  Status: fixed in 4cbd5d7 — the four paired rows of the dialog (name/email,
  mobile/job title, branch/manager, department/role/active) use the console's
  `AdaptiveRow`: side by side on a laptop, stacked on a phone; the dropdowns
  are `isExpanded`. Labels that were cut ("Mobile num…", "Branch / offi…")
  now read in full.
  Test: `test/polish_console_shots_test.dart` "User Management at 390.0" (create dialog, no layout exception)
- Finding: on a phone the row actions collapse into a "⋮ Actions" menu with
  labelled entries (Edit user, Set a temporary password, …) and tapping the
  row opens the editor; on a laptop each action is an icon with a tooltip.
  Status: no change needed (console idiom, `RowActions`)
  Test: "User Management at …"
- Note: `test/support/ops_sample_days.dart` `sampleStaff()` includes a record
  whose address is `kSuperAdminEmails.first` (a real address); the shots test
  leaves that record out so no picture carries it.

##### System Logs (`lib/features/admin/admin_logs.dart`)
- Finding: none at 1280 or 390 (cards on the phone, failure reason in red,
  Failures-only filter, search, four tabs scroll).
  Status: no change needed
  Test: "system-logs at …"

##### Google Sheets (`lib/features/admin/admin_sheets.dart`)
- Finding (390): a connection's title Row (name + Auto-sync/Manual/Off chip +
  Connected/Sync error chip) overflows by 86 px and 42 px.
  Status: fixed in 899f9dc — the title is a Wrap, the chips fall under the
  name and the name may take two lines. (The subtitle is still ellipsised at
  two lines beside the three trailing buttons on a phone — the deliberate
  "<640: Sync and Edit stay visible" trade-off already in the file; the full
  text is in the Edit dialog.)
  Test: `test/polish_console_shots_test.dart` "google-sheets at 390.0"

##### Twilio / WhatsApp Setup (`lib/features/admin/admin_twilio.dart`)
- Finding (390): the helper text under "WhatsApp sender" is cut at three lines
  ("…sandbox number from C…").
  Status: fixed in 899f9dc — helperMaxLines 4.
  Test: "twilio-setup at 390.0"

##### Email & AI Setup (`lib/features/admin/admin_email_ai.dart`)
- Finding (390): the "MAVENSFLY GMAIL (SECOND MAILBOX)" header and its status
  chip are a Row with a Spacer and overflow by 23 px; the "AI TICKET
  EXTRACTION" header has the same shape and overflows once a model name is
  saved.
  Status: fixed in 899f9dc — both headers are a Wrap (space-between, so the
  chip still sits at the right on a laptop).
  Test: "email-ai-setup at 390.0"

##### WhatsApp Templates (`lib/features/admin/admin_whatsapp_templates.dart`)
- Finding (390): an event name that needs three lines beside its pill and
  switch is cut ("Lead / customer …").
  Status: fixed in 899f9dc — the name may take three lines.
  Test: "whatsapp-templates at 390.0" (the event name is not cut)
- Finding: the "Save all templates" bar looked as if it covered the last
  card in the first picture.
  Status: not a defect — it is a pinned bar below the scrolling list (the
  list scrolls to its end above it); nothing changed.

##### Vendor WA Templates (`lib/features/admin/admin_wa_vendor_templates.dart`)
- Finding: the screen expects `check` to be a map; the first fake record in
  the shots test carried a string and the screen threw (test data, corrected).
  Status: test corrected
  Test: "vendor-wa-templates at …"

##### Website Leads, lead detail, CRM Insights (`admin_leads.dart`, `admin_crm_insights.dart`, `lead_ownership_widgets.dart`)
- Finding: none. Cards on the phone with an "Open" door per lead; the lead
  detail dialog has Close (and Delete) in the footer; CRM Insights stacks its
  figure strip and tables.
  Status: no change needed
  Test: "Website Leads at …", "lead detail at …", "crm-insights at …"

##### Offline bar, Shortcuts & updates (`lib/core/widgets/offline_bar.dart`, `console_help.dart`)
- Finding: none; both fit a phone, the help dialog has Close.
  Status: no change needed

##### Shared: ListTile inside AdminPanel (`lib/features/admin/widgets/admin_ui.dart`)
- Finding: every console list that puts a `ListTile` inside the decorated
  `AdminPanel` (User Management rows, Settings' switch tiles, Google Sheets)
  raises Flutter's debug-only note "ListTile background color or ink
  splashes may be invisible" on each build. Invisible to staff in release;
  noise in every widget test (the currency test already silences it, the
  shots test does the same).
  Status: not fixed — shared component, cosmetic in debug only; a root fix
  would give AdminPanel a transparent Material above its decoration.
  Test: none

#### Findings in excluded files (for the lead)
- none in `admin_providers.dart`, the Posting Center or the other excluded files from this area.
- `test/support/ops_sample_days.dart` (shared test support, not changed):
  `sampleStaff()` includes `opsOwner` whose address is `kSuperAdminEmails.first`,
  the owner's real address; any picture test that renders the staff list
  from it shows that address. Suggested: give the sample owner a made-up
  `@example.test` address, if the owner-door tests can be satisfied another way.

#### Commits on `polish/area5`
- 93a7a64 Dashboard: the company overview tiles no longer wear overflow stripes
- 76dca4a Notification centre: Mark all read in the footer, titles read in full
- 2ca6825 Notification dialogs fit a phone: channel rows and the matrix footer
- 4cbd5d7 Create / Edit user: the paired fields stack on a phone
- 6ecbe84 Settings: a card title keeps its line beside the Save button
- 899f9dc System screens on a phone: names, headers and helper texts read in full
- 806f8dc Polish audit, area 5: the entrance, shell, Settings and system screens in pictures (test/polish_console_shots_test.dart)

#### Pictures
`build/test-output/polish/area5/`: entrance, entrance-sign-in-dialog,
department-chooser, wrong-department, staff-access-problem, console-dashboard,
console-drawer (390), notification-centre, console-help, offline-bar, settings,
notify-matrix, my-notifications, erase-data-dialog, system-logs, google-sheets,
twilio-setup, email-ai-setup, whatsapp-templates, vendor-wa-templates,
crm-insights, user-management, user-create-dialog, website-leads,
lead-detail-dialog — each `-before-` and `-after-` at 1280 and 390.
Per-scene error logs of the BEFORE run: `build/test-output/polish/area5/log/`.

#### Repair round (reviewer + phone sweep), 22 Dec

Pictures regenerated at 1280, 390 AND 360 (plus User Management at 620):
81 PNGs under build/test-output/polish/area5/. `flutter analyze lib test`
clean, every Source rule green.

##### WhatsApp Templates (`admin_whatsapp_templates.dart`) — reviewer 1
- Finding: at 360 the event name was still cut mid-word ("Lead / / custom /
  er ass…"): the chip shared the name's ~70 px line beside the switch.
  Status: fixed in e11fa68 — below AdminBreakpoints.narrow the chip sits
  under the name (as Google Sheets); laptop unchanged.
  Test: "whatsapp-templates at 360.0 / 390.0" (name not cut)

##### Notification events matrix (`admin_notify_matrix.dart`) — reviewer 2, 7; sweep 10
- Finding: footer fix had no failing-without test; Reset+Save Row overflowed
  5.8 px at 320.
  Status: fixed in 1a3dc03 — buttons are a Wrap; test asserts the sentence
  is at most four lines (< 100 px) at every width (was ~20 lines at 390).
- Finding: event description cut at two lines with nowhere to read it.
  Status: fixed in 1a3dc03 — no line cap.
- Sweep item 10 ("overflows 255 px at 360x800, no scroll view, no
  Material"): NOT REPRODUCED on this branch — the scene passes at 360x800
  with no exception (picture notify-matrix-after-360.png); the list is
  already a ListView inside a Material Dialog; the row panels take hover
  and press through the dialog's Material. Nothing changed for it. If the
  sweep measured `main`, the first-round footer fix (2ca6825) is what
  removed the squeeze.

##### User Management (`admin_staff.dart`) — reviewer 3, 4; sweep 12, 13
- Finding: "Temporary password (user must change it on first login)" cut
  to "(us…" beside the two buttons.
  Status: fixed in e5d3eb6 — label "Temporary password", instruction as
  helperText (3 lines).
- Finding: rows overflowed 9–42 px between 600 and 640 (phone layout keyed
  off 600, console breakpoint 640).
  Status: fixed in e5d3eb6 — `context.isNarrow`; the laptop name+pills are
  a Wrap. Test: "User Management at 620".
- Finding: row subtitle cut the phone number on a phone.
  Status: fixed in e5d3eb6 — up to four lines on a phone.
- Sweep 13: "Create test users (dev)" button on the live toolbar (shown
  only in kDebugMode per the code comment at admin_staff.dart ~180; in a
  debug/test build it is visible). NOT REMOVED (owner rule) — recorded
  for the lead to decide.

##### Notification centre (`admin_dashboard.dart`) — reviewer 5
- Finding: body cut at two lines; the tap opens nothing for most types.
  Status: fixed in 9eeca3d — no line cap. Test: "CEO console at 390.0 /
  360.0" (body not cut).

##### Waiting for Accounts tiles (`dashboard/accounts_queue.dart`) — sweep 8
- Finding: "Invoices not in the ledger" and "Bookings without an invoice"
  opened a bare 980 px Dialog with no Close; "Unposted entries" opened the
  Posting Center full screen with no way out of its own.
  Status: fixed in f1f8916 — new `AccountsQueueDialog` frame (title, Close
  icon with tooltip, queue below, capped to the screen; fullscreen variant
  for the Posting Center). The queues' contents are unchanged; the
  Posting Center file itself is untouched.
  Test: "the queues opened from the dashboard at …" (Close present, closes
  the dialog) — pictures accounts-queue-ledger-dialog-*, accounts-queue-bookings-dialog-*.
  Note: with no pending invoice the ledger queue renders nothing inside the
  frame (pre-existing behaviour of InvoicePostingQueue; not changed).

##### Dashboard tiles (`admin_dashboard_home.dart`) — sweep 11
- Finding: "AWAITING DECISI…" at 360.
  Status: fixed in c867183 — StatCard textLines 2 on the phone band tiles and
  on the KPI/month tiles below the narrow breakpoint.

##### Email & AI Setup (`admin_email_ai.dart`) — sweep 9
- Gmail header overflow 53 px at 360: NOT REPRODUCED on this branch (the
  header became a Wrap in 899f9dc; email-ai-setup-after-360.png clean, no
  exception at 360). Nothing further changed.

##### Shots test (`test/polish_console_shots_test.dart`) — reviewer 6
- Drawer tap hard-wired to 390: fixed in b915a25 (`Offset(w - 10, 400)`);
  widths now 1280/390/360; new Accounts-queue scene; new assertions.

#### Commits of the repair round
- e11fa68 WhatsApp Templates: the event name and its chip stack on a phone
- 1a3dc03 Notification events: the footer buttons wrap, the descriptions read in full
- e5d3eb6 User Management: rows fit between 600 and 640, the phone row wraps
- 9eeca3d Notification centre: a notification's sentence reads in full
- f1f8916 Waiting for Accounts: every queue opens in a frame with a Close
- c867183 Dashboard tiles: two-line labels on a phone
- b915a25 Polish audit, area 5: pictures at 360 too, and the Accounts queues


### Reviewer report, area 5

#### Review — area 5 (Dashboard, entrance, navigation, Settings, User Management, Permissions, notifications)

Verdict: NEEDS REPAIR (two small items; nothing lost, no rule on data or money broken)

Branch `polish/area5`, 7 commits on 8b73a48, worktree `/home/user/wt/area5`.
What I ran (from the worktree, one `flutter test` at a time):
- `flutter test test/polish_console_shots_test.dart` twice on the branch: `+44: All tests passed!` in 17 s both times (not flaky, not slow, no clock or host-path dependence, writes only under `build/test-output/polish/area5/`).
- The same test copied with `_widths = [320, 360, 414, 600, 768, 1024, 1920]` (probe, deleted afterwards): 145 passed, 9 failed — detailed below.
- Each lib fix reverted in turn (`git checkout 8b73a48 -- <file>`, run, restore): every revert makes at least one test fail, EXCEPT the Notification events matrix footer (see Must fix 2).
- Source rules: every `tool/build/check_*.mjs` except bundle size — all green. `flutter analyze lib test`: No issues found.
- `git status` clean; `git diff --stat 8b73a48..HEAD` touches only 9 files under `lib/features/admin/` plus the new test; no excluded file, no money logic, no permission or visibility change, no profit figure newly shown (the CEO dashboard scene runs as the CEO, as before).
- Commit trailers: all 7 commits end with exactly the two required lines; no model identifier in code, comments or file names.
- `tool/build/check_owner_docs.mjs` and `docs/` reference none of the labels in this diff (no label was renamed: "Mark all read", "Save rates", "Save payment details", "Save notification settings", "Reset all to defaults" are unchanged).

##### Must fix

1. WhatsApp Templates at 360 px — the "fixed" event name is still cut, now mid-word.
   `lib/features/admin/admin_whatsapp_templates.dart:199-212` (commit 899f9dc only raised `maxLines` 2→3). The name sits in `Flexible` inside `Row(name, chip)` inside `Expanded` of `Row(…, Switch, IconButton)`; at 360 the name column is ~70 px and "Lead / customer assigned" draws as "Lead / / custom / er ass…" (picture: probe `whatsapp-templates-after-360.png`, and the agent's own assertion `_cut(t, 'Lead / customer assigned')` fails at 360 and 320: `Expected: false, Actual: <true>, the event name is cut`). The brief requires 360 AND 390 on a phone; the agent produced no 360 picture for any scene. Root-cause fix: below `AdminBreakpoints.narrow` put the chip under the name (Wrap/Column), as the agent did for Google Sheets in the same commit; and add 360 to the shots test for this scene.

2. Notification events matrix footer (commit 2ca6825, `lib/features/admin/admin_notify_matrix.dart:157-199`) has no test that fails without it.
   Evidence: with `admin_notify_matrix.dart` reverted to 8b73a48 the only failures are `my notifications at 1280.0 / 390.0`; `notification matrix at 390.0` still passes (the footer never threw, it only squeezed). The brief: "Every fix gets a test … that fails without the fix". Assert, for example, that the sentence "event(s) overridden" is one or two lines tall at 390 (`getSize(...).height`), or that the list above it keeps a minimum height.
   Also at 320 px the new `buttons` Row (`admin_notify_matrix.dart:163`, "Reset all to defaults" + "Save") overflows by 5.8 px (probe log `notify-matrix-320.0`: `A RenderFlex overflowed by 5.8 pixels on the right … Row:lib/features/admin/admin_notify_matrix.dart:163:31`). A `Wrap`/`OverflowBar` instead of the fixed Row costs nothing.

##### Should fix

3. Missed sibling in the same dialog the agent fixed: Create / Edit user at 390, the "Temporary password (user must change it on first login)" label is cut to "Temporary password (us…" because the field shares a plain `Row` with two IconButtons (`admin_staff.dart:1047-1075`, untouched). Visible in the agent's own `user-create-dialog-after-390.png`. Move the instruction to `helperText` (helperMaxLines 2) or let the icons wrap under the field.

4. Missed sibling in the same file: User Management staff rows overflow between 600 and ~640 px (`admin_staff.dart:241` switches to the phone layout below 600, the console's narrow breakpoint is 640). Probe `user-management-600.0`: six rows `A RenderFlex overflowed by 9.4–42 pixels on the right … Row:lib/features/admin/admin_staff.dart:289:15` (name + pills beside the five icon actions). Pre-existing, but the agent recorded this screen as "no change needed". Use `AdminBreakpoints.narrow` (640) for `phone`, or wrap the pills.

5. Notification centre — the agent fixed the title but left the body cut: `admin_dashboard.dart:1296-1313` subtitle (body · department · time) is `maxLines: 2` with ellipsis; at 390 the agent's picture shows "Umrah package with transport, 4 travellers, from…" and "ZZ Noor Travels owes Rs 250,000 on this invoice. · 2…", and for a lead/invoice notification the tap opens nothing that shows the full text (`onTap` at :1232 only opens bookings and four report paths). The body is the narration the brief says must be readable in full. Let it take its lines on a phone (or `maxLines` 4).

6. Shots test is hard-wired to 390 for the drawer: `test/polish_console_shots_test.dart:541` `t.tapAt(const Offset(370, 400))` closes the drawer; at 360 or 320 that point is off-screen, the drawer stays open, the bell tap misses and the test fails for the wrong reason (`Found 0 widgets with text "Invoice MF-INV-ZZ-0001…"`). Use `Offset(w - 10, 400)` (or `Navigator.pop`) so the test can run at 360 as the brief asks.

7. Notification events matrix at 390: each row's description is cut at two lines ("…is the most expensive thing this business produces, so this on…", `admin_notify_matrix.dart:208-216` `maxLines: 2`), with no other place to read it. Pre-existing; same brief rule as item 5.

##### Notes

- Capability: nothing removed. "Mark all read" is one `TextButton`, moved from the title row to the `actions` footer; found exactly once at 1280 and at 390 (test asserts `findsOneWidget`); the mute toggle and preferences icon stay in the title; Close present. Pictures `notification-centre-after-1280/390.png` confirm.
- Create/Edit user: all fields present at 1280 (two per row, Department/Role/Active on one row) and at 390 (stacked); `AdaptiveRow` unwraps `Expanded` in the Column so no unbounded-height risk; `isExpanded: true` only widens the dropdowns; validation, `lockDept`, `grantable`, the role/department items and `_save` are untouched (diff is layout-only).
- Settings `_CardHeader`: Save buttons present and enabled (`_saving ? null : _save` unchanged) on all three cards at 1280 (`settings-after-1280.png`); below 520 px the button sits under the title. At 320 the title "WhatsApp & Push Notifications" wraps to two lines (no overflow) — acceptable. The `LayoutBuilder` sits in a bounded-width Column, so the `>= 520` branch cannot see an infinite width. The "Marketing & Tracking" header (`admin_settings.dart:1228`) keeps the old Row+Expanded shape; it did not break at 390 (its button is short) but it is the one remaining sibling.
- My notifications cells 84→100 px: dialog is `dialogWidth(context, 620)`; at 1280 the three cells (300) + label fit with room; below 520 the channels wrap under the label. The matrix (`_NotifyMatrixDialog`) rows themselves were not changed, so it did not get wider than its panel; `my-notifications-after-1280.png` confirms nothing crosses the panel edge.
- CEO tiles: `minHeight: 96` instead of `height: 96`, and a blank note line keeps rows level; no exception at any probed width 320–1920.
- Dark theme: no colour literal added anywhere in the diff; everything stays on `cc.*`.
- Real data: the test references `kSuperAdminEmails.first` only as the signed-in `_owner`'s address; the console renders that e-mail only inside the account popup menu (`admin_topbar.dart:503`), which no scene opens, and the staff list is filtered to drop that record. No picture carries it (checked `console-dashboard-after-1280.png`, `notification-centre-*`, `user-management-*`). No literal '@' address other than `example.test` in the diff.
- Other pre-existing 320-only faults seen in the probe (320 is below the brief's phone widths): `console_help.dart:86` Row overflows 29 px; Twilio sender helper still cut at four lines. Not regressions.
- Agent's "not fixed" items: the `_MarketingTrackingCard` Firestore read and the `ListTile` ink note are reasonable to leave; the shots test filters both (`[core/no-app]`, ink note) without hiding other errors.
- Leads screen has no default date filter (`_dates` null), so the fixed `_now` in the test will not expire.


---

## Area 6: Phone pass (360 / 390) and laptop pass (1280) over every screen

Pictures: `tool/polish-pictures/sweep/`.

### Area 6 — phone (360 / 390) and laptop (1280) sweep of every console screen

Harness: `test/polish_every_screen_test.dart` (branch `polish/area6`). It
mounts every `kAdminNavItems` destination plus the department-door
sections (Reports, Visa Travel Tracking, Documents, Service Rate
Management, Quotations, Service Catalogue) and Journal Entry, with
in-memory providers and fake servers, at 360x800, 390x844 and 1280x800,
as the owner and (where the screen reads the login) as a plain Sales
staff member; it records layout errors with their source line, counts
scrollables, taps the first primary button and checks any popup for a
Close control and that it closes; the console shell is walked from the
phone drawer (Admin door and Accounts & Finance door) and Back is
walked home. Per-mount notes: `build/test-output/polish/area6/sweep-before.log`
and `sweep-after.log`. Not swept: Import & Posting (Posting Center,
excluded; needs the whole posting server faked), Vendor WA Templates
(off the menu while the desk is archived).

Result: 37 destinations swept (plus the shell on three doors), 55 tests
green on `polish/area6` (`flutter test test/polish_every_screen_test.dart
test/admin_panel_test.dart` → `01:20 +55: All tests passed!`). One
shared root cause fixed here (AdminPanel, commit edce746); every other
finding lives in another area's file and is forwarded below. Layout
errors already forwarded are tolerated by name in the harness
(`_known`, with the owning area) so the branch stays green and the
test fails on anything new; each entry can go when that area's fix is
merged.

#### Screens — audit list (owner, 360 / 390 / 1280)

##### Dashboard (`lib/features/admin/admin_dashboard_home.dart`, `dashboard/ceo_overview.dart`)
- Finding (360): Company overview tiles overflow at the bottom
  (`dashboard/ceo_overview.dart:139` Column, 2 px and 19 px): the
  caption under "Sales this month" / "Customers owe us" is cut with the
  yellow stripe. 390 and 1280 clean.
  Status: not fixed — area 5 file. For area 5.
- Finding (360): tile label "AWAITING DECISI…" is ellipsised on the
  2-column phone grid (the eyebrow label does not wrap).
  Status: not fixed — area 5. Suggested: allow 2 lines for the eyebrow
  label at phone widths or shorten to "Awaiting reply".
- Dialog "New quotation": Close present, Escape closes. OK.
- Staff view: no finding at 360/390/1280.

##### Quotations (`lib/features/admin/widgets/admin_quotation_button.dart`, quotation/*)
- No layout error at 360/390/1280 (owner and staff). With the server
  unreachable the list shows the "Try again" state (fine).
- Dialog "New quotation": Close present, Escape closes. OK.

##### Website Leads (`lib/features/admin/admin_leads.dart`)
- No finding at 360/390/1280 (owner and staff). "New Lead" popup has
  Close, Escape closes.

##### CRM Insights (`lib/features/admin/admin_crm_insights.dart`)
- No finding at 360/390/1280.

##### Service Catalogue (`lib/features/admin/service_catalogue.dart`)
- No finding at 360/390/1280 (owner and staff).

##### Invoices & Receipts (`lib/features/admin/admin_invoices.dart`)
- No finding at 360/390/1280 (owner and staff). "New Invoice" popup
  has Close, Escape closes.

##### Group Tickets (`lib/features/admin/admin_group_tickets.dart`)
- Test: `test/polish_every_screen_test.dart` "Group Tickets lays out at
  360, 390 and 1280 (owner)" / "(staff)" (errors tolerated as forwarded).
- Finding (owner, 360 and 390): the ticket row (`admin_group_tickets.dart:296`
  ListTile) fails to lay out: the title Row (`:318`, headline +
  status chip + trip-type chip) and the seats Row (`:353`) are wider
  than the tile; the whole list throws "RenderBox was not laid out" at
  360 and 390 (owner sees cost column too). Staff at 360: the same two
  Rows overflow by 132 / 133 px.
  Status: not fixed — area 3 file. For area 3.
- Finding (all widths): the ListTile sits straight inside `AdminPanel`
  (a coloured Container), so Flutter reports "ListTile background
  color or ink splashes may be invisible" — the row's hover/pressed
  feedback never shows. Root cause is the shared panel: see "Fixed in
  this area".
- Dialog "New Group Ticket" (1280): Cancel in the footer only (no
  close icon in the header; acceptable by the rule). The segment cards
  carry a bare "×" (remove segment) with no tooltip — area 3, minor.

##### Booking CRM (`lib/features/admin/admin_booking_crm.dart`, `booking_quick_add.dart`)
- Finding (360 and 390, owner and staff): the "Add booking" popup's
  body Row overflows by 80 px on the right
  (`booking_quick_add.dart:291`: a `SizedBox(width: dialogWidth(context, 620))`
  inside a Row that is already capped at the dialog's width). The list
  itself is clean; 1280 clean.
  Status: not fixed — area 3. For area 3.
- Finding (360): the status pill in a phone card reads "CO…"
  (truncated "CONFIRMED") beside "READY".
  Status: not fixed — area 3.
- Dialog "Add booking": Close present; Escape does not close it
  (closes from its Close button). OK.

##### Transport dispatch (`lib/features/admin/ops/transport_dispatch.dart`)
- No finding at 360/390/1280.

##### Hotel check-ins (`lib/features/admin/ops/hotel_checkins.dart`)
- No finding at 360/390/1280.

##### Finance Dashboard (`lib/features/admin/admin_finance.dart`, `dashboard/accounts_queue.dart`)
- Finding (390): the phone view opens with the queue tiles flush at
  the very top (no heading / breathing room above "Invoices not in
  the ledger"). Status: not fixed — area 1/5, cosmetic.
- Finding (all widths): the queue tile "Invoices not in the ledger"
  (`dashboard/accounts_queue.dart:148`) opens a bare `Dialog` holding
  `InvoicePostingQueue` with NO Close control; "Bookings without an
  invoice" (`:164`) the same; "Unposted entries" (`:137`) opens a
  full-screen Dialog of the Posting Center. On a phone the 980-px
  dialog is the whole screen and only the system back closes it.
  Status: not fixed — area 5 file (dashboard/*). For area 5 (cc area 2
  for InvoicePostingQueue). Suggested: open them through
  `EntryDialogShell`/the console dialog frame with a Close icon.
- Layout: no overflow at 360/390/1280.

##### Chart of Accounts (`lib/features/admin/admin_finance.dart`)
- Finding (360: 45 px, 390: 15 px): in the "New Account" popup the
  "Sub-head for" dropdown row (`admin_finance.dart:6329`,
  DropdownButtonFormField with a long helper) overflows on the right.
  The list itself is clean; 1280 clean.
  Status: not fixed — area 1. For area 1.
- Dialog "New Account" (360/390): Close present, Escape closes.

##### General Ledger (`lib/features/admin/general_ledger.dart`)
- No finding at 360/390/1280.

##### Journal Entry (`lib/features/admin/admin_journal.dart`, excluded)
- No layout error at 360/390/1280 (owner). Mounted for findings only;
  file untouched.

##### Bank Reconciliation (`lib/features/admin/admin_reconcile.dart`)
- No finding at 360/390/1280.

##### Customers / Travel Agents / Vendors (`lib/features/admin/admin_finance.dart` FinPartiesScreen)
- No layout finding at 360/390/1280. "New Customer/Agent/Vendor" opens
  a popup on the phone (Close present) and a side panel on the laptop.

##### Statements (`lib/features/admin/finance_statement.dart`)
- No layout error at 360/390/1280. "Import Visa Entries" popup has
  Close.
- Finding (390): the party row's second line is cut
  ("CU-0001 · +92 300 0000001 · 0 entries · ta…") — the balance side
  takes the width. Status: not fixed — area 1. Suggested: let the meta
  line wrap to two lines on phones.

##### Posting Center (`lib/features/admin/admin_finance_saas.dart` PostingCenterScreen)
- No layout finding at 360/390/1280 (the server is not reachable in
  the harness; the error state is laid out cleanly).

##### Vouchers (`lib/features/admin/admin_finance.dart` VouchersScreen)
- No layout error at 360/390/1280. "Any date" popup has Close.
- Finding (390): the voucher-type pill is cut ("CUSTOMER RECE…") and
  the narration is ellipsised after two lines on the phone card; the
  four row actions are icon-only. Status: not fixed — area 1.
  Suggested: short pill labels on phones ("RECEIPT"), narration in
  full (it is the one thing a phone reader needs), tooltips confirmed
  on the icons.

##### Bank & Cash (`lib/features/admin/admin_finance.dart` BankCashScreen)
- No finding at 360/390/1280. "Receive money" popup has Close (Escape
  does not close it; the button does).

##### Service Costing (`lib/features/admin/admin_finance_saas.dart`)
- No finding at 360/390/1280. "Costing report" / "Enter costs" popups
  have Close.

##### Reports & Statements (`lib/features/admin/admin_finance.dart` FinanceReportsScreen)
- No finding at 360/390/1280.

##### Tax & Charges (`lib/features/admin/admin_finance_saas.dart`)
- No finding at 360/390/1280. "Add charge" popup has Close.

##### Document Branding (`lib/features/admin/admin_finance_saas.dart`)
- No finding at 360/390/1280.

##### Google Sheets (`lib/features/admin/admin_sheets.dart`)
- No layout finding. "Connect Sheet" popup has Close.
- ListTile inside `AdminPanel` (`admin_sheets.dart:286`): invisible
  press feedback — shared root cause, see "Fixed in this area".

##### User Management (`lib/features/admin/admin_staff.dart`)
- Finding (360 and 390): in the Create User form the Department / Role
  Row (`admin_staff.dart:966`, 188 px) and the Role dropdown
  (`admin_staff.dart:1001`, 137 px) overflow on the right: two
  dropdowns side by side at phone width.
  Status: not fixed — area 5. For area 5. Suggested: stack the two
  fields when the form is narrower than ~480 px.
- Finding (all widths): a "Create test users (dev)" button sits in the
  live toolbar beside "Create User" — debug tooling on a staff screen.
  Status: not fixed — area 5 (do not remove without the owner; at
  least gate it to non-production or a super-admin-only overflow).
- Finding (390): the row subtitle "<e-mail> · <phone>" is cut
  ("+92 30…") on a phone; the phone number is lost.
  Status: not fixed — area 5. Suggested: second line for the phone.
- ListTile inside `AdminPanel` (`admin_staff.dart:267`): shared root
  cause, see "Fixed in this area".
- Dialog "Create User": Close present, Escape closes.

##### WhatsApp Templates (`lib/features/admin/admin_whatsapp_templates.dart`)
- No finding at 360/390/1280. "Reset all to defaults" confirm has Close.

##### Twilio / WhatsApp Setup (`lib/features/admin/admin_twilio.dart`)
- No finding at 360/390/1280.

##### Email & AI Setup (`lib/features/admin/admin_email_ai.dart`)
- Finding (360 only): the Gmail vault panel header Row
  (`admin_email_ai.dart:419`: eyebrow "MAVENSFLY GMAIL (SECOND MAILBOX)"
  + Spacer + status chip "Saved · <user>") overflows by 53 px. 390 and
  1280 clean. Suggested: `Expanded` on the eyebrow text, or wrap.
  Status: not fixed — area 5. For area 5.
- Note: the SMTP user field shows the company mailbox address as its
  value in the picture (it is the screen's own default, not a customer).

##### System Logs (`lib/features/admin/admin_logs.dart`)
- No finding at 360/390/1280. "Speed report" popup has Close.

##### Settings (`lib/features/admin/admin_settings.dart`, `admin_notify_matrix.dart`)
- Finding (360): the "Event & channel matrix" dialog
  (`admin_notify_matrix.dart:86`) overflows by 255 px at the bottom on
  a 360 x 800 phone: the matrix is not in a scroll view at that
  height. 390 and 1280: no overflow.
  Status: not fixed — area 5. For area 5.
- Finding (all widths): tiles inside the matrix dialog sit in a
  coloured box with no Material between (Flutter: "ListTile background
  color or ink splashes may be invisible") — the same defect the
  shared panel had; this one is the dialog's own box.
  Status: not fixed — area 5.
- Finding (360): the Marketing tracking card reads Firestore directly
  in its build path (`admin_settings.dart:1100`
  `FirebaseFirestore.instance.doc('settings/marketing').get()`), so in
  the harness it throws; on 390/1280 the card is below the fold and is
  not built until scrolled. Not a layout defect staff see; recorded so
  the lead knows the card is the one piece of Settings that bypasses
  the providers.
  Status: not fixed — area 5.
- 390 / 1280: no finding.

##### Reports (`lib/features/admin/reports_hub.dart`)
- No layout error at 360/390/1280 (owner and staff).
- Finding (390): the report cards stop ~80 px short of the right edge
  (a max width or a grid column leaves an empty strip) while the chips
  above use the full width. Status: not fixed — area 1 (reports_hub).

##### Visa Travel Tracking (`lib/features/admin/visa_travel_report.dart`)
- No finding at 360/390/1280.

##### Documents (`lib/features/admin/documents/document_library.dart`)
- No finding at 360/390/1280 (owner and staff). "Upload" popup has
  Close.

##### Service Rate Management (`lib/features/admin/service_rate_management.dart`)
- No finding at 360/390/1280. "Add rate" popup has Close.

##### Console shell + phone drawer (`lib/features/admin/admin_dashboard.dart`, widgets/admin_sidebar.dart, admin_topbar.dart)
- The CEO and Admin doors are opened by e-mail address
  (`department_portal.dart:179` `kSuperAdminEmails`), so a test login
  cannot walk them; the harness walks the Sales and Operations doors
  as a system admin and the Accounts & Finance door as an Accounts
  manager at 360 and 390. Content & System destinations (User
  Management, Settings, WhatsApp, Twilio, Email & AI, System Logs,
  Google Sheets) are reached only through those two doors and are
  therefore swept as screens, not from the drawer.
- Drawer: every row of each door opens its screen and the drawer
  closes after the tap (no finding), apart from Group Tickets, whose
  row throws on a phone (area 3, above).
- Back on a phone: the bar is compact under 640 px and Back / Forward
  live in the account menu (top right) as menu entries. That is the
  console's design (S-6); recorded here because a new staff member
  will look for an arrow. No change.
- No layout error in the shell itself at 360/390.

#### Fixed in this area

##### AdminPanel rows showed no hover / press feedback (`lib/features/admin/widgets/admin_ui.dart` AdminPanel)
- Finding (all widths): a ListTile placed straight in the panel paints
  its hover/press ink on the nearest Material, which was the page
  under the panel's white, so the row looked dead under the pointer
  (Flutter reports "ListTile background color or ink splashes may be
  invisible"). Nine screens do this: admin_group_tickets:296,
  admin_staff:267, admin_sheets:286, admin_settings (three
  SwitchListTiles in the Notifications card), admin_visas:146,
  booking_calendar_view:277, admin_packages:345, admin_content_cms:350,
  admin_marketing:324.
  Status: fixed in edce746 — the panel carries its own transparent
  Material; border, radius, shadow and padding unchanged. The sweep
  no longer reports the warning on Group Tickets, User Management,
  Google Sheets or the Settings cards.
  Test: `test/admin_panel_test.dart` "a ListTile straight inside an
  AdminPanel paints its ink on a Material above the panel colour"
  (fails without the fix), "the panel keeps its padding and still
  holds plain content".

##### The harness itself (`test/polish_every_screen_test.dart`, commit 4262d0c)
- 55 tests: one per destination and login, the sweep-coverage check,
  six shell walks. Every mount asserts no new layout error, that any
  popup from the first primary button has a Close control and closes,
  and writes its picture.

#### Screens of this area with no menu entry (not swept)
- admin_marketing.dart, admin_packages.dart, admin_content_cms.dart,
  admin_services_cms.dart, admin_delivery.dart, brochure_library.dart,
  marketing_perf.dart, catalogue_editor.dart, campaign_form_panel.dart,
  campaign_routing_panel.dart, admin_hotel_desk.dart (archived desk),
  finance_notes.dart: none is reachable from any door's menu today
  (website editing left the console 2026-12-16; the desk is archived),
  so they were not swept; untouched. speed_report.dart is the "Speed
  report" popup of System Logs: Close present, no layout error at
  360/390/1280.

#### For area 1
- `admin_finance.dart:6329` — New Account popup: "Sub-head for"
  dropdown row overflows 45 px at 360 / 15 px at 390.
- `admin_finance.dart` Vouchers phone card: type pill cut
  ("CUSTOMER RECE…"), narration ellipsised at two lines, icon-only
  actions.
- `finance_statement.dart` Statements phone row: meta line cut.
- `reports_hub.dart` at 390: cards stop ~80 px short of the right
  edge.
- Finance Dashboard at 390 opens with the queue tiles flush at the top.

#### For area 3
- `admin_group_tickets.dart:318` and `:353` — title Row and seats Row
  overflow (132/133 px at 360 for staff; for the owner the tile fails
  to lay out at 360 and 390). Suggested: wrap chips under the headline
  (`Wrap`) and give the seats meter a `Flexible`.
- `booking_quick_add.dart:291` — Add booking popup: fixed
  `SizedBox(width: dialogWidth(context, 620))` inside the body Row
  overflows 80 px at 360 and 390.
- `admin_booking_crm.dart` — phone card status pill truncated to
  "CO…" beside "READY" at 360.

#### For area 5
- `dashboard/ceo_overview.dart:139` — Company overview tile Column
  overflows 2 / 19 px at 360.
- `admin_dashboard_home.dart` — tile eyebrow "AWAITING DECISI…"
  ellipsised at 360.
- `dashboard/accounts_queue.dart:148`, `:164`, `:137` — queue popups
  without a Close control.
- `admin_staff.dart:966` and `:1001` — Create User: Department / Role
  dropdowns in one Row overflow 188 / 137 px at 360 and 390.
- `admin_staff.dart` — "Create test users (dev)" button on the live
  toolbar; row subtitle cuts the phone number at 390.
- `admin_email_ai.dart:419` — Gmail vault header Row overflows 53 px
  at 360.
- `admin_settings.dart:1100` — Marketing tracking card reads Firestore
  in build (no provider).
- `admin_notify_matrix.dart:86` — Event & channel matrix dialog
  overflows 255 px at the bottom at 360 x 800 (no scroll view); its
  tiles sit in a coloured box with no Material (dead hover/press).
- `admin_dashboard_home.dart` / dashboard: the phone drawer and Back
  via the account menu work on every door; no change asked.

#### Findings in excluded files (for the lead)
- `admin_journal.dart` (Journal Entry): no layout error at 360/390/1280
  in the sweep; nothing to report.
- `service_posting_screen.dart` (Import & Posting / Posting Center):
  not mounted by this harness (needs the whole posting server faked);
  the Posting Center screen (admin_finance_saas.dart) lays out cleanly
  in its error state at all three widths.
- `dashboard/accounts_queue.dart:137` — "Unposted entries" opens the
  Posting Center in a `Dialog.fullscreen` with no Close of its own on a
  phone (the screen's own header is relied on).

#### Pictures
`build/test-output/polish/area6/` — 212 BEFORE and 215 AFTER pictures:
`<screen>-<stage>-<width>.png` for every destination at 360, 390 and
1280 (owner; `<screen>-staff-…` for the department view), popups as
`<screen>-<button>-<stage>-<width>.png` (e.g.
`booking-crm-add-booking-before-360.png`,
`finance-dashboard-invoices-not-in-the-ledger-after-390.png`,
`user-management-create-user-before-390.png`), the shell as
`console-shell-<door>-<stage>-<width>.png` and
`console-drawer-<door>-<stage>-<width>.png` for the sales, operations
and finance doors at 360 and 390 (AFTER only — the shell had no fix;
the earlier BEFORE runs stopped at the CEO/Admin door gate). The
per-mount notes are `sweep-before.log` and `sweep-after.log` in the
same folder.


---

## Picture index

File names: `<screen>-<before|after>-<width>.png`; dialogs `<screen>-<dialog>-<before|after>-<width>.png`. A screen with an after picture and no before picture broke so badly before the fix that it could not be drawn (noted in the area text), or had no change (shell pictures of the sweep).

### finance (141 pictures)

| Screen | Pictures |
|---|---|
| `account-ledger-popup` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `account-ledger-popup-ar` | after 360, after 390, after 1280 |
| `bank-cash` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `bank-reconciliation` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `bank-reconciliation-empty` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `bank-transfer-popup` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `chart-of-accounts` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `customers` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `document-branding` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `finance-dashboard` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `finance-reports` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `general-ledger` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `journal-entry` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `new-account-popup` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `new-customer-popup` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `report-trial-balance` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `reports-hub` | after 360, after 390, after 1280 |
| `statement-agent` | after 360, after 390, after 1280 |
| `statement-entry-popup` | after 360, after 390, after 1280 |
| `statements-list` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `tax-charge-popup` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `tax-charges` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `travel-agents` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `voucher-new-payment` | before 1280, after 360, after 390, after 1280 |
| `voucher-view-popup` | before 1280, after 360, after 390, after 1280 |
| `vouchers` | before 360, before 390, before 1280, after 360, after 390, after 1024, after 1280 |

### invoices (124 pictures)

| Screen | Pictures |
|---|---|
| `bill-travellers` | before 390, before 1280, after 390, after 1280 |
| `bulk-send-email` | before 390, before 1280, after 390, after 1280 |
| `combined-receipt` | before 390, before 1280, after 390, after 1280 |
| `document-library` | before 390, before 1280, after 390, after 1280 |
| `document-trail` | after 390, after 1280 |
| `excess-allocation` | before 390, before 1280, after 390, after 1280 |
| `file-ready-sheet` | before 390, before 1280, after 390, after 1280 |
| `file-viewer` | before 390, before 1280, after 390, after 1280 |
| `invoice-costs` | before 390, before 1280, after 390, after 1280 |
| `invoice-detail` | before 390, before 1280, after 390, after 1280 |
| `invoice-editor` | before 390, before 1280, after 390, after 1280 |
| `invoices-list` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `new-agent` | before 390, before 1280, after 390, after 1280 |
| `pdf-menu-button` | before 1280, after 1280 |
| `quotation-agent-picker` | before 1280, after 1280 |
| `quotation-bookings` | before 390, before 1280, after 390, after 1280 |
| `quotation-builder` | before 390, before 1280, after 390, after 1280 |
| `quotation-confirm` | before 390, before 1280, after 390, after 1280 |
| `quotation-conversion` | before 1280, after 1280 |
| `quotation-detail` | before 390, before 1280, after 390, after 1280 |
| `quotation-list` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `quotation-masters` | before 390, before 1280, after 390, after 1280 |
| `quotation-new-flow` | before 390, before 1280, after 390, after 1280 |
| `quotation-pdf-actions` | before 390, before 1280, after 390, after 1280 |
| `quotation-profit` | before 1280, after 1280 |
| `quotation-work` | before 1280, after 1280 |
| `receipt-detail` | before 390, before 1280, after 390, after 1280 |
| `receipt-edit` | before 390, before 1280, after 390, after 1280 |
| `receive-payment` | before 390, before 1280, after 390, after 1280 |
| `send-email` | before 390, before 1280, after 390, after 1280 |
| `service-form-visa` | before 390, before 1280, after 390, after 1280 |
| `shared-numbers` | before 390, before 1280, after 390, after 1280 |
| `travel-details` | before 390, before 1280, after 390, after 1280 |

### bookings (128 pictures)

| Screen | Pictures |
|---|---|
| `booking-calendar` | before 390, before 1280, after 390, after 1280 |
| `booking-crm` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `booking-crm-all` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `booking-departures` | before 390, before 1280, after 390, after 1280 |
| `booking-detail` | before 390, before 1280, after 390, after 1280 |
| `booking-documents` | before 390, before 1280, after 390, after 1280 |
| `booking-quick-add` | before 390, before 1280, after 390, after 1280 |
| `booking-reports` | before 390, before 1280, after 390, after 1280 |
| `group-ticket-editor` | before 1280, after 360, after 390, after 1280 |
| `group-tickets` | before 1280, after 360, after 390, after 1280 |
| `hotel-checkins` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `hotel-stay` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `missing-dates-banner` | before 390, before 1280, after 390, after 1280 |
| `pilgrims-editor` | before 390, before 1280, after 390, after 1280 |
| `pilgrims-panel` | before 390, before 1280, after 390, after 1280 |
| `ticket-change-editor` | before 390, before 1280, after 390, after 1280 |
| `ticket-changes` | before 390, before 1280, after 390, after 1280 |
| `ticket-issue` | before 390, before 1280, after 390, after 1280 |
| `transport-dispatch` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `transport-drivers` | before 390, before 1280, after 390, after 1280 |
| `transport-lane-sheet` | after 390 |
| `transport-trip` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `traveller-lists` | before 390, before 1280, after 390, after 1280 |
| `traveller-register` | before 390, before 1280, after 390, after 1280 |
| `traveller-timeline` | before 390, before 1280, after 390, after 1280 |
| `umrah-voucher` | before 390, before 1280, after 390, after 1280 |
| `visa-editor` | before 390, before 1280, after 390, after 1280 |
| `visa-tracking` | before 390, before 1280, after 390, after 1280 |
| `visa-travel-tracking` | before 390, before 1280, after 390, after 1280 |
| `visa-travel-traveller` | before 1280, after 390, after 1280 |

### vendors (123 pictures)

| Screen | Pictures |
|---|---|
| `booking-cost-link` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `booking-cost-link-picked` | after 360, after 390, after 1280 |
| `booking-costing-panel` | before 390, before 1280, after 390, after 1280 |
| `catalogue-compare` | before 1280, after 390, after 1280 |
| `catalogue-detail` | before 1280, after 390, after 1280 |
| `costing-delete-dialog` | before 390, before 1280, after 390, after 1280 |
| `costing-edit-dialog` | before 390, before 1280, after 360, after 390, after 1280 |
| `costing-removed-rows` | before 390, before 1280, after 390, after 1280 |
| `costing-report` | before 390, before 1280, after 390, after 1280 |
| `invoice-costs` | before 390, before 1280, after 390, after 1280 |
| `notification-pipelines` | before 390, before 1280, after 390, after 1280 |
| `pay-vendor` | before 390, before 1280, after 390, after 1280 |
| `procurement-glossary` | before 390, before 1280, after 390, after 1280 |
| `procurement-settings` | before 390, before 1280, after 390, after 1280 |
| `rate-edit-dialog` | before 390, before 1280, after 390, after 1280 |
| `rate-picker` | before 390, before 1280, after 390, after 1280 |
| `service-catalogue` | before 390, before 1280, after 390, after 1280 |
| `service-costing-missing` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `service-costing-standard` | before 390, before 1280, after 360, after 390, after 1280 |
| `service-rates` | before 390, before 1280, after 390, after 1280 |
| `services-registry` | before 390, before 1280, after 390, after 1280 |
| `statement-entry-vendor` | after 390, after 1280 |
| `statement-vendor` | before 390, before 1280, after 390, after 1280 |
| `uncosted-report` | before 390, before 1280, after 390, after 1280 |
| `vendor-bill-trail` | before 390, before 1280, after 390, after 1280 |
| `vendor-dialog` | before 390, before 1280, after 390, after 1280 |
| `vendor-ledger-popup` | before 390, before 1280, after 390, after 1280 |
| `vendor-pipeline` | before 390, before 1280, after 390, after 1280 |
| `vendor-spend` | before 390, before 1280, after 390, after 1280 |
| `vendors` | before 360, before 390, before 1280, after 360, after 390, after 1280 |

### console (81 pictures)

| Screen | Pictures |
|---|---|
| `accounts-queue-bookings-dialog` | after 360, after 390, after 1280 |
| `accounts-queue-ledger-dialog` | after 360, after 390, after 1280 |
| `console-dashboard` | after 360, after 390, after 1280 |
| `console-drawer` | after 360, after 390 |
| `console-help` | after 360, after 390, after 1280 |
| `crm-insights` | after 360, after 390, after 1280 |
| `department-chooser` | after 360, after 390, after 1280 |
| `email-ai-setup` | after 360, after 390, after 1280 |
| `entrance` | after 360, after 390, after 1280 |
| `entrance-sign-in-dialog` | after 360, after 390, after 1280 |
| `erase-data-dialog` | after 360, after 390, after 1280 |
| `google-sheets` | after 360, after 390, after 1280 |
| `lead-detail-dialog` | after 360, after 390, after 1280 |
| `my-notifications` | after 360, after 390, after 1280 |
| `notification-centre` | after 360, after 390, after 1280 |
| `notify-matrix` | after 360, after 390, after 1280 |
| `offline-bar` | after 360, after 390, after 1280 |
| `settings` | after 360, after 390, after 1280 |
| `staff-access-problem` | after 360, after 390, after 1280 |
| `system-logs` | after 360, after 390, after 1280 |
| `twilio-setup` | after 360, after 390, after 1280 |
| `user-create-dialog` | after 360, after 390, after 1280 |
| `user-management` | after 360, after 390, after 620, after 1280 |
| `vendor-wa-templates` | after 360, after 390, after 1280 |
| `website-leads` | after 360, after 390, after 1280 |
| `whatsapp-templates` | after 360, after 390, after 1280 |
| `wrong-department` | after 360, after 390, after 1280 |

### sweep (424 pictures)

| Screen | Pictures |
|---|---|
| `bank-cash` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `bank-cash-receive-money` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `bank-reconciliation` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `booking-crm` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `booking-crm-add-booking` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `booking-crm-staff` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `booking-crm-staff-add-booking` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `chart-of-accounts` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `chart-of-accounts-new-account` | before 360, before 390, after 360, after 390 |
| `console-drawer-finance` | after 360, after 390 |
| `console-drawer-operations` | after 360, after 390 |
| `console-drawer-sales` | after 360, after 390 |
| `console-shell-finance` | after 360, after 390 |
| `console-shell-operations` | after 360, after 390 |
| `console-shell-sales` | after 360, after 390 |
| `crm-insights` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `customers` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `customers-new-customer` | before 360, after 360 |
| `dashboard` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `dashboard-new-quotation` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `dashboard-staff` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `dashboard-staff-new-quotation` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `document-branding` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `documents` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `documents-staff` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `documents-staff-upload` | before 360, before 390, before 1280 |
| `documents-upload` | before 360, before 390, before 1280 |
| `email-ai-setup` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `finance-dashboard` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `finance-dashboard-invoices-not-in-the-ledger` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `general-ledger` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `google-sheets` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `google-sheets-connect-sheet` | before 360, before 390, after 360, after 390 |
| `google-sheets-connect-your-first-sheet` | before 1280, after 1280 |
| `group-tickets` | before 1280, after 1280 |
| `group-tickets-new-group-ticket` | before 1280, after 1280 |
| `group-tickets-staff` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `hotel-checkins` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `invoices-receipts` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `invoices-receipts-new-invoice` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `invoices-receipts-staff` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `invoices-receipts-staff-new-invoice` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `journal-entry` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `journal-entry-22-dec-2026` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `posting-center` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `quotations` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `quotations-new-quotation` | before 360, after 360 |
| `quotations-staff` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `quotations-staff-new-quotation` | before 360, after 360 |
| `reports` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `reports-staff` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `reports-statements` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `service-catalogue` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `service-catalogue-staff` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `service-costing` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `service-costing-costing-report` | before 360, before 390, after 360, after 390 |
| `service-costing-enter-costs` | before 1280, after 1280 |
| `service-rate-management` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `service-rate-management-add-rate` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `settings` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `settings-event-channel-matrix` | after 360, after 390, after 1280 |
| `statements` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `statements-import-visa-entries` | before 360, before 390, after 360, after 390 |
| `system-logs` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `system-logs-speed-report` | before 360, before 390, after 360, after 390 |
| `tax-charges` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `tax-charges-add-charge` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `transport-dispatch` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `travel-agents` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `travel-agents-new-agent` | before 360, before 390, after 360, after 390 |
| `twilio-whatsapp-setup` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `user-management` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `user-management-create-user` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `vendors` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `vendors-new-vendor` | before 360, before 390, after 360, after 390 |
| `visa-travel-tracking` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `vouchers` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `vouchers-any-date` | before 360, before 390, after 360, after 390 |
| `website-leads` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `website-leads-new-lead` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `website-leads-staff` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `website-leads-staff-new-lead` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `whatsapp-templates` | before 360, before 390, before 1280, after 360, after 390, after 1280 |
| `whatsapp-templates-reset-all-to-defaults` | before 360, before 390, before 1280 |
