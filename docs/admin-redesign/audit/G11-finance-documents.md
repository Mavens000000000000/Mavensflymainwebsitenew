# G11 Accounting — invoices, statements, journal, reconciliation, finance admin — audit

Verified 2026-12-03 by an independent re-read: 1 refuted, 6 corrected, 2 screens added, 7 problems added.

(Corrected: severities of P2, P18, P19, P31; the entry points of S8; business flag 14, which wrongly said custom charges affect the booking calculator. Added: S29, S30; P60–P66; business flags 24, 25; one must-keep.)

## Summary for synthesis

- **What these screens are for.** Customer billing (Invoices & Receipts), recording business transactions (Posting Center launcher, Compound Journal Entry), checking the books against the bank (Bank Reconciliation), customer account statements with a bulk visa-sale import (Statements), private back-end costs (Service Costing), live pricing settings (Tax & Charges), the wording on every PDF (Document Branding) and finance sub-user permissions (Finance Users).
- **Size.** 5 files, 4,053 lines, read in full (and re-read in full on verification). 30 screens: 9 sidebar sections (Invoices & Receipts, Posting Center, Service Costing, Tax & Charges, Document Branding, Finance Users, Statements, Journal Entry, Bank Reconciliation), 17 dialogs (two of them Material date pickers added on verification), 2 panels, 2 shared widgets. 65 problems (2 blocker, 32 major, 31 minor), 25 business-logic flags.
- **No POST /admin/gateway calls** in any of these files. Everything is direct Firestore (invoices, finTxns, finAccounts, financeUsers, serviceCosts, settings/pricing, settings/docs, activity) plus client-side PDF/Excel builds.
- **Worst problems.**
  1. **G11-P61 (blocker, added on verification)** Invoice form: a price typed '85,000' or an advance '50,000' fails `int.tryParse` and is saved and posted to the ledger as 0, confirmed by the green 'saved and posted to the ledger' snackbar (admin_invoices.dart:1167, :1174).
  2. **G11-P1 (blocker)** Tax & Charges: a mistyped 'Tax %' or 'Discount %' is silently saved as 0 to live pricing, with 'Saved — live now.' (admin_finance_saas.dart:780).
  3. **G11-P3 / P4 / P2 (major)** Bank Reconciliation: difference shown without sign, decimals stripped ('1,250,000.50' becomes 125,000,050), and a refused tick silently reverts.
  4. **G11-P11 / P12 (major)** Invoice KPI tiles 'Outstanding' and 'Collected' sum every loaded document, not the department-scoped list under them, ignore filters, and silently cover only the newest 250 documents.
  5. **G11-P62 / P42 (major)** Finance Users: 7 of the 14 permissions in the checklist are enforced nowhere, and the 'Account enabled' switch is not enforced either — the permission screen promises restrictions that do not exist.
  6. **G11-P60 (major, added)** Tax & Charges 'CUSTOM CHARGES' are saved but read by no code, while the page and the remove confirm say they apply to invoices.
  7. **G11-P64 (major, added)** Journal Entry tells a poster without 'approve' 'Journal JV-… posted … balanced' when the entry is actually pending approval.
- Also notable: invoice form saves nothing and says nothing with an empty name or line (P13), no live totals (P14), description field ~16px wide on a phone (P15); two search boxes and three export buttons on Invoices (P9); row 'Delete' offered to everyone though only the Super Admin can delete (P10); 'Cancel' vs 'Cancel invoice' in one confirm (P17); Tax & Charges and Document Branding in every Accounts user's sidebar but owner-only, with a lock that says 'Ask your Accounts Admin' (P8); statements have no column headings (P30) and overflow at phone width (P28, P29); the visa CSV import posts to the ledger with no preview and no progress (P32, P33); the per-party statement dialog has no close button (P34); filtered-empty invoice list says 'No documents yet' (P63).
- **Corrected on verification.** P2 and P18 were blockers: a refused reconciliation tick visibly reverts and a failed detail delete leaves the document in place, so both are major. P19 (blank detail dialog) only happens when someone else deletes the open document: minor. P31 ('Visas only' default) is an owner directive and the chip, hint and PDF scope label say so: minor. P58 (raw colour literals) refuted as a code-style note.
- **What is already good.** Invoice delete/cancel/mark-paid are carefully guarded at the data layer (ordering, idempotency, AUTO-only deletes) and the confirmations explain ledger consequences in plain words; the invoice save snackbar distinguishes "saved and posted" from "saved but not posted"; one number per form and a double-submit guard; Invoices uses the shared AsyncSection skeleton and AppTable (sortable, column chooser, peek, horizontal scroll on phone); Journal Entry has a live BALANCED / OUT BY badge; the tax repair has a dry run before a confirmed re-post; the visa import de-duplicates by stable reference; Document Branding has helpful helper text.
- **Design system.** All 30 screens use the older console system (cc palette, AppType, AppSpace, admin_ui widgets) or Material defaults (the two date pickers). Zero AdminColors (new Mavens Live tokens). 3 raw Color(0x..) literals, 39 fontSize literals.
- **Hard constraints touched.** Invoice numbering (`newInvoiceNumber` → `docNumber('MF-INV')`, admin_invoices.dart:38) and receipt numbering (INV→RCP, admin_providers.dart:1780) must not change. Invoice and statement PDFs (`printInvoicePdf`, `openPartyStatementPdfInTab`, `downloadPartyStatementPdf`) must keep their designs; Document Branding edits PDF wording only and must keep writing the same settings/docs keys. Money rules in markInvoicePaid / cancelInvoiceDoc / deleteInvoiceDoc / journal batch are pinned by tests and must stay; fixing P61 is a UI input-parsing change, not a pricing-math change. Guards that pin UI here: tool/rules/b2cspeed.test.mjs (row Delete button, its confirm wording, B2C-only editor), tool/rules/partymatch.test.mjs (six Posting Center sale tiles scoped to customers), test/invoice_table_test.dart (invoiceColumns), test/invoice_ledger_test.dart (Mark paid visibility). The Urdu/English print-language gate is not used by any of these screens.

## Files covered

| File | Lines | Range read |
|---|---|---|
| lib/features/admin/admin_invoices.dart | 1246 | 1-1246 |
| lib/features/admin/admin_finance_saas.dart | 1511 | 1-1511 |
| lib/features/admin/finance_statement.dart | 704 | 1-704 |
| lib/features/admin/admin_journal.dart | 364 | 1-364 |
| lib/features/admin/admin_reconcile.dart | 228 | 1-228 |

Followed into: admin_dashboard.dart:111-223 (sidebar gates), widgets/admin_ui.dart (AsyncSection, confirmDialog, runGuarded, dialogWidth, DetailRow), widgets/app_table.dart (toolbar, narrow scroll), admin_providers.dart (finPermsProvider:109, invoicesProvider:416, saveInvoice:1284, deleteInvoiceDoc:1619, cancelInvoiceDoc:1649, markInvoicePaid:1748, saveSettings:1887), finance_models.dart:483-513 (permission labels, role presets), firestore.rules:655-800 (finance rules).

## Screen inventory

### G11-S1 Invoices & Receipts
- **Where** admin_invoices.dart:51 (`AdminInvoicesSection`). **Reached from** sidebar 'Invoices & Receipts' (admin_dashboard.dart:148). **Who** `invoices.view`; list filtered client-side to the user's department unless Super Admin or Accounts (admin_invoices.dart:117). **Purpose** list all invoices and receipts, see what is owed, start a new invoice.
- **Primary action** 'New Invoice' (FilledButton, :183).
- **Data shown** SectionToolbar title 'Invoices & Receipts', subtitle 'Customer billing with payment tracking.', count. KPI strip (:192): 'Outstanding' (sum of positive balances of non-cancelled invoices), 'Collected (receipts)' (sum of receipt totals), 'Invoices' (count, caption 'within the loaded window' when 250+ loaded). Filters: ToolbarSearch 'Search number / name / phone…', 'Type' (All / Invoices / Receipts), 'Status' (Any / unpaid / partial / paid / cancelled), 'Party' (All / 'B2C — Customers' / 'B2B — Agents'). Table columns (invoiceColumns, :461): Number, Customer, Raised, Total (PKR), Outstanding, Status pill; hidden by default: Type, Paid (PKR), Department, Phone, Paid by, Related.
- **Actions** 'Excel' (:173, exportSheet of filtered docs), 'PDF' (:178, exportPdf), 'New Invoice' (opens S8), AppTable's own search 'Number, customer, phone…', Columns menu and 'Export' (app_table.dart:557), row click opens S4, peek opens S3, row icon 'Delete' (:288, opens S2), 'Load older (showing newest N)' (:312, widens the window by 250).
- **Loading** AsyncSection skeleton (:110). **Empty** AppTable empty 'No documents yet' / 'Create your first invoice — receipts are issued automatically when payments are recorded.' (:296). **Error** 'Could not load the invoices' with permission or connection explanation and 'Try again' (admin_ui.dart:362).
- **Feedback** delete snackbar 'Deleted <n> and <k> auto ledger entries.' or 'Delete failed: … you are signed in as <email>; deleting financial documents needs the Super Admin account.' (:385, :394). **Destructive** Delete confirms (S2).
- **Narrow** toolbar and KPIs wrap; the table scrolls horizontally below its minimum width (app_table.dart:451) — usable but sideways scrolling on a phone. Risky.
- **Design system** old (SectionToolbar, StatCard, FilterDropdown, AppTable, cc.*).

### G11-S2 Delete invoice / receipt <number>?
- **Where** admin_invoices.dart:337. **Reached from** row icon 'Delete'. **Who** shown to everyone with the list; only Super Admin can complete it.
- **Content** '<name> · Rs <total>', 'This is permanent. The document AND the ledger entries it auto-posted are removed together — receivables and revenue go back to what they were before it existed. Entries an accountant posted by hand are not touched.' plus, for a paid invoice, 'This invoice was PAID: its receipt is a separate document in this list and stays until you delete it too.'
- **Actions** 'Keep it', 'Delete' (red). Calls `deleteInvoiceDoc` (batch delete of AUTO finTxns + invoices doc).
- **Error** raw exception inside the failure snackbar. **Narrow** ok. **Design** old.

### G11-S3 Invoice quick view (peek)
- **Where** admin_invoices.dart:402. Number, customer/agency, status pill, 'Total', 'Paid', 'Outstanding' (as unformatted 'PKR 485000'), Department, 'Paid by', 'Related', '<n> lines' and up to six '• <item> — PKR <amount>'. No actions. Narrow ok (sheet). Old.

### G11-S4 Invoice / Official Receipt (detail dialog)
- **Where** admin_invoices.dart:579. **Reached from** row click. **Who** invoices.view; 'Cancel invoice' needs finance 'void' (:739); 'Delete' Super Admin only (:778).
- **Data shown** title 'Invoice' or 'Official Receipt' + status pill; Number, Type ('B2B — Travel Agent' / 'B2C — Customer'), Customer/Agent name, Agency, Phone, Email, Department, 'Service / category', Created, 'Paid on', 'Payment method', 'Against invoice'; 'LINE ITEMS' with 'qty × unit = total'; Subtotal, Discount ('(x% + flat)'), 'Margin / charges', 'Tax / fees', Total; for invoices Paid and Balance (red if > 0); Notes; Terms.
- **Actions** icon 'Print / download PDF' (:658, printInvoicePdf), icon 'Export this document to Excel' (:664), icon 'Edit' (:684, closes and opens S8), 'Mark paid › receipt' (:703, opens S5, then markInvoicePaid and prints the receipt PDF), 'Cancel invoice' (:743, opens S6), 'Delete' (:793, opens S7), 'Close'.
- **Primary** 'Mark paid › receipt' (only when unpaid/partial with something outstanding).
- **Loading/Error** if the document is not in the loaded list the dialog renders nothing (:572) — silent. **Feedback** mark-paid failure snackbar '<number> not marked paid — <reason>' (:721); success = dialog closes and the receipt PDF opens; cancel success snackbar '<number> cancelled — refund posted.'.
- **Narrow** dialogWidth caps width; DetailRow label column is a fixed 150px leaving ~110px for values at 390px; seven action buttons wrap in the actions bar. Risky. Old.

### G11-S5 Payment received via
- **Where** admin_invoices.dart:831 (SimpleDialog). Options 'Bank Transfer', 'Cash', 'Card'. Choosing one posts immediately; the amount (remaining balance) is never shown. Error explained via S4's snackbar. Old.

### G11-S6 Cancel <number>?
- **Where** admin_invoices.dart:747 (confirmDialog). Message, refundable case: 'Its sale vouchers are voided and a refund of Rs <paid> is posted back to <customer> (Accounts Receivable › <Cash/Bank>), dated today. The receipt for the money received stays on the record.'; otherwise 'Its ledger vouchers are voided. The document stays on file marked CANCELLED.' Buttons 'Cancel' and 'Cancel invoice' (red). Runs `cancelInvoiceDoc` via runGuarded (snackbar success/failure). Old.

### G11-S7 Delete <number>? (from detail)
- **Where** admin_invoices.dart:781. Message 'This permanently removes the document AND its auto-posted ledger vouchers.' Buttons 'Cancel' / 'Delete'. Then `await repo.deleteInvoiceDoc(doc)` with no try/catch and no success message (:790) — silent both ways. Old.

### G11-S8 New B2C Invoice / Edit <number> (invoice editor)
- **Where** admin_invoices.dart:851 `showInvoiceEditor`, dialog :916. **Reached from** 'New Invoice' (:183), 'Edit' in S4, 'Create invoice' on a lead (admin_leads.dart:1220-1221), 'Raise invoice' in booking detail (booking_detail.dart:292-302) (entry points corrected on verification). Nav: Shared.
- **Fields** title 'New B2C Invoice' / 'Edit <number>' with pill 'B2C — CUSTOMER' (StatusPill upper-cases 'b2c — customer'); (B2B only: 'Pick from registered travel agents', 'Agent name *', 'Agency name', 'Agent phone', 'Agent email'); 'Customer name *', 'Phone / WhatsApp', 'Email', 'Department' (all departments except Super Admin), 'Service / category' (hint 'Umrah package, Dubai visa…'); 'LINE ITEMS': 'Item n description', 'Qty', 'Price PKR', remove X, 'Add line'; 'Discount %', 'Discount PKR', 'Margin / charges', 'Tax / fees'; 'Paid amount (advance)', 'Notes (shown on the PDF)'; 'Terms & conditions (blank = company default)'.
- **Actions** 'Cancel' (discards, no confirm), 'Save invoice' / 'Saving…' (saveInvoice; number minted once per dialog; double-tap guarded).
- **Validation** only on submit and silent: no name or no described item → nothing happens (:1170). Numbers that do not parse become 0 or 1 — including any amount typed with a thousands comma (P61). A line with a price but no description is silently dropped. Only 'Customer name *' carries a required marker.
- **Feedback** success snackbar 'Invoice <n> saved and posted to the ledger.' or red 10-second 'Invoice <n> SAVED, but NOT posted to the ledger. <reason>'; failure 'Invoice not saved: <raw error>'.
- **Narrow** breaks: line-item Row with fixed 62px + 120px + 48px leaves ~16px for the description; four adjustment fields in one Row (:1089). No live totals. No draft/autosave. Old.

### G11-S9 Posting Center
- **Where** admin_finance_saas.dart:59. **Who** `_accountsDept` then finance 'post' (:65; otherwise S10). Title 'Posting Center', subtitle 'Every posting writes a proper double entry and updates ledgers, statements and reports instantly.'
- **Tiles** (each opens `showVoucherDialog` in admin_finance.dart, G10): 'SALES POSTING' — 'Ticketing Sale', 'Visa Sale', 'Umrah Package Sale', 'Hotel Sale', 'Transport Sale', 'Tour Sale'; 'RECEIPTS (MONEY IN)' — 'Customer Receipt'; 'PURCHASES & PAYMENTS (MONEY OUT)' — 'Vendor Bill / Cost', 'Vendor Payment', 'Office Expense'; 'GENERAL VOUCHERS' — 'Bank / Cash Transfer', 'Journal Voucher'. Each has a one-line hint.
- No data, so no loading/empty/error. Tiles 300px wide in a Wrap: ok at 390px. Old.

### G11-S10 Accounts Admin only (lock)
- **Where** admin_finance_saas.dart:25. Lock icon, 'Accounts Admin only', 'This section is restricted. Ask your Accounts Admin for access.' Used by S9, S11, S13, S18, S19 whatever the real requirement (posting right, costing right, owner account, finance admin). Old.

### G11-S11 Service Costing
- **Where** admin_finance_saas.dart:264. **Who** `_accountsDept` then 'costing' (:279).
- **Data** search 'Search packages & rates…'; summary '<costed>/<shown> costed · margin Rs <x>'; note 'Departments only ever see selling prices. Backend costs here stay private to Accounts Admin & Super Admin and drive every margin report.'; list of packages ('Umrah'/'Tour' · duration) and service rates ('Service rate · …'), each with 'Sell Rs … · Cost Rs … (n lines)' and 'Margin Rs … (x%)' or 'no cost set'. Row tap opens S12.
- **Loading/Error** none — `.value ?? const []` on three streams (:281-283). **Empty** 'No packages or rates found.' (also shown while loading). **Narrow** trailing text squeezes titles; risky. Old.

### G11-S12 Costing — <item>
- **Where** admin_finance_saas.dart:482. Header shows live 'Margin Rs … (x%)'; 'Selling price Rs … (set by the department) · Total cost Rs …'; 'COST BREAKDOWN' + 'Add line'; per line 'Item (visa / hotel / ticket / transport / other)', 'Supplier / vendor', 'PKR', X (no tooltip); 'Notes (season, validity, conditions…)'. Buttons 'Cancel', 'Save Costing' (runGuarded saveDoc serviceCosts, 'Costing saved.'). Validation none (bad amounts → 0). Narrow: two Expanded fields + 110px + 48px leaves ~45px each at 390px — breaks. Removing lines has no confirm. Old.

### G11-S13 Tax & Charges
- **Where** admin_finance_saas.dart:631. **Who** sidebar shows to Accounts, screen requires finance admin AND department Super Admin (:658).
- **Content** 'Tax & Charges', 'Applied live in the booking calculator and available for invoices. Set 0 to disable a line.'; 'Tax %', 'Discount %'; 'CUSTOM CHARGES' + 'Add charge'; list of charges (name, 'x%') with edit and red delete icons (no tooltips); empty text 'No custom charges yet — e.g. "Service Fee 2%", "Bank Charges 1%".'; 'Save' / 'Saving…'; then S16.
- **Save** writes taxPct/discountPct with `double.tryParse(...) ?? 0` — no validation; 'Saved — live now.' or 'Nothing was saved: <raw>'. Charges save instantly from S14/S15 — two save models.
- **Loading** fields empty until settings arrive; no indicator. Narrow ok (max 620, fields in a 2-up Row). Old.

### G11-S14 New Charge / Edit Charge
- **Where** admin_finance_saas.dart:820. 'Charge name (e.g. Service Fee)', 'Percentage' with '%'. 'Cancel', 'Save' (saveSettings pricing charges; 'Charges saved.'). Empty name → silent no-op; bad percentage → 0. Old.

### G11-S15 Remove charge?
- **Where** admin_finance_saas.dart:747. '"<name>" will stop being applied to new invoices immediately.' 'Cancel' / 'Remove'. Then saveSettings via runGuarded, 'Charge removed.'. Old.

### G11-S16 Tax posting repair (card)
- **Where** admin_finance_saas.dart:1102. Explanation of the pre-August-2026 tax posting. 'Check what would change' / 'Checking…' (planTaxSplitMigration) → '<n> invoices to re-post', '<Rs> moves out of Sales; <Rs> appears as Taxes Payable…', per-department lines using internal codes, 'Left alone:' list, or 'Nothing to repair…'. 'Re-post them' / 'Re-posting…' opens S17. Inline green result or 'Nothing was changed: <raw error>'. Buttons in a Wrap (ok on phone). Old.

### G11-S17 Move Rs <amount> out of Sales?
- **Where** admin_finance_saas.dart:1135. Explains Sales drops, Taxes Payable rises, nothing deleted. 'Cancel' / 'Re-post <n>' (red destructive styling on a corrective action). Old.

### G11-S18 Document Branding
- **Where** admin_finance_saas.dart:878. **Who** finance admin AND Super Admin (:923).
- **Fields** 'Terms & conditions (on invoices and receipts)', 'Invoice footer line', 'Receipt footer line', 'Signature label (default "Authorized Signature")'; 'Customer quotations': 'Quotation terms & conditions', 'Default validity', 'Quotation footer line' (with helper texts); 'Document footer (all PDFs)': 'Footer line 1 — company & address', 'Footer line 2 — email · WhatsApp · website'. One 'Save' at the bottom → saveSettings('docs'); 'Saved — applies to all new PDFs.' or 'Nothing was saved: <raw>'. No unsaved-changes guard. Narrow ok. Old.

### G11-S19 Finance Users & Permissions
- **Where** admin_finance_saas.dart:1275. **Who** finance admin (:1281).
- **Content** Row: 'Finance Users & Permissions' + Spacer + 'Add Finance User'; help 'Step 1: add the person under Staff with department "Accounts Department" (they sign up at /admin with their own password). Step 2: assign their permissions here. Accounts-dept staff without a record here get full access until configured.'; list: email, '<role> — full authority in Accounts & Finance' or '<role> · n/14 permissions', '· DISABLED'. Row tap opens S20. No remove action.
- **Loading/Error** none (`.value ?? const []`). **Empty** 'No finance sub-users configured yet.'. **Narrow** header Row overflows at 390px — breaks. Old.

### G11-S20 Add Finance User / <email>
- **Where** admin_finance_saas.dart:1382. New user: dropdown 'Accounts & Finance staff member' (emails) or field 'Staff email (add them under Staff first, department "Accounts & Finance")'; 'Role' (Finance Manager, Accounts Admin, Accountant, Posting User, View Only, Custom); admin note; switch 'Account enabled'; 'PERMISSIONS' checklist of 14 (e.g. 'View dashboard, ledgers & vouchers', 'Create vouchers & entries', 'Approve postings', 'Void entries', 'Manage finance sub-users'). 'Cancel' / 'Save' (saveDoc financeUsers, 'Finance user saved.'). Empty email → silent. Old.

### G11-S21 Account Statements
- **Where** finance_statement.dart:23 (`PartyStatementsScreen` → `StatementBody`). **Who** `_accountsDept`; 'Import Visa Entries' needs 'post'; export/PDF need 'export'.
- **Content** title 'Account Statements'; header Row: 'Import Visa Entries', icon 'Export CSV', 'PDF in new tab', 'Download statement'; controls Wrap: segments 'Customers' / 'B2B Agents', party dropdown 'Select customer…', date-range button '<d MMM yy> › <d MMM yy>' (default: first of the month two months back to today), chip 'Visas only' (on by default), info hint. Summary chips 'OPENING', 'INVOICED', 'RECEIVED'/'PAID', 'CLOSING'. Line list: date, voucher label, 'ref · details', debit, credit (green), balance — no column headings.
- **Loading** skeleton until finTxns arrives (:108); parties stream unguarded. **Empty** 'Select a party to build their visa statement.'; 'No visa vouchers for <name> in this period.'. **Error** AsyncSection explained.
- **Narrow** header Row of four controls overflows; line rows need 434px + details — breaks. Old.

### G11-S22 Statement — <party name> (dialog)
- **Where** finance_statement.dart:37. **Reached from** icon 'Account statement (PDF)' on Customers/Vendors rows (admin_finance.dart:1666). Same body locked to one party (no segments or picker). Dialog max 960×680, inset 24, **no close button**. For a vendor the chips still say 'INVOICED'. Breaks at 390px as S21. Old.

### G11-S23 Import Visa Entries (bulk)
- **Where** finance_statement.dart:481. Text 'CSV columns, in this order: Date (dd/mm/yyyy) · Party (existing customer/agent name) · Passenger · Passport No · Visa Type · Ref (optional) · Amount (PKR)…'. 'Cancel', 'Download template' (sample row uses the agent 'Al Noor Travels'), 'Choose CSV'. After choosing, seeds default accounts and posts every valid row as a Sale voucher immediately — no preview, no confirm, no progress. Duplicate refs skipped. Old.

### G11-S24 Import finished — <summary>
- **Where** finance_statement.dart:639. Without errors: 'All entries are live in the ledger and the visa statements.' or 'Entries are posted as PENDING — a finance admin must approve them before they count.'; with errors: only the red per-row list ('Row n: invalid date…', 'party "…" not found — create the customer/agent first', 'invalid amount', 'save failed (…)'), and the PENDING note is dropped. 'Done'. Old.

### G11-S25 Compound Journal Entry
- **Where** admin_journal.dart:33. **Who** `_accountsDept` then 'journal' or 'post' (:155).
- **Content** 'Compound Journal Entry', subtitle about the 'Journal Clearing account'; 'Narration / description', date button; per line: 'Debit'/'Credit' segments, 'Account' dropdown ('<name> (<type>)'), 'Amount (PKR)', remove X (tooltip 'Remove line', only with >2 lines); 'Add line'; footer 'Debits: PKR …', 'Credits: PKR …', badge 'BALANCED' / 'OUT BY PKR …', 'Post journal' (disabled until balanced) or a 22px spinner while saving.
- **Validation** live via the badge, but a missing account shows 'OUT BY PKR 0'. **Error** snackbar 'Posting needs finance posting rights — ask your Accounts Admin (Finance Users).' or 'Journal failed — nothing was posted: <raw>'. **Loading** accounts unguarded. **Narrow** ok (Wrap; 280px dropdown fits). Narration optional. No draft kept when leaving the section. Old.

### G11-S26 Journal <ref> posted
- **Where** admin_journal.dart:174. Check icon, 'Journal JV-… posted', '<n> lines · PKR … balanced', 'New journal entry'. No link to view or print the voucher. Old.

### G11-S27 Journal posting is restricted
- **Where** admin_journal.dart:155. 'Journal posting is restricted', 'Ask your Accounts Admin for the "journal" permission in Finance Users.' Old.

### G11-S28 Bank Reconciliation
- **Where** admin_reconcile.dart:20. **Who** `_accountsDept`; no finance-permission check in the screen.
- **Content** 'Bank Reconciliation', 'Tick every entry that appears on the bank statement. You are reconciled when the difference reads zero.'; 'Cash / bank account' dropdown; 'Statement closing balance (PKR)'; chips 'BOOK BALANCE', 'CLEARED BALANCE', 'DIFFERENCE' (absolute value, red unless zero), 'RECONCILED' badge (only when difference 0 and statement ≠ 0); list of approved, non-voided entries newest first: checkbox, '<date> · <voucher> · <ref>', description, '+PKR …' green / '−PKR …' red.
- **Actions** tick/untick → saveDoc finTxns reconciled (no error handling, no feedback).
- **Loading/Error** none. **Empty** 'Pick a cash or bank account to begin.' / 'No entries on this account yet.'. **Narrow** ok (Wrap, ListTiles). Old.

### G11-S29 Statement period (date range picker) [added on verification]
- **Where** finance_statement.dart:323 (`showDateRangePicker`). **Reached from** the date button '<d MMM yy> › <d MMM yy>' in the statement controls (both S21 and S22). Material full-screen range picker, 1 Jan 2020 to tomorrow; initial range only when one was picked before (default period is not pre-selected in the picker). Narrow ok (Material). Material defaults, not console styling.

### G11-S30 Journal date (date picker) [added on verification]
- **Where** admin_journal.dart:222 (`showDatePicker`). **Reached from** the date button '<d MMM yyyy>' on Compound Journal Entry. Range 1 Jan 2023 … today + 30 days. Narrow ok. Material defaults.

## UX problems

| ID | Sev | Category | Screen | Where | Quote | What staff experience | Fix |
|---|---|---|---|---|---|---|---|
| G11-P1 | blocker | form-validation | S13 | admin_finance_saas.dart:780 | `double.tryParse(_tax.text.trim()) ?? 0` | A mistyped Tax % / Discount % saves 0 to live pricing with 'Saved — live now.' | Inline numeric validation 0–100; Save disabled until valid. |
| G11-P2 | major | error-state | S28 | admin_reconcile.dart:168 | `onChanged: (v) => ref` | A refused tick appears, then silently disappears; nothing says why. (severity corrected: was blocker — the tick visibly reverts and the difference does not move) | Guarded write per tick with saving/failed state on the row. |
| G11-P3 | major | status-clarity | S28 | admin_reconcile.dart:135 | `_rs(diff.abs())` | Difference has no sign; can't tell which side is higher. | Signed difference in words. |
| G11-P4 | major | form-validation | S28 | admin_reconcile.dart:74 | `replaceAll(RegExp(r'[^0-9-]'), '')` | '1,250,000.50' becomes 125,000,050. | Shared money parser; show parsed value. |
| G11-P5 | major | error-state | S28 | admin_reconcile.dart:43 | `ref.watch(finAccountsProvider).value ?? const []` | Loading/failure looks like "no accounts". | Shared skeleton and error state. |
| G11-P6 | major | error-state | S11 | admin_finance_saas.dart:281 | `ref.watch(adminPackagesProvider).value ?? const []` | 'No packages or rates found.' / 'no cost set' while loading or refused. | Skeleton + explained error. |
| G11-P7 | major | status-clarity | S11 | admin_finance_saas.dart:327 | `totalSell += i.sellPkr;` | Header margin counts uncosted items as pure profit. | Summarise costed items only; show uncosted count. |
| G11-P8 | major | navigation-dead-end | S10 | admin_finance_saas.dart:39 | 'Accounts Admin only' | Accounts Admin sees Tax & Charges / Document Branding in the sidebar and is told to ask the Accounts Admin. | Hide what cannot be opened, or name the real requirement. |
| G11-P9 | major | consistency | S1 | admin_invoices.dart:220 | 'Search number / name / phone…' | Two search boxes, three export buttons. | One search, one Export menu. |
| G11-P10 | major | hierarchy | S1 | admin_invoices.dart:288 | tooltip: 'Delete', | Everyone sees Delete; non-owners fail after confirming. | Super Admin only (update b2cspeed guard with it). |
| G11-P11 | major | status-clarity | S1 | admin_invoices.dart:151 | `.fold(0, (s, d) => s + (d.balancePkr > 0 ? …` | KPIs are company-wide and ignore filters while the list is scoped. | KPIs from the same rows as the table. |
| G11-P12 | major | status-clarity | S1 | admin_invoices.dart:205 | 'within the loaded window' | Outstanding silently covers only the newest 250 docs. | Label scope on every tile or total server-side. |
| G11-P13 | major | form-validation | S8 | admin_invoices.dart:1170 | `if (name.text.trim().isEmpty \|\| parsedItems.isEmpty) {` | 'Save invoice' does nothing with no message. | Inline errors and scroll to them. |
| G11-P14 | major | feedback | S8 | admin_invoices.dart:1095 | 'Discount %' | No live Total/Balance while typing. | Live totals panel. |
| G11-P15 | major | responsive | S8 | admin_invoices.dart:1056 | width: 62, | Item description ~16px wide on a phone. | Stack item lines; 2-column adjustments. |
| G11-P16 | major | hierarchy | S4 | admin_invoices.dart:703 | 'Mark paid › receipt' | Only full payment; part payment hidden in Edit. | 'Record payment' with amount (backend path to decide). |
| G11-P17 | major | label-jargon | S6 | admin_invoices.dart:767 | confirmLabel: 'Cancel invoice' | 'Cancel' and 'Cancel invoice' side by side. | 'Keep invoice' / 'Void invoice'. |
| G11-P18 | major | error-state | S7 | admin_invoices.dart:790 | `await repo.deleteInvoiceDoc(doc);` | Detail Delete fails or succeeds silently. (severity corrected: was blocker — on failure the document visibly stays) | One guarded delete path with result message. |
| G11-P19 | minor | error-state | S4 | admin_invoices.dart:572 | `return const SizedBox.shrink();` | Blank dimmed dialog with no close when someone else deletes the open document; tapping the dim closes it. (severity corrected: was major; the dialog opens only from loaded rows, so the 'still loading / outside window' cases cannot occur) | Loading then 'no longer available' + Close. |
| G11-P20 | minor | label-jargon | S1 | admin_invoices.dart:241 | `v == 'all' ? 'Any' : v` | Raw 'unpaid', 'partial' in Status filter. | Human labels. |
| G11-P21 | minor | label-jargon | S1 | admin_invoices.dart:249 | 'B2C — Customers' | B2C/B2B jargon. | Hide or rename. |
| G11-P22 | minor | consistency | S1 | admin_invoices.dart:500 | `'${d.totalPkr}'` | Unformatted money in table and peek. | Shared rupee formatter. |
| G11-P23 | minor | label-jargon | S8 | admin_invoices.dart:1111 | 'Margin / charges' | Internal word on a customer document. | 'Service charges'. |
| G11-P24 | minor | destructive-confirm | S8 | admin_invoices.dart:1158 | 'Cancel' | Typed invoice discarded with no warning or draft. | Discard guard + draft restore. |
| G11-P25 | minor | accessibility-contrast | S8 | admin_invoices.dart:1072 | IconButton( | Unnamed remove-line button. | Tooltip 'Remove line'. |
| G11-P26 | minor | feedback | S5 | admin_invoices.dart:832 | 'Payment received via' | Amount to be received never shown. | Show 'Receive Rs X from <customer>'. |
| G11-P27 | minor | consistency | S2 | admin_invoices.dart:368 | 'Keep it' | Two different delete confirms for one action. | One shared confirm. |
| G11-P28 | major | responsive | S21 | finance_statement.dart:183 | Row( | Four header actions overflow on a phone. | Wrap / overflow menu. |
| G11-P29 | major | responsive | S21 | finance_statement.dart:403 | width: 64, | Fixed 434px line rows overflow at 390px. | Cards on phone. |
| G11-P30 | major | hierarchy | S21 | finance_statement.dart:400 | child: Row( | No column headings for debit/credit/balance. | Header row. |
| G11-P31 | minor | status-clarity | S21 | finance_statement.dart:69 | `bool _visasOnly = true;` | Non-visa customers show 'No visa vouchers…'. (severity corrected: was major — owner directive; the selected 'Visas only' chip, its hint and the PDF scope label say so) | Visible labelled scope; default by owner. |
| G11-P32 | major | destructive-confirm | S23 | finance_statement.dart:536 | `final rows = await pickCsvRows();` | CSV posts to ledger with no preview/confirm. | Preview then 'Post <n> vouchers'. |
| G11-P33 | major | perceived-performance | S23 | finance_statement.dart:572 | `for (var i = start; …` | Long import with no progress. | Progress bar, disable re-run. |
| G11-P34 | major | navigation-dead-end | S22 | finance_statement.dart:41 | `insetPadding: const EdgeInsets.all(24),` | No close button. | Close control / page with Back. |
| G11-P35 | minor | consistency | S21 | finance_statement.dart:201 | tooltip: 'Export CSV', | Says CSV, produces .xlsx. | 'Export to Excel'. |
| G11-P36 | minor | label-jargon | S21 | finance_statement.dart:293 | Text('B2B Agents') | B2B segment in a B2C business. | Behind 'Show old agent accounts'. |
| G11-P37 | major | status-clarity | S25 | admin_journal.dart:336 | 'OUT BY …' | 'OUT BY PKR 0' with Post disabled when an account is missing. | Name the blocker. |
| G11-P38 | major | error-state | S25 | admin_journal.dart:170 | `ref.watch(finAccountsProvider).value ?? const []` | Empty account dropdowns while loading/failed. | Shared states. |
| G11-P39 | minor | label-jargon | S25 | admin_journal.dart:207 | 'Lines settle through the system Journal…' | Internal mechanism in subtitle. | Plain subtitle. |
| G11-P40 | minor | perceived-performance | S25 | admin_journal.dart:343 | if (_saving) | Bare spinner; form editable while posting. | 'Posting…' button, lock lines. |
| G11-P41 | major | responsive | S19 | admin_finance_saas.dart:1293 | Text('Finance Users & Permissions'… | Header Row overflows at 390px. | Shared wrapping page header. |
| G11-P42 | major | status-clarity | S20 | admin_finance_saas.dart:1453 | 'Account enabled' | 'DISABLED' is not enforced; permissions stay. | Enforce or remove (business). |
| G11-P43 | major | error-state | S19 | admin_finance_saas.dart:1282 | `financeUsersProvider).value ?? const []` | 'No finance sub-users configured yet.' while loading/refused. | Shared states. |
| G11-P44 | minor | label-jargon | S19 | admin_finance_saas.dart:1303 | 'Step 1: add the person under Staff…' | Wrong department and section names, '/admin'. | Real names; link to User Management. |
| G11-P45 | minor | form-validation | S20 | admin_finance_saas.dart:1487 | `if (e.isEmpty) return;` | Save with no staff does nothing. | Inline error. |
| G11-P46 | minor | label-jargon | S20 | admin_finance_saas.dart:1373 | `role == 'financeManager' \|\| role == 'accountsAdmin'` | Two roles, identical rights. | Describe or merge. |
| G11-P47 | major | consistency | S13 | admin_finance_saas.dart:804 | `Text(_saving ? 'Saving…' : 'Save')` | Some edits wait for Save, charges go live instantly. | One save model. |
| G11-P48 | minor | error-state | S13 | admin_finance_saas.dart:797 | `Text('Nothing was saved: $e')` | Raw exception text. | Plain-language errors. |
| G11-P49 | minor | form-validation | S14 | admin_finance_saas.dart:845 | `if (name.text.trim().isEmpty) return;` | Silent no-op; bad % saved as 0. | Inline validation. |
| G11-P50 | minor | label-jargon | S16 | admin_finance_saas.dart:1225 | `${e.key}` | Department codes shown. | Display names. |
| G11-P51 | minor | consistency | S9 | admin_finance_saas.dart:184 | Text('Posting Center', style: AppType.h3()) | Four different page-title styles in the group. | Shared page header. |
| G11-P52 | minor | label-jargon | S9 | admin_finance_saas.dart:65 | `if (!perms.can('post')) return const _AdminOnly();` | Missing posting right reported as 'Accounts Admin only'. | Name the permission. |
| G11-P53 | minor | responsive | S11 | admin_finance_saas.dart:400 | trailing: Row( | Item names squeezed on a phone. | Stack figures under the name. |
| G11-P54 | minor | form-validation | S12 | admin_finance_saas.dart:592 | `amountPkr: int.tryParse(amount.text` | Bad cost saved as 0. | Inline validation. |
| G11-P55 | minor | accessibility-contrast | S13 | admin_finance_saas.dart:733 | IconButton( | Edit/delete charge and costing X unnamed (also :560, :739). | Tooltips. |
| G11-P56 | minor | status-clarity | S28 | admin_reconcile.dart:138 | `if (diff == 0 && statement != 0)` | Zero-balance account never shows RECONCILED. | Show when a balance was entered. |
| G11-P57 | minor | other | S28 | admin_reconcile.dart:54 | `// Ledger rows touching this account, newest first.` | All history, no statement date. | Statement date + 'Hide reconciled'. |
| G11-P59 | minor | feedback | S18 | admin_finance_saas.dart:1063 | 'Saved — applies to all new ' | Long form, no unsaved-changes guard. | Sticky save bar + guard. |
| G11-P60 | major | status-clarity | S13 | admin_finance_saas.dart:750 | 'will stop being applied to ' | [added on verification] 'CUSTOM CHARGES' are saved but no code reads them; the page and remove confirm promise an invoice effect. | Label 'not applied anywhere yet' or hide until the owner decides. |
| G11-P61 | blocker | form-validation | S8 | admin_invoices.dart:1167 | `unitPkr: int.tryParse(row.$3.text) ?? 0,` | [added on verification] '85,000' in 'Price PKR' (or '50,000' in 'Paid amount (advance)', :1174) is saved and posted as 0, with the green 'saved and posted to the ledger'. | Money input that accepts commas, shows the parsed value, blocks Save when unreadable. |
| G11-P62 | major | status-clarity | S20 | finance_models.dart:493 | `('costingView', 'View backend costing'),` | [added on verification] 7 of 14 checklist permissions are enforced nowhere ('View dashboard…', 'Create invoices & receipts', 'View reports', 'Manage chart of accounts', 'View backend costing', 'Edit entries', 'Manage finance sub-users'). | Show only enforced permissions or mark the rest. |
| G11-P63 | minor | empty-state | S1 | admin_invoices.dart:296 | `emptyTitle: 'No documents yet',` | [added on verification] Filters that match nothing show 'No documents yet' / 'Create your first invoice…'. | 'No invoices match these filters' + 'Clear filters'. |
| G11-P64 | major | status-clarity | S26 | admin_journal.dart:180 | `Text('Journal $_savedRef posted',` | [added on verification] A pending (unapproved) journal is announced as 'posted … balanced' with a green tick. | Say 'sent for approval' when not approved. |
| G11-P65 | minor | form-validation | S12 | admin_finance_saas.dart:588 | `(int.tryParse(amount.text.trim()) ?? 0) != 0)` | [added on verification] An amount-only cost line typed '12,500' is in the dialog total but dropped on save. | One parser for display and save. |
| G11-P66 | minor | status-clarity | S24 | finance_statement.dart:645 | 'Entries are posted as PENDING — a finance ' | [added on verification] With any row error, the posted/pending sentence is replaced by the error list. | Always show the status line. |

(The JSON file carries the full "experience" sentence for each; IDs and order match.)

## Business-logic flags (not UX fixes)

1. admin_invoices.dart:38 — invoice numbers from `docNumber('MF-INV')` (seconds-of-day + random digit; 'MF-INV-B2B' historically). Not sequential, but a hard constraint.
2. admin_invoices.dart:147 — KPI tiles sum all loaded documents, not the department-scoped list: company-wide totals visible to department staff. Owner decision.
3. admin_invoices.dart:117 — department scoping is a client filter on a stream that already holds every department's documents.
4. admin_invoices.dart:1191 — editing a 'paid' invoice keeps 'paid' even if 'Paid amount (advance)' is lowered.
5. admin_invoices.dart:1198 — `createdBy` is overwritten by whoever edits.
6. admin_invoices.dart:357 — deleting a RECEIPT removes its receipt voucher but leaves the invoice PAID; ledger and document disagree.
7. admin_invoices.dart:606 — missing createdAt displayed as today.
8. admin_invoices.dart:713 — mark paid posts only the remainder but the receipt document (RCP number from INV, admin_providers.dart:1780) records the full total; pinned by test/invoice_ledger_test.dart.
9. admin_invoices.dart:1204 — a fully paid-up-front invoice becomes 'paid' without a receipt document; two routes to PAID.
10. admin_invoices.dart:758 — cancel refunds the whole paid amount, dated today; no partial refund/credit note.
11. admin_finance_saas.dart:327 — costing summary margin includes uncosted sell prices.
12. admin_finance_saas.dart:1306 / admin_providers.dart:120 — accounts staff with no financeUsers record (or while the list loads) are treated as finance admin (documented "first-hire bridge" in firestore.rules:661).
13. admin_finance_saas.dart:1453 — 'Account enabled' is stored but never enforced (FinanceUser.can, firestore.rules isFinanceAdmin/canApprovePosting).
14. admin_finance_saas.dart:750 — custom charges (settings/pricing.charges) are read by no code in lib/: the invoice editor never reads settings/pricing, and the booking calculator reads only taxPct/discountPct (booking_screen.dart:328-332). The page ('available for invoices') and the remove confirm ('new invoices immediately') promise an effect that does not exist. (corrected on verification: the auditor said charges affect the booking calculator; they do not)
15. admin_finance_saas.dart:658 — Tax & Charges / Document Branding owner-only (matches rules for /settings) while the sidebar shows them to Accounts.
16. admin_finance_saas.dart:1373 — 'Finance Manager' and 'Accounts Admin' are the same authority.
17. finance_statement.dart:69 — 'Visas only' default per owner directive.
18. finance_statement.dart:86 — settlement vouchers with no department stay in visa scope.
19. finance_statement.dart:619 — imported vouchers approved only if the importer can approve.
20. finance_statement.dart:73 — negative balances in parentheses.
21. admin_journal.dart:107 — journal vouchers carry no createdBy; approvers cannot see who posted a pending journal.
22. admin_journal.dart:226 — journal dates limited to 2023-01-01 … today + 30 days.
23. admin_reconcile.dart:47 — only approved, non-voided vouchers are reconcilable.
24. admin_content_cms.dart:792 — Tax % and Discount % are editable in two places: Tax & Charges (Super Admin) and Website Content › 'Pricing' tab. [added on verification]
25. finance_models.dart:483 — 7 of 14 finance permissions ('view', 'invoice', 'reports', 'coa', 'costingView', 'edit', 'users') are checked by no `can('<key>')` in lib/ and no rule; Service Costing needs 'costing' (admin_finance_saas.dart:279), Finance Users needs full admin (:1281). [added on verification]

## Must-keep behaviours found here

- **List KPI strip** — Invoices & Receipts 'Outstanding', 'Collected (receipts)', 'Invoices' (admin_invoices.dart:192).
- **Per-row actions** — row Open (admin_invoices.dart:282), quick-view peek (:286), 'Delete' (:288); in the document: 'Print / download PDF' (:658), Excel export (:664), 'Edit' (:684), 'Mark paid › receipt' (:703), 'Cancel invoice' (:743). There is no per-row WhatsApp or Duplicate here today.
- **PDF builds (designs must not change)** — `printInvoicePdf` (admin_invoices.dart:660, :727), statement `openPartyStatementPdfInTab` / `downloadPartyStatementPdf` (finance_statement.dart:243, :260). Document Branding writes the wording those PDFs and the server-rendered quotation read (admin_finance_saas.dart:1045) — keep every settings/docs key.
- **Pinned by tests/guards**
  - tool/rules/b2cspeed.test.mjs:270-274 — `_newDocument` goes straight to `showInvoiceEditor(context, ref, partyType: 'b2c')`; `'B2B — Travel Agent' : 'B2C — Customer'` still rendered.
  - tool/rules/b2cspeed.test.mjs:327-343 — row button `tooltip: 'Delete'` + `_confirmDeleteDoc(context, d)`; texts 'receivables and revenue go back', 'its receipt is a separate', 'needs the Super Admin account', 'you are signed in as $who'; no 'B2B agent billing'.
  - tool/rules/partymatch.test.mjs:130-136 — exactly six `showVoucherDialog(…VoucherType.sale…)` tiles, each with `partyType: 'customer'`.
  - test/invoice_table_test.dart — `invoiceColumns()` ids, sort keys, balancePkr, receipt label.
  - test/invoice_ledger_test.dart — 'Mark paid' visibility rules and remainder-only posting.
- Invoice number minted once per editor + double-submit guard (admin_invoices.dart:866, :915); save snackbar distinguishing posted / not posted (:1222); 'Load older' window (:312).
- Tax repair dry-run → confirm flow (admin_finance_saas.dart:1115-1170).
- Statement aging as of period end (finance_statement.dart:173); visa import dedupe and stable refs (:613, :625).
- Compound journal single WriteBatch and balance rule (admin_journal.dart:103); approval by poster's own right (:101).
- Reconciliation ticks persisted per voucher (admin_reconcile.dart:168).
- 'Cancel invoice' offered only with the finance 'void' right, matching the finTxns update rule (admin_invoices.dart:739). [added on verification]
- Not present in these files: autosave drafts, popup-guided quotation creation, validity indicator, voucher picker, Urdu/English print gate, PDF theme selection.

## Backend contract touched

No `POST /admin/gateway` action and no HTTP endpoint is called from these five files.

| Kind | Name | Where |
|---|---|---|
| firestore-read | invoices (invoicesProvider, createdAt desc, limit 250+) | admin_invoices.dart:109 |
| firestore-read | staff self | admin_invoices.dart:108 |
| firestore-write | deleteInvoiceDoc — batch delete AUTO finTxns by refNo range + invoices/<id>; activity | admin_invoices.dart:382 |
| auth | FirebaseAuth currentUser email | admin_invoices.dart:391 |
| firestore-read | settings payment + settings/docs | admin_invoices.dart:576 |
| firestore-write | markInvoicePaid — finTxns receipt, invoices/<RCP>, invoices/<id>, activity, notification | admin_invoices.dart:713 |
| firestore-write | cancelInvoiceDoc — refund voucher, void AUTO finTxns, status cancelled | admin_invoices.dart:771 |
| firestore-read | financeUsers via finPermsProvider | admin_invoices.dart:739 |
| firestore-read | parties | admin_invoices.dart:939 |
| firestore-write | saveInvoice — invoices add/set, finTxns ledger, ledgerPending flag, notification | admin_invoices.dart:1212 |
| other | showVoucherDialog presets (write in admin_finance.dart) | admin_finance_saas.dart:75 |
| firestore-read | packages, rateOptions, serviceCosts | admin_finance_saas.dart:281 |
| firestore-write | serviceCosts/<type>_<id> | admin_finance_saas.dart:600 |
| firestore-read | settings/pricing | admin_finance_saas.dart:663 |
| firestore-write | settings/pricing charges | admin_finance_saas.dart:759, :859 |
| firestore-write | settings/pricing taxPct, discountPct | admin_finance_saas.dart:778 |
| firestore-read | planTaxSplitMigration (all invoices + finTxns) | admin_finance_saas.dart:1123 |
| firestore-write | applyTaxSplitMigration (finTxns re-post + -TAX) | admin_finance_saas.dart:1152 |
| firestore-read / write | settings/docs | admin_finance_saas.dart:928 / :1045 |
| firestore-read | financeUsers, staff | admin_finance_saas.dart:1282 |
| firestore-write | financeUsers/<email> | admin_finance_saas.dart:1490 |
| firestore-read | finTxns, parties | finance_statement.dart:107 |
| firestore-write | seedDefaultAccounts (finAccounts) | finance_statement.dart:569 |
| firestore-read | ledgerRefExists (finTxns refNo + voucher) | finance_statement.dart:625 |
| firestore-write | finTxns visa Sale per CSV row | finance_statement.dart:629 |
| firestore-write | finAccounts 'Journal Clearing' | admin_journal.dart:71 |
| firestore-write | finTxns WriteBatch (journal lines) | admin_journal.dart:106 |
| firestore-write | activity (logChange) | admin_journal.dart:120 |
| firestore-read | finAccounts, finTxns | admin_reconcile.dart:43 |
| firestore-write | finTxns/<id> reconciled | admin_reconcile.dart:170 |

## Design-system usage (numbers from grep over YOUR files only; show the commands)

Command (run in lib/features/admin):
```
F="admin_invoices.dart admin_finance_saas.dart finance_statement.dart admin_journal.dart admin_reconcile.dart"
for p in 'Color(0x' '\bColors\.[a-z]' 'cc\.' 'AdminColors\.' 'fontSize:' 'TextStyle(' 'AppType\.' 'GoogleFonts\.' \
  'ElevatedButton' 'FilledButton' 'OutlinedButton' 'TextButton' 'IconButton(' 'SnackBar(' 'AlertDialog(' \
  'CircularProgressIndicator' 'LinearProgressIndicator' 'Skeleton\|Shimmer'; do grep -c "$p" $F; done
```

| Pattern | invoices | finance_saas | statement | journal | reconcile | total |
|---|---|---|---|---|---|---|
| raw `Color(0x…)` | 0 | 0 | 0 | 2 | 1 | 3 |
| `Colors.<name>` | 0 | 0 | 0 | 0 | 0 | 0 |
| `cc.` (older palette) | 19 | 24 | 12 | 10 | 9 | 74 |
| `AdminColors.` (new) | 0 | 0 | 0 | 0 | 0 | 0 |
| `fontSize:` literals | 2 | 14 | 8 | 7 | 8 | 39 |
| `TextStyle(` | 3 | 0 | 0 | 0 | 0 | 3 |
| `AppType.` | 11 | 48 | 14 | 10 | 10 | 93 |
| `GoogleFonts.` | 0 | 0 | 0 | 0 | 0 | 0 |
| ElevatedButton | 0 | 0 | 0 | 0 | 0 | 0 |
| FilledButton (incl. .icon/.tonalIcon) | 5 | 7 | 4 | 4 | 0 | 20 |
| OutlinedButton | 3 | 3 | 2 | 1 | 0 | 9 |
| TextButton | 6 | 3 | 2 | 1 | 0 | 12 |
| IconButton( | 5 | 3 | 1 | 1 | 0 | 10 |
| IconButton without tooltip | 1 (:1072) | 3 (:560, :733, :739) | 0 | 0 | 0 | 4 |
| SnackBar( | 5 | 8 lines (4 snackbars) | 0 | 1 | 0 | — |
| AlertDialog( / SimpleDialog( | 3 / 1 | 3 | 2 | 0 | 0 | 8 / 1 |
| CircularProgressIndicator | 0 | 0 | 0 | 1 | 0 | 1 |
| LinearProgressIndicator | 0 | 0 | 0 | 0 | 0 | 0 |
| skeleton widgets | 0 direct (AsyncSection's skeleton in S1, S21) | 0 | — | 0 | 0 | — |

Shared components used: AsyncSection (2), SectionToolbar (1), StatCard (3), StatusPill (4), DetailRow (20), AppTable (1), FilterDropdown, ToolbarSearch, confirmDialog (4), runGuarded (5), dialogWidth (7), InfoHint (1). Never used: EmptyState, any widget from lib/features/admin/design or the new dashboard/quotation components. AppSpace 119, AppRadius 8, AppColors 1 (`AppColors.inkGradient`).

## Redesign recommendations

**Pattern A — list page with KPI strip (S1, S11, S19).** Shared page header (title, one primary button right, wraps on phone), KPI strip computed from the same rows as the table, one search, one filter bar, one Export menu, AppTable on desktop and stacked cards under ~600px. Designed loading (skeleton), empty and error from AsyncSection for every stream, not `.value ?? []`. Invoices keeps 'New invoice', window 'Load older', peek, per-row Open / Delete (Delete owner-only; update the b2cspeed guard in the same change). Service Costing becomes a real table with an 'Uncosted' filter and a correct margin summary. Finance Users gets status column and the two-step help as a collapsible note.

**Pattern B — document detail (S4 with S5–S7).** Header: number, status, customer, total/balance. One primary action: 'Record payment' (today's markInvoicePaid for the full balance; part payments need a backend decision). Secondary in a menu: Print / PDF, Excel, Edit. Danger zone: 'Void invoice' (cancelInvoiceDoc) and 'Delete' (owner only) using one shared destructive confirm whose buttons read 'Keep invoice' / 'Void invoice'. A visible loading and 'not available' state. Same calls.

**Pattern C — record form (S8, S12, S14, S20, S25).** Sheet/page form with sections, required markers, inline validation on blur and submit, a live totals footer (invoice: Subtotal…Balance; costing: total cost and margin; journal: Debits/Credits with the reason Post is disabled), sticky primary button with 'Saving…', discard guard and a restorable draft (as quotations do). Line editors stack on phone. Journal lines as a table with Debit and Credit columns instead of a toggle. Same saveInvoice, saveDoc, WriteBatch calls; invoice number still minted once per form.

**Pattern D — settings page (S13, S18, with S16 as a maintenance card).** Cards of fields with one save model (sticky save bar showing 'Unsaved changes'), numeric validation for percentages, plain-language errors, unsaved-changes guard. Hide owner-only pages from Accounts users or show a specific no-access state. Keep the tax-repair dry-run/confirm flow; show department names.

**Pattern E — report with export (S21, S22, with S23/S24 as an import wizard).** Filter bar (party, period, scope shown as 'All services / Visas only'), KPI strip (Opening, Invoiced, Received, Closing), table with headings on desktop and cards on phone, 'Download statement' as the single primary and 'Open PDF', 'Export to Excel' in a menu; S22 opens as a page or sheet with a close control. Import becomes upload → preview (posts / duplicates / errors) → 'Post n vouchers' with progress → result. Same statement math, PDF functions and dedupe.

**Pattern F — reconciliation workspace (S28).** Header with account, statement date, closing balance (validated money input) and a signed difference ('Bank is PKR 12,000 higher'), a 'Reconciled' state that works for zero balances, entries table with date range and 'Hide reconciled', per-row saving/failed indicator. Same saveDoc('finTxns', reconciled).

**Pattern G — launcher and no-access (S9, S10, S27).** Posting Center keeps its grouped tiles (six customer-scoped sale tiles pinned by partymatch test) in the shared card style. One shared no-access state names the permission or role missing and who grants it.

All screens move from the older console system to the new tokens; no backend call, number format, money rule or PDF design changes.

## Refuted on verification

- **G11-P58** (raw colour literals for the BALANCED / OUT BY / RECONCILED badges, admin_journal.dart:329, admin_reconcile.dart:143) — a code-style observation, not something staff trip over: the badges render the intended pale green/red. The 3 literals stay counted in the design-system section.
