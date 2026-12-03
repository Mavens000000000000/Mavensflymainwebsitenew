# Console problems, blockers first

855 problems from 15 group files: 48 blocker, 431 major, 376 minor. Each one quotes the code it was found in.


## Blocker (48)


### blocker · error-state (15)

- **G01-P1** · Could not check your access · `lib/features/admin/admin_dashboard.dart:412`  
  A new staff member who signs in with the temporary password is told 'Could not check your access … This is a connection problem, not a permission one', followed by a raw '[cloud_firestore/permission-denied]' line. By the code this is a permission refusal: firestore.rules:26-48 lets an account read its staff record only when its email is verified, and accounts made in User Management (admin_staff.dart:33-40, 860) start unverified; the 'User created' dialog only tells the admin to share the temporary password. 'Try again' repeats the same refusal for ever, and the card has no 'Sign out' (see G0…  
  *Fix:* Detect an unverified address after sign-in and show a 'Confirm your email' step (send link, 'I have confirmed', 'Sign out'); keep the connection wording only for real connection failures.
- **G05-P6** · Final confirmed rate (PKR) · `lib/features/admin/admin_hotel_desk.dart:4063`  
  'Set final rate' writes the price to the request and to the public tracker with no try/catch (lines 4084-4092): on success nothing is shown except the status pill changing, on failure (no permission, no connection) nothing is shown at all. Pressing 'Confirm rate' with an empty or zero box just closes the dialog. Every character that is not a digit is stripped before saving (line 4078), so '185000.50' is published as Rs 18,500,050 with no second look. The button is not permission-gated like its neighbours.  
  *Fix:* Whole-rupee field with thousands separators and inline validation, a line stating that the customer will see this price, a busy state, a success toast and a visible error; gate the button on the same permission as the write.
- **G06-P1** · Approve this quotation? · `lib/features/admin/admin_hotel_desk.dart:5298`  
  Approve is a chain of separate writes made from the browser (lib/features/admin/admin_hotel_desk.dart:5157-5281): quotes approved/rejected, vendor tally, request status and customer tracker, private costing, selling price, vendor bill. If a later step fails, staff get a red bar with raw exception text telling them to 'check the quote status before retrying' — but the quote is already approved, and an approved tile shows no Approve, Reopen, Revise or Reject button (:5074-5094), so there is nothing to retry with. If the status step failed, the request has no selected quote, so 'Need booking' an…  
  *Fix:* Show the approval as a visible checklist of steps with the failed step named in plain words and a 'Finish approval' action that resumes from that step; the pricing and posting rules themselves stay untouched.
- **G06-P2** · Approve this quotation? · `lib/features/admin/admin_hotel_desk.dart:5296`  
  The last step of Approve posts the vendor bill through AdminRepo.autoPost, whose first act is to read the ledger (lib/features/admin/admin_providers.dart:1156-1161). The ledger can be read and written only by super admins and staff whose department is Accounts (firestore.rules:641-647, :743-744). So for any other desk user who holds the procurement manage right — a Hotels or Ticketing agent — that step is refused every time. By then the quote is approved, the other suppliers are rejected, and the customer's tracker shows the price. The error handler sees the words 'permission-denied' and show…  
  *Fix:* Report the approval and the ledger posting as two separate outcomes, as the invoice save already does (admin_providers.dart saveInvoice): 'Approved. The vendor bill could not be posted from your account — Accounts has been flagged to post it.' Posting rules and permissions unchanged.
- **G06-P3** · Ask {vendor} to re-quote / Reject this quote / Reopen this quote · `lib/features/admin/admin_hotel_desk.dart:4634`  
  'Revise', 'Reject' and 'Reopen' are shown to every desk user (:5074-5093), but the writes need the procurement.manage right (firestore.rules:380, :502) and are not wrapped in any error handling (:4632-4661). A staff member without that right — or anyone on a failed connection — presses 'Reject' or 'Send request', the dialog closes, and nothing at all is shown: no message, the quote unchanged. Worse for a re-quote: if the first write succeeds and the message write fails, the quote is marked 'Revision requested' and drops out of the comparison while the supplier is never told.  
  *Fix:* Gate the three buttons on the same permission as the write (disabled with the reason), run the writes through the shared guarded-action helper so every failure is reported, and only mark the quote as revision-requested once the message is queued.
- **G07-P19** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:302`  
  If the settings cannot be read, the error is swallowed and the form opens with whatever snapshot the hub passed in, which is usually nothing (lib/features/admin/procurement_settings.dart:142-143): every field blank and every switch at its default, with no warning. 'Save' from there is not protected by the wipe-guard. The 'stored' token and Gateway URL the guard falls back to (lines 779-782) come from the same failed load, so they are blank too, and Save writes a blank token, a blank Gateway URL, a blank master sheet address, default switches and deleted quiet hours over the real settings.  
  *Fix:* If the read fails, show an error with 'Try again' instead of an editable form.
- **G08-P5** · Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') · `lib/features/admin/booking_detail.dart:479`  
  'Save' closes the service dialog first and writes afterwards with no error handling. If the write is refused (the account lacks the right, or the security rules reject it) nothing is shown, the service appears for a moment and vanishes or never appears, and everything typed in the form is gone. With no connection the service appears on screen and is not saved until the connection returns, again with no sign. A successful save also says nothing.  
  *Fix:* Keep the dialog open with a busy 'Saving…' button, close only on success with a short confirmation, and show the reason in the form on failure.
- **G08-P6** · Cancel this booking? · `lib/features/admin/booking_detail.dart:536`  
  Cancelling writes with no error handling and no feedback. If it fails, the dialog has already closed, the reason and the two amounts are lost, and the booking silently stays live; if it works, the only sign is the status pill changing. One failure is built in: the red 'Cancel booking' button is shown to anyone holding bookings.cancel (booking_detail.dart:120), but the security rules also require bookings.update (firestore.rules:915), so a member of staff with the cancel right alone fills the dialog, presses the red button and nothing happens.  
  *Fix:* Run the cancel inside the dialog with a busy state, then confirm 'Booking cancelled — refund owed PKR x' or show the error and keep the typed values.
- **G10-P8** · Create file from booking · `lib/features/admin/admin_finance.dart:2110`  
  'From Booking' reads up to 100 bookings before anything appears, with no spinner on the button and no try/catch. On a slow line the click seems dead. The read needs the staff permission 'bookings.view' (firestore.rules:861), which the File Costing gate does not check (_accountsDept, admin_dashboard.dart:111-113), so an accounts user without it gets a button that never does anything and never says why.  
  *Fix:* Open the picker immediately with a skeleton list, and show an explained error with 'Try again' if the bookings cannot be read.
- **G12-P2** · Lead detail (customer name as title, 'booking'/'inquiry' pill) · `lib/features/admin/admin_leads.dart:1174`  
  Changing Dept, Assign, 'Payment pending/received' or 'Docs pending/received' fires the write without awaiting or catching it (also lines 1279, 1300, 1321) and closes the dialog at once. If the rules refuse or the network drops, nothing is shown; the agent believes the lead moved or was assigned when it was not.  
  *Fix:* Run every lead-detail write through the guarded path, keep the panel open until it lands, and show 'Saved' or a plain error next to the field.
- **G12-P20** · CUSTOMER REQUIREMENTS / DEAL VALUE (PKR) / FINAL RESULT inline fields · `lib/features/admin/admin_leads.dart:1513`  
  Save on CUSTOMER REQUIREMENTS, DEAL VALUE (PKR) and FINAL RESULT has no try/catch and no success message. A refused write is silent; a successful one only greys the button out.  
  *Fix:* Show saving, then 'Saved' or the error beside the field.
- **G13-P4** · New Package / Service (edit: Edit "<title>") · `lib/features/admin/admin_packages.dart:761`  
  The package Save is not wrapped in runGuarded: when the write is refused (the editor is offered to every packages.view holder, but rules need packages.edit or packages.create) or the network drops, the exception escapes the async onPressed, the dialog just stays open and nothing is said. There is no success message either; the dialog simply closes.  
  *Fix:* Await the save through the shared guarded-save helper: saving state on the button, success toast, readable error kept inside the form.
- **G13-P8** · Group ticket row (airline · route, status pill, trip-type pill, seats, price, F… · `lib/features/admin/admin_group_tickets.dart:291`  
  The 'Hide from website' / 'Show on website' eye has no permission check (line 281), but updates need groupTickets.edit (firestore.rules:214), and the Standard Agent and View Only profiles and the Sales department default hold only groupTickets.view (permissions.dart:285, 301, 360). A view-only user clicks it, the change does not stick, and no message appears; they may believe a group is hidden while it keeps selling. Even on success there is no confirmation.  
  *Fix:* Show the toggle only to users who can edit, await the write and confirm with a toast or a readable error.
- **G13-P21** · AI Bot (tab) — Assistant on the website / Automation rules · `lib/features/admin/admin_content_cms.dart:137`  
  The website-assistant on/off switch is un-awaited. A content editor (not Super Admin) flips it, the write is refused (settings are Super Admin only, firestore.rules:834), the switch returns to its old position and no message appears. A Super Admin who turns it off gets no confirmation either. While the settings load the switch shows On (line 111 defaults to true). The switch also has no On/Off label.  
  *Fix:* Labelled switch ('Assistant is On/Off') with an awaited write, toast, and readable error; read-only for non-Super-Admins.
- **G14-P2** · Create User / Edit <email> · `lib/features/admin/admin_staff.dart:869`  
  If saving the staff record fails (permission, network), _save has only try/finally (admin_staff.dart:851-941), so nothing is shown: the button flips back from 'Creating…' to the label and the dialog stays open. On create, the Firebase login has already been made by then, so the person exists in Auth but not in staff.  
  *Fix:* Wrap the save in the shared guarded-write helper and show an inline error banner in the dialog that names what failed and what was already done.

### blocker · form-validation (11)

- **G05-P4** · Margins & currency · `lib/features/admin/admin_hotel_desk.dart:1846`  
  Margin boxes accept any text. Anything that is not a plain number, such as '12%' or '1,500', is saved as 0 without a word (also line 2069 for the house default), which means 'no margin': quotes for that service or supplier are then priced at the supplier's cost. The dialog closes with 'Margins and rates saved.'  
  *Fix:* Numeric-only fields with inline errors; block Save while any box does not parse; show the resulting example price next to each rule.
- **G05-P5** · Margins & currency · `lib/features/admin/admin_hotel_desk.dart:2099`  
  A currency box that is blank or does not parse (for example '74,5') is saved as a deletion of that currency. The SAR, USD and AED boxes start blank and are filled by a background read (lines 1856-1881, errors swallowed by '.catchError((_) {})'), with no loading sign: pressing Save before the read lands deletes the stored rates. A deleted or unknown currency then converts at 0 and approval is refused.  
  *Fix:* Show a loading state until stored rates arrive, validate each rate inline, and make removing a currency an explicit 'Remove' action with confirmation.
- **G08-P3** · Cancel this booking? · `lib/features/admin/booking_detail.dart:540`  
  In 'Cancel this booking?' a refund typed as 25,000 or 25000.00, or left blank, is silently saved as 0 (same for the penalty). The helper text says 'Leaving it blank is how a refund goes unpaid' and then lets it happen: the booking never appears under 'Refund owed', and because 'Cancel booking' disappears once cancelled there is no way to correct the figure.  
  *Fix:* Number-only money inputs that format as typed, refuse anything that is not a whole number, require an explicit value, and show 'Refund owed: PKR 25,000' in a review line before the red button.
- **G08-P4** · Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') · `lib/features/admin/booking_detail.dart:1160`  
  In the service dialog, typing the selling price as 45,000 (or the cost, or travellers as '2 adults') saves 0 with no warning. The booking's Selling figure, margin and reports drop by that amount and nobody is told.  
  *Fix:* Use the shared money and number inputs with inline 'Enter a number' errors and block Save until they parse.
- **G08-P20** · Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') · `lib/features/admin/booking_detail.dart:850`  
  In the service dialog every dropdown that was left empty is pre-set to its first option, and Save writes them all. Opening a hotel to fix the room type and pressing Save also writes Meal plan 'Room only'; an air ticket gets Trip type 'One way' and Cabin 'Economy'; an Umrah or Hajj package gets Transport, Visa, Flights and Ziyarat included all 'Yes'. Add booking leaves the same dropdowns blank, so any booking made there and later edited picks up answers nobody gave. They show on the service row and are copied into the voucher data: the voucher prints 'Cabin' and 'Meal plan' (functions/booking-…  
  *Fix:* Leave unanswered dropdowns empty with a 'Choose…' placeholder in both forms, and never write a value the agent did not pick.
- **G10-P6** · New Booking File / File <file no> · `lib/features/admin/admin_finance.dart:2752`  
  A cost line is kept only if it has a description or this parse is non-zero; the parse does not strip commas. A line typed as amount '12,000' with no description shows in the dialog's live 'Total' and 'Margin' (which do strip commas, 2526-2529) but is silently dropped on save, so the saved file's margin is higher than what the user saw.  
  *Fix:* Parse cost amounts with the same comma-tolerant parser everywhere and validate each line inline (amount required, description required) instead of dropping lines.
- **G11-P1** · Tax & Charges · `lib/features/admin/admin_finance_saas.dart:780`  
  Typing '5 %', '5,5' or a stray letter in 'Tax %' or 'Discount %' and pressing 'Save' silently stores 0 and shows 'Saved — live now.' — the live booking calculator stops charging tax with nobody told.  
  *Fix:* Validate both fields inline as numbers between 0 and 100 and disable Save until they are valid.
- **G11-P61** · New B2C Invoice / Edit <number> · `lib/features/admin/admin_invoices.dart:1167`  
  Typing a price the normal way, '85,000', in 'Price PKR' (or '50,000' in 'Paid amount (advance)', :1174) fails int.tryParse and is saved as 0 with no warning; a decimal like '1.5' in 'Qty' becomes 1. The invoice is then saved and posted to the ledger at Rs 0 (or an advance becomes 'unpaid') and the green 'Invoice <n> saved and posted to the ledger.' confirms it. The same pattern zeroes Discount PKR, Margin / charges and Tax / fees (:1185-1189). [added on verification]  
  *Fix:* Shared money input that accepts grouping commas, shows the parsed value, and blocks Save with an inline message when a value cannot be read.
- **G13-P1** · Import <module> (step 1: Sample template / Choose file) · `lib/core/utils/export/import_preview.dart:109`  
  The 'Sample template' button downloads a real .xlsx (exportSheet calls exportXlsx, exporter.dart:37), but 'Choose file' only accepts .csv/.txt (csv_import.dart:52). The step-1 text says 'Upload an Excel-compatible CSV file. Start from the sample template so the columns match' without saying how to turn the .xlsx template into a CSV. A new staff member fills the template exactly as told, presses 'Choose file' and cannot select it. The same happens with the file the 'Excel' export button produces.  
  *Fix:* Make the template and the picker agree (read the .xlsx the template produces, or download a CSV template) and say the accepted file type in plain words next to the button.
- **G13-P2** · New Rate (edit: Edit Rate) · `lib/features/admin/admin_services_cms.dart:462`  
  Typing '32,000' (or '32 000', or 'Rs 32000') in 'Price PKR' saves PKR 0 with the message 'Rate saved.', and the website price list shows 0 at once. The package editor (admin_packages.dart:691) and all three CSV imports strip commas; this field does not, and neither do the group-ticket editor fields (G13-P3).  
  *Fix:* Shared money input that accepts commas, shows the formatted amount and refuses to save anything that is not a number, with an inline message.
- **G13-P3** · New Group Ticket (edit: Edit Group Ticket) · `lib/features/admin/admin_group_tickets.dart:869`  
  'Selling price *', 'Cost price (internal)', 'Seats total' and 'Seats available' (lines 852 and 866-869) are parsed with plain int.tryParse: no comma stripping and no message. '118,000' saves a fare of 0; '40 seats' or '4O' (letter O) for seats available saves 0, and because 0 seats forces the status to Sold Out (line 857) the group silently shows as sold out on the website. The snackbar still says 'Group ticket saved.' (Surrounding spaces are fine: int.tryParse('40 ') is 40.)  
  *Fix:* Inline-validated number fields (commas accepted, seats available not above total, price above 0) that block Save with a reason.

### blocker · other (7)

- **G03-P1** · Sticky action bar (bottom of the builder) · `lib/features/admin/quotation/admin_quotation_builder.dart:641`  
  Save only ever sends an existing number on the 'Retry save with the SAME number' path. A staff member who opens MFLY-UMR-2026-0012 with 'Open / Edit', corrects a rate and presses 'Save quotation' gets 'Saved. Quotation number: MFLY-UMR-2026-0013': a second quotation, while the original stays as it was. Pressing 'Save quotation' again after any successful save (the button stays on) issues yet another number. The banners on the same screen say 'replace the saved quotation' and 'do not save over this quotation', so staff believe they are updating.  
  *Fix:* Owner decision first (see business flags); then the Save button must say what it will do ('Save changes to MFLY-…' or 'Save as a new quotation') and turn into a saved state after success instead of staying live.
- **G03-P3** · You have an autosaved draft for <customer> … (restore banner) · `lib/features/admin/quotation/admin_quotation_builder.dart:174`  
  There is one draft slot per staff name. When a new quotation opens while an older draft is stored, the banner offers 'Restore draft' or 'Discard', but the 4-second autosave has no check for the open offer (`_autosaveTick`, lines 169-183) and writes the new draft over the old one in the browser. While the banner stays on screen 'Restore draft' still works (the old draft is held in memory), but the moment the staff member closes the builder, reloads the page or saves the new quotation, the earlier draft (possibly 20 minutes of work) is gone without any message; the banner never says that ignori…  
  *Fix:* Make the choice blocking before the new draft (or a duplicate) starts autosaving: 'Continue the draft for <customer>' or 'Start new (replaces that draft)'.
- **G10-P2** · Create file from booking · `lib/features/admin/admin_finance.dart:2196`  
  The file is written first (2237) and the sale voucher second (2255). If the voucher write fails the user sees 'Import failed: ...'. Re-importing the same booking then stops at this check with 'Booking already imported as MF-FILE-... — nothing was posted again.', so the sale is never posted through this route and the receivable is missing from every ledger, with a message that says all is well.  
  *Fix:* On re-import, check the file and the sale voucher separately and post whichever is missing; after a partial failure say 'File created, sale NOT posted' with a 'Post sale now' action.
- **G10-P4** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:1110`  
  When the default 'cash' account is not in the enabled cash/bank list (for example someone switched off 'Cash or bank account' on it in Edit Account), the 'Cash / bank account' box shows the first other account, e.g. a bank, but _cashAccountId is still 'cash' and the receipt, payment or expense is posted to Cash (1424-1427). The screen and the ledger disagree and nothing says so.  
  *Fix:* Initialise the selected cash account to the value the dropdown actually displays, and require a choice when the list is empty.
- **G13-P25** · New Visa (edit: Edit <country>) · `lib/features/admin/admin_visas.dart:318`  
  A 'New Visa' whose 'URL slug' matches an existing visa (built-in or saved, e.g. 'uae') is merged over that visa with no warning: its prices, documents and overview are replaced. Nothing checks whether the slug is taken.  
  *Fix:* Check the slug against the loaded list inline ('A visa with this address already exists — edit it instead').
- **G14-P1** · User created · `lib/features/admin/admin_staff.dart:46`  
  An admin deletes a staff member (the delete leaves the Firebase login behind, admin_staff.dart:312) and later re-creates them, or creates an account for an email that already has a login. createAuthAccount treats 'already in use' as success, the staff record is saved, and the 'User created' dialog shows a brand-new 'Temporary password' that was never set on the login. The new person cannot sign in with the credentials they were handed.  
  *Fix:* When the login already exists, say so in the success dialog ('This email already had a login — send a password-reset email instead') with a one-click reset, instead of showing a password that does not work.
- **G14-P40** · Connect Google Sheet / Edit "<name>" · `lib/features/admin/admin_sheets.dart:586`  
  Saving the 'Edit "<name>"' dialog builds a SheetConnection without the current 'enabled' value; the model defaults it to true (lib/data/models/sheet_connection.dart:54) and toMap writes it (sheet_connection.dart:121). A connection someone paused because it was importing rubbish is silently switched back on by editing its name or tab.  
  *Fix:* Carry the existing on/off state through the edit (UI-side), and show the state in the dialog.

### blocker · destructive-confirm (3)

- **G03-P4** · New quotation — <service> / <MFLY number> — <service> (the builder page) · `lib/features/admin/quotation/admin_quotation_builder.dart:159`  
  Edits to an already saved quotation are never autosaved, and nothing guards leaving (no leave check anywhere in the file): the back arrow, or Esc on the first step (`Navigator.of(context).maybePop()`, line 1179), closes the builder at once. Esc is caught even while typing in a text box, so a staff member who presses Esc by habit on step 1 loses every change with no warning; on later steps Esc silently jumps back one step.  
  *Fix:* Add a 'You have unsaved changes: Save, Discard, Keep editing' check on every way out, and stop Esc from closing the page.
- **G04-P5** · Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp,… · `lib/features/admin/quotation/admin_quotation_list.dart:377`  
  Duplicate opens the builder with the copy as an unsaved new quotation (no number). The builder autosaves any unsaved new quotation into the single per-user draft slot every 4 seconds, and once more when it closes (lib/features/admin/quotation/admin_quotation_builder.dart:159-176 and 347-354). So if the 'Continue where you left off' card was showing another unfinished quotation, pressing Duplicate replaces that draft with the copy - even if staff back out at once - with no warning and no way back. 'New quotation' behaves differently: there the builder shows a banner 'You have an autosaved draf…  
  *Fix:* Before opening a copy while an autosaved draft exists, ask 'You have an unfinished quotation for <customer>. Continue it, or replace it with this copy?', and never overwrite the stored draft until staff have answered.
- **G09-P2** · COSTING & PROFIT · `lib/features/admin/booking_costing.dart:137`  
  One click on the small X ('Remove this cost') deletes the cost line at once, with no confirm, no undo and no toast; the timeline only records 'Booking updated'. A mis-click silently changes the booking's margin.  
  *Fix:* Confirm the removal (naming the line and amount), record what was removed in the timeline, and show an undo toast.

### blocker · navigation-dead-end (3)

- **G04-P29** · Issued this session · `lib/features/admin/quotation/admin_quotation_bookings.dart:457`  
  The text promises 'Vouchers issued here stay listed for re-download and sharing', but the list is held inside the VOUCHERS tab's own state, which Flutter throws away when the tab is left (no keep-alive; the bookings tab next door needs a static cache for the same reason, lines 199-203). Going back to CONFIRMED BOOKINGS to pick the next booking — the flow the row button sets up — wipes the list. The voucher number and its buttons are gone, there is no voucher history anywhere in the console, and issuing again allocates another number.  
  *Fix:* Hold the issued-vouchers list at module level for the whole session, and show the last voucher on its booking row.
- **G08-P1** · Booking detail (title is the customer name, with booking number and status pill… · `lib/features/admin/admin_booking_crm.dart:486`  
  The Status filter offers Confirmed, Processing, Ready for travel, Travelling, Travel completed, Completed, On hold and Cancelled, but nothing on any screen can move a booking's status: the only writer, BookingRepo.setStage (booking_repo.dart:142), has no caller, and only 'Cancel booking' changes it. Every booking stays CONFIRMED for ever, six of the eight filter choices are always empty, a trip that finished keeps its overdue tasks on the board, and a booking cannot be put on hold or closed.  
  *Fix:* Put one status control in the booking header that calls the existing BookingRepo.setStage (asking for a reason for On hold), and show only statuses that can occur.
- **G09-P1** · Document viewer (dialog titled with the file name) · `lib/features/admin/booking_documents_panel.dart:321`  
  A staff member clicks 'Open' on an uploaded PDF e-ticket or visa and gets a dialog with the file name, a PDF icon and 'Close' — no way to see, download or print the PDF that is stored on the booking.  
  *Fix:* Give the viewer a real PDF preview or an 'Open in new tab' / 'Download' button built from the same blob.

### blocker · status-clarity (3)

- **G06-P4** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:6500`  
  Saving the Edit vendor form writes the whole vendor record, built from the form (:6477-6499). The form does not carry the sync fields, so Vendor.toMap (lib/data/models/vendor.dart:202-233) writes them back as blanks: last pull time and last tab sync time empty, last error empty, 'sync healthy' true, 'token ok' true, last gateway attempt empty. Only 'Active' is protected (:6506-6508). So after changing a phone number, a vendor that showed the red 'SYNC FAILING' badge and its error now shows a clean row reading 'pull — · tabs —'; pressing 'Sync tabs' (which records a failure) and then 'Save' er…  
  *Fix:* Save only the fields the form edits (the same rule the code already applies to Active), and write an explicit 'use default' value for the notification choice.
- **G06-P79** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:7357`  
  Under the service chips the form says 'Leave all unticked and this vendor hears about every request', and the next line repeats 'This vendor hears about every request' (lib/data/vendor_urls.dart:92-93). The form then saves an empty `services` list (:6479; lib/data/models/vendor.dart:204), and the server's supplier selection gives an empty list no requests at all (functions/request-fanout.js:1054-1060; pinned by tool/rules/gateway.test.mjs:242, 'every service unticked -> NO VENDOR MATCHED'). So a vendor saved the way the form invites receives no automatic requests. The console then gives two m…  
  *Fix:* Make the words match what the system does: require at least one service (inline message 'Choose at least one service'), or offer an explicit 'All services' choice that saves every service. The server rule stays as it is.
- **G08-P2** · MONEY · `lib/features/admin/booking_detail.dart:292`  
  'Raise invoice' opens the invoice editor with the customer prefilled but does not tell it which booking it is for, and no code anywhere writes the invoice number back onto the booking. After the invoice is saved the panel still reads 'No invoice raised yet…' and still offers 'Raise invoice', so a second invoice is one click away; the 'Payment outstanding' tile keeps counting the booking, the Payment filter choices 'Nothing paid', 'Part paid' and 'Paid in full' never match anything, and Outstanding always reads 'no invoice'.  
  *Fix:* After the invoice editor saves, store its number on the booking through the existing BookingRepo.save and show the linked invoice with an 'Open invoice' link (owner decision: this is one field on an existing document, not a gateway change); until then do not offer payment filters that cannot match.

### blocker · feedback (2)

- **G03-P2** · Payments & review (last step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2697`  
  The save result ('Not saved. …', 'Saved. Quotation number: …', the retry button, the PDF warning) is drawn only inside the last step's scrolling content, below payments, review, theme, language and the checklist. Save can also be started with Ctrl+S or the three-dot menu from any step: there the staff member sees no progress and no error. A success shows only as the page title changing from 'New quotation — …' to the MFLY number (line 1150); a failure shows nothing at all. On the last step the result is often below the fold while the button simply goes back to 'Save quotation'. A failed save …  
  *Fix:* Show save progress and result in the page header on every step, plus a toast; keep the full message and the same-number retry next to the Save button.
- **G08-P8** · Add booking · `lib/features/admin/booking_quick_add.dart:653`  
  When Add booking is opened from a lead, every save in that sitting carries the same lead link. The first save works; a second save with 'Save & New' or 'Save & Duplicate' is answered by the repository with the FIRST booking ('already existed') and nothing new is written, yet the form shows the green line '<number> saved 14:03' and lists it again. The second customer's booking does not exist and nobody is told. The same happens with 'Save & Open' if a colleague converted the lead meanwhile: the typed form is discarded and the older booking opens without a word.  
  *Fix:* Read result.alreadyExisted and say 'This lead already has booking <number> — nothing new was saved'; after the first save from a lead, offer only 'Save & Open' or drop the lead link for further bookings (owner decision).

### blocker · responsive (2)

- **G04-P1** · Quotations · `lib/features/admin/quotation/admin_quotation_list.dart:503`  
  The table sits in an Expanded box with nothing that scrolls up and down (AppTable only scrolls sideways, lib/features/admin/widgets/app_table.dart:466; Invoices, Leads and Booking CRM wrap the same table in a SingleChildScrollView, e.g. lib/features/admin/admin_invoices.dart:269). Each row is about 46px, so on a 900px-high window roughly 8 to 11 quotations fit — fewer when the resume card and the notice are showing. Every quotation below that, and the page arrows (50 rows per page), are cut off under the bottom edge and cannot be reached except by searching or re-sorting.  
  *Fix:* Give the list one scrolling region (table body scrolls, header and toolbar stay), so every row and the pager are reachable at any window height.
- **G04-P2** · CONFIRMED BOOKINGS · `lib/features/admin/quotation/admin_quotation_bookings.dart:315`  
  Same defect as the quotations list: the bookings table is placed in an Expanded box with no vertical scrolling, so bookings past the first screenful and the pager cannot be reached.  
  *Fix:* Same scrolling list pattern as the quotations table.

### blocker · loading-state (1)

- **G05-P60** · Margins & currency · `lib/features/admin/admin_hotel_desk.dart:1726`  
  The form is filled from a one-time read of the margin rules (lines 1725-1726). Nothing on the desk page keeps those rules loaded: the only place that watches them is the request dialog (line 3915). When 'Margins & currency' is opened before any request has been opened in this session (at least the first time), the read has no value yet and falls back to an empty policy: the house default and every per-service margin show blank although margins are saved. Pressing 'Save' (for example after changing one currency rate) then writes value 0 for the house default and for all eight services (lines 2…  
  *Fix:* Load the saved margins before showing the form (loading state, then the values, or 'Could not load - Try again'); keep 'Save' disabled until they are known. Values written stay the same.

### blocker · empty-state (1)

- **G12-P1** · No campaigns yet · `lib/features/admin/admin_marketing.dart:163`  
  The empty state is driven by the FILTERED list (visible.isEmpty, line 153), so picking a chip like 'paused' or 'archived' with no matches shows 'No campaigns yet' and this button even though campaigns exist. Pressing it merge-writes the seed over the live saudi-promo-tickets document: status 'published', seed draft/published/campaign content, views/waClicks/leads reset to 0, and the routing document reset to unconfigured (mode none, no vendors) — with no confirmation.  
  *Fix:* Show 'No campaigns match this filter' with 'Clear filter' when campaigns exist; offer the seed only when saudi-promo-tickets does not exist, and confirm before writing.

## Major (431)


### major · error-state (70)

- **G01-P2** · Set your own password · `lib/features/admin/admin_screen.dart:666`  
  The new password is saved first, then the staff record is updated (lines 661-665). Only FirebaseAuthException is caught: a refused or failed staff-record write is a different error type, so no message is set and nothing tells the person that the password has already changed. Rated major, not blocker: firestore.rules:1069-1072 explicitly lets a verified account clear its own mustChangePassword, so this needs a dropped connection or a rules change to happen, and pressing the button again repeats both steps.  
  *Fix:* Catch every failure, say which half worked ('Password changed. Could not finish setup. Try again'), and retry only the staff-record update.
- **G01-P16** · Sign in · `lib/features/admin/admin_screen.dart:212`  
  Nine Firebase codes are mapped to six written messages (lines 190-210). Any other failure (for example pressing 'Sign in' with the password left empty) shows Firebase's own English or a code word in the red box, and any non-Firebase failure shows the raw exception text ('$e' at line 235).  
  *Fix:* Check for empty fields before sending, and end the list with one plain fallback ('Could not sign in. Try again, or contact the CEO office.').
- **G01-P22** · The console failed to render · `lib/core/routing/app_router.dart:750`  
  When any console screen crashes while drawing, the whole console is replaced by the exception text and a 200px box of stack trace in monospace. 'Try again' redraws the same screen, which crashes again if the fault is in the data, and there is no other way out except reloading the page. The download-failure screen likewise prints the raw error ('$error' at line 656) and the session screen prints 'Auth error: …' (admin_screen.dart:53).  
  *Fix:* Plain sentence first, 'Try again' and 'Go to Dashboard' buttons, technical text collapsed under 'Details' with a copy button.
- **G01-P37** · Notifications · `lib/features/admin/admin_dashboard.dart:493`  
  While the alert list is still loading, and equally when the read fails, the list is treated as empty: the bell shows no red count and the dialog says 'Nothing yet — leads, bookings, deadlines, payments and imports appear here.' A person cannot tell 'no alerts' from 'alerts could not be loaded', so an URGENT booking deadline can be missed without any sign.  
  *Fix:* Give the panel real loading and error states ('Could not load notifications — Try again') and a neutral bell while loading.
- **G02-P1** · Accounts Pulse · `lib/features/admin/admin_dashboard_home.dart:795`  
  While the customer list or the bank accounts are still loading, or if either read fails, 'Outstanding' and 'Bank & cash' print a confident 'Rs 0' beside a real 'Sales today' (same on :796 for accounts). No spinner, no error. Confirmed in code. Severity corrected from blocker: all three lists sit behind one access rule (firestore.rules:641-653, :743) and the tile already waits for the largest of them, the vouchers (:779), so in normal use the false zero is a flash while the page loads; it lasts only when one of the two small lists stalls or fails by itself.  
  *Fix:* Each money tile waits for the lists it needs (skeleton) and shows 'Could not load' with retry; never print a figure from a list that has not arrived.
- **G02-P10** · Dashboard · `lib/features/admin/admin_dashboard_home.dart:45`  
  The whole home screen — greeting, procurement tiles and money tiles included — is built only after the leads have loaded. A login with no lead access (for example HR with only User Management) lands on 'Could not load your dashboard — Your account does not have access to this data. Ask an admin to grant it under User Management.' as their front door.  
  *Fix:* Greeting and each block render independently; a block the user may not read is left out, not turned into an error page.
- **G02-P13** · Procurement Pulse · `lib/features/admin/admin_dashboard_home.dart:710`  
  The procurement tiles come from a provider that turns 'still loading' and 'failed' into empty lists (admin_hotel_desk.dart:205-206), so they read 0, 0, 0, 0 and '—' until data arrives, and for good if a read fails.  
  *Fix:* Skeleton tiles while loading; inline 'Could not load' with retry on failure.
- **G02-P39** · DELIVERY (Procurement Desk tab) · `lib/features/admin/admin_delivery.dart:176`  
  Loading and a failed read both render as the empty notes — 'No suppliers yet. Add them under Vendors.', 'Nothing distributed yet…', 'No pulls recorded yet…'. The one screen that exists to answer 'is it working' answers 'nothing has happened' when it has simply not read yet. System Logs already fixed this exact fault (admin_logs.dart:194-197). Severity corrected from blocker: every login that can open the tab is allowed all three reads (suppliers on procurement.view, the tab's own gate; send-outs and reads for any staff — firestore.rules:365, :485, :517), so the false 'nothing happened' is wha…  
  *Fix:* Each of the three blocks gets skeleton, explained error and retry.
- **G02-P45** · Accounts Pulse · `lib/features/admin/admin_dashboard_home.dart:393`  
  A staff member with the 'System Admin' role who is not in the Accounts department is shown 'Accounts Pulse' on the home screen, but the database lets only Super Admins and Accounts-department staff read the books (firestore.rules:641-653, :743). They see 'Loading the books…' and then, for good, 'Could not load the books — open the Finance Dashboard for details.' — and the Finance Dashboard is not in their sidebar (it is gated on _accountsDept, admin_dashboard.dart:112-114 and :167-168). The comment above the gate says it uses the same checks as the sidebar (:381-386); for this role it does no…  
  *Fix:* Show the block on exactly the sidebar's finance rule (Super Admin, or Accounts department with accounts.view); a login that may not read the books sees no block. Access rules untouched.
- **G03-P23** · Saved-quotation load banner (loading bar / could not load / saved in the Sheets… · `lib/features/admin/quotation/admin_quotation_builder.dart:462`  
  The failed-load banner says 'reopen it' but offers no button; the staff member must leave and find the row again. It also says 'do not save over it until it loads' while nothing locks Save: once the blank form is filled in, 'Save quotation' is live (and, per G03-P1, makes a new number rather than saving over anything). The not-found case ('The fields below start blank — check the number before saving', line 428) is the same.  
  *Fix:* 'Try again' in the banner and Save locked while the record is not loaded.
- **G04-P10** · Quotations · `lib/features/admin/quotation/admin_quotation_list.dart:156`  
  Pressing Refresh, or coming back from the builder, reloads in the background. If that reload fails the spinner simply stops: the old rows stay and nothing says the list is out of date. Staff believe they are looking at the current list.  
  *Fix:* On a failed refresh keep the rows and show a toast or inline note 'Could not refresh — showing the list from <time>' with Retry.
- **G04-P11** · Quotations · `lib/features/admin/quotation/quotation_adapter.dart:1227`  
  A saved quotation whose record has an unknown type, client type or status, or no date, is dropped from the list (lines 1269-1300). The count of dropped rows is kept in lastListSkipped but no screen reads it (no use outside the adapter), so the quotation is simply missing and nobody is told.  
  *Fix:* Show 'N quotations could not be shown' with the numbers when the adapter reports skipped rows.
- **G04-P12** · CONFIRMED BOOKINGS · `lib/features/admin/quotation/quotation_adapter.dart:1356`  
  A booking with no take-off or return date, or an unknown type, client type or status, is dropped from the bookings list (lines 1360-1386); the skipped count is never shown. The booking exists on the server but is invisible here, and so cannot be picked for a voucher from the row.  
  *Fix:* Show the skipped count with the booking numbers; list incomplete bookings with a 'missing dates' mark instead of hiding them.
- **G04-P41** · HOTEL / VISA / TRANSPORT + ZIYARAT / SERVICE CATALOG (rate master tabs) · `lib/features/admin/quotation/admin_quotation_masters.dart:200`  
  The four lists load separately so that 'one failing tab never hides the others' (comment at lines 53-56), but every tab checks the single shared _error, so one failed list replaces all four tabs with 'Could not load masters'.  
  *Fix:* Keep an error per list: show the lists that loaded and a Retry on the one that failed.
- **G04-P52** · Issue-and-open voucher (snackbar 'Voucher <number> for <subject>') · `lib/features/admin/voucher_action.dart:71`  
  Any failure other than 'not ready' prints the raw exception text in a snackbar — for example 'Exception: API answered 502 with no JSON.' or 'Exception: Sign in as staff first.' (lib/data/admin_api.dart:149 and 163), or a timeout's technical name after 30 seconds.  
  *Fix:* Map failures to plain sentences ('Could not reach the server. The voucher was not issued. Try again.') with a Retry.
- **G04-P55** · Download voucher PDF (finance row button) · `lib/features/admin/widgets/voucher_pdf_button.dart:38`  
  The icon starts building a PDF and returns at once: no busy state while it builds, no message when the file is saved, and if the build fails the error is never caught, so nothing at all happens. Staff click again and again.  
  *Fix:* Await the build: spinner on the icon, 'Voucher PDF downloaded' toast, plain error with Retry.
- **G04-P59** · VOUCHERS · `lib/features/admin/quotation/quotation_adapter.dart:676`  
  [added on verification] Voucher issue, the bookings list and the rate lists all go through one gateway call. If that call ends in anything other than a finished job - the server refuses the request (lib/data/admin_api.dart:51-53), or the job is still running after 90 seconds ('Still running — the Gateway is taking longer than usual. It has NOT failed: check again shortly, do not re-click.', lib/data/admin_api.dart:107-108) - the adapter throws that message away and shows 'Could not reach the quotation system. Check the connection and try again.' (lines 674-679). On the VOUCHERS tab that tells…  
  *Fix:* Keep the gateway's own meaning: 'The voucher is still being issued. Do not press again; check in a minute.' for a slow job, the server's reason for a refusal, and 'check the connection' only for a real network failure.
- **G05-P3** · Central Leads register · `lib/features/admin/admin_hotel_desk.dart:748`  
  'Pause' / 'Resume' in both register dialogs call saveSettings with no try/catch (lines 749-753 and 897-901). The buttons are shown to anyone with crm.edit, but firestore.rules:834 ('allow write: if isSuperAdmin();') lets only the super admin write /settings. For other staff saveSettings throws (admin_providers.dart:1891-1896), nothing catches it, and the press does nothing and says nothing; the status line keeps saying 'Connected'.  
  *Fix:* Wrap the write in the shared guarded action so a refusal is shown, and only offer Pause / Resume to accounts that can change settings.
- **G05-P10** · Procurement Desk · `lib/features/admin/admin_hotel_desk.dart:2129`  
  Quotes and vendors are read as 'value ?? const []'. While they load, or if either stream fails, every row shows 0 in 'Quotes', the KPI tiles show 0 and 'VENDORS 0', with no loading or error sign. Staff read it as 'no quotes came back'.  
  *Fix:* Show a skeleton in the Quotes column and KPI tiles until quotes arrive, and an inline 'Quotes could not be loaded - Try again' banner on failure.
- **G05-P33** · Sheet codes · `lib/features/admin/admin_hotel_desk.dart:1671`  
  If the two settings reads fail, the error is swallowed ('catch (_) {/* offline: empty rows say so */}', line 1611) and every row shows 'not configured', which is the same text as a value that was never set. The dialog also appears only after both reads finish, with nothing shown while waiting.  
  *Fix:* Loading state, then either the values or 'Could not load the codes - Try again'.
- **G05-P37** · Send <request number> to vendors / Re-send <request number> to vendors? · `lib/features/admin/admin_hotel_desk.dart:3056`  
  Pressing 'Send' first reads the delivery record (up to 10 seconds, line 3049) and then writes the flag with no try/catch and no busy state. During the wait the button looks idle and can be pressed again; if the write is refused nothing happens and nothing is said.  
  *Fix:* Disable the button and show 'Sending…' from the first press; show the refusal in the dialog.
- **G05-P38** · Communications — <request number> · `lib/features/admin/admin_hotel_desk.dart:3318`  
  The communications log shows a spinner until its three reads return. If one fails (no connection, no permission) the FutureBuilder has no error branch, so the spinner never stops and nothing explains why.  
  *Fix:* Error state with the reason and 'Try again'.
- **G05-P54** · Ask <vendor> to re-quote / Reject this quote / Reopen this quote · `lib/features/admin/admin_hotel_desk.dart:4578`  
  'Reject', 'Send request' (re-quote) and 'Reopen' write to the quote, the supplier message queue and the audit log with no try/catch (lines 4634-4661). If a write is refused nothing is shown; if the first write succeeds and the second fails the quote is marked 'Revision requested' but the supplier is never messaged, and the success message is skipped. 'Reopen this quote' opens a dialog with a title and buttons but no text.  
  *Fix:* Guarded writes with a visible error, and a sentence in the Reopen dialog saying what reopening does.
- **G05-P57** · Procurement Desk · `lib/features/admin/admin_hotel_desk.dart:1024`  
  Errors are shown as raw exception text: 'Failed: Exception: ...', 'Could not queue the retry: [cloud_firestore/permission-denied] ...' (line 2660), 'NOT queued — ...' (line 3504), 'Approve failed midway: ... — check the quote status before retrying.' (line 5298), 'Delete failed: ...' (line 3819).  
  *Fix:* One error component that says what failed, whether anything was changed, and what to do next; technical text behind 'Details'.
- **G06-P12** · Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'M… · `lib/features/admin/admin_hotel_desk.dart:4184`  
  A status change is three writes in a row — the request, the customer's tracker, the audit log (:250-287). If the second or third fails, the shared helper shows red 'Failed: ' plus the raw exception (lib/features/admin/widgets/admin_ui.dart:769), although the request's status has already changed and the customer's tracker has not. Staff are told it failed and may tap again.  
  *Fix:* Report partial results in words ('Status changed here, but the customer's tracker did not update — Retry') and never show raw exception text.
- **G06-P18** · No customer voucher issued yet / Voucher {number} · `lib/features/admin/voucher_action.dart:38`  
  The voucher opens in a new tab only after the network call returns, which browsers treat as an unrequested pop-up and may block; the card then shows only 'Voucher {number}' and an 'Open voucher' button that repeats the same call-then-open path, plus a snackbar behind the dialog; there is no plain link to click. Any failure other than 'not ready' prints the raw exception text (lib/features/admin/voucher_action.dart:71). Shared code, already recorded as G04-P52 and G04-P53; it affects this screen the same way.  
  *Fix:* After issuing, show 'Open' and 'Download' links on the card itself and plain-language errors.
- **G06-P34** · Remove media? · `lib/features/admin/admin_hotel_desk.dart:4886`  
  'Remove' writes to the quote with no error handling and no message either way (:4876-4888). For a user without the manage right, or on a failed connection, the dialog closes and the attachment is still there, with no explanation. The same is true of 'Save (mark reviewed)' and 'Re-run extraction' in the ticket dialog.  
  *Fix:* Run these writes through the shared guarded-action helper and confirm success with a toast.
- **G06-P59** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:6522`  
  'Save' has no visible busy state (a hidden double-press guard only, :6512-6513). On success the dialog just closes. On failure the message is a snackbar with raw exception text on the page behind the dialog — the placement this same dialog's notes call out as invisible on a short window (:6345-6347) — so a refused save can look like a dead button.  
  *Fix:* Saving state on the button, an inline error at the top of the form, and a 'Vendor saved' toast.
- **G06-P73** · Add hotel / Edit {hotel name} · `lib/features/admin/admin_hotel_desk.dart:8015`  
  'Add hotel' and the edit pencil show to every desk user, but only super admins and service departments may save (firestore.rules:347). Others fill in the form and get 'Nothing was saved: ' plus exception text as a snackbar behind the dialog. 'Save' has no visible busy state (a hidden double-press guard only, :8005-8006) and no success message.  
  *Fix:* Hide or disable editing for users who cannot save; inline error and a 'Saved' toast.
- **G06-P77** · RECENT SYNC FAILURES / No sync failures recorded. · `lib/features/admin/admin_hotel_desk.dart:8094`  
  If the read of the failure log itself fails (refused, offline), `async.value` is empty and the panel shows a green tick and 'No sync failures recorded.' (:8098-8107). The comment above the widget says 'an empty panel that says nothing is indistinguishable from one that failed to load' (:8085-8087) — here a failed load is shown as the all-clear.  
  *Fix:* Add a third state: 'Could not check recent syncs' with Retry.
- **G06-P81** · No customer voucher issued yet / Voucher {number} · `lib/features/admin/admin_hotel_desk.dart:4345`  
  'Open voucher' is shown to every desk user once a voucher exists (:4341), on the stated ground that opening 'needs neither' permission (:4338-4340). But the button does not open a stored link: it makes the same server call as 'Issue voucher' (:4375-4376, POST /admin/voucher/{id}), and the server refuses that call without vouchers.issue or procurement.manage (server/app.js:926-927). A staff member without either right presses 'Open voucher', sees the spinner, and gets the server's refusal as raw text in a snackbar behind the dialog (lib/features/admin/voucher_action.dart:71). The voucher never…  
  *Fix:* Open the stored voucher link directly for staff who may view the request, or show the button disabled with 'Ask a colleague who can issue vouchers'. Server permissions unchanged.
- **G06-P82** · Ask the vendor to book / Tell the vendor to issue · `lib/data/admin_api.dart:108`  
  When the server has not answered within the wait (90 seconds for these actions, lib/data/admin_api.dart:75-76), the gateway client raises 'Still running — the Gateway is taking longer than usual. It has NOT failed: check again shortly, do not re-click.' Every caller in this range prints that under a failure heading: 'Issue request failed: Still running — … It has NOT failed' (lib/features/admin/admin_hotel_desk.dart:4475-4476), the dialog titled 'Email not sent' (:5030), 'Could not send the code: …' (:6567), '{action} failed: …' (:6912). Staff are told it failed and that it has not failed in …  
  *Fix:* Treat 'still running' as its own state — 'Still sending. The result will appear here.' — keep the action locked, and show the outcome on the request when it lands.
- **G06-P83** · Connection test — {vendor} · `lib/features/admin/admin_hotel_desk.dart:5882`  
  'Test connection' is offered to every desk user (:5750-5753). When the supplier's sheet answers correctly, the code records that on the vendor (`tokenOk`, :5879-5882) inside the same try block as the web request — a write that needs the vendor-management right (firestore.rules:366-367). For a user without that right the write is refused, the catch treats it as a network failure, and the dialog reads 'Unreachable from this browser ([cloud_firestore/permission-denied] …). This can be a cross-origin limit rather than a real fault …' although the connection had just been confirmed. (Read from the…  
  *Fix:* Show the result of the check first and treat the record-keeping write as best effort; or run the check on the server.
- **G07-P1** · New procurement request · `lib/features/procurement/new_request_dialog.dart:244`  
  The dialog closes itself (line 249) straight after starting the Leads & CRM copy without waiting for it. If that copy fails once the dialog has gone, the warning 'was raised, but did NOT reach Leads & CRM' is dropped: it is only shown `if (mounted)` (line 241), and a closed dialog is no longer mounted (it would appear only if the failure came back during the short closing animation). Nobody is told: the request is on the desk but the lead never appears in Leads & CRM.  
  *Fix:* Report the outcome from the desk page, not from the closed dialog: a persistent notice 'Raised MF-REQ-… but it is missing from Leads & CRM — Retry'.
- **G07-P2** · New procurement request · `lib/features/procurement/new_request_dialog.dart:203`  
  The request is saved in two steps. If the second step fails after the first worked, staff see 'Could not save: …' with the form still open; pressing 'Raise request' again creates a second request with a new number while the first has already gone to suppliers.  
  *Fix:* After the first write succeeds, treat the request as raised: close with its number and show any follow-up failure as a warning, never as 'Could not save'.
- **G07-P13** · Services registry · `lib/features/admin/vendor_pipeline_dialogs.dart:65`  
  'Services registry' and 'Vendor notification pipelines' read their settings before showing anything, with no error handling (lines 63-69 and 882-893). The hub has already closed, so if the read fails the owner presses 'Open' and nothing happens: no dialog, no message.  
  *Fix:* Open the panel immediately with a loading state and show 'Could not load these settings — Try again' on failure.
- **G07-P20** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:761`  
  After a rotation, 'Save' first marks every supplier as 'token not updated'. That step runs before the address check and outside the error handling (which starts at line 783). If it fails (connection, or more than 500 suppliers in the one batch), 'Save' does nothing and shows nothing. If the address then fails its check, staff read '… not saved.' although the supplier flags were already written.  
  *Fix:* Validate first, then run all writes inside one guarded step with a visible saving state and a clear failure message.
- **G07-P49** · Register template / Edit template · `lib/features/admin/admin_wa_vendor_templates.dart:463`  
  'Save' writes to the database with no error handling and no busy state. If the write fails, the dialog stays open and nothing is shown; the manager cannot tell whether the template was registered.  
  *Fix:* Guard the write, show 'Saving…', and print the failure in the dialog.
- **G07-P63** · WhatsApp Templates · `lib/features/admin/admin_whatsapp_templates.dart:95`  
  Only 'still loading' is handled. If the stored templates fail to load, the page fills every editor with the default wording and every switch on, exactly as if that were what is saved, with no error. A 'Save all templates' from that state would replace the real wording with the defaults.  
  *Fix:* Show 'Could not load the templates — Try again' and keep the editors locked until the real values arrive.
- **G07-P64** · WhatsApp Templates · `lib/features/admin/admin_whatsapp_templates.dart:75`  
  `_saveAll` has a try with a finally and no catch. When the save fails, the button goes back from 'Saving…' to 'Save all templates' and nothing is shown; the owner believes twenty edited messages were saved.  
  *Fix:* Catch the failure and show it in place; keep an 'unsaved changes' marker until a save succeeds.
- **G07-P76** · Twilio / WhatsApp Setup · `lib/features/admin/admin_twilio.dart:132`  
  Saving is two writes: the credentials, then the status markers. If the second fails, staff read 'Save failed: <raw exception>' although the credentials were already replaced, and the page keeps showing the old SID ending.  
  *Fix:* Report each step ('Account details saved; status could not be updated — Retry') in plain words.
- **G07-P88** · My notifications · `lib/features/admin/admin_notify_matrix.dart:436`  
  'Save' closes the dialog whether or not the save worked: on failure the red message appears and the person's choices are gone. If the account has no email, 'Save' does nothing and says nothing (line 425).  
  *Fix:* Close only on success; keep the choices and show the error in the dialog otherwise.
- **G08-P7** · WORK · `lib/features/admin/booking_detail.dart:423`  
  Ticking a task or choosing a state starts a write that is neither awaited nor guarded. A refused write produces no message; the tick just does not stay.  
  *Fix:* Show the tick as pending until the write returns, and an inline 'Could not save — try again' on failure.
- **G08-P36** · HISTORY · `lib/features/admin/booking_detail.dart:762`  
  HISTORY shows the word 'Loading…' until data arrives and never checks for a failure. If the read is refused it says 'Loading…' for as long as the booking is open.  
  *Fix:* Use the shared timeline with a skeleton, an explained error and 'Try again'.
- **G08-P47** · Booking detail — loading / 'That booking could not be loaded.' / 'is not there … · `lib/features/admin/booking_detail.dart:62`  
  A failed load prints the raw exception after the sentence (for example '[cloud_firestore/permission-denied] …'), with only 'Close' to press. Loading is a bare spinner in an otherwise empty pop-up. The list has the same habit: 'A connection problem, not lost data.' followed by the exception text.  
  *Fix:* Explained error states ('You do not have access to this booking' / 'Could not reach the server') with 'Try again', and a skeleton while loading.
- **G09-P15** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports_panel.dart:70`  
  If invoices are still loading or failed to load, every money report silently uses the component estimate as 'Selling' and zeros for Received, and can be exported like that with no warning.  
  *Fix:* Show a loading/error band in money reports until invoices are loaded and disable export while they are not.
- **G10-P1** · Report dialog (title per report, e.g. 'Trial Balance', 'Profit & Loss (1 Dec 26… · `lib/features/admin/admin_finance.dart:3227`  
  Every report takes a one-time snapshot with ref.read and treats 'not loaded' or 'failed' as 'no data'; the dialog never refreshes. For the ledger, accounts and parties this is usually masked: the landing Dashboard's 'Accounts Pulse' (admin_dashboard_home.dart:391-397, 778-796) watches those three streams for every user who can open Reports, and the providers are not autoDispose (finance_providers.dart:25-44), so they are normally loaded already. Booking files are loaded only by File Costing and Finance Dashboard, so opening 'Department-wise Profit' or 'Service-wise Profit' first shows 'Total …  
  *Fix:* Build each report from ref.watch inside the report view and wrap it in the shared loading/error state, so a report is only ever drawn from loaded data.
- **G10-P5** · New Booking File / File <file no> · `lib/features/admin/admin_finance.dart:2767`  
  Save File uses try/finally with no catch. If the save fails, the button flips from 'Saving…' back to 'Save File', the dialog stays open and no message appears; the error dies as an unhandled exception. The rules let any accounts member write bookingFiles (firestore.rules:760-762), so the usual cause is the connection. saveDoc writes the file first and the activity entry second (admin_providers.dart:624-634): if only the second write fails, a NEW file is already saved while the dialog still looks unsaved, and pressing 'Save File' again creates a second file with a new MF-FILE number.  
  *Fix:* Run the save through the shared guarded-write helper so a failure shows a plain message and success shows 'File MF-FILE-... saved'.
- **G10-P7** · Voucher row · `lib/features/admin/admin_finance.dart:803`  
  One tap on the green tick writes approved: true with no confirmation, no message and no error handling (saveDoc is called directly, not through runGuarded). If the write fails, nothing is shown and the PENDING chip simply stays; if it succeeds the chip just disappears. There is no way to undo an approval. The rule (canApprovePosting, firestore.rules:668-675) matches the 'approve' gate, so refusals are rare; the cost is the missing confirmation and feedback, not wrong books.  
  *Fix:* Approve through the guarded-write helper with a snackbar 'Voucher MF-VCH-... approved' and Undo, plus a 'Pending approval' filter with bulk approve.
- **G10-P14** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:1421`  
  The chart-of-accounts top-up runs after the button has switched to 'Saving…' but outside the try. If it fails (read refused, offline), the exception escapes, the button stays 'Saving…' disabled for good and no message appears; the user must close the dialog and lose what they typed.  
  *Fix:* Move the seeding inside the guarded block (or run it once at section load) so a failure is reported and the button re-enables.
- **G10-P15** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:1480`  
  Non-permission failures show the raw exception text (e.g. '[cloud_firestore/unavailable] ...'). The same pattern appears in 'Import failed: $e' (2322), 'Could not save $typeLabel: $e' (1949) and the shared 'Failed: $e' from runGuarded used by Void, Delete file and Save account.  
  *Fix:* Map errors to plain sentences ('No connection — nothing was saved, try again') and keep technical detail behind a 'Details' link.
- **G11-P2** · Bank Reconciliation · `lib/features/admin/admin_reconcile.dart:168`  
  Ticking an entry calls saveDoc with no error handling (admin_reconcile.dart:168-173). Firestore shows the tick at once, then silently removes it if the write is refused (the finTxns update rule also checks invoiceDeptAgrees/fxAgrees, firestore.rules:749-757). No message says why; on a long list the accountant may not notice the tick vanished. Severity corrected from blocker: the tick visibly reverts and the DIFFERENCE does not move, so the books are not misstated.  
  *Fix:* Wrap each tick in the shared guarded write, show the row as saving, and report a failure on that row.
- **G11-P5** · Bank Reconciliation · `lib/features/admin/admin_reconcile.dart:43`  
  While accounts or vouchers load, or if they fail, the screen shows an empty 'Cash / bank account' dropdown and 'Pick a cash or bank account to begin.' — no spinner, no error.  
  *Fix:* Gate the page on both streams with the shared skeleton and error state.
- **G11-P6** · Service Costing · `lib/features/admin/admin_finance_saas.dart:281`  
  While packages, rates or costs load, or if the cost read is refused, Service Costing shows 'No packages or rates found.' or every row as 'no cost set' — staff may re-enter costs that already exist.  
  *Fix:* Show the shared skeleton while loading and an explained error when any of the three streams fails.
- **G11-P18** · Delete <number>? · `lib/features/admin/admin_invoices.dart:790`  
  The detail dialog's 'Delete' (Super Admin only) awaits deleteInvoiceDoc with no try/catch and no success message: on failure the dialog simply stays open with nothing said, on success it closes silently. The list's Delete path reports both ('Deleted <n> and <k> auto ledger entries.' / 'Delete failed: …'). Severity corrected from blocker: a failure leaves the document visibly in place, nothing is lost.  
  *Fix:* Route both delete paths through one guarded call that reports 'Deleted INV... and n ledger entries' or the reason it failed.
- **G11-P38** · Compound Journal Entry · `lib/features/admin/admin_journal.dart:170`  
  While the chart of accounts loads, or if it fails, every 'Account' dropdown is empty with no explanation.  
  *Fix:* Gate the form on the accounts stream with the shared loading and error states.
- **G11-P43** · Finance Users & Permissions · `lib/features/admin/admin_finance_saas.dart:1282`  
  While loading, or on a refused read, the page says 'No finance sub-users configured yet.' — an admin may re-create users who already exist.  
  *Fix:* Shared skeleton and error state.
- **G12-P18** · Duplicate campaign · `lib/features/admin/admin_marketing.dart:546`  
  Duplicate's existence check (line 480) and its batch commit have no try/catch. If either fails the operator sees nothing at all; no copy appears and no message says why.  
  *Fix:* Guard the duplicate with a busy state and an explained error.
- **G12-P19** · No campaigns yet · `lib/features/admin/admin_marketing.dart:564`  
  'Create Saudi Promo campaign' has no success message, no busy state and no error handling: a refused or dropped write leaves the empty state unchanged with no explanation.  
  *Fix:* Busy state on the button, then 'Saudi Promo campaign created' or a plain error.
- **G12-P22** · New campaign / Edit — <slug> · `lib/features/admin/admin_marketing.dart:1086`  
  Non-timeout save failures print the raw exception (e.g. 'Bad state: a campaign with the url ...', '[cloud_firestore/permission-denied] ...'). Status changes do the same: '${p.slug} › $status FAILED — the live page is unchanged. $e' (line 422).  
  *Fix:* Map known errors (address taken, no permission, offline) to sentences; keep the raw text behind 'Details'.
- **G12-P40** · Customer documents · `lib/features/admin/admin_leads.dart:1540`  
  If loading the booking's documents fails (no permission, offline), snapshot has an error and no data, so the dialog spins forever with no message.  
  *Fix:* Explained error with 'Try again'.
- **G12-P42** · Convert to booking (opens the New Booking form prefilled) · `lib/features/admin/admin_leads.dart:1657`  
  After the booking is created, marking the lead Won is unguarded; if it fails the booking exists, the lead stays open, and the error is uncaught. The duplicate check (bookingForLead) also runs with no busy indicator.  
  *Fix:* Guard the Won write and report 'Booking created, but the lead could not be marked Won' with a retry.
- **G13-P6** · Package row (title, type pill, price, Move up / Move down / Download PDF / Hide… · `lib/features/admin/admin_packages.dart:276`  
  'Hide from website' / 'Show on website' fires an un-awaited saveDoc. On success the icon flips with no message; on failure nothing is said. A refusal needs packages.publish without packages.edit/create (firestore.rules:140), which no built-in profile or department default has (every one that holds publish also holds edit, permissions.dart:271, 367, 375), so in practice the silent case is a dropped connection: the icon can flip from the local cache and then flip back, and staff may believe a package is hidden when it is still live.  
  *Fix:* Await the write, show 'Hidden from the website' / 'Now live on the website' toast, and a readable error on refusal.
- **G13-P9** · Delete this item? · `lib/features/admin/admin_content_cms.dart:364`  
  After 'Delete this item?' is confirmed the delete is fired without await: no 'Deleted' message, and a failed delete vanishes silently. The eye toggle on the same row (line 334, repo.setEnabled) is also un-awaited and silent. The screen gate (content.edit) matches the rules (canEditContent), so the silent case is a connection failure rather than a refusal.  
  *Fix:* Await both writes through the guarded helper with a toast on success and a readable error on failure.
- **G13-P10** · Categories / Services / Rate options panel · `lib/features/admin/admin_services_cms.dart:598`  
  Every write on the Services & Rates panels is fire-and-forget: Delete (598), 'Move up' (562, repo.setOrder) and 'Disable (hide from site)' / 'Enable' (572, repo.setEnabled). No success message, and failures are silent. The screen gate (_serviceDepts, admin_dashboard.dart:91) matches the rules (isServiceDept), so the silent case is a connection failure rather than a refusal.  
  *Fix:* Await each write with toast and readable error, as the dialogs on the same screen already do.
- **G13-P20** · Pricing (tab) — Booking price calculator · `lib/features/admin/admin_content_cms.dart:887`  
  Pricing, AI Bot texts, Hero and Contact & Footer write settings/*, which only the Super Admin may write (firestore.rules:834), yet the section is opened by content.edit. A content editor fills the form, presses Save and always gets a red bar beginning 'Nothing was saved: Bad state: permission-denied: system settings can only be changed by the Super Admin account…' — the reason is there but wrapped in programmer text, and only after the work is done.  
  *Fix:* Show these four forms read-only to non-Super-Admins with a plain note up front; strip 'Bad state:' from the message.
- **G14-P15** · Currency Rates · `lib/features/admin/admin_settings.dart:52`  
  'Save rates' has only try/finally (admin_settings.dart:51-64). If the write throws, the button goes back from 'Saving…' to 'Save rates' and nothing is said; if the write never completes, the button stays on 'Saving…' with no timeout. Either way the owner is not told the rates are not live. Settings is Super-Admin-only, so the permission-denied case cannot arise, which makes this rare.  
  *Fix:* Show an error toast or inline message on failure, success toast only on success.
- **G14-P18** · WhatsApp & Push Notifications · `lib/features/admin/admin_settings.dart:689`  
  'Save notification settings' has try/finally only (admin_settings.dart:686-704). If the write throws, the button just returns to its label with no message; if it hangs, it stays on 'Saving…' with no timeout. The owner can believe WhatsApp/mute changes are live when they are not. Rare (Super-Admin-only page), but the consequence is missed alerts.  
  *Fix:* Guarded save with an error toast; success toast only after the write resolves.
- **G14-P23** · Marketing & Tracking · `lib/features/admin/admin_settings.dart:748`  
  If reading settings/marketing fails, the error is swallowed: the 'Meta Pixel ID' and 'Google Tag Manager container ID' fields look empty, as if nothing were configured. Pressing 'Save tracking settings' then writes blanks, switching ad tracking off. Typing before the read returns is also overwritten when it lands.  
  *Fix:* Show a loading state, then either the values or an error with Retry; keep Save disabled until loaded.
- **G14-P43** · Connection OK / Connection test failed — <name> · `lib/features/admin/admin_sheets.dart:143`  
  A failed 'Test connection' shows the error text as-is in the dialog body (Text('$error')), e.g. 'Exception: API answered 502 with no JSON.' or whatever error string the server's syncLeadSheet returned (lib/data/admin_api.dart:163-173). The Apps Script 'Manage deployments' paragraph from sheets_sync.dart:195-199 is not what this dialog shows; it surfaces in the Column mapping snackbar 'Could not read the sheet headers: <raw>' (admin_sheets.dart:635) and in the browser-fallback 'Sync failed: …' toast.  
  *Fix:* Plain failure reason and next step, with the technical text in a collapsible 'Details'.

### major · status-clarity (64)

- **G01-P10** · Awaiting access · `lib/features/admin/admin_dashboard.dart:450`  
  A switched-off account cannot reach the 'Awaiting access' card: by the database rules (firestore.rules:1007-1008, isStaff() at :20-24) it may not read its own staff record, so it gets the 'Could not check your access … This is a connection problem' card (G01-P1) instead; admin_providers.dart:84 would show 'Awaiting access' only if that read succeeded. A brand-new account that can read its record sees 'Awaiting access', which sends it to 'Staff', a section that does not exist; it is called 'User Management'. (corrected after the consolidated audit's check: was 'a suspended person is told they …  
  *Fix:* Separate 'No access yet' from 'Account suspended', and name 'User Management' exactly.
- **G02-P7** · Pipeline & Payments · `lib/features/admin/admin_dashboard_home.dart:367`  
  Every lead figure is counted from only the newest 250 enquiries plus 250 bookings loaded (admin_providers.dart:205). 'Converted (all)' and 'Lost' are therefore not all-time. For a department user the tiles count only their own department's share of that company-wide window (:49-55). Leads & CRM reaches further back by itself when that share is thin (admin_leads.dart:297-303) and has a 'Load older leads' button (admin_leads.dart:416); the Dashboard has neither, so its numbers can be far too low and then jump after Leads & CRM has been opened. Nothing says so.  
  *Fix:* Label the tiles with what they cover ('in the latest 500 leads') or give the strip a period selector; stream and counts unchanged.
- **G02-P23** · CRM Insights KPI cards · `lib/features/admin/admin_crm_insights.dart:88`  
  'Total leads' and every table count only the newest 250 enquiries plus 250 bookings loaded; 'Actions today' counts within the 80 newest activity entries and the list shows 30 of them with no 'showing 30 of N'. The owner reads caps as totals.  
  *Fix:* State the window ('latest 500 leads') or add a period filter and 'Load older'.
- **G02-P26** · Campaign performance / Source performance / Department performance / Staff perf… · `lib/features/admin/admin_crm_insights.dart:132`  
  Anything whose department is blank or not a known id is labelled 'Umrah Packages' (Department.byId falls back to umrah, lib/data/models/cms_models.dart:28). Activity entries are stored with a blank department by default (lib/data/models/cms_models.dart:1136), so lines in 'TEAM ACTIVITY — TODAY' can credit another team's work to 'Umrah Packages' (:159). Leads with no department are sent to Sales when read (admin_providers.dart:287-290), so the Department table is hit only by a blank or unrecognised department value — which then shows as a second 'Umrah Packages' row.  
  *Fix:* Show 'No department' for unknown ids; grouping keys unchanged.
- **G02-P32** · System Logs · `lib/features/admin/admin_logs.dart:163`  
  Anything that has not failed gets a green tick: a Gateway job still 'running', a notification 'not processed yet', 'HELD' or 'skipped', an office message still 'queued'. Green reads as delivered.  
  *Fix:* A status pill per row with distinct tones: Sent, Waiting, Held, Failed.
- **G02-P33** · NOTIFICATIONS (System Logs tab) · `lib/features/admin/admin_logs.dart:301`  
  'Failures only' on NOTIFICATIONS keeps only rows with a failed WhatsApp send. A row marked 'GAVE UP after N attempts' (drawn red by :369) with no failed WhatsApp entry disappears from the filter, and push failures never turn a row red at all.  
  *Fix:* The filter uses the same rule that colours the row, and push failures count.
- **G02-P34** · System Logs · `lib/features/admin/admin_logs.dart:47`  
  Each tab holds only the newest 120 records with no 'showing latest 120', no 'load older', no search and no date filter. 'Failures only' can then say 'No failed emails on record. 🎉' while older failures exist.  
  *Fix:* Say the window, add 'Load older', search by recipient or reference, and a date filter.
- **G03-P12** · Type & customer (step 1) · `lib/features/admin/quotation/admin_quotation_builder.dart:1362`  
  The 'Quotation type' chips can be changed at any time. Steps then disappear from the rail, but lines already entered on the hidden steps stay in the quotation: they are still added into the totals, saved and printed, and the staff member can no longer see or remove them.  
  *Fix:* Ask before changing the service when lines exist ('Hotel lines will be removed / kept?'), or show hidden lines as a visible 'other items' list.
- **G03-P25** · Autosave chip ('Autosave on' / 'Autosaved 14:32') · `lib/features/admin/quotation/admin_quotation_builder.dart:1073`  
  The green chip with a cloud-and-tick icon reads 'Autosaved 14:32', and the popup promises 'Your draft autosaves as you type. Close anytime — continue from the list, exactly where you left off.' The draft is kept only in this browser's storage, one draft per staff name. On another computer, or after starting a second new quotation, it is not there. When the browser refuses storage the chip stays on 'Autosave on' for ever. After the first successful save autosave stops for good (`_finishAutosave`, line 187) but the chip keeps showing the old 'Autosaved HH:mm' (it is tied to how the page was ope…  
  *Fix:* Truthful wording and icon ('Draft kept on this computer'), a warning state when the draft cannot be stored, and after a save replace the chip with the saved state ('Saved as MFLY-…' / 'Unsaved changes').
- **G03-P37** · Payments & review (last step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2565`  
  'Add payment' puts the payment in the list on screen and updates 'Remaining Balance (PKR)', which looks final. It is only kept when the whole quotation is saved; nothing says so. On an already saved quotation (the natural case: 'Add each payment as it arrives') it is lost on leaving (see G03-P4), and pressing 'Save quotation' to keep it issues a new quotation number while the original stays unpaid (see G03-P1). A payment with no date chosen is silently dated today (line 2452) although the button still reads 'Choose date'.  
  *Fix:* Mark unsaved payments ('Not saved yet'), default the date visibly to today, and tie into the unsaved-changes check.
- **G03-P44** · Type & customer (step 1) · `lib/features/admin/quotation/quotation_draft_store.dart:85`  
  Four things staff type on step 1 are never sent with 'Save quotation': 'Document title', 'Remarks', 'Agent / Agency' and 'Agent code'. The save payload has no place for them (lib/features/admin/quotation/quotation_adapter.dart:235-362; the draft store keeps them only in the browser and says they 'never reach the server', lines 21-25). The title prints on the PDF made in that sitting and the remarks on the Simple PDF; all four are blank when the quotation is reopened. The agent pair is the strangest: the checklist will not let a travel-agent (B2B) quotation be saved without it, yet it is neith…  
  *Fix:* UI only, no payload change: mark 'Document title' and 'Remarks' as 'Printed on this PDF only — not kept with the saved quotation', and on reopen show a clear notice listing what must be re-entered (agent details, document title, remarks, language) before any PDF is made. Whether the fields should be stored, and what the agent pair is for, are owner decisions (backend contract).
- **G04-P4** · Quotations · `lib/features/admin/quotation/admin_quotation_list.dart:526`  
  At the scrolled layout each flexible column gets about 108px, so 'MFLY-UMR-2026-0315' prints as 'MFLY-UMR-20…' and 'Umrah Full Package' as 'Umrah Full Pac…' (both visible in test/goldens/phase1-list-rows.png). Every Umrah quotation of the year shows the same truncated number; staff cannot tell rows apart without opening them.  
  *Fix:* Give the number column a fixed width that fits the full MFLY number in tabular figures and never truncate it.
- **G04-P7** · KPI strip (Drafts / Sent to customer / Confirmed / Follow-up needed) · `lib/features/admin/quotation/admin_quotation_list.dart:652`  
  The card counts Sent plus Follow-up (lines 631-635) but tapping it filters to Sent only (line 656), so whenever there are follow-up quotations the card's number is larger than the rows it opens (corrected after the consolidated audit's check: the earlier '5 and 3' was an illustration, not a measurement). 'Confirmed' counts four statuses — Confirmed, Partially Paid, Fully Paid, Paid Closed (line 636) — and its tap shows only Confirmed (line 664). The same follow-up quotations are counted again under 'Follow-up needed', so the four cards do not add up to anything.  
  *Fix:* Make every card's number equal the rows its tap shows (filter by the same set it counts) and count each quotation once.
- **G04-P8** · KPI strip (Drafts / Sent to customer / Confirmed / Follow-up needed) · `lib/features/admin/quotation/admin_quotation_list.dart:648`  
  The Drafts card says 'incl. 1 autosaved draft', but the number counts only saved quotations with status Draft (line 630); the autosaved draft lives in this browser and is not in the list. A staff member with one autosaved draft and nothing saved reads '0 — incl. 1 autosaved draft'.  
  *Fix:* Either add the autosaved draft to the count or word it '+ 1 unsaved draft on this computer'.
- **G04-P22** · Quotations · `lib/features/admin/quotation/admin_quotation_list.dart:176`  
  An admin sees every staff member's quotations in one list, but no column shows who prepared each one and there is no filter by staff member, so the admin cannot see whose quotation it is without opening it.  
  *Fix:* Add a 'Prepared by' column and filter to the admin view.
- **G04-P44** · HOTEL / VISA / TRANSPORT + ZIYARAT / SERVICE CATALOG (rate master tabs) · `lib/features/admin/quotation/admin_quotation_masters.dart:138`  
  When the live lists are not available the tab shows invented rows named 'SAMPLE — Mock Hotel (not a real rate)' (lib/features/admin/quotation/quotation_adapter.dart:736). The note says rates are shown as 0, but they print as a dash (line 191), and the line under each heading still says 'N rows from the ADMIN workbook — read-only here.' (line 226) about rows that are not from the workbook.  
  *Fix:* A clear 'Sample data — real rates are not connected yet' badge on the table itself, and no claim that the rows come from the workbook.
- **G05-P8** · Procurement Desk · `lib/features/admin/admin_hotel_desk.dart:587`  
  'Sync all vendor sheets' skips every vendor whose sheet is managed by the Gateway (lines 567-573, and syncVendorSheet returns (0, null) at line 305). On a desk where all vendors are Gateway-managed the big dark button always answers 'Synced 0 quotations from all vendor sheets.', which reads as 'no supplier has quoted'.  
  *Fix:* Say how many vendors were checked and how many are automatic ('3 vendors sync automatically; 0 manual sheets to check'), and demote the button to the overflow menu.
- **G05-P16** · REQUESTS (tab) · `lib/features/admin/admin_hotel_desk.dart:561`  
  The 'Completed' chip shows cancelled requests too (isTerminal is completed or cancelled, procurement.dart:111). Staff looking for finished jobs get cancelled ones mixed in.  
  *Fix:* Rename to 'Closed' or split into 'Completed' and 'Cancelled'; show a count on each chip.
- **G05-P17** · REQUESTS (tab) · `lib/features/admin/admin_hotel_desk.dart:2904`  
  The CSV and PDF exports, and the optional 'Check-in' column (line 2873), print the stored defaults for requests that have no dates, rooms or travellers: '1 Jan 2000' for check-in and check-out, '1' room and '2' pax on a flight or visa request (defaults at lib/data/models/hotel_procurement.dart:294-298). The on-screen summary avoids this with hasCheckIn / hasRooms / hasPax; the export does not.  
  *Fix:* Export and column show a blank when hasCheckIn / hasCheckOut / hasRooms / hasPax is false.
- **G05-P29** · Diagnostics · `lib/features/admin/admin_hotel_desk.dart:1457`  
  A check that could not run is stored with status null, which the dialog draws as a spinner (lines 1521-1526). 'Vendor sheets in Drive could not list - ...' and 'Suppliers needing attention read failed - ...' (line 1313) therefore spin for ever beside their error text, and 'Copy report' prints them as still running.  
  *Fix:* A separate 'Could not check' state with its own icon and a retry.
- **G05-P39** · Communications — <request number> · `lib/features/admin/admin_hotel_desk.dart:3424`  
  Icons contradict the text: a green tick beside 'No quotation yet' and 'Not yet delivered to the customer' (line 3442), a red error icon beside 'No vendor WhatsApp recorded' (line 3401) and 'No fan-out record yet' (line 3387) when nothing has gone wrong. Vendor messages are listed by stored id, 'revision › vendor <id>' (lines 3418-3419), and no line shows a time.  
  *Fix:* Three states (done, failed, nothing yet) with a neutral icon for the third; vendor names and timestamps on every line.
- **G06-P7** · Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'M… · `lib/data/models/procurement.dart:98`  
  The chips take their text from the status labels, and the label for AWAITING_CUSTOMER_CONFIRMATION is written for the customer's tracker: 'Awaiting your confirmation'. On the staff screen the chip therefore reads 'Move to: … Awaiting your confirmation', as if the agent's own confirmation were wanted. The same label is the success message ('MF-REQ-… › Awaiting your confirmation', :4188) and the audit entry.  
  *Fix:* Give staff screens their own display text ('Waiting for customer') through a display map, leaving the stored status id and the customer-facing label unchanged.
- **G06-P15** · Booking filed by {vendor} / ISSUED by {vendor} · `lib/features/admin/admin_hotel_desk.dart:4293`  
  When the supplier's document was only partly read, could not be read, or reading is switched off, the card says so in one small italic grey line under the summary (:4302-4303). The code comment asks for it to be 'as prominent as the facts themselves' (:4222-4224); it is the least prominent thing on the card. The 'missing' list prints the internal field names.  
  *Fix:* Show a warning badge and banner on the card ('Check this document — travel dates were not read') with the missing items in plain words.
- **G06-P41** · {n} supplier(s) still in the old list · `lib/features/admin/admin_hotel_desk.dart:5624`  
  The count compares the old list with `vendors`, which at this point is the list already narrowed by the desk chip (:5615-5620). With a desk selected (say Transport), every old-list supplier that is already moved but serves another desk is counted as 'still in the old list'. Staff press 'Move them across' and are told '0 supplier(s) moved across, {n} already there.' The banner stays.  
  *Fix:* Count against the full vendor list, not the filtered one.
- **G06-P45** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5697`  
  An inactive vendor — one that receives no requests — differs from an active one only by a slightly greyer circle behind its initial. The details dialog has an 'INACTIVE' pill (:6088); the list does not. Services, tier and 'Include in auto fan-out' are not shown in the list at all.  
  *Fix:* Add a Status column with an 'Inactive' / 'Not receiving requests' badge and a Services column.
- **G06-P52** · {vendor name} (vendor details) · `lib/features/admin/admin_hotel_desk.dart:6141`  
  For a vendor set up the current way (the company creates the sheet; there is no endpoint address — the form itself says 'the old per-sheet script is no longer used', :6983) the details show, in bold red, 'Sheet endpoint: NOT CONFIGURED — new requests will not reach them'. 'Test connection' adds a red cross 'Outbound: no sheet endpoint. New requests will NOT reach this vendor.' (:5991-5994), and its reply check looks for a 'Request No' column in the sheet's first tab (:6029-6035) — which on a company-created sheet is the instructions page, as the sync function's own note says (:330-335); that …  
  *Fix:* Base the connection status on how the vendor is actually connected, and show one line: 'Connected through the company sheet' or what is missing.
- **G06-P80** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:7405`  
  The 'Priority' box says 'Higher first. Blank = unranked'. A blank box is saved as 0 (:6486), and the server orders suppliers inside a tier by the smaller number first, treating only a missing value as last (functions/request-fanout.js:1070-1071). So a blank vendor is placed ahead of every numbered one, and a vendor given 10 to put them first comes after vendors with 1, 2 or blank — and can be the one left out when the list is capped. The helper text is wrong on both points. (Read from the code; not run. Which direction is intended is a business decision — see the flags.)  
  *Fix:* Replace the free number with a control whose meaning is stated and true (an ordered 'Send to first' list, or '1 = first'), and show the resulting order in the vendor list. Server sorting unchanged unless the business decides otherwise.
- **G06-P84** · Sheet Gateway (sheet tools and status strip inside the vendor form) · `lib/features/admin/admin_hotel_desk.dart:7114`  
  'Create sheet' is available on 'Add vendor' before the vendor has ever been saved (:7646-7651). In that case the new sheet id is only put into the form (:7061-7062); the write to the vendor record is skipped because there is no record yet (:7069-7070). The result strip still says 'Sheet created. ID … — saved on the vendor record. Shared with {email} as Editor.' If staff then press 'Cancel', or 'Save' fails, a sheet exists in Drive and is already shared with the supplier while no vendor points at it — the orphan-sheet situation the code's own notes describe (:7055-7060).  
  *Fix:* On a new vendor, save the vendor as part of 'Create sheet' (or require Save first) and say exactly what was saved; warn before closing a form that holds an unsaved sheet.
- **G06-P86** · {vendor name} (vendor details) · `lib/features/admin/admin_hotel_desk.dart:6164`  
  'RECENT QUOTES' prints each quote's rate through the rupee formatter — 'MF-REQ-… · Rs 1,500 · Twin' — but `rate` is the number the supplier typed in their own currency (:374-376). A SAR 1,500 quote is listed as 'Rs 1,500'. The approve code in this same file records that reading a SAR figure as rupees once under-priced a stay by PKR 109,500 (:5117-5120); the quotation tile avoids it by showing the converted price, this list does not.  
  *Fix:* Show the supplier's figure with its own currency ('SAR 1,500') and, where the rate is known, the rupee equivalent.
- **G07-P16** · Services registry · `lib/features/admin/vendor_pipeline_dialogs.dart:143`  
  There are two places to set a margin: this 'Margin %' and the separate 'Margins' panel. A rule in 'Margins' for the same service wins and this number is then ignored (lib/data/models/margin.dart:165-171, 206-215), but neither screen says so. An owner can change 'Margin %' here and see no change in prices.  
  *Fix:* Show margins in one place; if both stay, show 'Overridden by the Margins rule for Hotels (12%)' next to the field.
- **G07-P21** · Rotate the sheet token? · `lib/features/admin/vendor_pipeline_dialogs.dart:568`  
  Pressing 'Generate new token' changes the live password on the server at once (the server updates the Gateway and the stored setting in the same request). The confirmation says 'After saving:' and the pipeline form still offers 'Cancel', which suggests nothing is final yet. Pressing 'Cancel' leaves the new password live and skips the step that marks suppliers as needing an update.  
  *Fix:* Make rotation its own finished action: confirm, show progress, then 'Password replaced' with the follow-up list; do not tie it to the form's Save.
- **G07-P22** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:417`  
  The test button sits inside the address field and is enabled by what is typed there, but it sends no address: it tests the address and token already saved. An owner who pastes a new address and presses test reads 'Gateway reachable, token VALID.' about the old one.  
  *Fix:* Label it 'Test saved connection', or disable it while the field differs from the saved value with 'Save first to test'.
- **G07-P37** · <Service> — sample message · `lib/features/admin/vendor_pipeline_dialogs.dart:1106`  
  'Preview' shows a fixed text that is the same for every service apart from its name, even when an approved template (with different wording) will be sent, and even when WhatsApp is switched off for that service. The Vendor WhatsApp Templates page asks the server for the real values; this one does not.  
  *Fix:* Use the server preview and say whether a template or free text will be used.
- **G07-P43** · Procurement settings (tab 'What the words mean') · `lib/features/admin/procurement_settings.dart:197`  
  The only explanation of the status words the desk uses every day is a tab inside a dialog that only the super admin can open (the 'Settings' button is hidden for everyone else, lib/features/admin/admin_hotel_desk.dart:2200). The agents who meet 'QUOTATION SELECTED' and 'NEED BOOKING' cannot see what they mean.  
  *Fix:* A 'Status guide' any desk user can open, linked from each status chip.
- **G07-P54** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:736`  
  Two pills sit side by side and can disagree: a green 'ACTIVE' next to a red 'REJECTED BY META' or 'SID NOT FOUND', or a grey 'NOT VALIDATED'. Staff read 'ACTIVE' as 'working'.  
  *Fix:* One combined status per row: 'Delivering', 'Waiting for approval', 'Rejected', 'Not found', 'Switched off', 'Not checked yet'.
- **G07-P73** · Twilio / WhatsApp Setup · `lib/features/admin/admin_twilio.dart:176`  
  While the settings are loading, and whenever they fail to load, the page shows the red pill 'not configured' and hides the test panel. A working setup looks broken until the data arrives, or for good if it does not.  
  *Fix:* A 'Checking…' state and an explained error, separate from 'Not connected'.
- **G07-P74** · Twilio / WhatsApp Setup · `lib/features/admin/admin_twilio.dart:216`  
  'WhatsApp is armed' and the green pill only mean that credentials were saved once. The company-wide WhatsApp switch in Settings is not consulted (and saving here deliberately does not turn it on, lines 122-124), so the page can say 'armed' while every WhatsApp is switched off.  
  *Fix:* Status reads from both: 'Connected — WhatsApp is switched off in Settings' with a link.
- **G07-P91** · New procurement request · `lib/features/procurement/new_request_dialog.dart:254`  
  The success message always says the request 'fans out to the Air tickets suppliers now'. The form reads none of the switches that can stop that: the master 'Vendor sheet pipeline' switch, 'Auto fan-out on new request', the service's own on/off, or the compulsory fields (no screen outside the settings dialog reads `pipelineEnabled`, `autoFanout` or the registry's `enabled`). A request that will sit on the desk as 'PIPELINE OFF', 'HELD' or 'NOT SENT' is announced to the agent as already sent to suppliers.  
  *Fix:* Say only what is known: 'Request MF-REQ-… created.' and let the desk row show whether it went to suppliers; or read the switches first and say 'Created — waiting for a manual send'.
- **G07-P92** · Services registry · `lib/features/admin/vendor_pipeline_dialogs.dart:106`  
  The intro promises that a switched-off service is 'hidden from the desk filter'. Nothing in the console reads that switch: the desk's filter chips come from a fixed list (lib/features/admin/admin_hotel_desk.dart:522-539) and the New request form offers all eight services from its own list (lib/features/procurement/new_request_dialog.dart:61-70). The only console reader of settings/serviceRegistry is the margin calculation (lib/features/admin/admin_hotel_desk.dart:171). So after the owner closes a service, agents can still pick it and raise requests, which then sit unsent.  
  *Fix:* Hide or mark closed services in the New request form and the desk filter ('Hajj — closed'), or change the sentence to what really happens.
- **G08-P10** · Morning board tiles (DEPARTING TODAY, TOMORROW, OVERDUE TASKS, AWAITING SUPPLIE… · `lib/features/admin/admin_booking_crm.dart:47`  
  The tile 'PAYMENT OUTSTANDING' (and the view of the same name) counts live bookings that have no invoice number. A booking with an invoice and nothing paid is not counted. The small caption 'no invoice raised' is the only hint.  
  *Fix:* Rename the tile and view to 'No invoice yet' (the lens logic and its tests stay as they are).
- **G08-P60** · Add booking · `lib/features/admin/booking_quick_add.dart:418`  
  Only 'Save & Open' hands the new booking back to the screen that opened the form. When Add booking was opened from a lead with 'Convert to booking' and the agent saves with 'Save & New' or 'Save & Duplicate' and then presses 'Done', the booking exists but the lead is not marked Won, the lead stays open on screen and the booking is not opened (lib/features/admin/admin_leads.dart:1651 returns when nothing is handed back). From the list, the same exit simply returns to the list with no booking opened.  
  *Fix:* Return the bookings saved in the sitting when the form closes, so the lead is marked Won after any successful save; from a lead, offer one save button only.
- **G09-P6** · Month / week grid with event chips · `lib/features/admin/booking_calendar_view.dart:296`  
  The chips say gold = 'Task due' and red = 'Deadline', but an unconfirmed service start is also drawn gold and an overdue task red, and every deadline is red even months away. Colours on the grid cannot be read against the legend.  
  *Fix:* Use one colour per event type plus a separate urgency marker (icon or badge) that the legend explains.
- **G09-P7** · Day list (e.g. 'Wed 3 December 2026') · `lib/features/admin/booking_calendar_view.dart:257`  
  A Makkah hotel deadline stored as 23:59 AST is shown as '01:59 AST' — the time is converted to the browser's clock but labelled with the booking's timezone, so the desk reads a deadline two hours wrong.  
  *Fix:* Either show the time in the event's own timezone with its label, or show local time labelled 'PKT' (and the original in a tooltip).
- **G09-P9** · Month / week grid with event chips · `lib/features/admin/booking_calendar_view.dart:195`  
  A busy day in month view shows two or three chips and silently scrolls the rest inside a 96px cell; nothing says there are more, so events are missed.  
  *Fix:* Show at most N chips and a '+N more' link that opens the day view.
- **G09-P10** · Booking CRM > Calendar · `lib/features/admin/booking_calendar_view.dart:93`  
  The calendar draws only the bookings currently loaded (newest 300 by last update). A booking nobody touched recently but travelling next month is simply absent, and the calendar, unlike Reports, never says so.  
  *Fix:* State the loaded window on the calendar ('Showing 300 most recently updated bookings — Load more') or load by date range.
- **G09-P13** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports.dart:485`  
  In the margin report 'Invoiced' is the invoice net of tax while 'Outstanding' is the gross balance, so Invoiced minus Received does not equal Outstanding on any taxed invoice — accounts staff will think the figures are wrong.  
  *Fix:* Rename the column to what it is ('Revenue (net of tax)') or add the gross invoice total beside it; the figures themselves stay.
- **G09-P14** · Report picker ('OPERATIONS' / 'MONEY' / 'BY SERVICE') · `lib/features/admin/booking_reports.dart:251`  
  'Profit by service' promises one row per service, but a Hotel + Visa booking lands in a row called 'Hotel, Visa' (and two hotels give 'Hotel, Hotel, …'), so the table is one row per combination and the service totals are not there.  
  *Fix:* Correct the description to what the table does, or (business decision) split each booking's figures per service.
- **G09-P37** · COSTING & PROFIT · `lib/features/admin/booking_costing.dart:146`  
  The Selling caption says 'estimate — no invoice yet' whenever bookingMoney() finds no live invoice: while invoices are still loading, when the booking's invoice was cancelled, and when it is older than the newest 250 invoices the console loads. An Accounts user reads 'no invoice yet' on a booking that has an invoice number, and the profit shown is the component estimate.  
  *Fix:* Say which case it is ('Invoice INV-… is cancelled — using the estimate', 'Invoice not loaded — using the estimate', 'Loading invoice…'); never 'no invoice yet' when b.invoiceNumber is set.
- **G10-P21** · <party name> — Ledger · `lib/features/admin/admin_finance.dart:1977`  
  Pending (unapproved) vouchers are left out of the party ledger, the list balance and the aging, and the account ledger (2990) does the same. An accountant who has just recorded a customer receipt that is waiting for approval sees the balance unchanged and nothing explains why.  
  *Fix:* Show pending entries greyed with a 'Pending approval' tag and a note such as '2 pending entries (Rs 45,000) not yet in the balance'.
- **G11-P3** · Bank Reconciliation · `lib/features/admin/admin_reconcile.dart:135`  
  'DIFFERENCE' shows the absolute value only, so 'PKR 12,000' does not say whether the bank shows more or less than the ticked entries — the accountant cannot tell which way to look.  
  *Fix:* Show a signed difference with words: 'Bank is PKR 12,000 higher than cleared entries'.
- **G11-P7** · Service Costing · `lib/features/admin/admin_finance_saas.dart:327`  
  The header 'x/y costed · margin Rs ...' adds the selling price of every item but the cost of only costed items, so uncosted items count as 100% margin and the margin figure is inflated.  
  *Fix:* Compute the summary over costed items only and show uncosted items as a separate count.
- **G11-P11** · Invoices & Receipts · `lib/features/admin/admin_invoices.dart:151`  
  The 'Outstanding' and 'Collected (receipts)' tiles are summed over all loaded documents, not the department-scoped list below them and not the active filters. A sales agent sees company-wide totals that do not match their own list; filtering to 'Paid' leaves Outstanding unchanged.  
  *Fix:* Compute the KPI strip from the same scoped (and, if wanted, filtered) rows the table shows, and label the scope.
- **G11-P12** · Invoices & Receipts · `lib/features/admin/admin_invoices.dart:205`  
  Only the newest 250 documents are loaded; the 'Invoices' tile says 'within the loaded window' but 'Outstanding' and 'Collected' say nothing, so older unpaid invoices silently drop out of the outstanding total.  
  *Fix:* Label every tile with the period it covers, or compute totals server-side across all documents.
- **G11-P37** · Compound Journal Entry · `lib/features/admin/admin_journal.dart:336`  
  If debits equal credits but a line has no account chosen, the badge reads 'OUT BY PKR 0' and 'Post journal' stays disabled — the user sees a zero difference and no reason.  
  *Fix:* Show the specific blocker ('Line 2 needs an account') next to the disabled button.
- **G11-P42** · Add Finance User / <email> · `lib/features/admin/admin_finance_saas.dart:1453`  
  Switching 'Account enabled' off marks the user 'DISABLED' in the list, but neither finPermsProvider nor the finance rules read the flag: the user keeps every permission ticked.  
  *Fix:* Either enforce the flag or remove the switch; until then the redesign must not present it as access control (business decision).
- **G11-P60** · Tax & Charges · `lib/features/admin/admin_finance_saas.dart:750`  
  Staff add 'Service Fee 2%' under 'CUSTOM CHARGES', see 'Charges saved.', and believe it is now charged. Nothing in lib/ reads settings/pricing.charges: the invoice editor never applies it and the booking calculator reads only Tax % and Discount % (booking_screen.dart:328-332). The remove confirm ('will stop being applied to new invoices immediately') and the subtitle ('available for invoices') describe an effect that does not exist. [added on verification]  
  *Fix:* Until the owner decides (business flag), label the list as 'Not applied anywhere yet' or hide it; never promise an invoice effect.
- **G11-P62** · Add Finance User / <email> · `lib/data/models/finance_models.dart:493`  
  The 'PERMISSIONS' checklist offers 14 rights, but 7 of them are checked nowhere: 'View dashboard, ledgers & vouchers', 'Create invoices & receipts', 'View reports', 'Manage chart of accounts', 'View backend costing', 'Edit entries', 'Manage finance sub-users'. An admin who sets someone to 'View Only' believes they cannot post or edit the chart of accounts; unticking 'View reports' hides nothing; ticking 'View backend costing' alone still shows 'Accounts Admin only' on Service Costing (it requires 'costing', admin_finance_saas.dart:279). [added on verification]  
  *Fix:* Show only permissions that are enforced, or mark the others 'not enforced yet' until the owner decides (business flag).
- **G11-P64** · Journal <ref> posted · `lib/features/admin/admin_journal.dart:180`  
  A poster without the 'approve' right files the journal as PENDING (approved: canApprove, :101, :116), but the success screen says 'Journal JV-… posted' and '<n> lines · PKR … balanced' with a green tick. Only the activity log says 'awaiting approval'. The accountant believes the ledger already reflects the entry; reports and statements leave it out until someone approves it. The visa import (S24) does say 'Entries are posted as PENDING'. [added on verification]  
  *Fix:* Success state names the status: 'Journal JV-… sent for approval — it counts once a finance admin approves it' when not approved.
- **G12-P28** · Lead detail (customer name as title, 'booking'/'inquiry' pill) · `lib/features/admin/admin_leads.dart:1138`  
  Status, Dept and Assign are dropdowns with the underline removed, reading as plain text ('Status: New', 'Dept: Sales Department', 'Assign: nobody') among up to seven outlined buttons in one Wrap. There is no primary action, and moving the lead to another department makes it vanish from a department user's own queue with no message.  
  *Fix:* A labelled property panel (Status, Department, Assigned to, Follow-up, Payment, Documents) with clear controls, and one primary button.
- **G12-P44** · Campaign card (name, status pill, routing pill, form pill, stats line, icon act… · `lib/features/admin/admin_marketing.dart:326`  
  'Preview' opens the public production URL, which shows the PUBLISHED content (or 'promotion ended'), not the draft just edited. Staff think they previewed their changes.  
  *Fix:* Label it 'Open live page' and add a real draft preview inside the editor.
- **G13-P19** · Reviews (tab) · `lib/features/admin/admin_content_cms.dart:318`  
  Reviews submitted by customers arrive hidden (firestore.rules:167 forces enabled == false). The list shows them only as greyed-out text with a crossed eye; nothing says 'Waiting for approval' and the eye tooltip says 'Show on site'. New staff do not know reviews are waiting.  
  *Fix:* A 'Waiting for approval' badge and filter, and an 'Approve' action that performs the same setEnabled write.
- **G13-P33** · New Group Ticket (edit: Edit Group Ticket) · `lib/features/admin/admin_group_tickets.dart:855`  
  The Status dropdown is overridden on save without telling anyone: picking 'Sold Out' while seats are above 0 saves 'Available'; a new ticket saved with the default '0' seats saves as 'Sold Out'. Staff see a different status in the list than the one they picked.  
  *Fix:* Show under the Status field 'Status follows seats: 0 seats = Sold Out' and reflect the computed status live before saving.
- **G14-P6** · User Management · `lib/features/admin/admin_staff.dart:139`  
  Accounts that are effectively unrestricted are only revealed by a small outlined button 'Apply department defaults (N)' and a hover-only info icon whose text uses 'permission map'. Rows themselves do not mark which people currently have unlimited access.  
  *Fix:* Show a warning banner above the list ('N accounts have no permissions set and can do anything') and a row badge 'Unrestricted', with the banner's action opening the existing dialog.
- **G14-P21** · Bank Transfer Details · `lib/features/admin/admin_settings.dart:188`  
  The description says these bank details are for the website booking page. They are also the payment block on every quotation PDF (lib/core/utils/export/quotation_pdf.dart:403) and on server-rendered quotation emails (server/app.js:876, :2026). An admin clearing them 'because the website moved' removes bank details from all quotations.  
  *Fix:* Say plainly: 'Printed on every quotation PDF and quotation email.'

### major · responsive (45)

- **G01-P8** · Top bar (back / forward, group › section title, date, bell, dark mode, View web… · `lib/features/admin/widgets/admin_topbar.dart:162`  
  On a 390px phone the fixed controls (padding 24, menu 48, back 40, forward 40, bell 48, dark mode 48, View website 48, account chip 50, two 13px dividers, two 4px gaps) add up to 380px. The section title is a Flexible next to a Spacer, so it can take at most half of what is left: 5px. It shows as nothing or a lone '…'. The group crumb and date are already hidden at 760px and below, so with the drawer closed a phone user has no page name at all; at 360px the row overflows and the account chip is cut off. Arithmetic from the widget sizes; not run on a phone.  
  *Fix:* On phones show only menu, title and bell; move back/forward, dark mode and View website into the drawer or account menu.
- **G01-P39** · Top bar (back / forward, group › section title, date, bell, dark mode, View web… · `lib/features/admin/widgets/admin_topbar.dart:78`  
  The squeeze in G01-P8 is not only a phone problem. From 761px the group word, the date pill and the full name-and-role chip all come back, and from 980px the rail takes another 248px, while the title still gets only half of the leftover width (it shares it with the Spacer at line 162). Measured on the 1280px reference render (docs/admin-redesign/screenshots/before/redesign-topbar.png) everything except the title needs about 690px, 738px with the menu button. That leaves the title about 15px at 768px (tablet upright), 20 to 45px between 980 and 1,024px (tablet on its side, rail showing) and ne…  
  *Fix:* Give the title the space first: let the date pill, group word and name text drop out in that order as the bar narrows, cap the chip's name with an ellipsis, and stop the Spacer competing with the title.
- **G01-P44** · Notification events · `lib/features/admin/admin_notify_matrix.dart:235`  
  Each event row in 'Notification events' has fixed cells: a 108px priority box, four 70px tick-box cells ('In-app', 'WhatsApp', 'Push', 'Email') and a 74px 'On' switch, 470px before the event name gets any room, inside a Row that cannot wrap. On a 390px phone the dialog offers about 286px, so the row overflows and the right-hand boxes and the switch are cut off; the name column only becomes readable from about 700px. The channel words and 'On' are repeated on all 36 rows at 9.5px instead of one heading row. Arithmetic from the widget sizes; not run on a phone.  
  *Fix:* One sticky heading row; on phones one card per event with the channels as labelled switches.
- **G02-P6** · KPI card (DashboardKpiCard) · `lib/features/admin/dashboard/dashboard_kpi_card.dart:78`  
  The value is one line at 32px (maxLines: 1, ellipsis) beside a fixed 44px icon. With four tiles per row on a 1280px laptop the text column is about 146px; with two per row on a phone about 79px. A rupee figure such as 'Rs 250,000' is cut to 'Rs 250,…' and 'PAYMENT PENDING' to 'PAYMENT P…'. Arithmetic from the code; needs a visual check.  
  *Fix:* Value scales down to fit (never ellipsised), icon moves above or disappears at narrow widths, label may wrap to two lines.
- **G02-P24** · Campaign performance / Source performance / Department performance / Staff perf… · `lib/features/admin/admin_crm_insights.dart:242`  
  Four 13-column tables in sideways scrollers, with 9.5px headings, no sticky first column, no sorting and no search. On a phone the campaign name scrolls off and the numbers lose their row label. It is also a different table from the one the rest of the console uses.  
  *Fix:* One shared table (sticky first column, sortable, card rows on a phone), the four groupings as tabs.
- **G03-P27** · New quotation — what are you quoting? · `lib/features/admin/quotation/quotation_new_flow.dart:200`  
  On a phone the popup is about 262 pixels wide inside, the grid goes to one column and each service card is forced to about 100 pixels high; the icon, name and step count alone need about 100 pixels plus 32 of padding, so the description vanishes and the bottom of every card is cut. The popup title uses the 32-pixel page headline style (`AppType.h2`, line 155) and wraps over four or five lines beside the close button.  
  *Fix:* Cards sized by content (a list on phone), dialog title in the dialog size, full-screen sheet below 600 pixels.
- **G04-P3** · Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp,… · `lib/features/admin/quotation/admin_quotation_list.dart:511`  
  The table needs 9 columns x 120px + 560px of actions = 1,640px (minimum-width rule at lib/features/admin/widgets/app_table.dart:329-338). On every laptop the content area is narrower, so the table scrolls sideways and Print, WhatsApp, Duplicate and 'More actions' start off the right edge; the project's own 1440px-wide golden (test/goldens/phase1-list-rows.png) shows 'Download PDF' already clipped. At 390px the actions are four screen-widths away.  
  *Fix:* Keep the number, customer and one actions menu inside the visible width at every size; move secondary actions into a row menu and switch to cards on a phone.
- **G04-P21** · Quotations · `lib/features/admin/quotation/admin_quotation_list.dart:446`  
  On a phone the fixed blocks above the table stack up: the toolbar wraps to several rows, the four 190px KPI cards stack one per row, the notice wraps to five lines and the resume card keeps a three-part Row (line 702). Together they are taller than the screen, and because the page itself does not scroll the table gets no room at all.  
  *Fix:* Let the whole page scroll on narrow screens: collapsed filters, a horizontally scrolling KPI strip, the resume card stacked, quotations as cards.
- **G04-P28** · CONFIRMED BOOKINGS · `lib/features/admin/quotation/admin_quotation_bookings.dart:320`  
  The bookings table needs 8 x 120px + 420px = 1,380px, so it scrolls sideways on a 1366px laptop and the two row buttons start off-screen; on a phone they are three screen-widths away.  
  *Fix:* Fit the row into the available width (number, customer, dates, one action); cards on a phone.
- **G05-P9** · Procurement Desk · `lib/features/admin/admin_hotel_desk.dart:2162`  
  The page is a fixed Column: title, toolbar Wrap, 13 KPI tiles, tab bar, then Expanded for the tab content. Nothing scrolls. At 390px the toolbar and tiles wrap to many rows and take more than the screen height, leaving the table no room. Worked out from the layout code, not seen on a device.  
  *Fix:* Make the header, KPI strip and tabs part of one scrolling page (sticky tab bar), with the KPI strip collapsing to a horizontal scroller on phones.
- **G05-P14** · REQUESTS (tab) · `lib/features/admin/admin_hotel_desk.dart:2407`  
  The filter line is a Row of five chips ('Open', 'Quoted', 'Approved', 'Completed', 'All'), a Spacer, a 220px search box (line 2409) and two icon buttons. It cannot wrap; by estimate it overflows below about 700px of content width and the export buttons are pushed off the edge. The check_toolbars guard passes today only because it counts labelled buttons, not chips and icon buttons (tool/build/check_toolbars.mjs:63-64); the row has the same Row-with-Spacer shape the guard exists to stop.  
  *Fix:* A wrapping filter bar: segmented status control that scrolls, search that takes the full width on its own row at phone size, export in a menu.
- **G05-P21** · More actions (request row menu) · `lib/features/admin/admin_hotel_desk.dart:2677`  
  Menu items reuse hover-tooltip sentences as labels: 'Internal costing sheet (PDF) — supplier costs & margins. Never send to a customer', 'Communications log — every sheet, WhatsApp and email touch for this request'. Each item is a Row with un-wrapped text (line 2607), so the menu is extremely wide on desktop and overflows a 390px screen. 'Delete request' sits in the same list with a grey icon.  
  *Fix:* Short labels with an optional second line of help; Delete separated and red.
- **G05-P34** · Margins & currency · `lib/features/admin/admin_hotel_desk.dart:1828`  
  Each per-service and per-supplier row is a fixed 118px name (line 1793) plus an 88px dropdown (line 1799) plus two flexible boxes plus, for suppliers, a remove icon. In a dialog on a 390px screen the 'Margin' and 'Round up' boxes get about 15px each or less.  
  *Fix:* Stack each rule as a small card at narrow widths: name, type, margin, round-up on separate lines.
- **G05-P46** · <request number> — <customer name> (request dialog) · `lib/features/admin/admin_hotel_desk.dart:4142`  
  The dialog footer is one Row: 'Set final rate', 'Need booking', 'Payment received', the words 'Move to:' and then seven status chips in whatever width is left. The three buttons and the label need about 500px, so on a phone the row overflows; in the 900px dialog the chips wrap to about three rows and take height from the quotations list above (the dialog is capped at 640px high, line 3925). Each quotation is also a single Row of text, price, three icons and three buttons (line 4691) that cannot wrap.  
  *Fix:* Sticky footer with the next step as one button and the rest in a menu; quote cards that stack their action row under the facts.
- **G06-P6** · Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'M… · `lib/features/admin/admin_hotel_desk.dart:4142`  
  The footer is one Row (:4056): three buttons sized to their labels, the label 'Move to:' and an Expanded block of seven chips. The fixed part needs about 500px. On a phone (~326px inside the dialog) the chips get no width and the row overflows, so the status chips cannot be used. At the dialog's full 900px width the chips have about 370px and wrap to three or four lines, taking height from the list of quotations inside a dialog capped at 640px. tool/build/check_toolbars.mjs does not catch this Row: the guard only looks at Rows that contain a Spacer and no Expanded, Flexible or Wrap.  
  *Fix:* Make the footer a wrapping action bar: one primary button, a 'More' menu, and a single 'Change status' menu instead of seven chips.
- **G06-P26** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:4691`  
  Each quotation is one Row: details, price, up to three icon buttons, 'Revise', 'Reject', 'Approve'. The right-hand part needs about 500px. On a phone the details column gets nothing and the row overflows, so the buttons that decide the request are cut off. On a laptop the details column is about 320px, so the vendor name and its badges (a Row that cannot wrap, :4696) and the long joined facts line are cramped.  
  *Fix:* Make the tile a card that stacks: details, then price, then one primary button and a 'More' menu.
- **G06-P43** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5680`  
  The header is a Row: an Expanded help sentence, then 'Excel', 'PDF' and 'Add vendor' at their label widths (about 335px, :5630-5682). On a phone the sentence is left about 20px and runs down the screen one or two letters per line. Each vendor row then gives up to five icon buttons (~200px) priority over the vendor's name.  
  *Fix:* Page header with the title, one primary 'Add vendor' button and an overflow menu for exports; row actions in a single menu.
- **G06-P62** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:7486`  
  The WhatsApp verification line is a Row with the sentence in an Expanded, then a Spacer, then 'Send code', 'Enter code' and 'Mark verified' (about 300px). The sentence and the Spacer split what is left, so in the 460px dialog the 150-character sentence 'Not verified — messages will still be SENT to this number. …' is set in a column about 70px wide, a dozen or more lines tall; on a phone the three buttons alone exceed the width and the row overflows. (Worked out from the layout code; not measured.)  
  *Fix:* Put the sentence on its own line above a wrapping row of buttons.
- **G07-P5** · New procurement request · `lib/features/procurement/new_request_dialog.dart:273`  
  This is the only dialog in the group with a hard-coded width. On a phone the two side-by-side pairs ('Phone / WhatsApp' + 'Email', 'Lead source' + 'Lead destination') get about 120px each, the dropdown text 'Register + vendors' does not fit, and a 14-field Umrah form scrolls inside a small box.  
  *Fix:* Full-screen sheet on phones, single column, sticky action bar.
- **G07-P31** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:646`  
  Two pairs of fields are fixed side by side. On a phone each gets about 120px: 'Quiet from (hour 0–23, PKT)', 'Max vendors per request' and their one-line helpers are cut off.  
  *Fix:* Stack fields in one column below ~480px.
- **G07-P51** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:737`  
  Each row puts the name and two status pills in a line that cannot wrap, next to six icon buttons (about 288px). On a phone there are ~40px left for the name and pills, so the row overflows; on a desktop a long name with 'DISABLED — sends blocked' and 'AWAITING META APPROVAL' can also run out of room.  
  *Fix:* A table on desktop with one status column and a row menu; cards on phones.
- **G07-P80** · Notification events · `lib/features/admin/admin_notify_matrix.dart:212`  
  Every row carries 462px of fixed-width controls (priority 108, four channels at 70, switch 74) in a line that cannot wrap, inside a dialog that is about 342px wide on a phone. The matrix cannot be used at 390px.  
  *Fix:* A table on desktop; one card per event with labelled toggles on phones.
- **G08-P25** · Morning board tiles (DEPARTING TODAY, TOMORROW, OVERDUE TASKS, AWAITING SUPPLIE… · `lib/features/admin/admin_booking_crm.dart:397`  
  Nine tiles of 190px each sit in one sideways-scrolling row about 1,780px long with no scrollbar or arrow. Beside the 248px sidebar a 1440px laptop shows not quite six, so 'Payment outstanding', 'Refund owed' and 'Ready to travel' are off-screen. The row cannot be dragged with a mouse (the app keeps Flutter's default, which allows drag-scrolling by touch and trackpad only), so on a desktop with a mouse the last three tiles are reached only with Shift + scroll wheel; nothing on screen says so.  
  *Fix:* Let the KPI strip wrap to two rows on desktop and a two-column grid on phones, or show a scroll cue; keep every tile reachable without dragging.
- **G08-P26** · Booking CRM · `lib/features/admin/admin_booking_crm.dart:349`  
  Only the table scrolls. The header, the tile row and the wrapped filters stay fixed above it, so at about 390px wide they take most of the screen and the table is left a short window; the table itself needs about 936px (eight visible columns plus the action slot) and scrolls sideways.  
  *Fix:* Scroll the whole page as one, collapse filters into a 'Filters' sheet on phones, and switch the table to cards below about 700px.
- **G08-P48** · Add booking · `lib/features/admin/booking_quick_add.dart:233`  
  The form column is given a fixed width (up to 620px, or the screen width minus 48px) inside a Row, but the dialog's own margins and padding leave it the screen width minus 128px. On any window narrower than about 750px the form is 80px wider than its space: at 390px the right ends of the fields stick out of the dialog and about 16px run off the screen (worked out from the layout code; the widget tests only cover 800px and wider).  
  *Fix:* Let the form take the width it is given (no fixed-width child in the Row), and make Add booking a full-screen sheet on phones.
- **G09-P8** · Month / week grid with event chips · `lib/features/admin/booking_calendar_view.dart:130`  
  On a phone each day cell is about 50px wide, so every chip is cut to something like 'Ahm…'. The full title, customer and detail are only in a tooltip (hover, or long-press on touch), and a tap opens the whole booking instead.  
  *Fix:* Below tablet width switch to an agenda list (the day-list layout) grouped by date, with a compact month strip for navigation.
- **G10-P17** · Vouchers · `lib/features/admin/admin_finance.dart:544`  
  The toolbar is a single Row: gold 'New Voucher' button, 'All types' dropdown, the search box (Expanded), date icon, clear icon and two export icons. Its fixed parts need well over 390px, so on a phone the search box gets no width and the Row overflows.  
  *Fix:* Make the toolbar a wrapping filter bar with the primary button in the page header and exports in an overflow menu.
- **G10-P18** · Voucher row · `lib/features/admin/admin_finance.dart:751`  
  A voucher row's trailing area can hold the PENDING chip, paperclip, amount, download, approve and void icons (about 350px). On a phone the party/description title is squeezed to nothing or the row overflows.  
  *Fix:* On narrow widths render each voucher as a card: title and amount on top, status chip, and actions in a kebab menu.
- **G10-P19** · Bank & Cash Accounts · `lib/features/admin/admin_finance.dart:137`  
  The header Row holds 'Bank & Cash Accounts', the total, a Spacer and the 'Transfer' button with nothing that can shrink. At ~390px it overflows and the primary 'Transfer' button is clipped. check_toolbars.mjs does not catch it because the Row has only one button.  
  *Fix:* Use the shared page header (title + total on one line, primary button wrapping below on phones).
- **G10-P20** · New Booking File / File <file no> · `lib/features/admin/admin_finance.dart:2664`  
  On a phone the dialog content is about 260px wide. Each cost line has a fixed 110px amount box and a close icon, leaving roughly 50px for 'Cost item' and 35px for 'Vendor'. The Phone, Dept and Status fields are fixed at 160px beside Expanded fields, and the 'VENDOR COSTS' Row (Spacer + 'Total' + 'Add cost', 2626) overflows.  
  *Fix:* Stack cost lines as small cards on phones and let paired fields wrap to one per line below ~600px.
- **G10-P52** · Dashboard panel ('CASH & BANK BALANCES' / 'SALES BY DEPARTMENT · THIS MONTH') · `lib/features/admin/admin_finance.dart:278`  
  The panels 'CASH & BANK BALANCES' and 'SALES BY DEPARTMENT · THIS MONTH' always sit side by side as two Expanded halves of a Row (278-310), and each line inside is a Row of two plain Texts with nothing that can shrink (317-327). At ~390px each panel is about 170px wide, so an account name next to a figure such as 'Rs 2,345,000' overflows and the figure is clipped.  
  *Fix:* Stack the panels on narrow widths and let the name take the remaining space with ellipsis.
- **G11-P15** · New B2C Invoice / Edit <number> · `lib/features/admin/admin_invoices.dart:1056`  
  At ~390px the dialog content is about 260px wide; each item line spends 62px (Qty) + 120px (Price PKR) + a 48px remove button, leaving the item description roughly 16px. The four adjustment fields in one Row get about 55px each with their labels cut off.  
  *Fix:* Stack each item line (description full width, qty and price below) and wrap the adjustment fields in two columns on narrow screens.
- **G11-P28** · Account Statements · `lib/features/admin/finance_statement.dart:183`  
  With a party selected, the title row holds the title plus 'Import Visa Entries', the 'Export CSV' icon, 'PDF in new tab' and 'Download statement' in a Row that cannot wrap; at phone width it overflows.  
  *Fix:* Put actions in a Wrap or an overflow menu, with 'Download statement' as the single primary.
- **G11-P29** · Account Statements · `lib/features/admin/finance_statement.dart:403`  
  Each statement line is a fixed Row of 64+110+84+84+92px plus the details column (434px before details); at 390px it overflows.  
  *Fix:* Render lines as a table on desktop and as stacked cards (date, voucher, amount, balance) on phone.
- **G11-P41** · Finance Users & Permissions · `lib/features/admin/admin_finance_saas.dart:1293`  
  The header is a Row of the title, a Spacer and the 'Add Finance User' button; at ~390px the two do not fit and the row overflows.  
  *Fix:* Use the shared page header that wraps the action under the title on narrow screens.
- **G12-P12** · Leads & CRM · `lib/features/admin/admin_leads.dart:309`  
  Toolbar, six 190px-wide StatCards (one per row at 390px), a search box with up to six filter dropdowns, and the select-all row sit OUTSIDE the scroll view, above an Expanded table. On a phone the header alone is taller than the screen, so the table gets no height (Column overflow). The comment at line 305 claims the header is 'item 0 of one virtualized list'; it is not.  
  *Fix:* Put header, KPIs and filters inside the same scroll as the list, with a horizontal KPI strip and a Filters sheet on phones.
- **G12-P13** · Campaign card (name, status pill, routing pill, form pill, stats line, icon act… · `lib/features/admin/admin_marketing.dart:324`  
  Each card's ListTile trailing holds up to five 48px icon buttons beside a title row of name plus up to three pills; at 390px the trailing icons take most of the width and the title squeezes to nothing or overflows.  
  *Fix:* Row actions in an overflow menu, pills on their own line under the name.
- **G12-P14** · Question row (Question, Example answer, field key, Required, move up/down, remo… · `lib/features/admin/campaign_form_panel.dart:292`  
  Each question is one Row: two Expanded text fields, the key text, a Required checkbox with label, and three icon buttons (about 290px fixed). In a phone-width dialog the two text fields get almost no width.  
  *Fix:* Stack the question card under 600px and move reorder/remove into a handle and a menu.
- **G13-P29** · New Package / Service (edit: Edit "<title>") · `lib/features/admin/admin_packages.dart:528`  
  On a ~390px phone the dialog is ~342px wide. The first row holds the type field, the 'Storefront section' dropdown and a fixed 130px 'Featured' switch; the price row holds Price, a fixed 90px Currency, Nights and Destination (lines 556-588). Fields shrink to a few dozen pixels and the dropdown can overflow.  
  *Fix:* Single-column form on phones; rows only above ~600px.
- **G13-P30** · Services & Rates · `lib/features/admin/admin_services_cms.dart:122`  
  Categories, Services and Rate options are three Expanded columns in one Row with 48px dividers; each row has four 48px icon buttons (192px). On a phone each column is about 90px, so rows overflow. The header Row (lines 52-95) with title plus two or three outlined buttons also cannot wrap.  
  *Fix:* Drill-down on phones (one level at a time with a back link) and a wrapping header.
- **G13-P31** · Package row (title, type pill, price, Move up / Move down / Download PDF / Hide… · `lib/features/admin/admin_packages.dart:242`  
  Each package row's trailing area holds the price plus up to five icon buttons (about 330px); on a phone the title gets almost no room and the row overflows. The title Row (217-232) also puts up to three pills next to the title with no wrap. Group ticket rows (admin_group_tickets.dart:261) have the same shape.  
  *Fix:* Phone layout: card with title and pills wrapping, price below, actions in one overflow menu.
- **G13-P32** · New Group Ticket (edit: Edit Group Ticket) · `lib/features/admin/admin_group_tickets.dart:704`  
  The editor puts Trip type, Class and Status dropdowns in one Row (599-660) and Airline, 'Flight #', 'From *', 'To *' in another (691-722). At ~390px each field is 40-80px wide: labels are cut, 'Premium Economy' cannot fit, and the dropdowns can overflow.  
  *Fix:* Stack segment fields two per line on phones and put the three dropdowns one under another.
- **G14-P8** · User row (name, department, role, status pills, row icons) · `lib/features/admin/admin_staff.dart:221`  
  Each user row puts the name plus up to four pills (department, role, 'suspended', 'TEST — dev only') in one non-wrapping Row, beside three trailing icon buttons. At ~390px the name collapses to a few characters and the pills overflow.  
  *Fix:* Phone card layout: name and email on top, badges in a Wrap below, actions in an overflow menu.
- **G14-P9** · Create User / Edit <email> · `lib/features/admin/admin_staff.dart:699`  
  The user editor lays fields out two-up (and Department + Role + a fixed 120px 'Active' switch three-up). On a phone the dialog is ~340px wide, so the dropdowns are a few dozen pixels wide and their labels are cut.  
  *Fix:* Single-column form under 600px, with the 'Active' switch on its own row.
- **G14-P41** · Sheet connection row · `lib/features/admin/admin_sheets.dart:344`  
  Each connection row ends with six unlabeled icon buttons (test, sync, mapping, edit, on/off toggle, delete) — about 240px — beside a title Row with two pills. At ~390px the title has almost no room and the row overflows; on desktop the meaning of each icon is hover-only.  
  *Fix:* One labelled primary row action ('Sync now') plus an overflow menu with the rest; card layout on phones.

### major · label-jargon (39)

- **G01-P12** · CONSOLE (navigation rail, expanded) · `lib/features/admin/admin_dashboard.dart:128`  
  Several sidebar names are system words a travel agent would not use: 'Booking CRM', 'Leads & CRM', 'CRM Insights', 'Procurement Desk' (drawn with a hotel icon), 'Posting Center', 'Vendor WA Templates', 'Twilio / WhatsApp Setup', 'Email & AI Setup', 'System Logs'. The three group headings are shouted in capitals: 'OPERATIONS', 'ACCOUNTING', 'MANAGE'.  
  *Fix:* Rename in business language (for example 'Bookings', 'Enquiries', 'Sales reports', 'Hotel & transport requests', 'Post to accounts', 'Supplier WhatsApp messages') and update the owner documents the build guard checks.
- **G02-P35** · GATEWAY JOBS (System Logs tab) · `lib/features/admin/admin_logs.dart:110`  
  Tab names and rows are system vocabulary: 'GATEWAY JOBS', 'INTERNAL QUEUE', raw action ids as row titles, status words such as 'running', raw error text, 'skipped: …', 'HELD (…) until …', 'attempt 3', 'HTTP 400'.  
  *Fix:* Plain names ('Emails', 'Google Sheets actions', 'Staff alerts', 'Office WhatsApp queue'), action ids shown as their button labels, raw text behind 'Technical detail'.
- **G02-P40** · Recent distributions · `lib/features/admin/admin_delivery.dart:210`  
  Engineering language addressed to travel agents: 'once the Cloud Functions are deployed', 'No sheet endpoint set', 'master sheet ok', '2 unconfigured', 'HELD — nothing sent: pipeline off', raw 'failed 403: …' lines, raw last-error text, raw service keys.  
  *Fix:* Plain wording with a 'what to do' line per state; raw text behind 'Technical detail'.
- **G03-P13** · Payments & review (last step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2748`  
  System words are shown to travel agents throughout: 'Issued on save by the web app' (1371), 'Save sends this quotation to the web app…', 'Defaults to the admin-only backend setting (Premium)' (2601), 'This quotation was saved in the Sheets system' (533), 'A saved quotation FREEZES its rates + ROE — later master changes never re-price old quotes' (2178), 'Terms 1–6 + payment note (company settings)' (2592).  
  *Fix:* Rewrite every helper line in desk language: 'The number is given when you save', 'Saving keeps today's rates for this quotation', and so on.
- **G03-P14** · Pick from masters (rate picker on every line card) · `lib/features/admin/quotation/admin_quotation_builder.dart:3254`  
  While the server answers in Sheets mode (the picker falls back to built-in sample rows, lib/features/admin/quotation/quotation_adapter.dart:880-906), staff read under every picker 'Sample rows — not real workbook rates yet. The live masters need the approved script update.' and the options are named 'SAMPLE — Mock Hotel (not a real rate)' with a rate of 0. They are told the rates in front of them are not real, in words (workbook, masters, script update, mock) that mean nothing to them, with no instruction on what to do. In every mode 'masters' is the word for saved rates ('Hotel — pick from m…  
  *Fix:* Say 'Example rates only: type the real rate for each line' in a clear warning, and call the list 'saved rates'.
- **G04-P15** · Numbering notice ('Numbers are issued by the web app on save…') · `lib/features/admin/quotation/admin_quotation_list.dart:466`  
  A travel agent reads a note about 'the web app', angle-bracket placeholders, a screen that 'never invents' numbers and a 'full-history list' that has not 'landed'. The one useful fact — older quotations are not in this list — is buried at the end.  
  *Fix:* Plain words: 'A quotation gets its number when you save it. Quotations made before <date> are still in Google Sheets.'
- **G04-P24** · CONFIRMED BOOKINGS · `lib/features/admin/quotation/admin_quotation_bookings.dart:299`  
  The paragraph above the table, and the subtitle 'Confirmed work — money-free by design' (line 146), describe the system's design rules ('register', 'money columns', 'by design') rather than telling staff what the list is for.  
  *Fix:* 'Bookings are created when a quotation is confirmed. Prices are not shown here.'
- **G04-P34** · VOUCHERS · `lib/features/admin/quotation/admin_quotation_bookings.dart:617`  
  Staff are told about a 'voucher view-model' and a number pattern in the middle of a form. The useful part — vouchers never show prices — is lost.  
  *Fix:* 'Vouchers never show prices. They are stamped APPROVED.'
- **G04-P43** · Rate masters · `lib/features/admin/quotation/admin_quotation_masters.dart:117`  
  The admin reads about 'locks', 'sync fingerprints' and 'SYNC ALL' and is told to 'Edit in the Admin workbook' with no link to it. The subtitle is 'Single source of truth — edited in the ADMIN workbook' (line 106).  
  *Fix:* 'Rates are view-only here. Change them in the rates workbook.' with an 'Open rates workbook' link if the address is known.
- **G05-P30** · Diagnostics · `lib/features/admin/admin_hotel_desk.dart:1242`  
  Row titles and answers are written for engineers: 'Sheet Gateway', 'Gateway config', 'Firestore reads', 'token valid', 'allow-listed by ID', 'ORPHANS', 'free-form fallback only (24h window)', '~9000/day projected ... Top: <code site> 412'. Operations staff with procurement.manage open this to learn whether suppliers are receiving requests.  
  *Fix:* Plain titles ('Supplier sheets connection', 'WhatsApp to suppliers', 'Email to customers') with a one-line verdict; technical detail behind 'Details'.
- **G05-P36** · Send <request number> to vendors / Re-send <request number> to vendors? · `lib/features/admin/admin_hotel_desk.dart:3095`  
  Messages to the operator say 'a second click is a second fan-out', 'HELD — not sent: <reason>' (line 3214) and 'FAILED: empty_requirement_payload'-style codes (line 3236); board pills read 'NO VENDOR MATCHED', 'PIPELINE OFF', 'HELD', 'DELIVERED 3' (lib/features/admin/request_state.dart:58-113) with tooltips that say 'The fan-out ran...'. 'Recent distributions' is a heading on the DELIVERY tab and 'Vendor pipeline' a panel inside Settings; neither is linked.  
  *Fix:* Plain words ('Not sent to any supplier', 'Sent to 3 suppliers', 'Waiting - missing: check-in date') and a link to the place named.
- **G05-P42** · <request number> — complete submission · `lib/features/admin/admin_hotel_desk.dart:3671`  
  'Everything submitted' lists every remaining stored field under its database key (line 3676: kv(e.key, e.value)), so staff read rows such as 'fanoutRetry true', 'sellingPkr 185000', 'notifyCustomerRetry true', 'voucherNumber ...' mixed in with what the customer actually typed.  
  *Fix:* Show the customer's answers with their form labels; move system fields to a collapsed 'Record details' group with readable names.
- **G05-P48** · <request number> — <customer name> (request dialog) · `lib/data/models/procurement.dart:98`  
  The status wording written for the customer's tracker is shown to staff: the chip and pill read 'Awaiting your confirmation' (chip built at admin_hotel_desk.dart:4165), which a staff member reads as waiting for them. The KPI tile for the same status says 'AWAITING CUSTOMER' (admin_hotel_desk.dart:2347).  
  *Fix:* A staff-facing label ('Awaiting customer') in the console; the stored status id and the customer wording stay as they are.
- **G06-P10** · Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'M… · `lib/features/admin/admin_hotel_desk.dart:4136`  
  'Payment received' reads like a note that the customer has paid. What it does is message the supplier to issue the ticket or voucher now — the one step the dialog itself calls not reversible (:4411-4412). 'Need booking' likewise reads like a status, not 'ask the supplier to hold this'. The real meaning appears only in the confirmation's title ('Tell the vendor to issue', 'Ask the vendor to book'). Both are plain outlined buttons, lighter than 'Set final rate'.  
  *Fix:* Label the buttons with what they do ('Ask supplier to hold', 'Tell supplier to issue') and give the money-spending one the confirm step it already has plus a clear visual weight.
- **G06-P27** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:5316`  
  Whenever a quote has an attachment, the tile shows a read-status badge, the words 'no flight details yet' and a 'Ticket details' link (:4897-4918) — on hotel, transport, visa and tour quotes too. A hotel supplier's rate sheet therefore sits beside 'no flight details yet', and the link opens a form of airline and flight-number fields.  
  *Fix:* Show the flight block only on ticket services; for other services show just the attachment and its read status.
- **G06-P44** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5730`  
  The status line under each vendor is engineering shorthand on one clipped line: '12 quotes · 40% accepted · pull 3 Dec 14:02 · tabs — · started Syncing tabs 14:02, no result recorded · token not updated in sheet'. 'pull', 'tabs' and 'token' mean nothing to an agent, and the two warnings that matter come last, where the ellipsis cuts them (:7801-7802).  
  *Fix:* Replace with a status badge ('Connected', 'Needs attention') and 'Last reply {time}'; keep the technical detail in the vendor's connection section.
- **G06-P48** · Connection test — {vendor} · `lib/features/admin/admin_hotel_desk.dart:5871`  
  The result is written for whoever built the integration: 'redeploy the Apps Script with "Who has access: Anyone"', 'the sheet's SHARED_TOKEN does not match', 'a cross-origin limit rather than a real fault'. There is no progress for up to 8 seconds, and if the settings read before the test is refused (:5858-5860, outside the try block) nothing appears at all.  
  *Fix:* Plain result with one next step ('Ask an admin to reconnect this supplier's sheet'), technical text under 'Details', and a visible checking state.
- **G06-P57** · {vendor} — connection test · `lib/features/admin/admin_hotel_desk.dart:5993`  
  The check's results tell a travel agent to 'Deploy tool/sheets/mavensfly-sheet-endpoint.gs on their sheet and paste the /exec URL into Edit', talk of 'Outbound' and 'Inbound', and print raw exception text for a read failure ('Inbound: …', :6051). The same repository path is the helper text of a form field (:7442-7443).  
  *Fix:* Two plain lines — 'We can send them requests' / 'We can read their replies' — each with one action a non-engineer can take or 'Ask an admin'.
- **G06-P61** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:7570`  
  Labels a travel agent must decode: 'Include in auto fan-out', 'Sheet endpoint URL (…/exec)' with the helper 'Apps Script Web App — new requests append themselves. Setup: tool/sheets/mavensfly-sheet-endpoint.gs' (:7437-7443), 'Sheet Gateway', 'Vendor Sheet ID … NOT the Gateway token' (:7603-7606), 'a hole in the pipeline' (:7359), 'Tier … Backup is only reached when the reply-by time passes'.  
  *Fix:* Plain labels ('Send new requests automatically', 'Their Google Sheet') with the technical fields under an 'Advanced' disclosure.
- **G06-P67** · Sheet Gateway (sheet tools and status strip inside the vendor form) · `lib/features/admin/admin_hotel_desk.dart:6912`  
  Results print internal names and concepts: 'reshareVendorSheet failed: …', 'revokeVendorAccess failed: …', 'verifyLayout failed: …' (:6884), 'Layout matches the registry on every tab' (:6761), 'UNREACHABLE (behind the hidden columns)' (:6815), and a dry run that reads like a log — 'rename col 3: A › B', 'insert "X" at col 5' (:6657-6661). While running, 'Re-share', 'Revoke access' and 'Test now' all announce themselves as 'Working on {id}…' (:6896, :6926).  
  *Fix:* Name each action in the progress and result text, and translate results into what changed for the supplier.
- **G07-P6** · New procurement request · `lib/features/procurement/new_request_dialog.dart:353`  
  'Lead destination' offers 'Register + vendors' or 'Register only', and success reads '… lands on the Central register and fans out to the Air tickets suppliers now.' A travel agent does not know what the register is or what fanning out means.  
  *Fix:* Ask 'Send to suppliers now?' with 'Yes, ask suppliers for prices' / 'No, just record the enquiry', and confirm with 'Request MF-REQ-… created and sent to Air ticket suppliers.'
- **G07-P14** · Services registry · `lib/features/admin/vendor_pipeline_dialogs.dart:191`  
  The compulsory-field chips are labelled with internal field keys: 'hotelName', 'checkIn', 'mealPlan', 'tripType', 'makkahNights', 'seatsNeeded'. The same fields are called 'Area / Hotel name', 'Check-in', 'Meal plan' on the New request form.  
  *Fix:* Label each chip with the field's on-screen name from the intake list.
- **G07-P23** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:391`  
  The dialog speaks to a developer: 'Sheet Gateway URL (.../exec)', 'Auto fan-out on new request', 'Must match SHARED_TOKEN in every sheet's Apps Script, exactly', 'The ONE company Apps Script Web App (tool/sheets/mavensfly-gateway.gs)', 'Fan-out cap - protects goodwill', 'pings'.  
  *Fix:* Business wording with the technical name as secondary help: 'Supplier sheets connection address', 'Send new requests to suppliers automatically', 'Shared password'.
- **G07-P24** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:362`  
  The intro sends the reader to 'docs/VENDOR-PIPELINE.md', a file in the code repository that staff cannot open, and says quotes are read back 'every 15 minutes' while the 'Pull frequency' control below defaults to 'Every 5 min'.  
  *Fix:* Remove the file path (link a help page if one exists) and state the interval from the setting.
- **G07-P47** · 'To suppliers' and 'To customer' status labels · `lib/features/admin/request_state.dart:61`  
  The reasons behind 'HELD', 'NO VENDOR MATCHED' and 'DELIVERY FAILED' are written in system terms ('The fan-out ran and not one configured vendor matched this service', 'no supplier sheet accepted the row', 'Fix the endpoint or token') and the labels are all capitals. In the table the reason sits behind a tooltip on the pill (lib/features/admin/admin_hotel_desk.dart:2808-2811), which on a touch screen needs a long press; the same sentences are printed in full in the row's quick view (lib/features/admin/admin_hotel_desk.dart:2731-2741).  
  *Fix:* Plain-word reasons with the next step as a button; the badge opens the same explanation on tap.
- **G07-P53** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:678`  
  The page is written for a developer although it is given to procurement managers: 'Database-driven: register a Content SID', 'TEMPLATE VARIABLES — the fixed contract', '{{1}} {{2}} {{3}}', 'free-form text … 24h chat session', and results such as 'Twilio accepted it (SID SM…). {{3}} = …'.  
  *Fix:* Lead with what matters to the desk ('Suppliers will receive these messages' / 'These messages may not be delivered') and keep the technical reference in a collapsed 'For setup' section.
- **G07-P65** · WhatsApp Templates · `lib/features/admin/admin_whatsapp_templates.dart:160`  
  Next to each event name is a coloured pill showing the internal id: 'lead', 'sheet', 'groupTicket', 'general'. Green or grey is the only sign of on or off. It looks like a status and reads like a code.  
  *Fix:* Drop the id; show 'On' / 'Off' beside the switch.
- **G08-P13** · Bookings table (search 'Booking, customer, PNR, invoice…', Columns, Export) · `lib/features/admin/admin_booking_crm.dart:660`  
  The hidden search index is an ordinary column to the shared table. The chip reads 'Columns · 4 hidden' on first visit, the menu lists 'Reference (search)', and ticking it adds a column of every reference and field value run together, which then goes into the CSV export.  
  *Fix:* Give the shared table a search-only column type that never appears in the Columns menu, the hidden count or an export.
- **G08-P16** · Booking CRM · `lib/features/admin/admin_booking_crm.dart:333`  
  Staff without edit rights see a permission key in the page header instead of the 'Add booking' button. The Add booking form repeats it in a red snackbar: 'Creating a booking needs the "bookings.update" permission.' (booking_quick_add.dart:110).  
  *Fix:* Say 'View only. Ask an admin for permission to edit bookings.' and keep the key out of the screen.
- **G08-P34** · WORK · `lib/features/admin/booking_detail.dart:401`  
  The checklist is headed 'WORK' with a summary like '92% · 2 blocking'; rows carry 'blocks travel', 'due 03/12 14:00 (set by hand)', 'OVERDUE'; the info tooltip says 'the percentage is decoration and the blockers are the answer'. None of it is the language a travel agent uses.  
  *Fix:* Call it 'Checklist', show '11 of 12 done · 2 must be done before travel', and use plain chips: 'Before travel', 'Due 3 Dec, 2:00 pm', 'Overdue'.
- **G08-P42** · Add a deadline · `lib/features/admin/booking_detail.dart:1134`  
  'Add a deadline' has two dropdowns and one filled button, 'Pick the moment', which opens a date picker, then a time picker, then closes the dialog and adds the deadline with no review. If the time picker is dismissed the deadline is saved at 23:59 without saying so. 'Quoted in: Saudi Arabia' only labels the time; the time typed is kept as the computer's local time.  
  *Fix:* Show kind, date, time and time zone as visible fields with an 'Add deadline' button, and state the stored time in words ('Fri 5 Dec, 11:59 pm Saudi time').
- **G11-P17** · Cancel <number>? · `lib/features/admin/admin_invoices.dart:767`  
  The confirmation for cancelling an invoice has two buttons: 'Cancel' (meaning do nothing) and 'Cancel invoice' (meaning void it and maybe refund). A staff member wanting to back out can easily press the wrong one.  
  *Fix:* Use 'Void invoice' for the action and 'Keep invoice' for the dismiss button.
- **G12-P9** · Set status for selection · `lib/features/admin/admin_leads.dart:586`  
  Agents are told about permission keys: 'booking leads need the bookings.update permission', 'skipped — bookings.update needed.' (596), 'needs the bookings.update / crm.edit permission' (1157), 'Creating a booking needs the "bookings.update" permission.' (1620).  
  *Fix:* Say it in words: 'You can't change booking leads — ask an admin for booking edit access.'
- **G12-P10** · Marketing Pages · `lib/features/admin/admin_marketing.dart:136`  
  A read-only user sees 'View only — campaign changes need the "marketing.manage" permission.' in place of the primary button, and the routing tooltip names 'marketing.manage' or 'procurement.view' (line 185).  
  *Fix:* 'View only — ask an admin if you need to edit campaigns.'
- **G12-P11** · Campaign routing · `lib/features/admin/campaign_routing_panel.dart:120`  
  The routing panel names procurement.view and procurement.manage (line 128) in warning text; a marketing hire has no idea what to ask for.  
  *Fix:* 'You can't see suppliers with your access. An admin can pick them for you.'
- **G12-P15** · New campaign / Edit — <slug> · `lib/features/admin/admin_marketing.dart:1220`  
  The editor is written for developers: 'Slug (/promo/...)', 'Hero title (huge headline)', 'Main heading (H1)', 'Primary CTA (scrolls to the form)', 'ISO date-time', 'SEO', 'No-index (hide from search engines)', 'Social share image URL'.  
  *Fix:* Plain labels: 'Page address', 'Big headline', 'Main button text', 'Booking opens on' (date picker), 'Search & sharing', 'Hide from Google'.
- **G12-P31** · Campaign card (name, status pill, routing pill, form pill, stats line, icon act… · `lib/features/admin/admin_marketing.dart:204`  
  Card pills read 'ROUTED' / 'NO ROUTING' / 'routing hidden' / 'SHOWS air ticket FORM — RE-SAVE', and the stats line ends '% conv'; the toolbar subtitle mentions '/promo/<slug>' and 'UTM'.  
  *Fix:* 'Suppliers set' / 'No suppliers', 'Form out of date — open and save', 'conversion'.
- **G13-P38** · Hero (tab) — Homepage hero text · `lib/features/admin/admin_content_cms.dart:58`  
  Labels ask staff to type programmer syntax or know site internals: 'Headline (use \n for line break)', 'Target path (/umrah-packages)' (line 966), 'URL slug * (e.g. uae — cannot change later)' (admin_visas.dart:194), tab names 'Hero', 'AI Bot', 'Booking Docs', 'News/Blog'.  
  *Fix:* Plain labels ('Homepage headline', 'Line 2', 'Opens page' picker, 'Web address name') and multi-line inputs.
- **G14-P17** · Currency Rates · `lib/features/admin/admin_settings.dart:90`  
  This card edits settings/currency, the storefront's display-price table. The procurement desk converts vendor quotes with a different table (settings/currencyRates, edited in the Hotel desk's 'Margins & currency' dialog, see lib/data/models/fx.dart:41-51). A staff member who updates SAR here to fix a quote conversion changes nothing on quotes.  
  *Fix:* Rename to 'Website display currency' with a line and link pointing to where procurement conversion rates are set.

### major · form-validation (37)

- **G03-P9** · Pick from masters (rate picker on every line card) · `lib/features/admin/quotation/admin_quotation_builder.dart:2978`  
  Read from the code and checked against the Flutter SDK source installed for this project (/root/flutter-sdk/packages/flutter/lib/src/material/text_form_field.dart:380-413: `initialValue` is read once in initState and never again); not yet seen in a running console. Line text boxes are `TextFormField`s with a fixed key and an `initialValue`. Picking a row in 'Hotel — pick from masters' updates the line data and the 'Line total (SAR)', but the boxes 'Hotel name', 'City', 'Stars', 'Rate (SAR)' keep showing what they showed before (blank, or 0) until the staff member leaves the step and comes bac…  
  *Fix:* The shared line card must show the picked values in the fields (controller-backed inputs) and confirm with a short 'Filled from saved rates' note.
- **G03-P10** · Hotels (step: Hotel lines) · `lib/features/admin/quotation/admin_quotation_builder.dart:3019`  
  Number boxes ignore anything they cannot read and keep the previous value without saying so. Typing '1,500' in 'Rate (SAR)' leaves the rate at 1; clearing a box that held 350 leaves the rate at 3 (the last readable keystroke) while the box looks empty. The same for 'Rooms', 'Quantity', 'Travellers' and the exchange rate (line 2246). The only clue is the line total.  
  *Fix:* Numeric inputs that accept thousands separators, show an inline 'Enter a number' message, and treat an empty box as empty.
- **G03-P11** · Price summary (step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2289`  
  Switching the discount type to 'None' clears the stored value but not the box; switching back to 'Percentage' shows the old number in an enabled box while no discount is applied ('Discount (PKR)' reads 0). Going straight from 'PKR Amount' 5000 to 'Percentage' keeps 5000 as a percentage and the net total goes negative with no warning.  
  *Fix:* Clear and refocus the value box whenever the type changes; show the discount result next to the box; inline message when the discount exceeds the total.
- **G03-P33** · Who is this quotation for? · `lib/features/admin/quotation/quotation_new_flow.dart:418`  
  'Create draft & open builder' stays grey until a customer name is typed and at least one traveller is set, but nothing says so: no required mark on 'Customer name', no message. 'WhatsApp number' says 'Quotation PDF is sent on this number.' yet may be left empty or hold any text; email is not checked. Tapping outside the popup, or the X, throws away everything typed without asking.  
  *Fix:* Required markers, inline messages, a reason line by the disabled button, phone and email format checks, and a discard check on close.
- **G05-P28** · Connect existing sheet · `lib/features/admin/admin_hotel_desk.dart:1069`  
  'Connect' is enabled on an empty box. A wrong link closes the dialog first and then reports 'That is not a Google Sheet link.' in a snackbar that sits under the register dialog; the pasted text is gone and staff start again.  
  *Fix:* Validate under the field while the dialog is open; keep 'Connect' disabled until the link parses.
- **G05-P65** · Ask <vendor> to re-quote / Reject this quote / Reopen this quote · `lib/features/admin/admin_hotel_desk.dart:4571`  
  The note box in 'Ask <vendor> to re-quote' opens pre-filled with the quote's last review note. If the quote was earlier rejected with an internal reason ('Why (internal)' - 'Kept on the record. Not sent anywhere.') and then reopened, that internal text is already in the box whose helper says 'The supplier will read this, word for word, on WhatsApp.'; pressing 'Send request' queues it to the supplier (line 4649). The box may also be left empty: 'Send request' then queues a message with an empty body.  
  *Fix:* Start the re-quote note empty, require text before 'Send request' is enabled, and show a preview line 'This will be sent to <vendor>'.
- **G06-P23** · Ask {vendor} to re-quote / Reject this quote / Reopen this quote · `lib/features/admin/admin_hotel_desk.dart:4649`  
  'Send request' works with the message box empty. The quote is marked 'Revision requested' and an empty message is queued for the supplier's WhatsApp, with the snackbar 'Revision requested — {vendor} will be messaged.'  
  *Fix:* Require a message for a re-quote, with the inline text 'Tell the supplier what to change'.
- **G06-P37** · Ticket details — {request number} · `lib/features/admin/admin_hotel_desk.dart:5373`  
  Nineteen free-text boxes with the expected format written in the label. Nothing is checked: '31/12', 'tomorrow' or a time of '25:99' are saved and marked REVIEWED, and these fields go to the customer. A non-number typed in 'Stops (0 = direct)' is saved as empty without a word (:5478-5479).  
  *Fix:* Use date and time pickers, a number stepper for stops, and inline messages on anything unreadable.
- **G06-P58** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:6480`  
  Only the two URL fields and the Sheet ID are checked. 'Save' accepts an empty vendor name (the list then shows a '?' avatar and a blank title), a phone number in any shape although every request is sent to it by WhatsApp, and letters in 'Priority' (saved as 0). Nothing is marked required. The 'Contact person / email' box also doubles as the email address for sheet invites when 'Email' is empty (:7022-7024), which the form does not say.  
  *Fix:* Required markers and inline messages for name and WhatsApp number, a phone-number format check, and one clearly labelled email field.
- **G06-P72** · Add hotel / Edit {hotel name} · `lib/features/admin/admin_hotel_desk.dart:7989`  
  Nothing in the hotel form is checked. A new entry is 'Visible' by default (:7969), so pressing 'Save' on a half-filled or empty form publishes a hotel with no name or city to the public directory at once. 'Main image URL' is a bare text box with no preview.  
  *Fix:* Require name and city, validate the image address, and default new entries to hidden until complete.
- **G07-P3** · New procurement request · `lib/features/procurement/request_intake.dart:76`  
  Transport's 'Date(s)' field shows a date hint but has no calendar button and no warning, because only fields flagged `date: true` get them. Typing '1 Sept' saves a request with no date (the typed-field writer at line 378 drops what it cannot parse), so it is missing from every date sort and reminder; this is the silent failure the dialog's own comments say was fixed for other services. 'Names deadline' (Group tickets, line 191) also shows a date hint with no calendar; it is never stored as a date at all, only passed to the supplier as typed.  
  *Fix:* Give every date-like field a date or date-range picker and the same inline warning.
- **G07-P4** · New procurement request · `lib/features/procurement/new_request_dialog.dart:131`  
  The only check is that one service field is filled. Nothing is marked required, a request can be raised with no customer name, phone or email, and the fields the owner made compulsory in 'Services registry' are not shown, so the request is raised and then sits on the desk as 'HELD' for a reason the form could have caught.  
  *Fix:* Mark required fields (customer name, a phone or an email, and the service's compulsory fields from the registry) and check them inline before the button enables.
- **G07-P12** · Services registry · `lib/features/admin/vendor_pipeline_dialogs.dart:145`  
  'Margin %' is a plain text box. Typing '10%' or '10,5' does not parse, and the margin for that service is saved as 0 with no error. A registry margin of 0 is ignored by the pricing rule (lib/data/models/margin.dart:206-210), so prices for that service quietly fall back to the 'Margins' panel rule or the house default instead of the figure the owner typed; only when neither exists does the quote comparison warn 'No margin — this would be sold at the supplier's own rate' (lib/features/procurement/quote_comparison.dart:261). 'Reply-by SLA (h)' fails the same quiet way (line 156): anything that d…  
  *Fix:* A numeric field with a % suffix that refuses to save an invalid value and shows 'Enter a number, e.g. 10'.
- **G07-P25** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:794`  
  Number boxes accept anything and are corrected silently on Save: a mistyped 'Max vendors per request' becomes 5, 'Quote expiry' becomes 0, 'Wait before the WhatsApp (minutes)' becomes 15, a quiet hour of 25 becomes 1, one blank box of the quiet-hours pair deletes just that bound, and reminder hours that are not numbers are dropped. 'Internal WhatsApp number' is not checked at all. The owner is told 'Vendor pipeline settings saved.'  
  *Fix:* Numeric inputs with ranges and inline errors; time pickers for quiet hours.
- **G07-P35** · Vendor notification pipelines · `lib/features/admin/vendor_pipeline_dialogs.dart:1055`  
  'Reminder delay' (a dropdown) and 'Custom (minutes)' (a text box) both set the same number and do not update each other: choose '30 minutes' and the custom box still shows 5; type 45 and the dropdown still shows its old choice. Whichever was touched last is saved, and an invalid custom value is ignored without a message. Both stay editable while 'Fast reminder' is off.  
  *Fix:* One control: a dropdown with an 'Other…' option that reveals a number field.
- **G07-P55** · Register template / Edit template · `lib/features/admin/admin_wa_vendor_templates.dart:443`  
  The single check appears as a snackbar behind the dialog and says the ID 'is 34 characters' while the code accepts 30 or more. Language is free text, and a second template for the same service and event is accepted without warning, so which one is used is anyone's guess.  
  *Fix:* Inline error under the field with the true rule, a language dropdown, and a warning when the pair is already covered.
- **G07-P72** · Twilio / WhatsApp Setup · `lib/features/admin/admin_twilio.dart:58`  
  Every save demands the Account SID and the Auth Token again, because saved credentials can never be shown. Changing only the 'CEO WhatsApp number' or the sender therefore needs both secrets to hand. The same CEO number is also editable in Settings under a different label, 'CEO WhatsApp number (always notified)' (lib/features/admin/admin_settings.dart:567).  
  *Fix:* Separate cards with their own Save: 'Account details' (replace both), 'Sending number', 'Owner's WhatsApp number'; the last one in a single place.
- **G08-P19** · Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') · `lib/features/admin/booking_detail.dart:944`  
  Add booking marks required service fields with * and refuses to save without them. The service dialog on a booking draws the same fields from its own copy of the code with no * and no check, so a hotel can be added with no hotel name or city, and 'Confirmed' can be saved with an empty reference (only a helper line warns).  
  *Fix:* Use the shared field builder (booking_service_form.dart) in both forms so required markers and the missing-field check are identical.
- **G08-P40** · Cancel this booking? · `lib/features/admin/booking_detail.dart:538`  
  A booking can be cancelled with the Reason left empty. The explanation above the fields ('The booking stops being chased and drops off every board — except the refund list, which is the point of asking these two numbers.') is hard to follow, and afterwards the reason and penalty are visible only as one line in HISTORY.  
  *Fix:* Require a reason, rewrite the explanation in one plain sentence, and show a 'Cancelled' summary card (reason, penalty, refund) on the booking.
- **G08-P49** · Add booking · `lib/features/admin/booking_quick_add.dart:387`  
  Nothing is checked until a Save button is pressed, and then one problem at a time appears as a red sentence at the very bottom of the scrolling form. A missing customer name (the first field) is reported below Notes; the field itself is not marked. Email and phone are not checked at all.  
  *Fix:* Inline validation under each field as it is left, all problems shown at once on Save, and scroll to the first one.
- **G08-P50** · Add booking · `lib/features/admin/booking_quick_add.dart:601`  
  Typing the price as 45,000 or 45000.00 is treated as no price: 'Enter what the customer is paying. A booking saved with no price is one nobody chases for money.' The agent did enter it; the message does not say only digits are accepted.  
  *Fix:* A money input that accepts and formats separators, with the message 'Enter the price in rupees, numbers only' if it still cannot be read.
- **G08-P55** · Service detail fields and date field (shared inputs: one per field the service … · `lib/features/admin/booking_service_form.dart:125`  
  Service fields that are dates ('Ticketed on', 'Submitted on', 'Issued on', 'Must enter by', 'Flight date') are plain text boxes in both forms; number fields accept any text. One agent types '5 Dec', another '05/12/26'. If the time picker for 'Departs' or 'Check-in' is dismissed the time is saved as 00:00 without saying so.  
  *Fix:* Render date fields with the date picker, number fields as numeric inputs, and show the chosen time before saving.
- **G08-P59** · Add booking · `lib/features/admin/booking_quick_add.dart:274`  
  For a Super Admin the form starts with the department set to their own, 'Super Admin' (line 143-145), but the 'Department that works it' list leaves that choice out. The dropdown therefore opens blank with nothing marking it as required, and if the owner saves without picking, the booking is stored under 'Super Admin': no department's staff see it in their list, only admins, Accounts and the person who made it (worked out from the code; the widget test uses a Sales user).  
  *Fix:* Start the dropdown on a real department (the service's own desk), mark it required, and refuse to save without one.
- **G08-P61** · Service detail fields and date field (shared inputs: one per field the service … · `lib/features/admin/booking_service_form.dart:153`  
  A return or check-out date earlier than the departure or check-in is accepted. In Add booking the only sign is that the grey line 'N nights — counted from the dates, never typed.' disappears; the service dialog on a booking shows nothing at all. The wrong dates are saved and feed the travel countdown, the task due dates and the voucher.  
  *Fix:* Inline error on the end date ('Check-out must be after check-in') and block Save until it is fixed, in both forms.
- **G10-P12** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:1416`  
  All voucher validation happens on submit and appears as a snackbar at the bottom of the page behind the dialog's dark barrier ('Enter an amount.', 'Select the customer.', 'Pick two different accounts.'). The offending field is not highlighted.  
  *Fix:* Show each message inline under its field and keep the save button disabled until required fields are filled.
- **G10-P23** · New Customer / New Vendor / Edit <name> · `lib/features/admin/admin_finance.dart:1923`  
  Pressing 'Save' with no name does nothing: no message, no field highlight. The same silent return is on 'Save File' without a customer (2735) and on the account 'Save' without a name (2938).  
  *Fix:* Show 'Enter the customer's name' under the field and keep Save disabled until it is filled.
- **G10-P26** · New Account / Edit Account · `lib/features/admin/admin_finance.dart:2908`  
  Group is free text, yet the dashboard's 'SALES BY DEPARTMENT' and Sales by Department report only count accounts whose group is exactly 'Sales' (300, 3536), and P&L only treats exactly 'Cost of Sales' as cost of sales (3257). A typo such as 'sales' or 'Cost of sale' silently moves the account to a different report line.  
  *Fix:* Make Group a dropdown of the groups the reports use (with 'Other' for free text).
- **G10-P34** · New Booking File / File <file no> · `lib/features/admin/admin_finance.dart:2525`  
  Sell price, cost lines, party opening balances (1934), account opening balances (2955) and imported openingPkr (1746) are parsed as whole integers only. '150000.50' becomes 0 with no message; the voucher dialog, by contrast, rounds decimals (1388). For opening balances the wrong figure is not visible anywhere on the form.  
  *Fix:* Use one rupee parser everywhere (accept commas and decimals, round) and show an inline error for anything it cannot read.
- **G10-P53** · Customers · `lib/features/admin/admin_finance.dart:1751`  
  The import matches column headings exactly and case-sensitively ('name', 'phone', 'openingPkr'; 1729-1733). A sheet whose heading is 'Name' or 'Customer Name' yields no rows and the import stops here with no message at all. The picker also accepts only .csv and .txt (csv_import.dart:51-52), although the tooltip says 'Import from Excel/CSV', so an .xlsx file cannot even be selected.  
  *Fix:* Match headings case-insensitively (with common synonyms), accept .xlsx, and say what was wrong: 'No rows with a name were found — the first row must have a column called Name.'
- **G11-P4** · Bank Reconciliation · `lib/features/admin/admin_reconcile.dart:74`  
  Every non-digit is stripped, so a closing balance typed as '1,250,000.50' becomes 125,000,050 and the difference is nonsense; no message says the decimal was dropped.  
  *Fix:* Parse the amount with the shared money parser, reject decimals or round explicitly, and show the parsed value under the field.
- **G11-P13** · New B2C Invoice / Edit <number> · `lib/features/admin/admin_invoices.dart:1170`  
  Pressing 'Save invoice' with no customer name or no line description does nothing at all — no message, no highlighted field. Staff press again and assume the app is frozen.  
  *Fix:* Show inline errors on 'Customer name *' and the first item line, and scroll to them.
- **G12-P16** · New campaign / Edit — <slug> · `lib/features/admin/admin_marketing.dart:1126`  
  Dates are typed as text in two different formats: page visibility as 'YYYY-MM-DD HH:MM' (checked only on Save, via snackbar) and booking open/close as ISO '2026-08-18T12:00:00+05:00' (lines 1222, 1230), which are never checked. A typo in the booking dates saves without a word, and the public renderer reads them with DateTime.tryParse (campaign_screen.dart:502), so the countdown and booking-window states silently disappear.  
  *Fix:* Date-and-time pickers in Pakistan time for all four fields, with inline errors.
- **G13-P22** · Pricing (tab) — Booking price calculator · `lib/features/admin/admin_content_cms.dart:858`  
  'Tax %' and 'Discount %' accept anything: 'five' or '5%' saves 0 and the bar says 'Saved — live now.'; 150 is accepted as a discount.  
  *Fix:* Inline validation: numbers 0-100 only, with the message under the field.
- **G13-P24** · New Visa (edit: Edit <country>) · `lib/features/admin/admin_visas.dart:306`  
  Rates are typed as text in 'Rates by days — one per line as: 30 days \| 32000'. A line without '\|' (e.g. '30 days 32000' or '30 days - 32000') is silently dropped; a price with letters keeps only its digits ('32k' saves 32). The visa saves with missing or wrong tiers and no message.  
  *Fix:* Replace the text box with a small table of Days label + Price rows, each validated inline.
- **G13-P28** · New Package / Service (edit: Edit "<title>") · `lib/features/admin/admin_packages.dart:723`  
  'Nights (0 = n/a)' accepts any text; '14 nights' or '14n' saves 0 and the duration silently disappears from the website card (surrounding spaces are fine). Title and price are the only checks, and both are shown as snackbars behind the dialog rather than under the field.  
  *Fix:* Inline validation under each field (title required, price and nights numbers) instead of snackbars.
- **G13-P36** · Generic form dialog (New FAQ, New Offer, New Post / Announcement, New Rule) · `lib/features/admin/admin_content_cms.dart:427`  
  No content form checks anything: an FAQ with no question, an offer with no title, a review with no name or a rule with no keywords is saved and goes live immediately ('Saved.'). Category/Service/Rate dialogs (admin_services_cms.dart) and the airline dialog are the same.  
  *Fix:* Required markers and inline 'Please enter…' messages; Save disabled until required fields are filled.
- **G13-P50** · New Group Ticket (edit: Edit Group Ticket) · `lib/features/admin/admin_group_tickets.dart:730`  
  Segment 'Date (15 Sep 2026)', 'Departs' and 'Arrives' are free text with no picker and no check, so one agent types '15 Sep 2026', another '15/09/26', and the website card and fare sheet show whatever was typed. 'From *' and 'To *' carry a required star, but a segment with only one of them filled is saved (line 840 uses OR), and a group with no date at all saves with 'Group ticket saved.'.  
  *Fix:* Date picker that stores one format, time fields with a pattern, and enforce the starred fields inline.

### major · consistency (33)

- **G01-P13** · CONSOLE (navigation rail, expanded) · `lib/features/admin/admin_dashboard.dart:190`  
  Near-twin names sit in the same list and staff must open each to learn the difference: 'Statements' and 'Reports & Statements'; 'Packages & Services' and 'Services & Rates'; 'File Costing' and 'Service Costing'; 'WhatsApp Templates' and 'Vendor WA Templates'; 'User Management' and 'Finance Users'; 'Customers' under ACCOUNTING next to 'Leads & CRM'.  
  *Fix:* Give each destination a name that says what is inside, or merge twins into one section with tabs.
- **G01-P19** · Set your own password · `lib/features/admin/admin_screen.dart:710`  
  The very next screen after Sign in looks like a different product: a card on a navy gradient, a different button style, grey placeholder text instead of labels (it vanishes on typing, which the sign-in file itself warns against at lines 266-269), no show-password eye, and errors as loose red text instead of the alert box.  
  *Fix:* Build Sign in, Set your own password and the access cards from one page frame and one field component.
- **G01-P40** · Top bar (back / forward, group › section title, date, bell, dark mode, View web… · `lib/features/admin/admin_dashboard.dart:362`  
  'Switch to dark' changes more than colours. The dark theme is built from Flutter's stock dark theme (lib/core/design/console_palette.dart:255-314) and carries over none of the console's own settings from lib/core/theme/app_theme.dart:168-330: compact buttons with 8px corners and a focus ring, dense bordered fields, the dialog border and title style, tab, list-row and chip styles, and the Montserrat/Nunito text styles. By the code, in dark mode the Notifications dialog, every 'Try again' / 'Save' / 'Close' button and every text field in the console take Material's default shapes and sizes, so …  
  *Fix:* Build the dark theme from the console theme so only colours change, or remove the switch until dark is finished.
- **G03-P18** · Who is this quotation for? · `lib/features/admin/quotation/quotation_new_flow.dart:370`  
  The popup and the builder's first step ask for the same things under different names: 'Travel from' / 'Travel to' against 'Take-off date' / 'Return date'; 'Notes (optional)' against 'Remarks'; 'WhatsApp number' against 'WhatsApp'; 'B2C — Direct customer' against 'B2C'; empty date buttons say 'Pick a date' in one and 'Choose date' in the other; the calendars allow 2024 to 2032 in one and 2020 to 2100 in the other. Staff then meet their own answers again on step 1 and wonder whether it is a second form.  
  *Fix:* One set of field components and labels used by both; step 1 opens showing the popup answers as already filled.
- **G03-P20** · Document (drop-down in the action bar, tooltip 'Document actions') · `lib/features/admin/quotation/admin_quotation_builder.dart:3716`  
  'Preview PDF' can be started from four places on the last step (three-dot menu, 'Document' menu, the 'Preview PDF' button beside it, and the stored-PDF panel); 'Print PDF' and 'Download PDF' from three; 'Save PDF to Drive' from two; 'Save quotation' from two. The stored-PDF panel acts on the PDF in Drive while the others build a fresh one from the form, so identically named buttons can show different documents.  
  *Fix:* One Documents card and one menu; label which copy is opened ('Preview current draft' / 'Open stored PDF').
- **G03-P40** · New quotation — <service> / <MFLY number> — <service> (the builder page) · `lib/features/admin/quotation/admin_quotation_builder.dart:1145`  
  The builder is pushed as its own full-screen page (lib/features/admin/quotation/admin_quotation_list.dart:261): the console sidebar and top bar disappear, there is no 'Quotations' breadcrumb, only a bare back arrow, and the four keyboard shortcuts (Ctrl+S, Ctrl+Enter, Ctrl+P, Esc) are not mentioned anywhere. It is a third navigation style after the sidebar and the tabs, drawn entirely in the older console palette with stock Material chips, dropdowns and segmented buttons.  
  *Fix:* Builder inside the console frame with a breadcrumb, shared components and the new tokens; a small 'Keyboard shortcuts' hint.
- **G04-P14** · Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp,… · `lib/features/admin/quotation/admin_quotation_list.dart:864`  
  'Download PDF', 'Print PDF' and 'Preview PDF' all run the same line, openExternal(link): each opens the stored file in a new browser tab. Nothing is downloaded and no print dialog opens. Staff try all three looking for the one that prints.  
  *Fix:* One action 'Open PDF' (print and download happen in the viewer), or make Print and Download do what they say.
- **G04-P40** · Bookings & vouchers · `lib/features/admin/quotation/admin_quotation_bookings.dart:145`  
  The console has two different things called confirmed bookings (this tab reads the quotation system's MFLY-BKG list through the gateway; the sidebar 'Booking CRM' reads the Firestore collection confirmedBookings, lib/features/admin/booking_repo.dart:58) and four things called vouchers: this tab's MFLY-VCH travel voucher, the Procurement Desk 'Issue voucher', the Booking CRM per-service 'Voucher', and the finance 'Vouchers' section, which are accounting entries. A new staff member cannot tell which screen is the real booking or where to make the document a traveller needs.  
  *Fix:* Name them apart everywhere ('Travel voucher' against 'Accounting voucher'; 'Quotation bookings' against 'Booking CRM') and cross-link the two booking views.
- **G04-P49** · Stored-PDF actions (Preview PDF / Print PDF / Download PDF / WhatsApp / Copy li… · `lib/features/admin/quotation/quotation_pdf_actions.dart:143`  
  In the shared six-button panel 'Preview PDF', 'Print PDF' and 'Download PDF' are three buttons with one behaviour: each opens the stored link in a new tab (lines 134-143). Staff press 'Print PDF' and get a browser tab.  
  *Fix:* One 'Open PDF' button, plus real Print and Download only if they do those things.
- **G05-P13** · REQUESTS (tab) · `lib/features/admin/admin_hotel_desk.dart:2477`  
  The REQUESTS tab has two search boxes one above the other: the desk's own 'Search number, name, hotel…' (line 2413) and the table's built-in 'Request no, customer, phone, city…'. They search different fields and combine silently; a term typed in one hides rows the other would find.  
  *Fix:* One search box, in the table toolbar, covering number, customer, phone, hotel and city.
- **G05-P22** · More actions (request row menu) · `lib/features/admin/admin_hotel_desk.dart:3516`  
  A row can show two send controls. The inline paper-plane icon ('Send to vendors now') sends at once with no preview and no confirmation; 'Send to vendors' in the menu next to it opens a dialog that lists the vendors first. Same icon, same words, different behaviour.  
  *Fix:* One send action that always opens the preview dialog; the inline button can stay as a shortcut to that dialog.
- **G06-P47** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5751`  
  There are three different connection checks with near-identical names and different answers: the row icon 'Test connection' (a browser request, G06-S14), 'Test connection' in vendor details (a step list, G06-S17), and 'Test now' in the edit form (a server check of the gateway, :6925). One can say 'Unreachable from this browser' while another says 'Verified just now'.  
  *Fix:* One 'Check connection' action with one result format, run on the server.
- **G06-P53** · {vendor name} (vendor details) · `lib/features/admin/admin_hotel_desk.dart:6245`  
  The list hides 'Edit' from staff without the vendor-management right (:5787), on the stated ground that 'a form that fills in and then refuses is not a control' (:5669-5671). The details dialog shows a filled 'Edit' button to everyone. Such a user can fill in the whole form and is refused at Save with 'Nothing was saved: ' plus exception text.  
  *Fix:* Apply the same permission to 'Edit' here.
- **G06-P63** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:7497`  
  Some controls in this dialog take effect at once (the code check, 'Create sheet', 'Sync tabs', 'Revoke access') and some only when 'Save' is pressed ('Mark verified', 'Clear', the switches, the result of 'Migrate to Gateway', every text field). Nothing distinguishes them, the switch confirmation ('Turn it off') does not mention Save, and 'Cancel' or a click outside discards the pending ones without a warning.  
  *Fix:* Separate 'details you save' from 'actions that happen now', and prompt on unsaved changes.
- **G06-P65** · Sheet Gateway (sheet tools and status strip inside the vendor form) · `lib/features/admin/admin_hotel_desk.dart:6565`  
  The dialog has a pinned result strip because snackbars were not being seen (:6345-6347). But 'Send code' and 'Enter code' (:6550-6555), 'Migrate to Gateway' (:6978-6994) and the 'add the vendor's email first' checks (:6965, :7028, :7151) still answer with snackbars behind the dialog. The instruction that matters after 'Send code' — ask the supplier for the six digits, it expires in ten minutes — is one of them.  
  *Fix:* Send every result from this dialog to the same inline place.
- **G07-P15** · Services registry · `lib/features/admin/vendor_pipeline_dialogs.dart:38`  
  The eight services are named four different ways around this group: 'Air tickets', 'Transport & Ziyarat', 'Umrah packages', 'Tours & holidays' here; 'Umrah', 'Hajj' on the New request form (lib/features/procurement/new_request_dialog.dart:61-70); 'Air Tickets', 'Transport', 'Tours', 'Group Tickets' on the Vendor WhatsApp Templates page (lib/data/admin_api.dart:253-262); and 'Air Tickets', 'Tours & Holidays' on the desk's own filter chips (lib/data/models/procurement.dart:24-34). The 'Display name (optional)' field does not change any of them.  
  *Fix:* One shared list of service names used by every screen.
- **G07-P36** · Vendor notification pipelines · `lib/features/admin/vendor_pipeline_dialogs.dart:993`  
  Supplier reminders are set in two dialogs with no link between them: 'Fast reminder' in minutes per service here, and 'Chase suppliers who do not reply' with 'Remind after (hours)' in Vendor pipeline (lines 700-718). The hub calls this one 'the fast fallback reminder'. An owner cannot see the whole reminder schedule in one place.  
  *Fix:* One 'Supplier reminders' section showing both the first nudge and the later chases.
- **G07-P67** · WhatsApp Templates · `lib/features/admin/admin_whatsapp_templates.dart:167`  
  Whether an event sends a WhatsApp is decided in three places with different event lists: this switch (20 kinds, ids like 'lead'), the 'WhatsApp' tick in 'Notification events' (catalogue ids like 'lead.new'), and the master switch and mute chips in Settings. 'New lead received' appears in two of them. Nothing says which one wins.  
  *Fix:* One notifications area where wording and on/off per channel live together; if the two lists must remain, each row links to the other and shows the effective result.
- **G08-P11** · Filter row (View, Service, Status, Payment, Travel) · `lib/features/admin/admin_booking_crm.dart:49`  
  'View: Ready to travel' lists bookings whose blocking tasks are done; 'Status: Ready for travel' filters on the stored status, which is never set, and lists nothing. In the table the same booking shows the pill CONFIRMED with a second pill READY beside it. Two near-identical names, two different answers.  
  *Fix:* Show one readiness signal: keep the derived 'Ready to travel' badge and remove or merge the stored status of the same name.
- **G08-P12** · Morning board tiles (DEPARTING TODAY, TOMORROW, OVERDUE TASKS, AWAITING SUPPLIE… · `lib/features/admin/admin_booking_crm.dart:394`  
  Tile numbers are counted with no filters, but tapping a tile keeps whatever Service, Status, Payment and Travel filters are set. A tile that says 7 can open a list of 2 or an empty list with 'No booking matches this view.' The tapped tile does not look selected; only the 'View:' dropdown changes.  
  *Fix:* Highlight the active tile, and either clear the other filters on a tile tap or show them as removable chips with the hidden-row count.
- **G08-P14** · Bookings table (search 'Booking, customer, PNR, invoice…', Columns, Export) · `lib/features/admin/admin_booking_crm.dart:619`  
  Money is printed as bare digits everywhere in these screens: 'Selling (PKR)' shows 240000, Quick view 'PKR 240000', the MONEY panel 'PKR 240000', alerts 'Refund of PKR 25000 is owed'. The rest of the console prints 'Rs 240,000' through the shared helper. A missing zero is easy to misread.  
  *Fix:* Use the shared money formatter (thousands separators, one currency style) in the table, quick view, detail, alerts and saved list.
- **G08-P17** · Filter row (View, Service, Status, Payment, Travel) · `lib/features/admin/admin_booking_crm.dart:480`  
  Hajj and Group ticket share a form with Umrah and Air ticket, and the screen prints the form's name. The Service filter can list 'Service: Umrah package' twice and 'Service: Air ticket' twice, and a Hajj booking reads 'Umrah package' in the Services column, the quick view, the detail and the voucher subject, although Add booking offered 'Hajj package'.  
  *Fix:* Use one display-name map per service id ('Hajj package', 'Group ticket') everywhere a service is named; ids and stored values unchanged.
- **G08-P18** · Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') · `lib/features/admin/booking_detail.dart:883`  
  The 'Service' dropdown in 'Add a service' lists Air ticket, Air ticket, Hotel, Visa, Umrah package, Umrah package, Tour, Transport, Other service. The two pairs are really Air ticket / Group ticket and Umrah / Hajj; staff cannot tell which is which. Add booking uses different names for the same list.  
  *Fix:* Share the Add booking service list (own trade first, nine distinct names) in both forms.
- **G08-P58** · Add booking · `lib/features/admin/booking_quick_add.dart:548`  
  'Save & New' is described on screen as leaving the panel open and emptying the fields. It empties the customer, price, supplier, reference, notes and dates, but every one of the service's own answers stays: the form is rebuilt from the values it already held (switchTo carries them over, booking_service_form.dart:60-67). After saving a visa the next blank-looking form still holds the last applicant's passport number and nationality; after an Umrah package it still holds the last family's traveller list; after a ticket, the last airline, route and ticket numbers. The required fields look filled…  
  *Fix:* After 'Save & New', clear the service's own fields too (keep only department and service), or keep them on purpose and show a visible 'Kept from the last booking' marker on each.
- **G09-P11** · COSTING & PROFIT · `lib/features/admin/booking_costing.dart:68`  
  The panel's 'Selling' and 'Gross profit' use the invoice total including tax, while the 'Profit and margin — per booking' report uses the invoice net of tax. The owner sees two different profits for the same booking.  
  *Fix:* Show one agreed selling basis everywhere and label it (e.g. 'Selling (net of tax)'); a business decision, not a UI change.
- **G09-P12** · Report picker ('OPERATIONS' / 'MONEY' / 'BY SERVICE') · `lib/features/admin/booking_reports.dart:302`  
  Under 'BY SERVICE' the picker lists 'Air ticket bookings' twice (one for flights, one for group tickets) with identical descriptions; staff cannot tell which is which.  
  *Fix:* Give each generated report a unique title (e.g. 'Group ticket bookings') from the service kind, not the shared spec label.
- **G10-P22** · Customers · `lib/features/admin/admin_finance.dart:1666`  
  Each customer/vendor row has two different statements: tapping the row opens '<name> — Ledger' with its own 'Excel' and 'PDF' buttons, while this icon opens a second statement dialog from finance_statement.dart. The row subtitle says 'tap for ledger & aging'. Staff cannot tell which one to send to a customer.  
  *Fix:* Offer one 'Statement' action per party that opens one statement view with one PDF.
- **G11-P9** · Invoices & Receipts · `lib/features/admin/admin_invoices.dart:220`  
  Invoices & Receipts shows two search boxes ('Search number / name / phone…' in the toolbar and 'Number, customer, phone…' in the table) and three export buttons ('Excel', 'PDF', and the table's 'Export'). Staff do not know which search filters what or which export is 'the' export.  
  *Fix:* One search field and one Export menu (Excel, PDF) for the whole list.
- **G11-P47** · Tax & Charges · `lib/features/admin/admin_finance_saas.dart:804`  
  On Tax & Charges, Tax % and Discount % wait for the 'Save' button, but adding, editing or removing a charge saves to live pricing instantly; staff cannot tell which edits are live.  
  *Fix:* One save model per page: either everything saves on 'Save', or every field saves on change with visible 'Saved' marks.
- **G12-P7** · Leads filter bar and 'Select all in view' row · `lib/features/admin/admin_leads.dart:696`  
  There are two search boxes with the identical hint: this one (filters name, reference, phone, email, city, campaign, details) and the table's own (line 381, searches the table columns). They combine invisibly, and Excel/PDF export ignores the table's box, so a searched-then-exported file contains rows the agent could not see.  
  *Fix:* One search box, applied to the table and to the export alike.
- **G12-P21** · Bulk action bar (Assign department, Assign staff, Set status, Delete) · `lib/features/admin/admin_leads.dart:624`  
  Accounts users are overseers, so they are offered bulk 'Delete', which the rules refuse to anyone but Super Admin; they get a raw error naming the account. The single-lead Delete (line 1435) is correctly hidden from them.  
  *Fix:* Show bulk Delete only to the account that can delete, and keep errors in plain words.
- **G14-P19** · Muted-events warning banner · `lib/features/admin/admin_settings.dart:474`  
  When everything is muted the red banner says nothing is delivered 'not the in-app centre', while the paragraph just below says 'The in-app centre still records it' (admin_settings.dart:608-610). The owner cannot tell which is true.  
  *Fix:* One consistent sentence about what a mute does, used in both places.
- **G14-P20** · Settings · `lib/features/admin/admin_settings.dart:227`  
  On the Settings page some controls save the moment they are touched ('Card payments' switch writes immediately with no message and no error handling; 'Upload new logo' and 'Reset to default' also save on click) while every other switch and field waits for one of four different Save buttons ('Save payment details', 'Save rates', 'Save notification settings', 'Save tracking settings'). Switching sidebar section rebuilds the content area (admin_dashboard.dart:569, visible[index].builder()) and discards unsaved edits with no warning.  
  *Fix:* One save model per sub-page: a sticky Save bar that appears when something changed, and a leave-without-saving guard.

### major · destructive-confirm (32)

- **G02-P2** · Greeting banner ('Good morning, <first name>') · `lib/features/admin/admin_dashboard_home.dart:274`  
  One click on 'Sync website content' writes built-in sample packages, services, rates, group tickets (status 'available', 40 seats) and document lists into every one of those lists that is empty. No confirmation, no busy state (a second click starts a second import beside the first, and services, rates and group tickets get new ids each time, so they are duplicated), and no error handling: if a write fails nothing is shown and earlier lists may already be written. Severity corrected from blocker: only the owner logins see the button (:265), a list is written only while it is completely empty a…  
  *Fix:* Move it off the home screen to Website Content/Settings behind a confirmation that names what will be created, disable the button while it runs, and show an explained error; same seedFrontendData() call.
- **G02-P30** · Connection warning banner ('Cannot reach the database…') · `lib/features/admin/firestore_health.dart:140`  
  The banner says 'Check your connection, then retry' but there is nothing to retry with: the only button reloads the page at once, with no warning that whatever is typed in an open form is lost. There is no 'check again' (the next automatic check can be two minutes away) and no dismiss.  
  *Fix:* 'Check again' runs the same probe; reload sits behind a confirm that warns about unsaved work; a short 'Back online' note when it clears.
- **G03-P6** · Hotels (step: Hotel lines) · `lib/features/admin/quotation/admin_quotation_builder.dart:1561`  
  The bin icon on a hotel, visa, transport or service card deletes the whole card (a hotel line has 13 inputs) at once: no question, no undo. The same for 'Remove payment' (line 2505).  
  *Fix:* Remove with an 'Undo' toast for lines; a confirm for a recorded payment.
- **G03-P7** · You have an autosaved draft for <customer> … (restore banner) · `lib/features/admin/quotation/admin_quotation_builder.dart:1123`  
  One click on 'Discard' in the restore banner erases the stored draft for good; the banner vanishes with no confirmation and no way back.  
  *Fix:* Confirm ('Delete the draft for <customer>? This cannot be undone.') or offer Undo.
- **G03-P8** · Change status (on the last step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2836`  
  Choosing 'Confirmed', 'Partially Paid' or 'Fully Paid' and pressing 'Update status' creates a booking number (MFLY-BKG-…) immediately (server list BK_CONFIRMED, functions/quotation-native.js:486); 'Cancelled' and 'Expired' mark an existing booking at once. The only warning is a grey note above the dropdown, and it names only 'a confirmed status'. A slip of the mouse in a nine-item dropdown issues a booking.  
  *Fix:* Confirm dialog for statuses with consequences, stating the consequence; same quotationStatus call.
- **G04-P6** · Continue where you left off · `lib/features/admin/quotation/admin_quotation_list.dart:771`  
  One click on the small red text under 'Continue building' deletes the autosaved quotation at once: no question, no Undo, no message. A slip of the mouse loses the work the card exists to protect.  
  *Fix:* Confirm ('Discard the unfinished quotation for <customer>?') or delete with a 10-second Undo toast.
- **G04-P30** · VOUCHERS · `lib/features/admin/quotation/admin_quotation_bookings.dart:630`  
  One click issues a numbered voucher that cannot be taken back, with no step that says who it is for: the form shows only a quotation number in a text box and a scope chip. Each press allocates a new MFLY-VCH number (the server counts re-issues, functions/quotation-native.js:1453-1460), so a wrong pick or a second click leaves stray vouchers in the log.  
  *Fix:* Show the chosen booking as a summary (number, customer, dates) and confirm 'Issue a <scope> voucher for <customer>?'; warn when one was already issued.
- **G05-P27** · Central Leads register · `lib/features/admin/admin_hotel_desk.dart:697`  
  'Connect a different sheet' (also line 870 for Booking Data) replaces the live register after one paste and 'Connect', with no warning that new leads or bookings will stop going to the current sheet.  
  *Fix:* Confirm with the current and new sheet named: 'Leads will now go to <new>. <current> will stop updating.'
- **G05-P49** · <request number> — <customer name> (request dialog) · `lib/features/admin/admin_hotel_desk.dart:4172`  
  Only 'Cancelled' asks first. A tap on 'Completed', 'Confirmed' or 'Payment pending' immediately changes what the customer's public tracker shows and adds to the timeline, and a request can be moved backwards (Confirmed to Under review) by a stray tap. The confirmation of the move appears as a snackbar under the dialog.  
  *Fix:* Confirm any move that the customer will see, name the old and new status, and offer Undo in the result toast.
- **G05-P55** · Quotation tile (vendor, BEST VALUE / CHEAPEST, price, PDF / email / WhatsApp, R… · `lib/features/admin/admin_hotel_desk.dart:4988`  
  One click on the small mail icon sends the quotation straight away: no confirmation and no busy state while the call runs (up to about two minutes, lib/data/admin_api.dart:44 and :75-76), so a second click sends it a second time; the server does not hold back a repeat (server/app.js:179-196). The result arrives as a separate dialog ('Quotation emailed' / 'Email not sent' with the raw error), unlike every other action here.  
  *Fix:* Confirm ('Email the quotation to <address>?'), disable while sending, report with the shared toast.
- **G06-P8** · Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'M… · `lib/features/admin/admin_hotel_desk.dart:4172`  
  Each chip writes the new status to the customer's public tracker the moment it is tapped (advanceHotelRequest, :241-288). Only 'Cancelled' asks first. A slip onto 'Confirmed' or 'Completed' — chips a few pixels from 'Payment pending' — tells the customer their booking is confirmed, adds a line to the timeline, and can only be 'undone' by tapping another chip, which adds another line.  
  *Fix:* Confirm any move the customer will see ('Tell the customer this booking is confirmed?') and offer Undo for a few seconds after a status change.
- **G06-P17** · No customer voucher issued yet / Voucher {number} · `lib/features/admin/admin_hotel_desk.dart:4349`  
  One press of 'Issue voucher' allocates a numbered customer voucher with no summary of who it is for and no confirmation (the shared helper's own note speaks of a 'confirmation', lib/features/admin/voucher_action.dart:28, but there is none). (Pressing again is safe — the server returns the same number — but the first press cannot be taken back.) Same finding as G04-P30 for the Vouchers tab.  
  *Fix:* Confirm before the first issue with the traveller, service and supplier reference shown; keep 'Open voucher' as a direct link afterwards. Numbering and money rules unchanged.
- **G06-P31** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:5006`  
  The mail icon sends the quotation to the customer from the company account on one press: no confirmation, no preview, and no busy state, so a double click sends it twice. An email cannot be recalled.  
  *Fix:* Confirm with the recipient and price, show a sending state, then 'Sent {time}' on the card.
- **G06-P66** · Sheet Gateway (sheet tools and status strip inside the vendor form) · `lib/features/admin/admin_hotel_desk.dart:7655`  
  Nine outlined buttons of the same weight sit in one wrapping group. 'Sync tabs' and 'Repair formatting' rewrite the layout of a supplier's live sheet on one click, right beside the harmless 'Verify layout' and 'Plan migration (dry run)'; the file records a mis-click that 'migrated a live supplier sheet' (:7222-7226). 'Revoke access' sits between 'Make private' and 'Migrate to Gateway' and confirms with a default-coloured button.  
  *Fix:* One primary action for the sheet's current state, the rest in an 'Advanced' menu, and a confirm (with the dry-run summary) before anything changes the supplier's sheet.
- **G07-P7** · New procurement request · `lib/features/admin/admin_hotel_desk.dart:2298`  
  The dialog opens with the default dismiss behaviour: one click outside it, or Escape, discards up to 17 typed fields (Umrah: 14 service fields plus name, phone and email) and four dropdown choices with no question. The same is true of every settings dialog in this group (there is no `barrierDismissible: false` anywhere in these files).  
  *Fix:* Ask 'Discard this request?' when there are typed values; do the same for the settings forms.
- **G07-P33** · Vendor notification pipelines · `lib/features/admin/vendor_pipeline_dialogs.dart:996`  
  The switch that lets the system approve the first usable supplier quote and deliver it to the customer with no human review is the sixth of six identical small switches inside an expandable row. It turns on with one tap and one 'Save', with no confirmation and no summary of which services now send automatically.  
  *Fix:* Separate it visually, ask for confirmation naming the service and its margin, and show an 'Automatic' badge on that service.
- **G07-P82** · Notification events · `lib/features/admin/admin_notify_matrix.dart:160`  
  'Reset all to defaults' sits beside 'Save' and clears every override at once with no confirmation. Closing with the X or a click outside throws away changes without asking, and after 'Save' the dialog stays open with its only feedback a snackbar hidden behind it.  
  *Fix:* Confirm the reset, warn on closing with unsaved changes, and show 'Saved' inside the panel.
- **G08-P52** · Add booking · `lib/features/admin/booking_quick_add.dart:216`  
  The X and 'Cancel' close the form at once. A dozen typed fields are discarded without a question and there is no draft to restore. The service dialog on a booking behaves the same, and can also be closed by a stray click outside it.  
  *Fix:* Ask 'Discard this booking?' when the form has been changed, and keep an autosaved draft with restore as the quotation builder does.
- **G10-P9** · Create file from booking · `lib/features/admin/admin_finance.dart:2168`  
  Tapping any booking in the list closes the dialog and immediately creates the file and, because 'Also post the Sale voucher' is ticked by default, posts the sale and tax vouchers to the ledger. A mis-tap on the wrong row posts money with no chance to check the amount.  
  *Fix:* Make row tap select, then show a confirmation summarising file number, sale amount, tax and customer with one 'Create file' button.
- **G10-P58** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:858`  
  No dialog in this file sets barrierDismissible: false or guards closing (there is no PopScope in the file). One click outside the voucher form, the file form (2387, 2415) or the party form (1844), or pressing Esc, throws away everything typed — including a long vendor cost sheet or an attached receipt — without asking. 'Cancel' does the same.  
  *Fix:* When the form has changes, ask 'Discard this voucher?' (or keep a draft) before closing by any route.
- **G11-P32** · Import Visa Entries (bulk) · `lib/features/admin/finance_statement.dart:536`  
  After choosing a CSV, every valid row is posted to the ledger immediately — no preview of what will be posted, no count, no confirmation.  
  *Fix:* Show a preview (rows to post, duplicates, errors) and require 'Post <n> vouchers' before writing.
- **G12-P5** · Campaign card (name, status pill, routing pill, form pill, stats line, icon act… · `lib/features/admin/admin_marketing.dart:365`  
  Pause and Archive (line 377) act on one click with no confirmation, taking a live paid-ads landing page offline. 'Restore' returns the campaign to draft (line 384), not to live; the only message is '<slug> › draft.'  
  *Fix:* Confirm Pause and Archive naming the live page, and say on Restore that it returns as a draft that needs publishing.
- **G12-P6** · New campaign / Edit — <slug> · `lib/features/admin/admin_marketing.dart:1537`  
  Cancel closes a ~60-field editor with no unsaved-changes check, although the comment at line 620 says 'the editor itself asks about unsaved changes'. There is no PopScope or dirty check anywhere in the file. Ten minutes of copy is lost on one click.  
  *Fix:* Track dirty state and ask 'Discard your changes?' before closing.
- **G12-P36** · The questions this page asks · `lib/features/admin/campaign_form_panel.dart:93`  
  Changing 'Campaign type' in the routing panel silently throws away every customised question, and 'Back to the default' (line 152) does the same without asking.  
  *Fix:* Confirm before resetting custom questions, naming how many edits will be lost.
- **G12-P46** · Delete lead? · `lib/features/admin/admin_leads.dart:1440`  
  Deleting one booking lead from Lead detail also deletes the customer's uploaded passport / CNIC documents (deleteLead calls bulkDeleteLeads([lead]), admin_providers.dart:967), but this confirm only says 'This permanently removes "<name>" and its history.' The bulk confirm (S9) warns about the documents; the single one does not.  
  *Fix:* Use the same confirm as bulk delete: name the documents that go with a booking.
- **G12-P59** · Question row (Question, Example answer, field key, Required, move up/down, remo… · `lib/features/admin/campaign_form_panel.dart:185`  
  'Remove this question' (and 'Move down') give no warning when a later question's 'Only ask when' points at it. The dependent condition is left pointing at a question that is no longer asked above it; the file's own comment (lines 393-396) says such a condition 'hides this one for ever' on the public form.  
  *Fix:* Warn and offer to clear dependent conditions before removing or moving a question.
- **G13-P26** · Reset <country> to defaults? · `lib/features/admin/admin_visas.dart:234`  
  'Reset to defaults' promises 'the built-in defaults come back'. For a visa that was added with 'New Visa' (no built-in), the same action deletes the visa from the website entirely.  
  *Fix:* Word the action by case: 'Reset to built-in values' when a built-in exists, otherwise 'Delete this visa' with its own confirm.
- **G13-P35** · Delete "<label>"? (Services & Rates) · `lib/features/admin/admin_services_cms.dart:593`  
  Deleting a CATEGORY or SERVICE shows the same text ('This service/rate disappears from the public website immediately') and deletes only that document; every service and rate under it stays in the database with no parent and can no longer be reached from this screen.  
  *Fix:* Confirm names the level and the number of services/rates beneath it, and either blocks deletion while children exist or deletes them together.
- **G13-P49** · New Group Ticket (edit: Edit Group Ticket) · `lib/features/admin/admin_group_tickets.dart:482`  
  The New/Edit Group Ticket editor (segments, seats, prices, terms) and the New Visa / Edit editor (admin_visas.dart:122: rate tiers, documents, overview) close on any click outside the dialog, throwing away everything typed with no warning. The package editor blocks exactly this on purpose ('A 60-field editor must not be dismissed by a stray click', admin_packages.dart:420-422); these two long forms never got it. The review dialog with an attached photo is the same.  
  *Fix:* All long editors: no outside-click dismiss, and 'Discard changes?' when Cancel is pressed on a changed form.
- **G14-P3** · User row (name, department, role, status pills, row icons) · `lib/features/admin/admin_staff.dart:298`  
  The green/grey toggle icon (tooltip 'Suspend' / 'Activate') locks a colleague out of the console on a single click. There is no confirmation, no snackbar, and the write is not awaited or guarded, so a failure just leaves the icon unchanged with no message.  
  *Fix:* Make it a labelled menu action 'Suspend login…' with a confirm naming the person, then a toast; reactivation can be one click with a toast.
- **G14-P5** · Create User / Edit <email> · `lib/features/admin/admin_staff.dart:751`  
  Choosing an option in 'Apply a preset, then fine-tune below' silently erases every permission chip already ticked for that person (including on Edit of an existing user). There is no warning and no undo short of Cancel.  
  *Fix:* Ask before replacing ('Replace the 14 permissions currently ticked with the Sales Agent preset?') or offer 'Add preset' vs 'Replace with preset'.
- **G14-P25** · Brand Logo · `lib/features/admin/admin_settings.dart:302`  
  'Reset to default' throws away the uploaded logo on one click with no confirmation; if the write fails there is no catch (admin_settings.dart:300-306), so the button just re-enables with no message.  
  *Fix:* Confirm before resetting and show success/error inline.

### major · navigation-dead-end (25)

- **G01-P4** · Notifications · `lib/features/admin/admin_dashboard.dart:781`  
  Only booking alerts open anything ('tap to open'). 'Follow-up due: <lead>', new lead, payment, invoice and import alerts are text only: the person reads the alert, closes the dialog and goes hunting for the record in the right section.  
  *Fix:* Give every alert type that has a record a destination (lead, invoice, payment, procurement request) and show a clear 'Open' affordance on those rows.
- **G01-P6** · Console frame (rail + top bar + the selected section) · `lib/features/admin/admin_dashboard.dart:297`  
  The open section lives only in memory. The address bar always reads /admin, so refreshing the page, a browser crash or reopening the tab drops the person back on Dashboard; a section cannot be bookmarked or sent to a colleague; the browser's Back button leaves the console altogether. The browser tab title never changes either (main.dart:106).  
  *Fix:* Give each section its own address and set the tab title to the section name, so refresh, bookmarks, links and browser Back all work. Constraint: the server hands the app only to the exact path /admin (docker/nginx.conf:168-171, map $mf_spa_fallback, gated by check_spa_fallback.mjs); /admin/vouchers gets the server's 404 today. A sub-path needs a server-config change outside the UI layer; a query …
- **G01-P9** · Top bar (back / forward, group › section title, date, bell, dark mode, View web… · `lib/features/admin/admin_dashboard.dart:565`  
  'View website' (shop-front icon in the top bar, and again in the account menu) replaces the console in the same tab with the old Flutter storefront that still lives inside this app, not the live site at mavensflytravel.com. Unsaved console work is gone, and a refresh there bounces back to /admin (docker/nginx.conf:470-472).  
  *Fix:* Open https://mavensflytravel.com in a new browser tab, offer it once (account menu only), and keep the console where it was.
- **G01-P30** · Account menu · `lib/features/admin/widgets/admin_topbar.dart:294`  
  The account menu holds only 'View website' and 'Sign out'. A signed-in person cannot change their own password, see which permissions they hold, or reach their alert settings from it; to change a password they must sign out and use 'Forgot password?'.  
  *Fix:* Add 'Change password', 'My notifications' and a read-only 'My access' entry to the account menu.
- **G01-P38** · Could not check your access · `lib/features/admin/admin_dashboard.dart:422`  
  'Could not check your access' offers 'Try again' and nothing else. A person who signed in with the wrong address, or with an account the rules refuse (G01-P1), cannot sign out: reloading the page restores the same session and the same card. 'Awaiting access' and 'Set your own password' both have 'Sign out'; this card, the 'Auth error' line (admin_screen.dart:53) and 'The console failed to render' (app_router.dart:769) do not.  
  *Fix:* Put 'Sign out' on every pre-console and crash screen.
- **G02-P8** · Follow-ups due · `lib/features/admin/admin_dashboard_home.dart:537`  
  'Follow-ups due' lists up to 8 customers with phone and due time, but a row does nothing when clicked. There is no 'View all' although the tile above may say 23, the list is in lead-creation order rather than by due time, and an overdue follow-up looks the same as one due tomorrow morning.  
  *Fix:* Rows open the lead; sort by due time; 'Overdue' badge; 'View all N' opens Leads & CRM filtered to due follow-ups.
- **G02-P9** · Leads Pulse · `lib/features/admin/admin_dashboard_home.dart:331`  
  Up to eighteen tiles on the home screen and none is clickable. 'Payment pending 6' — which six? Staff must open Leads & CRM and rebuild the filter by hand.  
  *Fix:* Every tile opens its section with the matching filter applied (needs a way to open a section with a preset filter).
- **G02-P41** · Recent distributions · `lib/features/admin/admin_delivery.dart:77`  
  The failure text says 'Edit that field and press resend' (and 'Fill the service fields and press resend'), but the row cannot be clicked and there is no resend on this tab. The button it means is on the REQUESTS tab and is called 'Re-send to vendors' / 'Send to vendors' (admin_hotel_desk.dart:2666-2667). A supplier marked 'No sheet endpoint set' cannot be opened to fix it either.  
  *Fix:* Distribution rows open the request (where resend lives); supplier rows open the vendor's setup.
- **G04-P31** · VOUCHERS · `lib/features/admin/quotation/admin_quotation_bookings.dart:657`  
  When the server returns a voucher number without a PDF link, all six buttons under 'Voucher issued' are grey with the line 'PDF not stored yet — save the PDF to Drive first'. There is no such action for a voucher anywhere on this tab. The native server engine always returns an empty link (functions/quotation-native.js:1440-1443, 'No native voucher PDF renderer yet'), so in that mode a number is used and staff can never get the document here.  
  *Fix:* When there is no PDF say 'Voucher issued. The PDF is not available yet' with what to do next; hide share buttons that can never work.
- **G04-P48** · Masters are admin-only · `lib/features/admin/quotation/admin_quotation_masters.dart:93`  
  Every staff member sees the 'MASTERS' tab, opens it and gets a lock: 'Rate masters live in the ADMIN workbook. Your workspace carries a read-only copy, refreshed automatically on sync.' — words about a spreadsheet workspace they may not use. The four rate requests are still sent for them in the background (initState at line 45 runs before the admin check).  
  *Fix:* Hide the tab from staff who cannot use it and do not load its data for them.
- **G05-P20** · More actions (request row menu) · `lib/features/admin/admin_hotel_desk.dart:2622`  
  The row menu is built by keeping only IconButton widgets from the old button strip. 'Refresh this row in the vendor sheets (no messages sent)' is wrapped in a Builder (line 3481), so it is dropped: the action that corrects a wrong cell in suppliers' sheets without messaging them can no longer be reached from anywhere. Staff must use 'Re-send to vendors', which messages every supplier again.  
  *Fix:* Define row actions as data (icon, label, handler) and list 'Refresh vendor sheet row' in the menu when the request has been delivered.
- **G05-P43** · <request number> — complete submission · `lib/features/admin/admin_hotel_desk.dart:3748`  
  Only images get an 'Open' button. A passport or ticket uploaded as a PDF is listed with the words 'unsupported type' and cannot be opened or downloaded from the console.  
  *Fix:* Offer 'Open' or 'Download' for every attached file.
- **G06-P87** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:5074`  
  Once a quotation is approved its tile has no decision button at all — 'Revise', 'Reject', 'Reopen' and 'Approve' are all hidden (:5074-5094). An approval made on the wrong supplier cannot be taken back from the screen. The only route is indirect: 'Reopen' a rival quote and approve that one, which flips the first to rejected (:5162-5171). On a request with a single quotation there is no route. Meanwhile the customer's tracker shows the price and a vendor bill has been posted (business flag 1).  
  *Fix:* Offer 'Change approved supplier' / 'Undo approval' on the approved card, with a confirmation that states what happens to the customer's price and the vendor bill. The money rule behind it needs a business decision first.
- **G07-P41** · Procurement settings (tab 'Where things live') · `lib/features/admin/procurement_settings.dart:300`  
  'Open' closes the hub before opening the chosen panel, and 'Save' or 'Cancel' there drops the owner back on the desk. Checking two panels means: Settings, Open, Cancel, Settings, Open again.  
  *Fix:* A settings page with the panels as sections, so moving between them is one click.
- **G08-P9** · Booking CRM · `lib/features/admin/admin_booking_crm.dart:438`  
  The screen loads only the 300 most recently changed bookings across the whole agency. 'Load older (showing the newest 300)' appears only when the user's OWN visible count reaches 300, so for department staff, whose list is a slice of those 300, the button never shows. Their older bookings cannot be found by search, are missing from the tiles (including 'Departing today'), and nothing says more exist. This starts to bite once the agency has more than 300 bookings.  
  *Fix:* Compare the window with the number of bookings loaded before department scoping, always show 'Showing the newest N — load older' under the table, and say so in the empty search state.
- **G08-P32** · CUSTOMER & LINKS · `lib/features/admin/booking_detail.dart:443`  
  Customer name, phone, email, department, assignee and notes are read-only everywhere after the booking is saved. A mistyped phone number cannot be corrected and a booking cannot be handed to a colleague (the creator's email is stored as the assignee). The phone and email are plain text with no WhatsApp or call action.  
  *Fix:* Add an 'Edit customer' form and a 'Reassign' control writing through the existing BookingRepo.save (owner decision: new behaviour), and make phone and email actionable.
- **G08-P33** · SERVICES · `lib/features/admin/booking_detail.dart:357`  
  A service added by mistake cannot be removed. The only option is to open it and set 'Status with the supplier' to Cancelled; its row and its checklist tasks stay on the booking.  
  *Fix:* Offer 'Remove service' with a confirm for services that have no voucher (owner decision on what happens to its tasks), or label the cancel path clearly.
- **G09-P4** · Required document row (e.g. 'Passport copy' / 'Passport copy (optional)') · `lib/features/admin/booking_documents_panel.dart:145`  
  The row says '1 earlier version' and the hint promises 'Uploading over a file keeps the old one', but there is no way to open an earlier version — the evidence trail the panel promises cannot be reached.  
  *Fix:* Make the earlier-version count a disclosure that lists each superseded file with date, uploader and Open.
- **G09-P39** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports_panel.dart:227`  
  The rows hint tells staff that "Load more" on the list widens the reports. The list's button is actually labelled 'Load older (showing the newest 300)' (admin_booking_crm.dart:446), and it is drawn only when the department-scoped count reaches 300 (`_loadOlder(mine.length)`, admin_booking_crm.dart:372 and :437). A sales or operations user whose department has fewer than 300 of the newest 300 bookings never sees it, so their reports and calendar can never reach older bookings and nothing says so.  
  *Fix:* One visible 'Showing bookings updated since <date> · Load older' control shared by the list, calendar and reports, shown whenever the raw window is full; keep the literal "Load more" in the hint or update the test with the label.
- **G10-P32** · File Costing · `lib/features/admin/admin_finance.dart:2368`  
  File Costing can only be filtered by All / Open / Closed. There is no search by customer, phone, package or file number, so finding one file among hundreds means scrolling.  
  *Fix:* Add a search box beside the status filter.
- **G11-P8** · Accounts Admin only · `lib/features/admin/admin_finance_saas.dart:39`  
  Tax & Charges and Document Branding are listed in every Accounts user's sidebar but open only for the Super Admin. An Accounts Admin opens them and is told 'Ask your Accounts Admin for access' — they are the Accounts Admin.  
  *Fix:* Hide sections the user cannot open, or name the real requirement ('Only the owner account can change live pricing').
- **G11-P34** · Statement — <party name> · `lib/features/admin/finance_statement.dart:41`  
  The per-party statement dialog has no Close button or X; the only way out is tapping the thin dimmed margin around it, which on a phone is 24px.  
  *Fix:* Add a header with a close control (or open it as a page with Back).
- **G12-P4** · Campaign card (name, status pill, routing pill, form pill, stats line, icon act… · `lib/features/admin/admin_marketing.dart:339`  
  Publish is hidden while a campaign is published. After editing a live campaign the save message says 'Publish from the card when ready' (line 1068) but the card has no Publish button; the only route is Pause (which takes the paid-ads page off, showing 'promotion ended') and then Publish.  
  *Fix:* Offer 'Publish changes' on a live campaign whenever its draft differs from the published content.
- **G12-P41** · Customer documents · `lib/features/admin/admin_leads.dart:1575`  
  PDF documents (e.g. a scanned passport PDF) are listed but cannot be opened or downloaded; only images respond to a tap.  
  *Fix:* Open/download for every document type.
- **G14-P7** · Delete <email>? · `lib/features/admin/admin_staff.dart:312`  
  The delete confirmation tells the admin the login 'should also be removed from the Firebase console' — a tool office staff do not have or understand. The login stays alive, which is what later causes the wrong-password problem in G14-P1.  
  *Fix:* Say in plain words what remains ('Their sign-in stays but they can no longer open the console') and stop sending staff to the Firebase console.

### major · feedback (22)

- **G01-P3** · Notifications · `lib/features/admin/admin_dashboard.dart:585`  
  The dialog is handed a copy of the list as it was when the bell was pressed. Tapping a lead or payment alert marks it read on the server but the row stays bold with its dot and 'Unread (n)' does not change until the dialog is closed and reopened; alerts that arrive while it is open never appear.  
  *Fix:* Make the notification panel read the live list so a tapped row dims at once and new alerts slide in.
- **G04-P53** · Issue-and-open voucher (snackbar 'Voucher <number> for <subject>') · `lib/features/admin/voucher_action.dart:40`  
  The helper waits for the server and only then opens the voucher in a new browser tab (lines 37-38). The project's own note says browsers block a tab that is opened after a wait ('awaiting ... first pushes the launch into a later microtask and Chrome and Safari block it', lib/core/widgets/external_links.dart:30-36). When that happens the only result is a snackbar that reads like a label ('Voucher V-123 for REQ-45') with no 'Open' link, and pressing the button again repeats the same wait-then-open. The helper shows no progress itself; the Booking CRM caller adds none (lib/features/admin/booking…  
  *Fix:* Busy state on the pressed button; when the voucher is ready show 'Voucher <number> is ready' with an 'Open' button the user presses (a direct click is never blocked).
- **G05-P1** · Central Leads register · `lib/features/admin/admin_hotel_desk.dart:689`  
  Pressing 'Create the sheet' shows no spinner and does not disable the button, and the call can run for up to three minutes (lib/data/admin_api.dart:232). The result is a snackbar drawn on the page behind the open dialog (the code's own comment at lines 709-723 says such a snackbar 'could not be seen'); the only visible change is the status line turning to 'Connected' when the server has finished. A second press is refused by the server with 'that job is already running for this target' (server/app.js:1490-1495), which again appears only as 'Failed: ...' behind the dialog. No second sheet is c…  
  *Fix:* Give every button in the register panels an in-button busy state and an in-panel result line, as 'Send test row' already has; show 'Already running' as a state, not an error.
- **G05-P2** · Confirmed Booking Data · `lib/features/admin/admin_hotel_desk.dart:859`  
  'Create the booking sheet', 'Repair & repaint' and 'Connect a different sheet' all run through _centralAction (line 1000): no busy state, button stays enabled, success or 'Failed: ...' appears only as a snackbar behind the dialog. The default wait is 90 seconds (lib/data/admin_api.dart:75-76), so a slow Gateway looks like a dead button; a second press is answered 'that job is already running for this target', also behind the dialog. Nothing is duplicated (the server runs one at a time, server/app.js:189-193).  
  *Fix:* Same in-panel busy state and result line for all Booking Data actions.
- **G05-P32** · Diagnostics · `lib/features/admin/admin_hotel_desk.dart:1492`  
  Confirmation snackbars fired from inside dialogs appear on the page under the dialog and its dark barrier: 'Diagnostics report copied.', '<label> copied' in Sheet codes (line 1690), 'Request row copied' (line 4033), status moves, 'Approving…' and the supplier-ask results in the request dialog. The file's own comment (lines 718-723) explains that this is why a test-row button was pressed twice.  
  *Fix:* Feedback for an action taken in a dialog is shown in that dialog (inline line or a toast layered above it).
- **G05-P53** · Ask the vendor to book / Tell the vendor to issue · `lib/features/admin/admin_hotel_desk.dart:4450`  
  After 'Confirm payment & issue' or 'Send booking request' the only sign of progress is a snackbar behind the request dialog, and it disappears after 20 seconds (line 4452) while the call can run for up to two minutes (30 seconds to be accepted, then 90 seconds watching the job, lib/data/admin_api.dart:44 and :75-76). The 'Payment received' and 'Need booking' buttons stay enabled the whole time and the server does not hold back a second press for these two actions (server/app.js:179-196), so the supplier can be told twice. The final result, including 'sheet updated, but WhatsApp did NOT go out…  
  *Fix:* Busy state on the button, and the result kept on the request (a line on the booking card) until acknowledged.
- **G06-P5** · Ask the vendor to book / Tell the vendor to issue · `lib/features/admin/admin_hotel_desk.dart:4467`  
  Every result raised from inside the request dialog — approval, 'Need booking', 'Payment received', reject, re-quote, 'Cannot approve', voucher issued, status moved — is a snackbar on the page underneath the dialog. It is dimmed by the dialog's dark backdrop, and on a short window it sits behind the dialog (640px tall, :3925). The file's own notes record this exact failure for the vendor form ('a bottom-anchored snackbar clips off short viewports', :6345-6347; :7129-7132) and fixed it there with a pinned strip, but not here. The one message that asks staff to pick up the phone — 'sheet updated…  
  *Fix:* Report results inside the request detail (an inline result line and a timeline entry), and keep a toast only as a second signal drawn above dialogs.
- **G06-P9** · Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'M… · `lib/features/admin/admin_hotel_desk.dart:4109`  
  'Need booking' and 'Payment received' are grey until a quotation is approved and the user holds the manage right, and 'Approve' on a tile is grey when the supplier said not available (:5096). None of the three says why. A new agent sees dead buttons. The mail icon on the same tile shows the pattern done properly: its tooltip explains each reason (:4983-4988).  
  *Fix:* Show the reason on every disabled action ('Approve a quotation first', 'Needs the Procurement manage permission', 'Supplier said not available').
- **G06-P38** · Ticket details — {request number} · `lib/features/admin/admin_hotel_desk.dart:5468`  
  'Re-run extraction' sits beside 'Cancel' and 'Save'. It closes the dialog at once, throws away anything typed, and gives no message; the tile changes to 'PROCESSING'. Neither it nor 'Save (mark reviewed)' has a busy state or error handling (:5456-5463, :5484-5487) — a failed write leaves the dialog open with nothing said.  
  *Fix:* Rename to 'Read again from the image', warn if there are unsaved edits, and report success or failure.
- **G06-P46** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5771`  
  'Sync this sheet now' shows no progress while it runs. For a vendor on the current set-up (a sheet id and no endpoint address) the function returns straight away without reading anything (:305-307), and the message is 'Synced 0 quotations from {vendor}.' — which reads as 'the supplier has not answered' when the truth is 'replies arrive automatically; this button does not apply'.  
  *Fix:* Hide or disable the manual sync for those vendors with the reason, and show a busy state and an honest result for the rest.
- **G07-P27** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:842`  
  'Save' in all three settings dialogs (also lines 274 and 1166) has no busy state: it stays enabled and unchanged while the writes run, so a second press writes again, and during the supplier batch nothing shows that work is happening.  
  *Fix:* Disable the button and show 'Saving…' until the write finishes.
- **G07-P28** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:421`  
  Every message produced inside these dialogs is a snackbar on the page underneath the dialog: the connection test verdict, 'Token copied.', 'Gateway URL must be … - not saved.', 'Fill in at least one field first.', 'A Twilio Content SID starts with …', the notification 'Saved.' It appears dimmed at the bottom edge, behind tall dialogs, and is easy to miss (the Twilio page's own comment at lib/features/admin/admin_twilio.dart:231-234 records this). The eight files build 21 snackbars and call the `_snack` helper 17 times.  
  *Fix:* Show validation next to the field and results inside the dialog or panel that caused them.
- **G07-P66** · WhatsApp Templates · `lib/features/admin/admin_whatsapp_templates.dart:198`  
  Twenty editors share one 'Save all templates' button at the top of a long page, nothing marks which messages were edited, and choosing another sidebar section discards every unsaved edit without asking (the console has no per-section address and the section is rebuilt). The Twilio form behaves the same.  
  *Fix:* A sticky 'Unsaved changes' bar with Save and Discard, and a leave-page check.
- **G07-P93** · Notification events · `lib/features/admin/admin_notify_matrix.dart:282`  
  'Reset all to defaults' followed by any other change does not reset. Save writes the remaining overrides as a merge (lib/features/admin/admin_providers.dart:1888), which only adds or changes the events still in the list; the overrides that 'Reset' removed stay in the stored settings. The owner sees '1 event(s) overridden' and 'Saved.', and the old overrides are back the next time the dialog opens. The reset only sticks when Save is pressed with nothing overridden at all. For the same reason there is no way to put one event back to its default.  
  *Fix:* Make reset a real, confirmed action that reports what it cleared, and add 'Back to default' per row; the redesign must send the cleared events explicitly rather than rely on a merge.
- **G08-P38** · SERVICES · `lib/features/admin/booking_detail.dart:612`  
  'Voucher' on a service issues a numbered voucher in one click: no confirmation of which service or traveller, and no busy state while the request runs (up to 30 seconds), so the button invites a second and third press. The voucher is opened in a new tab only after the server has answered, which browsers treat as a pop-up and may block (the project's own note says so, lib/core/widgets/external_links.dart:30-35); the snackbar then names the voucher but offers no link. Afterwards the button's label becomes the bare voucher number in 11px type.  
  *Fix:* Confirm before the first issue ('Issue voucher for Hotel — Makkah?'), show a spinner on the button, and afterwards show 'Voucher MF-VOU-… · Open' as a link on the service card. Same endpoint.
- **G10-P3** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:1470`  
  The voucher is added to finTxns at 1465, then the attachment blob and the activity-log entry are written inside the same try. If either of those later writes fails, the dialog shows the red 'Voucher failed: ...' although the voucher is already in the books. The natural reaction is to press 'Save Voucher' again, which posts a second voucher with a new MF-VCH number. This needs a failure between writes: the rules let anyone who may add the voucher also create its blob (firestore.rules:739-740) and an activity entry (1075-1076), so in practice it is a dropped connection. Rare, but the result is …  
  *Fix:* Treat the finTxns add as the commit point: once it succeeds, close with a success message naming the reference and report any follow-up failure (attachment, log) as a warning, not as 'Voucher failed'.
- **G10-P11** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:1473`  
  After 'Save Voucher' the dialog just closes. The user is never told the voucher was saved, never sees the MF-VCH reference it was given, and (for users without 'approve') is not reminded it is pending.  
  *Fix:* Close with a snackbar such as 'Sale Invoice MF-VCH-... saved (pending approval)' with View and Download actions.
- **G10-P33** · Vouchers · `lib/features/admin/admin_finance.dart:647`  
  Every Excel and PDF button in this file (register, customers, vendors, ledgers, reports) starts a file build with no busy state, no 'Downloaded' message and no error handling; a PDF with the letterhead can take seconds, so users click again and get two files, and a failure shows nothing.  
  *Fix:* Use a shared export button that shows a spinner while building, a snackbar when the file is ready, and a plain error if it fails.
- **G11-P14** · New B2C Invoice / Edit <number> · `lib/features/admin/admin_invoices.dart:1095`  
  The invoice form has Discount %, Discount PKR, Margin / charges, Tax / fees and Paid amount fields, but never shows the resulting Total or Balance; the agent only finds out after saving and opening the document.  
  *Fix:* Add a live totals panel (Subtotal, Discount, Charges, Tax, Total, Paid, Balance) beside or below the fields.
- **G12-P3** · Lead detail (customer name as title, 'booking'/'inquiry' pill) · `lib/features/admin/admin_leads.dart:1154`  
  Picking a new status starts the write and immediately pops the dialog (line 1160). There is no success message, and the error snackbar depends on the popped dialog's context still being mounted, so a failure can vanish.  
  *Fix:* Await the status write, show a visible saved state, and only then close or refresh the panel.
- **G12-P49** · New Lead · `lib/features/admin/admin_leads.dart:995`  
  'Add Lead' stays enabled while createManualLead runs (it only closes after the write and the notification complete). A second press during that wait adds the same lead twice, with two 'New lead' notifications, because createManualLead uses add() with a fresh id each time.  
  *Fix:* Disable the button and show 'Adding…' while the write runs.
- **G14-P44** · Sheet connection row · `lib/features/admin/admin_sheets.dart:385`  
  The on/off toggle icon (tooltip 'Disable'/'Enable') writes immediately with no confirmation, no toast and no error handling; a failed write leaves the icon unchanged with no message.  
  *Fix:* Labelled 'Pause importing' / 'Resume importing' menu action with a toast and guarded write.

### major · hierarchy (19)

- **G01-P11** · CONSOLE (navigation rail, expanded) · `lib/features/admin/admin_dashboard.dart:115`  
  The owner sees 37 entries in one long scrolling list; an accountant sees 16 look-alike rows under ACCOUNTING. There is no search, no folding of groups, no favourites and no recent list. A rail search existed until the 30 Oct 2026 redesign removed it (test/console_states_test.dart:181-188).  
  *Fix:* Fewer, foldable groups in plain words, a search / jump box at the top of the rail, and pinned or recent sections.
- **G03-P19** · Payments & review (last step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2568`  
  The last step is one long scroll of ten blocks: Payments, Add a payment, Review before save, Proforma theme, Document language, Readiness check, save messages, Save PDF to Drive, stored-PDF buttons, Change status. The review sits under the payment form, and the status control is at the very bottom of the last step although the status shows read-only at the top of the first.  
  *Fix:* Three cards (Review, Documents, Payments) and a header that carries status and Save.
- **G04-P17** · Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp,… · `lib/features/admin/quotation/admin_quotation_list.dart:850`  
  Every row carries its own filled navy 'Open / Edit' button, the same weight as 'New quotation' in the header and 'Continue building' on the resume card. A full page shows a dozen primary buttons, and each row has three ways to do the same thing: click the row, 'Open / Edit', and the table's own small 'Open' icon (lib/features/admin/widgets/app_table.dart:890-902), which uses the 'opens in a new tab' glyph although it opens in the same window.  
  *Fix:* One primary button per screen ('New quotation'); the row opens by its number link, with quiet icon actions and one menu.
- **G04-P23** · Bookings & vouchers · `lib/features/admin/quotation/admin_quotation_bookings.dart:154`  
  Inside the sidebar section there is a tab bar (QUOTATIONS / BOOKINGS & VOUCHERS / MASTERS), then the heading 'Bookings & vouchers', then a second tab bar (CONFIRMED BOOKINGS / VOUCHERS). Rate masters stacks a six-tab bar the same way. Two rows of capital-letter tabs with no URL: staff lose track of where they are and cannot link a colleague to it.  
  *Fix:* One navigation model: Quotations, Bookings, Vouchers and Rates as sibling views with one level of tabs at most.
- **G04-P46** · HOTEL / VISA / TRANSPORT + ZIYARAT / SERVICE CATALOG (rate master tabs) · `lib/features/admin/quotation/admin_quotation_masters.dart:237`  
  Each list starts with up to 16 chips naming columns ('B2B Child', 'Season', 'Validity', …). They look like filters and do nothing. The cards below show only two of the six rates (B2C adult and B2B adult, lines 282-284), so child and infant rates, the child/infant rule, meal, season and validity are named but never shown. With no search or sorting, a few hundred hotels is one long scroll.  
  *Fix:* A real read-only table with those columns, a search box and sorting; drop the chips.
- **G05-P7** · Procurement Desk · `lib/features/admin/admin_hotel_desk.dart:2323`  
  The toolbar is one Wrap holding 5 to 12 desk chips, up to five outlined buttons ('Settings', 'Diagnostics', 'Central Leads', 'Booking Data', 'Guides') and two filled buttons ('New request' and 'Sync all vendor sheets'). Filters and actions are mixed, and there are two primary-looking buttons side by side.  
  *Fix:* One primary button ('New request'); filters on their own row; everything else in an overflow menu.
- **G05-P47** · <request number> — <customer name> (request dialog) · `lib/features/admin/admin_hotel_desk.dart:4098`  
  The dialog has no single next step. It shows a filled 'Set final rate', a filled 'Approve' on every pending quote (line 5306), 'Need booking', 'Payment received', 'Send to vendors', 'Copy for vendor sheets' and seven 'Move to:' chips at once, whatever the request's status. The chips do not mark which status the request is in now.  
  *Fix:* Show the one action that fits the current status as the primary; group the others; show the status as a stepper with the current step marked.
- **G06-P11** · Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'M… · `lib/features/admin/admin_hotel_desk.dart:4155`  
  The footer offers ten things at once — three buttons and seven statuses — with no sign of where the request is now or what comes next. The chip for the current status looks the same as the others, any status can be chosen in any order, and 'Rate selected' can be set by hand without any rate being selected.  
  *Fix:* Show the request's current stage as a stepper and offer one primary next step; put manual status changes in a menu that marks the current one.
- **G06-P60** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:7331`  
  One 460px column holds about 25 controls with a single heading near the bottom: service chips, six text fields, an owner and priority pair, two sheet addresses, a switch, a verification line with up to three buttons, two dropdowns, two guarded switches, the sheet id and up to nine sheet buttons. Contact details, sending rules, WhatsApp and sheet plumbing are not separated.  
  *Fix:* Split into titled sections (About, Sending, WhatsApp, Sheet connection) on a wider panel or page.
- **G06-P70** · HOTELS · `lib/features/admin/admin_hotel_desk.dart:7885`  
  The fourth tab of the Procurement Desk is not procurement: it edits the hotel entries of the public website. Staff looking for website content will look under Website Content or Packages & Services, and procurement staff see a tab they have no use for (and may not be allowed to save in — firestore.rules:347).  
  *Fix:* Move the hotel directory to the website-content area; keep the same collection.
- **G07-P42** · Procurement settings (tab 'Where things live') · `lib/features/admin/procurement_settings.dart:303`  
  The dialog titled 'Procurement settings' contains no settings: it is a list of five 'Open' buttons, three dark and two outlined, for panels of equal standing, under a tab called 'Where things live'.  
  *Fix:* Replace the index with the settings themselves; no competing buttons.
- **G07-P52** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:808`  
  Six unlabelled 16px icons per row (preview, validate, copy, test, edit, delete) can only be told apart by hovering. One of them sends a real WhatsApp to the owner immediately; it sits between 'copy' and 'edit'.  
  *Fix:* Keep one visible action ('Check') and move the rest into a labelled row menu.
- **G08-P31** · Booking detail (title is the customer name, with booking number and status pill… · `lib/features/admin/booking_detail.dart:124`  
  The booking is a 760px pop-up holding seven or eight stacked cards in one long scroll. Its footer has two text buttons, red 'Cancel booking' and 'Close': the only action offered at the bottom of the screen is the destructive one, and it sits where other dialogs put a harmless 'Cancel'.  
  *Fix:* Make the booking a page with a sticky header and a clear primary action; move 'Cancel booking' into a 'More' menu, away from Close.
- **G08-P51** · Add booking · `lib/features/admin/booking_quick_add.dart:427`  
  The footer has four buttons: 'Cancel', 'Save & Duplicate', 'Save & New', 'Save & Open'. 'Save & Duplicate' sounds as if it makes two bookings; it saves one and leaves every field filled, including the customer name and supplier reference, so pressing it again saves the same customer twice. On a phone the four buttons stack into four rows.  
  *Fix:* One primary 'Save booking', a secondary 'Save and add another' with a 'Keep these details' tick, and Cancel.
- **G11-P10** · Invoices & Receipts · `lib/features/admin/admin_invoices.dart:288`  
  Every user who can see the list gets a Delete icon on every row. A sales agent who presses it reads the full warning, confirms, and then gets 'Delete failed: ... deleting financial documents needs the Super Admin account.'  
  *Fix:* Show the row Delete only to the Super Admin (note: tool/rules/b2cspeed.test.mjs:330 pins the row button and must be updated with it).
- **G11-P16** · Invoice / Official Receipt · `lib/features/admin/admin_invoices.dart:703`  
  The only payment action is 'Mark paid › receipt', which always receives the full remaining balance. To record a part payment staff must open 'Edit' and change 'Paid amount (advance)' — not discoverable, and no receipt document is produced for it.  
  *Fix:* Offer 'Record payment' with an amount field defaulting to the balance (the backend path for part payments to be decided; the existing full-payment call stays as is).
- **G11-P30** · Account Statements · `lib/features/admin/finance_statement.dart:400`  
  The on-screen statement has no column headings: three unlabelled number columns sit side by side, and only the colour of the middle one hints it is a credit. Headings exist only in the CSV.  
  *Fix:* Add a header row: Date, Voucher, Reference / details, Debit, Credit, Balance.
- **G12-P17** · New campaign / Edit — <slug> · `lib/features/admin/admin_marketing.dart:1190`  
  Two FAQ inputs on the same page (this pipe-separated box and the 'Campaign FAQ' rows with 'Add FAQ', line 1450), three fare small-print fields ('Fare small print', 'Indicative fare note', 'Fare disclaimer (small print)'), and two terms fields. Staff cannot tell which one appears on the page.  
  *Fix:* One field per thing on the page, grouped under the page section it drives, with the legacy duplicates hidden.
- **G13-P42** · Packages & Services · `lib/features/admin/admin_packages.dart:123`  
  'New Package / Service', 'Import Excel', tapping a row to edit and the Move arrows are shown to every packages.view holder, though only packages.edit/create may write. A view-only user can fill in the whole 60-field editor before finding out (silently, see G13-P4) that it cannot be saved. Group Tickets shows 'New Group Ticket' and 'Import Excel' the same way.  
  *Fix:* Hide or disable write actions for view-only users, with a tooltip saying which permission is needed; open rows read-only.

### major · other (15)

- **G01-P7** · Console frame (rail + top bar + the selected section) · `lib/features/admin/admin_dashboard.dart:569`  
  Clicking any sidebar entry, the breadcrumb group, Back or Forward swaps the section immediately: the frame builds a fresh copy of the section each time (no IndexedStack or keep-alive). Filters, scroll position, an open record or a half-typed form in the previous section are gone with no warning unless that section keeps its own draft (the quotation builder autosaves, lib/features/admin/quotation/quotation_draft_store.dart), and the console's own Back button returns to the section's first view, not to where the person was.  
  *Fix:* Keep each section alive while the console is open and ask 'Leave without saving?' when a form has unsaved changes.
- **G03-P45** · Who is this quotation for? · `lib/features/admin/quotation/quotation_new_flow.dart:377`  
  The popup's 'Notes (optional)' box (hint 'Anything the desk should remember about this customer…') and the builder's 'Remarks' box (helper 'Anything the desk should remember. Optional.', line 1485 of the builder) read as a private office memo. The text is in fact printed on the customer's quotation under 'Remarks' when the 'Simple — 1-page dense' theme is used (lib/features/admin/quotation/document/quotation_pdf_simple.dart:259), and is not printed at all on the Premium theme. A note such as 'bargains hard, do not go below 250k' can reach the customer; a note meant for the customer can silent…  
  *Fix:* Label the field for what it does: 'Remarks for the customer (printed on the Simple PDF)'. One name in both places. The document design itself is untouched.
- **G03-P47** · Price summary (step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2355`  
  Every amount on the price step, the review card and the payments list is printed as bare digits with no thousands separators (`toStringAsFixed(0)`, lines 2355, 2362, 2428, 2498, 2587): the 34-pixel headline reads 'PKR 1250000', a payment row 'PKR 500000'. A sales agent reading the price to a customer over the phone has to count digits, and a slip of one digit is a factor of ten. The exchange rate shows as 'ROE 77.0'.  
  *Fix:* Display formatting only (the figures and the maths stay): 'PKR 1,250,000', 'SAR 16,234', '1 SAR = 77 PKR'.
- **G06-P24** · Ask {vendor} to re-quote / Reject this quote / Reopen this quote · `lib/features/admin/admin_hotel_desk.dart:4571`  
  The box is pre-filled with the quote's previous note. A quote rejected with an internal reason ('Why (internal)… Not sent anywhere'), then reopened, then sent for a re-quote, opens with that internal reason already typed into the box whose text 'The supplier will read … word for word, on WhatsApp'. Pressing 'Send request' sends it.  
  *Fix:* Keep the internal reason and the supplier message as two separate fields; the supplier message always starts empty.
- **G10-P10** · Create file from booking · `lib/features/admin/admin_finance.dart:2155`  
  Each booking shows only package title and phone (plus travellers, total, date). There is no customer name, no search, only the 100 newest bookings, and no mark on bookings already turned into files, so finding the right booking means scrolling and guessing.  
  *Fix:* Show customer name, phone, package, date, total and an 'Already a file' badge, with search.
- **G10-P13** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:894`  
  A Sale Invoice or Vendor Bill opened from the Vouchers register arrives with Department already set to Umrah. A ticketing or visa sale saved without noticing is booked to Umrah sales/cost, which skews Sales by Department and the dashboard panel.  
  *Fix:* Leave Department empty and required when no department is passed in.
- **G10-P24** · New Customer / New Vendor / Edit <name> · `lib/features/admin/admin_finance.dart:1941`  
  Creating a customer or vendor never checks whether the same phone or name already exists, although the CSV import right next to it does (1786-1796). Two records for one customer split their balance and statement between them.  
  *Fix:* Before creating, match on normalised phone/name and offer 'Open existing' or 'Create anyway'.
- **G10-P25** · Chart of Accounts · `lib/features/admin/admin_finance.dart:2807`  
  'New Account' and the pencil icons are shown to every accounts user, although Finance Users has a 'Manage chart of accounts' (coa) permission. The save then SUCCEEDS: firestore.rules lets any accounts member create and update finAccounts (648-650), so a 'View Only' or 'Posting User' can rename an account, change its type or its opening balance, and the 'coa' permission protects nothing. File Costing's 'New File', 'From Booking' and 'Delete' likewise ignore the 'costing' permission (bookingFiles rules, 760-762, also allow any accounts member).  
  *Fix:* Hide or disable these actions when the permission is missing, with a tooltip saying who can grant it.
- **G10-P31** · Report date range picker · `lib/features/admin/admin_finance.dart:3214`  
  A voucher may be dated up to two years ahead (959: deposits for next month's departures are routinely forward-dated), but every report's date picker, and the Vouchers date filter (562), stops at tomorrow. Forward-dated receipts can never be shown in a ranged report or filtered in the register, yet they are already in Trial Balance and party balances.  
  *Fix:* Allow report and filter ranges to cover the same future window as voucher dates.
- **G12-P8** · Leads filter bar and 'Select all in view' row · `lib/features/admin/admin_leads.dart:786`  
  This checkbox fills a private _selected set that nothing uses; the bulk bar only reacts to the table's own checkboxes. An overseer ticks it, sees 'All N selected', and no bulk actions appear.  
  *Fix:* Remove this row; the table header checkbox is the one select-all.
- **G13-P7** · Package row (title, type pill, price, Move up / Move down / Download PDF / Hide… · `lib/features/admin/admin_packages.dart:307`  
  New and imported packages are all saved with order 0 (line 757; TravelPackage default order = 0, travel_package.dart:72), so orders collide. With equal orders, 'Move down' leaves the row where it was, and 'Move up' pushes the neighbour below every other package with the same order (with all at 0, to the bottom of the list). _swapOrder awaits its two writes (lines 308-309) but is called from onPressed with no error handling, so a failed move is silent. The website order changes in ways staff did not ask for.  
  *Fix:* Renumber the visible list on every move (or use drag-to-reorder that writes distinct positions) and confirm with a toast.
- **G13-P14** · Packages & Services · `lib/features/admin/admin_packages.dart:171`  
  'Import website content' (also on Services & Rates, admin_services_cms.dart:92) runs seedFrontendData, which fills EVERY empty collection: packages, categories/services/rates, sample group tickets and booking documents (seed_frontend_data.dart:25-164). Pressing it on Packages can publish sample group fares ('Sample group — update dates, seats and fare…', 40 seats) on the website. When nothing is empty it reports '0 records imported from the website content.' The button's handler (admin_packages.dart:158, admin_services_cms.dart:82) has no error handling: a refused or failed seed shows nothing…  
  *Fix:* Scope the action to the screen it is on, say exactly what will be added before doing it, and confirm.
- **G13-P17** · Packages & Services · `lib/features/admin/admin_packages.dart:388`  
  Package import always creates new documents: re-importing an edited export duplicates every package. The export has an 'Enabled' column (line 318) that the import ignores, so hidden packages come back live; description, photos, FAQs and custom fields are not in the sheet at all.  
  *Fix:* Preview should say how many rows will be created vs. match existing titles, and offer update-or-skip; keep the column sets of export and import identical.
- **G13-P18** · Group Tickets · `lib/features/admin/admin_group_tickets.dart:325`  
  Group-ticket export and import do not round-trip: export writes 'Flight numbers' but import reads 'Flight number' (line 397) so flight numbers are dropped; export writes status labels ('Sold Out', 'Filling Fast') but import only accepts ids ('soldOut') so every re-imported group becomes 'available' (line 467-470); every row is a new document.  
  *Fix:* Use one column definition for both directions and accept the labels the export writes.
- **G13-P41** · Preview — <module title> · `lib/core/utils/export/import_preview.dart:335`  
  onImport writes rows one by one (packages, group tickets, services). If row 30 of 80 fails, rows 1-29 are already saved but the message is only 'Import failed:' plus the raw exception; retrying the import duplicates the first 29.  
  *Fix:* Report 'Imported 29 of 80 — stopped at row 31 because …' and offer to import the remaining rows only.

### major · loading-state (12)

- **G03-P22** · Saved-quotation load banner (loading bar / could not load / saved in the Sheets… · `lib/features/admin/quotation/admin_quotation_builder.dart:528`  
  Opening a saved quotation shows only a thin moving line; the whole form is on screen and editable, blank except for the customer name. Nothing is locked: anything typed while it loads is replaced when the record arrives. Save is off only because the blank form fails the checklist, not because the record is still loading.  
  *Fix:* Skeleton form with inputs and Save locked until the record is in.
- **G05-P41** · <request number> — complete submission · `lib/features/admin/admin_hotel_desk.dart:3569`  
  Clicking 'Complete submission & documents' reads two things before any dialog opens, with no spinner and no try/catch. On a slow connection the link looks dead; if a read fails nothing ever opens and nothing is said.  
  *Fix:* Open the panel at once with a loading state and show an error with retry.
- **G05-P61** · More actions (request row menu) · `lib/features/admin/admin_hotel_desk.dart:2530`  
  'Internal costing sheet (PDF)' builds its comparison from a one-time read of the margin rules. When no request dialog has been opened yet in this session the rules are not loaded, so the sheet is printed with no margin on any quote (selling = cost) and nothing says the figures are incomplete. The request dialog has the same fallback while its rules load or if they fail to load (line 3915): quote tiles show the supplier cost as the selling price, and 'Approve' would publish that price.  
  *Fix:* Wait for margin rules and exchange rates before pricing; show a loading state on the price block and block 'Approve' and the costing PDF until they are known, with a clear error if they cannot be read.
- **G05-P63** · Procurement Desk · `lib/features/admin/admin_hotel_desk.dart:2293`  
  'New request' passes the list of published campaigns from a one-time read (lines 2291-2297). The campaign list is only kept loaded by the Marketing Pages screen (lib/features/admin/admin_marketing.dart:97). If that screen has not been visited in this session the list is empty and the new-request form shows no campaign field at all (lib/features/procurement/new_request_dialog.dart:285), so a campaign lead typed in by hand cannot be attached to its campaign and nothing says why.  
  *Fix:* Load the published campaigns when the form opens (loading state in the field), and show the field with 'No published campaigns' when there are none.
- **G06-P42** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5610`  
  While the list is loading, and when the read fails or is refused, the tab shows 'No vendors yet — add your first supplier.' The file's own comment on the banner (:5499-5503) describes what staff conclude from an empty vendor list: that 'the supplier book has been lost'. The HOTELS tab does the same (G06-P71); the request dialog in the same file handles all three states properly (:3868-3875).  
  *Fix:* Skeleton rows while loading, a designed empty state, and an explained error with 'Try again'.
- **G06-P71** · HOTELS · `lib/features/admin/admin_hotel_desk.dart:7880`  
  While loading, and if the read fails, the tab shows 'No hotels published yet.' — the same words as a genuinely empty directory.  
  *Fix:* Skeleton, designed empty state, explained error.
- **G09-P3** · DOCUMENTS · `lib/features/admin/booking_documents_panel.dart:43`  
  While the document list is still loading (or if it failed), every required document shows the red 'missing' icon with an 'Upload' button and the header shows e.g. '4 MISSING' — staff may upload a passport that is already on file.  
  *Fix:* Show a skeleton checklist until the documents stream has a value, and on error show an explained message instead of the 'missing' list.
- **G10-P27** · File Costing · `lib/features/admin/admin_finance.dart:2346`  
  File Costing has no loading or error state. While the files load, and for ever if the read fails, the page shows the explainer 'File costing: one file per booking ...' and 'Sell Rs 0 · Cost Rs 0 · Margin Rs 0', which looks like there are no files.  
  *Fix:* Wrap the list in the shared skeleton/error state, as the other finance lists already do for the ledger stream.
- **G13-P11** · Services & Rates · `lib/features/admin/admin_services_cms.dart:33`  
  Categories, services and rates are read as '.value ?? []' (Riverpod 3 returns null on error). While loading, and when the read fails, the Categories column says 'Nothing yet — add one.' and the header shows 'Import website content' (line 79), so a slow or failed read looks like an empty price list and invites duplicate entries. A load error is never shown. (The seed itself checks the server and writes nothing when categories exist, so pressing it is harmless.)  
  *Fix:* Use the shared AsyncSection pattern: skeleton while loading, plain error with Try again, and only then the empty state.
- **G13-P23** · Hero (tab) — Homepage hero text · `lib/features/admin/admin_content_cms.dart:1069`  
  Hero, Contact & Footer, Pricing and AI Bot show empty fields while the settings load, with no indicator. If staff start typing, the arriving values overwrite what they typed; if the read fails the fields stay blank and pressing Save writes blanks over the live text ('Leave a field empty to use the built-in default').  
  *Fix:* Skeleton until loaded, error with Try again, Save disabled until the current values are in.
- **G14-P22** · Bank Transfer Details · `lib/features/admin/admin_settings.dart:172`  
  The bank fields show empty until settings/payment arrives, with no loading indicator. Pressing 'Save payment details' before then writes empty strings over the real bank name, title and IBAN.  
  *Fix:* Disable the form behind a skeleton until the current values load.
- **G14-P55** · WhatsApp & Push Notifications · `lib/features/admin/admin_settings.dart:505`  
  'WhatsApp & Push Notifications' has no loading state: until settings/notifications arrives (or forever, if the stream fails or the document is missing) the switches show their defaults (all on), the 'CEO WhatsApp number (always notified)' field is empty and no event is muted. Pressing 'Save notification settings' then writes ceoWhatsApp '' and mutedTypes [] over the real values (admin_settings.dart:689-695), so CEO alerts stop and the owner's mute choices are lost. Same class as G14-P22.  
  *Fix:* Skeleton until the document loads, Save disabled until then; on a failed load, an error with Retry instead of default values.

### major · empty-state (9)

- **G04-P13** · Quotations · `lib/features/admin/quotation/admin_quotation_list.dart:512`  
  When a filter (or a tapped KPI card) hides every row, the table says 'No quotations — Quotations you prepare will appear here.', the same words as a brand-new account. Nothing says a filter is on and there is no 'Clear filters'.  
  *Fix:* Two empty states: first use ('No quotations yet' with a 'New quotation' button) and filtered ('Nothing matches these filters' with 'Clear filters').
- **G04-P42** · RATE CHANGE LOG · `lib/features/admin/quotation/admin_quotation_masters.dart:343`  
  The tab says 'Every master edit in the Admin workbook is logged here with who, what, and when' — and shows nothing, ever. No log is loaded; the tab is a description of a feature dressed as an empty state. An admin waits for entries that will never appear.  
  *Fix:* Remove the tab, or say 'The change log is kept in the rates workbook; it is not shown here.'
- **G05-P15** · REQUESTS (tab) · `lib/features/admin/admin_hotel_desk.dart:2469`  
  Whenever the status chip, desk chip or the desk search hides every row, staff see only the plain text 'No requests here yet.' The same sentence is used when the desk truly has no requests. There is no 'clear filters' action; the table's own designed empty state (with 'Clear the search') is never reached for these cases.  
  *Fix:* Three designed empty states: no requests at all (with 'New request'), filters hide everything (name the active filters, 'Clear filters'), search hides everything ('Clear search').
- **G06-P85** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5687`  
  The list is narrowed by the desk chip in the page header (:5615-5620). When no supplier serves the chosen desk — for example 'Visas' when every vendor is tagged for other services — the tab shows 'No vendors yet — add your first supplier.' and hides 'Excel' and 'PDF' (:5645), although the supplier book is full. Nothing on the tab says a desk filter is applied. With a desk chosen, the exports also hold only that desk's suppliers without saying so (:5650, :5660).  
  *Fix:* Two different states: 'No suppliers serve {desk} yet' with 'Show all suppliers' and 'Add vendor', versus the first-use empty state. Show the active filter on the tab and name it in the export.
- **G08-P21** · Bookings table (search 'Booking, customer, PNR, invoice…', Columns, Export) · `lib/features/admin/admin_booking_crm.dart:370`  
  When filters hide everything the table says 'Nothing here' / 'No booking matches this view.' It does not say which of the five filters is responsible and there is no way to clear them in one go.  
  *Fix:* Name the active filters in the empty state and add a 'Clear filters' button; offer 'Add booking' when there are no bookings at all.
- **G10-P16** · Vouchers · `lib/features/admin/admin_finance.dart:600`  
  This text appears whenever the filtered list is empty: when a type, date range or search hides every voucher, the register still claims there are no vouchers, and it tells users without 'post' permission to press a button they do not have.  
  *Fix:* Separate 'no vouchers yet' (with the New voucher button for those allowed) from 'nothing matches these filters' (with 'Clear filters').
- **G13-P12** · Packages & Services · `lib/features/admin/admin_packages.dart:152`  
  The empty state is driven by the FILTERED list (line 147). Searching for a word with no match, or picking a Type with nothing in it, tells staff there are no packages at all and offers 'Import website content'.  
  *Fix:* Two empty states: first use ('No packages yet' + New package) and no results ('No packages match' + Clear filters).
- **G13-P13** · Group Tickets · `lib/features/admin/admin_group_tickets.dart:183`  
  Same as packages: a search or Type/Status filter with no match shows 'No group tickets yet' and 'Add first group' while the KPI strip above shows groups exist.  
  *Fix:* Separate filtered-empty state with 'Clear filters'.
- **G14-P4** · User Management · `lib/features/admin/admin_staff.dart:179`  
  Typing a search that matches nobody shows 'No users yet' and 'Create accounts for every staff member — each with a department, role and its own permission set.', as if the staff list were empty. (A Department Admin always sees at least their own row, so for them it only happens on a search.)  
  *Fix:* Separate 'No staff match "<search>"' (with a Clear search button) from the true first-run empty state.

### major · perceived-performance (5)

- **G03-P21** · Document (drop-down in the action bar, tooltip 'Document actions') · `lib/features/admin/quotation/admin_quotation_builder.dart:921`  
  Preview, print and download (quotation and voucher) load settings and fonts and build the PDF with no busy sign and no disabled state. The click appears dead for some seconds; staff click again and get two tabs or two print dialogs. Only a failure speaks: 'Could not build the PDF on this device. Try again.'  
  *Fix:* Busy state on the trigger ('Building PDF…') and block a second start.
- **G06-P20** · Ask the vendor to book / Tell the vendor to issue · `lib/features/admin/admin_hotel_desk.dart:4452`  
  After confirming, the only sign of work is a snackbar ('Telling the vendor to issue…') behind the dialog, and it leaves after 20 seconds although the call may wait up to 90 (lib/data/admin_api.dart:75-76) — for the rest of that time nothing on screen says anything is happening. 'Need booking' and 'Payment received' stay enabled, so an agent who sees nothing happen can open the dialog and send the supplier the same instruction again. The same is true of 'Approve' ('Approving…', :5139-5141).  
  *Fix:* Put the pressed button into a busy state and block a second send until the first has answered.
- **G11-P33** · Import Visa Entries (bulk) · `lib/features/admin/finance_statement.dart:572`  
  A large import runs two network calls per row with no progress indicator; the screen looks idle for a long time and staff may start the import again.  
  *Fix:* Show a progress bar ('Posting 120 of 400') and disable the import button while it runs.
- **G13-P5** · New Package / Service (edit: Edit "<title>") · `lib/features/admin/admin_packages.dart:764`  
  Save has no busy state and stays enabled during the write. On a slow connection a second tap on a NEW package writes a second document (savePackage uses col.doc() each time, admin_providers.dart:666), so the website shows the package twice. The group ticket editor's 'Save group ticket' (admin_group_tickets.dart:889) and the content form dialogs have the same gap.  
  *Fix:* Disable the primary button and show 'Saving…' until the write resolves, in the shared form footer.
- **G14-P42** · Column mapping — <name> · `lib/features/admin/admin_sheets.dart:627`  
  Clicking the 'Column mapping' icon reads the sheet's header row through the Gateway (and up to two fallbacks) before any dialog appears. Nothing shows meanwhile, so staff click again or assume it is broken. If the read fails but old headers exist, the dialog opens on stale headers without saying so.  
  *Fix:* Open the dialog at once with a loading state, and show a notice when it falls back to saved headers.

### major · accessibility-contrast (4)

- **G01-P34** · Top bar (back / forward, group › section title, date, bell, dark mode, View web… · `lib/features/admin/widgets/admin_topbar.dart:363`  
  The shell sets many texts well below a readable size. Hand-set: the role under the name in the top bar 8px, the bell count 8.5px, the role in the rail card 9px, alert details 10.5px, sign-in field labels 10.5px capitals. Through AppType.labelSmall, which is 9px (lib/core/design/typography.dart:146-148): the group word in the top bar (admin_topbar.dart:128), the date pill (:156), the email in the account menu (:306) and the word 'Collapse' at the foot of the rail (admin_sidebar.dart:424).  
  *Fix:* A type scale with a 12px floor for anything staff need to read, including labelSmall.
- **G02-P4** · KPI card (DashboardKpiCard) · `lib/features/admin/dashboard/dashboard_kpi_card.dart:33`  
  With the top bar's 'Switch to dark' on, KPI cards and dashboard panels stay white (fixed AppColors.surface, also dashboard_panel.dart:28) while their text follows the dark palette (AppType.price()/h3()/bodySmall() resolve to cc.textPrimary #E8EFF7 and cc.textSecondary #B4C6DA): the big numbers, follow-up names and row figures become near-white on white. Read from code; no dark golden exists.  
  *Fix:* Dashboard components take surface, border and text from one theme-aware token set, pinned by a dark-mode golden.
- **G05-P11** · KPI strip (TODAY, AWAITING VENDORS, QUOTES IN, AVAILABLE, NOT AVAILABLE, UNDER … · `lib/features/admin/admin_hotel_desk.dart:2761`  
  KPI labels are 9px capitals in the tertiary grey; status pills are 8.5px capitals (line 3838) and the supplier / customer state pills 9.5px (line 2950). These are the words staff scan all day and they are below a readable size. A long status such as 'WAITING FOR VENDOR RESPONSE' at 8.5px also has to fit a 118px column (line 2843).  
  *Fix:* Minimum 11-12px for labels and pills, sentence case, from the shared type scale; widen or wrap the status column.
- **G07-P81** · Notification events · `lib/features/admin/admin_notify_matrix.dart:240`  
  The channel names are repeated above every tick box at 9.5px in the lightest grey, and the 'who is told' line is 10.5px, instead of one readable header row.  
  *Fix:* A sticky header row at normal text size; nothing below 12px.

## Minor (376)


### minor · label-jargon (71)

- **G01-P17** · Sign in · `lib/features/admin/admin_screen.dart:208`  
  If email sign-in is disabled, staff at the login box are told to go to 'Firebase Console › Authentication › Sign-in method › Email/Password', an instruction for a developer.  
  *Fix:* Tell staff 'Sign-in is switched off. Contact the CEO office.' and keep the technical hint in the logs.
- **G01-P21** · Connecting to the backend… / Could not reach the backend · `lib/features/admin/admin_screen.dart:119`  
  'Backend' is an engineer's word. Staff see 'Connecting to the backend…', then 'Could not reach the backend', and in a mis-built copy 'This build has no backend configured.'  
  *Fix:* Say 'Connecting…' and 'Cannot connect right now. Check your internet and try again.'
- **G01-P45** · Notification events · `lib/features/admin/admin_notify_matrix.dart:151`  
  The owner's notification dialog speaks in system words: the button that opens it is 'Event & channel matrix' (admin_settings.dart:577) while the dialog is titled 'Notification events'; the footer says 'N event(s) overridden … follows the built-in default'; the priority list shows the raw lower-case words 'urgent', 'high', 'normal', 'low'; the warning says WhatsApp or Push is switched off 'in the settings card above' although the card is behind the dialog. The close cross has no tooltip and discards unsaved changes without asking, and nothing shows while the saved settings are still loading (t…  
  *Fix:* One name for the button and the dialog ('Notification rules'), 'N changed from standard', capitalised priority names, 'Discard changes?' on close.
- **G02-P3** · Greeting banner ('Good morning, <first name>') · `lib/features/admin/admin_dashboard_home.dart:287`  
  'Sync' suggests it refreshes or publishes the website. It actually imports built-in sample content into empty lists, and answers 'Website content is already in the backend.' — 'backend' means nothing to a travel agent. It is the first button on the owner's home screen, ahead of anything done daily. Severity corrected from major: only the owner logins see it, and what the click can do is recorded as G02-P2; this entry is the wording.  
  *Fix:* Rename 'Load starter content', explain in one line what it does, answer in plain words ('Nothing to import — your lists already have content').
- **G02-P19** · Greeting banner ('Good morning, <first name>') · `lib/features/admin/admin_dashboard_home.dart:200`  
  Every super-admin login is badged 'CEO · SUPER ADMIN'. The built-in names are 'CEO' for the main owner email and 'Super Admin' for the other (admin_providers.dart:58-60), so the greetings read 'Good morning, CEO' and 'Good morning, Super'. The slogan paragraph ('You have full authority across the entire portal…') and the 34px greeting fill the top of the screen before any number.  
  *Fix:* A compact header line with the real name and role; drop the slogan.
- **G02-P46** · Greeting banner ('Good morning, <first name>') · `lib/features/admin/admin_dashboard_home.dart:124`  
  From 9 pm to 5 am the banner greets staff with 'Good night, <name>' (:123-131). In English that is a goodbye, not a hello; someone starting an early shift or working late is told good night on arrival.  
  *Fix:* 'Good evening' from 5 pm onward, or no time-of-day greeting in the compact header.
- **G03-P15** · Type & customer (step 1) · `lib/features/admin/quotation/admin_quotation_builder.dart:1360`  
  Type chips read 'Umrah Full Package (UMR)', 'Transport+Ziyarat (TRN)'. The client-type chips are just 'B2C' and 'B2B' with no label above them (the popup spelled them out as 'Direct customer' and 'Travel agent'). The section is headed 'Header'. The review card labels traveller counts 'Pax' as '2A / 1C / 0I' (2583).  
  *Fix:* Plain names without codes; 'Client type: Direct customer / Travel agent'; 'Travellers: 2 adults, 1 child'.
- **G03-P16** · Price summary (step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2213`  
  'ROE', 'GROSS TOTAL (SAR)', 'NET (SAR)', 'SAR in PKR', 'PKR items' and the discount type 'Round To Total' are finance shorthand in mixed capitals; a new sales agent cannot tell which figure the customer pays without reading the navy band.  
  *Fix:* 'Exchange rate', 'Total before discount', 'Customer pays'; keep the existing one-line help under the discount box and show it for 'Round To Total' before the type is picked, not only after.
- **G03-P17** · Readiness check (checklist card on the last step) · `lib/features/admin/quotation/document/document_wiring.dart:152`  
  The checklist and the orange line under the buttons use these labels: 'To save, still needed: Adults/Children/Infants pax, At least one priced line.' One row, 'Client type B2C', is not a task at all and is always ticked for direct customers; for agents it reads 'Agent / Agency + Agent Code (B2B)'.  
  *Fix:* Checklist wording as actions ('Add at least one traveller', 'Add a line with a price'); drop the always-true row. Display wording only, the five checks stay.
- **G03-P41** · Quotations (tabs: QUOTATIONS / BOOKINGS & VOUCHERS / MASTERS) · `lib/features/admin/widgets/admin_quotation_button.dart:54`  
  The three tabs are in capitals; the first repeats the sidebar name ('QUOTATIONS' under 'Quotations') and the third, 'MASTERS', does not say it holds hotel, visa and transport rates. On a phone three fixed tabs leave about 130 pixels each and 'BOOKINGS & VOUCHERS' is cut.  
  *Fix:* 'Quotations', 'Bookings and vouchers', 'Saved rates' in sentence case, scrollable on phone.
- **G03-P49** · Flights / Tours / Other (step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2159`  
  The add button on the Flights / Tours / Other step reads 'Add service from catalog'. It does not open a catalogue: it adds an empty line card, exactly like 'Add hotel line' and 'Add transport / ziyarat line' on the other steps. Staff expect a list to pick from and get a blank form.  
  *Fix:* 'Add service line', the same pattern as the other steps; the picker stays inside the card.
- **G04-P16** · Quotations · `lib/features/admin/quotation/admin_quotation_list.dart:402`  
  The subtitle reads 'All quotations — ADMIN view' or 'Your quotations — STAFF view': role names in capitals from the old spreadsheet system, not something staff call themselves.  
  *Fix:* 'All quotations' for admins, 'Your quotations' for everyone else.
- **G04-P19** · Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp,… · `lib/features/admin/quotation/admin_quotation_list.dart:343`  
  The refusal is honest but speaks of 'the Sheets system' and 'its lines'; and the advice to open it leads to a builder that warns saving would replace the stored quotation.  
  *Fix:* 'This quotation was made in Google Sheets, so it cannot be copied here.' and disable Duplicate on such rows with that reason.
- **G04-P35** · VOUCHERS · `lib/features/admin/quotation/admin_quotation_bookings.dart:587`  
  The choices read FULL, HOTEL, TRANSPORT, ZIYARAT, VISA, FLIGHT, TOUR in capitals under the heading 'Voucher scope'. 'Scope' and 'FULL' are system words; a new agent does not know FULL means every service on the booking. (The capital words are also the values sent to the server, lib/features/admin/quotation/quotation_adapter.dart:1610, so only the display text may change.)  
  *Fix:* Heading 'What should the voucher cover?' with 'Everything', 'Hotel only', … as display text mapped to the same server values.
- **G04-P38** · Issued this session · `lib/features/admin/quotation/admin_quotation_bookings.dart:668`  
  Staff are told the console 'needs a read action that does not exist yet' — a note to developers printed on the screen.  
  *Fix:* 'Vouchers you issue today are listed here. Older vouchers are not shown in the console yet.'
- **G04-P47** · QUOTATION TYPES · `lib/features/admin/quotation/admin_quotation_masters.dart:302`  
  A sentence for programmers ('DATA', 'not new code') heads the list, and each type is followed by 'Sections: Hotel · Visa · …' with a three-letter code in brackets and no explanation that the code is the number prefix.  
  *Fix:* 'The kinds of quotation you can make, the prefix each number starts with, and the sections each one includes.'
- **G05-P18** · Quick view (request peek) · `lib/features/admin/admin_hotel_desk.dart:2724`  
  Quick view, the hidden 'Service' column (line 2852), the export and the send dialog show the stored service code ('groupTicket', 'groundHandling') instead of the service's name.  
  *Fix:* Show ServiceCategory.label everywhere a person reads it.
- **G05-P24** · Central Leads register · `lib/features/admin/admin_hotel_desk.dart:985`  
  Result messages use engineering words: 'The register is idempotent on the request number.', 'That row already exists (the register is idempotent).' (line 1016), 'The Gateway refused it: ...' (line 994).  
  *Fix:* Plain wording: 'That request is already in the sheet - nothing was added twice.' / 'Google Sheets did not accept the test row: <reason>'.
- **G06-P28** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:5341`  
  The badges speak the system's language: 'AI EXTRACTED', 'EXTRACT FAILED', 'AI OFF', 'MEDIA REMOVED', 'PROCESSING', and on the attachment 'not filed yet' and 'Remove this media from the quote'; the facts line ends 'synced {time}'.  
  *Fix:* Use plain words: 'Details read', 'Checked by staff', 'Please check', 'Could not read', 'Reading…', 'Attachment removed', 'Saving a copy…', 'Received {time}'.
- **G06-P33** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:5077`  
  'Revise' suggests the agent will edit the quote. It actually asks the supplier for a new price, as its dialog title says ('Ask {vendor} to re-quote').  
  *Fix:* Label it 'Ask for new price'.
- **G06-P40** · {n} supplier(s) still in the old list · `lib/features/admin/admin_hotel_desk.dart:5566`  
  The banner explains itself with database collection names — 'Suppliers moved from "hotelVendors" to "vendors"' — and a failure reads 'Could not migrate: ' plus raw exception text (:5537). The heading and the button are in plain words and the banner only appears while un-moved suppliers exist, so staff can still act on it.  
  *Fix:* Say 'Some suppliers from the old supplier list are not shown here yet' and 'Add them to this list'.
- **G06-P54** · {vendor name} (vendor details) · `lib/features/admin/admin_hotel_desk.dart:6102`  
  'Services' lists the stored keys ('flight, groupTicket') instead of the names used on the chips ('Air tickets', 'Group tickets'). The export's 'Services' column does the same (:5825).  
  *Fix:* Show service names.
- **G06-P64** · Add vendor / Edit vendor — {name} · `lib/features/admin/admin_hotel_desk.dart:6517`  
  Every vendor save is written to the activity log as 'Hotel vendor {name}', including air-ticket, visa and transport suppliers.  
  *Fix:* Log as 'Vendor {name}'.
- **G07-P17** · Services registry · `lib/features/admin/vendor_pipeline_dialogs.dart:106`  
  The intro and labels are written in system terms: 'no fan-out', 'HOLDS the request', 'Reply-by SLA (h)', 'Vendor-facing note for this tab'.  
  *Fix:* Plain wording: 'Off = requests for this service are not sent to suppliers', 'Suppliers should reply within (hours)', 'Note shown to suppliers'.
- **G07-P38** · Vendor notification pipelines · `lib/features/admin/vendor_pipeline_dialogs.dart:936`  
  Row summaries read 'templates: new + reminder', 'no template — free-form fallback', 'sheet OFF · WhatsApp OFF'; switches are named 'Vendor WhatsApp (master)' and 'Quotation-received ping'.  
  *Fix:* Plain status text: 'Approved WhatsApp template: yes / no (plain text will be used)'.
- **G07-P44** · Procurement settings (tab 'What the words mean') · `lib/features/admin/procurement_settings.dart:120`  
  Several definitions are quips rather than instructions: 'It has left the building.', 'The ball is with them.', 'It exists. Ticket or voucher issued.' They do not say what staff should do next.  
  *Fix:* One plain sentence each: what it means and what to do.
- **G07-P45** · Procurement settings (tab 'Where things live') · `lib/features/admin/procurement_settings.dart:154`  
  The bullets use 'fans out', 'The reply-by SLA', 'The Sheet Gateway URL and shared token', 'Arm the fast fallback reminder'.  
  *Fix:* Rewrite in the desk's own words.
- **G07-P57** · Delete this template? · `lib/features/admin/admin_wa_vendor_templates.dart:868`  
  The confirmation names the template by internal keys, for example '"flight · newRequest"', or '" · newRequest"' for an all-services template, while the row calls it 'Air Tickets · New request'. It then advises 'Consider disabling it instead', although a disabled template blocks sending altogether (line 425).  
  *Fix:* Name it as the row does and explain the difference between deleting and switching off.
- **G07-P71** · Reset all templates? · `lib/features/admin/admin_whatsapp_templates.dart:118`  
  The confirmation says 'Your edits are lost when you save afterwards. This cannot be undone.' Two sentences that contradict each other: nothing is lost until Save is pressed.  
  *Fix:* 'All 20 messages go back to the standard wording. Nothing is saved until you press Save.'
- **G07-P78** · Twilio / WhatsApp Setup · `lib/features/admin/admin_twilio.dart:334`  
  The setup guide addresses a developer ('the Firebase project must be on the Blaze plan', 'It deploys automatically with the next code push') and stays on the page permanently, below the form, even when everything is configured.  
  *Fix:* Collapse it behind 'How to set this up' and keep only the steps the owner performs.
- **G07-P84** · Notification events · `lib/features/admin/admin_notify_matrix.dart:222`  
  The priority dropdown shows lower-case internal values 'urgent', 'high', 'normal', 'low' with no column heading and no hint of what priority changes.  
  *Fix:* A 'Priority' column with capitalised options and a one-line explanation.
- **G08-P15** · Bookings table (search 'Booking, customer, PNR, invoice…', Columns, Export) · `lib/features/admin/admin_booking_crm.dart:529`  
  The first column is headed 'In' and holds a bare number, a dash, or the word 'gone'. A new agent has to guess it means days until travel.  
  *Fix:* Head it 'Travels in' and show '3 days', 'Today', 'Travelled' or 'No date'.
- **G08-P35** · MONEY · `lib/features/admin/booking_detail.dart:284`  
  MONEY can read 'Invoice MF-INV-… is not in the loaded window — open Invoices to see it.' or 'the operator's estimate from the services'. 'Loaded window' and 'operator' are developer words, and there is no link to the invoice.  
  *Fix:* Say 'This invoice is older than the ones loaded here' with an 'Open invoice' link, and 'estimated from the service prices'.
- **G08-P45** · Task menu 'Change state' (Pending, Blocked, Completed, Not required) · `lib/features/admin/booking_detail.dart:685`  
  The task menu is an unlabelled three-dots button whose tooltip is 'Change state'. 'Blocked' asks for no reason and shows only the word 'blocked' under the task. Ticking the checkbox of a task that was marked 'Not required' turns it into Completed and drops the recorded reason without a word.  
  *Fix:* A labelled status menu ('Mark blocked…', 'Mark not required…', 'Reopen') that asks why for Blocked as it does for Not required.
- **G08-P46** · CUSTOMER & LINKS · `lib/features/admin/booking_detail.dart:452`  
  'From lead' / 'From website booking', 'Request', 'Quotation' and 'Invoice' show raw ids and numbers as plain text (the lead row is a database id). None of them opens the record it names.  
  *Fix:* Show linked records as named links ('Lead: Ahmed Khan — open', 'Quotation MFLY-… — open').
- **G08-P63** · Add booking · `lib/features/admin/booking_quick_add.dart:368`  
  Small wording slips staff read every day. Add booking opens, for the default service, on the line 'Saving this creates the booking, its checklist and its deadlines — everything a air ticket needs chasing.' The service dialog is titled 'Edit umrah package' / 'Edit air ticket' in lower case (booking_detail.dart:871). The second tile and the View choice read just 'TOMORROW' / 'View: Tomorrow' beside 'DEPARTING TODAY' (admin_booking_crm.dart:42).  
  *Fix:* Plain sentences that do not splice a lower-cased label ('Saving creates the booking with its checklist and deadlines.'), 'Edit service: Umrah package', and 'Departing tomorrow'.
- **G09-P18** · Required document row (e.g. 'Passport copy' / 'Passport copy (optional)') · `lib/features/admin/booking_documents_panel.dart:143`  
  The uploader is shown as a raw email address in grey 11px text, with no upload date.  
  *Fix:* Show the staff member's name and the upload date ('Ayesha · 2 Dec').
- **G09-P29** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports_panel.dart:234`  
  The button says 'Excel / CSV' but always downloads an .xlsx file; staff looking for a CSV will not find one.  
  *Fix:* Label it 'Excel'.
- **G09-P32** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports_panel.dart:203`  
  The period filter reads 'Booked: Booked this month' (the shared dropdown prefixes the label to each option).  
  *Fix:* Label the filter 'Period' or drop 'Booked' from the option labels.
- **G09-P33** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports.dart:401`  
  Columns 'Days', 'Ready', 'Open work', 'Request' and values 'yes'/'no', raw emails in 'Assigned' and unformatted rupee figures need explaining to a new agent.  
  *Fix:* Use 'Days to travel', 'Travel-ready', 'Open tasks', 'Request no.'; show names and formatted PKR in the preview (export columns may keep raw numbers).
- **G09-P38** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports.dart:243`  
  The margin report's description says the invoice TOTAL is the selling figure, but the code uses revenue net of tax (invoiceSellingTotals, :654-656). An accountant who checks a row against the invoice finds Selling lower by the tax and no explanation.  
  *Fix:* Say 'the invoice amount before tax' in the description (and the profit-by blurbs), or show a 'Tax' column. Wording only; the figure stays.
- **G09-P40** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports.dart:410`  
  A Hajj component uses the Umrah spec (kBookingSpecs 'hajj': kUmrahSpec, booking_spec.dart:578), so a Hajj booking reads 'Umrah package' in the reports' Service(s) column, the costing panel's PER SERVICE line, the document slot labels and the calendar titles ('Travel date — Umrah package').  
  *Fix:* Give hajj its own label ('Hajj package') while reusing the Umrah fields; a business decision on the spec, not a screen change.
- **G10-P36** · Voucher row · `lib/features/admin/admin_finance.dart:746`  
  Every row's second line reads like 'Dr Accounts Receivable / Cr Sales — Umrah'; a voucher with no party or description is titled '<debit> ‹ <credit>' (736). Sales and operations staff who look up a payment do not read Dr/Cr.  
  *Fix:* Lead with the party, purpose and amount; show the account pair as 'From <credit> to <debit>' in a detail view.
- **G10-P37** · Customers · `lib/features/admin/admin_finance.dart:1557`  
  The import tooltip lists column names in code form ('cnic', 'openingPkr'), the error message lists a different set ('name, phone, note, openingPkr', 1724), and the result says e.g. '12 posted, 3 already imported (skipped)' for customers who are not postings.  
  *Fix:* Offer a downloadable template with plain headings and report 'Added 12 customers, skipped 3 already on file'.
- **G10-P40** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:1207`  
  'Billed in' with the helper '... what the supplier actually invoiced' appears on every voucher type, including a customer 'Sale Invoice', a 'Transfer' between own accounts and a 'Journal', where no supplier is involved.  
  *Fix:* Show the currency fields only on Vendor Bill and Vendor Payment (or word the helper per type).
- **G10-P46** · New Booking File / File <file no> · `lib/features/admin/admin_finance.dart:2583`  
  The file form abbreviates 'Dept', its title says 'New Booking File' while the button says 'New File', and imported files get a cost line called 'Backend cost (Service Costing)' (2227).  
  *Fix:* Use 'Department', one name for the object ('Booking file'), and 'Package cost (from Service Costing)'.
- **G10-P55** · Customers · `lib/features/admin/admin_finance.dart:1700`  
  The Customers/Vendors Excel and PDF exports use code-style lower-case headings ('name', 'phone', 'cnic', 'openingPkr', 'balance'), print the balance as a bare number ('125000', not 'Rs 125,000'), and ignore the search box: they always export every enabled party of the type (1697-1698), not the filtered list on screen.  
  *Fix:* Plain headings ('Opening balance (PKR)', 'Balance (PKR)') and formatted figures in the PDF; export what is filtered; offer the import-compatible column names as a separate 'Download import template'.
- **G11-P20** · Invoices & Receipts · `lib/features/admin/admin_invoices.dart:241`  
  The Status filter lists raw lowercase codes: 'unpaid', 'partial', 'paid', 'cancelled', while the table pills show 'UNPAID', 'PARTIAL'.  
  *Fix:* Show 'Unpaid', 'Part paid', 'Paid', 'Cancelled' everywhere.
- **G11-P21** · Invoices & Receipts · `lib/features/admin/admin_invoices.dart:249`  
  The Party filter offers 'B2C — Customers' and 'B2B — Agents'; the business is B2C only and staff do not use these terms.  
  *Fix:* Hide the filter unless historical agent documents exist, and label it 'Customer / Travel agent (old)'.
- **G11-P23** · New B2C Invoice / Edit <number> · `lib/features/admin/admin_invoices.dart:1111`  
  'Margin / charges' on a customer invoice is internal language; agents are unsure whether it is shown to the customer.  
  *Fix:* Rename to 'Service charges' with a hint saying it is added to the customer's total.
- **G11-P36** · Account Statements · `lib/features/admin/finance_statement.dart:293`  
  A 'B2B Agents' segment sits next to 'Customers' in a B2C-only business; new staff wonder whether they should use it.  
  *Fix:* Move historical agent statements behind a 'Show old agent accounts' option.
- **G11-P39** · Compound Journal Entry · `lib/features/admin/admin_journal.dart:207`  
  The page subtitle explains the internal 'Journal Clearing account' mechanism, which means nothing to most staff.  
  *Fix:* Say 'Posts only when total debits equal total credits.' and move the technical note to help.
- **G11-P44** · Finance Users & Permissions · `lib/features/admin/admin_finance_saas.dart:1303`  
  The help text says 'Accounts Department' and '/admin'; the dropdown says 'Accounts & Finance staff member'; the sidebar has no section called 'Staff' (it is 'User Management').  
  *Fix:* Use the department's real name and link to User Management.
- **G11-P46** · Add Finance User / <email> · `lib/features/admin/admin_finance_saas.dart:1373`  
  The Role list offers 'Finance Manager' and 'Accounts Admin', which grant exactly the same full authority; staff ask what the difference is.  
  *Fix:* Describe each role's rights under its name, or merge the two presets (business decision).
- **G11-P50** · Tax posting repair · `lib/features/admin/admin_finance_saas.dart:1225`  
  The repair preview lists departments by internal code ('umrah', 'visas', 'ticketing').  
  *Fix:* Show the department's display name.
- **G11-P52** · Posting Center · `lib/features/admin/admin_finance_saas.dart:65`  
  An accountant without the posting permission opening Posting Center is told 'Accounts Admin only', not that they lack posting rights.  
  *Fix:* Name the missing permission in the no-access state.
- **G12-P24** · Leads table (with quick-view peek) · `lib/features/admin/admin_leads.dart:115`  
  Lower-case raw values reach the screen: the 'due' pill, the Type column printing l.kind.name ('inquiry'/'booking', line 182), the detail header pill 'booking'/'inquiry' (line 1086), and the Payment filter options 'pending'/'received' (line 747).  
  *Fix:* Proper labels: 'Overdue', 'Inquiry', 'Booking', 'Pending', 'Received'.
- **G12-P25** · Marketing Pages · `lib/features/admin/admin_marketing.dart:143`  
  Filter chips show the raw lower-case status keys ('all', 'live', 'draft', 'published', 'paused', 'archived'), and 'published' and 'live' overlap without explanation.  
  *Fix:* Capitalised chips with counts: All, Live now, Scheduled, Draft, Paused, Archived.
- **G12-P34** · Import Leads · `lib/features/admin/admin_leads.dart:327`  
  The button says 'Import Excel' but the dialog asks for 'an Excel-compatible CSV file' and the picker accepts only .csv/.txt (csv_import.dart:52). An agent with an .xlsx file is stuck, and the file the 'Excel' export button produces (.xlsx) cannot be imported back.  
  *Fix:* 'Import from CSV' (or accept .xlsx).
- **G12-P37** · Question row (Question, Example answer, field key, Required, move up/down, remo… · `lib/features/admin/campaign_form_panel.dart:275`  
  Each question shows its internal key (e.g. 'makkahNights', 'roomType') in the middle of the row with only a tooltip to explain it.  
  *Fix:* Move it to a small 'Supplier column' caption or hide it behind an info icon.
- **G12-P48** · Assign selection to department · `lib/features/admin/admin_leads.dart:540`  
  After 'Assign department' the message prints the internal department id: 'N leads moved to visas.', 'moved to groupTickets.', 'moved to digitalMarketing.' (ids from cms_models.dart:5-21).  
  *Fix:* Use the department label ('Visa Department').
- **G12-P58** · The questions this page asks · `lib/features/admin/campaign_form_panel.dart:131`  
  When the campaign type has no form, marketing staff read 'Adding one is an entry in kMarketingForms — in code…'.  
  *Fix:* 'This service has no form yet — ask the web team to add one.'
- **G12-P60** · Campaign routing · `lib/features/admin/campaign_routing_panel.dart:264`  
  Each supplier in 'Vendors for this campaign' is described by raw service keys ('flight, groupTicket') plus 'INACTIVE' and 'no sheet'.  
  *Fix:* Service names in words, and 'No quote sheet yet' as a warning chip.
- **G13-P15** · Packages & Services · `lib/features/admin/admin_packages.dart:290`  
  'backend' appears in the empty state ('No packages in the backend yet'), the delete confirm and the group ticket delete confirm ('will be removed from the backend and the website', admin_group_tickets.dart:307). Travel agents do not know what the backend is.  
  *Fix:* Say 'deleted for good and removed from the website'.
- **G13-P16** · Group Tickets · `lib/features/admin/admin_group_tickets.dart:105`  
  Toolbars show 'Import Excel', 'Excel' and 'PDF' side by side (also Packages lines 107-118 and Services lines 70-77). 'Excel' and 'PDF' do not say they download a file, and 'Import Excel' does not accept Excel files (see G13-P1).  
  *Fix:* One 'Import' and one 'Export' menu with items 'Download as Excel' and 'Download as PDF'.
- **G13-P47** · Visas · `lib/features/admin/admin_visas.dart:43`  
  The Visas page has no title, only a grey sentence that quotes '"Visa is charged as per number of days" — manage the day tiers per visa.' There is no search, and built-in visas and customised ones look identical.  
  *Fix:* Page title 'Visas', a one-line help text, search, and a 'Customised' badge.
- **G14-P13** · Create User / Edit <email> · `lib/features/admin/admin_staff.dart:627`  
  Under the WhatsApp switch staff read: 'Needs a deliverable mobile number above. A verified flag with no number tells every report this person is reachable when nobody can reach them.' — developer reasoning, not an instruction.  
  *Fix:* Short helper: 'Enter a valid mobile number first.'
- **G14-P27** · WhatsApp & Push Notifications · `lib/features/admin/admin_settings.dart:526`  
  The notifications card opens with 'the outbox listener and its three-minute sweep', 'Twilio' and 'push' — terms the office cannot act on.  
  *Fix:* Plain intro: 'Choose how staff and the CEO are alerted about bookings and leads.'
- **G14-P34** · COMPANY MAILBOX (SMTP) · `lib/features/admin/admin_email_ai.dart:286`  
  Labels and status use technical terms: 'SMTP host', 'Port' with '465 = SSL', 'Save to secure vault', 'AI extraction ARMED', 'Anthropic API key (sk-ant-…)', 'Google Gateway — the Apps Script fallback', 'Legacy master-sheet webhook'.  
  *Fix:* Plain names ('Mailbox server', 'Email sending: company mailbox', 'Automatic ticket reading: On'), technical fields under 'Advanced'.
- **G14-P48** · Sheet connection row · `lib/features/admin/admin_sheets.dart:102`  
  When the server sync fails and the browser importer is used instead, the success toast includes '(browser fallback — API said: <raw exception>)'.  
  *Fix:* Toast the result plainly; log the fallback detail to System Logs.
- **G14-P49** · Connection OK / Connection test failed — <name> · `lib/features/admin/admin_sheets.dart:173`  
  The test result lists the mapping with internal field keys ('createdAt', 'phone', 'service') instead of the labels staff see in the mapping dialog.  
  *Fix:* Use the field labels from kSheetMappableFields.

### minor · consistency (51)

- **G01-P14** · Collapsed icon rail and 'Collapse' toggle · `lib/features/admin/admin_dashboard.dart:246`  
  Two sections share one icon ('Invoices & Receipts' and 'System Logs' both use the long receipt), and 'Vendors' uses the same shop-front icon as the 'View website' button. In the collapsed rail the only way to tell them apart is to hover each one.  
  *Fix:* One distinct icon per destination; keep the shop-front for one meaning only.
- **G01-P15** · Collapsed icon rail and 'Collapse' toggle · `lib/features/admin/admin_dashboard.dart:298`  
  The collapsed rail is forgotten on every page load, while the dark-mode choice next to it is remembered. A person who prefers the narrow rail collapses it again every morning.  
  *Fix:* Remember the rail width per browser the same way dark mode is remembered.
- **G01-P25** · Notifications · `lib/features/admin/admin_dashboard.dart:624`  
  Personal alert settings hide behind an unlabelled sliders icon inside the Notifications dialog; its tooltip says 'What I get notified about' but the dialog it opens is titled 'My notifications', and pressing it closes the list. It is not in the account menu, where people look for their own settings.  
  *Fix:* A labelled 'Notification settings' link in the panel and the same item in the account menu, opening a sheet with the same name.
- **G01-P31** · Signed-in person card (foot of the rail) · `lib/features/admin/widgets/admin_sidebar.dart:328`  
  On desktop the person's name and role appear twice, at the foot of the rail and in the top-bar chip, and the owner's role is written two ways: 'CEO · SUPER ADMIN' in the rail, 'CEO / SUPER ADMIN' in the top bar (admin_topbar.dart:360). The rail card is drawn as a bordered card like a control but is display only (deliberately, per the comment at admin_sidebar.dart:311-314).  
  *Fix:* One identity control, one spelling of each role.
- **G01-P33** · Top bar (back / forward, group › section title, date, bell, dark mode, View web… · `lib/features/admin/admin_dashboard.dart:267`  
  The console's own Back and Forward arrows sit one centimetre below the browser's, and they do different things: the console's move between sections, the browser's leaves the console. The trail stores row positions, so if an admin changes the person's permissions mid-session the same Back press can land on a different section.  
  *Fix:* With one address per section the browser buttons do this job and the two extra arrows can go.
- **G01-P35** · Sign in · `lib/features/admin/admin_screen.dart:335`  
  Dark mode applies only once the console frame is open. A person who works in dark mode gets a bright white sign-in, connecting and password screen first; the choice is also reset whenever the console is left (admin_dashboard.dart:329).  
  *Fix:* Read the saved brightness before the first console screen and apply it to the launch, sign-in and password pages too.
- **G02-P14** · Campaign & source performance · `lib/features/admin/admin_dashboard_home.dart:103`  
  The dashboard merges campaign and source into one list and files untagged leads as 'organic'; CRM Insights keeps two tables and calls the same leads '(no campaign)' / '(unknown)'. Staff appear by raw email and '(unassigned)' here, by name there. The dashboard ranks by lead count, Insights by money won. Same data, two answers.  
  *Fix:* Dashboard panels become top-5 summaries of the Insights tables: same bucket names, same ranking, 'View all' link.
- **G02-P15** · Leads Pulse · `lib/features/admin/admin_dashboard_home.dart:353`  
  One outcome has four names on one screen — 'Won this month', 'Converted (all)', '<n> won', '<n> converted' — and CRM Insights adds 'Converted' (card) next to 'Won' (column). Staff wonder whether won and converted are different things.  
  *Fix:* One word ('Won') everywhere.
- **G02-P28** · CRM Insights · `lib/features/admin/admin_crm_insights.dart:77`  
  The title is printed twice (top bar, which shows the section name — admin_dashboard.dart:543 — and the page header); System Logs does the same (admin_logs.dart:89). The cards are a different design from the dashboard's tiles for the same lead numbers. 'Pending' on a card means open leads while 'Payment pending' in the table means unpaid won deals. Headers say '(PKR)' where finance screens say 'Rs'.  
  *Fix:* One title, one KPI tile, one money unit, and 'Open leads' instead of 'Pending'.
- **G02-P38** · System Logs · `lib/features/admin/admin_logs.dart:31`  
  Times are 24-hour with seconds here, 24-hour without seconds on DELIVERY (admin_delivery.dart:168), and 12-hour am/pm on the Dashboard and CRM Insights (admin_dashboard_home.dart:22).  
  *Fix:* One date-time helper for the console.
- **G02-P42** · Supplier health · `lib/features/admin/admin_delivery.dart:195`  
  The same people are 'suppliers' in this tab's wording and 'Vendors' in the next tab and the sidebar. The pulls note points to 'Vendor pipeline › Pull every' while the control is labelled 'Pull frequency' (vendor_pipeline_dialogs.dart:453).  
  *Fix:* One word for them across the console; references use the real control names and link to them.
- **G03-P39** · Visas (step: Visa lines) · `lib/features/admin/quotation/admin_quotation_builder.dart:1796`  
  The visa step has three add buttons ('Add Adult line', 'Add Child line', 'Add Infant line') and the empty text 'No visa lines yet.'; the other steps have one button and differently worded empty texts ('No hotel lines yet — add the first below.', 'No transport lines yet.', 'No service lines yet.'). All empty states are a grey italic sentence.  
  *Fix:* One designed empty state and one add pattern for all line steps.
- **G03-P43** · Proforma theme and Document language (pickers on the last step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2600`  
  The note names a button that does not exist ('Export PDF'; the buttons say 'Download PDF') and calls the document a 'proforma' although every other label says 'quotation' or 'PDF'. The language note is five lines long.  
  *Fix:* 'Document style' with one line of help that uses the real button names.
- **G04-P25** · CONFIRMED BOOKINGS · `lib/features/admin/quotation/admin_quotation_bookings.dart:354`  
  The filled 'Issue voucher' button on a booking row does not issue anything: it switches to the VOUCHERS tab with the number filled in, where a second 'Issue voucher' button does the work. A filled button on every row again competes for attention.  
  *Fix:* Label the row action 'Create voucher…' (it opens the form) and keep 'Issue voucher' for the one button that issues.
- **G04-P26** · CONFIRMED BOOKINGS · `lib/features/admin/quotation/admin_quotation_bookings.dart:413`  
  Booking status is plain text here while the same statuses are coloured pills in the Quotations list (admin_quotation_list.dart:582).  
  *Fix:* Use the same status pill everywhere a quotation status is shown.
- **G04-P32** · Pick a confirmed quotation (voucher picker) · `lib/features/admin/quotation/admin_quotation_bookings.dart:748`  
  Each confirmed quotation appears twice in the picker: once as the quotation and once as its booking ('MFLY-BKG-… › MFLY-UMR-…'). Both fill the same number and both light up as selected, so the list looks twice as long as it is.  
  *Fix:* One line per booking showing booking number, quotation number and customer.
- **G04-P45** · HOTEL / VISA / TRANSPORT + ZIYARAT / SERVICE CATALOG (rate master tabs) · `lib/features/admin/quotation/admin_quotation_masters.dart:198`  
  The rate lists load behind a bare spinner while the quotations and bookings tables in the same module show a table skeleton.  
  *Fix:* Same table skeleton for all three.
- **G04-P50** · Stored-PDF actions (Preview PDF / Print PDF / Download PDF / WhatsApp / Copy li… · `lib/features/admin/quotation/quotation_pdf_actions.dart:211`  
  The same six actions exist in three forms with different words: the panel says 'WhatsApp', the compact menu says 'Share on WhatsApp' (line 301), and the list row has its own hand-built copy (admin_quotation_list.dart:797-938) with icon-only buttons. The compact menu itself is used nowhere in lib/.  
  *Fix:* One shared document-actions component with one set of labels.
- **G04-P57** · Quotations · `lib/features/admin/quotation/admin_quotation_models.dart:31`  
  The same thing is written three ways: the type is 'Transport+Ziyarat' (Type filter and Type column), the builder step is 'Transport & Ziyarat' (admin_quotation_list.dart:787) and the rates tab is 'TRANSPORT + ZIYARAT' (admin_quotation_masters.dart:151). 'Custom/Other' and the status 'Paid Closed' are spreadsheet labels shown as they are.  
  *Fix:* One display name per thing ('Transport & Ziyarat'), kept apart from the codes and status words the server expects.
- **G04-P61** · Quotations · `lib/features/admin/quotation/admin_quotation_list.dart:98`  
  [added on verification] The Status, Type and Client filters (and a tapped KPI card) live only in this tab's own state (lines 98-100). Switching to BOOKINGS & VOUCHERS or MASTERS and back, or leaving the Quotations section, rebuilds the list: the filters silently return to 'All' and the table reloads behind a skeleton, while the search text, sort and page of the same table are remembered for the session (lib/features/admin/widgets/app_table.dart:173-185). Staff come back to a list that is half as they left it.  
  *Fix:* Remember the filters with the rest of the table state for the session and show active filters as removable chips.
- **G05-P19** · REQUESTS (tab) · `lib/features/admin/admin_hotel_desk.dart:2433`  
  Export is two unlabelled icon buttons; the CSV one uses the same icon as the 'Central Leads' toolbar button (line 2241). The PDF's filter note prints internal keys ('Filter: OPEN · desk: groupTicket').  
  *Fix:* One labelled 'Export' menu (CSV, PDF) and human filter names in the PDF note.
- **G05-P35** · Margins & currency · `lib/features/admin/admin_hotel_desk.dart:1807`  
  The same choice is labelled 'Fixed amount' / 'Percentage' as chips for the house default (line 1909) and '%' / 'PKR' in the per-row dropdown, while amounts elsewhere on the desk are written 'Rs'. Clicking outside the dialog discards every edit without asking.  
  *Fix:* One control and one wording for margin type; an unsaved-changes prompt on dismiss.
- **G05-P62** · Cancel <request number>? · `lib/features/admin/admin_hotel_desk.dart:4180`  
  The 'Cancel <number>?' dialog has two buttons that both start with the word Cancel: 'Cancel' (close the dialog, lib/features/admin/widgets/admin_ui.dart:728) and the red 'Cancel request'. A hurried tap on 'Cancel' to go ahead does nothing; a tap on the red one meaning 'back out' cancels the request on the public tracker.  
  *Fix:* Label the dismiss button 'Keep request' (or 'Go back') and the confirm button 'Cancel request'.
- **G06-P13** · Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'M… · `lib/features/admin/admin_hotel_desk.dart:4190`  
  Permission refusals name the right in two ways: the raw key 'procurement.manage' here and in the approval failure (:5296), and 'Procurement · Manage permission' on the mail tooltip and in the vendor form (:4987, :7641).  
  *Fix:* Use one human name for each permission everywhere, matching the User Management screen.
- **G06-P14** · Cancel {request number}? · `lib/features/admin/admin_hotel_desk.dart:4180`  
  The confirmation has two buttons that both begin with Cancel: 'Cancel' (keep the request) and 'Cancel request' (cancel it). It is easy to read the wrong one.  
  *Fix:* Label the safe button 'Keep request'.
- **G06-P35** · Remove media? · `lib/features/admin/admin_hotel_desk.dart:4872`  
  Destructive confirmations in this range are styled three ways: red ('Delete permanently', 'Reject', 'Turn it off', 'Cancel request'), default blue-navy filled ('Remove', 'Revoke'), and custom navy ('Approve'). The dismiss button is variously 'Cancel', 'Keep' and 'Keep it on'.  
  *Fix:* One destructive-confirm component: red confirm button naming the action, and a 'Keep …' dismiss button.
- **G06-P51** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5653`  
  Here the exports are labelled buttons 'Excel' and 'PDF'; on the REQUESTS tab next door they are unlabelled icons whose tooltip says 'Export these {n} to CSV' (:2428) although the file is .xlsx.  
  *Fix:* One 'Export' menu (Excel, PDF) used the same way on every list.
- **G06-P55** · {vendor name} (vendor details) · `lib/features/admin/admin_hotel_desk.dart:6255`  
  The label column is 170px for every row except 'Drive folder', which uses 110px (:6113), so that row is out of line. The dialog is described as 'everything known about one supplier' but leaves out tier, priority, owner, email, 'Include in auto fan-out', WhatsApp verified and the tab sync time, and shows 'Last sync' without the 'tabs' time the list shows.  
  *Fix:* One detail-list component with consistent label width and all the fields the form holds.
- **G06-P74** · Add hotel / Edit {hotel name} · `lib/features/admin/admin_hotel_desk.dart:8045`  
  'Category' is free text with the three expected values written in the label; facilities and room types are comma-separated text; the visibility switch is a bare switch followed by the word 'Visible' or 'Hidden', unlike the labelled switches in the vendor form.  
  *Fix:* Dropdown for category, tag inputs for lists, and a labelled 'Show on website' switch.
- **G07-P10** · New procurement request · `lib/features/procurement/new_request_dialog.dart:271`  
  The button that opens it says 'New request', the title says 'New procurement request' and the action says 'Raise request': three names for one thing.  
  *Fix:* One name everywhere: 'New request' as button, title and 'Create request' as the action.
- **G07-P32** · Rotate the sheet token? · `lib/features/admin/vendor_pipeline_dialogs.dart:534`  
  The confirmation says every vendor sheet must have SHARED_TOKEN replaced by hand, while the address field's helper says everything goes through one company script, 'no per-vendor scripts' (line 402). The owner cannot tell whether rotating means one change or one per supplier.  
  *Fix:* State the real consequence for the current setup in one sentence.
- **G07-P34** · Procurement settings (tab 'Where things live') · `lib/features/admin/procurement_settings.dart:168`  
  The hub describes the switch as sending 'an approved quotation', but the dialog says the quote 'is approved and delivered automatically' (lib/features/admin/vendor_pipeline_dialogs.dart:998-999). The hub wording hides that it also removes the approval step.  
  *Fix:* Use the same accurate sentence in both places.
- **G07-P46** · Procurement settings (tab 'Where things live') · `lib/features/admin/procurement_settings.dart:152`  
  The hub says the display name changes what a service is called 'on documents'; the field's own help says 'Shown to staff and vendors instead of the built-in name' (lib/features/admin/vendor_pipeline_dialogs.dart:220-221). Staff cannot tell where the name will change.  
  *Fix:* One accurate description of where the name appears.
- **G07-P60** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:548`  
  The sidebar calls this 'Vendor WA Templates' (lib/features/admin/admin_dashboard.dart:237) and the page 'Vendor WhatsApp Templates'; the sibling page is 'WhatsApp Templates' with nothing to say it is for staff messages.  
  *Fix:* 'Supplier message templates' and 'Staff message templates' in both the menu and the page titles.
- **G07-P85** · Notification events · `lib/features/admin/admin_notify_matrix.dart:90`  
  The button that opens it is 'Event & channel matrix' (lib/features/admin/admin_settings.dart:577) and the dialog is titled 'Notification events'. Its note about channels being off refers to 'the settings card above' (line 120), which is behind the dialog.  
  *Fix:* Same name on button and page; link to the switch by name.
- **G08-P22** · Filter row (View, Service, Status, Payment, Travel) · `lib/features/admin/admin_booking_crm.dart:97`  
  'Next 7 days' appears twice: as a View and as a Travel filter. They give different lists (the View leaves out cancelled, completed and on-hold bookings and yesterday's departures; the Travel filter includes them).  
  *Fix:* Keep one travel-date control; make the saved view a preset of it.
- **G08-P23** · Booking CRM · `lib/features/admin/admin_booking_crm.dart:225`  
  Leaving the section and coming back resets View and all four filters, but the table's search text is remembered (stateKey 'booking-crm'). Staff return to 'Needs attention' with last hour's search still applied and see 'Nothing matches …'.  
  *Fix:* Remember filters and search together for the session, and show both as visible chips.
- **G08-P37** · HISTORY · `lib/features/admin/booking_detail.dart:553`  
  Dates in the booking (history, deadlines, service dates, task due dates) print as '03/12 14:00' with no year. Add booking prints '03/12/2026 14:00'; the rest of the console prints '3 Dec 2026'. A deadline next January looks like one from last January.  
  *Fix:* Use the console's shared date formats ('3 Dec 2026', '3 Dec, 14:00') everywhere.
- **G08-P56** · Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') · `lib/features/admin/booking_detail.dart:887`  
  Changing 'Service' in 'Add a service' wipes every service field already typed. Add booking keeps the answers the two services share.  
  *Fix:* One shared form behaviour: keep common answers when the service changes.
- **G09-P21** · Event-type chips ('Service starts', 'Service ends', 'Deadline', 'Task due', 'Sh… · `lib/features/admin/booking_calendar_view.dart:102`  
  The chips look like a colour legend, but clicking 'Deadline' hides everything except deadlines; staff expect clicking a legend item to hide that item.  
  *Fix:* Separate the legend from a labelled 'Show:' filter.
- **G10-P43** · <party name> — Ledger · `lib/features/admin/admin_finance.dart:2023`  
  The aging chips read '0–30 days', '31–60', '61–90', '90+ days': two have units, two do not.  
  *Fix:* Label all four buckets the same way ('0–30 days' ... '90+ days').
- **G10-P47** · Vouchers · `lib/features/admin/admin_finance.dart:508`  
  'New Voucher' is a hand-built gold gradient box with white text inside a PopupMenuButton, while every other primary button in this file is a FilledButton. The menu's hover and press ink is painted underneath the gradient, so the button shows no visible hover or pressed state.  
  *Fix:* Use the shared primary button (with a menu) from the new tokens.
- **G10-P56** · Vouchers · `lib/features/admin/admin_finance.dart:34`  
  Every date in this file — register rows, ledgers, report titles such as 'Profit & Loss (1 Dec 26 – 3 Dec 26)', the voucher date button, and the date column of exported statements — uses a local two-digit-year format, while the console's shared format is 'd MMM yyyy' (admin_ui.dart:1008-1014), adopted because '21 Aug 26' was being misread.  
  *Fix:* Use the shared dayOf() on screen. The exported rows also carry this text, so changing them changes document content (not design): confirm with the owner first.
- **G11-P22** · Invoices & Receipts · `lib/features/admin/admin_invoices.dart:500`  
  Money in the table and the quick view is printed raw ('485000', 'PKR 485000') while the detail and KPIs use formatted 'Rs 485,000'.  
  *Fix:* Format every money cell with the shared rupee formatter.
- **G11-P27** · Delete invoice <number>? / Delete receipt <number>? · `lib/features/admin/admin_invoices.dart:368`  
  The list's delete confirm uses 'Keep it' / 'Delete'; the detail dialog's delete confirm says 'Cancel' / 'Delete' with a shorter, different warning for the same action.  
  *Fix:* One shared delete confirmation for invoices.
- **G11-P35** · Account Statements · `lib/features/admin/finance_statement.dart:201`  
  The icon says 'Export CSV' but the shared exporter produces an Excel (.xlsx) file.  
  *Fix:* Label it 'Export to Excel'.
- **G11-P51** · Posting Center · `lib/features/admin/admin_finance_saas.dart:184`  
  Page titles in this group use four different styles: SectionToolbar on Invoices, AppType.h3 on Posting Center / Tax & Charges / Document Branding / Finance Users, AppType.h2 at 24px on Journal and Reconciliation, AppType.h2Page on Statements.  
  *Fix:* One shared page header component for every section.
- **G12-P26** · Leads KPI strip (Today's leads, New / untouched, Follow-ups due, Converted, Los… · `lib/features/admin/admin_leads.dart:663`  
  The KPI says 'Converted' while the status everywhere else is 'Won'.  
  *Fix:* Use one word ('Won') across KPI, filter and pill.
- **G12-P27** · Lead detail (customer name as title, 'booking'/'inquiry' pill) · `lib/features/admin/admin_leads.dart:1171`  
  The detail Dept dropdown lists HR (only Super Admin is excluded, line 1168) while New Lead (line 902) and bulk 'Assign department' (line 1694) exclude HR, so a lead can be moved to a department that cannot be chosen anywhere else.  
  *Fix:* One shared department list for lead assignment.
- **G12-P51** · Leads table (with quick-view peek) · `lib/features/admin/admin_leads.dart:163`  
  The hidden 'Source' column and the Excel/PDF export print the raw source slug ('excel-import', 'walk-in', 'microsoft-ads'), while the Source filter and the Lead detail show words through sourceLabel.  
  *Fix:* Use sourceLabel in the column and the export.
- **G13-P40** · Categories / Services / Rate options panel · `lib/features/admin/admin_services_cms.dart:110`  
  'Not on the website' looks different on every screen: a red 'hidden' pill (packages, group tickets), ' · hidden' text (Services & Rates), greyed title (content lists), an eye-off icon (visas), a 'Visible' switch (visa editor). Tooltips vary too: 'Hide from website', 'Hide from site', 'Disable (hide from site)', 'Enable'.  
  *Fix:* One Live / Hidden badge and one 'Show on website' / 'Hide from website' action everywhere.

### minor · status-clarity (50)

- **G01-P24** · Top bar (back / forward, group › section title, date, bell, dark mode, View web… · `lib/features/admin/widgets/admin_topbar.dart:183`  
  The unread count on the bell is drawn at 8.5px inside a 15px dot with no upper limit, so '120' does not fit; the tooltip reads '1 unread notifications'.  
  *Fix:* Cap the badge at '99+', use a readable size, and fix the singular.
- **G01-P43** · CONSOLE (navigation rail, expanded) · `lib/features/admin/widgets/admin_sidebar.dart:81`  
  The rail is a plain scrolling list with no code to bring the highlighted row into view. With more rows than fit (the owner has 37 at 46px each), moving by Back, Forward or the group word can leave the highlight scrolled out of sight, and the phone drawer is rebuilt at the top of the list every time it opens, so the row for the open section is often below the fold. The only remaining cue is the top-bar title, which is itself cut on narrow screens (G01-P8, G01-P39).  
  *Fix:* Scroll the active row into view when the section changes and when the drawer opens.
- **G02-P16** · Daily work report · `lib/features/admin/admin_dashboard_home.dart:581`  
  'Daily work report' shows today's actions; when there are none it silently lists the ten latest older ones under the same title. Staff appear as raw email addresses, summaries are cut to one line, at most 10 rows, and the 'actions by the team today' count stops at the 80 entries loaded.  
  *Fix:* 'Nothing logged today' empty state plus a clearly labelled 'Earlier' group; staff names; 'View all'.
- **G02-P20** · Pipeline & Payments · `lib/features/admin/admin_dashboard_home.dart:370`  
  'Lost', 'Payment pending', 'Follow-ups due', 'Awaiting payment' and 'Outstanding' wear a red icon even at 0 — red with nothing wrong.  
  *Fix:* Neutral at zero; a tone colour only when the number asks for action.
- **G02-P47** · Staff performance · `lib/features/admin/admin_dashboard_home.dart:462`  
  Each row of 'Staff performance' ends in a thin blue bar with no number, heading or tooltip. It is the share of that person's leads that were won (:429-431), but nothing says so — a full bar reads just as easily as a full workload. The '(unassigned)' row gets a bar too.  
  *Fix:* Print the figure ('Win rate 25%') beside the bar under a column heading, or drop the bar.
- **G03-P31** · Step rail (numbered steps with the validity indicator) · `lib/features/admin/quotation/admin_quotation_builder.dart:3586`  
  The amber ring and the reason ('travel dates missing') are hidden on the step that is open, so staff only learn what the step lacked after leaving it. On step 1 the orange 'To save, still needed: …' line under the buttons covers the same points; on the line steps the reasons 'duration missing', 'rate missing' and 'stay dates missing' appear nowhere while the step is open.  
  *Fix:* Show the state and reason on the open step as well.
- **G03-P32** · Readiness check (checklist card on the last step) · `lib/features/admin/quotation/admin_quotation_builder.dart:3378`  
  The checklist rows are the same pill used a few centimetres above for the theme and language choices, where navy means 'selected' and the pill can be tapped. Here navy means 'done' and nothing can be tapped. The shared component (lib/features/admin/widgets/admin_ui.dart:902-909) adds a white tick to a done row and an empty radio circle to an unfinished one, so unfinished rows look even more like options waiting to be chosen.  
  *Fix:* Checklist rows that do not share the selector's shape: a plain list with a tick or a warning icon (not an empty radio circle) and a 'Go to step' link.
- **G03-P36** · Type & customer (step 1) · `lib/features/admin/quotation/admin_quotation_builder.dart:1479`  
  'Valid until' is a fixed sentence, not a date, and cannot be changed here; before saving staff cannot tell the customer the actual expiry date.  
  *Fix:* Show the computed date ('Valid until 6 Dec 2026') once the rule and save date are known; rule unchanged.
- **G03-P48** · You have an autosaved draft for <customer> … (restore banner) · `lib/features/admin/quotation/quotation_draft_store.dart:177`  
  A draft stored between 45 and 59 seconds ago is described as 'saved 0 minutes ago' in the restore banner (and on the list's continue card): under 45 seconds reads 'just now', and the next branch prints whole minutes, which is still 0.  
  *Fix:* 'just now' up to one minute, then '1 minute ago'.
- **G04-P9** · KPI strip (Drafts / Sent to customer / Confirmed / Follow-up needed) · `lib/features/admin/quotation/admin_quotation_list.dart:667`  
  A tapped card shows no selected state and a second tap does not clear it; the only sign is the Status dropdown changing, and the only way back is to pick 'Status: All statuses'. The label is cut to 'FOLLOW-UP NEED…' on the fixed 190px card (lib/features/admin/widgets/admin_ui.dart:47; visible in test/goldens/phase1-list-rows.png).  
  *Fix:* Selected state on the active card, tap again to clear, and a card wide enough for its own label.
- **G04-P27** · CONFIRMED BOOKINGS · `lib/features/admin/quotation/admin_quotation_bookings.dart:211`  
  Reopening the tab within 60 seconds reuses the last list. A booking created a moment ago by confirming a quotation is not there, and nothing says the list is a minute old; staff think the confirmation failed. Pressing Refresh, or coming back from 'Open quotation', blanks the whole table to a skeleton instead of keeping the rows.  
  *Fix:* Show 'Updated <time>' beside Refresh, refresh in the background keeping rows, and reload after a status change.
- **G04-P60** · VOUCHERS · `lib/features/admin/quotation/admin_quotation_bookings.dart:645`  
  [added on verification] After a voucher is issued the green line reads only 'Voucher issued: MFLY-VCH-…'; it does not say for which quotation or what it covers. It stays on screen when staff pick the next quotation or type another number (picking and typing clear the error but not this line, lines 583 and 811-814), so a new number in the box sits above the previous voucher's success message and buttons until 'Issue voucher' is pressed again.  
  *Fix:* 'Voucher MFLY-VCH-… issued for <customer> (<quotation no>, Hotel only)'; move it into the issued list as soon as the form changes.
- **G04-P64** · Sample rows notice ('Sample rows for now — the live masters need the approved s… · `lib/features/admin/quotation/admin_quotation_masters.dart:127`  
  [added on verification] The note 'Sample rows for now — the live masters need the approved script update. Rates shown are 0 (no rate stored).' is driven by a flag that starts as 'sample' and only turns off after a live list has loaded (lib/features/admin/quotation/quotation_adapter.dart:889-899). The note does not wait for the load: the first time the tab is opened in a session it shows above the spinner even where real rates are connected and disappears when the rows arrive, and if that first load fails for a network reason it stays, next to 'Could not load masters'. An admin is told the rat…  
  *Fix:* Decide 'sample or live' from the finished load and show the sample badge only on a list that actually returned sample rows.
- **G05-P12** · KPI strip (TODAY, AWAITING VENDORS, QUOTES IN, AVAILABLE, NOT AVAILABLE, UNDER … · `lib/features/admin/admin_hotel_desk.dart:2342`  
  Thirteen tiles with terse labels ('QUOTES IN', 'AVAILABLE', 'NOT AVAILABLE', 'VENDORS'). What 'available' counts is only explained in hover tooltips on two tiles (lines 2362-2372), which do not exist on a phone. The tiles ignore the selected desk chip, so with 'Air Tickets' selected the table shows air-ticket requests and the tiles still count everything.  
  *Fix:* Fewer tiles, clearer names ('Quotes received', 'Suppliers said available'), visible helper text, and tiles that follow the desk filter or say 'All desks'.
- **G05-P26** · Central Leads register · `lib/features/admin/admin_hotel_desk.dart:947`  
  The test-row result is kept on the page, not the dialog: closing and reopening 'Central Leads register' later still shows the old green or red box from the earlier test as if it were current.  
  *Fix:* Clear the result when the dialog opens, or stamp it with the time of the test.
- **G05-P31** · Diagnostics · `lib/features/admin/admin_hotel_desk.dart:1301`  
  Nine checks are listed from the start; five more ('Suppliers needing attention', 'Gateway can reach the vendor sheets', 'Vendors can open their sheet', 'Vendor sheet privacy', 'Vendor sheets in Drive') appear only when their call returns, so the list looks finished before the most important rows exist. There is no 'Run again'; staff close and reopen. Fix instructions name places ('open Vendor pipeline and paste it', line 1193) without a link.  
  *Fix:* List all checks up front as pending, add 'Run again', and link each problem to the screen that fixes it.
- **G05-P50** · <request number> — <customer name> (request dialog) · `lib/features/admin/admin_hotel_desk.dart:4114`  
  'Need booking' and 'Payment received' are greyed out until a quotation is approved or when the account lacks procurement.manage, and 'Approve' is greyed out when the supplier said not available (line 5096), with no tooltip or text saying why.  
  *Fix:* Disabled buttons carry a reason ('Approve a quotation first', 'Needs the Procurement manage permission').
- **G06-P19** · No customer voucher issued yet / Voucher {number} · `lib/features/admin/admin_hotel_desk.dart:4341`  
  A staff member without the voucher or manage right sees 'No customer voucher issued yet' with no button and no explanation of who can issue one.  
  *Fix:* Show the button disabled with the reason, as the mail icon does.
- **G06-P21** · Ask the vendor to book / Tell the vendor to issue · `lib/features/admin/admin_hotel_desk.dart:4413`  
  The confirmation says 'The selected supplier for {number}' and never names the supplier, although the code comment says this step is 'confirmed with the vendor named' (:4120-4123). The name appears only in the result message afterwards.  
  *Fix:* Name the supplier and the confirmed amount in the confirmation.
- **G06-P78** · RECENT SYNC FAILURES / No sync failures recorded. · `lib/features/admin/admin_hotel_desk.dart:8117`  
  Each failure line is '{booking} · attempt {n} · {raw error}' at 11px with no date or time, limited to five, read once with no refresh. Staff cannot tell whether a failure is from five minutes or five weeks ago.  
  *Fix:* Show the time of each failure, a plain reason, and a Refresh control.
- **G06-P88** · Ask the vendor to book / Tell the vendor to issue · `lib/features/admin/admin_hotel_desk.dart:4469`  
  The half-failure message ('sheet updated, but WhatsApp did NOT go out — call them.') is given its own background colour, `cc.ink800` — the same navy every ordinary snackbar already has (lib/core/theme/app_theme.dart:303). The warning looks exactly like the success message; only the words, and 12 seconds on screen instead of 5, set it apart.  
  *Fix:* Use the warning style for a partial result, with a 'Call supplier' action, and keep it on the request until dismissed.
- **G06-P89** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:4746`  
  The approved quotation is marked only by a faint green tint, a green border and a 15px tick beside the supplier's name (:4672-4689, :4744-4748). The word 'Approved' is nowhere on the tile and the tick has no tooltip. A rejected quote, or one sent back for a new price, is told apart only by a small red line among the cautions — 'Rejected — {reason} (by {email})' or 'Waiting on a revised quote — …' (lib/features/procurement/quote_comparison.dart:221-226).  
  *Fix:* Put a status badge on every card: 'Approved', 'Rejected', 'New price requested', 'Awaiting review'.
- **G06-P90** · Vendor row status line: '{n} quotes · {n}% accepted · pull … · tabs …' with exp… · `lib/features/admin/admin_hotel_desk.dart:5745`  
  When a vendor's last error was only a dropped connection on the agency's side, the row is meant to stay neutral (:5739-5741). It shows, in red with the expand arrow, 'error: unknown — retrying on the next pull' (:7822-7825). Staff see a red 'error' on a supplier that has nothing wrong.  
  *Fix:* Show a neutral grey note ('Last check did not finish — trying again automatically') and keep red for real faults.
- **G07-P18** · Services registry · `lib/features/admin/vendor_pipeline_dialogs.dart:144`  
  The collapsed summary under each service ('margin 0.0% - reply-by 24h - PKR') does not refresh while typing, because the field updates the value without redrawing; it shows the old numbers until something else is touched.  
  *Fix:* Summaries update as the fields change and read '10% margin · reply within 24 hours · PKR'.
- **G07-P40** · Vendor notification pipelines · `lib/features/admin/vendor_pipeline_dialogs.dart:1149`  
  Every save stamps all eight services with the same time, so the 'updated 2026-11-30' note under each service changes even for services nobody touched.  
  *Fix:* Only show 'updated' for services whose settings actually changed.
- **G07-P48** · 'To suppliers' and 'To customer' status labels · `lib/features/admin/request_state.dart:125`  
  'To customer' shows a bare dash when nothing has been sent, and 'WHATSAPP' on its own when a WhatsApp was sent, beside 'EMAILED'.  
  *Fix:* 'Not sent yet' and 'WhatsApp sent' (display wording only; the pinned label values can stay as sort keys).
- **G07-P77** · Change the WhatsApp sender? · `lib/features/admin/admin_twilio.dart:94`  
  'Keep current' reads as 'keep the old number and carry on', but it cancels the whole save, including a new SID, token or CEO number typed in the same form, and shows nothing afterwards.  
  *Fix:* Label it 'Cancel', or save the rest and say 'Saved. Sending number unchanged.'
- **G07-P83** · Notification events · `lib/features/admin/admin_notify_matrix.dart:60`  
  Until the saved policy arrives, or if it never does, the table shows the built-in defaults as though they were the owner's choices; anything ticked in that moment is replaced when the real data lands. In practice the Settings page underneath is already holding the same stream open (lib/features/admin/admin_settings.dart:504), so the dialog nearly always opens with the saved policy. 'My notifications' has the same gap (lines 314-322) on a stream nothing opened beforehand.  
  *Fix:* Skeleton rows while loading and an explained error with 'Try again'.
- **G07-P86** · Notification events · `lib/features/admin/admin_notify_matrix.dart:245`  
  The 'In-app' box is ticked and greyed on every row with nothing on screen to say it is always on. A row switched 'Off' unticks WhatsApp, Push and Email but still shows In-app ticked, because in-app alerts are never dropped (lib/data/models/notify_events.dart:274): 'Off' does not mean off, and nothing says so.  
  *Fix:* Show 'Always' for in-app and label the switch for what it does ('WhatsApp, push and email').
- **G07-P94** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:130`  
  The per-row 'Validate' result still looks for the old status words 'valid' and 'unapproved' (lines 123-129). The server now answers 'approved', 'pending', 'rejected', 'missing' or 'error' (functions/wa-validate.js:50-58), so a healthy template reports 'Validation: approved', a waiting one 'Validation: pending' and a refused one 'Validation: rejected' with Meta's reason left out (the message reads `error`, the reason is in `rejectionReason`). 'Validate all' and the check after Save use the new words. Separately, the red line under a row always starts 'Meta says:' (line 798) even when the text …  
  *Fix:* One shared wording for every check result: 'Approved — will deliver', 'Waiting for Meta', 'Rejected: <reason>', 'Template ID not found', 'Could not check'.
- **G07-P95** · My notifications · `lib/features/admin/admin_notify_matrix.dart:351`  
  The owner always reads 'Your mobile number is not verified, so you will receive no WhatsApp at all. Ask an admin to verify it under User Management.' The owner's sign-in has no staff record with a phone (it is built in code, lib/features/admin/admin_providers.dart:55-61), while the Twilio page says the CEO number 'receives every event' (lib/features/admin/admin_twilio.dart:296). The warning is wrong for the one person who cannot act on it.  
  *Fix:* For the owner show 'WhatsApp goes to the CEO number set in WhatsApp connection' with a link.
- **G07-P96** · Notification events · `lib/features/admin/admin_notify_matrix.dart:70`  
  Settings has a company-wide 'Email notifications' switch (lib/features/admin/admin_settings.dart:559-561, saved as `emailEnabled`), but this dialog passes only the WhatsApp and Push switches to its tick logic (lines 68-72). With email switched off for everything, every 'Email' box here still shows ticked and the gold notice (lines 106-126) mentions only WhatsApp and Push.  
  *Fix:* Read all three company-wide switches; grey the column and say 'Email is switched off in Settings'.
- **G08-P28** · Quick view · `lib/features/admin/admin_booking_crm.dart:727`  
  Quick view prints 'Travels in -3 days' for a trip that left three days ago and '1 days' for tomorrow. The detail header has the same '1 days' pill and shows 'TRAVELLED' beside 'CONFIRMED'.  
  *Fix:* Use words: 'Travels today', 'Travels tomorrow', 'in 3 days', 'Travelled 3 days ago'.
- **G08-P30** · Morning board tiles (DEPARTING TODAY, TOMORROW, OVERDUE TASKS, AWAITING SUPPLIE… · `lib/features/admin/admin_booking_crm.dart:400`  
  Four tiles (Departing today, Tomorrow, Overdue tasks, Refund owed) carry red icons whether their count is 0 or 40. A board with nothing wrong looks the same as a board on fire.  
  *Fix:* Colour a tile only when its count is above zero; show a calm 'all clear' style at zero.
- **G09-P22** · Calendar toolbar ('Day' / 'Week' / 'Month', Previous, Next, 'Today') · `lib/features/admin/booking_calendar_view.dart:88`  
  The count beside the month title ('412 events loaded') is the total across all dates, not what is on screen, so it reads like this month has 412 events.  
  *Fix:* Count the events in the visible range ('38 this month').
- **G09-P34** · Booking reports · `lib/features/admin/booking_reports_panel.dart:101`  
  Accounts and Admin, who see every department, are told the report is 'within your department'.  
  *Fix:* Say 'within the departments you can see'.
- **G10-P39** · Voucher row · `lib/features/admin/admin_finance.dart:743`  
  A void voucher is shown only by strikethrough text; there is no 'VOID' label (the export writes 'VOID'), and the register has no filter for pending or void vouchers.  
  *Fix:* Show a status chip (Pending approval / Void) and add those as quick filters.
- **G11-P31** · Account Statements · `lib/features/admin/finance_statement.dart:69`  
  The statement opens scoped to 'Visas only' (owner directive, finance_statement.dart:19-20). Choosing an Umrah or ticketing customer shows 'No visa vouchers for <name> in this period.' and a Closing figure without their other sales under the title 'Account Statements'. The selected 'Visas only' chip, its info hint and the PDF scope label 'Visa services' do say so, which is why severity was corrected from major.  
  *Fix:* Make the scope a visible, labelled choice ('All services' / 'Visas only') and state it in the KPI strip; default is a business decision.
- **G11-P56** · Bank Reconciliation · `lib/features/admin/admin_reconcile.dart:138`  
  The 'RECONCILED' badge never appears for an account whose statement closing balance is genuinely zero.  
  *Fix:* Show 'Reconciled' when a statement balance has been entered and the difference is zero, including zero balances.
- **G11-P66** · Import finished — <summary> · `lib/features/admin/finance_statement.dart:645`  
  When any row fails, the result dialog shows only the red per-row error list; the sentence that says the posted rows are PENDING (or live) is replaced, so a poster without 'approve' who imported 40 good rows and 2 bad ones is never told the 40 await approval. The title gives the counts ('<n> posted, …') but not the status. [added on verification]  
  *Fix:* Always show the posted/pending line above the error list.
- **G12-P29** · Campaign card (name, status pill, routing pill, form pill, stats line, icon act… · `lib/features/admin/admin_marketing.dart:110`  
  While the routing stream is still loading, every campaign card flashes a red 'NO ROUTING' pill.  
  *Fix:* Show a neutral loading chip until routing has loaded.
- **G12-P30** · Campaign card (name, status pill, routing pill, form pill, stats line, icon act… · `lib/features/admin/admin_marketing.dart:279`  
  A published campaign outside its dates says 'SCHEDULED / WINDOW', which does not tell staff whether it has not started yet or has already ended.  
  *Fix:* 'Starts 18 Aug' or 'Ended 31 Aug'.
- **G12-P45** · Lead detail (customer name as title, 'booking'/'inquiry' pill) · `lib/features/admin/admin_leads.dart:1148`  
  For a booking lead without booking edit access the Status dropdown is simply disabled; nothing on screen says why.  
  *Fix:* Show a short reason under the disabled control.
- **G12-P50** · Lead detail (customer name as title, 'booking'/'inquiry' pill) · `lib/features/admin/admin_leads.dart:1265`  
  The Assign dropdown shows 'Assign: nobody' whenever the lead's assignee is not in the loaded list of enabled staff: before the staff list has loaded, or when the assignee's account is disabled. The 'Assigned staff' row above names the real person, so the two disagree. Options are bare email addresses ('Assign: <email>').  
  *Fix:* Show the current assignee even if disabled (marked 'inactive'), a loading state for the list, and names with departments.
- **G12-P52** · Leads & CRM · `lib/features/admin/admin_leads.dart:260`  
  An account with crm.view but without bookings.view silently gets no booking leads: leadsProvider turns the refused bookings stream into an empty list (admin_providers.dart:330-346). 'Type: Bookings' then shows 'No leads match the filters', and nothing says booking leads are hidden by access.  
  *Fix:* A quiet note above the table: 'Booking leads are not shown — your account has no booking access.'
- **G14-P28** · WhatsApp & Push Notifications · `lib/features/admin/admin_settings.dart:548`  
  'Mobile push notifications' defaults to ON (admin_settings.dart:427) while its own subtitle says the mobile app is not live, so the switch looks like a working channel.  
  *Fix:* Show it disabled with a 'Coming soon' badge until the app exists.
- **G14-P30** · Muted-events warning banner · `lib/features/admin/admin_settings.dart:452`  
  The mute banner's 'the switches above say … on' line ignores the Email switch, though muted events are not emailed either.  
  *Fix:* Include email in the channel list.
- **G14-P32** · Live server status · `lib/features/admin/admin_email_ai.dart:246`  
  On opening Email & AI Setup the health check is still running (_health is null), but the panel already shows a red cloud and 'Server unreachable — the live status could not be read.' until /healthz answers (up to the 12 s timeout); only the Refresh button says 'Checking…'. Usually a brief false alarm, longer on a slow server.  
  *Fix:* Three states: 'Checking the server…', the live answer, or 'Cannot reach the server' after the check fails.
- **G14-P33** · COMPANY MAILBOX (SMTP) · `lib/features/admin/admin_email_ai.dart:37`  
  Host, port, mailbox address, sender name and AI model are pre-filled with hard-coded defaults, not with what was saved (the vault is write-only). The toolbar pill 'mailbox saved · <user>' and the AI pill 'key saved · <model>' do show the saved values, but the form below can show 'ticketing@mavensflytravel.com' and 'claude-sonnet-5' while something else is saved, and the two disagree on the same screen.  
  *Fix:* Show the saved mailbox/model from settings as read-only status, and label the fields 'Change mailbox' with defaults as placeholders.
- **G14-P35** · Live server status · `lib/features/admin/admin_email_ai.dart:249`  
  Any /healthz email value other than 'smtp' (including a missing or error value) is reported as 'email sends via the Google Gateway fallback'.  
  *Fix:* Map each server value explicitly and show 'Unknown' for anything unrecognised.

### minor · feedback (30)

- **G01-P20** · Set your own password · `lib/features/admin/admin_screen.dart:730`  
  While the password is saving the button reads 'Saving…' but still looks and clicks like a live button, and both fields stay editable.  
  *Fix:* Disable the button and the fields while saving, with a spinner inside the button as on Sign in.
- **G01-P28** · My notifications · `lib/features/admin/admin_notify_matrix.dart:436`  
  'Save' closes the dialog whether or not the save worked, so after a failure the red 'Failed: …' snackbar appears over the console and the ticks just changed are gone. 'Close' discards changes without asking, and Save does nothing at all if the account has no email (line 425).  
  *Fix:* Stay open on failure with the message inside the dialog, and ask before discarding unsaved ticks.
- **G02-P12** · Greeting banner ('Good morning, <first name>') · `lib/features/admin/admin_dashboard_home.dart:303`  
  The data is already live. 'Refresh' invalidates leads and activity and nothing visibly happens — no spinner, no 'updated at'. It does not touch the procurement or money tiles.  
  *Fix:* Replace with an 'Updated just now' note, or give refresh a brief busy state that covers every block.
- **G02-P25** · Campaign performance / Source performance / Department performance / Staff perf… · `lib/features/admin/admin_crm_insights.dart:221`  
  The export icons give no feedback — no 'Preparing…', no 'Downloaded' — and a failed export is an unhandled error the user never sees. Two small icons per table, eight on the page.  
  *Fix:* One 'Export' menu button with a busy state and a done/failed message; same exportSheet/exportPdf calls.
- **G03-P5** · Quotation actions (three-dot menu in the builder's top bar) · `lib/features/admin/quotation/admin_quotation_builder.dart:1281`  
  The menu item always looks available. When the checks have not passed, `_save()` returns silently (`if (!_ready \|\| _saving) return;`, line 630): the menu closes and nothing happens. Ctrl+S behaves the same. The only explanation is the standing orange line at the bottom of the page ('To save, still needed: …'), which does not react to the click.  
  *Fix:* Disable the item with the reason shown ('Still needed: customer name, dates'), or jump to the first missing field.
- **G03-P38** · Save PDF to Drive and stored-PDF actions (on the last step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2741`  
  After saving, the stored PDF is shown as a raw Drive web address in selectable text ('PDF: https://drive.google.com/…'), and again under 'PDF saved to Drive.' It cannot be clicked.  
  *Fix:* 'Open stored PDF' and 'Copy link' buttons.
- **G04-P18** · Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp,… · `lib/features/admin/quotation/admin_quotation_list.dart:336`  
  Duplicate reads the quotation from the server before anything happens. On a slow connection the icon gives no sign it was pressed, so staff press again and can open two copies.  
  *Fix:* Show a busy state on the row (or a 'Copying…' toast) until the builder opens.
- **G04-P37** · VOUCHERS · `lib/features/admin/quotation/admin_quotation_bookings.dart:656`  
  The share buttons for a voucher are built with an empty customer name and no phone, so WhatsApp opens the contact picker and the message reads 'Assalam-o-Alaikum, your Voucher MFLY-VCH-… is ready' with no name — although the booking's customer is known on this screen.  
  *Fix:* Pass the picked booking's customer (and WhatsApp number when known) into the share actions.
- **G04-P58** · Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp,… · `lib/features/admin/quotation/admin_quotation_list.dart:871`  
  [added on verification] 'Share on WhatsApp' on a row is built without a phone number, and 'Email' in the More actions menu without an address (lines 896-901), because the list row carries only the customer's name (QuotationRow, lines 35-70). WhatsApp opens its 'choose a contact' screen and the mail window opens with an empty To line; staff have to find the customer again by hand although the number and email were typed into the quotation.  
  *Fix:* Carry the customer's WhatsApp number and email on the row (they are in the stored quotation the list already reads) and pass them, so the chat or email opens addressed to the customer; keep the contact picker only as the fallback.
- **G05-P52** · Supplier booking card ('Booking filed by <vendor>' / 'ISSUED by <vendor>') with… · `lib/features/admin/admin_hotel_desk.dart:4252`  
  The copy icon on the booking card copies the reference and shows nothing; every other copy action on the desk confirms.  
  *Fix:* Same 'Copied' feedback as the other copy buttons.
- **G06-P16** · Booking filed by {vendor} / ISSUED by {vendor} · `lib/features/admin/admin_hotel_desk.dart:4255`  
  Pressing the copy icon beside the booking reference (and the 'Copy' icon on a vendor's error line, :7832) gives no sign that anything was copied, while 'Copy for vendor sheets' in the same dialog does confirm.  
  *Fix:* Confirm every copy the same way (the icon turns to a tick and a short 'Copied').
- **G07-P11** · New procurement request · `lib/features/procurement/new_request_dialog.dart:283`  
  Changing 'Service' after typing replaces the field list. Values in fields the new service does not have vanish from view and are left out of the request, without a word.  
  *Fix:* Keep 'Service' as the first step and, if it is changed later, say which entries will not carry over.
- **G07-P39** · Vendor notification pipelines · `lib/features/admin/vendor_pipeline_dialogs.dart:1068`  
  'Test' sends a real WhatsApp to the owner's phone with no busy state, exists only for services that have a template, and reports 'Test sent to the CEO WhatsApp.' in a snackbar behind the dialog. It sends no service with the request (lines 1073-1076), so when the row's template is an 'All services' one the message carries the air-ticket sample whichever service row was pressed (server/app.js:1738).  
  *Fix:* Busy state on the button and the result printed beside it.
- **G07-P50** · Register template / Edit template · `lib/features/admin/admin_wa_vendor_templates.dart:327`  
  A successful save closes the dialog and says nothing. The only message arrives seconds later when the approval check returns, and if that check fails the error is swallowed, so there is never a 'Saved'.  
  *Fix:* Say 'Template saved' at once, then update the row's status when the check returns.
- **G07-P58** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:256`  
  'Validate all' and 'Create missing templates' return a list (which events are not delivering, which failed and why) as one long snackbar that disappears after a few seconds.  
  *Fix:* Show the result as a panel on the page that stays until dismissed.
- **G08-P57** · SERVICES · `lib/features/admin/booking_detail.dart:378`  
  View-only staff are shown the voucher-number button once a voucher exists, but pressing it calls the issue endpoint, which needs vouchers.issue or bookings.update. They get a bare error snackbar instead of the voucher.  
  *Fix:* For view-only staff, link straight to the stored voucher if one exists, or hide the button; explain when access is missing.
- **G09-P5** · Upload a document (system file chooser 'Images & PDF') · `lib/features/admin/booking_documents_panel.dart:241`  
  After choosing a file nothing on the row changes while the file is encoded and written; the buttons stay live and the only signal is the toast at the end. A staff member on a slow connection who clicks 'Upload' again and re-picks the file stores it twice (both copies supersede the same old file, so one becomes current and the other is hidden).  
  *Fix:* Put the row into an 'Uploading…' state with the buttons disabled until the batch commits.
- **G09-P24** · Add a cost · `lib/features/admin/booking_costing.dart:221`  
  After 'Add' the dialog closes and the line appears with no confirmation; while the save runs nothing shows it is in progress.  
  *Fix:* Show 'Cost added' (and 'Cost removed — Undo') toasts and a saving state.
- **G09-P30** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports_panel.dart:314`  
  While a large PDF is built the two buttons just turn grey; there is no spinner and no 'Downloaded' message afterwards, and a failure shows 'Failed: ' plus the raw exception.  
  *Fix:* Show a spinner in the pressed button, a success toast, and a plain-language failure message.
- **G10-P54** · Import file picker (system) · `lib/features/admin/admin_finance.dart:1724`  
  Closing the file picker without choosing a file returns null (csv_import.dart:54), and that lands in the same branch as a bad file: the snackbar 'CSV needs a header row (name, phone, note, openingPkr) plus data rows.' appears although the user only cancelled.  
  *Fix:* Treat cancel as cancel (no message); keep the explanation for a file that really has no data rows.
- **G10-P61** · Party search suggestions · `lib/features/admin/admin_finance.dart:1079`  
  When the name typed in 'Customer *' or 'Vendor *' matches nobody, the suggestions simply disappear: there is no 'No customer found' line and no 'Create "<name>"' option. The person-add icon then opens 'New Customer' with an empty name, although showPartyDialog accepts prefillName (1834), so the operator types the name twice.  
  *Fix:* Show a 'No match — create "<typed>"' row and pass the typed text as prefillName.
- **G11-P26** · Payment received via · `lib/features/admin/admin_invoices.dart:832`  
  Choosing a method immediately posts a receipt; the dialog never says how much will be received (the remaining balance).  
  *Fix:* Show 'Receive Rs X from <customer>' in the dialog title before the method choice.
- **G11-P59** · Document Branding · `lib/features/admin/admin_finance_saas.dart:1063`  
  Document Branding is a long form with a single Save at the bottom; switching section before saving discards all edits without warning.  
  *Fix:* Sticky save bar with an unsaved-changes guard.
- **G12-P35** · Leads & CRM · `lib/features/admin/admin_leads.dart:331`  
  Excel and PDF export run with no busy state and no error handling; a PDF that takes seconds to build looks like a dead button, and a failure is unreported.  
  *Fix:* Busy state on the export button and a result message.
- **G12-P47** · Assign selection to staff member · `lib/features/admin/admin_leads.dart:554`  
  Choosing '— Unassign —' in 'Assign selection to staff member' passes an empty email, so the success message reads 'N leads assigned to .' The note on each lead correctly says 'Staff assignment cleared'.  
  *Fix:* Say 'Assignment cleared on N leads.' when unassigning, and name the person (not the email) otherwise.
- **G13-P27** · New Visa (edit: Edit <country>) · `lib/features/admin/admin_visas.dart:324`  
  A good visa save closes the dialog with no message (the row updates, which is the only sign); a failed one shows 'Save failed:' followed by the raw exception. The screen gate (_visaDept) matches the rules, so this is a connection-failure path, not a refusal path.  
  *Fix:* Use the guarded-save helper: 'Visa saved' toast and a plain-words error.
- **G13-P43** · Packages & Services · `lib/features/admin/admin_packages.dart:263`  
  'Download PDF', 'Fare sheet PDF' (admin_group_tickets.dart:279) and the toolbar 'Excel'/'PDF' exports give no 'Preparing…' state and no message if the build fails; a slow PDF looks like a dead button.  
  *Fix:* Busy state on the action and an error toast if the document cannot be built.
- **G14-P10** · Create User / Edit <email> · `lib/features/admin/admin_staff.dart:836`  
  While saving an existing user, the button says 'Creating…' instead of 'Saving…'.  
  *Fix:* Use 'Saving…' for edits and 'Creating…' only for new users.
- **G14-P12** · User created · `lib/features/admin/admin_staff.dart:926`  
  The 'Copy' button in 'User created' (and the copy icon beside the temporary password) copies silently; the admin cannot tell whether it worked.  
  *Fix:* Show 'Copied' feedback on the button or a toast.
- **G14-P46** · Google Sheets Integration · `lib/features/admin/admin_sheets.dart:234`  
  'Sync all now' has no busy state; it runs connections one by one and then queues one snackbar per sheet, which play one after another for tens of seconds.  
  *Fix:* Button shows progress ('Syncing 2 of 5…') and ends with one summary toast.

### minor · responsive (30)

- **G01-P27** · My notifications · `lib/features/admin/admin_notify_matrix.dart:398`  
  Every row keeps two fixed 92px tick-box cells. In a phone-width dialog that leaves under 80px for the event name, so names wrap to three or four lines over about 36 rows. There are no column headings: the words 'WhatsApp' and 'Push' are repeated in 10.5px on every row.  
  *Fix:* Column headings once, compact switches, and event names with room to read; stack per event on phones.
- **G01-P41** · Notifications · `lib/features/admin/admin_dashboard.dart:622`  
  On a 390px phone the dialog is about 310px wide and its title row has to hold the word 'Notifications' (18px bold), a 48px sliders button and the 'Mark all read' button in about 262px. The word gets roughly 100px and needs about 130px, so it breaks across two lines mid-word. Arithmetic from the widget sizes; not run on a phone.  
  *Fix:* On phones show the panel full-screen with the title on its own line and the two actions in a row beneath it or in a menu.
- **G01-P42** · Cannot reach the database (red banner) · `lib/features/admin/firestore_health.dart:128`  
  The red banner keeps its 170-character sentence beside the 'Reload now' button at every width. On a 390px phone the text column is about 210px, so the bold sentence runs to about seven lines and the banner pushes the top bar and the page down by roughly 190px. Arithmetic from the widget sizes; not run on a phone.  
  *Fix:* On phones stack a short line ('Not connected. Changes may not be saved.') above the button and put the rest behind 'Details'.
- **G02-P27** · CRM Insights KPI cards · `lib/features/admin/admin_crm_insights.dart:87`  
  Seven fixed-width 190px cards (widgets/admin_ui.dart:47); at 390px only one fits per row, leaving half the screen blank and pushing the tables seven cards down.  
  *Fix:* Responsive KPI strip, two per row on a phone.
- **G02-P31** · Connection warning banner ('Cannot reach the database…') · `lib/features/admin/firestore_health.dart:122`  
  At 390px a 152-character bold sentence shares one row with the button, wraps to about six or seven lines and pushes the whole console down.  
  *Fix:* Short headline with the detail beneath; button under the text on a phone.
- **G02-P37** · System Logs · `lib/features/admin/admin_logs.dart:171`  
  Each row is icon + title + a non-wrapping channel-and-time text; at 390px the title gets about half the row, and a notification's details print as a block of up to ten 11.5px lines. Rows cannot be collapsed.  
  *Fix:* Stacked row on a phone: title, status pill, time; details collapsed until opened.
- **G02-P43** · Supplier health · `lib/features/admin/admin_delivery.dart:310`  
  The supplier name shares a row with a non-wrapping list of service keys; a supplier with several services at 390px squeezes the name to nothing or overflows the row.  
  *Fix:* Services as wrapping chips under the name.
- **G03-P26** · Price summary (step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2213`  
  Estimate from the code, not seen on a phone. The exchange-rate row is a fixed Row: label, a 96-pixel box, and 'per quotation', with nothing flexible. Inside the page, panel and card paddings about 285 pixels remain on a 390-pixel phone and the row needs about 340, so the grey 'per quotation' caption runs over the card edge; the box itself stays usable. The discount row keeps a fixed 140-pixel box (line 2297) beside the dropdown.  
  *Fix:* Stack label over input below a breakpoint; no fixed-width rows.
- **G03-P28** · You have an autosaved draft for <customer> … (restore banner) · `lib/features/admin/quotation/admin_quotation_builder.dart:1132`  
  Estimate from the code. The restore banner is one Row: icon, sentence, 'Discard', 'Restore draft'. On a phone the two buttons take about 210 pixels and the three-line sentence is squeezed into about 100 pixels, running to a dozen short lines above the form. Both buttons stay reachable.  
  *Fix:* Text above, buttons below on narrow widths.
- **G03-P29** · Hotels (step: Hotel lines) · `lib/features/admin/quotation/admin_quotation_builder.dart:1674`  
  Paired fields never stack (`_fieldRow`, line 3064, always a Row). The hotel card puts three inputs in one row ('Rate (SAR)', 'Extra beds', 'Extra-bed rate / night (SAR)'): on a phone each is about 85 pixels wide, the long label wraps to three lines and the boxes no longer line up. Label columns are fixed at 170 pixels in the read-only rows and the traveller steppers (lines 3121, 3423).  
  *Fix:* Responsive form grid: two columns on desktop, one on phone.
- **G03-P30** · Step rail (numbered steps with the validity indicator) · `lib/features/admin/quotation/admin_quotation_builder.dart:3473`  
  On a phone the rail shows about two of up to seven steps and scrolls sideways with no arrow or fade to say so; it does not move to keep the open step in view after 'Next'.  
  *Fix:* Compact 'Step N of M' header with a step list on phone.
- **G04-P39** · Issued this session · `lib/features/admin/quotation/admin_quotation_bookings.dart:698`  
  Each issued-voucher row puts the voucher number, the scope pill and 'for MFLY-…' in one Row with no wrapping (lines 687-701); at about 390px the three do not fit and the text is clipped.  
  *Fix:* Stack the row on narrow screens.
- **G05-P23** · REQUESTS (tab) · `lib/features/admin/widgets/app_table.dart:200`  
  The table's action slot is the default 76px (the desk does not pass actionsWidth). With the inline send icon, the '...' menu and the 'Open' icon in it (about 40 + 40 + 32px on desktop density, more on touch) the slot is too narrow on rows that show the send icon. Worked out from the code, not seen on screen.  
  *Fix:* Size the action slot from its content, or keep only the menu and Open in the slot.
- **G06-P39** · Ticket details — {request number} · `lib/features/admin/admin_hotel_desk.dart:5423`  
  The fields are in fixed pairs. On a phone each is about 140px wide, so labels such as 'Depart date (YYYY-MM-DD)' and 'Return flight number' are cut, and the dialog title names only the request, not the supplier.  
  *Fix:* One column on narrow screens; title 'Flight details — {supplier}'.
- **G07-P61** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:656`  
  The 'Test as service' panel fixes its dropdown at 200px in a row, leaving about 90px for a 20-word sentence on a phone.  
  *Fix:* Stack the sentence above the dropdown on narrow screens.
- **G07-P70** · WhatsApp Templates · `lib/features/admin/admin_whatsapp_templates.dart:171`  
  Each panel header is one row holding the name, the id pill, the text 'Send on WhatsApp', a switch and a reset icon. On a phone the name is squeezed to a few characters and an ellipsis.  
  *Fix:* Name on its own line; the switch and menu below it on narrow screens.
- **G07-P79** · Twilio / WhatsApp Setup · `lib/features/admin/admin_twilio.dart:228`  
  The status sentence shares a row with the 'Send test message' button. On a phone the 27-word sentence is left about 80px and becomes a tall ribbon of text.  
  *Fix:* Stack the button under the sentence on narrow screens.
- **G07-P89** · My notifications · `lib/features/admin/admin_notify_matrix.dart:398`  
  Each row keeps two 92px tick columns, leaving about 75px for the event name on a phone, so the 36 event names wrap over three or four lines each; the channel name is repeated on every row.  
  *Fix:* One header row and compact toggles; or cards on phones.
- **G08-P27** · Bookings table (search 'Booking, customer, PNR, invoice…', Columns, Export) · `lib/features/admin/admin_booking_crm.dart:564`  
  The Status column is fixed at 132px and holds the status pill plus a READY pill in a row that cannot shrink. By the font sizes used, CONFIRMED + READY needs about 135px against 116px of room, so the second pill is drawn into the Services column (estimate from the code; not run).  
  *Fix:* Show readiness as a single combined badge or an icon inside the status pill.
- **G08-P41** · Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') · `lib/features/admin/booking_detail.dart:941`  
  'Travellers', 'Cost (PKR)' and 'Selling (PKR)' share one row. In a phone-width dialog each gets under 90px, so the labels are cut and a six-figure price barely fits.  
  *Fix:* Stack these fields one per row below about 480px.
- **G09-P27** · COSTING & PROFIT · `lib/features/admin/booking_costing.dart:88`  
  The header row is the 'COSTING & PROFIT' eyebrow (12px, letter-spacing 3, about 185px), the 'i' hint, a Spacer and 'Add a cost' (about 120px). In the booking detail AlertDialog at 390px the panel's inner width is roughly 230px, so the row overflows and 'Add a cost' is clipped.  
  *Fix:* Use Wrap or put the action below the title on narrow widths.
- **G09-P35** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports_panel.dart:202`  
  On a phone the period dropdown ('Booked: Booked last month') takes most of the row, squeezing the report title and description into a narrow column that pushes the table out of view under a 220px picker.  
  *Fix:* Stack title, description and filter vertically on narrow widths and make the picker a dropdown.
- **G10-P45** · Report table · `lib/features/admin/admin_finance.dart:3614`  
  The table has no horizontal scroll, so on a phone the six-column aging report or five-column cash book is squeezed into about 260px and every cell wraps.  
  *Fix:* Allow horizontal scroll with a pinned first column on narrow screens.
- **G11-P53** · Service Costing · `lib/features/admin/admin_finance_saas.dart:400`  
  Each costing row's trailing text ('Sell Rs ... · Cost Rs ... (3 lines)' and the margin) takes most of a phone's width and squeezes the item name to a few characters.  
  *Fix:* Stack sell/cost/margin under the name on narrow screens.
- **G12-P33** · New Lead · `lib/features/admin/admin_leads.dart:924`  
  Fields are laid out two per Row (name/phone, email/city, department/source). At 390px each field is about 130px and the non-expanded dropdowns can overflow with longer labels.  
  *Fix:* Single column under 600px.
- **G12-P43** · New campaign / Edit — <slug> · `lib/features/admin/admin_marketing.dart:1101`  
  The editor body is a fixed 560px high inside an AlertDialog; on a phone with the keyboard open, title + 560px + actions exceeds the screen.  
  *Fix:* Full-screen editor on phones with a sticky footer.
- **G12-P57** · The questions this page asks · `lib/features/admin/campaign_form_panel.dart:141`  
  The panel header is one Row: the eyebrow text, a pill ('EDITED FOR THIS CAMPAIGN'), a Spacer and 'Back to the default'. None is flexible, so in a phone-width dialog (about 294px of content) it overflows once the campaign has its own questions.  
  *Fix:* Wrap the header; put the pill and the reset button on their own line on phones.
- **G14-P26** · Brand Logo · `lib/features/admin/admin_settings.dart:342`  
  The two logo previews (light and dark) sit in a plain Row (admin_settings.dart:333) that cannot wrap. With the bundled logo (assets/images/logo.png, 1200×443) at height 56 each preview is about 152px + 32px padding, so the pair plus gap is about 384px, more than the roughly 326px of card content at a 390px screen: the Row overflows.  
  *Fix:* Wrap the previews so they stack on phones.
- **G14-P38** · AI TICKET EXTRACTION · `lib/features/admin/admin_email_ai.dart:362`  
  The 'AI TICKET EXTRACTION' heading, a Spacer and the status pill ('key saved · claude-sonnet-5') share one Row; at ~390px the two texts together are wider than the panel.  
  *Fix:* Put the status badge on its own line under the heading on narrow widths (Wrap).
- **G14-P51** · Column mapping — <name> · `lib/features/admin/admin_sheets.dart:692`  
  Each mapping row has a fixed 160px label column; on a phone the dropdown beside it is very narrow and long header names are cut.  
  *Fix:* Stack label above dropdown under 600px.

### minor · error-state (28)

- **G01-P5** · Notifications · `lib/features/admin/admin_dashboard.dart:637`  
  'Mark all read' fires one write per alert without waiting and closes the dialog straight away; a tap on a row does the same. If a write fails nothing is shown and the red count on the bell simply stays. Rated minor: the rules allow every staff member this exact update (firestore.rules:575-577), so a failure needs a lost connection.  
  *Fix:* Wait for the writes, dim the rows in place, and show a short message if some could not be marked.
- **G02-P11** · Dashboard · `lib/features/admin/admin_dashboard_home.dart:46`  
  'Try again' only recalculates the combined leads value; the button never re-opens the two private streams underneath it (admin_providers.dart:213 and :226), so pressing it shows the same message again with no sign it did anything. In the commonest case — a login with no lead access (G02-P10) — retrying cannot help at all. CRM Insights does the same (admin_crm_insights.dart:34).  
  *Fix:* Retry re-subscribes the underlying streams and shows a busy state on the button.
- **G02-P22** · TEAM ACTIVITY — TODAY · `lib/features/admin/admin_crm_insights.dart:29`  
  If the activity feed is still loading or fails, 'Actions today' reads 0 and the panel says 'No CRM activity yet today.' The manager concludes the team did nothing. Severity corrected from major: the same feed is opened by the Dashboard, which every login lands on (admin_dashboard_home.dart:32), and any staff login may read it (firestore.rules:1077), so it has normally arrived before CRM Insights is opened; the false zero needs a dropped stream or a very quick click.  
  *Fix:* Loading and error states for the tile and the panel, like the lead data above them.
- **G02-P48** · Dashboard · `lib/features/admin/widgets/admin_ui.dart:374`  
  When a read fails for a reason other than access, the plain sentence 'A connection problem, not lost data.' is followed by the raw exception text — a bracketed system code and an engineer's message. Seen on the Dashboard, CRM Insights and all four System Logs tabs, which all use the shared AsyncSection (the shared component is also recorded in the design-system audit).  
  *Fix:* Plain sentence and 'Try again' only; the raw text behind a 'Technical detail' disclosure.
- **G03-P24** · Pick from masters (rate picker on every line card) · `lib/features/admin/quotation/admin_quotation_builder.dart:3278`  
  When the load fails with the general message the note reads 'Masters could not load (Could not load the rate masters. You can still type each line by hand.). You can still type each line by hand.' The sentence is doubled inside brackets.  
  *Fix:* One sentence, one 'Try again' link.
- **G03-P46** · Payments & review (last step) · `lib/features/admin/quotation/admin_quotation_builder.dart:2735`  
  When the PDF cannot be built after a successful save, the warning doubles itself. The adapter's message is 'The PDF could not be rendered on this device. Tap Save PDF to Drive to try again.' (lib/features/admin/quotation/quotation_adapter.dart:1437) and the builder wraps it, so staff read: 'Saved, but the PDF could not be rendered: The PDF could not be rendered on this device. Tap Save PDF to Drive to try again.. Tap Save PDF to Drive to try again.'  
  *Fix:* One sentence, with the 'Save PDF to Drive' action as a button inside the warning.
- **G04-P33** · Pick a confirmed quotation (voucher picker) · `lib/features/admin/quotation/admin_quotation_bookings.dart:502`  
  Any failure loading the picker is caught without detail (catch (_) at line 497) and shown as one amber line with no Retry; staff must leave the tab and come back to try again.  
  *Fix:* Add a Retry link and keep the typed-number fallback.
- **G04-P51** · Stored-PDF actions (Preview PDF / Print PDF / Download PDF / WhatsApp / Copy li… · `lib/features/admin/quotation/quotation_pdf_actions.dart:134`  
  Preview, Print, Download, WhatsApp and Email all hand a link to the browser and never check the result; if the browser blocks the new tab or no mail program is set up, nothing happens and nothing is said. Only 'Copy link' confirms ('PDF link copied').  
  *Fix:* If the link could not be opened, say so and offer 'Copy link' instead.
- **G05-P25** · Central Leads register · `lib/features/admin/admin_hotel_desk.dart:995`  
  On any error the test-row message is 'The Gateway refused it: <error>. Nothing was written.' When the Gateway is only slow, adminGateway stops watching after 90 seconds (lib/data/admin_api.dart:234) and its own error text is 'Still running ... It has NOT failed: check again shortly, do not re-click.' (lib/data/admin_api.dart:108). Staff then read 'refused', 'has NOT failed' and 'Nothing was written' in one red box, while the row may still land. The six-minute timeout at line 978 never applies.  
  *Fix:* When the answer is 'still running' say 'No answer yet - check the sheet for <row id> before sending another'; keep 'Nothing was written' for real refusals.
- **G05-P45** · <request number> — <customer name> (request dialog) · `lib/features/admin/admin_hotel_desk.dart:3882`  
  When the request disappears while its dialog is open (deleted by a colleague, or pushed out of the newest 400), the dialog builder returns the 'This request is no longer on the desk' message directly (lines 3879-3885), not inside the dialog card: no white surface, no title bar, no close button. The message says 'Go back to the queue' but offers no button to do it. The loading and error branches (lines 3869-3875) are drawn the same way; they are rarely reached because the desk only opens a request after the queue has loaded.  
  *Fix:* Render loading, error and not-found inside the same dialog frame, with a 'Back to the queue' button.
- **G06-P22** · Ask the vendor to book / Tell the vendor to issue · `lib/features/admin/admin_hotel_desk.dart:4475`  
  On failure the message is 'Issue request failed: ' plus the server's text. It does not say whether the supplier's sheet was already updated, so staff cannot tell whether to retry or to phone. When the wait simply runs out, the same heading is put in front of a message that says the opposite (G06-P82).  
  *Fix:* State what is known ('Nothing was sent' or 'The sheet may have been updated — check before retrying') in plain words.
- **G06-P36** · Quotation emailed / Email not sent · `lib/features/admin/admin_hotel_desk.dart:5030`  
  The failure dialog shows the exception text with only the word 'Exception: ' removed, so staff may read a server or network error string.  
  *Fix:* Map failures to a short reason and what to do next.
- **G06-P50** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5964`  
  Failures across the tab print the raw exception after a short prefix: 'Could not delete: …', 'Could not migrate: …' (:5537), the sync error (:5770), 'Nothing was saved: …' (:6522, :8015).  
  *Fix:* Plain-language error messages with the technical detail available to copy.
- **G07-P8** · New procurement request · `lib/features/procurement/new_request_dialog.dart:262`  
  A failed save shows the database's own exception text after 'Could not save:'.  
  *Fix:* Say what happened and what to do ('Could not reach the server. Your entries are still here — try again.').
- **G07-P26** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:832`  
  A failed save shows only the raw exception text in a red bar, with no sentence saying what failed or what to do.  
  *Fix:* 'Could not save these settings. Nothing was changed. <reason in plain words>' with a Retry.
- **G07-P56** · Delete this template? · `lib/features/admin/admin_wa_vendor_templates.dart:877`  
  The delete has no error handling and no confirmation message: on success the row quietly disappears, on failure nothing happens at all.  
  *Fix:* 'Template deleted' on success; an explained error on failure.
- **G07-P62** · Template preview · `lib/features/admin/admin_wa_vendor_templates.dart:158`  
  If the preview cannot be fetched, the exception text is printed as the third value and the first two stay as '…' for good; there is no retry.  
  *Fix:* A normal error state with 'Try again'.
- **G08-P54** · Add booking · `lib/features/admin/booking_quick_add.dart:674`  
  A failed save keeps the form open, which is right, but ends the message with the raw exception text.  
  *Fix:* Translate the common causes (no connection, no permission) and keep the technical text behind 'Details'.
- **G09-P16** · Document viewer (dialog titled with the file name) · `lib/features/admin/booking_documents_panel.dart:290`  
  Clicking 'Open' gives no sign anything is happening while the file downloads; on failure staff get a raw Firebase exception string.  
  *Fix:* Open the viewer at once with a loading state, and on failure say 'Could not load this file. Check your connection and try again.' with Retry.
- **G09-P17** · DOCUMENTS · `lib/features/admin/booking_documents_panel.dart:69`  
  A load failure prints the raw exception text in red above a checklist that then shows everything as missing.  
  *Fix:* Replace the checklist with an explained error and a Retry button.
- **G09-P20** · Upload a document (system file chooser 'Images & PDF') · `lib/features/admin/booking_documents_panel.dart:263`  
  The assignee notification is sent after the success toast and outside any error handling; if it fails nobody is told the assignee was not notified.  
  *Fix:* Guard the notification and show a quiet warning if it could not be sent.
- **G09-P41** · Document viewer (dialog titled with the file name) · `lib/features/admin/booking_documents_panel.dart:295`  
  If the stored file is missing (blob returns ''), the viewer still opens and shows the same PDF icon as a real PDF, with the file name and size. Nothing says the file could not be found.  
  *Fix:* An explained 'This file could not be found' state with who to ask; same blob read.
- **G11-P19** · Invoice / Official Receipt · `lib/features/admin/admin_invoices.dart:572`  
  If the open document disappears from the loaded list (another user deletes it while it is open) the dialog renders nothing: the screen dims with no content and no close button; only a tap on the dimmed area closes it. The dialog is only opened from loaded rows, so 'still loading' and 'outside the 250 window' cannot happen. Severity corrected from major.  
  *Fix:* Show a loading state, then 'This document is no longer available' with a Close button.
- **G11-P48** · Tax & Charges · `lib/features/admin/admin_finance_saas.dart:797`  
  A failed save on Tax & Charges or Document Branding prints the raw exception after 'Nothing was saved:'.  
  *Fix:* Translate permission and network errors into plain sentences via the shared guarded write.
- **G12-P23** · Campaign Google Sheet · `lib/features/admin/campaign_routing_panel.dart:96`  
  A failed 'Create campaign sheet' shows the raw exception text in red under the buttons.  
  *Fix:* Plain message ('Could not create the sheet — try again or ask an admin') with details collapsed.
- **G13-P48** · Content list (generic: Add button, rows with Hide from site / edit / delete ico… · `lib/features/admin/admin_content_cms.dart:297`  
  When a content list fails to load, staff read the database collection id: 'Could not load the docRequirements list', 'the botRules list', 'the faqs list'. _CrudList passes no onRetry to AsyncSection (lines 295-297), so there is no 'Try again' button either; the only way out is reloading the whole console.  
  *Fix:* Plain names per list ('the booking documents', 'the automatic replies') and a Try again button, as Packages and Group Tickets already have.
- **G14-P39** · Email & AI Setup · `lib/features/admin/admin_email_ai.dart:130`  
  A failed vault save shows the raw exception text after 'Save failed:'.  
  *Fix:* Plain message ('Could not save — check your connection and try again') with details collapsed.
- **G14-P47** · Sheet connection row · `lib/features/admin/admin_sheets.dart:340`  
  The row subtitle (11.5px) joins campaign, department, counts, last sync and the error into two lines with ellipsis, so the actual sync error is usually cut off.  
  *Fix:* Show the error on its own line with 'Show details'.

### minor · form-validation (28)

- **G01-P18** · Sign in · `lib/features/admin/admin_screen.dart:216`  
  Neither field is checked before the request is sent and neither is marked required; the person learns about an empty or mistyped email only after a round trip. 'Forgot password?' has no busy state, so it can be pressed several times, and its confirmation is a snackbar at the bottom of the page, away from the form.  
  *Fix:* Inline checks on both fields, a busy state on 'Forgot password?', and the 'reset link is on its way' message shown inside the form.
- **G03-P35** · Type & customer (step 1) · `lib/features/admin/quotation/admin_quotation_builder.dart:1465`  
  Dates are not checked against each other: a return date before take-off gives a negative 'Trip days'; check-out before check-in is accepted on a hotel line; any date from 2020 to 2100 can be chosen, including years in the past (line 3096).  
  *Fix:* Inline 'Return must be on or after take-off' and a sensible range.
- **G04-P36** · VOUCHERS · `lib/features/admin/quotation/admin_quotation_bookings.dart:577`  
  The number box has no label inside, no required mark and no format check; its grey hint looks like a filled-in value (see test/goldens/phase1-vouchers-tab.png). Errors, including the server's own ('No booking found for …'), appear under the button, not at the field.  
  *Fix:* Label and validate the field inline, look the number up before enabling 'Issue voucher', and show errors at the field.
- **G06-P68** · Revoke this vendor's access? · `lib/features/admin/admin_hotel_desk.dart:7168`  
  'Revoke access' does not check that there is an email first ('Re-share' does, :7150). With no email the dialog reads ' loses the sheet immediately.' and with a contact name it reads 'Mr Ahmed loses the sheet immediately.'; confirming sends that value to the gateway.  
  *Fix:* Disable 'Revoke access' with the reason until an email is on file.
- **G06-P69** · Vendor's code · `lib/features/admin/admin_hotel_desk.dart:6585`  
  The code box accepts anything. An empty code closes the dialog silently (:6597); a short one is sent to the server and comes back as 'Not verified: …' in a snackbar behind the form.  
  *Fix:* Six-digit input with inline validation and the result shown beside it.
- **G07-P9** · New procurement request · `lib/features/procurement/request_intake.dart:66`  
  Yes/no answers, trip type, cabin, urgency, entry type and all the head counts are free-text boxes with the choices written in the hint ('yes / no', 'one-way / return / multi'). Whatever is typed, including typos, goes to the supplier's sheet.  
  *Fix:* Use choice chips, dropdowns and number steppers; keep the stored values and keys the same.
- **G07-P69** · WhatsApp Templates · `lib/features/admin/admin_whatsapp_templates.dart:62`  
  Clearing a message and saving does not save it blank: the default wording is stored instead, without notice. A mistyped placeholder such as '{name}' is not flagged and would be sent as typed.  
  *Fix:* Say 'Empty messages use the standard wording' under the field and highlight unknown placeholders.
- **G07-P75** · Twilio / WhatsApp Setup · `lib/features/admin/admin_twilio.dart:64`  
  All checks run only on 'Save to secure vault' and each is a snackbar, one at a time. No field is marked required or shows its own error, and the CEO number is not checked at all.  
  *Fix:* Inline validation per field, with the button disabled until the form is valid.
- **G08-P44** · Why is this not required? · `lib/features/admin/booking_detail.dart:699`  
  In 'Why is this not required?', pressing 'Mark not required' with an empty reason closes the dialog and changes nothing, with no message. Staff think the task was waived.  
  *Fix:* Keep the rule, but disable the button until a reason is typed and mark the field required.
- **G09-P19** · Upload a document (system file chooser 'Images & PDF') · `lib/features/admin/booking_documents_panel.dart:94`  
  'Upload another document' never asks what the file is; it is listed under ALSO ON FILE by its file name, e.g. 'IMG_20261203_1042.jpg'.  
  *Fix:* Ask for a short name (prefilled with the file name) before uploading a loose document.
- **G09-P25** · Add a cost · `lib/features/admin/booking_costing.dart:286`  
  Typing '12,000' or '1500.50' is rejected with the same long message used for a missing description ('A cost needs a description and a whole number of rupees…'), only after pressing Add.  
  *Fix:* Validate each field inline, accept thousands separators, and say exactly which field is wrong.
- **G11-P45** · Add Finance User / <email> · `lib/features/admin/admin_finance_saas.dart:1487`  
  Pressing 'Save' without choosing a staff member does nothing and shows nothing.  
  *Fix:* Inline 'Choose a staff member' error on the field.
- **G11-P49** · New Charge / Edit Charge · `lib/features/admin/admin_finance_saas.dart:845`  
  Saving a charge without a name does nothing visible; a non-numeric percentage is silently saved as 0%.  
  *Fix:* Inline validation on both fields.
- **G11-P54** · Costing — <item> · `lib/features/admin/admin_finance_saas.dart:592`  
  A cost typed as '12,500.50' or with letters is saved as 0 without warning; the margin then looks better than it is.  
  *Fix:* Validate each amount inline as a whole rupee number.
- **G11-P65** · Costing — <item> · `lib/features/admin/admin_finance_saas.dart:588`  
  A cost line with only an amount typed as '12,500' (no item text) is counted in the dialog's 'Total cost' and margin (totalOf strips commas, :481) but dropped on 'Save Costing', because the keep-test at :587-588 parses without stripping commas. The saved cost is lower than what the dialog showed, with 'Costing saved.'. [added on verification]  
  *Fix:* One parser for display and save; require an item name or show the line as incomplete.
- **G12-P32** · New Lead · `lib/features/admin/admin_leads.dart:972`  
  Name and phone are checked only on 'Add Lead' and reported in a snackbar at the bottom of the page, not under the field; there is no busy state on the button while the write runs.  
  *Fix:* Inline errors under the fields and a busy state on 'Add lead'.
- **G12-P38** · Campaign routing · `lib/features/admin/campaign_routing_panel.dart:285`  
  'Max vendors per request' and 'Reply deadline (hours)' accept any text; '3 vendors' or '48h' silently become 0, meaning 'use the global limit'.  
  *Fix:* Number-only inputs with an inline error.
- **G12-P54** · New campaign / Edit — <slug> · `lib/features/admin/admin_marketing.dart:915`  
  The editor's 'Slug (/promo/...)' is silently rewritten on Save: 'Umrah Offer!' becomes 'umrah-offer-'. There is no length or format check, unlike Duplicate (line 471). The operator only learns the real ad address from the success message.  
  *Fix:* Check the address as it is typed and show the final /promo/ link under the field.
- **G12-P55** · New campaign / Edit — <slug> · `lib/features/admin/admin_marketing.dart:862`  
  A reward tier typed as '10+' or '10 tickets' saves as 0 tickets, and a tier whose 'Benefit' is blank is dropped on Save (line 860), both without a word.  
  *Fix:* Number-only 'Tickets' input with an inline error; warn before dropping an incomplete tier.
- **G13-P37** · New Review (edit: Edit Review) · `lib/features/admin/admin_content_cms.dart:555`  
  'Stars (1–5)' is a free text box: 'four' or '' saves 5 stars, '9' saves 5, with no message.  
  *Fix:* Five-star picker.
- **G14-P11** · Create User / Edit <email> · `lib/features/admin/admin_staff.dart:847`  
  Name, email and password-length errors appear only after pressing Save, as a snackbar at the bottom of the page behind the dialog's dim barrier, not under the field. (The mobile number does validate inline.)  
  *Fix:* Inline errors under 'Full name *', 'Email *' and the password field as the user leaves each field.
- **G14-P16** · Currency Rates · `lib/features/admin/admin_settings.dart:53`  
  Typing '280 PKR' or '280,5' makes tryParse return null and the value is quietly dropped from the save; the snackbar still says 'Currency rates saved — live on the site.'  
  *Fix:* Numeric-only inputs with an inline error for anything that is not a positive number.
- **G14-P24** · Marketing & Tracking · `lib/features/admin/admin_settings.dart:766`  
  Format problems with the Pixel or GTM ID appear only after Save, as a red snackbar, not under the field.  
  *Fix:* Inline field errors as the user types or leaves the field.
- **G14-P36** · AI TICKET EXTRACTION · `lib/features/admin/admin_email_ai.dart:390`  
  The AI model is a free-text field; a typo is saved to the vault without any check and ticket reading then fails later on the Procurement Desk.  
  *Fix:* Offer a short list of supported models (Advanced) or validate before saving.
- **G14-P37** · COMPANY MAILBOX (SMTP) · `lib/features/admin/admin_email_ai.dart:90`  
  A non-numeric port is silently replaced with 465 when saving.  
  *Fix:* Numeric field with an inline error.
- **G14-P50** · Connect Google Sheet / Edit "<name>" · `lib/features/admin/admin_sheets.dart:582`  
  A bad sheet link or missing name is reported only after 'Save connection', as a snackbar under the dialog barrier, not under the field.  
  *Fix:* Inline error under 'Google Sheet link *' as soon as the link cannot be parsed.
- **G14-P57** · WhatsApp & Push Notifications · `lib/features/admin/admin_settings.dart:567`  
  The CEO number is free text saved exactly as typed (admin_settings.dart:693). The staff editor checks and normalises mobile numbers inline ('Will be saved as +92…'); this field, which every alert depends on, does not, so a typo silently stops CEO WhatsApp alerts (the server drops a number it cannot normalise).  
  *Fix:* Use the same phone check and 'Will be saved as …' helper as the staff editor.
- **G14-P58** · COMPANY MAILBOX (SMTP) · `lib/features/admin/admin_email_ai.dart:101`  
  Every save of the mailbox panel requires the mailbox password, even to change only the 'Sender display name', and the host, port and address fields are saved from the hard-coded defaults if left untouched. An admin who does not know the password cannot change the sender name.  
  *Fix:* Show what is saved; let each field be changed on its own, asking for the password only when the mailbox itself changes.

### minor · hierarchy (18)

- **G01-P26** · Notifications · `lib/features/admin/admin_dashboard.dart:764`  
  Each alert's second line packs message, department, time and 'tap to open' into two lines of 10.5px text joined by dots; with a long message the time and the 'tap to open' hint are cut off. The list stops at the newest 120 (owner) or 60 + 60 (staff) with no way to see older ones and no day headings.  
  *Fix:* Message on its own line, time right-aligned, day headings, an explicit 'Open' link and a 'Show older' control.
- **G02-P29** · CRM Insights · `lib/features/admin/admin_crm_insights.dart:76`  
  No period filter and no primary action; four long tables stacked, so reaching 'Staff performance' means scrolling past three others. 'Today' is the only time slice.  
  *Fix:* Header with period filter and Export; tables as tabs.
- **G02-P44** · DELIVERY (Procurement Desk tab) · `lib/features/admin/admin_delivery.dart:213`  
  Three lists stacked in one long scroll — every supplier, 50 send-outs, 40 reads — with no summary, no counts and no 'problems only' filter (System Logs has one). It shows 50 of the 200 send-outs loaded without saying.  
  *Fix:* Summary strip (reachable / failing / not set up), 'Problems only' filter, 'Showing 50 · Load more'.
- **G02-P49** · INTERNAL QUEUE (System Logs tab) · `lib/features/admin/admin_logs.dart:423`  
  On INTERNAL QUEUE the row title is the entire WhatsApp message in bold 13px with no line limit; whether it went ('sent' / 'queued') is small grey text at the far right. The screen becomes a stack of bold paragraphs in which the one thing the owner came for is the least visible.  
  *Fix:* Title is the first line (two-line limit), status is a pill, the full message opens on expand.
- **G02-P50** · System Logs · `lib/features/admin/admin_logs.dart:109`  
  Nothing says how many failures there are or in which ledger: the four tab labels carry no count and there is no summary line. To answer 'did anything fail today' the owner must switch 'Failures only' on and open each of the four tabs in turn.  
  *Fix:* A failure count on each tab, from the rows already loaded, and a one-line summary above the tabs.
- **G03-P34** · New quotation — what are you quoting? · `lib/features/admin/quotation/quotation_new_flow.dart:225`  
  The first popup has two ways forward that disagree: tapping a card moves on at once, while 'Continue' moves on with 'Umrah Full Package', which is pre-selected. A staff member who presses 'Continue' without choosing gets a full Umrah package builder. The third progress dot, 'Build quotation', never lights in the popup.  
  *Fix:* Nothing pre-selected, 'Continue' off until a card is chosen, or cards only.
- **G04-P63** · Quotations · `lib/features/admin/quotation/admin_quotation_list.dart:442`  
  [added on verification] The header gives the title half the width and the controls the other half (SectionToolbar, lib/features/admin/widgets/admin_ui.dart:323-328). Three filters, Refresh and the button do not fit in that half at 1440px, so 'New quotation' drops to a second line and sits in the middle of the page under the filters, about twice the height of the controls above it (test/goldens/phase1-list-rows.png). The one primary action is neither at the top right nor lined up with anything.  
  *Fix:* Primary button fixed at the top right of the page header; filters in their own bar under the KPI strip.
- **G05-P58** · Procurement Desk · `lib/features/admin/admin_hotel_desk.dart:2385`  
  Tabs are in capitals ('REQUESTS', 'VENDORS', 'DELIVERY', 'HOTELS') in the older gold-underline style; the desk chips above them ('All desks', 'Hotels', ...) look like page-wide filters but only affect REQUESTS and VENDORS (line 2497), not DELIVERY or HOTELS.  
  *Fix:* Sentence-case tabs from the shared tab component; put each filter inside the tab it filters.
- **G06-P30** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:4757`  
  Availability, room type, meal plan, validity, the supplier's notes and the sync time are joined into one sentence with dots (:4751-4757). 'NOT available' — the fact that disables Approve — is just the first words of that sentence, in the same grey.  
  *Fix:* Show availability as a badge and the other facts as labelled items; show validity with the shared validity indicator.
- **G06-P49** · VENDORS · `lib/features/admin/admin_hotel_desk.dart:5748`  
  Each row has up to five icon-only buttons in a line (a tooltip is their only label), with the red delete icon next to edit; clicking the row itself does nothing, unlike the REQUESTS table where a row opens. There is no search, sort or status filter on the list.  
  *Fix:* Row click opens the vendor; other actions in a row menu with Delete last and separated; add search and filters.
- **G07-P30** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:734`  
  The warning for 'Email the customer when a rate is approved' is drawn at the very bottom of the scroll, below two more switches and their fields, so it is off screen when the switch is turned on.  
  *Fix:* Put the warning directly under the switch it belongs to.
- **G07-P90** · My notifications · `lib/features/admin/admin_dashboard.dart:624`  
  A person's own notification choices are reachable only through the bell, then a small unlabelled icon in the corner of the 'Notifications' dialog, whose tooltip ('What I get notified about') differs from the dialog's title ('My notifications').  
  *Fix:* A 'My notifications' entry in the profile menu, same name everywhere.
- **G08-P24** · Booking CRM · `lib/features/admin/admin_booking_crm.dart:296`  
  The number beside the title is all bookings the user can see, while the list below opens on 'Needs attention' and the table prints its own 'N rows'. Two different counts with no labels.  
  *Fix:* Label the header count ('128 bookings') and show 'Showing 9 that need attention' above the table.
- **G08-P29** · Bookings table (search 'Booking, customer, PNR, invoice…', Columns, Export) · `lib/features/admin/admin_booking_crm.dart:360`  
  Clicking a row opens Quick view, not the booking. Opening the booking takes a second click on 'Open', or the small 15px 'open in new' icon at the far right of the row, which looks like it opens a new tab.  
  *Fix:* Row click opens the booking; keep the peek on a labelled eye icon or keyboard shortcut.
- **G10-P41** · Finance Dashboard · `lib/features/admin/admin_finance.dart:269`  
  The dashboard has no title and no primary action, the eight tiles cannot be clicked through to the screen behind them, and 'Net profit · this month' keeps its gold icon when the month is a loss (only parentheses show it).  
  *Fix:* Give the page a header, make each tile a link, and colour profit/loss by sign.
- **G10-P57** · New <voucher type> (e.g. 'New Sale Invoice') · `lib/features/admin/admin_finance.dart:964`  
  The voucher date is an outlined button showing only a calendar icon and '3 Dec 26', with no 'Date' label, above the customer field. Staff can miss that it is the posting date and that it defaults to today.  
  *Fix:* A labelled 'Voucher date' field in the form, like every other field.
- **G14-P29** · WhatsApp & Push Notifications · `lib/features/admin/admin_settings.dart:672`  
  A seven-line paragraph under the chips explains that muting 'Everything else' silences booking alerts; the trap is real but the warning is buried in grey small print and hard-codes 'the nineteen above'.  
  *Fix:* Put a short inline warning on the 'Everything else' chip itself and drop the hard-coded count.
- **G14-P45** · Google Sheets Integration · `lib/features/admin/admin_sheets.dart:222`  
  A legacy-only 'Add API key' / 'API key set' button sits in the main toolbar beside 'Sync all now' and 'Connect Sheet', although the dialog itself says Gateway sheets never need it.  
  *Fix:* Move it into an 'Advanced' overflow menu.

### minor · other (17)

- **G03-P42** · Who is this quotation for? · `lib/features/admin/quotation/quotation_new_flow.dart:534`  
  The traveller plus and minus buttons in the popup are small (16-pixel icons, compact density) and have no tooltip or spoken label; the builder's own steppers are 48 pixels with 'One less' / 'One more'.  
  *Fix:* One shared number stepper with 44-pixel targets and labels.
- **G03-P50** · Type & customer (step 1) · `lib/features/admin/quotation/admin_quotation_builder.dart:3147`  
  Traveller counts can only be changed one at a time with the minus and plus buttons, in the popup (lib/features/admin/quotation/quotation_new_flow.dart:533-545) and on step 1; the number between them is plain text, not a box. A group of 45 pilgrims is 43 taps on plus, and there is no upper limit or way to type the figure.  
  *Fix:* A number stepper whose value can also be typed.
- **G05-P44** · <request number> — complete submission · `lib/features/admin/admin_hotel_desk.dart:3648`  
  The close icons of the complete-submission dialog and the request dialog (line 3939) have no tooltip or label, and the image viewer (line 3739) has no title and no close control at all; it closes only by clicking outside.  
  *Fix:* Shared dialog header with a labelled close button; shared lightbox with a close button.
- **G07-P87** · Notification events · `lib/features/admin/admin_notify_matrix.dart:101`  
  The close button is an icon with no tooltip or label, the only icon button in this group without one.  
  *Fix:* Add 'Close'.
- **G09-P26** · COSTING & PROFIT · `lib/features/admin/booking_costing.dart:175`  
  Amounts read 'PKR 1245000' with no thousands separators, in the panel's lines and its three totals.  
  *Fix:* Use the shared PKR formatter ('PKR 1,245,000') and right-align amounts.
- **G10-P38** · Vouchers · `lib/features/admin/admin_finance.dart:557`  
  The date-filter tooltip promises 'long-press to clear', but the button has no long-press handler; clearing is a separate small cross.  
  *Fix:* Use a date-range chip with a visible clear (x) and drop the long-press instruction.
- **G10-P44** · Report table · `lib/features/admin/admin_finance.dart:3641`  
  In every ledger and report, figures are left-aligned like text, 'TOTAL' rows look like ordinary rows, and negatives show as '-1,234' while the rest of the console writes '(Rs 1,234)'.  
  *Fix:* Right-align numeric columns with tabular figures, bold the totals, and use the shared negative format.
- **G10-P49** · Vouchers · `lib/features/admin/admin_finance.dart:474`  
  Search matches the raw amount, so '12500' finds a voucher but '12,500', as it is printed on the row, finds nothing.  
  *Fix:* Strip commas and 'Rs' from the query before matching amounts.
- **G10-P59** · Customers · `lib/features/admin/admin_finance.dart:1529`  
  The Customers/Vendors search compares the phone exactly as typed and as stored, so '03001234567' does not find a party saved as '0300-1234567' or '+92 300 1234567'. The voucher form's party search normalises digits (993-998) and does find it, so the same lookup works in one place and not the other.  
  *Fix:* Use the same normalised name/phone matching as the voucher form's party search.
- **G11-P57** · Bank Reconciliation · `lib/features/admin/admin_reconcile.dart:54`  
  The list shows every entry ever posted to the account, with no statement date or period; on a busy bank account staff scroll through years of entries to find this month's.  
  *Fix:* Add a statement date and a 'Hide reconciled' filter; ticks keep working as today.
- **G12-P39** · Campaign routing · `lib/features/admin/campaign_routing_panel.dart:350`  
  The 'Assign to' picker is a wall of email-address chips sorted by email, with no names or departments. The first one ticked becomes the owner; the label above says so ('Assign to · <email> owns it'), but un-ticking and re-ticking changes who owns the lead with no other cue.  
  *Fix:* People picker with name and department, the owner marked explicitly.
- **G12-P56** · Campaign Google Sheet · `lib/features/admin/campaign_routing_panel.dart:451`  
  The 'Sheet ID' field's key is built from the sheet id itself, and every keystroke updates the id, so the field is rebuilt as a new widget on each character and loses focus. Typing an id by hand stops after one character; only pasting works.  
  *Fix:* Key the field on something stable and update the id on change.
- **G13-P44** · AI Bot (tab) — Assistant on the website / Automation rules · `lib/features/admin/admin_content_cms.dart:210`  
  Bot automation rules live in a fixed 420px box inside a scrolling page, so the list scrolls inside the page scroll; on a phone the box can take most of the screen.  
  *Fix:* Let the rules list grow with the page.
- **G13-P45** · Content list (generic: Add button, rows with Hide from site / edit / delete ico… · `lib/features/admin/admin_content_cms.dart:301`  
  Content lists cannot be reordered (no move action; order is the creation time), and the empty state is a single grey sentence with the Add button far away at the top right.  
  *Fix:* Designed empty state with its own 'Add' button and drag-to-reorder writing the existing order field.
- **G14-P31** · Coming next · `lib/features/admin/admin_settings.dart:396`  
  The last card promises 'Currency rates & multi-language content' and 'Payment gateway settings (PayFast card payments)' as coming next. Currency rates already have their own card on this page and the PayFast 'Card payments' switch is in Bank Transfer Details; only multi-language content does not exist. The card reads as stale.  
  *Fix:* Remove the card.
- **G14-P52** · Sheet connection row · `lib/features/admin/admin_sheets.dart:367`  
  For users without sheets.manage, 'Column mapping', 'Edit' and 'Remove' are greyed out but their tooltips do not say why (Test and Sync do explain the missing permission).  
  *Fix:* Hide actions the user cannot use, or give every disabled one the same 'Needs … permission' tooltip.
- **G14-P54** · Google Sheets API key · `lib/features/admin/admin_sheets.dart:450`  
  The Google Sheets API key is shown in clear text in the dialog, pre-filled from settings.  
  *Fix:* Mask it with a show/hide toggle.

### minor · accessibility-contrast (14)

- **G02-P5** · KPI card (DashboardKpiCard) · `lib/features/admin/dashboard/dashboard_kpi_card.dart:69`  
  The KPI label — the only thing that says which number is which — is 10px uppercase in #6D94BA at 90% opacity on white, roughly 3:1.  
  *Fix:* Label at 12px or more in the secondary text colour, 4.5:1 or better.
- **G02-P21** · Greeting banner ('Good morning, <first name>') · `lib/features/admin/admin_dashboard_home.dart:207`  
  Small type throughout these screens: 9px department badge, 9.5px table headings (admin_crm_insights.dart:247), 10.5px activity lines, 11px timestamps and supplier details. Hard to read at laptop distance.  
  *Fix:* 12px minimum for anything staff must read; type sizes from the scale, not literals.
- **G06-P29** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:4716`  
  'BEST VALUE', 'CHEAPEST' and the read-status badges are set at 8.5px (also :4738, :5358), and the cost and margin line at 10.5px (:4944). These carry the comparison's verdict and are the smallest text on the screen.  
  *Fix:* Use the badge component at the standard caption size (11-12px) with checked contrast.
- **G06-P75** · HOTELS · `lib/features/admin/admin_hotel_desk.dart:7928`  
  The pencil on each hotel row is the only IconButton in this range with no tooltip or label (11 of 12 have one).  
  *Fix:* Label it 'Edit'.
- **G08-P39** · SERVICES · `lib/features/admin/booking_detail.dart:620`  
  A service row is edited by clicking anywhere on it; the pencil at the end is a picture, not a button, with no label or tooltip. View-only staff see the same row with nothing to say why it does not respond.  
  *Fix:* An explicit 'Edit' button with a tooltip and keyboard focus on each service card.
- **G08-P43** · Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') · `lib/features/admin/booking_detail.dart:1007`  
  Four of the eight icon-only buttons in these files have no tooltip or label: the calendar button in the service dialog, the delete-deadline bin (booking_detail.dart:1064), the calendar button in Add booking (booking_service_form.dart:196) and the X that closes Add booking (booking_quick_add.dart:214). The date rows also look like fields but only the 15px icon responds.  
  *Fix:* Every icon button gets a tooltip and a semantic label; make the whole date field clickable.
- **G09-P28** · Booking reports · `lib/features/admin/booking_reports_panel.dart:109`  
  The dialog's close X has no tooltip or accessible label.  
  *Fix:* Add tooltip 'Close'.
- **G09-P36** · COSTING & PROFIT · `lib/features/admin/booking_costing.dart:83`  
  Essential rules (who can see costing, that nothing posts to the ledger, that uploads never delete, which bookings the calendar leaves out) sit only in 'i' tooltips that appear on hover or long-press; 5 InfoHints across these files. A new staff member never sees them.  
  *Fix:* Move essential rules into visible helper text in the redesign; keep tooltips for extra detail only.
- **G10-P35** · Customers · `lib/features/admin/admin_finance.dart:1678`  
  Three icon buttons have no tooltip or label: the party edit pencil (1673), the cost-line remove cross (2676) and the account edit pencil (2848). Screen readers announce nothing and hover gives no hint.  
  *Fix:* Give every icon button a tooltip ('Edit customer', 'Remove cost line', 'Edit account').
- **G10-P60** · KPI card · `lib/features/admin/admin_finance.dart:362`  
  The KPI tile labels on Finance Dashboard ('CASH & BANK', 'RECEIVABLE (CUSTOMERS OWE)' …) and the 'PENDING' chip on voucher rows (766) are 8.5px upper-case text in a light grey/red; the voucher type pills are 9px (729). These are the words that say what each figure is, and they are below comfortable reading size.  
  *Fix:* Use the shared stat-tile label size (at least 11-12px) and a status chip component.
- **G11-P25** · New B2C Invoice / Edit <number> · `lib/features/admin/admin_invoices.dart:1072`  
  The remove-line X on each invoice line has no tooltip or label; screen readers announce an unnamed button.  
  *Fix:* Give it the tooltip 'Remove line'.
- **G11-P55** · Tax & Charges · `lib/features/admin/admin_finance_saas.dart:733`  
  The edit and delete icons on each charge row, and the remove-line X in the costing editor (admin_finance_saas.dart:560), have no tooltip or label.  
  *Fix:* Add tooltips 'Edit charge', 'Remove charge', 'Remove line'.
- **G13-P39** · Content list (generic: Add button, rows with Hide from site / edit / delete ico… · `lib/features/admin/admin_content_cms.dart:342`  
  The edit (342) and red delete (349) icons on every content row have no tooltip or label, so screen readers and new staff get no name for them. Also unlabelled: the FAQ/custom-field remove 'X' (admin_packages.dart:819) and the segment remove 'X' (admin_group_tickets.dart:685).  
  *Fix:* Every icon button gets a tooltip and semantic label ('Edit', 'Delete', 'Remove row').
- **G14-P14** · Create User / Edit <email> · `lib/features/admin/admin_staff.dart:766`  
  Permission module headings render at 9px and the permission chips at 11px (admin_staff.dart:778) in tertiary grey, hard to read on a laptop and worse on a phone.  
  *Fix:* Use the standard small-label size (12px+) and the shared checkbox-group component for permissions.

### minor · navigation-dead-end (10)

- **G01-P32** · Top bar (back / forward, group › section title, date, bell, dark mode, View web… · `lib/features/admin/widgets/admin_topbar.dart:122`  
  The group word in the top bar ('OPERATIONS', 'ACCOUNTING', 'MANAGE') is a link with no visual hint that it is one. Clicking it jumps to the first section of that group the person may see, which for MANAGE differs from person to person. It disappears below 760px.  
  *Fix:* Either make the crumb open the group's list of sections or show it as plain text.
- **G02-P18** · Accounts Pulse · `lib/features/admin/admin_dashboard_home.dart:787`  
  The error tells staff to open the Finance Dashboard but gives no link and no retry.  
  *Fix:* Inline retry plus a link to Finance Dashboard.
- **G02-P36** · EMAIL (System Logs tab) · `lib/features/admin/admin_logs.dart:212`  
  The empty note says a setting must be on ('Settings › integrations must have "Email customers" on') but offers no link to it.  
  *Fix:* Designed empty state with a button that opens the setting.
- **G04-P20** · Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp,… · `lib/features/admin/quotation/admin_quotation_list.dart:801`  
  The row already says 'No PDF yet' in its PDF column (lines 587-611), but the reason the PDF buttons are greyed out appears only as a tooltip (hover on a computer, long press on a touch screen), and it tells staff to 'save the PDF to Drive first' - an action that is not on this screen (the 'Save PDF to Drive' button is on the builder's last step, lib/features/admin/quotation/admin_quotation_builder.dart:2759). In the 'More actions' menu all three items are simply grey with no reason.  
  *Fix:* Beside 'No PDF yet' offer a direct 'Create PDF' action that opens the quotation at the step where the PDF is saved; give the greyed menu items the same plain reason.
- **G06-P76** · HOTELS · `lib/features/admin/admin_hotel_desk.dart:7927`  
  A hotel can be added and hidden but never deleted or re-ordered from the console, and there is no search. A duplicate or test entry stays in the list for ever as 'HIDDEN'.  
  *Fix:* Row menu with Edit, Hide/Show and Delete (confirmed), plus search and drag-to-order if order matters.
- **G08-P53** · ADDED IN THIS SITTING · `lib/features/admin/booking_quick_add.dart:485`  
  The side list promises a way to 'check the run of work', but its rows do nothing when clicked; only an unlabelled copy icon (tooltip 'Use this one as the starting point') responds. The list is hidden below 1080px, where only the one-line '<number> saved 14:02' remains.  
  *Fix:* Rows open the booking in a new view; a labelled 'Use as template' button; show the list under the form on narrow screens.
- **G08-P62** · HISTORY · `lib/features/admin/booking_detail.dart:759`  
  HISTORY shows the newest 40 entries and stops. Every task tick, service edit and voucher adds a line, so a busy booking passes 40 quickly; the older lines, including 'Booking created', cannot be reached and nothing says the list is cut.  
  *Fix:* Show 'Showing the latest 40' with a 'Show earlier' button on the shared timeline.
- **G09-P42** · ALSO ON FILE · `lib/features/admin/booking_documents_panel.dart:192`  
  An 'ALSO ON FILE' line has only 'Open'. A file uploaded there by mistake (wrong passport, wrong booking) cannot be replaced, renamed or marked as wrong, so it stays in the list for good beside the correct one.  
  *Fix:* Offer 'Replace' (supersede, which looseDocuments already hides) on loose files; still never delete.
- **G10-P48** · Bank & Cash Accounts · `lib/features/admin/admin_finance.dart:153`  
  Instead of a button, Bank & Cash tells staff to go to another section and tick a switch there; if there are no cash accounts the list below is simply blank.  
  *Fix:* Add an 'Add bank or cash account' button that opens the account dialog with the cash switch on.
- **G10-P50** · New Account / Edit Account · `lib/features/admin/admin_finance.dart:2961`  
  Accounts and parties carry an enabled flag and the lists hide disabled ones, but nothing in these screens can disable (or remove) an account or a customer/vendor, so mistakes and duplicates stay in every picker.  
  *Fix:* Add 'Archive' (sets enabled=false, with confirmation) to the edit dialogs.

### minor · empty-state (10)

- **G01-P36** · Notifications · `lib/features/admin/admin_dashboard.dart:674`  
  With no alerts the 520px-tall dialog shows one small grey sentence in the middle; with a filter on it says 'Nothing matches that filter.' and offers no way to clear the filter except finding the selected chip again.  
  *Fix:* A designed empty state (icon, one line, 'Clear filters' when a filter is on).
- **G02-P17** · Follow-ups due · `lib/features/admin/admin_dashboard_home.dart:524`  
  Two panels on the row above have an illustrated empty state; 'Follow-ups due' and 'Daily work report' ('No activity yet.') show one bare grey line, and Accounts Pulse loads as a bare 'Loading the books…'.  
  *Fix:* One empty-state and one loading component for every dashboard block.
- **G05-P51** · <request number> — <customer name> (request dialog) · `lib/features/admin/admin_hotel_desk.dart:4046`  
  With no quotations the dialog says 'No quotations yet. Sync vendor sheets or copy the request into them.' Both instructions describe the old manual way of working; for Gateway-managed vendors quotes arrive on their own and 'Sync' does nothing. The text does not say whether the request has even been sent.  
  *Fix:* Empty state that reads the delivery state: 'Not sent to suppliers yet - Send to vendors' or 'Sent to 3 suppliers - waiting for replies'.
- **G06-P25** · Ask {vendor} to re-quote / Reject this quote / Reopen this quote · `lib/features/admin/admin_hotel_desk.dart:4578`  
  The 'Reopen this quote' dialog is a title and two buttons with no text. It does not say that the quote goes back to 'Awaiting review' or that another supplier may already be approved.  
  *Fix:* Replace with a one-line explanation, or an Undo link on the tile.
- **G07-P59** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:705`  
  The empty list is a line of grey text that sends the manager to the Twilio Console first and does not mention 'Create missing templates', the button two panels above that does the job in one press; meanwhile the coverage panel reports a gap for every event.  
  *Fix:* A designed empty state with 'Create the standard templates' as its main button.
- **G09-P23** · Month / week grid with event chips · `lib/features/admin/booking_calendar_view.dart:193`  
  A month or week with nothing in it (or before bookings load) is just an empty grid with no message.  
  *Fix:* Show a short empty note over the grid ('Nothing scheduled this week') and a loading state on first load.
- **G09-P31** · Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel /… · `lib/features/admin/booking_reports_panel.dart:259`  
  An empty 'All bookings' or 'Completed bookings' report tells staff an empty result is 'the state to aim for', which is wrong for those reports.  
  *Fix:* Give each report its own empty message or use a neutral one ('No bookings match this report and period').
- **G10-P42** · Finance Dashboard · `lib/features/admin/admin_finance.dart:289`  
  This is shown whenever there is no enabled cash/bank account, not only during first-run seeding; the seeding call (58) has no error handling, so if it fails the message stays for ever.  
  *Fix:* Show 'No bank or cash accounts yet' with an 'Add account' button, and report a seeding failure.
- **G11-P63** · Invoices & Receipts · `lib/features/admin/admin_invoices.dart:296`  
  The Type / Status / Party filters and the toolbar search filter the rows before they reach the table, so when they match nothing the table says 'No documents yet' and 'Create your first invoice — receipts are issued automatically when payments are recorded.' (e.g. 'Status: cancelled' with no cancelled invoices). Staff with hundreds of invoices are told they have none. Only the table's own search shows 'Nothing matches'. [added on verification]  
  *Fix:* Filtered-empty state: 'No invoices match these filters' with a 'Clear filters' button; keep the first-run text for a truly empty list.
- **G12-P53** · Leads table (with quick-view peek) · `lib/features/admin/admin_leads.dart:401`  
  The same title shows when there are no leads at all and when the toolbar filters hide everything. The empty state offers 'Clear the search' only for the table's own search box (app_table.dart:964-975); the six toolbar dropdowns and the toolbar search have no reset.  
  *Fix:* Separate 'No leads yet' from 'Nothing matches', with a 'Clear filters' button that resets every filter.

### minor · perceived-performance (8)

- **G01-P23** · Checking your access… · `lib/features/admin/admin_dashboard.dart:385`  
  A cold start can show up to four different waiting screens one after another, each with its own spinner size and text style: 'Opening the MavensFly console…' (blue spinner, plain theme text), 'Connecting to the backend…' (26px spinner, heading style), a bare spinner with no words, then 'Checking your access…' (28px spinner, plain theme text). It reads as the page restarting several times.  
  *Fix:* One launch screen for all of them, then the console skeleton.
- **G04-P62** · Pick a confirmed quotation (voucher picker) · `lib/features/admin/quotation/admin_quotation_bookings.dart:486`  
  [added on verification] Every time the VOUCHERS tab opens, the picker downloads the whole 'quotations' collection again (every quotation with its full contents, lib/features/admin/quotation/quotation_adapter.dart:924-931) and starts a second bookings job through the gateway, which is checked every 1.5 seconds (lib/data/admin_api.dart:106); the 60-second reuse kept by the CONFIRMED BOOKINGS tab (lines 199-216) is not shared with it. Staff who press 'Issue voucher' on a booking row wait behind a thin progress bar for a list the previous tab had just loaded. The Quotations list makes the same fu…  
  *Fix:* One session cache of quotations and bookings shared by the module's tabs: show the picker at once from it and refresh in the background.
- **G05-P64** · More actions (request row menu) · `lib/features/admin/admin_hotel_desk.dart:2681`  
  Slow actions started outside a dialog show nothing while they work. 'Internal costing sheet (PDF)' reads three documents before the PDF appears (lines 2539-2552); 'Staff guide (PDF)', 'Supplier guide (PDF)' (lines 2267, 2274), 'Export these N to PDF' (line 2438) and 'Quotation PDF' (line 4964) build their file with no spinner; 'Delete' closes its confirmation and then reads and deletes with no busy sign until the result message (lines 3781-3812). A PDF that fails to build says nothing.  
  *Fix:* A shared 'Preparing ...' toast or in-button busy state for every export, print and delete, with a visible error when it fails.
- **G06-P32** · Quotation tile (one supplier's quote in the request dialog) · `lib/features/admin/admin_hotel_desk.dart:4961`  
  The PDF icon reads the bank details, builds the document and starts a download with no busy state on the icon; the WhatsApp icon is simply grey when the request has no phone number, with the same tooltip as when it works (:5047-5051).  
  *Fix:* Give icon actions a busy state and a reason when disabled.
- **G06-P56** · {vendor name} (vendor details) · `lib/features/admin/admin_hotel_desk.dart:6226`  
  Pressing 'Test connection' fetches the supplier's sheet with no busy state; for several seconds nothing changes, then a second dialog appears.  
  *Fix:* Busy state on the button and the result inline in the connection section.
- **G07-P29** · Vendor pipeline · `lib/features/admin/vendor_pipeline_dialogs.dart:293`  
  After 'Open' the hub closes and the screen shows nothing while two documents are read; on a slow connection it looks as if the button did nothing.  
  *Fix:* Show the panel at once with a skeleton.
- **G10-P51** · Import customers? / Import vendors? · `lib/features/admin/admin_finance.dart:1771`  
  After 'Import <n>' the dialog closes and the app reads every party and then writes rows one by one with nothing on screen until the final snackbar; that read is outside the try, so if it fails nothing is reported at all.  
  *Fix:* Show a progress bar ('Importing 34 of 120') and handle a failed read with an explained error.
- **G11-P40** · Compound Journal Entry · `lib/features/admin/admin_journal.dart:343`  
  While posting, the 'Post journal' button is replaced by a bare 22px spinner and the form stays editable.  
  *Fix:* Keep the button with a 'Posting…' label and lock the lines while saving.

### minor · destructive-confirm (7)

- **G01-P29** · Account menu · `lib/features/admin/widgets/admin_topbar.dart:326`  
  'Sign out' acts on a single click directly under 'View website', with no check for an unsaved form in the section behind it. The red banner's 'Reload now' (firestore_health.dart:139) is the same.  
  *Fix:* Ask first only when something is unsaved; otherwise sign out at once.
- **G05-P56** · Remove media? · `lib/features/admin/admin_hotel_desk.dart:4858`  
  'Remove media?' cannot be undone but its confirm button 'Remove' is the default colour, the write (line 4877) is unguarded and nothing confirms it worked.  
  *Fix:* Shared destructive-confirm dialog: red button, busy state, toast, visible error.
- **G07-P68** · WhatsApp Templates · `lib/features/admin/admin_whatsapp_templates.dart:176`  
  The per-message reset icon replaces the text immediately with no confirmation and no undo, while 'Reset all to defaults' asks first.  
  *Fix:* An 'Undo' action after a single reset.
- **G07-P97** · Vendor WhatsApp Templates · `lib/features/admin/admin_wa_vendor_templates.dart:568`  
  'Create missing templates' creates a message template on the company's Twilio account for every event that has none and registers it here, in one click with no preview of what will be created and no confirmation. It is an outlined button beside 'Validate all', which only checks.  
  *Fix:* Ask first, listing the events that will get a template ('Create 6 templates and send them to Meta for approval?').
- **G11-P24** · New B2C Invoice / Edit <number> · `lib/features/admin/admin_invoices.dart:1158`  
  'Cancel' (or tapping outside) closes the invoice form and throws away everything typed, with no warning and no draft to restore — unlike quotations.  
  *Fix:* Ask before discarding a changed form, and keep a restorable draft like the quotation builder.
- **G13-P34** · New Group Ticket (edit: Edit Group Ticket) · `lib/features/admin/admin_group_tickets.dart:614`  
  Switching 'Trip type' to One Way deletes every typed segment after the first with no warning; switching back gives empty boxes. The segment remove 'X' (line 685) and the FAQ/custom-field remove 'X' in the package editor (admin_packages.dart:819) also remove typed rows without undo.  
  *Fix:* Keep the hidden segments until save, or ask before discarding typed flights.
- **G14-P56** · User created · `lib/features/admin/admin_staff.dart:918`  
  The 'User created' dialog is the only place the temporary password is ever shown, and it is opened with showDialog's default barrierDismissible (admin_staff.dart:915), so a click outside it closes it. The password is then gone; the admin has to send a password-reset email instead.  
  *Fix:* Make the credentials panel non-dismissible except by 'Done', with a visible 'Copied' state on Copy.

### minor · loading-state (4)

- **G05-P59** · Central Leads register · `lib/features/admin/admin_hotel_desk.dart:606`  
  Both register dialogs read the settings as 'value ?? const {}' (also line 786). Until the settings arrive, or if that read fails, an already-connected register is shown as 'Not set up yet' with the filled 'Create the sheet' / 'Create the booking sheet' button on offer. Pressing it does not make a second sheet (the Gateway re-uses the registered one, tool/sheets/mavensfly-gateway.gs:2311-2320 and :2750-2764), but the server then writes the register back as enabled (server/app.js:2316-2334), which silently resumes a paused register.  
  *Fix:* Show a loading state until settings are known and an error state if they cannot be read; never offer 'Create' on unknown state.
- **G10-P28** · Customers · `lib/features/admin/admin_finance.dart:1520`  
  Only the ledger stream is guarded. While the parties stream is still loading (or if it fails), Customers shows 'No customers yet. Customers appear here with their receivable balance and full ledger statement.', and Vendors shows its own 'No vendors yet' text. In practice the parties stream is usually loaded already by the landing Dashboard's 'Accounts Pulse' (admin_dashboard_home.dart:795), so this shows when Customers is opened in the first moments after sign-in or when the parties read fails.  
  *Fix:* Gate the page on both streams so loading and failure have their own states.
- **G10-P29** · Bank & Cash Accounts · `lib/features/admin/admin_finance.dart:114`  
  The comment on the next line says loading must not render 'Total Rs 0', but only the ledger is guarded. While the accounts stream loads, or for good if it fails, Bank & Cash shows 'Total Rs 0' and an empty list; Chart of Accounts (2785) likewise shows only the five group headings. The landing Dashboard's 'Accounts Pulse' (admin_dashboard_home.dart:796) normally has this stream loaded already, so it is a first-moments or failure case.  
  *Fix:* Gate on the accounts stream too.
- **G10-P30** · Finance Dashboard · `lib/features/admin/admin_finance.dart:230`  
  The dashboard waits for the ledger, but not for accounts, parties or files. Booking files are loaded only by this screen and File Costing, so on the first visit 'Open files' reads 0 and 'Margin on all files' Rs 0 until they arrive. If the accounts or parties read fails, 'Cash & Bank', 'Receivable (customers owe)' and 'Payable (we owe vendors)' read Rs 0 and the cash panel says 'Setting up your chart of accounts…' for good.  
  *Fix:* Show tile-level skeletons until every source stream has loaded, and an error tile if one fails.
