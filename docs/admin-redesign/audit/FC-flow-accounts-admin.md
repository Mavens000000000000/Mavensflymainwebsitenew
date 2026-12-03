# FC: Accounts and Admin flows, end to end (as staff experience them)

Scope: every line of admin_invoices, admin_finance, admin_finance_saas, finance_statement, admin_journal, admin_reconcile, booking_costing, booking_reports, booking_reports_panel, admin_screen, admin_staff, admin_settings, admin_notify_matrix, admin_whatsapp_templates, admin_wa_vendor_templates, admin_twilio, admin_email_ai, admin_sheets, admin_logs and admin_delivery, plus the section table in admin_dashboard and the repo methods these screens call. Read-only; 2026-12-03.

## Summary for synthesis

1. Accounts is 16 sidebar entries in the ACCOUNTING group (admin_dashboard.dart:167-224) plus "Invoices & Receipts" in OPERATIONS. Staff think in four jobs: billing, collecting, paying and closing the month. The redesign should group by those four jobs, not by today's 17 screens.
2. Money gets into the books through many routes that never cross-check each other. A sale can be posted 6 ways: the invoice's own posting, the invoice's advance payment, File Costing "From Booking", Vouchers "Sale Invoice", the six "<Dept> Sale" tiles in Posting Center, and the visa CSV import. A receipt can be posted 3 ways. Each route only stops its own duplicates; nothing stops the same sale coming in through two routes (A3). The redesign needs one route per job, and every sale must point at an invoice.
3. BLOCKER: every invoice raised outside Accounts is saved but NOT posted to the ledger, because only the Accounts department can write ledger entries (admin_providers.dart:1267-1271). The staff member is told "ask Accounts to post it", but no screen lists these invoices or can post them: the `ledgerPending` flag is written and never read. Accounts then posts the sale by hand through another route, which is the realistic path to double revenue. The redesign needs a "Not in the books" view and a "Post to ledger" action on the invoice that calls the existing posting code (no new calculations).
4. Part payments cannot be recorded: "Mark paid › receipt" always takes the full balance (admin_providers.dart:1826). It is also shown to sales agents, for whom it always fails. A "Record payment" action (amount, method, account) is the most-needed accounts action.
5. Feedback is the weakest layer. Posting a voucher shows nothing, not even the new reference (admin_finance.dart:1473), and approving one is a single click with no message. 18 actions in this range give no message on success, on failure, or on both (list in C) (corrected on verification: was 15; the voucher save itself was missing from the list). Only two flows confirm properly: the success page after a journal entry, which shows the new reference (admin_journal.dart:174-194), and Marketing & Tracking, which reads the saved value back from the server (admin_settings.dart:786-806). Use those two as the pattern.
6. Separation of duties (one person posts, another approves) barely exists:
   - anyone with the approve right posts entries already approved;
   - there is no queue of entries waiting for approval;
   - a member of Accounts with no Finance Users record gets full finance rights by default (admin_providers.dart:104-123);
   - 7 of the 14 finance permissions are checked by no screen at all (A16) (corrected on verification: was "4 of the 14 finance permissions are not checked by the screens they name");
   - [added on verification] the "Account enabled" switch on a Finance Users record changes nothing: a disabled accountant keeps every right (A16).
7. Statements open with "Visas only" ON (finance_statement.dart:69), so a non-visa customer's statement shows their payments and none of their sales. Each customer row offers two different statements (A7), and vendors cannot be picked on the Statements screen (corrected on verification: was "vendors are missing from Statements"; a vendor row's statement icon opens the same generator, "Visas only" included, A8). Default to all departments, with one statement per party.
8. There are four profit figures (ledger P&L, File Costing, Booking CRM costing, Service Costing) and three places where costs are stored. None says which one matches the books (A10-A13). Label each, or merge them.
9. Bank reconciliation has no statement date, no finish step and keeps no record. "Difference" hides whether the bank is above or below the books (A6). Design a reconciliation session with a saved result.
10. Two owner-only screens, Tax & Charges and Document Branding, sit in the Accounting group. They lock out the Accounts Admin with a message telling them to ask the Accounts Admin (admin_finance_saas.dart:658-662, 923-927). Hide screens a role cannot use, and word every lock by its real requirement.
11. Adding a staff member takes two screens and two permission systems: 58 permission chips in 14 modules (User Management) plus 14 finance boxes (Finance Users). The password has to be copied and sent by hand. Re-creating a login that already exists shows a temporary password that does not work (admin_staff.dart:44-47). The redesign needs one "Add person" flow with role presets, the finance role chosen in the same flow for Accounts staff, and an invitation.
12. The sign-in gate gives wrong messages. A suspended person is told their account "hasn't been assigned a department yet" (admin_dashboard.dart:450-453). The forced password change can leave a person on the same screen with no message (admin_screen.dart:660-673).
13. Notifications are configured in too many places:
   - one WhatsApp event can be switched off in 3 places (Settings mute chips, the notification matrix, the template switch);
   - the CEO WhatsApp number can be edited in 2 places;
   - Settings saves some switches the moment they are toggled and others only when Save is pressed, on the same page;
   - each row of the notification matrix needs 462px plus its label (B3-B5).
   One control per event and one way of saving.
14. "Did it go out?" is answered in five places: System Logs (4 tabs), Procurement Desk › DELIVERY, the Vendor WA template coverage panel, the Twilio test and the Email test. The DELIVERY tab shows "nothing yet" while still loading or when access is denied, and sends people to the wrong "Vendors" screen (admin_delivery.dart:176-211, 195). One health page, with the status of each item first and a link to its source.
15. Connecting a Google Sheet takes three separate actions (connect, map columns, test) with nothing leading from one to the next (B9). Make it one guided sequence.
16. At least 10 rows in this range do not fit a 390px phone screen, including the voucher toolbar where approve and void live (C, phone list).
17. Patterns worth keeping and spreading:
   - the tax-split repair card: a dry run first, the consequence in plain words, a confirmation, then the result in place (admin_finance_saas.dart:1102-1266);
   - the voucher dialog's live currency check, which shows the conversion as you type (admin_finance.dart:1367-1380);
   - test results shown inside the card on the Twilio and Email setup screens (admin_twilio.dart:235-242);
   - inline validation on booking costs (booking_costing.dart:285-292);
   - System Logs telling loading, no access and empty apart (admin_logs.dart:199-205).
18. Hard constraints these screens touch (section E):
   - numbering: MF-INV, RCP, -ADV, -TAX, -REFUND, MF-VCH, MF-VCH-BK, MF-FILE, JV, MF-IMP;
   - the refund and tax posting rules, and the currency-conversion check;
   - gateway actions: testWhatsApp, testEmail, testWaTemplate, validateWaTemplate(s), previewWaVariables, createWaTemplates, syncLeadSheet;
   - the invoice, statement and voucher PDFs, and the nine Document Branding keys.
   print_language.dart is not used by any screen in this range.

Key numbers:
- Screens and routes: 17 accounts screens; 9 admin screens; 6 sale routes, 3 receipt routes, 2 journal tools.
- Problems: 7 blockers, 27 majors (corrected on verification: was 26; section C lists 27), 18 actions that give no message (corrected on verification: was 15). [added on verification] 4 more majors and 10 minors found on verification are marked in the sections below.
- Permissions and templates: 58 + 14 permissions; 20 WhatsApp templates; 36 notification events; 8 vendor template events.
- Duplication: 15 report cards; 4 profit figures; 5 places to check "did it go out".
- Hand-offs to make one click: 15 (section D).

---

## A1. Invoice (Invoices & Receipts)

Sidebar "Invoices & Receipts" (admin_dashboard.dart:148-150), gated `_perm('invoices.view')`, group OPERATIONS, NOT in the ACCOUNTING group. Screen `AdminInvoicesSection` (admin_invoices.dart:51), older console system (`cc`, AppSpace, AppType, admin_ui.dart, app_table.dart).

### Screen as seen
- Toolbar title "Invoices & Receipts", subtitle "Customer billing with payment tracking." (admin_invoices.dart:163-166). Actions "Excel", "PDF", primary "New Invoice" (169-184).
- KPI strip: "Outstanding", "Collected (receipts)", "Invoices" with caption "within the loaded window" when 250+ loaded (192-208).
- Filters: search "Search number / name / phone…" (221), "Type" All/Invoices/Receipts (225-233), "Status" Any/unpaid/partial/paid/cancelled shown as raw lower-case words (238-241), "Party" "B2C — Customers"/"B2B — Agents" (247-251).
- AppTable with its OWN second search box "Number, customer, phone…" (278): two search fields on one screen.
- Row action: only a trash icon "Delete" (288-294). Open = click row opens a detail dialog (282-285). [added on verification] A quick-view peek (`quickView: (context, d) => _invoicePeek(d)`, 286; built at 402-433) shows number, status pill, Total / Paid / Outstanding, department and up to six lines without opening the document. Empty state "No documents yet" / "Create your first invoice — receipts are issued automatically when payments are recorded." (296-299). "Load older (showing newest $window)" (311-312).

### Flow diagram

```
[Invoices & Receipts] --"New Invoice"--> [New B2C Invoice dialog]
      |                                        | "Save invoice"
      |                                        v
      |                         invoice doc written (always)
      |                         + ledger auto-post (may fail)
      |                         snackbar: "saved and posted" OR
      |                         "SAVED, but NOT posted ... ask Accounts"
      v
 click row --> [Invoice / Official Receipt detail dialog]
                 |-- "Mark paid › receipt" --> "Payment received via"
                 |        (Bank Transfer / Cash / Card)
                 |        --> receipt voucher + RCP document
                 |        --> dialog closes, receipt PDF opens (no snackbar)
                 |-- "Cancel invoice" (finance 'void' right) --> confirm
                 |        --> vouchers voided (+ refund voucher if paid)
                 |-- "Edit" --> same editor
                 |-- "Delete" (Super Admin only) --> confirm --> gone
```

### Steps

| # | Step | Screen and exact label (path:line) | What happens | Feedback | Where staff trip |
|---|---|---|---|---|---|
| 1 | Start invoice | "New Invoice" (admin_invoices.dart:183) | Opens editor straight to B2C (444-446) | Dialog title "New B2C Invoice", pill "b2c — customer" (922-927) | "B2C" is jargon; the pill is lower-case |
| 2 | Fill customer | "Customer name *", "Phone / WhatsApp", "Email", "Department", "Service / category" hint "Umrah package, Dubai visa…" (973-1031) | Free text; no link to the Customers ledger book for B2C (the "Pick from registered travel agents" picker exists only for B2B, 935-967) | none | A B2C customer typed here is matched to a ledger party later by `partyIdFor` (called at admin_providers.dart:1453, 1668, 1817): first by normalised phone, then by normalised name, and a new party is added only when neither matches (1080-1111). So a spelling difference creates a second party when the phone is blank or typed differently (see A7) (corrected on verification: was "(admin_providers.dart:1678, 1818); a spelling difference creates a second party") |
| 3 | Lines | "Item N description", "Qty", "Price PKR", "Add line" (1051-1085) | Lines with blank description silently dropped (1161-1169) | No running total shown in the editor at all | Staff cannot see the invoice total until after saving |
| 4 | Adjust | "Discount %", "Discount PKR", "Margin / charges", "Tax / fees" (1095-1120) | Four numeric boxes in one Row | none | "Margin / charges" is a staff-internal word on a customer document editor; four boxes in a Row cannot fit at 390px |
| 5 | Advance | "Paid amount (advance)" (1130) | Sets paidPkr; status becomes unpaid/partial/paid from it (1191-1208) | none | This is the ONLY way to record a part-payment: there is no "Record payment of X" action anywhere (Mark paid pays the full balance, see 8) |
| 6 | Save | "Save invoice" / "Saving…" (1240) | Number minted once per dialog (866); doc saved; then ledger auto-post (admin_providers.dart:1284-1313) | Green 3 s "Invoice X saved and posted to the ledger." or red 10 s "Invoice X SAVED, but NOT posted to the ledger. <reason>" (1216-1227); [added on verification] when the document itself does not save: red "Invoice not saved: <exception>" and the button re-arms (1229-1237); reason text e.g. "Your account can raise invoices but cannot post to the ledger — only the Accounts department can. The invoice is saved; ask Accounts to post it." (admin_providers.dart:1320-1322) | Empty name or no lines: button does nothing, no message (1170-1172). "ask Accounts to post it": there is no "Post to ledger" button anywhere for Accounts to press (the doc is only stamped `ledgerPending: true`, admin_providers.dart:1300-1303, and nothing on screen lists or shows that flag) |
| 7 | Open | row click (282-285) | Detail dialog "Invoice"/"Official Receipt" with all fields, LINE ITEMS, totals (579-655) | n/a | Shows "Margin / charges" and "Tax / fees" lines (636-637) |
| 8 | Get paid | "Mark paid › receipt" (703), only when not paid, not cancelled, balance > 0 (697-700) | "Payment received via" chooser: "Bank Transfer", "Cash", "Card" (832-841); posts a receipt voucher for the full remaining balance, writes receipt doc numbered INV to RCP, flips invoice to paid (admin_providers.dart:1748-1860) | On success: dialog closes and the receipt PDF print opens; NO success snackbar (726-728). On failure: red snackbar "X not marked paid — <reason>" (721-723) | Cannot record a partial payment amount; the method list has no "Cheque" or "Online / JazzCash"; "Card" and "Bank Transfer" post to "Bank Account", "Cash" to "Cash in Hand" (lib/data/invoice_cancel.dart:61-65); the chooser does not say so, and a second bank account cannot be chosen |
| 9 | Cancel | "Cancel invoice" (743), needs finance 'void' (739) | Confirm text names accounts: "Its sale vouchers are voided and a refund of Rs N is posted back to <name> (Accounts Receivable › Cash/Bank), dated today..." (758-767) | runGuarded success "X cancelled — refund posted." (773-774) | Good wording, but a sales agent without the finance void right never sees Cancel and has no way to request it |
| 10 | Delete | List trash icon (288-294) for everyone; detail "Delete" only for Super Admin (778-795) | Deletes doc + every "AUTO ·" voucher with that ref (admin_providers.dart:1619-1640) | List: confirm "This is permanent..." with "Keep it"/"Delete" (349-374) and snackbar "Deleted X and N auto ledger entries." (385-386); on refusal "Delete failed: <exception> — you are signed in as <email>; deleting financial documents needs the Super Admin account." (394-396). Detail Delete: no try/catch, no snackbar (790-791) | The trash icon is offered to every user and fails for all but Super Admin; failure shows a raw exception. Deleting a PAID invoice leaves its receipt doc and receipt voucher (warning at 354-361) |

### Findings (invoice)
- MAJOR: no part-payment recording. "Mark paid › receipt" always posts the full remaining balance (admin_providers.dart:1826, `amountPkr: remaining`). The only alternative, editing "Paid amount (advance)", changes the document but is a separate posting path. An accountant receiving PKR 50,000 of 200,000 has no direct action.
- MAJOR (posts twice risk): the invoice is not connected to the manual "Customer Receipt" voucher in Vouchers (admin_finance.dart:1424 `VoucherType.receipt => (_cashAccountId, kAccountsReceivableId)` with no invoiceId). An accountant who records the receipt in Vouchers leaves the invoice "unpaid"; a second accountant (or the owner) later sees it unpaid and presses "Mark paid › receipt", and the cash is posted twice. Nothing on either screen warns.
- BLOCKER: unposted invoices are the NORMAL case and nothing finds them. Ledger writes are Accounts-department only while every selling department may create invoices (admin_providers.dart:1267-1271), so every invoice a sales, Umrah, visa, ticketing, hotel or tour agent raises lands as "SAVED, but NOT posted ... ask Accounts to post it". The document is stamped `ledgerPending: true` (admin_providers.dart:1300-1303) "so it can be found and posted later" (1281-1283), but no screen anywhere in lib/ reads that flag (grep: only the two writes at 1301 and 1309). There is no "Unposted" filter, KPI or "Post now" button. The only workaround is for an accountant to open the invoice, press "Edit" and "Save invoice" unchanged, which re-runs the posting; nobody is told this.
- MAJOR: the same department rule means a sales agent's "Mark paid › receipt" always fails (the receipt voucher is a ledger write, admin_providers.dart:1822-1833), with the raw exception in the red snackbar "X not marked paid — <exception>" (admin_invoices.dart:721-723). Taking a payment is an Accounts-only action that the screen offers to everyone.
- MAJOR: KPI strip ignores department scoping: list is filtered to the user's department (117-123) but "Outstanding", "Collected (receipts)", "Invoices" are computed from `all` (147-154). A Umrah agent sees company-wide totals over a Umrah-only list.
- MINOR: Save with no name or no line does nothing and says nothing (1170-1172).
- MINOR: Status filter shows raw values "unpaid", "partial" (241); pills show "UNPAID"/"PARTIAL" upper-case (527-529); detail pill lower-case (585).
- MINOR: two search boxes (221 and 278).
- MINOR: no invoice total visible while editing.
- [added on verification] MINOR: after "Mark paid › receipt" the activity log and the "Payment received" notification to Accounts both state the invoice TOTAL (`'${invoice.number} PAID (PKR ${invoice.totalPkr}, $method)'`, admin_providers.dart:1848; `'Payment received — ${invoice.number}'` with `PKR ${invoice.totalPkr}`, 1850-1852) while the receipt voucher posts only the remaining balance (1826). On an invoice with an advance, staff are told more money arrived than did.
- [added on verification] MINOR: the detail dialog's "Export this document to Excel" icon writes a .csv file (admin_invoices.dart:664-667), the same mislabel as A2.

---

## A2. Vouchers (manual posting)

Sidebar "Vouchers" (admin_dashboard.dart:201-203), `_accountsDept` (super admin, or department == accounts AND staffCan accounts.view, 107-113). `VouchersScreen` -> `_VouchersTab` (admin_finance.dart:66-73, 418).

### Screen as seen
- No page title. Toolbar Row: gold gradient button "New Voucher" that opens a popup menu of 7 types with hints (484-522): "Sale Invoice" / "Customer billed — receivable up, sales up", "Customer Receipt" / "Money received from a customer", "Vendor Bill" / "Cost booked from a supplier — payable up", "Vendor Payment" / "Money paid to a supplier", "Expense" / "Office or operating expense paid", "Transfer" / "Cash/bank to cash/bank movement", "Journal" / "Manual double entry" (lib/data/models/finance_models.dart:218-225).
- "All types" dropdown (525-536), search "Search ref / party / amount…" (544), date-range icon with tooltip "Filter by date range" (553-572), "Clear date filter" (575), export icons "Export to Excel (.xlsx)" (581) which actually writes a .csv (647), "Export / print PDF" (587).
- All of this in ONE Row (482-594): about 8 controls with no Wrap; at 390px this cannot fit.
- Empty: "No vouchers yet — use "New Voucher" to record sales, receipts, bills, payments and expenses." (600-602).
- Each row is a Card ListTile (717-846): type chip, title "party · description" (or "Debit ‹ Credit" when both empty, 736), subtitle "date · ref · Dr X / Cr Y · dept" (746-747), red "PENDING" pill when not approved (752-767), paperclip (771-777), amount, PDF download (792-797), approve tick "Approve entry" (801-808), void icon "Void voucher (kept for audit)" (809-843).
- Row is not tappable: there is no voucher detail view and no edit action (the finance 'edit' permission exists, finance_models.dart:495, but no edit button is rendered in this tile).

### Posting a voucher (`_VoucherDialog`, 864-1486)
- Title "New <type>" and the hint (939, 947). Date button (950-965), allows up to 2 years ahead (959).
- Party: Autocomplete "Customer *"/"Vendor *" hint "Type a name or phone number" (1007-1010), "New customer"/"New vendor" person-add icon that creates and selects (1070-1087).
- "Department" for Sale/Bill (1093-1105), "Cash / bank account" for receipt/payment/expense (1109-1124), "Expense account *" (1131), "From account *"/"To account *" (1144, 1155), "Debit account *"/"Credit account *" listing "Name (Type)" (1168-1188).
- "Amount (PKR) *" prefix "Rs " (1196). "Billed in" with helper "The books stay in PKR — this records what the supplier actually invoiced" and options "PKR only", "SAR — Saudi Riyal", "USD — US Dollar", "AED — UAE Dirham" (1203-1218); FX boxes "Amount (SAR) *", "Rate (PKR per 1 SAR) *" auto-fill PKR and a live line "SAR 1000 × 75 = Rs 75,000 — posted to the ledger in rupees." or red "That comes to ..., but the PKR box says .... They must agree." (1222-1250, 1367-1380). Good inline validation.
- "Description / narration" (1257). "Attach document (optional)" / "Attached: name" (1297-1298), 600 KB limit message "File too large (max 600 KB)." (1278).
- Users without 'approve' see red line "Your entries post as PENDING until an approver confirms them." (1312-1319).
- "Save Voucher" / "Saving…" (1330).
- Validation messages as snackbars: "Enter an amount.", "Enter an amount in rupees — "x" is not a number.", "Select the customer.", "Select the vendor.", "Select the expense account.", "Pick two different accounts.", "The SAR amount and rate do not come to the PKR figure. Fix one of the three." (1391-1413). Snackbar shows under the modal, not beside the field.
- Success: dialog closes. NO success message, no new ref number shown (1473). The ref is minted as MF-VCH + docNumber (1434) and is only discoverable by finding the row.
- Failure: "Posting this voucher needs finance posting rights." or "Voucher failed: <exception>" (1478-1480).

### Segregation of duties as built
- `approved: perms.can('approve')` (1452): anyone holding approve posts their own entries already approved. There is no maker-checker for approvers; only users WITHOUT approve produce PENDING entries.
- With no Finance Users record, every Accounts-department member is treated as full finance admin (admin_providers.dart:104-123, "with no record yet they default to full access"). So in a fresh setup every accountant self-approves.
- Approve tick (801-808) is one click, no confirmation, no snackbar, no undo; calls `saveDoc('finTxns', id, {'approved': true})`.
- Void (809-843): confirm "Void this voucher?" / "<type> of Rs N will be excluded from all balances and reports, but stays visible for the audit trail." with "Cancel"/"Void"; success "Voucher REF voided." (818-832). No reason captured. No un-void.

### Findings (vouchers)
- BLOCKER (phone): the whole voucher toolbar is a single Row of ~8 controls (482-594); with the text field Expanded the icon run alone exceeds 390px.
- MAJOR: posting gives no confirmation and no reference number (1473). An accountant cannot tell from the screen that the voucher was saved, other than spotting a new row; the likely reaction is posting again.
- MAJOR: a manual "Customer Receipt" is not linked to an invoice (1424): see A1 double-posting risk.
- MAJOR: approver self-approval (1452); approve has no confirmation or feedback (804-806).
- MAJOR: no voucher detail and no edit; a wrong voucher can only be voided and re-entered.
- MINOR: "Export to Excel (.xlsx)" writes CSV (581, 647).
- MINOR: "Dr X / Cr Y" in every row subtitle (746) is accountant shorthand; fine for Accounts, confusing to the super admin owner.
- [added on verification] MAJOR (posts twice risk): the voucher is written first (`db.collection('finTxns').add(map)`, admin_finance.dart:1465), then the attachment and the activity log are written (1466-1472), all inside one try. If either later write fails, the red "Voucher failed: <exception>" appears although the voucher is already in the ledger (1476-1481), the dialog stays open, and pressing "Save Voucher" again posts a second voucher under a NEW reference, because the MF-VCH number is minted inside `_save` (1434), not once per dialog as the invoice editor does (admin_invoices.dart:866).
- [added on verification] MINOR: the date-range tooltip says "(tap to change, long-press to clear)" (admin_finance.dart:555-557) but the icon has no long-press action; clearing uses the separate "Clear date filter" icon (575).
- [added on verification] MINOR: the empty text "No vouchers yet — use "New Voucher"..." (600-602) also shows when a type filter, search or date range simply matches nothing.

---

## A3. Posting Center

Sidebar "Posting Center" (admin_dashboard.dart:193-195). `PostingCenterScreen` (admin_finance_saas.dart:59-255).

- Gate: users without finance 'post' see a lock: "Accounts Admin only" / "This section is restricted. Ask your Accounts Admin for access." (admin_finance_saas.dart:39-45, 65). The real requirement is the 'post' permission, not the admin role: the message names the wrong thing.
- Title "Posting Center", subtitle "Every posting writes a proper double entry and updates ledgers, statements and reports instantly." (184-189).
- 12 tiles in 4 groups, each opens the SAME voucher dialog as Vouchers (A2) preset by type and department:
  - "SALES POSTING": "Ticketing Sale", "Visa Sale", "Umrah Package Sale", "Hotel Sale", "Transport Sale", "Tour Sale" (69-118).
  - "RECEIPTS (MONEY IN)": "Customer Receipt" (122-130).
  - "PURCHASES & PAYMENTS (MONEY OUT)": "Vendor Bill / Cost", "Vendor Payment", "Office Expense" (138-158).
  - "GENERAL VOUCHERS": "Bank / Cash Transfer", "Journal Voucher" (161-175).
- Approve and Void are NOT here. They exist only as icons on each row of Vouchers (admin_finance.dart:798-843). There is no "awaiting approval" queue anywhere: an approver must scroll the full register looking for red "PENDING" pills.
- The tile names differ from the dialog titles they open: tile "Ticketing Sale" opens "New Sale Invoice" (dialog title uses VoucherType.label, admin_finance.dart:939; finance_models.dart:219). A posted "Sale Invoice" voucher is NOT an invoice document: it never appears in Invoices & Receipts.

### The posting map: how many doors lead to the same ledger

```
 SALE (revenue + receivable)                      RECEIPT (cash in)
 ---------------------------                      -----------------
 Invoices & Receipts "Save invoice"  (auto)       Invoice "Mark paid › receipt" (auto, full balance)
 Invoices "Paid amount (advance)"   (auto -ADV)   Vouchers "New Voucher › Customer Receipt"
 File Costing "From Booking"         (checkbox)   Posting Center "Customer Receipt"
 Vouchers "New Voucher › Sale Invoice"
 Posting Center 6 x "<Dept> Sale"
 Statements "Import Visa Entries" (CSV)
```

Six independent ways to post a sale and three to post a receipt. Dedupe exists only inside each door (autoPost on refNo+voucher, admin_providers.dart:1125 and the comment at 1801-1814; stableImportRef for From Booking, admin_finance.dart:2195, 2241; ledgerRefExists for the visa CSV, finance_statement.dart:625). Both checks look up ANY voucher with the same reference and type (admin_providers.dart:1156-1160; lib/data/import_dedupe.dart:66-75), so two doors only recognise each other by accident, when a visa CSV row's optional "Ref" is typed as the invoice's own number (`final refNo = cell(5);` used as is, finance_statement.dart:581, 613-617); every other door mints its own number (MF-VCH, MF-VCH-BK, MF-IMP) and can never match (corrected on verification: was "Nothing dedupes ACROSS doors" without that exception). In practice nothing dedupes across doors: an invoice MF-INV-... and a File Costing import MF-VCH-BK-... for the same customer and the same trip both post revenue. booking_costing.dart:5-8 states the risk in its own words: "two references for a single sale do not collide — they double the revenue."

### Findings (Posting Center)
- BLOCKER (posts twice): six sale doors and three receipt doors with no cross-check (above). The likeliest real double follows from A1: a sales agent's invoice is saved unposted with the instruction "ask Accounts to post it"; Accounts has no "post this invoice" button, so the accountant posts the sale through "Umrah Package Sale" (or "From Booking"); later an accountant opens the same invoice, presses "Edit" and "Save invoice" (or it is the Accounts user who raises the next revision), the invoice's own MF-INV sale voucher posts, and revenue and receivable are doubled under two references.
- MAJOR: no approval queue; approve/void live only in the register rows.
- MINOR: lock message says "Accounts Admin only" when the actual missing right is 'post' (39, 65).
- MINOR: tile name and dialog title disagree ("Ticketing Sale" vs "New Sale Invoice").
- [added on verification] MINOR: the subtitle "Every posting writes a proper double entry and updates ledgers, statements and reports instantly." (admin_finance_saas.dart:186-188) is not true for a poster without "Approve postings": their entries are PENDING and every balance, statement and reconciliation leaves them out (`isLiveTxn(FinTxn t) => !t.voided && t.approved`, lib/data/finance_providers.dart:87; finance_statement.dart:132-135; admin_reconcile.dart:47).

---

## A4. Journal Entry (compound)

Sidebar "Journal Entry" (admin_dashboard.dart:173-175). `JournalEntryScreen` (admin_journal.dart:33-364).

- Lock when lacking both 'journal' and 'post': "Journal posting is restricted" / "Ask your Accounts Admin for the "journal" permission in Finance Users." (156-168).
- Title "Compound Journal Entry", help text "Any number of debit and credit lines; posts only when the entry balances. Lines settle through the system Journal Clearing account, so every ledger and report stays exact." (202-209).
- "Narration / description", date button (dates 2023 to today+30, 222-227: a different window from the voucher dialog's 2020 to +2 years, admin_finance.dart:955-959).
- Each line: "Debit"/"Credit" segmented toggle, "Account" dropdown "Name (Type)", "Amount (PKR)", "Remove line" (253-301). "Add line" (311).
- Footer: "Debits: PKR x", "Credits: PKR y", pill "BALANCED" or "OUT BY PKR n", "Post journal" (320-358). Button disabled until balanced and every line has an account and amount (61-63, 350-351).
- Success: full-screen state with check icon, "Journal JV-... posted", "N lines · PKR x balanced", "New journal entry" (174-194). THIS IS THE ONLY ACCOUNTS ACTION THAT SHOWS THE NEW REFERENCE.
- Failure: "Posting needs finance posting rights — ask your Accounts Admin (Finance Users)." or "Journal failed — nothing was posted: <e>" (127-132).

### Findings (Journal)
- MAJOR: no party on a journal line, so a write-off or refund journal against Accounts Receivable never reaches a customer's statement or aging. (The single-pair "Journal" voucher in A2 has no party either: `_needsCustomer` is sale/receipt only, admin_finance.dart:911-912.)
- MAJOR: two journal tools with different rules: this screen (compound, success page, ref shown) and "New Voucher › Journal" / "Journal Voucher" tile (single pair, no ref shown). Each compound line appears in the Vouchers register as a separate row against "Journal Clearing" (104-117), which staff are told never to touch ("Do not post to it directly", 77-78).
- MINOR: an empty form reads "OUT BY PKR 0" in red (334-336): it is not out, it is incomplete. The disabled "Post journal" button gives no reason.
- MINOR: date window 2023 to +30 days here vs 2020 to +2 years in the voucher dialog.
- [added on verification] MAJOR: the success page says "Journal JV-... posted" (`'Journal $_savedRef posted'`, admin_journal.dart:180) even when the poster lacks "Approve postings" and every line was saved as PENDING (`final canApprove = ...can('approve')`, 101; `approved: canApprove`, 116). Only the activity log line says "awaiting approval" (123). The accountant believes the journal counts; it does not until approved, and there is no queue to find it (A3).

---

## A5. Bank & Cash, and Transfer

Sidebar "Bank & Cash" (admin_dashboard.dart:204-206). `BankCashScreen` (admin_finance.dart:108-205).

- Header Row: "Bank & Cash Accounts", "Total Rs n", Spacer, "Transfer" (only with 'post') (134-150). A Row with a Spacer and no Expanded child: it passes check_toolbars.mjs only because a single button follows the Spacer; at 390px the two texts plus the button do not fit and the "Transfer" button is the part that clips. The redesign must use Wrap or Expanded here.
- Help line "Add more bank or cash accounts from Chart of Accounts (mark them "Cash or bank account")." (152-155): the action to add an account lives on another screen.
- Card per cash/bank account: name, "PKR · tap for full ledger", balance red if negative (164-196). Tap opens the account ledger dialog (A9).
- "Transfer" opens voucher dialog type Transfer: "From account *", "To account *" (admin_finance.dart:1140-1162). Same silent success as A2.
- No deposits, no "record bank charge", no "cash in hand count"; everything goes through generic vouchers.

---

## A6. Bank Reconciliation

Sidebar "Bank Reconciliation" (admin_dashboard.dart:176-178). `BankReconcileScreen` (admin_reconcile.dart:20-228).

```
 pick "Cash / bank account" --> type "Statement closing balance (PKR)"
        |
        v
 chips: BOOK BALANCE | CLEARED BALANCE | DIFFERENCE (+ "RECONCILED" when 0)
        |
        v
 tick each row  --> writes reconciled=true on the voucher immediately
                    (no save step, no finish step, no record kept)
```

- Title "Bank Reconciliation", help "Tick every entry that appears on the bank statement. You are reconciled when the difference reads zero." (86-92).
- "Cash / bank account" dropdown, "Statement closing balance (PKR)" (104, 122).
- Chips "Book balance", "Cleared balance", "Difference", pill "RECONCILED" when difference is zero and statement non-zero (131-149).
- Rows: checkbox, "d MMM yy · <type> · <ref>", description, "+PKR n"/"−PKR n" (163-192). All entries for the account since the beginning, newest first; no date filter, no "hide ticked".
- Empty states: "No entries on this account yet." (155), "Pick a cash or bank account to begin." (199).

### Findings (reconciliation)
- MAJOR: there is no statement date and no "Finish reconciliation". The closing balance typed is held only in the text box (31) and is lost when the accountant leaves the screen; next month there is no record of what was reconciled to, or when.
- MAJOR: each tick writes straight to the ledger (168-173) with no await, no error message, no undo log beyond the system log line; a denied write fails silently and the box simply flips back on the next snapshot.
- MAJOR: "Difference" shows the absolute value (135): the accountant cannot tell whether the bank shows more or less than the books.
- MINOR: no loading state: while vouchers load, `?? const []` (46) renders "No entries on this account yet." for a busy account.
- MINOR: no permission check on ticking (any Accounts-department user can reconcile); reconciliation is not in the Finance Users permission list (finance_models.dart:483-498).
- [added on verification] MINOR: only approved entries are listed (`.where((t) => !t.voided && t.approved)`, admin_reconcile.dart:47), so a PENDING voucher that is already on the bank statement cannot be ticked and the difference cannot reach zero until someone approves it; nothing on screen says why (owner question BF-42).

---

## A7. Customers and Vendors (party ledgers)

Sidebar "Customers", "Vendors" (admin_dashboard.dart:184-189). `_PartiesTab` (admin_finance.dart:1492-1820). No "Agents" entry (B2C decision, admin_dashboard.dart:179-183).

- No page title. Toolbar Row: search "Search customers…", icon "Import from Excel/CSV (columns: name, phone, email, address, cnic, note, openingPkr)" (needs 'parties'), "Export to Excel (.xlsx)" (writes CSV), "Export / print PDF", "New Customer"/"New Vendor" (1539-1584).
- Empty: "No customers yet. Customers appear here with their receivable balance and full ledger statement." / vendors "No vendors yet — add your airlines, consolidators, hotel suppliers and ground operators." (1590-1602).
- Row: initial avatar, name, "phone · note · tap for ledger & aging", balance with "owes us"/"we owe", icon "Account statement (PDF)", an untooltipped pencil (1612-1680).
- Two different statements from one row: tapping the row opens "<name> — Ledger" with aging chips "0–30 days", "31–60", "61–90", "90+ days" and generic "Excel"/"PDF" exports (1965-2085); the document icon opens the Statements generator (A8) which defaults to Visas only. The two can show different numbers for the same customer.
- New/Edit party dialog (1832-1962): "Customer name *" / "Vendor name (airline / hotel supplier / operator) *", "Phone / WhatsApp", "Email", "Address", "CNIC / Passport no.", "Opening they owe (PKR)" / "Opening we owe (PKR)", "Note (e.g. IATA / PIA GSA / Makkah hotels)", "Save". Empty name: nothing happens (1923). Success: dialog closes, no message (1955). No duplicate warning when the name or phone already exists. Failure: "Could not save Customer: <e>" (1949).
- No delete or disable action for a party anywhere in this screen.
- Import: confirm "Import customers?" listing the first five, "Import N"; result snackbar from ImportTally, duplicates by phone then name skipped (1752-1817). Good.

### Findings (parties)
- MAJOR: duplicates are created silently. Invoices match parties with `partyIdFor`, by normalised phone first and normalised name second, and mint a new party when neither matches (admin_providers.dart:1080-1111) (corrected on verification: was "mint a new party on any mismatch"; a name spelt differently with the same phone is matched). The comment at admin_finance.dart:975-978 still says "that menu is largely machine-made near-duplicates nobody typed". There is no merge tool. One customer's money then splits across two statements.
- MAJOR: two statements per row (ledger dialog vs Statements generator) that disagree whenever "Visas only" is on.
- MINOR: no page title; pencil icon has no tooltip (1673-1678); "Export to Excel (.xlsx)" writes CSV.
- [added on verification] MINOR: "New Customer"/"New Vendor" and import need the 'parties' right (`if (perms.can('parties'))`, admin_finance.dart:1555, 1577) but the edit pencil on every row has no check (1674-1677), so a user without the right opens the edit dialog and is refused only on Save. The empty text "No customers yet..." also shows when a search matches nothing (1588-1602).

---

## A8. Statements

Sidebar "Statements" (admin_dashboard.dart:190-192). `PartyStatementsScreen` -> `StatementBody` (finance_statement.dart:23-704).

- Title "Account Statements" (or "Statement — <name>" when opened from a party row) (186-190).
- Header Row actions: "Import Visa Entries" (needs 'post'), "Export CSV" icon, "PDF in new tab", "Download statement" (192-274): one Row with an Expanded title and up to four buttons; at phone width the buttons are squeezed off.
- Controls (Wrap): segments "Customers" / "B2B Agents" (290-293), "Select customer…" dropdown with no search (303-318), date-range button "1 Oct 26 › 3 Dec 26" (default: first of the month two months back to today, 75-80), chip "Visas only" DEFAULT ON (69, 336-340), info hint explaining it (341-347).
- Empty: "Select a party to build their visa statement." (355); "No visa vouchers for <name> in this period." (378).
- Chips: "Opening", "Invoiced", "Received"/"Paid", "Closing" (366-370). Lines: date, voucher label, "ref · details", debit, credit, balance (400-460).
- Vendors cannot be selected on this screen (only Customers / B2B Agents, 290-293), but a vendor row's "Account statement (PDF)" icon in Vendors opens this same generator locked to that vendor (admin_finance.dart:1666-1669; `showPartyStatementDialog`, finance_statement.dart:37-52; `_type = fixed.type`, 99), with "Visas only" ON, so a vendor's bills outside Visas are hidden there too (corrected on verification: was "a vendor statement exists only as the Vendors ledger dialog").

### Import Visa Entries (finance_statement.dart:476-676)
- Dialog "Import Visa Entries (bulk)" with column list, "Download template", "Choose CSV" (484-516). Template sample row uses "Al Noor Travels" and "INV-1001" (521-530).
- Each row posts a Sale voucher to Visas; "party not found — create the customer/agent first" per row (588-589); re-import skipped by ref (625-628).
- Result dialog "Import finished — <tally>" with "All entries are live in the ledger and the visa statements." or "Entries are posted as PENDING — a finance admin must approve them before they count." (642-651).

### Findings (statements)
- BLOCKER: "Visas only" is ON by default (69). An Umrah, ticketing or tour customer's statement opens showing only their payments and none of the sales, i.e. a wrong closing balance, and the PDF carries the scope label "Visa services" (247-248). An accountant who does not notice the chip sends the customer a wrong statement.
- MAJOR: "Import Visa Entries" is a sale-posting door sitting on a statements screen (A3 map).
- MAJOR: customer picker is a plain dropdown of every customer with no search (303-318), over a list that contains machine-made near-duplicates (A7).
- MINOR: vendors cannot be picked on the Statements screen (corrected on verification: was "vendors absent from Statements"; reachable only from the Vendors row icon, above).
- [added on verification] MINOR: the visa CSV import matches a party by exact lower-case name only (`p.name.trim().toLowerCase() == n`, finance_statement.dart:548-553), not by the normalised name and phone keys the rest of the system uses (admin_providers.dart:1080-1111), so a customer typed slightly differently is reported "not found" and the row is skipped.
- [added on verification] MINOR: "Import Visa Entries" also appears inside the one-party statement dialog (the button is not inside `if (widget.fixedParty == null)`, 192-197 vs 285), where it imports for every party, not the one on screen.

---

## A9. Chart of Accounts and the account ledger

Sidebar "Chart of Accounts" (admin_dashboard.dart:170-172). `_AccountsTab` (admin_finance.dart:2780-2974).

- Header Row "Chart of Accounts", Spacer, "New Account" (2801-2809). Grouped by type with upper-case eyebrows (2814-2821). Row: name, "group · cash/bank · tap for ledger", balance, untooltipped pencil (2824-2856).
- Dialog "New Account"/"Edit Account": "Account name *", "Type", "Group (Sales / Cost of Sales / Operating Expenses…)", "Opening balance (PKR)", switch "Cash or bank account" (2879-2928). Save via runGuarded "Account saved." (2964). Empty name: nothing happens (2938).
- "New Account" and edit are offered to every Accounts user; the 'coa' right ("Manage chart of accounts", finance_models.dart:491) is not checked on this screen.
- No disable/delete; disabled accounts vanish from the list (2823) with no way back in the UI.
- Account ledger dialog "<name> — Ledger": Date, Voucher, Debit, Credit, Balance; "Excel", "PDF", "Close" (2977-3061).
- Finance Dashboard silently seeds the default chart on first open (48-61) and every voucher save calls seedDefaultAccounts first (1421).

---

## A10. Reports & Statements

Sidebar "Reports & Statements" (admin_dashboard.dart:213-215) — not to be confused with sidebar "Statements". `_ReportsTab` (admin_finance.dart:3067-3602).

- No title. 15 cards (3072-3163): "Profit & Loss", "Balance Sheet", "Trial Balance", "Cash Book", "Bank Book", "Daily Sales Report", "Monthly Sales Report", "Sales by Department", "B2B vs B2C Sales", "Department-wise Profit", "Service-wise Profit", "Receivables Aging", "Payables Aging", "Outstanding Receivables", "Outstanding Payables".
- Ranged reports open the platform date-range picker first, default "1st of this month to today" (3209-3223); others open immediately. Each opens a dialog table with a bold note line (e.g. "Net profit: Rs n", "Balanced (Dr … = Cr …)" or "OUT OF BALANCE — check opening balances", 3245-3247) and "Excel", "PDF", "Close" (3557-3601).
- "Bank Book" picks accounts whose NAME or group contains "bank" (3291-3296). The seeded "Cash in Hand" account sits in group "Cash & Bank" (lib/data/finance_providers.dart:388-392), so with the default chart the "Bank Book" also lists cash in hand and is the Cash Book again; "Meezan Current" is left out only if its group text lacks "bank" (corrected on verification: was "an account named "Meezan Current" is left out"; the same wording was in BF-41, corrected in the register on 3 December).
- "B2B vs B2C Sales" is still offered (3121-3126) although the business is B2C only.

### Two profit truths
- Ledger profit: "Profit & Loss", "Sales by Department" (from vouchers).
- File profit: "Department-wise Profit", "Service-wise Profit" (from File Costing booking files, 3376-3422), which never post costs to the ledger.
- Booking profit: Booking CRM "Booking reports" › "Profit and margin — per booking", "Profit by service/day/month" (booking_reports.dart:239-273), from Booking CRM components and other costs, with selling taken from the invoice.
- Service Costing margin per package (A12).
Four margin numbers for one business, none labelled as to which is the books.

### Findings (reports)
- MAJOR: reports read `ref.read(...).value ?? const []` (e.g. 3226-3227); opened before the ledger has loaded they show an empty or zero report with no loading or error message.
- MAJOR: four separate profit figures (above).
- MINOR: report dialogs are fixed AlertDialogs with a Table; wide tables (aging, 6 columns) are not horizontally scrollable inside `_ReportTable` (3613-3650 scrolls vertically only).
- MINOR: "Bank Book" name/group heuristic (it includes "Cash in Hand", above) (corrected on verification: was ""Bank Book" name heuristic"); stale "B2B vs B2C Sales" card.

---

## A11. File Costing

Sidebar "File Costing" (admin_dashboard.dart:207-209). `_FilesTab` / `_FileDialog` (admin_finance.dart:2091-2774).

- Toolbar (Wrap, 2361-2394): segments "All"/"Open"/"Closed", readout "Sell Rs a · Cost Rs b · Margin Rs c", "From Booking", "New File".
- Empty text "File costing: one file per booking with the sell price and every vendor cost — so each Umrah group, ticket or tour shows its true profit." (2400-2403).
- Row: file number chip, "customer — package", "Department · N cost lines · OPEN", "Margin Rs n", "Sell … · Cost …" (2412-2465).
- "From Booking" (2105-2342): reads the newest 100 WEBSITE bookings (`bookings` collection, not Booking CRM, not invoices), dialog "Create file from booking" with checkbox "Also post the Sale voucher (updates ledgers, P&L and receivables)" ON by default (2125, 2141-2143). Results: "Booking already imported as X — nothing was posted again.", "File X created; its sale voucher Y was already posted.", "File X created + sale posted." plus a 10-second tax warning for old bookings (2198-2340). Good feedback, wrong door (A3).
- "New File"/edit dialog "New Booking File" / "File MF-FILE-…" with live "Margin Rs n" in the title (2533-2544); "Customer / group name *", "Phone", "Package / service (e.g. 15-day Umrah)", "Dept", "Sell price (PKR) *", "Status" Open/Closed, "VENDOR COSTS" + "Total Rs n" + "Add cost", cost rows "Cost item (visa / hotel / ticket / transport)", "Vendor", "PKR" (2552-2683), "Notes", "Delete" (confirm "Delete file X?"), "Cancel", "Save File" (2694-2729).

### Findings (file costing)
- BLOCKER (posts twice): "Also post the Sale voucher" is pre-ticked (2125) and reads website bookings that a sales agent has usually also invoiced in Invoices & Receipts. Two references (MF-VCH-BK-… and MF-INV-…) do not collide; revenue doubles.
- MAJOR: vendor costs typed here never reach the ledger (no bill voucher); "Margin" here and Vendor Bills in Vouchers are maintained twice by hand.
- MAJOR: "Save File" has try/finally with no catch (2765-2772): a failed save re-enables the button and shows nothing. Success shows nothing either (2769). Empty customer name: nothing happens (2735).
- MINOR: "Delete" on a file deletes the cost sheet while "Postings already made against it are not reversed" (2706-2709).
- [added on verification] MAJOR: "From Booking" lists the newest 100 website bookings whatever their status (`.orderBy('createdAt', descending: true).limit(100)`, admin_finance.dart:2110-2113), and each row shows only package, phone, travellers, total and date (2155-2162), not the status the Booking model carries (lib/data/models/booking.dart:103). A pending or cancelled booking can be picked and, with the pre-ticked box, its sale posted.

---

## A12. Service Costing

Sidebar "Service Costing" (admin_dashboard.dart:210-212). `ServiceCostingScreen` (admin_finance_saas.dart:264-625).

- Lock without 'costing': "Accounts Admin only" (279). The sidebar shows the item to every Accounts user regardless.
- Search "Search packages & rates…", readout "n/m costed · margin Rs x" (339-360), note "Departments only ever see selling prices. Backend costs here stay private to Accounts Admin & Super Admin and drive every margin report." (362-366). That last claim is not true: File Costing, Booking CRM costing and the ledger each compute margin independently (A10).
- Row: package/rate title, "Umrah · 15 days" / "Service rate · …", "Sell Rs · Cost Rs (n lines)", "no cost set" or "Margin Rs n (x%)" (385-432).
- Dialog "Costing — <item>" with live margin in title, "Selling price Rs n (set by the department) · Total cost Rs m", "COST BREAKDOWN", "Add line", rows "Item (visa / hotel / ticket / transport / other)", "Supplier / vendor", "PKR", "Notes (season, validity, conditions…)", "Save Costing" -> "Costing saved." (489-617). Good feedback.
- Used by File Costing "From Booking" to pre-fill "Backend cost (Service Costing)" (admin_finance.dart:2204-2230).

---

## A13. Booking CRM costing panel and Booking reports (reached from Booking CRM, not from Accounts)

- `BookingCostingPanel` (booking_costing.dart:49-223) inside the booking detail, shown only to holders of costing visibility: "COSTING & PROFIT" with hint "Only staff with "View & manage costing" see this panel at all. Nothing here posts to the ledger — the invoice does that..." (80-87), "Add a cost" (92), "PER SERVICE", "OTHER COSTS" (100-122), "None recorded." (124), figures "Selling" with caption "from invoice X" or "estimate — no invoice yet", "Total cost", "Gross profit" with % (143-150), loss warning "This booking is being sold below what it cost..." (156-158).
- "Add a cost" dialog: "What was it for *", "Paid to", "Amount (PKR) *" helper "A negative amount records a refund or a correction downwards." and an inline error "A cost needs a description and a whole number of rupees..." (247-290). Good inline validation.
- Removing a cost line: one tap on the close icon "Remove this cost", no confirmation (176-182, 210-214); runGuarded with no success text (220-221).
- Booking reports dialog (booking_reports_panel.dart:34-318): "Booking reports", "Run over the N bookings loaded in this console, within your department." (99-104); picker groups "Operations" / "Money" / "By service" (149-154); period "Booked": "Any time", "Booked today", "Booked this week", "Booked this month", "Booked last month" (booking_reports.dart:73-78); "N rows" with info hint about the 300-booking window (219-229); "Excel / CSV", "PDF" (232-251); empty "Nothing in this report" (256-261); preview capped at 60 rows with "Showing the first 60 of N. The export contains all of them." (303-308). Money reports listed: "No invoice raised", "Refunds owed", "Cancelled bookings" and (costing holders) the four profit reports (booking_reports.dart:211-273).
- Finding MAJOR: "No invoice raised" (booking_reports.dart:211-216) is the only place that tells staff which confirmed work the books have not seen, and it lives in a Booking CRM drawer that Accounts does not open from the Accounting group. Accounts' own Reports (A10) have no equivalent, and no report lists invoices stamped "SAVED, but NOT posted" (A1).
- Finding MINOR: reports run only over the loaded window (newest 300) (info hint at 225-229): month-end figures for an old month silently miss bookings.

---

## A14. Tax & Charges

Sidebar "Tax & Charges" (admin_dashboard.dart:216-218), shown to every Accounts user. `TaxChargesScreen` (admin_finance_saas.dart:631-869).

- Gate (658-662): needs finance admin AND department Super Admin. An Accounts Admin opens it and gets "Accounts Admin only" / "Ask your Accounts Admin for access." — they ARE the Accounts Admin. Only the owner can use this screen.
- Title "Tax & Charges", "Applied live in the booking calculator and available for invoices. Set 0 to disable a line." (680-685). "Tax %", "Discount %" (687-705). "CUSTOM CHARGES" + "Add charge" (707-716); empty "No custom charges yet — e.g. "Service Fee 2%", "Bank Charges 1%"." (719-722); charge rows with edit and delete (confirm "Remove charge?" / ""X" will stop being applied to new invoices immediately.", "Remove", success "Charge removed.") (725-766). "Save" -> "Saved — live now." or "Nothing was saved: <e>" (770-805).
- "Tax posting repair" card (1102-1266): "Check what would change" / "Checking…", then "N invoices to re-post", "Rs x moves out of Sales; Rs y appears as Taxes Payable…", "Left alone:" list, "Re-post them" with confirm "Move Rs x out of Sales?" and result line in green or "Nothing was changed: <e>" in red. This is the best-built money action in the console: dry run, plain consequence, confirmation, result in place.
- Note: the invoice editor's "Tax / fees" box is a typed rupee figure (admin_invoices.dart:1116-1121), not this "Tax %"; "available for invoices" (683-684) is not how the invoice editor works.

### Findings (tax)
- MAJOR: screen offered to all Accounts users, usable only by the owner, with a lock message that sends an Accounts Admin to themselves.
- MINOR: "Discount %" here is a global pricing setting sitting under an Accounting heading.

---

## A15. Document Branding

Sidebar "Document Branding" (admin_dashboard.dart:219-221). `DocBrandingScreen` (admin_finance_saas.dart:878-1085). Same owner-only gate and same wrong lock message as A14 (923-927).

- Text fields: "Terms & conditions (on invoices and receipts)", "Invoice footer line", "Receipt footer line", "Signature label (default "Authorized Signature")" (961-983); "Customer quotations": "Quotation terms & conditions", "Default validity", "Quotation footer line" (985-1015); "Document footer (all PDFs)": "Footer line 1 — company & address", "Footer line 2 — email · WhatsApp · website" (1017-1035). "Save" -> "Saved — applies to all new PDFs." (1037-1078).
- No preview of any PDF. HARD CONSTRAINT: these keys feed the Premium and Simple document themes; the redesign may restyle this form but must not change the keys or the PDF designs.

---

## A16. Finance Users (segregation of duties set-up)

Sidebar "Finance Users" (admin_dashboard.dart:222-224). `FinanceUsersScreen` (admin_finance_saas.dart:1275-1511). Lock without finance admin (1281).

- Header Row "Finance Users & Permissions", Spacer, "Add Finance User" (1292-1300).
- Instruction: "Step 1: add the person under Staff with department "Accounts Department" (they sign up at /admin with their own password). Step 2: assign their permissions here. Accounts-dept staff without a record here get full access until configured." (1302-1308). The sidebar section is called "User Management", not "Staff"; the department label is "Accounts Department" here and "Accounts & Finance" in the dialog (1401, 1413-1415).
- Empty: "No finance sub-users configured yet." (1314).
- Row: email, "Accountant · 8/14 permissions" or "Finance Manager — full authority in Accounts & Finance", "· DISABLED" (1343-1351).
- Dialog: "Accounts & Finance staff member" dropdown (or free-text "Staff email (add them under Staff first, department "Accounts & Finance")"), "Role" presets "Finance Manager", "Accounts Admin", "Accountant", "Posting User", "View Only", "Custom" (finance_models.dart:501-511), "Account enabled", "PERMISSIONS" with 14 checkboxes: "View dashboard, ledgers & vouchers", "Create vouchers & entries", "Create journal entries", "Approve postings", "Create invoices & receipts", "View reports", "Export & print documents", "Manage chart of accounts", "Manage customers / agents / vendors (B2B & B2C)", "View backend costing", "Manage costing (edit backend costs)", "Edit entries", "Void entries", "Manage finance sub-users" (finance_models.dart:483-498). "Save" -> "Finance user saved." (1484-1502).

### Segregation of duties: what the console actually enforces
- Maker-checker exists only for users WITHOUT "Approve postings": their vouchers carry PENDING. A holder of approve posts already-approved (admin_finance.dart:1452; admin_journal.dart:101, 116; finance_statement.dart:619; admin_finance.dart:2280, 2307).
- Default is OPEN: Accounts staff with no Finance Users record are full admins (admin_providers.dart:104-123; text at admin_finance_saas.dart:1306-1307). An owner who never visits this screen has no segregation at all.
- Seven of the 14 rights are checked nowhere in lib/ (a search for `can('<right>')` finds no use): "View dashboard, ledgers & vouchers" ('view'), "Create invoices & receipts" ('invoice'), "View reports" ('reports'), "Manage chart of accounts" ('coa'), "View backend costing" ('costingView'), "Edit entries" ('edit') and "Manage finance sub-users" ('users'; the screen checks the admin flag instead, admin_finance_saas.dart:1281). The other seven are checked: 'post', 'journal', 'approve', 'export', 'parties', 'costing', 'void' (e.g. admin_finance.dart:483, 579, 800, 809, 1555; admin_journal.dart:155; admin_finance_saas.dart:279). (corrected on verification: was four unchecked rights, "Manage chart of accounts", "Edit entries", "View reports", "View backend costing"; owner question BF-55 already lists the seven.) The matrix promises controls the screens do not apply.
- [added on verification] The "Account enabled" switch (admin_finance_saas.dart:1453) is saved but read nowhere: `bool can(String perm) => admin || (perms[perm] ?? false);` ignores `enabled` (lib/data/models/finance_models.dart:513), `finPermsProvider` returns the record as it is (`return mine.first;`, admin_providers.dart:123), and the database rule reads only the admin, approve and void fields (firestore.rules:668-686). Switching an accountant off in Finance Users leaves every right in place; only suspending them in User Management stops them.
- Approver can approve any pending entry including one they created after losing approve; there is no "cannot approve own entry" rule in the approve button (admin_finance.dart:798-808).

### Findings (finance users)
- MAJOR: two-step onboarding across two screens with names that do not match the sidebar ("Staff" vs "User Management"), and a default-open security posture.
- MAJOR: seven of fourteen permissions are enforced nowhere (above) (corrected on verification: was "four of fourteen").
- [added on verification] MAJOR: "Account enabled" off does not disable a finance user (above).

---

## A17. Finance Dashboard

Sidebar "Finance Dashboard" (admin_dashboard.dart:167-169). `FinanceDashboardScreen` -> `_OverviewTab` (admin_finance.dart:41-328).

- No title, no actions. Loading/denied: AsyncSection "the finance dashboard" (222-228).
- Eight KPI cards: "Cash & Bank", "Receivable (customers owe)", "Payable (we owe vendors)", "Income · this month", "Expenses · this month", "Net profit · this month", "Open files", "Margin on all files" (259-274). None is tappable.
- Two panels side by side in a Row of two Expanded (278-311): "CASH & BANK BALANCES" (with "Setting up your chart of accounts…" when empty) and "SALES BY DEPARTMENT · THIS MONTH" (with "No sales vouchers this month yet."). At 390px each panel gets under 180px.
- Missing: pending approvals count, unposted invoices count, unreconciled entries count, overdue receivables. The dashboard shows totals but none of the work waiting.

---

# B. ADMIN FLOWS

## B1. Sign-in, first login and the access gate

`AdminScreen` (admin_screen.dart:21-56) decides what a person sees; `AdminDashboard._console` (admin_dashboard.dart:368-469) adds three more gate states.

```
 open admin.mavensflytravel.com
        |
        v
 backend not up? --> "Connecting to the backend…" --> "Could not reach the backend" + "Try again"
        |                                              (admin_screen.dart:119-147)
        v
 not signed in --> [Sign in]  "Work email" / "Password" / "Sign in" / "Forgot password?"
        |                     (admin_screen.dart:364-473)
        v
 signed in, staff record must change password --> [Set your own password]
        |                                         (admin_screen.dart:696-736)
        v
 staff record loading --> "Checking your access…"          (admin_dashboard.dart:385)
 read failed          --> "Could not check your access" + "Try again"  (408-423)
 no record / disabled --> "Awaiting access" + "Sign out"   (447-461)
        |
        v
 console (sidebar sections filtered by permission and department)
```

Labels and feedback:
- Sign-in page: "Sign in", "MavensFly staff and department console.", "WORK EMAIL", "PASSWORD", show/hide "Show password"/"Hide password", "Forgot password?", note "Accounts are created by an administrator. There is no public sign-up — if you need access, contact your department admin or the CEO office." (364-492). Desktop left panel: "STAFF PORTAL", "The desk behind every journey.", three bullets, live "HH:MM PKT", "Lahore, Pakistan · UTC+5" (563-612).
- Errors in an alert block (400-427): "Email or password is incorrect. If your account was just created, use “Forgot password?” below to set your own." (194-195), "That does not look like an email address.", "This account has been suspended. Contact the CEO office.", "Too many attempts from this device...", "Could not reach the server...", and an engineer message "Email sign-in is switched off for this project. Enable it in Firebase Console › Authentication › Sign-in method › Email/Password." (208-210).
- Forgot password: "Enter your email above, then tap "Forgot password"." or snackbar "If an account exists for X, a reset link is on its way. Check the spam folder too." (245, 258-259).
- Forced change: "Set your own password", "You signed in with a temporary password. Choose your own secure password to continue.", fields with PLACEHOLDER-only labels "New password (8+ characters)", "Confirm new password", errors "Use at least 8 characters.", "Passwords do not match.", "Session expired — sign out and back in, then set your new password.", button "Save & Continue"/"Saving…", "Sign out" (696-736).

Findings:
- MAJOR: a suspended account (`enabled != true` makes the staff record read as null, admin_providers.dart:84-86) lands on "Awaiting access" — "Your account exists but hasn't been assigned a department yet. Ask the Super Admin to add "<email>" under Staff." (450-453). Wrong reason; and "Staff" is not a sidebar name ("User Management").
- MAJOR: forced password change: if the password update succeeds but writing `mustChangePassword: false` fails (any non-auth exception), nothing is caught (admin_screen.dart:660-673): no message, and the person is shown the same screen again with a password that has already changed.
- MINOR: forced-change fields use placeholders as labels, against the rule the sign-in page states for itself (266-269); "Save & Continue" stays visually pressable while saving (`_busy ? () {} : _change`, 730), contrary to the sign-in button's own comment (430-433).
- MINOR: the sign-in error suggests "Forgot password?" for a newly created account, which competes with the temporary-password path (B2).

## B2. Onboarding a staff member (User Management)

Sidebar "User Management" (admin_dashboard.dart:232-233), gate `_userAdmins` (super admin or users.view, 103-104). `AdminStaffSection` (admin_staff.dart:64-492), `_UserEditor` (494-943).

### List screen
- Toolbar "User Management", subtitle "Accounts are created here only — public registration is disabled. New users must change their temporary password on first login.", count (107-113). Actions: "Apply department defaults (N)" with info hint (super admin, only when un-configured accounts exist, 115-145), "Create test users (dev)" (debug builds only, 153-159), primary "Create User" (160-165).
- Search "Search name / email / department…" (169-172). Empty "No users yet" (179-183).
- Row: avatar, name, pills department, role, "suspended", "TEST — dev only"; subtitle email · job title · branch · phone "(verified)" · "reports to …" (204-255). Icons: "Send password-reset email" (257-286), "Suspend"/"Activate" toggle (287-302), "Delete" (super admin) (303-320).

### Create User dialog (`_UserEditor`, 541-840)
Fields in order: "Full name *", "Email *" (locked when editing), "Mobile number" with live error and helper "Will be saved as <number>" beside "Job title" in one Row (admin_staff.dart:567-593), then switch "Verified mobile — receives WhatsApp notifications for their department" with explanatory subtitle (dead until the number is valid, 620), "Branch / office" (corrected on verification: was "Job title" listed after the switch), "Reporting manager (email)", "Department", "Role" ("System Admin", "Department Admin", "Staff Member", permissions.dart:247-250), "Active", "Temporary password (user must change it on first login)" pre-generated "Mf@xxxxxxxx" with "Generate new" and "Copy" icons, "PERMISSION PROFILE" "Apply a preset, then fine-tune below", then 58 permission chips in 14 module groups (permissions.dart kPermCatalog), each chip with a "Needs …" tooltip for prerequisites; note "You can only grant permissions you hold yourself, inside your own department." Buttons "Cancel", "Create user" / "Save changes" / busy "Creating…".

### The full onboarding journey for an accountant (what an admin must do today)

```
 1 User Management "Create User"
     name, email, mobile, verified switch, department "Accounts & Finance",
     role, temp password, profile "Finance Officer", chips
     --> "User created" dialog: Email / Temporary password + "Copy" / "Done"
 2 send the password to the person by hand (WhatsApp, phone) -- no invite email
 3 (owner only) Accounting > "Finance Users" > "Add Finance User"
     pick email, Role, 14 finance permissions --> "Finance user saved."
     (skip this and the accountant is a FULL finance admin by default)
 4 person signs in --> "Set your own password" --> console
```

Two permission systems, two screens, two vocabularies: 58 staff permissions in User Management (including "accounts.view/post/reports") and 14 finance permissions in Finance Users. The sidebar Accounting group needs BOTH the Accounts department AND the staff permission accounts.view (admin_dashboard.dart:107-113); what they can do inside needs the finance record.

### Feedback per step
- Validation: snackbar "Enter a full name and a valid email." (846-847); "Temporary password must be at least 8 characters." (854-857); auth failure "Could not create the login: <e>" (863-864).
- Success on create: dialog "User created" with "Share these credentials securely with the new user: Email … Temporary password … They must change the password on first login." and "Copy" / "Done" (915-936). Copy gives no confirmation (926-929); the password "Copy" icon in the editor gives none either (727-732).
- Success on edit: dialog closes, nothing said (912-913).
- Failure writing the staff record: try/finally with no catch (851-941): the login exists but no record; nothing on screen. A retry succeeds silently because "email-already-in-use" is treated as fine (admin_staff.dart:45-46).
- Suspend/Activate: one tap, no confirmation, no snackbar, not awaited (298-301); the person is locked out on the next read with the wrong "Awaiting access" message (B1).
- Delete: confirm "Delete <email>?" / "The account loses all access immediately. The Firebase Auth login should also be removed from the Firebase console." then "<email> removed." (309-318): an engineering chore left to the owner.
- Password reset: "Password-reset email sent to X." or "X has no login yet — create the user first." or "Could not send the reset email: …" (270-283). Good.

### Findings (onboarding)
- BLOCKER: re-creating a person whose login already exists (a former employee rehired, a typo fixed by deleting and re-adding the staff record, which the Delete dialog itself leaves behind) shows "User created" with a temporary password that is NOT their password: `createAuthAccount` returns success on "email-already-in-use" (admin_staff.dart:44-47) and the old password still stands. The new hire then hits "Email or password is incorrect" on day one.
- MAJOR: onboarding spans two screens and two permission systems (above); the Finance Users instruction refers to "Staff" and "/admin" (admin_finance_saas.dart:1302-1305).
- MAJOR: 58 chips in 14 groups on one dialog with the important choices (department, role, profile) above the fold and their effect below it; at 390px the three-up Row "Department / Role / Active" (652-708) cannot fit (the Active switch is a fixed 120px).
- MAJOR: no invitation: credentials must be copied and sent by hand.
- MINOR: busy label "Creating…" also shows while saving an edit (835-837).

## B3. Settings

Sidebar "Settings" (admin_dashboard.dart:249-250), owner only. `AdminSettingsSection` (admin_settings.dart:243-411). One long page of six cards, each with its own Save and its own behaviour:

| Card | Labels | Save behaviour | Feedback |
|---|---|---|---|
| Brand Logo (324-377) | "Shown in the website header, footer, mobile menu and loading screen. Use a transparent PNG, up to 600 KB.", "Upload new logo"/"Working…", "Reset to default" | immediate on file pick | inline text "Logo updated — live everywhere." / "Image is too large (max 600 KB)…" / "Upload failed: …" / "Reverted to the default logo." (276-303); reset has no confirmation and no catch (299-307) |
| Bank Transfer Details (184-235) | [added on verification] description "Shown to customers on the booking page. Leave empty to share details on WhatsApp instead." (188-189); "Bank name (e.g. Meezan Bank)", "Account title (MavensFly Travel And Tours Pvt Ltd)", "IBAN / Account no.", "Card payments" switch "Turn on once your PayFast merchant account is live. Off = shown as "Coming soon" at checkout." | text fields on "Save payment details"; the Card switch saves INSTANTLY on toggle (222-228) | "Payment details saved — live at checkout now." / "Save failed: …"; the switch says nothing |
| Currency Rates (90-114) | "PKR per 1 unit — used for the "≈" display prices when visitors switch currency…", "1 USD = ? PKR", "1 SAR = ? PKR", "1 GBP = ? PKR", "1 AED = ? PKR", "Save rates" | button | "Currency rates saved — live on the site."; failure: nothing (try/finally, 51-64) |
| WhatsApp & Push Notifications (522-709) | switches "WhatsApp notifications (Twilio)", "Mobile push notifications" ("Needs the mobile app — not live yet."), "Email notifications"; "CEO WhatsApp number (always notified)"; button "Event & channel matrix"; mute banner; "Muted event types" chips "<event> — MUTED"/"on"; "Save notification settings" | button | "Notification settings saved."; failure: nothing (try/finally, 686-704) |
| Marketing & Tracking (841-874) | "Meta Pixel ID", "Google Tag Manager container ID", "Save tracking settings" | button, validated, read back from server | "Saved — verified on the server…", "Save NOT confirmed by the server…", "Save FAILED: …" (801-826). The best save feedback in the console |
| Coming next (396-402) | "• Currency rates & multi-language content", "• Payment gateway settings (PayFast card payments)" | none | Both items already exist on this same page (Currency Rates card, Card payments switch): stale |

Findings (settings):
- MAJOR: switches and mute chips change nothing until "Save notification settings" is pressed (setState only, 539, 551, 561, 651-657), and leaving the page discards them silently; yet the Card payments switch two cards up saves instantly. Same control, two meanings.
- MAJOR: three different places switch WhatsApp off for an event: Settings "Muted event types" (all channels), the "Event & channel matrix" dialog (per channel and an "On" switch), and WhatsApp Templates "Send on WhatsApp" (B5). The comment at 586-603 records that on 23 August 2026 every mute chip was selected on production while both switches said ON, so nothing was delivered (corrected on verification: was "production running silent for days"; the comment gives the date, not a duration).
- MAJOR: two saves fail silently (Currency, Notifications).
- MINOR: "CEO WhatsApp number" is editable in two places: here (567) and Twilio / WhatsApp Setup (B6, 296), both writing settings/notifications ceoWhatsApp.
- QUESTION for the redesign: card text promises effects on "the website header", "checkout" and "the site" (328-330, 157, 60). The public website has moved to static HTML (brief); whether these settings still reach anything must be confirmed before they are restyled, or they will be redesigned as live controls that change nothing. [added on verification] Owner question BF-123 (widened on 3 December) now records the answer from the code: currency rates feed the "≈" prices only in the old Flutter storefront, "Card payments" toggles "Coming soon" only at that storefront's checkout, and the Meta Pixel and GTM IDs are loaded only by the Flutter app, which is now the staff console. The redesign should label these as "old storefront" settings or remove them, pending the owner's answer.

## B4. Notification matrix and "My notifications"

- Reached ONLY from the Settings card button "Event & channel matrix" (admin_settings.dart:575-579), and per person from the bell dialog icon "What I get notified about" (admin_dashboard.dart:624-629).
- Matrix dialog `_NotifyMatrixDialog` (admin_notify_matrix.dart:41-290), 36 events (notify_events.dart): title "Notification events", "What the business notifies about, and on which channel. Staff can switch a channel off for themselves — never back on." (90-96); banner when WhatsApp/Push is off "…is switched off for everything in the settings card above. These ticks will take effect when it is switched back on." (115-123); events grouped; each row: label, audience ("The person it is assigned to", "The owning department", "Accounts & Finance", "The owner only", notify_events.dart:65-69) and description, priority dropdown "urgent/high/normal/low" in lower case, four channel checkboxes "In-app" (locked on), "WhatsApp", "Push", "Email", and an "On" switch (186-262). Footer "N event(s) overridden. Anything not touched follows the built-in default…", "Reset all to defaults" (local until Save, no confirmation), "Save" (149-168) -> "Saved. It applies to the next notification sent, including any still queued." (285-286).
- Row width is fixed: 108 (priority) + 4 x 70 (channels) + 74 (On) = 462px before the label (211-262). At 390px the dialog cannot show it.
- Closing with the X discards changes without asking (100-103).
- "My notifications" (`_MyNotifyDialog`, 299-439): "Switch off what you do not want. You cannot switch on a channel the admin has disabled — those are shown greyed."; verified line "WhatsApp goes to <phone> (verified)." or "Your mobile number is not verified, so you will receive no WhatsApp at all. Ask an admin to verify it under User Management." (348-353); per event only "WhatsApp" and "Push" checkboxes (no Email although the admin matrix has Email); "Close" / "Save". Save closes the dialog even when the write failed (434-437).

## B5. WhatsApp Templates (staff notifications)

Sidebar "WhatsApp Templates" (admin_dashboard.dart:234-236), owner only. `AdminWhatsAppTemplates` (admin_whatsapp_templates.dart:20-239).
- Toolbar "WhatsApp Templates", subtitle "The exact message Twilio sends for every event. Placeholders: {title} {body} {department} {by} {date}", count (102-107). Actions "Reset all to defaults" (confirm "Reset all templates?" … "Reset all") and "Save all templates" (109-138).
- One card per event (20 events, notification_templates.dart kNotificationEvents): label, a pill showing the raw event id (e.g. "lead", "sheet", 160-164), "Send on WhatsApp" switch, "Reset this template" icon (no confirmation), "Template" text box and a green WhatsApp-style live preview with sample values "New lead: Ahmed Raza"… (186-229).
- Save: "Templates saved — Twilio uses them from the next notification."; failure: nothing (try/finally, 55-78). Leaving the page with unsaved edits: lost silently.
- Findings: MAJOR one Save for 20 forms with no unsaved-changes marker; MINOR raw event ids shown as pills; MINOR placeholders are typed by hand with no insert helper or validation (a typo like {titel} is sent literally).

## B6. Vendor WA Templates

Sidebar "Vendor WA Templates" (admin_dashboard.dart:237-239), gate procurement.manage (NOT owner-only, unlike every other MANAGE setup screen). `AdminVendorWaTemplates` (admin_wa_vendor_templates.dart:68-887).
- Toolbar "Vendor WhatsApp Templates", "Approved Meta/Twilio templates for supplier messages. Database-driven: register a Content SID here and the very next request uses it." (548-552). Actions "Create missing templates"/"Creating…", "Validate all"/"Checking…", primary "Register template" (559-586).
- Coverage panel: "Every service has a live template for every event…" or "COVERAGE — N of 8 events have a gap. An uncovered event falls back to free-form text, which Meta delivers only inside a 24h chat session and silently drops otherwise." plus per-gap lines and "Registered but NOT confirmed Meta-approved: … Press "Validate all"." (590-640). Good: names the risk.
- "Test as service" dropdown (655-669); "TEMPLATE VARIABLES — the fixed contract" explainer of {{1}} {{2}} {{3}} (678-696); empty "Nothing registered yet. Approve a template in Twilio Console › Content Template Builder, then press "Register template" and paste its HX… SID." (705-707).
- Row: name, "ACTIVE"/"DISABLED — sends blocked", verdict pill "META-APPROVED" / "AWAITING META APPROVAL" / "REJECTED BY META" / "SID NOT FOUND" / "CHECK FAILED" / "NOT VALIDATED", service · event · masked SID, "Meta says: …" in red (730-803); six icons "Preview — what the variables resolve to", "Validate against Twilio — does the SID exist and is it Meta-approved?", "Copy Content SID" ("SID copied."), "Send a test to the CEO WhatsApp", "Edit", "Delete" (807-879).
- Register/Edit dialog: "Template name (for this list)", "Twilio Content SID (HX…)", "Language (as approved, e.g. en, ur)", "Service" ("All services" + 8), "Event" (8 labels: "New request", "Vendor reminder", "Quotation received", "Quotation approved", "Request updated", "Request cancelled", "Booking required", "Payment received — issue now", 37-50), "Enabled" with "Disabled = sends for this service/event are BLOCKED with a visible error, not sent free-form" (352-428). Validation "A Twilio Content SID starts with "HX" and is 34 characters." (440-444). After save the dialog closes and a follow-up snackbar arrives later: "Saved — Meta-approved, this template will deliver." / "Saved. Meta has not approved it yet — it will be re-checked automatically every morning." / "Saved, but it will NOT deliver: …" (311-329).
- Gateway actions used (API contract, keep): testWaTemplate, validateWaTemplate, previewWaVariables, validateWaTemplates, createWaTemplates (92-279).
- [added on verification] MINOR: the SID check accepts anything starting "HX" of 30 or more characters (`s.length < 30`, 439) while its message says "is 34 characters" (440-444); and when the automatic check after saving cannot reach Twilio, nothing at all is said (`catch (_) { // The save succeeded; only the check did not. }`, 326-328), so the person is not told the template is unverified.
- Findings: MAJOR the Register save has no error handling (459-467): a refused write leaves the dialog open with no message; MAJOR Delete has no error handling and no success message (874-877); MINOR all results arrive as snackbars that vanish (contrast Twilio's in-card result, B7); MINOR the whole screen is Twilio/Meta vocabulary (Content SID, HX…, {{1}}) for an operations user holding procurement.manage.

## B7. Twilio / WhatsApp Setup

Sidebar "Twilio / WhatsApp Setup" (admin_dashboard.dart:240-242), owner only. `AdminTwilioSetup` (admin_twilio.dart:23-378).
- Toolbar "Twilio / WhatsApp Setup", "Connect the company WhatsApp channel — everything is configured here, nothing on the command line.", status pill "configured · SID …1234" or "not configured" (190-201).
- When configured: "WhatsApp is armed via <sender>. Saving new values below replaces the stored credentials. For security, saved credentials are never shown again — the vault is write-only." with "Send test message"/"Sending…" and an IN-CARD result "Sent — Twilio accepted it (SID …, HTTP …). Check the CEO WhatsApp." or "Failed: …" (204-245). Good pattern: result stays on screen.
- "CREDENTIALS": "Account SID (starts with AC…)", "Auth Token", "WhatsApp sender" (helper "Currently … — leave blank to KEEP it…"), "CEO WhatsApp number (receives every event)", "Save to secure vault" (252-307). Validation snackbars for SID/token/sender (58-77); sender change confirmation "Change the WhatsApp sender?" with old and new, "Keep current"/"Change sender" (82-101). Success "Twilio saved to the secure vault — WhatsApp is armed. Use "Send test message" to verify." (129-130).
- "SETUP GUIDE" six numbered steps including "the Firebase project must be on the Blaze plan…" (317-362) while Settings says delivery "runs on the API server" (admin_settings.dart:526-530): two explanations of the same pipe.
- Findings: MAJOR to change only the CEO number the owner must re-enter the Account SID and Auth Token (validation at 58-67 runs first), so the CEO number in practice gets changed in Settings instead; MINOR setup guide is engineering prose.

## B8. Email & AI Setup

Sidebar "Email & AI Setup" (admin_dashboard.dart:243-245), owner only. `AdminEmailAiSetup` (admin_email_ai.dart:28-434).
- Toolbar "Email & AI Setup", status pill "mailbox saved · <user>" / "mailbox not saved" (215-227).
- Live server line: "Server says: email sends via the company mailbox (SMTP) · AI extraction ARMED." or "…the Google Gateway fallback · AI extraction OFF." or "Server unreachable — the live status could not be read." with "Refresh"/"Checking…" (231-260). Reads /healthz directly (72-74).
- "COMPANY MAILBOX (SMTP)": "SMTP host" (pre-filled smtp.hostinger.com), "Port" (helper "465 = SSL"), "Mailbox address (SMTP user)", "Mailbox password", "Sender display name", "Save to secure vault", "Send test email" with in-card result "Sent via … — check your own inbox (the signed-in admin address)." (269-347).
- "AI TICKET EXTRACTION": pill "key saved · <model>"/"no key saved", "Anthropic API key (sk-ant-…)", "Model" pre-filled "claude-sonnet-5" with "Leave as claude-sonnet-5 unless advised otherwise", "Save to secure vault" (359-402). No test button for AI.
- "HOW DELIVERY CHOOSES A CHANNEL": SMTP, Google Gateway, legacy webhook; "Every attempt … is recorded in Admin › System Logs › Email." (412-425).
- Feedback: validation snackbars (91-104, 138-141); success "Mailbox saved to the secure vault. The server picks it up within 30 seconds — use "Send test email" to verify." and "AI key saved to the secure vault. New quote screenshots will start extracting automatically." (126-127, 159-160); the status line refreshes itself 31 s later (128, 161).
- Findings: MINOR no AI test; MINOR "Model" free-text field invites a typo that silently disables extraction; MINOR the two Save buttons on one page are both labelled "Save to secure vault".

## B9. Google Sheets connections

Sidebar "Google Sheets" (admin_dashboard.dart:136-147), group OPERATIONS (not MANAGE), gate sheets.view. `AdminSheetsSection` (admin_sheets.dart:26-753).

```
 "Connect Sheet" --> name, link, tab, campaign, department, Auto-sync --> "Save connection"
        |                                                   ("Sheet connection saved.")
        v   (nothing prompts the next step)
 row icon "Column mapping" --> headers fetched (no spinner) --> map 7 fields --> "Save mapping"
        |
        v   (nothing prompts the next step)
 row icon "Test connection (reads, writes nothing)" --> "Connection OK — <name>" dialog
        |
        v
 "Sync now" / "Sync all now" / server every 5 minutes / browser every 5 minutes while open
```

- Toolbar "Google Sheets Integration", "Campaign sheets connected to Leads & CRM — the server imports new rows every 5 minutes, even with this screen closed." (207-213). Actions: "API key set"/"Add API key" (owner), "Sync all now", "Connect Sheet" (214-244). Empty "No sheets connected yet" + "Connect your first sheet" (249-263).
- Row: pills "auto-sync"/"manual"/"off" and "sync error"/"never synced"/"connected"; subtitle campaign, department, "N lead(s) imported", "last run: N new, M known", "last sync <time>", the error (308-343). Six icons: test, sync, "Column mapping", "Edit", "Disable"/"Enable", "Remove" (344-416). Disabled icons explain "Needs Sheets · Run syncs (or CRM · Edit)" (350, 357).
- Feedback: sync snackbar ""<name>": N new lead(s) imported, M already in CRM…" or browser-fallback wording or "Sync failed: …" (93-107); test dialog shows tab, rows, would-import, mapping in effect, "Nothing was written — this test is read-only." (136-178). Remove: confirm "Remove sheet connection?" and ""<name>" disconnected." (401-412). Enable/Disable toggle: one tap, no confirmation, no snackbar (383-388).
- Findings: MAJOR connecting is three separate actions with no guided sequence; a newly saved connection shows "never synced" and the operator has to discover the mapping and test icons. MINOR a browser timer also syncs every 5 minutes while the screen is open (59-61) on top of the server's schedule. MINOR "Add API key" dialog text is about LEGACY vendor sheets (436-444), unrelated to this campaign-lead screen.

## B10. System Logs and delivery health

System Logs: sidebar "System Logs" (admin_dashboard.dart:246-248), owner only. `AdminSystemLogs` (admin_logs.dart:63-430).
- Toolbar "System Logs", "Every email attempt, Gateway action, and staff notification delivery — with the exact failure reason when something did not go out.", chip "Failures only" (88-99). Tabs "EMAIL", "GATEWAY JOBS", "NOTIFICATIONS", "INTERNAL QUEUE" (108-113). Newest 120 per tab, no paging, no search, no date filter (44-48).
- Rows: tick or error icon, title, meta time "d MMM, HH:mm:ss", red detail on failure (145-186). EMAIL: "<to> · <subject>", "<via> · <time>" (218-225). GATEWAY JOBS: raw action id "· <by>", status, "Still running — the result lands here when the Gateway answers." (262-271). NOTIFICATIONS: event · priority, "To: N people — …", "WhatsApp: N ok · M failed", per-failure masked phone and Twilio error, "HELD (…) until …", "retrying after …", "GAVE UP after N attempts", "not processed yet" (333-366). INTERNAL QUEUE: body, "sent"/"queued" (419-427).
- Empty notes: "No failed emails on record. 🎉" (211); "No emails attempted yet. Quotation emails land here the moment the desk approves a quote (Settings › integrations must have "Email customers" on)." (212-214) — Settings has no "integrations" card (B3), so this points nowhere; others at 255-258, 307-311, 415-417.
- Loading/denied are distinguished from empty on all four tabs (AsyncSection, 199-205 etc.). Good.
- No action from a log row: no "resend", no "open the quotation", no copy of the error.

Delivery health is NOT here. It is the "DELIVERY" tab inside Procurement Desk (admin_hotel_desk.dart:2385-2388, 2499) rendering `AdminDeliveryTab` (admin_delivery.dart:171-429): "Supplier health" (per vendor: "Disabled — receives nothing", "No sheet endpoint set — requests reach them by WhatsApp only, and no quote can come back", "Unknown — the last read was cut off mid-flight…", the error, "Configured, not yet contacted", "Reachable — last read …", 249-288), "Recent distributions" (50 newest; "HELD — nothing sent: …", "FAILED: …", "N delivered · M failed · K unconfigured · master sheet …", 384-424), "Recent pulls" (40; "N suppliers checked · M new quotes", 328-363).
- Findings (delivery): MAJOR loading, denied and empty all render the empty notes because the three streams use `?? const []` (176-180), so a person without read access is told "Nothing distributed yet. This fills in once the Cloud Functions are deployed and a request comes in." (209-211) — the exact flattening System Logs fixed. MAJOR "No suppliers yet. Add them under Vendors." (195): the sidebar "Vendors" is the ACCOUNTING party book (A7), not the procurement supplier list where `sheetWebhookUrl` lives. MINOR "The server pulls on the schedule set in Vendor pipeline › Pull every." (225-226) names a label that does not exist: the setting is "Pull frequency" (vendor_pipeline_dialogs.dart:453) in the "Vendor pipeline" panel of Procurement Desk (procurement_settings.dart:129), which has no sidebar entry (corrected on verification: was only "names a place with no sidebar entry").

"Did it go out?" is answered in five places today: System Logs (4 tabs), Procurement Desk › DELIVERY, Vendor WA Templates coverage panel, Twilio "Send test message", Email & AI "Send test email" and status line.

---

# C. FRICTION RANKED

Blocker = money ends up wrong or a person cannot finish the job; Major = a person gets lost, repeats work, or cannot tell whether it worked; Minor = confusing or untidy.

## Blockers (7)
1. Unposted invoices are the normal case for every non-Accounts department and no screen lists them or can post them (A1; admin_providers.dart:1267-1271, 1300-1303; no reader of `ledgerPending` in lib/).
2. Six doors post a sale and three post a receipt, with no check across doors; the realistic path from blocker 1 doubles revenue (A3).
3. File Costing "From Booking" pre-ticks "Also post the Sale voucher" for website bookings that are usually also invoiced (A11; admin_finance.dart:2125, 2141-2143).
4. Statements open with "Visas only" ON, so every non-visa customer statement and its PDF show payments without sales (A8; finance_statement.dart:69, 247-248).
5. Re-creating a staff login that already exists shows "User created" with a temporary password that does not work (B2; admin_staff.dart:44-47, 915-923).
6. Voucher register toolbar is one Row of about eight controls: unusable at 390px, and it is the only place to approve or void (A2; admin_finance.dart:482-594).
7. Tax & Charges and Document Branding are shown to every Accounts user but usable only by the owner, with a lock message that sends an Accounts Admin to ask themselves (A14/A15; admin_finance_saas.dart:658-662, 923-927, 39-45).

## Major (selected, 30) (corrected on verification: was "selected, 26"; the first pass listed 27, and 3 are added on verification)
- No part-payment action; "Mark paid › receipt" always takes the full balance (A1).
- Sales agents are offered "Mark paid › receipt" and it always fails with a raw exception (A1).
- Invoice KPIs company-wide over a department-scoped list (A1).
- Saving a voucher shows no confirmation and no reference (A2; admin_finance.dart:1473).
- Approver self-approval; approve is one click with no feedback; no approval queue (A2, A3, A16).
- No voucher detail and no edit; void is the only correction (A2).
- No party on journal lines; two journal tools with different rules (A4).
- Reconciliation has no statement date, no finish step, no saved record; ticks fail silently; "Difference" hides its sign (A6).
- Parties duplicate silently and there is no merge; two different statements per party row (A7).
- Statements: customer picker with no search over a list full of near-duplicates; a sale-posting import on the statements screen (A8).
- Reports read data that may not have loaded and show zero without saying so (A10).
- Four different profit figures (ledger, files, bookings, service costing) with no label saying which is the books (A10, A11, A12, A13).
- File Costing: costs never reach the ledger; Save File fails silently (A11).
- Seven of fourteen finance permissions are enforced nowhere (corrected on verification: was "Four of fourteen ... not enforced by the screens they name"); default-open when no Finance Users record exists; "Account enabled" off disables nothing [added on verification] (A16).
- Finance Dashboard shows totals but none of the waiting work (A17).
- Suspended accounts see "Awaiting access … hasn't been assigned a department yet" (B1).
- Forced password change can strand the person on the same screen with no message (B1).
- Onboarding needs two screens and two permission systems (58 + 14) (B2).
- Staff record write failure and suspend toggle give no feedback (B2).
- Settings: switches that save on Save next to a switch that saves on toggle; two saves fail silently (B3).
- Three places silence a WhatsApp event (Settings mute, matrix, template switch) (B3, B4, B5).
- Notification matrix row needs 462px plus the label; closing discards edits without asking (B4).
- WhatsApp Templates: one Save for 20 forms, silent on failure, edits lost on navigation (B5).
- Vendor WA Templates: register and delete have no error handling (B6).
- Twilio: changing the CEO number requires re-entering the Account SID and Auth Token (B7).
- Google Sheets: connect, map, test are three unconnected actions (B9).
- Delivery health shows loading/denied as empty and sends people to the wrong "Vendors" (B10).
- [added on verification] A failed write after the voucher is saved reports "Voucher failed" and a second Save posts it twice under a new number (A2).
- [added on verification] Journal success page says "posted" for entries saved as PENDING (A4).
- [added on verification] File Costing "From Booking" offers pending and cancelled website bookings with no status shown (A11).

## Silent outcomes (no message on success, failure, or both), 18 actions (corrected on verification: was 15)
Save File (admin_finance.dart:2765-2772), Currency Rates save (admin_settings.dart:51-64), Notification settings save (686-704), WhatsApp templates save (admin_whatsapp_templates.dart:55-78), reconciliation tick (admin_reconcile.dart:168-173), vendor template register (admin_wa_vendor_templates.dart:459-467), vendor template delete (874-877), staff record write (admin_staff.dart:851-941), forced-password flag write (admin_screen.dart:660-673), invoice detail Delete (admin_invoices.dart:790-791), logo reset (admin_settings.dart:299-307), staff suspend toggle (admin_staff.dart:298-301), voucher approve (admin_finance.dart:804-806), sheet enable toggle (admin_sheets.dart:383-388), card payments switch (admin_settings.dart:225-227). [added on verification] voucher save success (admin_finance.dart:1473, named in the Summary and A2 but missing here), customer/vendor save success (admin_finance.dart:1955), user edit success (admin_staff.dart:912-913).

## Phone width (390px) breakpoints found in this range
Voucher toolbar Row (admin_finance.dart:482-594); Parties toolbar Row (1539-1584); Statements header Row (finance_statement.dart:183-277); Finance Dashboard two-panel Row (admin_finance.dart:278-311); Bank & Cash header Row (134-150); invoice editor four-box adjustments Row (admin_invoices.dart:1089-1122); file dialog rows with fixed 160px fields (admin_finance.dart:2552-2624); notification matrix rows (admin_notify_matrix.dart:186-262); user editor Department/Role/Active Row (admin_staff.dart:652-708); report dialogs whose tables do not scroll sideways (admin_finance.dart:3613-3650).

# D. HAND-OFFS THAT SHOULD BECOME ONE CLICK

| # | Today (steps and screens) | One click |
|---|---|---|
| 1 | Sales invoice "SAVED, but NOT posted" > Accounts finds it somehow > opens > "Edit" > "Save invoice" | "Not in the books" filter + "Post to ledger" on the invoice for Accounts |
| 2 | Part payment: open invoice > "Edit" > change "Paid amount (advance)" > Save (or post a separate Customer Receipt voucher that never touches the invoice) | "Record payment" with amount, method and account on the invoice |
| 3 | Approver scrolls Vouchers for red "PENDING" pills > tick each | "Awaiting approval (N)" queue with Approve / Return, and a count on Finance Dashboard |
| 4 | Booking CRM "Booking reports" > "No invoice raised" > note the booking > Invoices & Receipts > "New Invoice" > retype | "Raise invoice" from the booking, prefilled (the editor already accepts prefills, admin_invoices.dart:851-857) |
| 5 | Customer row tap (ledger dialog) vs document icon (Statements generator, Visas only) | One "Statement" per party, all departments by default |
| 6 | User Management "Create User" (Accounts) > copy password > Accounting "Finance Users" > "Add Finance User" > pick the same email | Finance role chosen inside Create User when department is Accounts & Finance |
| 7 | "User created" > "Copy" > paste into WhatsApp by hand | "Send invite" (email or WhatsApp) with the sign-in link |
| 8 | "Connect Sheet" > find "Column mapping" icon > find "Test connection" icon | One guided connect: link > map > test > turn on |
| 9 | Reconcile by ticking, write the closing balance somewhere else | "Finish reconciliation" saving statement date, closing balance and the ticked set |
| 10 | System Logs failure > read the error > go find the quotation or request elsewhere | Failure row links to its source with "Retry/Resend" where the gateway already supports it |
| 11 | File Costing "From Booking" posts its own sale | Link the file to the booking's existing invoice; post nothing new |
| 12 | Delivery health "Add them under Vendors" > staff open ACCOUNTING Vendors (wrong list) | Link straight to Procurement Desk > VENDORS > that supplier |
| 13 | Finance Dashboard tile is static | Each tile opens its filtered list (Receivable > Receivables Aging, etc.) |
| 14 | Silence one event: Settings chip, matrix checkbox, or template switch | One per-event control in one place |
| 15 | Change CEO WhatsApp: Twilio screen (re-enter secrets) or Settings card | One field, one place |

# E. HARD CONSTRAINTS TOUCHED BY THESE SCREENS (the redesign must not change)

- Numbering formats: invoices `docNumber('MF-INV')` and `MF-INV-B2B` (admin_invoices.dart:38-39), receipt number = invoice number with INV replaced by RCP (admin_providers.dart:1780, also looked up at 1432), auto-voucher suffixes `-ADV`, `-TAX`, `-REFUND` (admin_providers.dart:1562, 1700; admin_finance.dart:2309), manual vouchers `MF-VCH` (admin_finance.dart:1434), booking import `MF-FILE` / `MF-VCH-BK` via stableImportRef (2195, 2241), files `MF-FILE` (2741), journals `JV` (admin_journal.dart:91), visa import `MF-IMP` (finance_statement.dart:613-616). Delete, cancel and dedupe find vouchers by these refNo prefixes (admin_providers.dart:1620-1624, 1650-1654); changing a label is fine, changing a number is not.
- Money rules: receipt = full remaining balance (admin_providers.dart:1826); refund debits Accounts Receivable and credits the account the money came into (1680-1713); vouchers carry `approved` from the poster's own approve right (admin_finance.dart:1452; admin_journal.dart:101, 116); FX amount x rate must agree with PKR exactly as the rule does (`fxAgreesPkr`, admin_finance.dart:1356-1365); tax is posted as a separate journal to Taxes Payable, not as revenue (2288-2313; tax-split card admin_finance_saas.dart:1102-1266). Any new "Record payment" (D2) or "Post to ledger" (D1) must call the existing repo paths, not new maths.
- Backend contract (POST /admin/gateway actions used here): testWhatsApp (admin_twilio.dart:148), testEmail (admin_email_ai.dart:175), testWaTemplate, validateWaTemplate, previewWaVariables, validateWaTemplates, createWaTemplates (admin_wa_vendor_templates.dart:92-279), syncLeadSheet with optional dryRun (lib/data/sheets/sheets_sync.dart:212-219). Also GET /healthz read directly (admin_email_ai.dart:72-74).
- Documents: invoice/receipt PDF `printInvoicePdf` (admin_invoices.dart:660-661, 727-728), statement PDF `openPartyStatementPdfInTab` / `downloadPartyStatementPdf` (finance_statement.dart:243-273), per-voucher PDF `VoucherPdfDownloadButton` (admin_finance.dart:793-797), generic `exportPdf` reports. Document Branding keys (terms, invoiceFooter, receiptFooter, signatureLabel, quotationTerms, quotationFooter, quotationValidity, footerAddressLine, footerContactLine; admin_finance_saas.dart:1045-1057) feed the Premium and Simple themes. Restyle the form; do not change keys or PDFs.
- Print language gate (lib/core/utils/export/print_language.dart): not used by any screen in this range (only quotation/admin_quotation_builder.dart imports it).
- Glyphs: this range already uses "›" (U+203A) as its arrow (e.g. "Mark paid › receipt", admin_invoices.dart:703) and "‹" in the voucher title fallback (admin_finance.dart:736). Keep to these. "»" appears once in Email & AI help text (admin_email_ai.dart:277); the emoji in "No failed emails on record. 🎉" (admin_logs.dart:211) is exempt from check_glyphs.mjs (emoji range rule) but is out of tone for the redesign.
- Toolbars: several Rows here (C, phone list) are the exact shape check_toolbars.mjs describes; the redesign uses Wrap or Expanded throughout.

# F. CROSS-REFERENCES [added on verification]

The first pass cited no screen, problem, owner-question or keep-list id. These are the ids that cover the same ground; each was looked up in audit/INDEX.json, BF-business-flags.md or KP-keep-list.md and its title matches the point made here.

- Screens (INDEX.json, `nav_section`): Invoices & Receipts G11-S1 to G11-S6 (list, delete confirm, quick view, detail, "Payment received via", cancel); Vouchers G10-S3 to G10-S7 and G04-S21 (per-voucher PDF); Posting Center G11-S9; Journal Entry G11-S25, G11-S26 ("Journal <ref> posted"), G11-S27, G11-S30; Bank & Cash G10-S2; Bank Reconciliation G11-S28; Customers G10-S9; Vendors G10-S10; Statements G11-S21, G11-S23, G11-S24, G11-S29; Chart of Accounts G10-S18, G10-S19; Reports & Statements G10-S21 to G10-S23; File Costing G10-S14 to G10-S17; Service Costing G11-S11, G11-S12; Tax & Charges G11-S13 to G11-S17; Document Branding G11-S18; Finance Users G11-S19, G11-S20; Finance Dashboard G10-S1, G10-S25, G10-S29; User Management G14-S1 to G14-S6; Settings G14-S8 to G14-S11 and the matrix G01-S23 / G07-S18; WhatsApp Templates G07-S14, G07-S15; Vendor WA Templates G07-S10 to G07-S13; Twilio G07-S16, G07-S17; Email & AI G14-S16 to G14-S20; Google Sheets G14-S21 to G14-S26; System Logs G02-S21 to G02-S25.
- Owner questions: BF-22 (sales invoices never posted, nothing lists them: A1, C blocker 1), BF-23 (six sale doors, three receipt doors: A3, C blocker 2), BF-24 (part payments: A1), BF-29 (four profit figures: A10), BF-35 (approvers' own entries approved automatically: A2, A16), BF-38 (vouchers cannot be edited: A2), BF-39 (date limits differ: A4), BF-41 (Bank Book; its "Meezan Current" wording carries the same error corrected in A10), BF-42 (reconciliation lists only approved entries: A6), BF-45 (statements open on visas only: A8, C blocker 4), BF-52 (re-created login shows a password that does not work: B2, C blocker 5), BF-55 (permission ticks that change nothing, including "Account enabled": A16), BF-56 (no Finance Users record means full rights: A16), BF-123 (console settings never reach the live website, widened on 3 December: B3).
- Keep list: KP-107 (voucher currency rule, the live conversion line: Summary 17, E), KP-108 (void keeps the voucher and asks first: A2), KP-113 (statement and report PDFs: E), KP-119 (invoice save says "saved and posted" or "SAVED, but NOT posted": A1), KP-120 (tax posting repair dry run: A14, Summary 17), KP-121 (Document Branding fields feed every PDF: A15, E), KP-122 (visa CSV import skips references already in the ledger: A8), KP-123 (reconciliation ticks saved per voucher: A6), KP-149 (Settings mute banner and Marketing & Tracking read-back: B3), KP-153 (Twilio sender change asks first: B7), KP-154 (System Logs loading, denied and empty told apart: B10), KP-158 and KP-159 (sign-in wording and forced password change: B1).

# How this study was verified

Every cited path:line in sections A to E was opened in the current code (read-only; no build, no test). Method: each screen file was read at the cited lines; repository methods were followed into lib/features/admin/admin_providers.dart, lib/data/ (finance_providers.dart, invoice_cancel.dart, import_dedupe.dart, models/finance_models.dart, models/permissions.dart, models/notify_events.dart, models/notification_templates.dart) and firestore.rules where a claim depended on what the database allows; counts (16 ACCOUNTING entries, 12 Posting Center tiles, 15 report cards, 58 permissions in 14 modules, 14 finance permissions, 36 notification events, 20 WhatsApp templates, 8 vendor events, 462px matrix row) were recounted from the code.

- Cited lines re-read: 289 lines of the study carried a path:line citation.
- Confirmed as written: 279 of them (label text, line numbers within a few lines, and behaviour); the other 10 are the corrections below.
- Corrected: 10 distinct claims on 10 of the cited lines, marked 20 times "(corrected on verification: was ...)" because several repeat in the Summary, the section and C: finance permissions unchecked (4, now 7 of 14); vendor statements (reachable from the Vendors row); silent outcomes (15, now 18); majors listed in C (26, now 27); party matching (phone first, then name; call sites 1453, 1668, 1817); cross-door dedupe (one accidental exception); Bank Book (it includes Cash in Hand); user editor field order; the mute comment (a date, not "for days"); the "Pull every" label (does not exist; "Pull frequency").
- Added: 4 majors (voucher double post after a failed follow-up write, journal "posted" while PENDING, From Booking offers any booking status, "Account enabled" does nothing), 10 minors, 2 screen facts (invoice quick view, "Invoice not saved" message), the BF-123 answer to the Settings question, 3 silent outcomes, and section F; 26 "[added on verification]" marks.
- Removed: none.
- Ids: the first pass cited 0 screen, problem, BF or KP ids; the 14 BF ids, 13 KP ids and the screen ids now in section F were each checked against INDEX.json, BF-business-flags.md (BF ids now run to BF-159; BF-123 read in its widened form) and KP-keep-list.md.
- Knock-on outside this file (not edited here): BF-41 repeated the "Meezan Current" claim (corrected in the register on 3 December); BF-55 already states seven unchecked rights and the unread "Account enabled" switch, which agrees with the corrected A16.
