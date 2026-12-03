# Money and numbering flags. src = indexes into INDEX.json business_flags.
F = []
def add(**k): F.append(dict(sec='money', **k))

add(key="resave", title="Correcting a saved quotation and pressing Save gives it a second number",
 src=[41], xwhere=["functions/quotation-native.js:1084", "docs/admin-redesign/audit/FA-flow-sales.md:268"], xrel=["FA F1"],
 today="An agent opens a saved quotation with 'Open / Edit', changes something and presses 'Save quotation' (or Ctrl+S). The builder sends no quotation number on that save: the number is passed only on the retry path (`retryQuotationNo: retryNo`, admin_quotation_builder.dart:641) and the save body has no number field (quotation_adapter.dart:236). The server issues a new MFLY number whenever none is sent (functions/quotation-native.js:1084). So every correction, and every payment added after the first save, produces a new quotation number.",
 why="It may be intended: in the old Google Sheets system each save may have been a new frozen version. But the screen's own warnings speak of 'replacing' and 'saving over' the saved quotation, and the server has an update path this screen never reaches.",
 risk="The customer can hold two quotations with different numbers and different prices for one trip. The list and the KPI strip count the trip twice. A booking or voucher can be raised against the old number while the agent works on the new one.",
 question="When an agent corrects a saved quotation and presses Save, should it keep its number?",
 opts=["Yes: keep the same number and update the saved quotation", "No: a new number each time (as today), and the screen must say so before saving", "New number, but the old quotation is marked as replaced by the new one"])

add(title="Payments typed into a quotation never reach invoices, receipts or the books",
 src=[50], xwhere=["lib/features/admin/booking_detail.dart:264"], xrel=["FA F4"],
 today="On the builder's 'Payments & review' step an agent records a payment (date, one of 'Bank transfer' / 'Cash at office' / 'Other', reference, PKR amount); it is saved inside the quotation (admin_quotation_builder.dart:2443), can be removed with one click, and 'Remaining Balance (PKR)' can go below zero. Nothing copies it to Invoices & Receipts or to the ledger; only Invoices & Receipts posts money to the books (booking_detail.dart:264-267, see FA 'Ledger money rule'). Storing a payment added later needs a re-save, which issues a new number ({BF:resave}).",
 why="It mirrors the old Sheets form, where the quotation carried its own payment list. It may be meant as a sales-side note only. But it is a second place to record money, beside receipts and vouchers, and the agent is not told it is not in the accounts.",
 risk="An agent records PKR 100,000 received on the quotation and believes the customer is marked as paid; Accounts never sees it, the customer's statement shows the full amount owed, and the customer may be chased for money already paid (or the money may never be banked against the right sale).",
 question="Should the quotation keep its own 'Payments' list?",
 opts=["Keep it as a note only, clearly labelled 'not in the accounts'", "Replace it with a 'Record payment' button that goes through the invoice and receipt (no new posting route)", "Remove it from the quotation"])

add(title="Lines on steps hidden by a type change still count in the price and print",
 src=[43],
 today="Totals, the saved quotation and the PDFs use all four line lists whatever the current quotation type; the type only decides which builder steps are visible (admin_quotation_builder.dart:569, steps at 1315-1330). An agent who starts an 'Umrah Full Package', adds hotels, then switches the type to 'Visa only' still has the hotel lines in the total and on the PDF, but can no longer see the step that holds them.",
 why="It may be deliberate so that nothing an agent typed is deleted silently. It may also be an oversight.",
 risk="A customer receives a visa-only quotation whose total includes hidden hotel nights, and the agent cannot see why the price is high.",
 question="When the quotation type changes, what should happen to lines on steps that disappear?",
 opts=["Keep them, but show them and warn 'these lines are still in the price'", "Leave them out of the price and the PDF (kept in case the type is changed back)", "Ask the agent to delete them before the type changes"])

add(title="Child and infant visa lines are priced at the adult rate from the rate list",
 src=[44],
 today="When an agent picks a rate from the rate master, the ADULT rate for the quotation's client type is filled into every line (`_masterRate`, admin_quotation_builder.dart:564, used at 1742), including visa lines created as 'Child' or 'Infant'. The master's child and infant rate columns are not used. Rates already picked do not change when the client type is switched between B2C and B2B.",
 why="The desk may price children by hand on purpose. Or the child and infant columns were never wired in. Pricing math is a hard constraint, so the redesign must not change it without the owner.",
 risk="A family of two adults and two children is quoted four adult visa fees; the customer is overcharged or the agent must remember to correct each child line by hand.",
 question="When an agent picks a visa rate for a child or infant line, which rate should fill in?",
 opts=["The child or infant rate from the rate list", "The adult rate, as today (agent corrects by hand)"])

add(title="The exchange rate starts at 77 and any agent can change it, even to 0",
 src=[45],
 today="Each quotation's exchange rate starts at a fixed 77 (`QuotationPricing.defaultRoe`, admin_quotation_models.dart:530) and any staff member can change it on the quotation (admin_quotation_builder.dart:2246). Unreadable input keeps the old value; 0 is accepted.",
 why="A fixed default that agents adjust per quotation may be the agreed rule. It may also be a placeholder waiting for a daily rate from Settings.",
 risk="When the market rate moves, quotations go out at 77 unless every agent remembers to change it; a typed 0 can make foreign-currency lines worth nothing.",
 question="Where should the quotation exchange rate come from?",
 opts=["Fixed starting value 77, agents may change it (as today), but 0 is refused", "A rate the owner sets once in Settings, agents may change it per quotation", "A rate the owner sets once, agents may not change it"])

add(title="A discount has no upper limit and can make the total negative",
 src=[46],
 today="A blank discount means no discount (admin_quotation_builder.dart:2317). There is no upper limit, so the net total can go below zero (admin_quotation_models.dart:578), and the value typed for one discount type is kept when the agent switches to another type.",
 why="'Blank means none' is a documented sheet rule (V-19 D1). The missing limit and the carried value look like gaps, but they touch pricing math.",
 risk="A typing slip (50000 instead of 5000) produces a quotation with a negative or near-zero total that can be sent to the customer.",
 question="Should the console refuse a discount larger than the total?",
 opts=["Yes: refuse it with a message", "Warn but allow", "No change"])

add(title="Quotation validity is always '3 days from the save date'",
 src=[47],
 today="The builder shows 'Valid until' as the fixed text '3 days from the save date' and never sets a validity date on the quotation (admin_quotation_builder.dart:1479). The save body carries no `validUntil` (see {BF:unsaved}).",
 why="Three days may be the agency's policy, applied by the server or the PDF. Agents cannot change it for one customer.",
 risk="A group quotation that needs a week for the customer to decide shows an expiry in three days; agents may promise a longer hold verbally that the document contradicts.",
 question="Is a fixed 3-day validity right for every quotation?",
 opts=["Yes, always 3 days", "Default 3 days, agent may change it per quotation (needs a stored field: backend decision)"])

add(title="Pressing 'Issue voucher' again on a quotation booking takes a new voucher number every time",
 src=[62], xwhere=["lib/data/admin_api.dart:119"],
 today="Each press of 'Issue voucher' on the quotation BOOKINGS / VOUCHERS tab calls the server, which allocates a new MFLY-VCH number every time and marks it 'Re-issued' (functions/quotation-native.js:1453-1460; caller admin_quotation_bookings.dart:525). The other two voucher routes (Procurement Desk and Booking CRM) are deliberately idempotent: 'every press after the first returns the same number' (admin_api.dart:119-122).",
 why="Re-issue with a new number may be the Sheets system's rule for a corrected voucher. But it is the opposite of the rule on the other two voucher routes.",
 risk="A double click, or a second agent pressing the button, gives the same customer two hotel vouchers with different numbers; the hotel may treat them as two bookings.",
 question="Should pressing 'Issue voucher' again for the same quotation booking give a new voucher number?",
 opts=["No: return the voucher already issued (same as the other two routes)", "Yes, as today, but ask 'Issue a replacement voucher?' first"])

add(title="Booking, invoice and request numbers are made in the browser and can clash or skip",
 src=[163, 216, 138], xwhere=["lib/data/doc_numbers.dart:49"],
 today="Booking CRM numbers are made in the browser as MF-BKG-YYMMDD-SSSSSR, the seconds of the day plus one random digit (booking_quick_add.dart:620; doc_numbers.dart:49-74), and used as the record id, saved with merge. Invoice numbers use the same scheme, `docNumber('MF-INV')` (admin_invoices.dart:38). Procurement request numbers MF-REQ are taken from a counter before the request is written (new_request_dialog.dart:145), so a failed save leaves a gap.",
 why="Numbering formats are a hard constraint and must not change. The scheme avoids a server round trip. But two bookings saved in the same second by two agents collide one time in ten, and the second is merged into the first.",
 risk="Two agents saving at the same second: the second customer's booking silently overwrites fields of the first. Accountants see invoice numbers that are not in order and request numbers with gaps, and may ask whether documents were deleted.",
 question="Is the small risk of two bookings or invoices clashing acceptable, or should a developer add a check that refuses a number already in use (format unchanged)?",
 opts=["Add a 'number already used' check, keep the format", "Accept the risk as it is"])

add(title="Approving a supplier quote posts a vendor bill that the approver may not be allowed to post, and the message always says 'vendor bill posted'",
 src=[81, 102], xwhere=["firestore.rules:641", "lib/features/admin/admin_providers.dart:469"], xrel=["G06-P2", "FB 5c"],
 today="'Approve' on the Procurement Desk posts a vendor bill (cost of sales debit, Accounts Payable credit) through `autoPost` (admin_hotel_desk.dart:5270). The result `autoPost` returns (posted / resynced / unchanged / nothingToPost / blockedByVoid, admin_providers.dart:469-488) is not read; the success message always ends 'vendor bill posted.' Approval is offered to anyone with procurement.manage, while the ledger accepts writes only from the owner or the Accounts department (firestore.rules:641-647, 743-744).",
 why="Either approval is meant for Accounts or the owner only (then the button's gate is wrong), or desk staff are meant to approve and the bill is meant to be posted another way (then the posting step and its message are wrong). When a bill for this reference was voided, nothing is posted by design, yet staff are told it was.",
 risk="Desk staff approve a hotel quote, read 'vendor bill posted', and the supplier is never recorded as owed in the books; the supplier is paid late or not at all, and the profit report overstates profit.",
 question="Who should be able to approve a supplier quote, given that approval also writes a bill into the accounts?",
 opts=["Desk staff approve; the bill is queued for Accounts to post, and the message says so", "Only Accounts or the owner may approve", "Desk staff approve and the bill is posted for them (needs a server change)"])

add(title="Changing the approved supplier rewrites the bill already in the books",
 src=[101],
 today="The vendor bill is keyed on voucher type plus request number (admin_providers.dart:1125-1215). A rejected quote can be put back with 'Reopen' and approved after another supplier was approved (admin_hotel_desk.dart:5086-5094); the approval batch flips the first supplier to rejected (5162-5172) and the one bill is re-pointed to the new supplier (5270). The first supplier's acceptance count stays raised. A bill that Accounts has already paid or voided is rewritten or skipped without a message.",
 why="Switching supplier after approval may be a normal desk action. But rewriting a bill that may already be paid is an accounting decision.",
 risk="Accounts paid supplier A; the desk switches to supplier B; the bill now names B with B's amount, and the payment to A has no bill behind it.",
 question="After a supplier has been approved, may the desk switch to another supplier?",
 opts=["Yes, but only before Accounts has paid or approved the bill, and Accounts is told", "Yes, any time (as today)", "No: cancel and start a new request"])

add(title="After approval, failures to save the selling price and the private costing are hidden",
 src=[80, 103], xwhere=["tool/rules/costingprivacy.test.mjs:57"],
 today="After the approve batch, three writes end in `.catchError((_) {})`: the supplier's acceptance tally (admin_hotel_desk.dart:5180-5185), the private costing record (5212-5222) and the selling price on the request (5223-5228). The success message 'approved — selling … published to the customer tracker, vendor bill posted.' is shown whether they landed or not.",
 why="The comment treats the tally as a statistic that must not undo an approval, which is reasonable. For the selling price it is less clear: the quotation PDF and email read that price first (234-239). The write shape is pinned by tool/rules/costingprivacy.test.mjs.",
 risk="The selling price write is refused; the desk is told the price was published; the customer's tracker and the quotation PDF keep the old price.",
 question="If the selling price could not be saved after an approval, should the screen say so?",
 opts=["Yes: show a clear warning and a 'Try again' (no change to what is written)", "No change"])

add(title="With no price comparison, the selling price is the supplier's cost with no margin",
 src=[104],
 today="When no comparison result exists for a quote, approval sets the selling price to `applyMargin(costPkr, const MarginRule())`, the supplier's cost with an empty margin rule (admin_hotel_desk.dart:5148).",
 why="The comment at 117-119 says an empty policy means selling at the supplier's own rate, so this may be the intended fallback. Pricing math is a hard constraint.",
 risk="A quote approved in this state is sold to the customer at cost; the agency earns nothing on it and nobody is warned.",
 question="If no margin applies, should approval stop and ask for a selling price instead of selling at cost?",
 opts=["Yes: ask for a selling price", "No: sell at cost as today, but show 'no margin applied' in the approval box"])

add(title="Bills for services the console does not recognise are booked as Hotels cost",
 src=[82, 105],
 today="The vendor bill's department is chosen from the request's service: transport to Transport; flight and groupTicket to Ticketing; umrah and hajj to Umrah; visa to Visas; tour to Tours; anything else, including groundHandling, to Hotels (admin_hotel_desk.dart:5240).",
 why="A safe default may have been intended. It decides which cost-of-sales account is debited.",
 risk="Ground-handling and any new service's costs appear as hotel costs; hotel profit looks worse and ground-handling profit cannot be seen.",
 question="Which department should ground-handling bills (and any unknown service) be booked to?",
 opts=["Hotels, as today", "Umrah", "A separate 'Other' line the owner names"])

add(title="Automatic approval sends the customer a price with nobody checking and posts no vendor bill",
 src=[133], xwhere=["docs/admin-redesign/audit/FB-flow-procurement.md:127"], xrel=["FB 5d"],
 today="The vendor pipeline setting 'autoSendQuote' lets the server approve and deliver the first usable supplier quote with the service margin applied; 'Held visibly if no margin is configured' (vendor_pipeline_dialogs.dart:996). It is off by default. The automatic approval posts no ledger entry; only the desk's own 'Approve' does (admin_hotel_desk.dart:5270-5281; FB step 5d).",
 why="It is a stated business option. But a customer price with no human review, and an approval that leaves no supplier bill, differ from the manual path.",
 risk="With auto-send on, sales go out with no supplier bill in the books; the payable is missing until someone notices.",
 question="If auto-send is switched on, should an automatic approval also record the supplier bill like a manual one?",
 opts=["Yes (needs a server change)", "No: Accounts records it by hand, and the desk shows 'bill not posted' on those requests", "Keep auto-send off and hide the switch"])

add(title="Cancelling a procurement request tells no supplier and leaves the bill in the books",
 src=[109], xwhere=["docs/admin-redesign/audit/FB-flow-procurement.md:213", "lib/features/admin/procurement_settings.dart:105"], xrel=["FB Cancel"],
 today="'Move to:' › 'Cancelled' asks first and says it 'does not notify vendors — release any held space separately' (admin_hotel_desk.dart:4177). It updates the customer's tracker only. The supplier status 'REQUEST CANCELLED' exists (procurement_settings.dart:105) but nothing in the console sends it, and cancelling does not reverse the vendor bill posted at approval.",
 why="Stated openly on screen, so it may be a known manual step. It is a place where money can be lost.",
 risk="A hotel held after 'Need booking' is never released and charges a no-show; the cancelled request's bill stays owed in the books.",
 question="When a request is cancelled after a supplier was approved, what should the console do?",
 opts=["Offer to message the supplier and to reverse the bill, both confirmed by staff", "Only warn, as today"])

add(title="'Need booking' and 'Payment received' can be sent in any order, and twice",
 src=[100, 123], xwhere=["server/app.js:179"], xrel=["G05-P53", "G05-P55"],
 today="Both buttons are enabled whenever a quote is approved and the user holds procurement.manage (admin_hotel_desk.dart:4109-4112, 4131-4134): before a booking is filed, after one is filed, and after the document is issued. They are not in the server's one-at-a-time list (server/app.js:179-196) and the button stays live while the call runs (4455). The confirmation calls the issue step not reversible (4411-4412).",
 why="Freedom for an experienced desk may be intended. Whether the server refuses a repeat was not checked.",
 risk="The supplier is told 'payment received, issue now' before being asked to hold, or twice, and issues two tickets or two hotel confirmations that must be paid.",
 question="Should 'Payment received' be possible only after 'Need booking', and each only once per approved quote?",
 opts=["Yes: enforce the order and once only (screen only, no server change)", "Order not enforced, but a second press asks 'already sent at <time>, send again?'", "No change"])

add(title="Amounts typed with decimals or commas are saved as a different number",
 src=[98, 84, 246], xrel=["G10-P34", "G11-P61", "G11-P4", "G11-P54", "G10-P6"],
 today="'Set final rate' removes every non-digit, so '185000.50' is saved as 18500050 and '185,000.00' as 18500000, and the result is published to the customer's tracker (admin_hotel_desk.dart:4078). The manual vendor-sheet sync strips every non-digit from a rate ('1,500.50' becomes 150050, 400). A lead's deal value does the same: '1.5 lakh' saves 15 and 'Rs 450,000.50' saves 45000050 (admin_leads.dart:1354). Elsewhere the opposite happens: invoice 'Price PKR' typed as '85,000' is read as 0 (G11-P61).",
 why="Whole rupees are intended and the vendor-sheet rule is a documented legacy contract. But a decimal point turns a price into one a hundred times larger, and a comma can turn it into nothing.",
 risk="A customer's tracker shows Rs 18,500,050 for a Rs 185,000 hotel; marketing ROI uses a deal value 100 times too high; an invoice line is saved at zero.",
 question="When staff type an amount with paisa or with commas, what should happen?",
 opts=["Accept commas, round paisa to whole rupees, refuse words (same rule on every money box)", "Refuse anything that is not a plain whole number, with a message", "No change"])

add(title="The Margins & currency form can delete stored rates or save zero margins",
 src=[86, 97], xrel=["G05-P60"],
 today="In 'Margins & currency', a blank or unreadable currency box is saved as a deletion (`FieldValue.delete()`, admin_hotel_desk.dart:2099); SAR, USD and AED are pre-filled with 74, 278 and 76 when nothing is stored (1873-1879). The saved rules are read once (1726); if they have not loaded when the form opens, the form is blank and Save writes 0 for the house default and every service.",
 why="'Blanked = REMOVED' is deliberate. The zero-save looks like a loading bug, not a pricing decision. The conversion and margin maths must not change.",
 risk="An owner opens the form on a slow connection and presses Save: every service margin becomes 0 and the next quotations go out at cost; or a stored SAR rate is deleted and SAR quotes cannot be approved (see keep list: no rate, no approval).",
 question="May the redesign make this form wait for the stored values before it can be saved, and ask before deleting a currency rate?",
 opts=["Yes (no change to the maths)", "No"])

add(title="A supplier deal of exactly 0% cannot be set, and a typo removes the deal",
 src=[87],
 today="Removing a supplier deal writes `{'kind': 'percent', 'value': 0, 'roundTo': 0}` instead of deleting it, and a margin of 0 is treated as 'no rule' (admin_hotel_desk.dart:2087); unreadable text is also turned into 0 (1846).",
 why="Deliberate per the comment. But a real 0% deal cannot be expressed, and a typo silently removes a rule.",
 risk="An agreed 'sell at cost' deal for a partner falls back to the house margin; a mistyped deal quietly disappears.",
 question="Do you ever need a supplier deal of exactly 0% margin?",
 opts=["Yes: 0% must be possible (needs a different stored value: developer decision)", "No: 0 means 'no deal' (as today), but the screen should say so"])

add(title="Which screen owns a service's margin is unclear",
 src=[96, 132], xwhere=["lib/data/models/margin.dart:205"],
 today="The margin used is: the supplier's deal, else the Margins panel's service rule, else the service registry's 'Margin %', else the house default (margin.dart:205-216). The Margins form is pre-filled from that combined result, and 'Save' writes every service row back as an explicit rule (admin_hotel_desk.dart:1746, 2078-2080). After one Save, later edits to 'Margin %' in the vendor pipeline panel (vendor_pipeline_dialogs.dart:145) no longer apply to that service. An unreadable 'Margin %' is stored as 0.",
 why="The order of precedence is intentional and tested; the screens do not show it. The Save turning a registry value into an explicit rule may be unnoticed.",
 risk="The owner changes Umrah's 'Margin %' in the pipeline panel to 12%; quotations keep using the 10% the Margins form saved months ago.",
 question="Which one screen should own each service's margin?",
 opts=["The Margins & currency form only (the registry box becomes read-only)", "The vendor pipeline 'Margin %' only", "Keep both, but each shows which value is actually used"])

add(title="Invoices raised by sales staff are never posted to the books, and nothing lists them",
 src=[], xwhere=["lib/features/admin/admin_providers.dart:1267", "lib/features/admin/admin_providers.dart:1300", "lib/features/admin/admin_providers.dart:1320", "lib/features/admin/admin_invoices.dart:721", "docs/admin-redesign/audit/FC-flow-accounts-admin.md:105"], xrel=["FC A1"],
 today="Every selling department may create invoices, but only the Accounts department may write ledger entries (admin_providers.dart:1267-1271). A sales, Umrah, visa or ticketing agent's invoice is saved with the red message 'Your account can raise invoices but cannot post to the ledger — only the Accounts department can. The invoice is saved; ask Accounts to post it.' (admin_providers.dart:1320-1322) and stamped `ledgerPending: true` (1300-1303). No screen reads that stamp; there is no 'Unposted' filter and no 'Post to ledger' button. The same agents are shown 'Mark paid › receipt', which always fails for them (admin_invoices.dart:721-723).",
 why="Keeping ledger writes with Accounts is a sound control. But the instruction 'ask Accounts to post it' has no button behind it; the only workaround is for an accountant to open the invoice, press 'Edit' and 'Save invoice' unchanged.",
 risk="Accounts posts the sale by hand through another route (Posting Center), then someone re-saves the invoice and its own sale voucher posts too: revenue and the customer's balance are doubled (see {BF:routes}). Or the sale is never posted and the customer's statement shows nothing owed.",
 question="May the redesign add a 'Not yet in the books' list and a 'Post to ledger' button for Accounts that runs the existing posting (no new calculation)?",
 opts=["Yes", "No: Accounts keeps re-saving invoices by hand"])

add(key="routes", title="A sale can be posted six ways and a receipt three ways, with no cross-check",
 src=[], xwhere=["lib/features/admin/admin_finance.dart:2125", "lib/features/admin/admin_finance.dart:1424", "lib/features/admin/admin_finance_saas.dart:69", "lib/features/admin/finance_statement.dart:625", "lib/features/admin/booking_costing.dart:5", "docs/admin-redesign/audit/FC-flow-accounts-admin.md:170"], xrel=["FC A3", "FC A11", "G10-P9", "G10-P2"],
 today="Sales reach the ledger through the invoice's own posting, the invoice advance (-ADV), File Costing 'From Booking' with 'Also post the Sale voucher (updates ledgers, P&L and receivables)' ticked by default (admin_finance.dart:2125), Vouchers 'Sale Invoice', the six '<Dept> Sale' tiles in Posting Center (admin_finance_saas.dart:69-118) and the visa CSV import (finance_statement.dart:625). Receipts: 'Mark paid › receipt', Vouchers 'Customer Receipt' (not linked to any invoice, admin_finance.dart:1424) and Posting Center 'Customer Receipt'. Each route stops its own duplicates only. booking_costing.dart:5-8 says it in its own words: 'two references for a single sale do not collide — they double the revenue.'",
 why="Several entry points may have grown up for different staff. Removing routes changes how Accounts works, which is a business decision.",
 risk="The same Umrah sale is posted by the agent's invoice (MF-INV-…) and again by File Costing (MF-VCH-BK-…): revenue and the customer's balance double, and the customer may be sent a statement for twice the amount. A receipt typed in Vouchers leaves the invoice 'unpaid', so a second accountant presses 'Mark paid › receipt' and the cash is counted twice.",
 question="Should every sale go through an invoice, with the other sale routes kept only for corrections by Accounts?",
 opts=["Yes: one route per job (invoice for sales, receipt on the invoice), others limited to Accounts with a warning", "Keep all routes, but untick 'Also post the Sale voucher' by default and warn when the same customer and amount were already posted", "No change"])

add(title="Part payments cannot be recorded; 'Mark paid' always takes the full balance",
 src=[223, 224], xwhere=["lib/features/admin/admin_providers.dart:1826"], xrel=["G11-P16", "G11-P26", "FC A1"],
 today="'Mark paid › receipt' posts a receipt for the whole remaining balance (`amountPkr: remaining`, admin_providers.dart:1826), creates a receipt document numbered by replacing INV with RCP, and sets the invoice's paid amount to the full total (admin_invoices.dart:713; admin_providers.dart:1780). An invoice saved with a paid amount that covers the balance becomes 'paid' at once with no receipt document (admin_invoices.dart:1204). The receipt rule is pinned by test/invoice_ledger_test.dart.",
 why="The full-balance receipt is intended (the advance was already posted as -ADV). But customers of a travel agency usually pay in parts, and there is no action for 'received PKR 50,000 of 200,000'.",
 risk="An accountant receiving a part payment either edits the invoice's advance (a separate posting route) or presses 'Mark paid' and records money not yet received; the customer is shown as fully paid.",
 question="May the redesign add 'Record payment' (amount, method, account) on an invoice, using the existing receipt posting?",
 opts=["Yes", "No: part payments stay as edits of 'Paid amount (advance)'"])

add(title="Lowering the advance on a paid invoice keeps it marked 'paid'",
 src=[219],
 today="Saving an edit of an invoice whose status is 'paid' keeps 'paid' even if 'Paid amount (advance)' is lowered (admin_invoices.dart:1191).",
 why="May be deliberate so an edit never un-pays a receipted invoice.",
 risk="An invoice shows PAID while a balance is still owed; nobody chases the customer.",
 question="If an edit leaves money owed on a paid invoice, should its status change back to 'part paid'?",
 opts=["Yes", "No: keep 'paid' but show the balance in red", "No change"])

add(title="Deleting a receipt removes its voucher but the invoice stays 'paid'",
 src=[221],
 today="Deleting a receipt document deletes its automatic receipt voucher, but the invoice it paid keeps status 'paid' with paid amount equal to the total (admin_invoices.dart:357). The confirmation only warns the other way round (deleting an invoice leaves its receipt).",
 why="Deletion is Super Admin only and may be meant for test data. The two records then disagree.",
 risk="The ledger says the customer owes the money; the invoice says paid; the customer is never chased.",
 question="When a receipt is deleted, should its invoice go back to 'unpaid' (or 'part paid')?",
 opts=["Yes", "No: only warn in the confirmation"])

add(title="Cancelling a part-paid invoice always refunds everything paid",
 src=[225], xrel=["G11-P17"],
 today="'Cancel invoice' refunds the full paid amount (`refundPkr: doc.paidPkr`) dated today (admin_invoices.dart:758). There is no partial refund or credit note.",
 why="May be policy (a cancellation always refunds in full). Travel cancellations often carry penalties.",
 risk="A customer who cancels with a PKR 20,000 penalty is shown a full refund owed in the books; Accounts must post a correction by hand.",
 question="When an invoice is cancelled, should Accounts be able to enter how much is refunded (with the rest kept as a penalty)?",
 opts=["Yes", "No: always a full refund"])

add(title="Imported bookings post the sale net of tax; old bookings post everything as revenue",
 src=[204], xwhere=["test/booking_tax_split_test.dart:1"],
 today="File Costing 'From Booking' posts the sale net of tax (sell minus bookingTax) and the tax as a separate journal to Taxes Payable with reference '<ref>-TAX'; bookings without a stored tax post the whole amount to revenue and show a 10-second warning (admin_finance.dart:2277). Tested by test/booking_tax_split_test.dart.",
 why="A documented money rule. It looks inconsistent for older bookings.",
 risk="If it is a bug: tax on older bookings is reported as income and under-declared.",
 question="Keep this rule as it is?",
 opts=["Yes, keep", "No: discuss with Accounts"])

add(title="Four different profit figures, none labelled as the one in the books",
 src=[208, 181, 190, 197, 226], xwhere=["docs/admin-redesign/audit/FC-flow-accounts-admin.md:320"], xrel=["FC A10", "G11-P7"],
 today="Ledger profit ('Profit & Loss', 'Sales by Department') comes from vouchers; 'Department-wise Profit' and 'Service-wise Profit' come from File Costing files, whose costs never post (admin_finance.dart:2231, 3376); the Booking CRM costing panel uses the invoice total including tax as 'Selling' (booking_costing.dart:68) while the booking reports use revenue net of tax (booking_reports.dart:654); the margin report's 'Invoiced' is net of tax while 'Received' and 'Outstanding' are gross (483-512), and its blurb says 'Where an invoice exists its total is the selling figure.' (242-243); Service Costing adds the selling price of every item but the cost of costed items only (admin_finance_saas.dart:327).",
 why="Each may be meant as a separate management view. They will not agree, and nothing says which one matches the accounts.",
 risk="The owner reads 'Margin on all files' on the finance dashboard, a different margin in Booking reports and a third in P&L, and cannot tell which is true; a booking's gross profit in its own panel is higher than the same booking in the report.",
 question="Which profit figure is the official one?",
 opts=["The ledger (P&L); the others are labelled 'estimate'", "Keep all, each labelled with where it comes from", "Merge into one profit view (bigger change, later phase)"])

add(title="Cancelled service legs still count in cost and still show on the calendar",
 src=[183, 184], xwhere=["lib/features/admin/booking_documents.dart:137"],
 today="The costing panel's PER SERVICE list includes cancelled legs, and the booking's total cost sums every leg's cost (booking_costing.dart:103-108; booking_crm.dart:856). The calendar adds check-in, check-out and deadline events for every leg without checking whether it was cancelled (booking_calendar.dart:99-143), whereas document slots skip cancelled legs (booking_documents.dart:137).",
 why="A cancelled leg's cost may be the penalty actually paid, so counting it may be right. Nothing on screen marks them as cancelled.",
 risk="A cancelled hotel leg's free-cancellation deadline keeps appearing on the calendar; staff chase a hotel that was already released. Margin looks lower than it is if the cost was refunded.",
 question="For a cancelled service leg, should its cost still count?",
 opts=["Yes (it is the penalty), and the leg is shown as cancelled; calendar hides its events", "No: leave it out of cost and the calendar"])

add(title="'Raise invoice' on a booking never links the invoice, so the booking always shows the estimate",
 src=[161, 162], xwhere=["test/booking_lifecycle_test.dart:343"],
 today="'Raise invoice' in the Booking CRM opens the invoice editor with name, phone, department and item only (booking_detail.dart:292). Nothing in lib/, server/ or functions/ writes the booking's `invoiceNumber`, so MONEY falls back to the estimate. The 'Payment outstanding' tile counts live bookings with no invoice number, not money owed (admin_booking_crm.dart:181), deliberately, and test/booking_lifecycle_test.dart:343 pins it.",
 why="The Booking CRM is meant to post nothing; not linking may be caution about a second posting path. Or it is a missing step.",
 risk="Every booking stays under 'Payment outstanding' even after it is invoiced and paid; staff stop trusting the tile and chase paid customers.",
 question="When an invoice is raised from a booking, should the booking remember the invoice number (no posting from the booking)?",
 opts=["Yes (a stored field on the booking record)", "No; and rename the tile to 'No invoice yet'"])

add(title="A booking's refund cannot be corrected, and 'Mark refund paid' moves no money",
 src=[174],
 today="Cancelling a booking needs its own permission (bookings.cancel), cannot be undone from the console, and the refund figure cannot be edited afterwards. 'Mark refund paid' records the date only and posts no money (booking_detail.dart:120).",
 why="Deliberate separation from the ledger, per the comments.",
 risk="A mistyped refund amount stays wrong for ever; Accounts must remember to post the refund separately, or the customer is paid twice.",
 question="Should staff be able to correct a booking's refund amount before it is marked paid?",
 opts=["Yes", "No change"])

add(title="A booking cannot be saved with a selling price of zero",
 src=[166],
 today="Add booking refuses a selling price of zero; the message says it is deliberate ('a booking saved with no price is one nobody chases for money') (booking_quick_add.dart:599).",
 why="Stated as intended. It also blocks a complimentary service, or a booking whose price is not yet agreed.",
 risk="Staff enter a fake price of Rs 1 for a free service, which then appears in reports.",
 question="Keep 'no zero-price bookings'?",
 opts=["Yes, keep", "Allow zero with a 'complimentary' tick"])

add(title="Home-screen money tiles leave out disabled customers and unapproved vouchers",
 src=[24, 25], xwhere=["test/dashboard_and_aging_test.dart:1"],
 today="'Outstanding' sums balances of enabled customer parties only; 'Bank & cash' sums enabled cash accounts (admin_dashboard_home.dart:822). 'Sales today' and 'Received today' count only approved, not-voided vouchers dated today (814), pinned by test/dashboard_and_aging_test.dart.",
 why="Both are money rules that look deliberate.",
 risk="A customer switched off while still owing money disappears from 'Outstanding'; today's sales entered by a junior and not yet approved do not show.",
 question="Keep both rules as they are?",
 opts=["Yes, keep (the tiles get a short note saying what they count)", "No: include disabled customers who still owe money"])

add(title="Approvers' own entries are approved automatically",
 src=[205, 234, 236], xwhere=["lib/features/admin/admin_journal.dart:101", "lib/features/admin/admin_finance.dart:2280"], xrel=["FC A2", "FC A16", "G11-P64", "G10-P7"],
 today="A voucher is approved on creation when its creator has 'approve' (`approved: perms.can('approve')`, admin_finance.dart:1452; same at 2280, 2307, admin_journal.dart:101 and the visa import, finance_statement.dart:619). Only users without 'approve' create PENDING entries. Approving is one click with no confirmation (admin_finance.dart:801-808). Compound journal lines are written without `createdBy` (admin_journal.dart:107), so an approver cannot see who posted a pending journal.",
 why="Likely intended for a small team. It means there is no second pair of eyes on the approvers' own entries.",
 risk="An approver posts a wrong or improper payment and it counts immediately, with no review; a pending journal cannot be traced to its author.",
 question="Should an entry need a second person's approval even when its author can approve?",
 opts=["Yes: nobody approves their own entry", "No: keep self-approval (as today), but record who posted every journal"])

add(title="Opening balances and account type can be changed at any time",
 src=[207],
 today="Editing a customer, vendor or account lets anyone with access change its opening balance (admin_finance.dart:1934, 2955) and the account type, which restates every past balance. The activity log records only the name, not the old value.",
 why="May be intentionally open while the books are being set up. Opening balances are usually locked after go-live.",
 risk="A changed opening balance silently alters every statement already sent to that customer.",
 question="Should opening balances and account types be locked once the books are live (owner can unlock)?",
 opts=["Yes", "No: keep open, but record the old and new value"])

add(title="Deleting a booking file or a cost line leaves no trace and reverses nothing",
 src=[210, 182], xwhere=["lib/features/admin/booking_documents.dart:17"],
 today="Booking files in File Costing are hard-deleted while vouchers are only voided; the confirmation admits postings are not reversed (admin_finance.dart:2703). Removing a cost line in the Booking CRM costing panel deletes it and saves the booking; the timeline says only 'Booking updated' (booking_costing.dart:210-214). The documents module states 'nothing in this system deletes' (booking_documents.dart:17-18).",
 why="Acknowledged in a code comment as a stopgap.",
 risk="A cost of PKR 80,000 disappears with no record of what it was or who removed it; the margin jumps and nobody can explain why.",
 question="Should money records be voided (kept, struck through) instead of deleted?",
 opts=["Yes", "No: keep delete, but log what was deleted and by whom"])

add(title="Vouchers cannot be edited; a mistake is voided and entered again",
 src=[211],
 today="There is no edit action for a voucher; the finance 'edit' permission ('Edit entries') is never checked in this file. Corrections are void plus re-post (admin_finance.dart:798).",
 why="May be a deliberate accounting control (vouchers are permanent).",
 risk="If it is a gap: staff must re-type every voucher to fix a typo, and the 'Edit entries' permission promises something that does not exist.",
 question="Keep vouchers permanent (void and re-enter)?",
 opts=["Yes; remove 'Edit entries' from the permission list", "No: allow edit before approval"])

add(title="Date limits differ between vouchers, journals and reports",
 src=[212, 237], xrel=["G10-P31"],
 today="A voucher may be dated up to two years ahead (admin_finance.dart:959); report and filter date pickers stop at tomorrow (3214, 562). A journal may be dated up to 30 days ahead and no earlier than 1 Jan 2023 (admin_journal.dart:226).",
 why="Forward-dating vouchers is deliberate (deposits for next month's departures, comment at 956-958). The report cap and the journal limits may be oversights or a rule against back-dating into closed years.",
 risk="A voucher forward-dated for next month cannot be found in any report until that day comes.",
 question="Should reports allow future dates so forward-dated vouchers can be seen?",
 opts=["Yes", "No change"])

add(title="Expenses are always paid from cash or bank; an unpaid bill cannot be booked as an expense",
 src=[213],
 today="Expense vouchers always credit a cash or bank account (admin_finance.dart:1427).",
 why="Simplified cash-basis expenses; may be deliberate.",
 risk="An office bill received but not yet paid cannot be recorded until it is paid; month-end costs are understated.",
 question="Keep expenses as paid-only?",
 opts=["Yes", "No: allow an unpaid expense owed to a vendor"])

add(title="'Bank Book' picks accounts by 'bank' in their name or group, so it also lists Cash in Hand",
 src=[206], xwhere=["lib/data/finance_providers.dart:388", "docs/admin-redesign/audit/FC-flow-accounts-admin.md:329"], xrel=["FC A10"],
 today="'Bank Book', described on screen as 'Bank-account movements only' (admin_finance.dart:3099-3100), lists the cash accounts whose name or group contains 'bank' (3291-3296). The default chart of accounts puts 'Cash in Hand' in the group 'Cash & Bank' (finance_providers.dart:388-392), like 'Bank Account', so with the default chart the Bank Book also lists cash in hand and repeats the Cash Book. An account is left out only when neither its name nor its group contains 'bank'.",
 why="Matching on the words may be an accepted naming convention, but the default group 'Cash & Bank' contains 'bank', so the rule cannot tell cash from bank there.",
 risk="Accounts reads the Bank Book as bank movements only and finds cash receipts and payments in it, so its totals do not match the bank statement; a bank account whose name and group both lack 'bank' is missing from it.",
 question="Should the Bank Book use a 'this is a bank account' tick instead of the words in the account's name or group?",
 opts=["Yes", "No: keep the naming rule and tell Accounts"])

add(title="Bank reconciliation lists only approved entries",
 src=[238],
 today="Reconciliation lists only approved, not-voided vouchers; the book balance is opening plus approved entries (admin_reconcile.dart:47).",
 why="Probably intended.",
 risk="A pending receipt that has already reached the bank cannot be ticked; the difference does not clear until someone approves it.",
 question="Keep reconciliation to approved entries only?",
 opts=["Yes", "No: show pending entries greyed with 'approve first'"])

add(title="Custom charges are saved but never charged",
 src=[229], xwhere=["lib/features/booking/booking_screen.dart:328"], xrel=["G11-P60"],
 today="Tax & Charges saves custom charges to settings/pricing.charges (admin_finance_saas.dart:750), but no code in lib/ reads them: the invoice editor never reads settings/pricing, and the booking calculator reads only taxPct and discountPct (booking_screen.dart:328-332). The page says 'Applied live in the booking calculator and available for invoices' and the remove confirmation says the charge 'will stop being applied to new invoices immediately'.",
 why="Either the charges were meant to be wired in and never were, or the list is left over.",
 risk="The owner adds 'Service Fee 2%', reads 'Charges saved.', and believes customers are being charged it; they are not.",
 question="Should custom charges be applied to invoices?",
 opts=["Yes: wire them in (a pricing change, separate approval)", "No: remove the list from the screen"])

add(title="Tax % and Discount % can be changed in two places",
 src=[239, 265],
 today="settings/pricing taxPct and discountPct are edited in Tax & Charges (Super Admin) and in the 'Pricing' tab of Website Content (admin_content_cms.dart:37, 792), whose success message says 'Saved — live now.'",
 why="Two editors for one live setting; probably an accident of history.",
 risk="Two people set different values and the last save wins without either knowing.",
 question="Which screen should keep the tax and discount setting?",
 opts=["Tax & Charges only", "Website Content only"])

add(title="Customer statements open showing visa transactions only",
 src=[232, 233], xwhere=["docs/admin-redesign/audit/FC-flow-accounts-admin.md:290"], xrel=["FC A8"],
 today="Statements open with 'Visas only' switched on (`bool _visasOnly = true;`, finance_statement.dart:69), recorded as the owner's directive in the file header. In that view receipts, payments and journals with no department are still included (86).",
 why="It is a documented owner directive. But an Umrah, ticket or tour customer's statement then shows their payments and none of their sales, and the PDF carries the label 'Visa services' (247-248).",
 risk="An accountant who does not notice the switch sends a non-visa customer a statement with a wrong, possibly negative, balance.",
 question="Should statements open showing all departments?",
 opts=["Yes: all departments by default, 'Visas only' still one tap away", "No: keep 'Visas only' as the default"])

add(title="Imported bookings use only the first matching cost line",
 src=[209],
 today="On 'From Booking', the backend cost is the first matching Service Costing line for the package, times travellers (admin_finance.dart:2229).",
 why="May be by design (one cost line per package).",
 risk="A package with separate hotel, visa and transport cost lines is imported with only one of them; margin looks far higher than it is.",
 question="Should all of a package's cost lines be used on import?",
 opts=["Yes (pricing change, separate approval)", "No: one line per package is the rule"])

add(title="The package list shows every price as PKR even when the package is in another currency",
 src=[262],
 today="The list always shows `formatPkr(p.pricePkr)` (admin_packages.dart:243), although the editor has a free 'Currency' field saved with the package (568).",
 why="May be fine if all prices are PKR in practice.",
 risk="A package priced in USD shows as PKR in the console, and staff quote the wrong amount.",
 question="Are all package prices in PKR?",
 opts=["Yes: remove the 'Currency' box", "No: show the package's own currency in the list"])

add(title="Bank details saved under 'website checkout' also print on quotation PDFs and emails",
 src=[274], xwhere=["lib/core/utils/export/quotation_pdf.dart:403", "server/app.js:876"],
 today="The bank details card in Settings (admin_settings.dart:149) is described as checkout settings, but the same values fill the payment block of quotation PDFs (quotation_pdf.dart:403) and server-sent quotation emails (server/app.js:876, 2026).",
 why="Sharing one source may be intended. The card's description hides the effect on customer documents.",
 risk="Someone changes the account for website payments and every quotation starts showing the new account to customers.",
 question="Should the card say plainly that these bank details print on customer quotations?",
 opts=["Yes (wording only)", "No"])

add(title="A duplicated quotation keeps the old rates and exchange rate",
 src=[60],
 today="Duplicate keeps the original's frozen rates, exchange rate and discount, clears payments, sets status Draft and no number, sets the draft's preparer to the viewer but leaves the header's 'prepared by' as the original agent (admin_quotation_list.dart:351, header copy at 354-357).",
 why="Snapshot pricing is a stated rule of the system, so frozen rates may be intended. The two 'prepared by' values look like a slip.",
 risk="An agent duplicates last season's quotation for a new customer and sends last season's prices and exchange rate.",
 question="When a quotation is duplicated, should the rates be refreshed from today's rate list?",
 opts=["No: keep the old rates (as today) but show 'rates copied from <date>'", "Yes: refresh rates (pricing change, separate approval)"])

add(title="Quotation list rounds totals differently on screen and in search",
 src=[61],
 today="The Net Total cell prints `rs(r.netTotalPkr.toInt())` (decimals cut, admin_quotation_list.dart:570) while search and sort use `toStringAsFixed(0)` (rounded, 564). Stored totals are already whole rupees (quotation_adapter.dart:349).",
 why="Probably never differs in practice.",
 risk="Small: a total of Rs 373,450.60 shows as 373,450 but is found by searching 373451.",
 question="May the redesign use one rounding for display and search (no change to stored totals)?",
 opts=["Yes", "No"])
