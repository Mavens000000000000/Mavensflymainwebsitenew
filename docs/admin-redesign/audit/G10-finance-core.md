# Accounting — core finance screens — audit

Verified 2026-12-03 by an independent re-read: 0 refuted, 11 corrected, 6 screens added, 10 problems added.

## Summary for synthesis

- **What these screens are for.** `lib/features/admin/admin_finance.dart` is the accounts department's daily ledger: Finance Dashboard, Bank & Cash, Vouchers (the register plus the one voucher form used everywhere, including Posting Center), Customers, Vendors, File Costing, Chart of Accounts and Reports & Statements. Every section sits behind `_accountsDept` (Super Admin, or Accounts department with `accounts.view`, admin_dashboard.dart:111).
- **Count.** 31 inventory entries, G10-S1 to G10-S31:
  - 8 sidebar sections (Customers and Vendors share one class);
  - 19 dialogs, pickers and menus: voucher form, New Voucher type menu, void confirm, attachment viewer, party form, party ledger, import confirm, file-from-booking picker, file form, delete-file confirm, account form, account ledger, report date picker, report dialog, and (added on verification) the voucher date picker, the register's date-range filter, the party search suggestions, the attach-document picker and the import file picker;
  - 4 notable widgets: voucher row, report table, KPI card, dashboard panel.
- **No gateway.** Nothing here calls `POST /admin/gateway`. Every write goes straight to Firestore (`finTxns`, `finTxns/{id}/blob/main`, `finAccounts`, `parties`, `bookingFiles`, `activity`), and every read is a Firestore stream or get. Every `saveDoc`/`addDoc`/`deleteDoc` writes the document first and an `activity` entry second, so a failed log write reports a failed save for a document that was in fact written.
- **Four blockers (after verification).**
  1. **G10-P2.** If the sale voucher fails after the booking file has been written, importing the booking again says 'nothing was posted again' and the sale is never posted.
  2. **G10-P4.** The 'Cash / bank account' box can show one account while the voucher posts to 'cash'.
  3. **G10-P6.** A cost line typed as '12,000' with no description is dropped on save, so the saved margin differs from the one on screen.
  4. **G10-P8.** 'From Booking' has no spinner and no error handling, and the bookings read needs 'bookings.view', which the File Costing gate does not check: for such a user the button never does anything.
- **Next most serious (major).**
  - Reports are a one-time snapshot that treats 'not loaded' or 'failed' as empty books, and never refresh (G10-P1, corrected from blocker: the landing Dashboard usually has the ledger loaded; the file-profit reports and the failure cases are still wrong).
  - A follow-up write failing after the voucher is saved shows 'Voucher failed', inviting a duplicate (G10-P3, corrected from blocker: rare).
  - 'Save File' failures are silent, and a failed log write can lead to a duplicate file (G10-P5, corrected from blocker).
  - One click outside any form dialog, or Esc, discards everything typed without asking (G10-P58, added).
  - 'New Account' and the File Costing actions ignore 'coa'/'costing', and the server accepts the save, so those permissions protect nothing (G10-P25, corrected: it was described as a permission error).
- **Recurring patterns.**
  - Saves give no success message. The voucher reference (MF-VCH-…) is never shown after saving (G10-P11). 'Approve entry' is silent (G10-P7).
  - Validation happens only on submit, as a snackbar behind the dialog barrier. Three forms do nothing at all when the name is empty (G10-P12, G10-P23). The party import silently imports nothing when the headings differ in case, and cannot pick an .xlsx (G10-P53).
  - Raw `$e` appears in error text (G10-P15).
  - Streams other than the ledger have no loading state. Booking files really show a false "empty" (G10-P27, G10-P30). For accounts and parties it is a first-moments or failure case, because the landing Dashboard's 'Accounts Pulse' keeps those streams loaded (G10-P28, P29, P30, corrected to minor).
  - Phone layouts break in the Vouchers toolbar and rows, the Bank & Cash header, the dashboard panels and the file form (G10-P17 to P20, G10-P52).
  - Dates use a local 'd MMM yy' instead of the console's 'd MMM yyyy' (G10-P56).
- **Permissions defined but not enforced:** `coa`, `costing`/`costingView`, `reports`, `journal`, `edit`, `parties` (the voucher form's 'New customer' icon), and `export` on ledgers and reports. The server rules check only `approve` and `void`; everything else is button-hiding or nothing (business flags 1-4, 15, 16).
- **Already good.**
  - `AsyncSection` gives a skeleton, an explained error and 'Try again' for the ledger stream on 5 screens.
  - Void asks first and keeps the voucher for audit. Delete file asks first with an honest message.
  - The FX helper text checks the arithmetic live. The party search finds people by name or phone, and a new party can be created from inside the voucher form and is then selected.
  - The import skips duplicates, booking import can be repeated without double-posting, and the tax split is honest.
  - Dialogs are clamped to the viewport. The File Costing toolbar is already a Wrap.
- **Hard constraints touched.**
  - Numbering: `docNumber('MF-VCH')` (1434), `docNumber('MF-FILE')` (2741), `stableImportRef('MF-FILE'|'MF-VCH-BK')` and the `-TAX` suffix (2195, 2241, 2309).
  - Money rules: the debit/credit mapping (1422-1430), net-of-tax sale plus a tax journal (2277, 2295), import vouchers dated on the booking date (2264), and the FX rule `fxAgreesPkr`, which mirrors firestore.rules (1364).
  - Documents: statement, ledger and report PDFs built with `exportPdf(... signature: true)`, and the per-row voucher PDF (793). Exported rows carry this file's 'd MMM yy' dates, so fixing G10-P56 changes document text (an owner decision).
  - Source guards: `tool/rules/partymatch.test.mjs` reads this file and pins the party Autocomplete, the two-years-ahead voucher date, decimal rounding and the 'is not a number' message.
  - No Urdu/English print gate and no PDF theme picker are reached from this file.
- **Design system.** Entirely the older console system: `cc.*` 72 times, `AppType.*` 61, `AppSpace.*` 76 lines, 33 `fontSize:` literals (including 8.5px labels, G10-P60), a hand-made gold-gradient primary button, and 0 `AdminColors`.

## Files covered

| File | Lines | Range read |
|---|---|---|
| lib/features/admin/admin_finance.dart | 3652 | 1-3652 (every line) |

Read to verify behaviour, not audited: admin_dashboard.dart:105-216 (sidebar gates), widgets/admin_ui.dart:339-395, 566-569, 715-778, 994-1001 (AsyncSection, dialogWidth, confirmDialog, runGuarded, rs), admin_providers.dart:109-124 and 505-649 (finPermsProvider, logChange, saveDoc/addDoc/deleteDoc), data/finance_providers.dart:25-60 and 544-576 (streams, seedDefaultAccounts), data/models/finance_models.dart:179-183, 219-225 and 482-513 (labels, permissions), core/utils/export/exporter.dart:27-76. Re-read on verification: firestore.rules:641-687, 704-711, 736-763, 859-863, 1075-1079 (who may write what); admin_dashboard_home.dart:385-397, 768-796 (Accounts Pulse keeps the ledger, accounts and parties streams loaded); admin_dashboard.dart:176-203; core/utils/export/csv_import.dart:50-61; data/import_dedupe.dart:93-106; data/models/permissions.dart:260-272; core/utils/export/exporter.dart:27-140; widgets/admin_ui.dart:1002-1018; tool/rules/partymatch.test.mjs:27-148.

## Screen inventory

All paths below are in `lib/features/admin/admin_finance.dart` unless another file is named.

### G10-S1 Finance Dashboard
- **Where:** `FinanceDashboardScreen` :41 → `_OverviewTab` :211.
- **Reached from:** the sidebar item 'Finance Dashboard' (admin_dashboard.dart:167).
- **Who:** `_accountsDept`.
- **Purpose:** money position at a glance.
- **Primary action:** none. There is no page title.
- **Data shown:**
  - Eight `_Kpi` tiles (:259-274): 'Cash & Bank', 'Receivable (customers owe)', 'Payable (we owe vendors)', 'Income · this month', 'Expenses · this month', 'Net profit · this month', 'Open files', 'Margin on all files'. Labels are rendered upper-case at fontSize 8.5 (:357-362).
  - Panel 'CASH & BANK BALANCES' (:283): name and balance for each enabled cash/bank account.
  - Panel 'SALES BY DEPARTMENT · THIS MONTH' (:297): income accounts in group exactly 'Sales'.
- **Actions:** none. The tiles and panels are not clickable. On first run with no accounts, it seeds the default chart of accounts with `Future.microtask(seedDefaultAccounts)` (:58), without error handling.
- **Loading:** `AsyncSection` skeleton on the ledger stream (:222-228). The accounts, parties and files streams are not guarded (:216, :230, :231), so their figures read Rs 0 until loaded.
- **Empty:** 'Setting up your chart of accounts…' (:289), shown whenever there are no enabled cash accounts. 'No sales vouchers this month yet.' (:305).
- **Error:** ledger stream → 'Could not load the finance dashboard' plus an explanation and 'Try again' (admin_ui.dart:372-387). Other streams fail silently as zeros.
- **Feedback / destructive:** n/a.
- **Narrow:** the tiles are a 250px fixed width in a `Wrap` (:342), which is fine. The two panels sit side by side in a `Row` of two `Expanded` (:278-310), about 170px each on a phone. Each panel row is a `spaceBetween` Row of two unwrapped Texts (:319-325), so long account names collide with the figures. Breaks at ~390px (corrected on verification: was risky; see G10-P52).
- **Design system:** old (`cc.*`, `AppType`, `AppShadows.rest`).

### G10-S2 Bank & Cash Accounts
- **Where:** `BankCashScreen` :108.
- **Reached from:** 'Bank & Cash' (admin_dashboard.dart:204).
- **Who:** `_accountsDept`; 'Transfer' needs `post` (:141).
- **Purpose:** balances of every cash/bank account.
- **Primary action:** 'Transfer' (:148), which opens G10-S8 as a Transfer.
- **Data shown:** title 'Bank & Cash Accounts' (:135) and 'Total Rs …' (:137). The helper line 'Add more bank or cash accounts from Chart of Accounts (mark them "Cash or bank account").' (:153). One card per account with its name, '<currency> · tap for full ledger' (:187) and the balance, in red if negative.
- **Actions:** tap a card → G10-S20 ledger (:166-168); 'Transfer'.
- **Loading:** skeleton on the ledger only (:117-123). Accounts are not guarded (:114).
- **Empty:** none. The list is blank under the helper line.
- **Error:** explained (AsyncSection 'Could not load bank & cash').
- **Feedback / destructive:** n/a.
- **Narrow:** the header `Row` with Text, Text, `Spacer` and `FilledButton` (:134-150) cannot shrink, so it breaks at 390px.
- **Design system:** old (`AppColors.inkGradient` :173, `cc.gold300`).

### G10-S3 Vouchers
- **Where:** `VouchersScreen` :66 → `_VouchersTab` :418.
- **Reached from:** 'Vouchers' (admin_dashboard.dart:201).
- **Who:** `_accountsDept`; 'New Voucher' needs `post` (:483); exports need `export` (:579).
- **Purpose:** the voucher register.
- **Primary action:** 'New Voucher' (:516). It is a hand-built gold-gradient Container (:504-521) that opens the G10-S4 menu. When the register is pinned to one type it reads 'New <type>'.
- **Toolbar (one Row, :482-594):**
  - Type dropdown 'All types' plus the seven types (:525-536). Hidden when pinned.
  - Search 'Search ref / party / amount…' (:544). It matches reference, description, party name and the raw amount (:470-474).
  - Date-range icon, tooltip 'Filter by date range' or '<from> – <to> (tap to change, long-press to clear)' (:554-557). Opens the Material date range picker, capped at tomorrow (:562).
  - 'Clear date filter' cross (:575).
  - 'Export to Excel (.xlsx)' (:581) and 'Export / print PDF' (:587). These build 'mavensfly-vouchers' (.xlsx) and a 'Voucher Register' PDF with the columns Date, Ref, Type, Party, Debit, Credit, Amount PKR, Dept, Description, Status (:627-648).
- **Data shown:** a list of G10-S5 rows.
- **Loading:** skeleton (:444-450).
- **Empty:** 'No vouchers yet — use "New Voucher" to record sales, receipts, bills, payments and expenses.' (:600). The same text appears when the filters match nothing.
- **Error:** explained (AsyncSection 'Could not load the voucher register').
- **Feedback:** none from the page itself. Exports give no feedback.
- **Destructive:** see G10-S5/S6.
- **Narrow:** the toolbar Row's fixed parts are wider than 390px. It breaks.
- **Design system:** old, plus a custom gradient button using `Colors.white` (:512, :519).

### G10-S4 New Voucher (type menu)
- **Where:** `PopupMenuButton<VoucherType>` :484.
- **Reached from:** 'New Voucher'.
- **Who:** `post`.
- **Items:** each item shows a type label and hint (:492-501): 'Sale Invoice' (Customer billed — receivable up, sales up), 'Customer Receipt', 'Vendor Bill', 'Vendor Payment', 'Expense', 'Transfer', 'Journal' (Manual double entry) (finance_models.dart:219-225).
- **What selecting does:** opens G10-S8. The `journal` permission is not consulted.
- **Narrow:** ok.
- **Design system:** old.

### G10-S5 Voucher row
- **Where:** `_VoucherTile` :702.
- **Data shown:**
  - Type pill, upper case, colour per type (:692-700, :727).
  - Title: party · description, or '<debit> ‹ <credit>' when both are missing (:732-737). Struck through when void.
  - Subtitle '<date> · <ref> · Dr <debit> / Cr <credit> · <dept>' (:746).
  - 'PENDING' chip when not approved and not void (:764).
  - Amount, struck through and grey when void.
- **Actions:**
  - Paperclip 'View attachment (<name>)' (:773) → G10-S7.
  - 'Download voucher PDF' (`VoucherPdfDownloadButton`, :793; tooltip at widgets/voucher_pdf_button.dart:37), gated on `export`.
  - Green tick 'Approve entry' (:803). This writes `finTxns/{id}` {'approved': true} directly (:804-806), with no confirmation, no message and no catch.
  - Red block icon 'Void voucher (kept for audit)' (:812) → G10-S6.
- **Missing actions:** no edit and no open/detail view.
- **Loading / empty:** n/a.
- **Error:** Approve fails silently. Void's error appears in a snackbar.
- **Feedback:** mixed. Void gets a snackbar; Approve gets none.
- **Destructive:** partial. Void confirms; Approve, which cannot be undone, does not.
- **Narrow:** the trailing Row (:751) can reach about 350px, so the row breaks.
- **Design system:** old.

### G10-S6 Void this voucher?
- **Where:** `AlertDialog` :815.
- **Reached from:** the void icon on a row.
- **Who:** `void`.
- **Text:** title 'Void this voucher?'. Body '<type> of Rs <amount> will be excluded from all balances and reports, but stays visible for the audit trail.' (:818-820).
- **Buttons:** 'Cancel'; 'Void' (`FilledButton`, :837). 'Void' runs `runGuarded` with saveDoc `finTxns/{id}` {'voided': true} and on success shows the snackbar 'Voucher <ref> voided.' (:832).
- **Error:** raw 'Failed: $e' (admin_ui.dart:772), or the plain permission sentence.
- **Narrow:** ok.
- **Design system:** old. The 'Void' button is not styled as destructive, unlike `confirmDialog`.

### G10-S7 Attached document viewer
- **Where:** `_viewAttachment` :659, `showDialog` :671.
- **What it does:** fetches `finTxns/{id}/blob/main` when the bytes are not inline (:662-667) and swallows any failure (`catch (_) {}`, :667).
- **Content:** an image in an `InteractiveViewer`. Otherwise a PDF icon, the file name and 'Attached document' (:685), with no way to open or download the PDF.
- **Loading:** none while fetching; the click appears to do nothing until the dialog opens.
- **Close:** there is no close button; the user taps outside.
- **Design system:** old.

### G10-S8 New <voucher type> (voucher form)
- **Where:** `_VoucherDialog` :864, `AlertDialog` :938. Public entry `showVoucherDialog` :853.
- **Reached from:** G10-S4, 'Transfer' on G10-S2, and Posting Center (admin_finance_saas.dart:75-173), which may preset the department and the party type.
- **Who:** `post` from this file's buttons. Users without `approve` see 'Your entries post as PENDING until an approver confirms them.' in red (:1315).
- **Title:** 'New <type label>' (:939), e.g. 'New Sale Invoice'. The type hint sits under it (:947).
- **Fields (by type):**
  - Date button showing e.g. '3 Dec 26', with no label (:950-965). The range runs from 2020 to two years ahead.
  - 'Customer *' / 'Vendor *' search box, hint 'Type a name or phone number' (:1008-1009), with a 'Clear' cross. Next to it a person-add icon 'New customer' / 'New vendor' (:1071-1073) → G10-S12, and the new id is selected.
  - 'Department' (sale/bill), default Umrah (:894, :1093-1105).
  - 'Cash / bank account' (receipt/payment/expense, :1117).
  - 'Expense account *' (:1131).
  - 'From account *' / 'To account *' (transfer, :1144, :1155).
  - 'Debit account *' / 'Credit account *' (journal, :1168, :1181).
  - 'Amount (PKR) *' with the prefix 'Rs ' (:1196).
  - 'Billed in' with the options 'PKR only', 'SAR — Saudi Riyal', 'USD — US Dollar', 'AED — UAE Dirham', helper 'The books stay in PKR — this records what the supplier actually invoiced' (:1203-1219).
  - When the currency is not PKR: 'Amount (<cur>) *' and 'Rate (PKR per 1 <cur>) *' (:1229, :1239), which fill the PKR box. A live note follows: 'Enter the invoiced amount and the rate — the PKR figure above is filled in for you.', or '<cur> <fx> × <rate> = Rs … — posted to the ledger in rupees.', or in red 'That comes to Rs …, but the PKR box says …. They must agree.' (:1371-1379).
  - 'Description / narration' (:1257).
  - 'Attach document (optional)' / 'Attached: <name>' (:1297-1298), images or PDF up to 600 KB, else the snackbar 'File too large (max 600 KB).' (:1278). 'Remove attachment' cross (:1304).
- **Buttons:** 'Cancel'; 'Save Voucher' / 'Saving…' (:1330).
- **Validation:** on submit only, shown as a snackbar (:1391-1417): 'Enter an amount.', 'Enter an amount in rupees — "<typed>" is not a number.', 'Select the customer.' / 'Select the vendor.', 'Select the expense account.', 'Pick two different accounts.', 'The <cur> amount and rate do not come to the PKR figure. Fix one of the three.'. Required fields are marked with '*'; Department is not.
- **On save:**
  - runs `seedDefaultAccounts()` outside the try (:1421);
  - maps debit/credit (:1422-1430);
  - takes `refNo = docNumber('MF-VCH')` (:1434);
  - adds to `finTxns` with `attachmentData` nulled (:1463-1465);
  - sets the blob subdocument (:1467);
  - logs to activity (:1470);
  - closes the dialog (:1473), with no success message.
- **Error:** 'Posting this voucher needs finance posting rights.' or raw 'Voucher failed: $e' (:1478-1480).
- **Destructive:** n/a.
- **Narrow:** ok. The party row and the FX row use `Expanded`, and the width is clamped by `dialogWidth(context, 460)`.
- **Design system:** old.

### G10-S9 Customers
- **Where:** `FinPartiesScreen(type: 'customer')` :76 → `_PartiesTab` :1492.
- **Reached from:** 'Customers' (admin_dashboard.dart:184).
- **Who:** `_accountsDept`; `parties` for new and import; `export` for exports.
- **Primary action:** 'New Customer' (:1582) → G10-S12.
- **Toolbar Row (:1539-1584):**
  - search 'Search customers…' (name, phone, email);
  - upload icon 'Import from Excel/CSV (columns: name, phone, email, address, cnic, note, openingPkr)' (:1557-1559) → file picker → G10-S11;
  - 'Export to Excel (.xlsx)' and 'Export / print PDF' (:1565-1571), with the columns name, phone, email, address, cnic, note, openingPkr, balance (:1699-1702).
- **Rows:** initial avatar, name, '<phone> · <note> · tap for ledger & aging' (:1630-1632), balance coloured by direction, and 'owes us' (:1658).
- **Row actions:** tap → G10-S13. Icon 'Account statement (PDF)' (:1666) → `showPartyStatementDialog` (finance_statement.dart:37, another group). An untooltipped pencil (:1673-1679) → G10-S12.
- **Loading:** skeleton on the ledger only; parties are not guarded (:1520).
- **Empty:** 'No customers yet. Customers appear here with their receivable balance and full ledger statement.' (:1599-1601), with no button.
- **Error:** explained (ledger).
- **Feedback:** import snackbar '<n> posted, <m> already imported (skipped)' (import_dedupe.dart:101-105), red with the first error when any row failed.
- **Destructive:** n/a. There is no archive or delete.
- **Narrow:** risky. The search is squeezed by three icons and the button. The row trailing (balance plus two 48px icons) leaves little room for the name.
- **Design system:** old.

### G10-S10 Vendors
Same class as G10-S9, with `type: 'vendor'` (admin_dashboard.dart:187). The differences:
- primary action 'New Vendor';
- search 'Search vendors…';
- row label 'we owe';
- empty text 'No vendors yet — add your airlines, consolidators, hotel suppliers and ground operators.' (:1591-1594).
The agent variant ('No agents yet — …', :1595-1598) is no longer in the sidebar (admin_dashboard.dart:179-183).

### G10-S11 Import customers? / Import vendors?
- **Where:** `_importParties` :1719, `AlertDialog` :1754.
- **Before the dialog:** `pickCsvRows()`. With fewer than 2 rows → snackbar 'CSV needs a header row (name, phone, note, openingPkr) plus data rows.' (:1724).
- **Dialog:** title 'Import customers?' (:1755). Body '<n> found:' plus up to five '• name' lines. Buttons 'Cancel' and 'Import <n>' (:1765).
- **After confirming:**
  - reads all `parties` (:1771, outside any try);
  - skips any party whose phone, or name when there is no phone, matches an existing one (:1786-1796);
  - adds the rest one by one (:1800);
  - shows a tally snackbar.
- **Progress:** none during the run.
- **Data note:** rows with an empty name are dropped without being counted (:1737).
- **Narrow:** ok.

### G10-S12 New Customer / New Vendor / Edit <name>
- **Where:** `showPartyDialog` :1832, `AlertDialog` :1846.
- **Reached from:** 'New Customer'/'New Vendor', the row pencil, and the add icon in the voucher form.
- **Title:** 'New Customer' / 'Edit <name>' (:1847-1849).
- **Fields:**
  - 'Customer name *', or 'Vendor name (airline / hotel supplier / operator) *', or 'Agent / sub-agent name *' (:1859-1865);
  - 'Phone / WhatsApp';
  - 'Email';
  - 'Address';
  - 'CNIC / Passport no.';
  - 'Opening they owe (PKR)' / 'Opening we owe (PKR)' with the prefix 'Rs ' (:1901-1904);
  - 'Note (e.g. IATA / PIA GSA / Makkah hotels)' (:1911).
- **Buttons:** 'Cancel'; 'Save' (:1957).
- **Validation:** an empty name makes Save do nothing (:1923). The opening balance is parsed as a whole number, so a decimal becomes 0 (:1934).
- **Write:** `parties` add (:1941) or merge (:1943). There is no duplicate check.
- **Error:** 'Could not save Customer: $e' (:1949).
- **Success:** the dialog closes and returns the id. No message.
- **Narrow:** risky. Two-field Rows give about 127px per field, so long labels such as 'Opening they owe (PKR)' truncate.
- **Design system:** old.

### G10-S13 <party name> — Ledger
- **Where:** `_PartyStatementDialog` :1965, `AlertDialog` :2004.
- **Title:** '<name> — Ledger' with the balance in colour (:2006-2013).
- **Aging chips:** '0–30 days: Rs …', '31–60: …', '61–90: …', '90+ days: …' (:2022-2042). A chip turns red-tinted when its value is above 0.
- **Table** (G10-S24): 'Date', 'Voucher', 'Amount', 'Balance'. Starts with an 'Opening balance' row, signed amounts '+12,000', and a running balance. Empty → one row 'No entries yet'.
- **Contents:** approved, non-void entries only (:1977).
- **Buttons:**
  - 'Excel' → `ledger-<name>.xlsx`;
  - 'PDF' → 'Statement of Account — <name> (Customer)' with the note 'Closing balance: Rs …' and a signature (:2069-2075);
  - 'Close'.
- **Gates:** no export permission check.
- **Loading / error:** none; reads `.value ?? const []` (:1972).
- **Narrow:** risky (table squeezed).
- **Design system:** old.

### G10-S14 File Costing
- **Where:** `FileCostingScreen` :85 → `_FilesTab` :2091; build :2345.
- **Reached from:** 'File Costing' (admin_dashboard.dart:207).
- **Who:** `_accountsDept` only.
- **Toolbar Wrap (:2361-2394):**
  - segments 'All' / 'Open' / 'Closed';
  - readout 'Sell Rs … · Cost Rs … · Margin Rs …' (:2377-2378);
  - 'From Booking' (:2384) → G10-S15;
  - 'New File' (:2392) → G10-S16.
- **Rows:** a file-number pill, '<customer> — <package>', '<Department> · <n> cost lines · OPEN' (:2442-2445), 'Margin Rs …' in green or red, and 'Sell Rs … · Cost Rs …'. Tap → G10-S16.
- **Loading / error:** none; `bookingFilesProvider.value ?? const []` (:2346).
- **Empty:** 'File costing: one file per booking with the sell price and every vendor cost — so each Umrah group, ticket or tour shows its true profit.' (:2400-2403).
- **Feedback:** import snackbars (see G10-S15).
- **Search:** none.
- **Narrow:** the toolbar wraps, which is good. The row trailing column is long. Risky.
- **Design system:** old.

### G10-S15 Create file from booking
- **Where:** `_newFromBooking` :2105, `AlertDialog` :2130.
- **Before the dialog opens:** reads `bookings` ordered by createdAt, limit 100 (:2110-2114), with no spinner and no catch. With no bookings → snackbar 'No website bookings yet.' (:2121).
- **Dialog:**
  - title 'Create file from booking';
  - fixed height 420 (:2133);
  - checkbox 'Also post the Sale voucher (updates ledgers, P&L and receivables)', on by default (:2125, :2141-2143);
  - list of '<package> — <phone>' with '<n> travelers · Rs …/no total · <date>' (:2155-2162);
  - button 'Close'.
- **Tapping a row** closes the dialog and imports at once (:2166-2169). The import (:2186-2342):
  - `stableImportRef('MF-FILE', [booking id])`. If the file already exists → 'Booking already imported as <fileNo> — nothing was posted again.' (:2199-2200);
  - creates the file, with the cost line 'Backend cost (Service Costing)' when a package cost matches;
  - when posting is ticked and the sell price is above 0: seeds accounts; checks `MF-VCH-BK-…`, and if it exists → 'File <no> created; its sale voucher <ref> was already posted.'; finds or creates the customer party (`partyIdFor`); posts the sale net of tax and, when there is tax, a Journal '<ref>-TAX' to Taxes Payable.
  - Success message 'File <no> created + sale posted.', plus, for legacy bookings, the 10-second warning '…predates the stored tax split, so the whole <sell> went to revenue — raise a tax journal by hand if it was taxed.', plus 'Tax <n> posted to Taxes Payable.' (:2334-2340).
  - Error: 'Importing a booking needs finance posting rights — ask your Accounts Admin (Finance Users).' or 'Import failed: $e' (:2320-2322).
- **Destructive:** posts money with no confirmation step.
- **Narrow:** risky (fixed height).
- **Design system:** old.

### G10-S16 New Booking File / File <file no>
- **Where:** `_FileDialog` :2476, `AlertDialog` :2533.
- **Title:** 'New Booking File' / 'File <no>' with a live 'Margin Rs …' in green or red (:2534-2544).
- **Fields:**
  - 'Customer / group name *'; 'Phone' (160px);
  - 'Package / service (e.g. 15-day Umrah)'; 'Dept' (160px);
  - 'Sell price (PKR) *'; 'Status' Open/Closed (160px);
  - section 'VENDOR COSTS' with 'Total Rs …' and 'Add cost' (:2627-2642);
  - cost lines: 'Cost item (visa / hotel / ticket / transport)', 'Vendor', 'PKR' (110px), and an untooltipped remove cross (:2676-2680);
  - 'Notes'.
- **Buttons:** 'Delete' (red text, existing files only, :2720) → G10-S17; 'Cancel'; 'Save File' / 'Saving…' (:2728).
- **Validation:**
  - an empty customer name returns silently (:2735);
  - the sell price is not checked (0 allowed);
  - a cost line with a comma amount and no description is dropped (:2751-2752);
  - decimals become 0 (:2525).
- **Save:** saveDoc `bookingFiles` (:2766) inside try/finally with no catch. Success just closes.
- **Narrow:** breaks. See G10-P20.
- **Design system:** old (`TextStyle(color: cc.error)` :2721).

### G10-S17 Delete file <file no>?
- **Where:** `confirmDialog` :2703 (admin_ui.dart:715).
- **Body:** 'The booking file and its entire cost sheet are deleted. Postings already made against it are not reversed and will no longer have a file to point at. This cannot be undone.'
- **Buttons:** 'Cancel'; red 'Delete'.
- **Action:** `runGuarded` deleteDoc `bookingFiles` with the snackbar 'File <no> deleted.' (:2717).
- **Narrow:** ok.

### G10-S18 Chart of Accounts
- **Where:** `ChartOfAccountsScreen` :92 → `_AccountsTab` :2780.
- **Reached from:** 'Chart of Accounts' (admin_dashboard.dart:170).
- **Header:** title 'Chart of Accounts' and 'New Account' (:2802-2808), not permission-gated.
- **List:** for each type 'ASSET', 'LIABILITY', 'EQUITY', 'INCOME', 'EXPENSE', a heading, shown even when empty (:2814-2821), then the account cards: name, '<group> · cash/bank · tap for ledger' (:2835-2839), balance, and an untooltipped pencil (:2848-2853).
- **Actions:** tap → G10-S20; pencil → G10-S19.
- **Loading:** skeleton on the ledger. Accounts are not guarded (:2785).
- **Empty:** headings only.
- **Error:** explained.
- **Archive / delete:** none.
- **Narrow:** ok.
- **Design system:** old.

### G10-S19 New Account / Edit Account
- **Where:** `_showAccountDialog` :2867, `AlertDialog` :2878.
- **Fields:**
  - 'Account name *';
  - 'Type' (Asset, Liability, Equity, Income, Expense);
  - 'Group (Sales / Cost of Sales / Operating Expenses…)' as free text (:2908);
  - 'Opening balance (PKR)' with the prefix 'Rs ';
  - switch 'Cash or bank account' (:2920).
- **Buttons:** 'Cancel'; 'Save'. An empty name returns silently (:2938).
- **Write:** `runGuarded` saveDoc `finAccounts`. Hidden fields (parentId, currency, notes, order, enabled) are preserved. Snackbar 'Account saved.' (:2964).
- **Error:** raw 'Failed: $e'.
- **Narrow:** ok.

### G10-S20 <account name> — Ledger
- **Where:** `_LedgerDialog` :2977, `AlertDialog` :3023.
- **Title:** '<name> — Ledger' and the balance.
- **Table:** 'Date', 'Voucher', 'Debit', 'Credit', 'Balance', approved non-void entries only (:2987-2994), with an 'Opening balance' row first. Empty → 'No entries yet'.
- **Buttons:** 'Excel', 'PDF' ('Ledger — <name>', with a signature), 'Close'.
- **Loading / error:** none (:2984).
- **Date filter:** none.
- **Narrow:** risky (five columns).

### G10-S21 Reports & Statements
- **Where:** `FinanceReportsScreen` :99 → `_ReportsTab` :3067.
- **Reached from:** 'Reports & Statements' (admin_dashboard.dart:213).
- **Layout:** a Wrap of 320px cards (:3172).
- **Cards:**
  1. 'Profit & Loss'
  2. 'Balance Sheet'
  3. 'Trial Balance'
  4. 'Cash Book'
  5. 'Bank Book'
  6. 'Daily Sales Report'
  7. 'Monthly Sales Report'
  8. 'Sales by Department'
  9. 'B2B vs B2C Sales'
  10. 'Department-wise Profit'
  11. 'Service-wise Profit'
  12. 'Receivables Aging'
  13. 'Payables Aging'
  14. 'Outstanding Receivables'
  15. 'Outstanding Payables'
- **Descriptions:** each card has a one-line description (:3072-3162). 'B2B vs B2C' is still offered although the business is B2C only (admin_dashboard.dart:179-183).
- **Action:** tapping a card runs that report → G10-S22 (ranged reports) → G10-S23.
- **Primary action:** none.
- **Narrow:** ok.

### G10-S22 Report date range picker
- **Where:** `_pickRange` :3209.
- **What it is:** the Material `showDateRangePicker`, defaulting to the first of this month through today, with `lastDate` tomorrow (:3214). The end is pushed to 23:59.
- **Cancel:** returns to the grid silently.
- **Narrow:** ok (Material full-screen on phones).

### G10-S23 Report dialog
- **Where:** `_showReport` :3557, `AlertDialog` :3562.
- **Title:** per report, e.g. 'Trial Balance', 'Profit & Loss (1 Dec 26 – 3 Dec 26)', 'Balance Sheet (as of 3 Dec 26)', 'Cash Book (…)', 'Daily Sales (…)', 'B2B vs B2C Sales (…)', 'Receivables Aging'.
- **Note line**, for example:
  - 'Balanced (Dr Rs … = Cr Rs …)' or 'OUT OF BALANCE — check opening balances' (:3246-3247);
  - 'Net profit: Rs …';
  - 'Net movement: Rs …';
  - 'Balanced — Assets Rs …' or 'Assets Rs … vs L+E Rs …' (:3349-3351);
  - 'Total sales: Rs …';
  - 'Total margin: Rs … on <n> files';
  - '<n> parties · total Rs …'.
- **Table:** G10-S24.
- **Buttons:** 'Excel' (named from the title), 'PDF' (title plus note), 'Close'.
- **Data:** read once with `ref.read` (e.g. :3226-3227). It does not wait for loading and does not refresh.
- **Empty:** blank, only a 'TOTAL' row.
- **Error:** silent.
- **Narrow:** risky.

### G10-S24 Report table
- **Where:** `_ReportTable` :3605.
- **Layout:** a navy header row with upper-case 10px labels (:3622-3630), then rows at 12px with thin dividers, inside a vertical scroll only.
- **Shortcomings:** no numeric alignment and no bold totals.
- **Narrow:** risky.

### G10-S25 KPI card
- **Where:** `_Kpi` :330.
- **Layout:** 250px card, upper-case 8.5px label, 21px value (`AppType.price`), a 36px tinted icon circle (:341-383).
- **Interaction:** not tappable.
- **Design system:** old.

### G10-S26 Voucher date picker [added on verification]
- **Where:** `showDatePicker` :952, inside the voucher form G10-S8.
- **Reached from:** the unlabelled date button (calendar icon and e.g. '3 Dec 26', :963-964) at the top of the form.
- **What it is:** the Material date picker, from 1 Jan 2020 to 1 Jan two years ahead (`DateTime(DateTime.now().year + 2)`, :959), so deposits can be forward-dated. The button text updates on OK.
- **Must keep:** the two-years-ahead limit is pinned by `tool/rules/partymatch.test.mjs`.
- **Narrow:** ok. **Design system:** Material default.

### G10-S27 Filter by date range (voucher register) [added on verification]
- **Where:** `showDateRangePicker` :559.
- **Reached from:** the calendar icon 'Filter by date range' on the Vouchers toolbar (:555).
- **What it is:** the Material date range picker from 2020 to tomorrow (:561-562). Picking a range turns the icon gold and adds the 'Clear date filter' cross. The tooltip then promises 'long-press to clear', which does not exist (G10-P38). Forward-dated vouchers cannot be reached (G10-P31).
- **Narrow:** ok.

### G10-S28 Party search suggestions [added on verification]
- **Where:** `Autocomplete<Party>` :979, options list :1036-1066.
- **Reached from:** typing in 'Customer *' / 'Vendor *' (hint 'Type a name or phone number') in the voucher form.
- **What it shows:** with an empty box, the first 12 parties; otherwise up to 30 whose normalised name contains the text or whose phone contains 4+ typed digits (:988-1000). Each line is the name with the phone underneath, in a 280px-high list up to 420px wide.
- **Empty:** blank. No 'No match' line and no 'Create "<name>"' option (G10-P61).
- **Narrow:** unknown; the list can be up to 420px wide inside a ~260px dialog.

### G10-S29 Dashboard panel [added on verification]
- **Where:** `_PanelCard` :387, used at :282 and :296.
- **What it shows:** an eyebrow title in gold ('CASH & BANK BALANCES', 'SALES BY DEPARTMENT · THIS MONTH') over name/value lines (`_row`, :317-327).
- **Narrow:** breaks: the two panels are always side by side (G10-P52).

### G10-S30 Attach document (system file picker) [added on verification]
- **Where:** `openFile` :1270, from 'Attach document (optional)' (:1297) in the voucher form.
- **What it accepts:** 'png', 'jpg', 'jpeg', 'webp', 'pdf' (:1264-1268), up to 600 KB. Larger files → snackbar 'File too large (max 600 KB).' (:1278), shown behind the dialog's barrier. After picking, the button reads 'Attached: <name>' and a 'Remove attachment' cross appears (:1304).
- **Narrow:** ok.

### G10-S31 Import file picker (system) [added on verification]
- **Where:** `pickCsvRows()` :1720 (csv_import.dart:50-61).
- **Reached from:** the upload icon 'Import from Excel/CSV (columns: name, phone, email, address, cnic, note, openingPkr)' on Customers/Vendors.
- **What it accepts:** .csv and .txt only (csv_import.dart:51-52), although the tooltip says Excel. Cancelling shows the 'CSV needs a header row…' message (G10-P54); headings that differ in case import nothing, silently (G10-P53).
- **Narrow:** ok.

## UX problems

61 problems: 4 blocker, 30 major, 27 minor (after verification; headings note each change). Paths are relative to `lib/features/admin/`.

### G10-P1 — major — error-state — G10-S23 (Report dialog (title per report, e.g. 'Trial Balance', 'Profit & Loss (1 Dec 26 – 3 Dec 26)')) (severity corrected: was blocker)
- **Where:** `admin_finance.dart:3227`
- **Code:** `final txns = ref.read(finTxnsProvider).value ?? const [];`
- **What staff experience:** Every report takes a one-time snapshot with ref.read and treats 'not loaded' or 'failed' as 'no data'; the dialog never refreshes. For the ledger, accounts and parties this is usually masked: the landing Dashboard's 'Accounts Pulse' (admin_dashboard_home.dart:391-397, 778-796) watches those three streams for every user who can open Reports, and the providers are not autoDispose (finance_providers.dart:25-44), so they are normally loaded already. Booking files are loaded only by File Costing and Finance Dashboard, so opening 'Department-wise Profit' or 'Service-wise Profit' first shows 'Total margin: Rs 0 on 0 files'. If the ledger read failed, or the user opens a report in the first seconds after sign-in, 'Trial Balance' shows only opening balances (or a lone 'TOTAL' row with 'Balanced (Dr Rs 0 = Cr Rs 0)') and the other reports show empty books, with no sign that anything is missing.
- **Fix:** Build each report from ref.watch inside the report view and wrap it in the shared loading/error state, so a report is only ever drawn from loaded data.

### G10-P2 — blocker — other — G10-S15 (Create file from booking)
- **Where:** `admin_finance.dart:2196`
- **Code:** `if (await docExists(db, 'bookingFiles', 'fileNo', fileNo)) {`
- **What staff experience:** The file is written first (2237) and the sale voucher second (2255). If the voucher write fails the user sees 'Import failed: ...'. Re-importing the same booking then stops at this check with 'Booking already imported as MF-FILE-... — nothing was posted again.', so the sale is never posted through this route and the receivable is missing from every ledger, with a message that says all is well.
- **Fix:** On re-import, check the file and the sale voucher separately and post whichever is missing; after a partial failure say 'File created, sale NOT posted' with a 'Post sale now' action.

### G10-P3 — major — feedback — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice')) (severity corrected: was blocker)
- **Where:** `admin_finance.dart:1470`
- **Code:** `await ref.read(adminRepoProvider).logChange(`
- **What staff experience:** The voucher is added to finTxns at 1465, then the attachment blob and the activity-log entry are written inside the same try. If either of those later writes fails, the dialog shows the red 'Voucher failed: ...' although the voucher is already in the books. The natural reaction is to press 'Save Voucher' again, which posts a second voucher with a new MF-VCH number. This needs a failure between writes: the rules let anyone who may add the voucher also create its blob (firestore.rules:739-740) and an activity entry (1075-1076), so in practice it is a dropped connection. Rare, but the result is a duplicate voucher.
- **Fix:** Treat the finTxns add as the commit point: once it succeeds, close with a success message naming the reference and report any follow-up failure (attachment, log) as a warning, not as 'Voucher failed'.

### G10-P4 — blocker — other — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice'))
- **Where:** `admin_finance.dart:1110`
- **Code:** `initialValue: cashAccounts`
- **What staff experience:** When the default 'cash' account is not in the enabled cash/bank list (for example someone switched off 'Cash or bank account' on it in Edit Account), the 'Cash / bank account' box shows the first other account, e.g. a bank, but _cashAccountId is still 'cash' and the receipt, payment or expense is posted to Cash (1424-1427). The screen and the ledger disagree and nothing says so.
- **Fix:** Initialise the selected cash account to the value the dropdown actually displays, and require a choice when the list is empty.

### G10-P5 — major — error-state — G10-S16 (New Booking File / File <file no>) (severity corrected: was blocker)
- **Where:** `admin_finance.dart:2767`
- **Code:** `'bookingFiles', widget.existing?.id, file.toMap(),`
- **What staff experience:** Save File uses try/finally with no catch. If the save fails, the button flips from 'Saving…' back to 'Save File', the dialog stays open and no message appears; the error dies as an unhandled exception. The rules let any accounts member write bookingFiles (firestore.rules:760-762), so the usual cause is the connection. saveDoc writes the file first and the activity entry second (admin_providers.dart:624-634): if only the second write fails, a NEW file is already saved while the dialog still looks unsaved, and pressing 'Save File' again creates a second file with a new MF-FILE number.
- **Fix:** Run the save through the shared guarded-write helper so a failure shows a plain message and success shows 'File MF-FILE-... saved'.

### G10-P6 — blocker — form-validation — G10-S16 (New Booking File / File <file no>)
- **Where:** `admin_finance.dart:2752`
- **Code:** `(int.tryParse(amount.text.trim()) ?? 0) != 0)`
- **What staff experience:** A cost line is kept only if it has a description or this parse is non-zero; the parse does not strip commas. A line typed as amount '12,000' with no description shows in the dialog's live 'Total' and 'Margin' (which do strip commas, 2526-2529) but is silently dropped on save, so the saved file's margin is higher than what the user saw.
- **Fix:** Parse cost amounts with the same comma-tolerant parser everywhere and validate each line inline (amount required, description required) instead of dropping lines.

### G10-P7 — major — error-state — G10-S5 (Voucher row) (severity corrected: was blocker)
- **Where:** `admin_finance.dart:803`
- **Code:** `tooltip: 'Approve entry',`
- **What staff experience:** One tap on the green tick writes approved: true with no confirmation, no message and no error handling (saveDoc is called directly, not through runGuarded). If the write fails, nothing is shown and the PENDING chip simply stays; if it succeeds the chip just disappears. There is no way to undo an approval. The rule (canApprovePosting, firestore.rules:668-675) matches the 'approve' gate, so refusals are rare; the cost is the missing confirmation and feedback, not wrong books.
- **Fix:** Approve through the guarded-write helper with a snackbar 'Voucher MF-VCH-... approved' and Undo, plus a 'Pending approval' filter with bulk approve.

### G10-P8 — blocker — error-state — G10-S15 (Create file from booking) (evidence added on verification)
- **Where:** `admin_finance.dart:2110`
- **Code:** `final snap = await FirebaseFirestore.instance`
- **What staff experience:** 'From Booking' reads up to 100 bookings before anything appears, with no spinner on the button and no try/catch. On a slow line the click seems dead. The read needs the staff permission 'bookings.view' (firestore.rules:861), which the File Costing gate does not check (_accountsDept, admin_dashboard.dart:111-113), so an accounts user without it gets a button that never does anything and never says why.
- **Fix:** Open the picker immediately with a skeleton list, and show an explained error with 'Try again' if the bookings cannot be read.

### G10-P9 — major — destructive-confirm — G10-S15 (Create file from booking)
- **Where:** `admin_finance.dart:2168`
- **Code:** `await _importBooking(b, costs, postSale);`
- **What staff experience:** Tapping any booking in the list closes the dialog and immediately creates the file and, because 'Also post the Sale voucher' is ticked by default, posts the sale and tax vouchers to the ledger. A mis-tap on the wrong row posts money with no chance to check the amount.
- **Fix:** Make row tap select, then show a confirmation summarising file number, sale amount, tax and customer with one 'Create file' button.

### G10-P10 — major — other — G10-S15 (Create file from booking)
- **Where:** `admin_finance.dart:2155`
- **Code:** `'${b.packageTitle} — ${b.phone}',`
- **What staff experience:** Each booking shows only package title and phone (plus travellers, total, date). There is no customer name, no search, only the 100 newest bookings, and no mark on bookings already turned into files, so finding the right booking means scrolling and guessing.
- **Fix:** Show customer name, phone, package, date, total and an 'Already a file' badge, with search.

### G10-P11 — major — feedback — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice'))
- **Where:** `admin_finance.dart:1473`
- **Code:** `if (context.mounted) Navigator.pop(context);`
- **What staff experience:** After 'Save Voucher' the dialog just closes. The user is never told the voucher was saved, never sees the MF-VCH reference it was given, and (for users without 'approve') is not reminded it is pending.
- **Fix:** Close with a snackbar such as 'Sale Invoice MF-VCH-... saved (pending approval)' with View and Download actions.

### G10-P12 — major — form-validation — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice'))
- **Where:** `admin_finance.dart:1416`
- **Code:** `.showSnackBar(SnackBar(content: Text(error)));`
- **What staff experience:** All voucher validation happens on submit and appears as a snackbar at the bottom of the page behind the dialog's dark barrier ('Enter an amount.', 'Select the customer.', 'Pick two different accounts.'). The offending field is not highlighted.
- **Fix:** Show each message inline under its field and keep the save button disabled until required fields are filled.

### G10-P13 — major — other — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice'))
- **Where:** `admin_finance.dart:894`
- **Code:** `late String _dept = widget.initialDept ?? 'umrah';`
- **What staff experience:** A Sale Invoice or Vendor Bill opened from the Vouchers register arrives with Department already set to Umrah. A ticketing or visa sale saved without noticing is booked to Umrah sales/cost, which skews Sales by Department and the dashboard panel.
- **Fix:** Leave Department empty and required when no department is passed in.

### G10-P14 — major — error-state — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice'))
- **Where:** `admin_finance.dart:1421`
- **Code:** `await seedDefaultAccounts();`
- **What staff experience:** The chart-of-accounts top-up runs after the button has switched to 'Saving…' but outside the try. If it fails (read refused, offline), the exception escapes, the button stays 'Saving…' disabled for good and no message appears; the user must close the dialog and lose what they typed.
- **Fix:** Move the seeding inside the guarded block (or run it once at section load) so a failure is reported and the button re-enables.

### G10-P15 — major — error-state — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice'))
- **Where:** `admin_finance.dart:1480`
- **Code:** `'Voucher failed: $e'`
- **What staff experience:** Non-permission failures show the raw exception text (e.g. '[cloud_firestore/unavailable] ...'). The same pattern appears in 'Import failed: $e' (2322), 'Could not save $typeLabel: $e' (1949) and the shared 'Failed: $e' from runGuarded used by Void, Delete file and Save account.
- **Fix:** Map errors to plain sentences ('No connection — nothing was saved, try again') and keep technical detail behind a 'Details' link.

### G10-P16 — major — empty-state — G10-S3 (Vouchers)
- **Where:** `admin_finance.dart:600`
- **Code:** `'No vouchers yet — use "New Voucher" to record '`
- **What staff experience:** This text appears whenever the filtered list is empty: when a type, date range or search hides every voucher, the register still claims there are no vouchers, and it tells users without 'post' permission to press a button they do not have.
- **Fix:** Separate 'no vouchers yet' (with the New voucher button for those allowed) from 'nothing matches these filters' (with 'Clear filters').

### G10-P17 — major — responsive — G10-S3 (Vouchers)
- **Where:** `admin_finance.dart:544`
- **Code:** `hintText: 'Search ref / party / amount…',`
- **What staff experience:** The toolbar is a single Row: gold 'New Voucher' button, 'All types' dropdown, the search box (Expanded), date icon, clear icon and two export icons. Its fixed parts need well over 390px, so on a phone the search box gets no width and the Row overflows.
- **Fix:** Make the toolbar a wrapping filter bar with the primary button in the page header and exports in an overflow menu.

### G10-P18 — major — responsive — G10-S5 (Voucher row)
- **Where:** `admin_finance.dart:751`
- **Code:** `trailing: Row(mainAxisSize: MainAxisSize.min, children: [`
- **What staff experience:** A voucher row's trailing area can hold the PENDING chip, paperclip, amount, download, approve and void icons (about 350px). On a phone the party/description title is squeezed to nothing or the row overflows.
- **Fix:** On narrow widths render each voucher as a card: title and amount on top, status chip, and actions in a kebab menu.

### G10-P19 — major — responsive — G10-S2 (Bank & Cash Accounts)
- **Where:** `admin_finance.dart:137`
- **Code:** `Text('Total ${_rs(total)}',`
- **What staff experience:** The header Row holds 'Bank & Cash Accounts', the total, a Spacer and the 'Transfer' button with nothing that can shrink. At ~390px it overflows and the primary 'Transfer' button is clipped. check_toolbars.mjs does not catch it because the Row has only one button.
- **Fix:** Use the shared page header (title + total on one line, primary button wrapping below on phones).

### G10-P20 — major — responsive — G10-S16 (New Booking File / File <file no>)
- **Where:** `admin_finance.dart:2664`
- **Code:** `hintText: 'Vendor', isDense: true)),`
- **What staff experience:** On a phone the dialog content is about 260px wide. Each cost line has a fixed 110px amount box and a close icon, leaving roughly 50px for 'Cost item' and 35px for 'Vendor'. The Phone, Dept and Status fields are fixed at 160px beside Expanded fields, and the 'VENDOR COSTS' Row (Spacer + 'Total' + 'Add cost', 2626) overflows.
- **Fix:** Stack cost lines as small cards on phones and let paired fields wrap to one per line below ~600px.

### G10-P21 — major — status-clarity — G10-S13 (<party name> — Ledger)
- **Where:** `admin_finance.dart:1977`
- **Code:** `.where((t) => !t.voided && t.approved && t.partyId == party.id)`
- **What staff experience:** Pending (unapproved) vouchers are left out of the party ledger, the list balance and the aging, and the account ledger (2990) does the same. An accountant who has just recorded a customer receipt that is waiting for approval sees the balance unchanged and nothing explains why.
- **Fix:** Show pending entries greyed with a 'Pending approval' tag and a note such as '2 pending entries (Rs 45,000) not yet in the balance'.

### G10-P22 — major — consistency — G10-S9 (Customers)
- **Where:** `admin_finance.dart:1666`
- **Code:** `tooltip: 'Account statement (PDF)',`
- **What staff experience:** Each customer/vendor row has two different statements: tapping the row opens '<name> — Ledger' with its own 'Excel' and 'PDF' buttons, while this icon opens a second statement dialog from finance_statement.dart. The row subtitle says 'tap for ledger & aging'. Staff cannot tell which one to send to a customer.
- **Fix:** Offer one 'Statement' action per party that opens one statement view with one PDF.

### G10-P23 — major — form-validation — G10-S12 (New Customer / New Vendor / Edit <name>)
- **Where:** `admin_finance.dart:1923`
- **Code:** `if (name.text.trim().isEmpty) return;`
- **What staff experience:** Pressing 'Save' with no name does nothing: no message, no field highlight. The same silent return is on 'Save File' without a customer (2735) and on the account 'Save' without a name (2938).
- **Fix:** Show 'Enter the customer's name' under the field and keep Save disabled until it is filled.

### G10-P24 — major — other — G10-S12 (New Customer / New Vendor / Edit <name>)
- **Where:** `admin_finance.dart:1941`
- **Code:** `id = await repo.addDoc('parties', map, logAs: label);`
- **What staff experience:** Creating a customer or vendor never checks whether the same phone or name already exists, although the CSV import right next to it does (1786-1796). Two records for one customer split their balance and statement between them.
- **Fix:** Before creating, match on normalised phone/name and offer 'Open existing' or 'Create anyway'.

### G10-P25 — major — other — G10-S18 (Chart of Accounts) (corrected: the save succeeds, it is not refused)
- **Where:** `admin_finance.dart:2807`
- **Code:** `label: const Text('New Account'),`
- **What staff experience:** 'New Account' and the pencil icons are shown to every accounts user, although Finance Users has a 'Manage chart of accounts' (coa) permission. The save then SUCCEEDS: firestore.rules lets any accounts member create and update finAccounts (648-650), so a 'View Only' or 'Posting User' can rename an account, change its type or its opening balance, and the 'coa' permission protects nothing. File Costing's 'New File', 'From Booking' and 'Delete' likewise ignore the 'costing' permission (bookingFiles rules, 760-762, also allow any accounts member).
- **Fix:** Hide or disable these actions when the permission is missing, with a tooltip saying who can grant it.

### G10-P26 — major — form-validation — G10-S19 (New Account / Edit Account)
- **Where:** `admin_finance.dart:2908`
- **Code:** `'Group (Sales / Cost of Sales / Operating '`
- **What staff experience:** Group is free text, yet the dashboard's 'SALES BY DEPARTMENT' and Sales by Department report only count accounts whose group is exactly 'Sales' (300, 3536), and P&L only treats exactly 'Cost of Sales' as cost of sales (3257). A typo such as 'sales' or 'Cost of sale' silently moves the account to a different report line.
- **Fix:** Make Group a dropdown of the groups the reports use (with 'Other' for free text).

### G10-P27 — major — loading-state — G10-S14 (File Costing)
- **Where:** `admin_finance.dart:2346`
- **Code:** `final files = ref.watch(bookingFilesProvider).value ?? const [];`
- **What staff experience:** File Costing has no loading or error state. While the files load, and for ever if the read fails, the page shows the explainer 'File costing: one file per booking ...' and 'Sell Rs 0 · Cost Rs 0 · Margin Rs 0', which looks like there are no files.
- **Fix:** Wrap the list in the shared skeleton/error state, as the other finance lists already do for the ledger stream.

### G10-P28 — minor — loading-state — G10-S9 (Customers) (severity corrected: was major)
- **Where:** `admin_finance.dart:1520`
- **Code:** `final parties = ref.watch(partiesProvider).value ?? const [];`
- **What staff experience:** Only the ledger stream is guarded. While the parties stream is still loading (or if it fails), Customers shows 'No customers yet. Customers appear here with their receivable balance and full ledger statement.', and Vendors shows its own 'No vendors yet' text. In practice the parties stream is usually loaded already by the landing Dashboard's 'Accounts Pulse' (admin_dashboard_home.dart:795), so this shows when Customers is opened in the first moments after sign-in or when the parties read fails.
- **Fix:** Gate the page on both streams so loading and failure have their own states.

### G10-P29 — minor — loading-state — G10-S2 (Bank & Cash Accounts) (severity corrected: was major)
- **Where:** `admin_finance.dart:114`
- **Code:** `final accounts = ref.watch(finAccountsProvider).value ?? const [];`
- **What staff experience:** The comment on the next line says loading must not render 'Total Rs 0', but only the ledger is guarded. While the accounts stream loads, or for good if it fails, Bank & Cash shows 'Total Rs 0' and an empty list; Chart of Accounts (2785) likewise shows only the five group headings. The landing Dashboard's 'Accounts Pulse' (admin_dashboard_home.dart:796) normally has this stream loaded already, so it is a first-moments or failure case.
- **Fix:** Gate on the accounts stream too.

### G10-P30 — minor — loading-state — G10-S1 (Finance Dashboard) (severity corrected: was major)
- **Where:** `admin_finance.dart:230`
- **Code:** `final parties = ref.watch(partiesProvider).value ?? const [];`
- **What staff experience:** The dashboard waits for the ledger, but not for accounts, parties or files. Booking files are loaded only by this screen and File Costing, so on the first visit 'Open files' reads 0 and 'Margin on all files' Rs 0 until they arrive. If the accounts or parties read fails, 'Cash & Bank', 'Receivable (customers owe)' and 'Payable (we owe vendors)' read Rs 0 and the cash panel says 'Setting up your chart of accounts…' for good.
- **Fix:** Show tile-level skeletons until every source stream has loaded, and an error tile if one fails.

### G10-P31 — major — other — G10-S22 (Report date range picker)
- **Where:** `admin_finance.dart:3214`
- **Code:** `lastDate: now.add(const Duration(days: 1)),`
- **What staff experience:** A voucher may be dated up to two years ahead (959: deposits for next month's departures are routinely forward-dated), but every report's date picker, and the Vouchers date filter (562), stops at tomorrow. Forward-dated receipts can never be shown in a ranged report or filtered in the register, yet they are already in Trial Balance and party balances.
- **Fix:** Allow report and filter ranges to cover the same future window as voucher dates.

### G10-P32 — major — navigation-dead-end — G10-S14 (File Costing)
- **Where:** `admin_finance.dart:2368`
- **Code:** `ButtonSegment(value: 'all', label: Text('All')),`
- **What staff experience:** File Costing can only be filtered by All / Open / Closed. There is no search by customer, phone, package or file number, so finding one file among hundreds means scrolling.
- **Fix:** Add a search box beside the status filter.

### G10-P33 — major — feedback — G10-S3 (Vouchers)
- **Where:** `admin_finance.dart:647`
- **Code:** `? exportSheet('mavensfly-vouchers.csv', headers, rows)`
- **What staff experience:** Every Excel and PDF button in this file (register, customers, vendors, ledgers, reports) starts a file build with no busy state, no 'Downloaded' message and no error handling; a PDF with the letterhead can take seconds, so users click again and get two files, and a failure shows nothing.
- **Fix:** Use a shared export button that shows a spinner while building, a snackbar when the file is ready, and a plain error if it fails.

### G10-P34 — major — form-validation — G10-S16 (New Booking File / File <file no>)
- **Where:** `admin_finance.dart:2525`
- **Code:** `int.tryParse(_sell.text.replaceAll(',', '').trim()) ?? 0;`
- **What staff experience:** Sell price, cost lines, party opening balances (1934), account opening balances (2955) and imported openingPkr (1746) are parsed as whole integers only. '150000.50' becomes 0 with no message; the voucher dialog, by contrast, rounds decimals (1388). For opening balances the wrong figure is not visible anywhere on the form.
- **Fix:** Use one rupee parser everywhere (accept commas and decimals, round) and show an inline error for anything it cannot read.

### G10-P35 — minor — accessibility-contrast — G10-S9 (Customers)
- **Where:** `admin_finance.dart:1678`
- **Code:** `icon: const Icon(Icons.edit_outlined),`
- **What staff experience:** Three icon buttons have no tooltip or label: the party edit pencil (1673), the cost-line remove cross (2676) and the account edit pencil (2848). Screen readers announce nothing and hover gives no hint.
- **Fix:** Give every icon button a tooltip ('Edit customer', 'Remove cost line', 'Edit account').

### G10-P36 — minor — label-jargon — G10-S5 (Voucher row)
- **Where:** `admin_finance.dart:746`
- **Code:** `'${_d(txn.date)} · ${txn.refNo} · Dr $debit / Cr $credit'`
- **What staff experience:** Every row's second line reads like 'Dr Accounts Receivable / Cr Sales — Umrah'; a voucher with no party or description is titled '<debit> ‹ <credit>' (736). Sales and operations staff who look up a payment do not read Dr/Cr.
- **Fix:** Lead with the party, purpose and amount; show the account pair as 'From <credit> to <debit>' in a detail view.

### G10-P37 — minor — label-jargon — G10-S9 (Customers)
- **Where:** `admin_finance.dart:1557`
- **Code:** `tooltip: 'Import from Excel/CSV '`
- **What staff experience:** The import tooltip lists column names in code form ('cnic', 'openingPkr'), the error message lists a different set ('name, phone, note, openingPkr', 1724), and the result says e.g. '12 posted, 3 already imported (skipped)' for customers who are not postings.
- **Fix:** Offer a downloadable template with plain headings and report 'Added 12 customers, skipped 3 already on file'.

### G10-P38 — minor — other — G10-S3 (Vouchers)
- **Where:** `admin_finance.dart:557`
- **Code:** `'change, long-press to clear)',`
- **What staff experience:** The date-filter tooltip promises 'long-press to clear', but the button has no long-press handler; clearing is a separate small cross.
- **Fix:** Use a date-range chip with a visible clear (x) and drop the long-press instruction.

### G10-P39 — minor — status-clarity — G10-S5 (Voucher row)
- **Where:** `admin_finance.dart:743`
- **Code:** `txn.voided ? TextDecoration.lineThrough : null),`
- **What staff experience:** A void voucher is shown only by strikethrough text; there is no 'VOID' label (the export writes 'VOID'), and the register has no filter for pending or void vouchers.
- **Fix:** Show a status chip (Pending approval / Void) and add those as quick filters.

### G10-P40 — minor — label-jargon — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice'))
- **Where:** `admin_finance.dart:1207`
- **Code:** `helperText: 'The books stay in PKR — this records '`
- **What staff experience:** 'Billed in' with the helper '... what the supplier actually invoiced' appears on every voucher type, including a customer 'Sale Invoice', a 'Transfer' between own accounts and a 'Journal', where no supplier is involved.
- **Fix:** Show the currency fields only on Vendor Bill and Vendor Payment (or word the helper per type).

### G10-P41 — minor — hierarchy — G10-S1 (Finance Dashboard)
- **Where:** `admin_finance.dart:269`
- **Code:** `_Kpi('Net profit · this month', _rs(pnl.netProfit),`
- **What staff experience:** The dashboard has no title and no primary action, the eight tiles cannot be clicked through to the screen behind them, and 'Net profit · this month' keeps its gold icon when the month is a loss (only parentheses show it).
- **Fix:** Give the page a header, make each tile a link, and colour profit/loss by sign.

### G10-P42 — minor — empty-state — G10-S1 (Finance Dashboard)
- **Where:** `admin_finance.dart:289`
- **Code:** `Text('Setting up your chart of accounts…',`
- **What staff experience:** This is shown whenever there is no enabled cash/bank account, not only during first-run seeding; the seeding call (58) has no error handling, so if it fails the message stays for ever.
- **Fix:** Show 'No bank or cash accounts yet' with an 'Add account' button, and report a seeding failure.

### G10-P43 — minor — consistency — G10-S13 (<party name> — Ledger)
- **Where:** `admin_finance.dart:2023`
- **Code:** `('0–30 days', aging[0]),`
- **What staff experience:** The aging chips read '0–30 days', '31–60', '61–90', '90+ days': two have units, two do not.
- **Fix:** Label all four buckets the same way ('0–30 days' ... '90+ days').

### G10-P44 — minor — other — G10-S24 (Report table)
- **Where:** `admin_finance.dart:3641`
- **Code:** `child: Text(i < row.length ? row[i] : '',`
- **What staff experience:** In every ledger and report, figures are left-aligned like text, 'TOTAL' rows look like ordinary rows, and negatives show as '-1,234' while the rest of the console writes '(Rs 1,234)'.
- **Fix:** Right-align numeric columns with tabular figures, bold the totals, and use the shared negative format.

### G10-P45 — minor — responsive — G10-S24 (Report table)
- **Where:** `admin_finance.dart:3614`
- **Code:** `child: Table(`
- **What staff experience:** The table has no horizontal scroll, so on a phone the six-column aging report or five-column cash book is squeezed into about 260px and every cell wraps.
- **Fix:** Allow horizontal scroll with a pinned first column on narrow screens.

### G10-P46 — minor — label-jargon — G10-S16 (New Booking File / File <file no>)
- **Where:** `admin_finance.dart:2583`
- **Code:** `const InputDecoration(labelText: 'Dept'),`
- **What staff experience:** The file form abbreviates 'Dept', its title says 'New Booking File' while the button says 'New File', and imported files get a cost line called 'Backend cost (Service Costing)' (2227).
- **Fix:** Use 'Department', one name for the object ('Booking file'), and 'Package cost (from Service Costing)'.

### G10-P47 — minor — consistency — G10-S3 (Vouchers) (wording corrected)
- **Where:** `admin_finance.dart:508`
- **Code:** `gradient: AppColors.goldGradient,`
- **What staff experience:** 'New Voucher' is a hand-built gold gradient box with white text inside a PopupMenuButton, while every other primary button in this file is a FilledButton. The menu's hover and press ink is painted underneath the gradient, so the button shows no visible hover or pressed state.
- **Fix:** Use the shared primary button (with a menu) from the new tokens.

### G10-P48 — minor — navigation-dead-end — G10-S2 (Bank & Cash Accounts)
- **Where:** `admin_finance.dart:153`
- **Code:** `'Add more bank or cash accounts from Chart of Accounts '`
- **What staff experience:** Instead of a button, Bank & Cash tells staff to go to another section and tick a switch there; if there are no cash accounts the list below is simply blank.
- **Fix:** Add an 'Add bank or cash account' button that opens the account dialog with the cash switch on.

### G10-P49 — minor — other — G10-S3 (Vouchers)
- **Where:** `admin_finance.dart:474`
- **Code:** `'${t.amountPkr}'.contains(q))`
- **What staff experience:** Search matches the raw amount, so '12500' finds a voucher but '12,500', as it is printed on the row, finds nothing.
- **Fix:** Strip commas and 'Rs' from the query before matching amounts.

### G10-P50 — minor — navigation-dead-end — G10-S19 (New Account / Edit Account)
- **Where:** `admin_finance.dart:2961`
- **Code:** `enabled: existing?.enabled ?? true,`
- **What staff experience:** Accounts and parties carry an enabled flag and the lists hide disabled ones, but nothing in these screens can disable (or remove) an account or a customer/vendor, so mistakes and duplicates stay in every picker.
- **Fix:** Add 'Archive' (sets enabled=false, with confirmation) to the edit dialogs.

### G10-P51 — minor — perceived-performance — G10-S11 (Import customers? / Import vendors?)
- **Where:** `admin_finance.dart:1771`
- **Code:** `final existing = await FirebaseFirestore.instance`
- **What staff experience:** After 'Import <n>' the dialog closes and the app reads every party and then writes rows one by one with nothing on screen until the final snackbar; that read is outside the try, so if it fails nothing is reported at all.
- **Fix:** Show a progress bar ('Importing 34 of 120') and handle a failed read with an explained error.

### G10-P52 — major — responsive — G10-S29 (Dashboard panel ('CASH & BANK BALANCES' / 'SALES BY DEPARTMENT · THIS MONTH')) [added on verification]
- **Where:** `admin_finance.dart:278`
- **Code:** `'SALES BY DEPARTMENT · THIS MONTH'`
- **What staff experience:** The panels 'CASH & BANK BALANCES' and 'SALES BY DEPARTMENT · THIS MONTH' always sit side by side as two Expanded halves of a Row (278-310), and each line inside is a Row of two plain Texts with nothing that can shrink (317-327). At ~390px each panel is about 170px wide, so an account name next to a figure such as 'Rs 2,345,000' overflows and the figure is clipped.
- **Fix:** Stack the panels on narrow widths and let the name take the remaining space with ellipsis.

### G10-P53 — major — form-validation — G10-S9 (Customers) [added on verification]
- **Where:** `admin_finance.dart:1751`
- **Code:** `if (parties.isEmpty || !context.mounted) return;`
- **What staff experience:** The import matches column headings exactly and case-sensitively ('name', 'phone', 'openingPkr'; 1729-1733). A sheet whose heading is 'Name' or 'Customer Name' yields no rows and the import stops here with no message at all. The picker also accepts only .csv and .txt (csv_import.dart:51-52), although the tooltip says 'Import from Excel/CSV', so an .xlsx file cannot even be selected.
- **Fix:** Match headings case-insensitively (with common synonyms), accept .xlsx, and say what was wrong: 'No rows with a name were found — the first row must have a column called Name.'

### G10-P54 — minor — feedback — G10-S31 (Import file picker (system)) [added on verification]
- **Where:** `admin_finance.dart:1724`
- **Code:** `'CSV needs a header row (name, phone, note, '`
- **What staff experience:** Closing the file picker without choosing a file returns null (csv_import.dart:54), and that lands in the same branch as a bad file: the snackbar 'CSV needs a header row (name, phone, note, openingPkr) plus data rows.' appears although the user only cancelled.
- **Fix:** Treat cancel as cancel (no message); keep the explanation for a file that really has no data rows.

### G10-P55 — minor — label-jargon — G10-S9 (Customers) [added on verification]
- **Where:** `admin_finance.dart:1700`
- **Code:** `'openingPkr', 'balance'`
- **What staff experience:** The Customers/Vendors Excel and PDF exports use code-style lower-case headings ('name', 'phone', 'cnic', 'openingPkr', 'balance'), print the balance as a bare number ('125000', not 'Rs 125,000'), and ignore the search box: they always export every enabled party of the type (1697-1698), not the filtered list on screen.
- **Fix:** Plain headings ('Opening balance (PKR)', 'Balance (PKR)') and formatted figures in the PDF; export what is filtered; offer the import-compatible column names as a separate 'Download import template'.

### G10-P56 — minor — consistency — G10-S3 (Vouchers) [added on verification]
- **Where:** `admin_finance.dart:34`
- **Code:** `final _dFmt = DateFormat('d MMM yy');`
- **What staff experience:** Every date in this file — register rows, ledgers, report titles such as 'Profit & Loss (1 Dec 26 – 3 Dec 26)', the voucher date button, and the date column of exported statements — uses a local two-digit-year format, while the console's shared format is 'd MMM yyyy' (admin_ui.dart:1008-1014), adopted because '21 Aug 26' was being misread.
- **Fix:** Use the shared dayOf() on screen. The exported rows also carry this text, so changing them changes document content (not design): confirm with the owner first.

### G10-P57 — minor — hierarchy — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice')) [added on verification]
- **Where:** `admin_finance.dart:964`
- **Code:** `label: Text(_d(_date)),`
- **What staff experience:** The voucher date is an outlined button showing only a calendar icon and '3 Dec 26', with no 'Date' label, above the customer field. Staff can miss that it is the posting date and that it defaults to today.
- **Fix:** A labelled 'Voucher date' field in the form, like every other field.

### G10-P58 — major — destructive-confirm — G10-S8 (New <voucher type> (e.g. 'New Sale Invoice')) [added on verification]
- **Where:** `admin_finance.dart:858`
- **Code:** `_VoucherDialog(type: type, initialDept: dept, partyType: partyType)`
- **What staff experience:** No dialog in this file sets barrierDismissible: false or guards closing (there is no PopScope in the file). One click outside the voucher form, the file form (2387, 2415) or the party form (1844), or pressing Esc, throws away everything typed — including a long vendor cost sheet or an attached receipt — without asking. 'Cancel' does the same.
- **Fix:** When the form has changes, ask 'Discard this voucher?' (or keep a draft) before closing by any route.

### G10-P59 — minor — other — G10-S9 (Customers) [added on verification]
- **Where:** `admin_finance.dart:1529`
- **Code:** `p.phone.contains(q) ||`
- **What staff experience:** The Customers/Vendors search compares the phone exactly as typed and as stored, so '03001234567' does not find a party saved as '0300-1234567' or '+92 300 1234567'. The voucher form's party search normalises digits (993-998) and does find it, so the same lookup works in one place and not the other.
- **Fix:** Use the same normalised name/phone matching as the voucher form's party search.

### G10-P60 — minor — accessibility-contrast — G10-S25 (KPI card) [added on verification]
- **Where:** `admin_finance.dart:362`
- **Code:** `.copyWith(fontSize: 8.5, letterSpacing: 1.2)`
- **What staff experience:** The KPI tile labels on Finance Dashboard ('CASH & BANK', 'RECEIVABLE (CUSTOMERS OWE)' …) and the 'PENDING' chip on voucher rows (766) are 8.5px upper-case text in a light grey/red; the voucher type pills are 9px (729). These are the words that say what each figure is, and they are below comfortable reading size.
- **Fix:** Use the shared stat-tile label size (at least 11-12px) and a status chip component.

### G10-P61 — minor — feedback — G10-S28 (Party search suggestions) [added on verification]
- **Where:** `admin_finance.dart:1079`
- **Code:** `final id = await showPartyDialog(context, ref, null,`
- **What staff experience:** When the name typed in 'Customer *' or 'Vendor *' matches nobody, the suggestions simply disappear: there is no 'No customer found' line and no 'Create "<name>"' option. The person-add icon then opens 'New Customer' with an empty name, although showPartyDialog accepts prefillName (1834), so the operator types the name twice.
- **Fix:** Show a 'No match — create "<typed>"' row and pass the typed text as prefillName.

## Business-logic flags (not UX fixes)

These look like bugs but may be deliberate business rules. Each needs an owner decision, not a redesign change.

1. **`admin_finance.dart:489`.** The 'New Voucher' menu offers every type, including 'Journal', to anyone with 'post'; the separate 'journal' permission ('Create journal entries') is not checked here. *Why it is unclear:* Finance Users defines 'journal' separately, so a Posting User can raise manual double entries; may be deliberate if journals were meant to be allowed for all posters.
2. **`admin_finance.dart:2060`.** Party ledger, account ledger (3040) and every report dialog (3581) offer Excel and PDF with no 'export' permission check, while the register and party list exports require 'export' (579, 1563). *Why it is unclear:* Inconsistent gate on the same right; may be intended (statements are routine) or an omission.
3. **`admin_finance.dart:3067`.** Reports & Statements does not check the 'reports' permission; the 'Posting User' preset lacks 'reports' but still sees P&L and Balance Sheet. *Why it is unclear:* Permission exists in the model but is unused here; owner may intend all accounts staff to see reports.
4. **`admin_finance.dart:2345`.** File Costing and the dashboard tile 'Margin on all files' (273) ignore 'costingView'/'costing'; any accounts user sees and edits vendor costs and margins. *Why it is unclear:* Service costing is described as 'Accounts Admin only' (finance_providers.dart:51); file margins may be meant to be equally restricted.
5. **`admin_finance.dart:2277`.** Booking import posts the sale net of tax (sell - bookingTax) and the tax as a separate Journal to Taxes Payable with refNo '<ref>-TAX'; bookings without a stored taxPkr post the whole amount to revenue and show a 10-second warning. *Why it is unclear:* Money rule that must not change in the redesign; looks inconsistent for legacy bookings but is the documented choice (tested by test/booking_tax_split_test.dart).
6. **`admin_finance.dart:1452`.** A voucher is auto-approved when its creator has 'approve' (approved: perms.can('approve')); same at 2280 and 2307. *Why it is unclear:* Approvers approve their own entries, so there is no four-eyes check for them; likely intended for a small team.
7. **`admin_finance.dart:3294`.** 'Bank Book' selects cash accounts whose name or group contains 'bank'. *Why it is unclear:* An account named e.g. 'Meezan Current' without 'bank' in name or group is left out of the Bank Book; may be an accepted convention.
8. **`admin_finance.dart:1934`.** Editing an existing party (or account, 2955) lets anyone change its opening balance, and the account type, which restates every historical balance; the log records only the party/account name, not the old value. *Why it is unclear:* Opening balances are normally locked after go-live; may be intentionally open while the books are being set up.
9. **`admin_finance.dart:2231`.** File costs never post to the ledger: 'Department-wise Profit' and 'Service-wise Profit' (3376) are built from booking files, while P&L and 'Sales by Department' are built from vouchers, and the dashboard shows both ('Net profit · this month' and 'Margin on all files'). *Why it is unclear:* Two profit figures that will not agree; may be intended as a management view separate from the books.
10. **`admin_finance.dart:2229`.** Backend cost on import = first matching Service Costing line for the package x travellers. *Why it is unclear:* If a package has several cost lines only the first is used; may be by design (one line per package).
11. **`admin_finance.dart:2703`.** Booking files are hard-deleted (deleteDoc) while vouchers are only voided; the confirm text admits postings are not reversed. *Why it is unclear:* Inconsistent audit policy, acknowledged in a code comment as a stopgap.
12. **`admin_finance.dart:798`.** There is no edit action for a voucher; the 'edit' permission ('Edit entries') is never consulted in this file. Corrections are void + re-post. *Why it is unclear:* May be a deliberate accounting control (immutable vouchers).
13. **`admin_finance.dart:959`.** Voucher date can be up to two years in the future; report and filter pickers stop at tomorrow (3214, 562). *Why it is unclear:* Forward-dating is deliberate (comment at 956-958); the report cap may be an oversight.
14. **`admin_finance.dart:1427`.** Expense vouchers always credit a cash/bank account; there is no way to book an unpaid expense here. *Why it is unclear:* Simplified cash-basis expenses; may be deliberate.
15. **`admin_finance.dart:1070`.** The voucher form's person-add icon 'New customer'/'New vendor' opens the party form for anyone who can post, without the 'parties' permission that Customers and Vendors require for 'New Customer' and import (1555, 1577); the rules let any accounts member create parties (firestore.rules:652-654). *Why it is unclear:* A 'Posting User' (no 'parties') can create customers from a voucher but not from Customers; may be deliberate so posting is never blocked. [added on verification]
16. **`admin_finance.dart:2804`.** The finance permissions 'coa', 'costing', 'costingView', 'parties', 'reports', 'journal' and 'edit' are enforced, where at all, only by hiding buttons in this file; firestore.rules lets every accounts-department member write finAccounts, parties and bookingFiles (648-655, 760-762). Only 'approve' and 'void' are enforced by the server (668-687). *Why it is unclear:* Finance Users presents these as real controls; the owner should decide which must be enforced by the server. Not a UI change. [added on verification]

## Must-keep behaviours found here

- Voucher numbering docNumber('MF-VCH') (pinned by test/doc_number_test.dart) (`admin_finance.dart:1434`)
- Booking-file numbering docNumber('MF-FILE') for new files; existing fileNo preserved on edit (`admin_finance.dart:2741`)
- Stable import numbers: stableImportRef('MF-FILE', [booking id]) and 'MF-VCH-BK' plus '-TAX' suffix, which make re-import idempotent (test/import_refund_test.dart, test/booking_tax_split_test.dart) (`admin_finance.dart:2195`)
- Sale net of tax plus tax Journal to Taxes Payable on booking import (money rule) (`admin_finance.dart:2295`)
- Debit/credit mapping per voucher type (sale, receipt, bill, payment, expense, transfer, journal) (`admin_finance.dart:1422`)
- FX rule: PKR figure filled from amount x rate and must satisfy fxAgreesPkr, identical to the Firestore rule (test/fintxn_currency_test.dart, tool/rules/voucher.test.mjs) (`admin_finance.dart:1364`)
- Per-row voucher PDF download (VoucherPdfDownloadButton, gated on 'export'; test/voucher_pdf_button_test.dart, test/voucher_pdf_test.dart) (`admin_finance.dart:793`)
- Void keeps the voucher for audit and asks first ('Void this voucher?') (`admin_finance.dart:816`)
- PENDING approval flow: entries by users without 'approve' post as pending; approvers see 'Approve entry' (`admin_finance.dart:1312`)
- Loading skeleton / explained error / 'Try again' via AsyncSection (ValueKey 'console-skeleton' pinned by test/console_states_test.dart) (`admin_finance.dart:118`)
- dialogWidth clamps dialogs to the viewport (pinned by test/console_states_test.dart) (`admin_finance.dart:941`)
- Finance Dashboard KPI strip (eight tiles) (`admin_finance.dart:255`)
- File Costing totals readout 'Sell · Cost · Margin' for the current filter (list KPI strip) (`admin_finance.dart:2376`)
- Voucher attachments stored in finTxns/{id}/blob/main, fetched only on view (`admin_finance.dart:1467`)
- Party search-as-you-type by name or phone, and create-and-select a new party from inside the voucher form (`admin_finance.dart:1078`)
- CSV party import skips existing parties by phone then name, never re-applying openingPkr (`admin_finance.dart:1786`)
- Statement of Account PDF and report PDFs built by exportPdf with letterhead/signature (document design must not change) (`admin_finance.dart:2069`)
- Delete file asks first with an honest explanation (`admin_finance.dart:2703`)
- Account edit preserves fields the dialog does not show (parentId, currency, notes) (`admin_finance.dart:2952`)
- Source guards in tool/rules/partymatch.test.mjs read this file: the party picker stays an Autocomplete matching nameKey/phoneKey, typing past a selection clears it, showPartyDialog returns the new id and the voucher form selects it, the voucher date allows two years ahead, decimals are rounded and the 'is not a number' message stays (`admin_finance.dart:979`) [added on verification]
- Booking import dates the sale and tax vouchers on the booking's date, not the import date (keeps the sale in the right P&L month) (`admin_finance.dart:2264`) [added on verification]

Tests that pin this file's behaviour:
- `test/doc_number_test.dart`: the MF-FILE and MF-VCH formats.
- `test/import_refund_test.dart`: stableImportRef, including MF-FILE.
- `test/booking_tax_split_test.dart`: MF-VCH-BK and the tax split.
- `test/fintxn_currency_test.dart` and `tool/rules/voucher.test.mjs`: fxAgreesPkr and the FX rule.
- `test/voucher_pdf_button_test.dart` and `test/voucher_pdf_test.dart`: the per-row download.
- `test/console_states_test.dart`: AsyncSection's 'console-skeleton' key and dialogWidth.
- `test/finance_math_test.dart`: the balance, aging, report and file-costing maths these screens display.

- `tool/rules/partymatch.test.mjs`: reads this file's SOURCE and pins the party Autocomplete, name/phone matching, clear-on-retype, showPartyDialog returning the id, the two-years-ahead voucher date, decimal rounding and the 'is not a number' message (lines 106-148 of that test).

(Corrected on verification: the earlier line said no test refers to this file; `tool/rules/partymatch.test.mjs` does. No Dart widget test refers to the screen classes or their labels.)

Not present in this file: autosave drafts, popup-guided quotation creation, validity indicator, the quotation voucher picker, the Urdu/English print gate, and PDF theme selection.

## Backend contract touched

| Kind | Name | Where |
|---|---|---|
| firestore-read | finTxns (stream via finTxnsProvider) | `admin_finance.dart:116` |
| firestore-read | finAccounts (stream via finAccountsProvider) | `admin_finance.dart:114` |
| firestore-read | parties (stream via partiesProvider) | `admin_finance.dart:230` |
| firestore-read | bookingFiles (stream via bookingFilesProvider) | `admin_finance.dart:231` |
| firestore-read | serviceCosts (via serviceCostsProvider) | `admin_finance.dart:2124` |
| firestore-write | finAccounts batch seed (seedDefaultAccounts) | `admin_finance.dart:58` |
| firestore-read | finTxns/{id}/blob/main (attachment) | `admin_finance.dart:664` |
| firestore-write | finTxns/{id} merge {'approved': true} + activity log | `admin_finance.dart:805` |
| firestore-write | finTxns/{id} merge {'voided': true} + activity log | `admin_finance.dart:830` |
| firestore-write | finTxns add (new voucher) | `admin_finance.dart:1465` |
| firestore-write | finTxns/{id}/blob/main set (attachment bytes) | `admin_finance.dart:1467` |
| firestore-write | activity add (logChange 'voucher') | `admin_finance.dart:1470` |
| firestore-read | parties (full get for import dedupe) | `admin_finance.dart:1771` |
| firestore-write | parties add (CSV import) | `admin_finance.dart:1800` |
| firestore-write | parties add / merge (party dialog) | `admin_finance.dart:1941` |
| firestore-read | bookings orderBy createdAt desc limit 100 | `admin_finance.dart:2110` |
| firestore-read | bookingFiles where fileNo == (docExists) | `admin_finance.dart:2196` |
| firestore-write | bookingFiles add (file from booking) | `admin_finance.dart:2237` |
| firestore-read | finTxns where refNo/voucher (ledgerRefExists) | `admin_finance.dart:2242` |
| firestore-write | parties (repo.partyIdFor find-or-create customer) | `admin_finance.dart:2253` |
| firestore-write | finTxns add (sale voucher from booking) | `admin_finance.dart:2255` |
| firestore-write | finTxns add (tax journal '-TAX') | `admin_finance.dart:2296` |
| firestore-write | bookingFiles delete | `admin_finance.dart:2714` |
| firestore-write | bookingFiles add / merge (file dialog) | `admin_finance.dart:2766` |
| firestore-write | finAccounts add / merge (account dialog) | `admin_finance.dart:2941` |
| other | exportSheet (.xlsx built in browser) / exportPdf (letterhead PDF, reads doc settings) | `admin_finance.dart:647` |
| other | No POST /admin/gateway action is called from this file; every write is a direct Firestore write through AdminRepo.saveDoc/addDoc/deleteDoc (admin_providers.dart:624-649) or FirebaseFirestore.instance | `admin_finance.dart:1464` |
| firestore-read | finAccounts full get inside seedDefaultAccounts, run before every voucher save and booking import | `admin_finance.dart:1421` |
| firestore-write | activity add after every saveDoc/addDoc/deleteDoc (AdminRepo._log); a failure here is reported as a failed save although the document was written | `admin_providers.dart:633` |

All writes also add an `activity` log entry through `AdminRepo._log` (admin_providers.dart:633). No `POST /admin/gateway` action is called from this file.

### Checked and refuted

- **G10-R1.** Suspected: dialogs wider than a phone. Refuted: every dialog sizes its content with dialogWidth (admin_ui.dart:566), which clamps to the viewport, and AlertDialog constrains it further; the problems at narrow width are inside dialogs (fixed 160/110px fields), recorded as G10-P20.
- **G10-R2.** Suspected: the File Costing toolbar pushes 'New File' off screen (Row + Spacer). Refuted: it is now a Wrap (admin_finance.dart:2361) and check_toolbars.mjs guards it.
- **G10-R3.** Suspected: 'Export to Excel (.xlsx)' actually produces a .csv because call sites pass '.csv' names. Refuted: exportSheet strips '.csv' and builds .xlsx (lib/core/utils/export/exporter.dart:30-36).
- **G10-R4.** Suspected: the party ledger running balance disagrees with the list balance. Refuted: both use approved, non-void vouchers and partySignedAmount (admin_finance.dart:1977-1994); the remaining issue is only that pending entries are invisible (G10-P21).

## Design-system usage (numbers from grep over YOUR files only; show the commands)

Commands were run from the repo root with `F=lib/features/admin/admin_finance.dart`. "Occurrences" counts each match (`grep -oE … | wc -l`); "lines" counts matching lines (`grep -c`).

| What | Command | Count |
|---|---|---|
| raw `Color(0x…)` | `grep -c 'Color(0x' $F` | 0 |
| `Colors.<name>` | `grep -oE 'Colors\.[a-z]+' $F` (minus the 2 false hits inside `AppColors.goldGradient`/`inkGradient`) | 2 (`Colors.white` :512, :519) |
| `cc.<name>` (older console palette) | `grep -oE '\bcc\.[a-zA-Z0-9]+' $F \| wc -l` | 72 |
| `AppColors.*` (older tokens) | `grep -n AppColors $F` | 3 (:173, :508, :1654) |
| `AdminColors.*` / `AdminSpacing` (new tokens) | `grep -c 'AdminColors\.\|AdminSpacing' $F` | 0 |
| `AppSpace.*` | `grep -c 'AppSpace\.' $F` | 76 lines |
| `fontSize:` literals | `grep -oE 'fontSize: [0-9.]+' $F \| sort \| uniq -c` | 33 (11×9, 14×6, 15×4, 10×3, 8.5×2, 13×2, and 9, 10.5, 12, 13.5, 14.5, 16, 21 once each) |
| `TextStyle(` | `grep -c 'TextStyle(' $F` | 1 (:2721) |
| `AppType.*` | `grep -c 'AppType\.' $F` | 61 lines |
| `GoogleFonts.*` | `grep -c 'GoogleFonts\.' $F` | 0 |
| `ElevatedButton` | `grep -oE 'ElevatedButton' $F` | 0 |
| `FilledButton` / `.icon` | `grep -oE 'FilledButton(\.icon)?\(' $F \| wc -l` | 10 |
| `OutlinedButton` / `.icon` | same pattern | 4 |
| `TextButton` / `.icon` | same pattern | 17 |
| `IconButton(` | `grep -oE 'IconButton\(' $F \| wc -l` | 17 |
| `IconButton` with no tooltip | read by hand after an awk scan | 3 (:1673, :2676, :2848) |
| `showSnackBar` calls | `grep -n showSnackBar $F` | 11 (:1275, 1416, 1476, 1723, 1812, 1947, 2120, 2198, 2244, 2317, 2332), plus 3 more through `runGuarded` (:827, :2712, :2939) |
| `AlertDialog(` | `grep -c 'AlertDialog(' $F` | 10, plus 1 bare `Dialog` (:673) and 1 `confirmDialog` (:2703) |
| `showDialog` | `grep -c showDialog $F` | 16 |
| `CircularProgressIndicator` / `LinearProgressIndicator` | `grep -c` | 0 / 0 |
| skeleton widgets | `grep -c AsyncSection $F` | 5 `AsyncSection` uses (:118, :223, :445, :1513, :2789), each showing `_ConsoleSkeleton` |
| `Card(` / `ListTile(` | `grep -c` | 9 / 9 |
| `Semantics(` | `grep -c` | 0 |

Shared components used: `AsyncSection`, `runGuarded` (3), `confirmDialog` (1), `dialogWidth` (8), `rs` (via `_rs`), `VoucherPdfDownloadButton`, `exportSheet`/`exportPdf`, `pickCsvRows`, `ImportTally`, `docNumber`, `stableImportRef`. No `AppTable` and nothing from the new `admin_tokens.dart`, `admin_sidebar` or `admin_topbar`.

## Redesign recommendations

All behaviour and Firestore calls stay the same. The work is layout, states and feedback only. Numbering (`MF-VCH`, `MF-FILE`, `MF-VCH-BK`, `-TAX`), the debit/credit mapping, the tax split, the FX rule and the PDF documents are untouched.

**Pattern A — List page** (Vouchers G10-S3, Customers G10-S9, Vendors G10-S10, File Costing G10-S14, Chart of Accounts G10-S18, Bank & Cash G10-S2).
- **Header:** the page title, plus one primary button on the right: 'New voucher', 'New customer', 'New vendor', 'New file', 'New account' or 'Transfer'. Secondary actions (Import, Export Excel, Export PDF, From booking) go in an overflow menu. The header wraps on phones.
- **KPI strip:** optional. Vouchers: Pending approval, This month's sales, Receipts. File Costing: the existing Sell / Cost / Margin. Bank & Cash: Total.
- **Filter bar:** a wrapping bar with search, type/status chips, a date-range chip with a visible clear, and 'Clear filters'.
- **Body:** a table on desktop (numbers right-aligned, status chips) and cards on phones. Row actions go in a kebab menu (Open, Edit, Download PDF, Approve, Void/Archive).
- **States:** skeleton until *every* stream the page uses has loaded. An explained error with 'Try again'. Two different empty states: "none yet" (with the primary button, only for users allowed to use it) and "no match" (with 'Clear filters').
- **Feedback:** after any action, a snackbar naming the record ('Voucher MF-VCH-… approved', with Undo where possible).

**Pattern B — Form sheet** (voucher G10-S8, party G10-S12, file G10-S16, account G10-S19).
- **Container:** a right-hand side sheet on desktop; full screen on phones. Fields stack one per line below about 600px.
- **Validation:** inline under each field, in plain words. The save button stays disabled until the required fields are filled. No silent returns.
- **Saving:** one primary button ('Save voucher', 'Save customer', 'Save file', 'Save account') that shows saving and then a snackbar with the new reference. Guarded writes, with errors in plain words and details behind a link.
- **Voucher form:** Department required with no default. The cash/bank box posts what it shows. Currency fields only where a supplier is involved.
- **Party form:** a duplicate warning before creating.
- **Account form:** Group as a dropdown of report groups. Type and opening balance locked once the account has postings.
- **File form:** cost lines as a small editable table on desktop and cards on phones. The same comma-tolerant parser for every amount.

**Pattern C — Detail page with ledger** (party ledger G10-S13, account ledger G10-S20).
- Replaces the dialogs with a full page: a header with name and balance, aging chips, a date-range filter, and the shared data table.
- Pending entries are shown greyed with 'Pending approval'.
- One 'Statement' PDF action. This also replaces the second statement icon on the Customers and Vendors rows.
- Export buttons show progress and a done/failed message.

**Pattern D — Reports** (G10-S21, G10-S22, G10-S23, G10-S24).
- The index is grouped by purpose. Each report opens as a page, not a dialog.
- A date-range control with presets, not capped at tomorrow.
- Data comes from `ref.watch`, behind a skeleton and error state, so a report can never be drawn from unloaded data.
- A sticky header with Excel and PDF. Numbers right-aligned with tabular figures, totals bold, negatives in the shared '(Rs …)' format. On phones, horizontal scroll with a pinned first column.

**Pattern E — Overview** (Finance Dashboard G10-S1 with the G10-S25 tiles).
- A page title, then shared stat tiles that link to their screens and are coloured by sign.
- The two panels stack on phones.
- Every tile waits for its own stream.

**Pattern F — Confirm dialogs** (G10-S6 Void, G10-S17 Delete file, G10-S11 Import, and a new confirm step in G10-S15).
- The shared destructive-confirm component, with the record reference in the title and a red primary action.
- The booking import gets a confirm step that states the file number, the sale amount and the tax that will be posted.
- The import gets a progress bar and a "new vs already present" count.

**Pattern G — Picker** (G10-S15).
- A searchable list with customer name, phone, package, date, total and an 'Already a file' badge.
- Loading and error states inside the sheet.

**Added on verification.**
- Pattern B forms must not close on an outside click or Esc while they hold changes; ask 'Discard changes?' (G10-P58).
- Pattern A imports: case-insensitive headings, .xlsx accepted, a template download, and cancel treated as cancel (G10-P53, G10-P54).
- Pattern E: the dashboard panels stack below ~700px (G10-P52); stat labels at a readable size (G10-P60).
- Dates through the shared `dayOf()` on screen; exported rows only with the owner's agreement (G10-P56).

## Refuted on verification

No problem was removed: every claim G10-P1 to G10-P51 was found in the code. Parts of some claims were false and have been corrected in place:

- **G10-P1.** "Nothing in the console shell keeps the finance streams alive" is false. The landing Dashboard's 'Accounts Pulse' (admin_dashboard_home.dart:391-397, 778-796) watches the ledger, accounts and parties streams for every user who can open Reports, and the providers are not autoDispose (finance_providers.dart:25-44). The problem stands for booking files, failed reads and the first seconds after sign-in. Severity blocker → major.
- **G10-P25.** "A View Only user … gets a red permission error" is false. firestore.rules lets any accounts member create and update finAccounts (648-650) and bookingFiles (760-762), so the save succeeds. The problem is worse than stated, not refuted.
- **G10-P3, G10-P5, G10-P7.** The failure paths exist, but the rules permit every follow-up write for anyone allowed the first one, so only a dropped connection triggers them. Severity blocker → major.
- **G10-P28, G10-P29, G10-P30.** The "Rs 0 / No customers yet while loading" states exist, but the same Accounts Pulse keeps accounts and parties loaded, so these are first-moments or failure cases. Severity major → minor. P30 still flashes 'Open files' 0 and 'Margin on all files' Rs 0 on every first visit, because booking files are not preloaded.
- **G10-P47.** "No hover, focus or disabled state": PopupMenuButton does give the gradient box an InkWell with focus and hover, but the ink is painted under the gradient and cannot be seen. Wording corrected.
- **Screen entries.** G10-S24 was described as "striped" in the JSON; it is not (thin dividers only). G10-S1 narrow changed from risky to breaks (G10-P52). The must-keep note "no test refers to this file" was wrong: `tool/rules/partymatch.test.mjs` reads its source.

The auditor's own pre-checks G10-R1 to G10-R4 (under "Checked and refuted" above) were re-checked and hold. For R1: `dialogWidth` clamps to `(width - 48)` with a 280px floor (admin_ui.dart:566-569), and AlertDialog's 40px insets and 24px padding cap the content at about 262px on a 390px phone.
