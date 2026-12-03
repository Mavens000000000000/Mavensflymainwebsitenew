# Procurement Desk (part 2 of 2): request decision area, quotation tiles, VENDORS tab, vendor form, HOTELS tab — audit

Verified 2026-12-03 by an independent re-read: 0 refuted, 12 corrected, 1 screens added, 12 problems added.

Group G06. Phase 0 (describe today). Read-only on the product; every claim is from the code at the cited `path:line`. Nothing here was run in a browser, so widths at ~390px are worked out from the layout code, not measured.

## Summary for synthesis

**What these screens are for.** The second half of the Procurement Desk file: the decision area of the request dialog (the quotation tiles, approve / reject / ask for a new price, the supplier booking card, the customer voucher, 'Need booking', 'Payment received' and the manual status chips), the **VENDORS** tab with its details dialog and the long Add / Edit vendor form (including the 'Sheet Gateway' tools that create and repair each supplier's Google Sheet), the **HOTELS** tab (public hotel directory entries), and a small booking-sync failures panel.

**Count.** 26 surfaces: 2 tabs, 3 panels, 1 banner, 4 widgets, 16 dialogs. 90 problems: 5 blocker, 53 major, 32 minor. 25 business-logic flags. (The verification pass read every line of 4100–8145 again. No problem was refuted. 9 problems, 1 business flag and 2 screen entries were corrected; 1 widget and 12 problems were added.)

**The six worst problems.**
1. **G06-P2 and G06-P1 (blockers)** — Approve is a chain of separate writes from the browser, ending with a vendor bill that only Accounts or a super admin may post. For any other desk user the last step is refused every time, after the quote is approved and the customer's tracker updated, and the red message says 'Approving needs the procurement.manage permission — nothing was changed.' — untrue on both counts. Whenever the chain stops midway there is no button left to retry with.
2. **G06-P4 (blocker)** — pressing 'Save' on Edit vendor rewrites the whole record, blanking the vendor's sync history: the red 'SYNC FAILING' badge, last error and sync times disappear, and a 'Default' notification choice is silently not saved.
3. **G06-P3 (blocker), G06-P34, G06-P38** — 'Revise', 'Reject', 'Reopen', 'Remove' and the ticket form write straight to the database with no permission check in the UI and no error handling. A refused or failed write shows nothing at all.
4. **G06-P79 (blocker, added on verification) and G06-P80** — the vendor form tells staff the opposite of what the server does. 'Leave all unticked and this vendor hears about every request': the form saves an empty list, and the server sends such a vendor nothing. 'Priority — Higher first. Blank = unranked': the server takes the smaller number first, and a blank is saved as 0, ahead of everyone.
5. **G06-P5, G06-P59, G06-P65** — results are snackbars on the page behind the open dialog, including 'WhatsApp did NOT go out — call them'. The vendor form already proves the fix (a pinned inline strip) but the request dialog and half of the vendor form's own buttons do not use it.
6. **G06-P6, G06-P26, G06-P43, G06-P62** — the footer, every quotation tile, the VENDORS header and the WhatsApp verification line are single Rows that cannot wrap; at ~390px they overflow or crush their text to a few pixels. The verification line is already crushed at desktop width.

Also high, added on verification: 'Open voucher' is offered to staff whom the server then refuses (G06-P81); a gateway wait that runs out is reported as 'failed: Still running … It has NOT failed' (G06-P82); the row 'Test connection' reports a working supplier as 'Unreachable' to users without the vendor-management right (G06-P83); 'Create sheet' on an unsaved vendor says 'saved on the vendor record' (G06-P84); a desk filter with no match shows 'No vendors yet' (G06-P85); vendor details print foreign-currency quotes as rupees (G06-P86); an approval cannot be undone from the screen (G06-P87).

Also high: a correctly connected supplier is shown as 'NOT CONFIGURED — new requests will not reach them' (G06-P52) and 'Synced 0 quotations' (G06-P46); three different 'test connection' features (G06-P47); the old-list banner miscounts under a desk filter (G06-P41); empty-state text shown while loading or on error (G06-P42, G06-P71, G06-P77); customer-visible status changes and emails on one tap (G06-P8, G06-P31); a re-quote that can leak an internal note to the supplier (G06-P24); developer wording throughout (G06-P61, G06-P67, G06-P57, G06-P44; G06-P40 is now minor).

**What is already good.** The approval confirmation is the best dialog on the desk (price, cost, margin, difference from the cheapest, cautions, consequences). The vendor form's pinned status strip with a seconds counter, reserved height and selectable result is a sound pattern worth making shared. 'Active' and 'Include in auto fan-out' confirm on the way off only. Delete-vendor explains the consequence and offers the better alternative. Disabled email explains itself in its tooltip. 11 of 12 IconButtons have tooltips. The glyph rule is already respected (› everywhere, no arrow).

**Design system.** 100% the OLDER console system: `cc.*` 88 uses, `AppType.*` 58, `AppSpace.*` 34; zero `AdminColors` / `AdminSpacing` / `AdminRadius` / `AdminShadow`; 53 raw `fontSize:` literals (down to 8.5px); 16 Material `AlertDialog`s built by hand; 23 `SnackBar`s; no skeletons; none of the shared `EmptyState` / `AsyncSection` / `AppTable` components.

**Hard constraints touched.** Gateway actions `needBooking`, `paymentReceived`, `emailQuote`, `vendorOtpSend`, `vendorOtpCheck`, `createVendorSheet`, `reshareVendorSheet`, `revokeVendorAccess`, `syncVendorTabs`, `planMigration`, `verifyLayout`, `makeSheetPrivate`, `allowSheet`, `testGateway`; POST /admin/voucher/{id} (voucher numbering, and its permission gate — G06-P81); the asynchronous gateway contract (`gatewayJobs/{jobId}` polling and the per-action waits in `kGatewayWait`); the server's supplier-selection rules, which the vendor form describes wrongly (empty `services`, priority order — G06-P79, G06-P80: fix the words, not the server); the approval pricing and bill posting (:5121-5281) — pricing math and money rules; stored status ids (request status, review decision, read status) whose labels double as display text (G06-P7); the desk's own quotation PDF, which has no theme choice and no language gate (flag 7). **Many on-screen strings in this range are pinned as source text by tool/rules/*.test.mjs** (vendorhealth, migratetab, sharing, apigates, driveattach, voucherperm, costingprivacy) and tool/build/check_sharing.mjs — rewording them means updating those tests in the same change. Three more guards scan this file: tool/build/check_dialog_actions.mjs, check_density.mjs and, for status words, check_glossary.mjs.

## Files covered

| File | Lines | Range read |
|---|---|---|
| `lib/features/admin/admin_hotel_desk.dart` | 8,145 | 4100–8145, every line (assigned range) |
| same file | — | 1–61 (imports), 62–290 (providers, `canReach`, `advanceHotelRequest`), 289–436 (`syncVendorSheet`, `_noteVendor`), 890–915, 2380–2501 (tab bar, where the tabs and the request dialog are mounted), 3846–4100 (the top of the request dialog) — context only |

Followed for what an action really does, not audited as screens: `lib/features/admin/voucher_action.dart` (1–73, audited in G04), `lib/features/admin/widgets/admin_ui.dart` (`dialogWidth` :566, `confirmDialog` :715, `runGuarded` :747, `StatusTone` :108, `rs` :994, `momentOf` :1018), `lib/features/admin/admin_providers.dart` (`logChange` :511, `migrateVendors` :590, `saveDoc` :624, `deleteDoc` :645, `partyIdFor` :1080, `autoPost` :1125), `lib/data/admin_api.dart` (:29, :124–152), `lib/data/models/vendor.dart` (constructor :27–60, `toMap` :202–233), `lib/data/models/procurement.dart` (:90–102), `lib/data/models/quote_status.dart` (:17–30), `lib/data/vendor_urls.dart` (messages), `lib/data/sheets/sheets_sync.dart` (:160–175), `lib/core/utils/export/quotation_pdf.dart` (:110–182, :481), `lib/core/utils/export/pdf_deliver.dart` (:42–55), `lib/core/theme/app_theme.dart` (:297–311, snackbar theme), `firestore.rules` (:282–286, :342–381, :500–507, :959–962), `tool/build/check_toolbars.mjs` (header), and the assertions in `tool/rules/vendorhealth.test.mjs`, `migratetab.test.mjs`, `sharing.test.mjs`, `apigates.test.mjs`, `driveattach.test.mjs`, `voucherperm.test.mjs`, `costingprivacy.test.mjs`.

**Read again on verification (2026-12-03):** every line of 4100–8145, plus the places an action really ends: `server/app.js` (:685-697 `requireStaffAny`, :924-931 the voucher route's permission gate), `functions/request-fanout.js` (:1051-1075 `selectVendors`), `lib/data/admin_api.dart` (:29-110 the job-polling gateway caller, :221-248 `kGatewayWait`), `lib/features/procurement/quote_comparison.dart` (:217-226), `lib/core/utils/export/pdf_deliver.dart` (:42-55), `lib/core/utils/app_messenger.dart` (:17-27), `lib/core/theme/app_theme.dart` (:302-310), `firestore.rules` (:105-118, :126-130, :312-339, :358-381, :641-656, :736-746, :832-835, :1075-1079), `pubspec.yaml` (flutter_riverpod ^3.0.3 — on an error `AsyncValue.value` is null, which is what G06-P42, G06-P71 and G06-P77 rest on), `tool/rules/gateway.test.mjs` (:242), `tool/rules/voucherperm.test.mjs` (:80-109), `tool/rules/apigates.test.mjs` (:148-156), and the headers of `tool/build/check_toolbars.mjs`, `check_dialog_actions.mjs`, `check_glossary.mjs`, `check_density.mjs`.

**Boundary with part 1 (G05).** The request dialog (`_RequestDialog`, :3849) straddles the split. Its header, summary line, 'Complete submission & documents', the 'Quotations (n)' toolbar and the 'Set final rate' button with its 'Final confirmed rate (PKR)' dialog (:4056–4100) are in part 1's range. This report covers the rest of the same dialog: the footer from 'Need booking' onward, the booking card, the voucher row and every quotation tile. One thing seen while reading for context, for part 1 to confirm: 'Set final rate' ignores an empty or zero entry without a word and gives no message on success or failure (:4084–4092).

## Screen inventory

### G06-S1 Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'Move to:'

- **Where:** `lib/features/admin/admin_hotel_desk.dart:4108` (panel). **Reached from:** Bottom row of the request dialog (_RequestDialog, lib/features/admin/admin_hotel_desk.dart:3849), which opens when a row is opened on the Procurement Desk tab 'REQUESTS' (:2483). The dialog header, the 'Quotations (n)' toolbar and the 'Set final rate' button (:4057-4100) belong to part 1. **Who:** procurement.manage for 'Need booking' and 'Payment received' (canReach at :4110 and :4132, button disabled without it). The seven status chips are not gated in the UI; firestore.rules:285 refuses the write without procurement.manage. **Purpose:** The row of buttons that moves a request forward once a supplier's quotation has been approved: ask the supplier to hold, tell the supplier to issue, or set the request's status by hand.
- **Primary action:** none — unclear. Three buttons of similar weight ('Set final rate' filled navy; 'Need booking' and 'Payment received' outlined) sit beside seven status chips.
- **Data shown:** The label 'Move to:' and seven chips, in this order (:4155-4163), using the status labels from lib/data/models/procurement.dart:95-102: 'Under review', 'Rate selected', 'Awaiting your confirmation', 'Payment pending', 'Confirmed', 'Completed', 'Cancelled'. The chip for the request's current status is not marked.
- **Actions available:** (1) 'Need booking' (:4108-4118) — disabled until a quotation is approved (`r.selectedQuoteId` not empty) and the user holds procurement.manage; opens G06-S5. (2) 'Payment received' (:4124-4140) — same gate; opens G06-S5 in its 'pay' form. (3) Each status chip (:4164-4194) calls advanceHotelRequest (:241-288): updates `hotelRequests/{id}` (status + timeline entry), sets the customer-facing `hotelRequestStatus/{number}`, writes an audit entry. 'Cancelled' first opens G06-S2. 'Sent to vendors', 'Waiting for vendor response' and 'Some vendors have replied' are deliberately not offered (:4148-4154).
- **Loading / empty / error:** No loading state on any chip or button. Error: chips use runGuarded (lib/features/admin/widgets/admin_ui.dart:747) — permission refusal shows 'Moving a request needs the procurement.manage permission.' (:4190); anything else shows red 'Failed: ' followed by the raw exception (admin_ui.dart:769).
- **Feedback and destructive actions:** Chip success: snackbar '{request number} › {status label}' (:4188). Destructive: only 'Cancelled' confirms (G06-S2); 'Confirmed', 'Completed' and the others write to the customer's public tracker on one tap (G06-P8). All snackbars appear on the page behind the open dialog (G06-P5).
- **Narrow width (~390px):** Breaks. One `Row` (:4056) holds three intrinsic-width buttons, the 'Move to:' label and an `Expanded(Wrap(...))` of chips. The fixed part needs roughly 500px; the dialog leaves about 326px at 390px (16px inset + 16px padding each side, :3923-3927), so the chips get no width and the row overflows (G06-P6). tool/build/check_toolbars.mjs allows this Row because it has an Expanded child.
- **Design system:** Older console system only: `cc.ink800`, `AppSpace`, `AppType.bodySmall`, raw `fontSize: 11` and `12`, Material `ActionChip`.
- **Grid:** loading none · empty n/a · error generic · feedback snackbar · confirms destructive partial · narrow breaks · design system old

### G06-S2 Cancel {request number}?

- **Where:** `lib/features/admin/admin_hotel_desk.dart:4173` (dialog). **Reached from:** Chip 'Cancelled' in the request dialog footer (G06-S1). **Who:** none in the UI; the write needs procurement.manage (firestore.rules:285). **Purpose:** Confirms cancelling a request, because it shows CANCELLED on the customer's tracker at once.
- **Primary action:** Cancel request
- **Data shown:** Message (:4175-4179): 'The customer's tracker will immediately show CANCELLED. This does not notify vendors — release any held space separately.'
- **Actions available:** 'Cancel' (dismisses, TextButton) and 'Cancel request' (red FilledButton) — the shared confirmDialog (lib/features/admin/widgets/admin_ui.dart:715). Confirming runs advanceHotelRequest to CANCELLED.
- **Loading / empty / error:** Same as the chips in G06-S1.
- **Feedback and destructive actions:** Snackbar '{number} › Cancelled'. The two buttons both start with the word Cancel (G06-P14).
- **Narrow width (~390px):** Ok — a plain AlertDialog with text.
- **Design system:** Older system: shared confirmDialog, `cc.error` on the confirm button.
- **Grid:** loading none · empty n/a · error generic · feedback snackbar · confirms destructive yes · narrow ok · design system old

### G06-S3 Booking filed by {vendor} / ISSUED by {vendor}

- **Where:** `lib/features/admin/admin_hotel_desk.dart:4214` (widget). **Reached from:** Shown automatically inside the request dialog, between the 'Quotations (n)' toolbar and the list of quotation tiles (:4041), once the supplier has filed a booking or an issued document. Renders nothing before that (:4217). **Who:** no gate. **Purpose:** Shows what the supplier filed for this request — the booking reference and the document — and, once issued, carries the customer voucher control.
- **Primary action:** none on the card itself; 'Open document' when a document link exists, and G06-S4 once the document is issued.
- **Data shown:** Headline (:4243-4246): 'Booking filed by {vendor}' or 'ISSUED by {vendor}', then ' · Ref {reference}'. A second line with the summary of what was read off the document (summariseBookingDocument, :4227). When the automatic read was not clean, a small italic line (:4291-4301): 'Read partially — check the document before issuing (missing: …)', 'Not read — no AI key configured (Admin › Email & AI Setup)' or 'Could not be read automatically — open it above'.
- **Actions available:** Icon button with tooltip 'Copy booking reference' (:4251-4256) — copies to the clipboard. 'Open document' (:4258-4263) — opens the supplier's document link in a new tab (openExternal). On an issued document only: the voucher row G06-S4 (:4279-4283).
- **Loading / empty / error:** No loading. Empty: nothing is drawn until a booking exists (deliberate, :4212-4213). No error state.
- **Feedback and destructive actions:** Copying the reference gives no confirmation (G06-P16).
- **Narrow width (~390px):** Ok — the headline is in an Expanded and wraps; the buttons keep their width.
- **Design system:** Older system: a `cc.gold300` tinted box, `AppType.bodySmall`, raw `fontSize: 12`.
- **Grid:** loading n/a · empty none · error n/a · feedback none · confirms destructive n/a · narrow ok · design system old

### G06-S4 No customer voucher issued yet / Voucher {number}

- **Where:** `lib/features/admin/admin_hotel_desk.dart:4315` (widget). **Reached from:** Row inside the booking card (G06-S3), only when the supplier's document is ISSUED (:4279). **Who:** 'Issue voucher' shows only with vouchers.issue or procurement.manage (:4341-4343). 'Open voucher' shows to every desk user once a voucher exists, but the call behind it needs the same two rights on the server (server/app.js:926-927) — G06-P81. (Corrected on verification: the first pass said 'needs neither'.) **Purpose:** Issues the customer's travel voucher for this request, or reopens the one already issued.
- **Primary action:** Issue voucher
- **Data shown:** 'No customer voucher issued yet' or 'Voucher {number}' (:4325-4327), read from the request's stored voucher number so a voucher issued elsewhere shows at once.
- **Actions available:** 'Issue voucher' / 'Open voucher' (:4344-4351) — both call the same code: issueAndOpenVoucher (lib/features/admin/voucher_action.dart:30) with issueVoucher(requestId) = POST /admin/voucher/{requestId} (lib/data/admin_api.dart:127), then open the returned link in a new tab. The server call is idempotent (:4362-4364).
- **Loading / empty / error:** Loading: a 15px spinner replaces the button (:4331-4334). Not ready (HTTP 409): dialog '{request number} is not ready for a voucher' listing what is missing (voucher_action.dart:46). Any other failure: snackbar with the raw exception text (voucher_action.dart:71) — including the server's refusal when a user with neither voucher right presses 'Open voucher' (G06-P81). The call and both of its results are shared code already inventoried as G04-S19 and G04-S20; they are not counted again here.
- **Feedback and destructive actions:** Success: the voucher opens in a new tab and a snackbar reads 'Voucher {number} for {request number}' (voucher_action.dart:39-40), behind the dialog. No confirmation before a numbered voucher is allocated (G06-P17).
- **Narrow width (~390px):** Ok — text in an Expanded, one button.
- **Design system:** Older system: `AppType.bodySmall`, Material TextButton.icon, raw `fontSize: 12`.
- **Grid:** loading spinner · empty plain · error raw · feedback mixed · confirms destructive no · narrow ok · design system old

### G06-S5 Ask the vendor to book / Tell the vendor to issue

- **Where:** `lib/features/admin/admin_hotel_desk.dart:4402` (dialog). **Reached from:** Buttons 'Need booking' and 'Payment received' in the request dialog footer (G06-S1). **Who:** procurement.manage (the buttons that open it are disabled without it, :4110, :4132). **Purpose:** Confirms the message to the approved supplier — hold a reservation, or issue now that the customer has paid — with an optional instruction.
- **Primary action:** Send booking request / Confirm payment & issue
- **Data shown:** Title 'Ask the vendor to book' or 'Tell the vendor to issue' (:4405-4407). Body text for booking (:4418-4422): 'The selected supplier for {number} will be asked to create the reservation and send back the booking reference. Their sheet row moves to NEED BOOKING and they get a WhatsApp. Nothing is issued or charged.' For payment (:4413-4417): '… will be told payment has been received and asked to ISSUE now. Their row moves to PAYMENT RECEIVED — PLEASE ISSUE and the booking columns are handed back for the issued document. Only do this once the money is in.' The dialog does not name the supplier.
- **Actions available:** 'Cancel'; 'Send booking request' or 'Confirm payment & issue' (:4440-4443) — POST /admin/gateway action `needBooking` or `paymentReceived` with `requestId` and optional `note` (:4454-4458).
- **Loading / empty / error:** While the call runs: snackbar 'Asking the vendor to book…' / 'Telling the vendor to issue…' for up to 20 seconds (:4448-4452); the footer buttons stay enabled (G06-P20). Failure: snackbar 'Booking request failed: …' / 'Issue request failed: …' with the server's message, 12 seconds (:4474-4477).
- **Feedback and destructive actions:** Success: '{vendor} asked to book — sheet updated and WhatsApp sent.' / '{vendor} told to issue — …' (:4465-4466). Half success: '{vendor}: sheet updated, but WhatsApp did NOT go out (reason) — call them.' for 12 seconds (:4467-4470). All of it is a snackbar on the page behind the request dialog (G06-P5). The half-success bar is the same navy as every other snackbar (G06-P88). A wait that runs out after 90 seconds arrives as 'Issue request failed: Still running — … It has NOT failed' (G06-P82). The action is confirmed by this dialog.
- **Forms:** One field: 'Extra instruction (optional)', two lines, hint 'e.g. hold until Friday 6pm, twin sharing' / 'e.g. issue on the 15th sector only' (:4425-4433). No validation needed.
- **Narrow width (~390px):** Ok — AlertDialog with text and one field.
- **Design system:** Older system: Material AlertDialog, `AppType.bodySmall`, `cc.ink800` on the warning snackbar.
- **Grid:** loading none · empty n/a · error raw · feedback snackbar · confirms destructive yes · narrow ok · design system old

### G06-S6 Approve this quotation?

- **Where:** `lib/features/admin/admin_hotel_desk.dart:4489` (dialog). **Reached from:** Button 'Approve' on a quotation tile (G06-S8, :5094-5308). **Who:** none in the UI. The quote and request writes need procurement.manage (firestore.rules:380, :285); the final vendor-bill step needs a super admin or the Accounts department (firestore.rules:641-647, :743-744). **Purpose:** The last look before a supplier is chosen: what the customer will pay, what it costs, how it compares with the cheapest quote.
- **Primary action:** Approve
- **Data shown:** '{vendor} — Rs {selling} to the customer' (:4498-4500); 'Supplier cost Rs … · your margin Rs … ({rule source})' (:4504-4506); in red 'This is Rs … more than the cheapest quote on this request.' or 'This is the cheapest quote on this request.' (:4512-4517); each caution from the comparison in red (:4519-4530); 'Every other supplier on this request will be marked rejected, and a bill will be posted to the ledger.' (:4533-4534); 'Rs … will show on the customer's tracker. The supplier's cost and your margin stay internal.' (:4539-4541).
- **Actions available:** 'Cancel'; 'Approve' (navy). Approve then runs, from the browser (:5149-5281): read all quotes for the request; one batch setting this quote `approved` and the others `rejected` in `hotelQuotes`; `vendors/{id}.acceptedCount` +1 (failure ignored); advanceHotelRequest to 'Rate selected' with `selectedQuoteId` and the tracker's `tentativeRatePkr`; `hotelRequests/{id}/private/costing` (failure ignored); `hotelRequests/{id}.sellingPkr` (failure ignored); AdminRepo.partyIdFor and AdminRepo.autoPost of a vendor bill (cost of sales debit, Accounts Payable credit).
- **Loading / empty / error:** Before the dialog: a quote whose rupee cost is unknown is refused with snackbar 'Cannot approve — {reason}' (:5124-5129). While running: snackbar 'Approving…' up to 30 seconds (:5139-5141). Failure: red snackbar 'Approving needs the procurement.manage permission — nothing was changed.' (shown for any refusal anywhere in the chain, including the ledger step that only Accounts may perform — G06-P2) or 'Approve failed midway: {raw exception} — check the quote status before retrying.' (:5291-5299).
- **Feedback and destructive actions:** Success snackbar: '{vendor} approved — selling Rs … published to the customer tracker, vendor bill posted.' (:5283-5288). A failure after the first step cannot be retried from this screen (G06-P1).
- **Narrow width (~390px):** Ok — AlertDialog, text only.
- **Design system:** Older system: `AppType.h3`/`bodySmall` with `copyWith(fontSize: …)`, `cc.error`, `cc.gold700`, `cc.ink800`.
- **Grid:** loading none · empty n/a · error raw · feedback snackbar · confirms destructive yes · narrow ok · design system old

### G06-S7 Ask {vendor} to re-quote / Reject this quote / Reopen this quote

- **Where:** `lib/features/admin/admin_hotel_desk.dart:4572` (dialog). **Reached from:** Buttons 'Revise', 'Reject' and 'Reopen' on a quotation tile (G06-S8, :5075-5092). **Who:** none in the UI — the three buttons show to every desk user; the writes need procurement.manage (firestore.rules:380, :502). **Purpose:** Records a reviewer's decision on one supplier's quote: ask for a new price, reject it, or put a decided quote back to 'Awaiting review'.
- **Primary action:** Send request / Reject / Reopen
- **Data shown:** Title per decision (:4575-4579). For a re-quote, a note under the field (:4603-4605): 'Their existing quote stays on the record until a new one arrives, and they drop out of the comparison in the meantime.' The 'Reopen this quote' dialog has a title and two buttons and nothing else.
- **Actions available:** 'Cancel'; 'Send request' (navy), 'Reject' (red) or 'Reopen' (navy). Writes (:4634-4661): `hotelQuotes/{id}` update of status, reviewNote, reviewedBy, reviewedAt; for a re-quote also adds a `vendorMessages` document (kind 'revision', body = the note, sent false) that a Cloud Function delivers to the supplier's WhatsApp; then an audit entry (AdminRepo.logChange).
- **Loading / empty / error:** No loading state. No error handling at all: the three writes are not wrapped, so a refusal or network failure shows nothing (G06-P3).
- **Feedback and destructive actions:** Success snackbar (:4663-4666): 'Revision requested — {vendor} will be messaged.' or '{vendor}: rejected.' / '{vendor}: awaiting review.' — behind the dialog.
- **Forms:** One text field, three lines, pre-filled with the quote's previous note (:4571). Re-quote: label 'What should they change?', helper 'The supplier will read this, word for word, on WhatsApp.' Reject: label 'Why (internal)', helper 'Kept on the record. Not sent anywhere.' No validation — an empty re-quote message is sent as an empty message (G06-P23); a previous internal note is pre-filled into the supplier-facing field (G06-P24).
- **Narrow width (~390px):** Ok — width from dialogWidth(context, 460) (:4581), which clamps to the screen.
- **Design system:** Older system: Material AlertDialog, `cc.error`/`cc.ink800` button colours, `AppType.bodySmall`.
- **Grid:** loading none · empty n/a · error silent · feedback snackbar · confirms destructive yes · narrow ok · design system old

### G06-S8 Quotation tile (one supplier's quote in the request dialog)

- **Where:** `lib/features/admin/admin_hotel_desk.dart:4670` (widget). **Reached from:** The list under 'Quotations (n)' in the request dialog (:4049-4053); one tile per supplier quote, sorted by the 'Lowest price' / 'Vendor' / 'Response time' dropdown in part 1. **Who:** Email needs procurement.manage (:4995-4996, disabled with a tooltip without it). Every other control shows to all desk users. **Purpose:** Shows one supplier's answer with the customer's price, and carries every action on that quote: PDF, email, WhatsApp, re-quote, reject, reopen, approve.
- **Primary action:** Approve
- **Data shown:** Left: vendor name; badge 'BEST VALUE' (gold) or 'CHEAPEST' (grey) (:4714, :4736); a green tick when approved; one joined line (:4751-4757) 'Available' or 'NOT available' · room type · meal plan · 'valid {validity}' · notes · 'synced {date time}'; the reason for best value in blue-gold (:4763); each caution in red (:4770-4780) — a rejected quote, or one sent back for a new price, is identified only here, by the red line 'Rejected — {reason} (by {staff address})' or 'Waiting on a revised quote — …' (lib/features/procurement/quote_comparison.dart:221-226); there is no status badge, and 'approved' is a tick with no word (G06-P89). Attachment row: 'Supplier attachment' + 'not filed yet', or 'Attachment (filed in Drive)' (:4831-4844); or the red text 'Supplier pasted the screenshot FLOATING over the sheet — unreadable. Ask them to use Insert > Image > 'in cell' on the Attachment link cell, then sync again.' (:4798-4801). Badge from _extractBadge (:5340-5348): 'AI EXTRACTED', 'REVIEWED', 'NEEDS REVIEW', 'EXTRACT FAILED', 'AI OFF', 'MEDIA REMOVED', 'PROCESSING'; then the read flight line or 'no flight details yet' (:5316). Right: the customer's price large (:4934-4938), 'cost Rs … · margin Rs …' small (:4941-4942), '+Rs … for the customer' when dearer than the cheapest (:4949). An approved tile has a green border and tint; best value a gold border.
- **Actions available:** (1) Attachment link — opens the Drive copy if filed, otherwise the supplier's link (:4819-4822). (2) Icon 'Remove this media from the quote' (:4850) › G06-S9. (3) 'Ticket details' (:4911-4918) › G06-S11. (4) Icon 'Quotation PDF (customer price only)' (:4960-4980) — reads `settings/payment`, builds the PDF with printQuotationPdf (lib/core/utils/export/quotation_pdf.dart:110) and downloads 'Quotation-{number}'. (5) Icon 'Email the quotation to {email}' (:4982-5045), approved quotes only — POST /admin/gateway `emailQuote` › G06-S10. (6) Icon 'WhatsApp this quote to the customer' (:5046-5067) — opens wa.me with a prepared message (quotationWhatsAppMessage). (7) 'Revise' and 'Reject' on an undecided quote, 'Reopen' on a rejected or revision-requested one › G06-S7. (8) 'Approve' on an undecided quote, disabled when the supplier said not available (:5096) › G06-S6. PDF and WhatsApp show on any quote with a price, whatever its status.
- **Loading / empty / error:** No loading on the tile. PDF: if the bank details cannot be read the PDF is built without them, silently (:4971). Email failure: dialog 'Email not sent' with the server's text. Approve: see G06-S6.
- **Feedback and destructive actions:** Mixed: dialogs for email, snackbars for approve and review, a browser download for the PDF followed by the snackbar 'Saved Quotation-{number}.pdf to your downloads.' (lib/core/utils/export/pdf_deliver.dart:42-55), nothing for remove-media. An approved tile has no decision button left, so an approval cannot be undone from here (G06-P87). Email sends on one press with no confirmation (G06-P31).
- **Narrow width (~390px):** Breaks. The tile is one `Row` (:4691): an Expanded text column, the price column, up to three icon buttons, 'Revise', 'Reject' and 'Approve'. The fixed part is roughly 480-520px against about 294px available at 390px (G06-P26). Even at the dialog's full 900px the text column is about 320px.
- **Design system:** Older system with the most hand-tuning in the range: `cc.*` colours, one raw `Color(0x111E8E5A)` (:4679), `AppColors.goldGradient`, `Colors.white`, `fontSize` literals 8.5, 10.5, 11, 11.5, 12, 14, 17.
- **Grid:** loading n/a · empty n/a · error raw · feedback mixed · confirms destructive partial · narrow breaks · design system old

### G06-S9 Remove media?

- **Where:** `lib/features/admin/admin_hotel_desk.dart:4855` (dialog). **Reached from:** Icon button 'Remove this media from the quote' on a quotation tile's attachment row (G06-S8, :4850). **Who:** none in the UI; the write needs procurement.manage (firestore.rules:380). **Purpose:** Detaches a wrong or supplier-branded file from a quote before approval can copy anything from it to the customer.
- **Primary action:** Remove
- **Data shown:** Text (:4859-4863): 'Detaches the supplier's file and any AI-extracted details from this quote. The supplier's sheet keeps its own copy. This cannot be undone here.'
- **Actions available:** 'Keep'; 'Remove' (default filled colour, not red). Remove updates `hotelQuotes/{id}`: attachmentUrl and archivedUrl emptied, `ticket` deleted, extractStatus 'removed', extractNote 'media removed by admin at review' (:4877-4887).
- **Loading / empty / error:** No loading, no error handling: the write is not wrapped (G06-P34).
- **Feedback and destructive actions:** None — the tile changes to the 'MEDIA REMOVED' badge when the stream updates.
- **Narrow width (~390px):** Ok.
- **Design system:** Older system: Material AlertDialog, default button colours.
- **Grid:** loading none · empty n/a · error silent · feedback none · confirms destructive yes · narrow ok · design system old

### G06-S10 Quotation emailed / Email not sent

- **Where:** `lib/features/admin/admin_hotel_desk.dart:5010` (dialog). **Reached from:** The mail icon on an approved quotation tile (G06-S8, :4982) — the dialog is the result, not a confirmation. **Who:** procurement.manage (:4996). **Purpose:** Tells staff whether the quotation email reached the gateway.
- **Primary action:** Close
- **Data shown:** 'Quotation emailed' — 'Sent to {email} from the company Google account.' (:5013-5015). 'Email not sent' — the exception text with 'Exception: ' removed (:5030-5033).
- **Actions available:** 'Close'.
- **Loading / empty / error:** No loading indicator between the press and the dialog; the icon stays enabled.
- **Feedback and destructive actions:** This dialog is the feedback. The email itself goes on a single press (G06-P31).
- **Narrow width (~390px):** Ok.
- **Design system:** Older system: Material AlertDialog.
- **Grid:** loading none · empty n/a · error raw · feedback dialog · confirms destructive no · narrow ok · design system old

### G06-S11 Ticket details — {request number}

- **Where:** `lib/features/admin/admin_hotel_desk.dart:5396` (dialog). **Reached from:** Link 'Ticket details' on a quotation tile (G06-S8, :4911), shown whenever the quote has an attachment or a read status — on every service, not only flights. **Who:** none in the UI; the writes need procurement.manage (firestore.rules:380). **Purpose:** Lets a person correct the flight details that were read automatically off the supplier's screenshot before they reach a customer.
- **Primary action:** Save (mark reviewed)
- **Data shown:** The read note, if any, in blue-gold with an info icon (:5406-5419). 19 text fields in two columns (:5368-5388): 'Airline', 'Flight number', 'From (airport)', 'To (airport)', 'Depart date (YYYY-MM-DD)', 'Depart time (HH:MM)', 'Arrive date', 'Arrive time', 'Duration', 'Stops (0 = direct)', 'Via (stop cities)', 'Return flight number', 'Return depart date', 'Return depart time', 'Return arrive date', 'Return arrive time', 'Cabin', 'Baggage', 'Notes (customer-visible)'.
- **Actions available:** 'Re-run extraction' (only with an attachment, :5450-5469) — clears extractStatus and stamps extractRequestedAt on `hotelQuotes/{id}`, then closes. 'Cancel'. 'Save (mark reviewed)' (:5474-5491) — writes the `ticket` map and extractStatus 'reviewed'.
- **Loading / empty / error:** No loading, no error handling on either write (G06-P38).
- **Feedback and destructive actions:** None beyond the dialog closing and the tile badge changing to 'REVIEWED' or 'PROCESSING'.
- **Forms:** No validation of any field; dates and times are free text with the format in the label; a non-number in 'Stops' is saved as empty (G06-P37). No required markers.
- **Narrow width (~390px):** Risky — width from dialogWidth(context, 520) (:5401) clamps to the screen, but the two-column rows (:5423) leave about 140px per field, which cuts labels such as 'Depart date (YYYY-MM-DD)'.
- **Design system:** Older system: Material AlertDialog and TextField, `cc.gold700`.
- **Grid:** loading none · empty n/a · error silent · feedback none · confirms destructive no · narrow risky · design system old

### G06-S12 {n} supplier(s) still in the old list

- **Where:** `lib/features/admin/admin_hotel_desk.dart:5505` (banner). **Reached from:** Top of the VENDORS tab (G06-S13) whenever a supplier exists in the old `hotelVendors` collection and not in the listed vendors (:5623-5629). **Who:** none in the UI; the copy writes `vendors` documents, which needs procurement.vendors (firestore.rules:366). **Purpose:** Offers to copy suppliers from the old list into the current one so they are not missing from the desk.
- **Primary action:** Move them across
- **Data shown:** Heading '{n} supplier(s) still in the old list' and (:5566-5569): 'Suppliers moved from "hotelVendors" to "vendors" — the same people also supply transport, tickets and ground handling, so the name no longer fits. Nothing is deleted and the old list stays exactly as it is.'
- **Actions available:** 'Move them across' (:5575-5589) — AdminRepo.migrateVendors (lib/features/admin/admin_providers.dart:590): copies each `hotelVendors` document to `vendors` unless one with that id exists, and writes an audit entry.
- **Loading / empty / error:** Loading: the button shows a small spinner and 'Moving…' and is disabled (:5580-5587). Error: red snackbar 'Could not migrate: ' + raw exception, 10 seconds (:5536-5540).
- **Feedback and destructive actions:** Green snackbar '{n} supplier(s) moved across, {m} already there. The old list is untouched.' for 8 seconds (:5524-5530). Nothing destructive.
- **Narrow width (~390px):** Risky — icon, an Expanded text block and a ~170px button in one Row (:5556); at 390px the text is left about 130px and runs to a dozen lines.
- **Design system:** Older system: `cc.gold100`/`gold500`/`gold700`/`ink800`, `AppType.h3().copyWith(fontSize: 14)`.
- **Grid:** loading spinner · empty n/a · error raw · feedback snackbar · confirms destructive n/a · narrow risky · design system old

### G06-S13 VENDORS

- **Where:** `lib/features/admin/admin_hotel_desk.dart:5596` (tab). **Reached from:** Procurement Desk, second tab 'VENDORS' (lib/features/admin/admin_hotel_desk.dart:2386). The desk chips in the header ('All desks', one per service, 'Campaigns' — part 1, :527-537) narrow the list to suppliers serving that desk (:5615-5620). **Who:** procurement.vendors shows 'Add vendor', 'Edit' and 'Delete vendor' (:5608-5609). 'Test connection', 'Sync this sheet now' and 'View details' show to every desk user. **Purpose:** The supplier book: who the agency buys from, whether each supplier's sheet connection is healthy, and how often their quotes are accepted.
- **Primary action:** Add vendor
- **Data shown:** Intro line (:5636-5638): 'Each vendor works in their own Google Sheet — one shared layout for every service; suppliers fill the tinted answer columns for the services they quote.' One row per vendor: a round avatar with the first letter (slightly greyer when the vendor is inactive, :5696-5697); the name; a red pill 'SYNC FAILING' with the error as a tooltip (:5712-5721); one clipped line (:5724-5738) '{n} quotes · {n}% accepted · pull {date time} · tabs {date time}', plus ' · started {action} {HH:mm}, no result recorded' (:7859) and ' · token not updated in sheet' when they apply; under it, when there is an error, a red expandable line 'error: …' with a 'Copy' button once open (_VendorSubtitle, :7784). No column for services, phone, tier, owner or active.
- **Actions available:** Header: 'Excel' (:5646-5654) — exportSheet 'mavensfly-vendors' (.xlsx); 'PDF' (:5656-5666) — exportPdf 'Vendor list'; both hidden when the list is empty; 'Add vendor' (:5673-5681) › G06-S18. Per row, icon buttons with tooltips: 'Test connection' (:5750) › G06-S14; 'Sync this sheet now' (:5760-5777) — syncVendorSheet (:289) reads the vendor's sheet and writes `hotelQuotes`; 'View details' (:5778) › G06-S16; 'Edit' (:5788) › G06-S18; 'Delete vendor' (red, :5798) › G06-S15. Tapping the row itself does nothing.
- **Loading / empty / error:** Loading: none — the list is `vendorsProvider.value ?? []` (:5610), so while it loads, and if the read fails, staff see the empty text. Empty: 'No vendors yet — add your first supplier.' centred, plain text (:5687). Error: silent, same empty text (G06-P42). The same first-use text also shows when a desk chip is selected and no supplier serves that desk (G06-P85).
- **Feedback and destructive actions:** Sync: snackbar 'Synced {n} quotation(s) from {vendor}.' or the error text (:5770-5773), with no progress shown while it runs. Delete confirms (G06-S15).
- **Narrow width (~390px):** Breaks. The header Row (:5630) has an Expanded sentence and three intrinsic buttons (~335px), leaving the sentence about 20px at 390px (G06-P43). Each row's trailing block is up to five icon buttons (~200px) beside a 40px avatar, leaving under 100px for the name and the status line.
- **Design system:** Older system: Material ListTile, CircleAvatar, IconButton; `cc.ink50`, `cc.mist`, `cc.error`, `cc.ink800`; `_deskPill`; `fontSize` 12, 14.5, 15.
- **Grid:** loading none · empty plain · error silent · feedback snackbar · confirms destructive yes · narrow breaks · design system old

### G06-S14 Connection test — {vendor}

- **Where:** `lib/features/admin/admin_hotel_desk.dart:5893` (dialog). **Reached from:** Row icon 'Test connection' on the VENDORS tab (G06-S13, :5750). **Who:** none in the UI. A successful test also writes `vendors/{id}.tokenOk`, which needs procurement.vendors (firestore.rules:366-367); without that right the dialog reports a working connection as 'Unreachable from this browser' (G06-P83). **Purpose:** Tries the vendor's sheet web address from the browser and says whether it answered and accepted the shared token.
- **Primary action:** Close
- **Data shown:** One of (:5871-5890): 'Reachable, but it answered a sign-in PAGE — redeploy the Apps Script with "Who has access: Anyone".'; 'Reachable but UNAUTHORISED — the sheet's SHARED_TOKEN does not match. Open the sheet's Apps Script and paste the current token.'; 'Connected and authorised.'; 'Unexpected answer: {first 120 characters}'; 'Unreachable from this browser ({exception}). This can be a cross-origin limit rather than a real fault — the server-side sync verifies it properly every 15 minutes; check "last sync" and "last error" on this row after the next run.' With no address saved: snackbar 'No endpoint URL saved for this vendor.' (:5854).
- **Actions available:** 'Close'. Behind it (:5858-5882): reads `settings/integrations` for the sheet token, HTTP GET to the vendor's address with `action=rows&token=…` (8 second limit), and on success sets `vendors/{id}.tokenOk` true.
- **Loading / empty / error:** No progress shown for up to 8 seconds. The `settings/integrations` read is outside the try block (:5858), so a refusal there shows nothing.
- **Feedback and destructive actions:** The dialog is the feedback.
- **Narrow width (~390px):** Ok.
- **Design system:** Older system: Material AlertDialog.
- **Grid:** loading none · empty n/a · error raw · feedback dialog · confirms destructive n/a · narrow ok · design system old

### G06-S15 Delete {vendor}?

- **Where:** `lib/features/admin/admin_hotel_desk.dart:5919` (dialog). **Reached from:** Row icon 'Delete vendor' on the VENDORS tab (G06-S13, :5798). **Who:** procurement.vendors (:5797). **Purpose:** Confirms removing a supplier record and steers staff to switching the supplier off instead.
- **Primary action:** Delete permanently
- **Data shown:** (:5925-5936) 'This supplier has given {n} quotation(s). Those stay on the requests they belong to, but will show a supplier that no longer exists.' or 'This supplier has given no quotations yet.'; then 'If you only want them to stop receiving new requests, close this and switch Active off instead — the history stays intact and you can switch them back on later.'
- **Actions available:** 'Cancel'; 'Delete permanently' (red) — AdminRepo.deleteDoc('vendors', id) with a log entry 'Deleted vendor {name}' (:5954-5956).
- **Loading / empty / error:** No loading. Error snackbar 'Could not delete: ' + raw exception (:5964).
- **Feedback and destructive actions:** Snackbar '{vendor} deleted.' (:5959).
- **Narrow width (~390px):** Ok.
- **Design system:** Older system: Material AlertDialog, `cc.error`.
- **Grid:** loading none · empty n/a · error raw · feedback snackbar · confirms destructive yes · narrow ok · design system old

### G06-S16 {vendor name} (vendor details)

- **Where:** `lib/features/admin/admin_hotel_desk.dart:6063` (dialog). **Reached from:** Row icon 'View details' on the VENDORS tab (G06-S13, :5778). **Who:** none — including for the 'Edit' button, which the list hides without procurement.vendors. **Purpose:** A read-only summary of one supplier: contact, sheet connection, and how their quotes have done.
- **Primary action:** Edit
- **Data shown:** Title: the vendor name, with a grey 'INACTIVE' pill when switched off (:6081-6091). Rows (label column 170px): 'Services' (the stored keys, e.g. 'flight, groupTicket', or 'every service (nothing selected)'), 'Contact', 'Phone', 'Drive folder' (a link, label column 110px), 'WhatsApp on new request' yes/no, 'Quote sheet' (the full URL or 'not set'), 'Sheet endpoint' ('configured' or red 'NOT CONFIGURED — new requests will not reach them'), 'Last sync', 'Last error' (red), 'Quotations received', 'Accepted' ('{n} ({n}%)'), and 'RECENT QUOTES' — up to 8 lines '{request number} · Rs … · {room type}' (:6100-6168); the figure is the supplier's own number printed as rupees whatever currency it was quoted in (G06-P86). Not shown: tier, priority, owner, email, 'Include in auto fan-out', WhatsApp verified, sheet id, tab sync time.
- **Actions available:** 'Test connection' (:6175-6227) › G06-S17; 'Open sheet' (:6229-6233) — opens the sheet URL; 'Close'; 'Edit' (filled, :6237-6246) — closes this and opens G06-S18.
- **Loading / empty / error:** No loading (falls back to the vendor passed in). No error state.
- **Feedback and destructive actions:** None needed; nothing here writes.
- **Narrow width (~390px):** Risky — width from dialogWidth(context, 520) (:6094); with a fixed 170px label column (:6255) the value column is about 125px at 390px, and four action buttons wrap to two or three lines.
- **Design system:** Older system: Material AlertDialog, `AppType.bodySmall`/`eyebrow`, `cc.mist`, `cc.info`, `cc.error`, `fontSize` 9, 12, 12.5.
- **Grid:** loading none · empty n/a · error none · feedback n/a · confirms destructive n/a · narrow risky · design system old

### G06-S17 {vendor} — connection test

- **Where:** `lib/features/admin/admin_hotel_desk.dart:6182` (dialog). **Reached from:** Button 'Test connection' in the vendor details dialog (G06-S16, :6226). **Who:** no gate. **Purpose:** Checks the vendor's wiring step by step in both directions and lists each result with a tick or a cross.
- **Primary action:** Close
- **Data shown:** Lines from _diagnoseVendor (:5981-6054), each with a green tick or red cross, selectable. Examples: 'Outbound: no sheet endpoint. New requests will NOT reach this vendor. Deploy tool/sheets/mavensfly-sheet-endpoint.gs on their sheet and paste the /exec URL into Edit.'; 'Outbound: that endpoint does not look like a published Apps Script Web App. It should start https://script.google.com/ and end in /exec.'; 'Outbound: endpoint configured.'; 'Inbound: no quote sheet URL, so their quotations cannot be read back into the CRM.'; 'Inbound: sheet reachable, {n} data row(s).'; 'Inbound: no "Request No" column, so nothing can be matched to a request. Found: …'; 'Inbound: {n} row(s) match a live request.'; 'Inbound: ' + raw exception.
- **Actions available:** 'Close'. Behind it: SheetsSyncService.fetchRows on the vendor's sheet (:6019).
- **Loading / empty / error:** No progress shown while the sheet is fetched (:6177-6181).
- **Feedback and destructive actions:** The dialog is the feedback.
- **Narrow width (~390px):** Ok — dialogWidth(context, 520).
- **Design system:** Older system: Material AlertDialog, `cc.success`/`cc.error` icons, `fontSize: 12.5`.
- **Grid:** loading none · empty n/a · error raw · feedback dialog · confirms destructive n/a · narrow ok · design system old

### G06-S18 Add vendor / Edit vendor — {name}

- **Where:** `lib/features/admin/admin_hotel_desk.dart:6275` (dialog). **Reached from:** 'Add vendor' on the VENDORS tab (:5673); row icon 'Edit' (:5788); 'Edit' in the vendor details dialog (:6237). **Who:** procurement.vendors on the tab's buttons (:5672, :5787); not checked when opened from vendor details. Saving needs procurement.vendors (firestore.rules:366-367). **Purpose:** Creates or edits a supplier: what they supply, how to reach them, how requests are sent to them, and their Google Sheet.
- **Primary action:** Save
- **Data shown:** Top: a reserved 48px strip that shows gateway progress and results (G06-S19). Then one scrolling column, 460px wide.
- **Actions available:** 'Cancel' and 'Save' (:7761-7764). Save (:6451-6527) writes the whole vendor to `vendors` via AdminRepo.saveDoc (add for new, set-merge for existing) with the log line 'Hotel vendor {name}', then closes. In the form: 'Send code' (gateway `vendorOtpSend`, :6560), 'Enter code' › G06-S20, 'Mark verified' and 'Clear' (local only until Save, :7497, :7503). Turning OFF 'Include in auto fan-out' or 'Active vendor' asks first (G06-S22). The Sheet Gateway buttons are G06-S19.
- **Loading / empty / error:** No loading on Save (a re-entry guard only, :6512). Save failure: snackbar 'Nothing was saved: ' + raw exception (:6521-6522), behind the dialog. URL and Sheet ID errors show inline under the field and, on Save, again as a snackbar (:6464-6467).
- **Feedback and destructive actions:** Success: the dialog closes; no message. 'Cancel' or a tap outside drops every change without asking. Saving an existing vendor also resets its sync record (G06-P4).
- **Forms:** In order (:7327-7633): 'Supplies which services?' — 8 chips 'Hotels', 'Transport & Ziyarat', 'Air tickets', 'Umrah', 'Hajj', 'Visas', 'Tours & holidays', 'Group tickets', with the note 'Leave all unticked and this vendor hears about every request. A vendor who receives too much is a nuisance; one who receives nothing is a hole in the pipeline.' and a line listing the sheet columns for the ticked services; 'Vendor name'; 'Contact person / email'; 'WhatsApp / phone'; 'Email (contracts, rate cards)' (helper 'Requests and reminders go by WhatsApp; this is for the paper trail'); 'Owned by' (dropdown: 'No owner' + every department) and 'Priority' (helper 'Higher first. Blank = unranked'); 'Their Drive folder (optional)'; 'Google Sheet URL (their quote sheet)' (helper 'Private sheet. Share it with the vendor's email as Editor — use the Re-share button. Never set it to "Anyone with the link".'); 'Sheet endpoint URL (…/exec)' (helper 'Apps Script Web App — new requests append themselves. Setup: tool/sheets/mavensfly-sheet-endpoint.gs'); switch 'WhatsApp on every new request' ('Off = their sheet fills silently, no message'); the verification line 'WhatsApp number verified' or 'Not verified — messages will still be SENT to this number. Verifying only proves it is a live WhatsApp account and reaches this supplier.'; 'Tell us when this vendor quotes' ('Default (global setting)', 'Always notify', 'Never notify'); 'Tier' ('Preferred', 'Standard', 'Backup'); a boxed pair of switches 'Include in auto fan-out' ('Off keeps them on the books without sending them anything') and 'Active vendor'; then 'Sheet Gateway'. Validation: inline on the two URL fields and the Sheet ID as typed (:7420, :7438, :7613), and those three block Save; nothing else is checked — the name may be empty (G06-P58). No required markers. Two helper texts say the opposite of what the server does: 'Leave all unticked and this vendor hears about every request' (G06-P79) and 'Higher first. Blank = unranked' (G06-P80).
- **Narrow width (~390px):** Breaks. dialogWidth(context, 460) (:7311) clamps the dialog, but the verification line (:7456-7506) is a Row with an Expanded sentence, a Spacer and up to three text buttons (~300px): on a phone it overflows, and even at the full 460px the sentence is squeezed into a column about 70px wide (G06-P62). 'Owned by' sits beside a fixed 150px 'Priority' field (:7399).
- **Design system:** Older system: Material AlertDialog, TextField, DropdownButtonFormField, SwitchListTile, FilterChip; `cc.line`, `cc.success`, `cc.textTertiary`, `cc.ink500`; raw `TextStyle(fontSize: 11.5)`.
- **Grid:** loading none · empty n/a · error raw · feedback mixed · confirms destructive partial · narrow breaks · design system old

### G06-S19 Sheet Gateway (sheet tools and status strip inside the vendor form)

- **Where:** `lib/features/admin/admin_hotel_desk.dart:7596` (panel). **Reached from:** Bottom section of the vendor form (G06-S18), under the heading 'Sheet Gateway' (:7596); its progress and result strip is pinned at the top of the same dialog (_gwStatusStrip, :7219). **Who:** procurement.manage for every button (_canUseGateway, :6289). Without it the buttons are disabled under the note 'Read-only: creating, syncing and re-sharing a vendor sheet needs the Procurement · Manage permission. Ask an admin, or ask a colleague who has it to run it.' (:7640-7642). **Purpose:** Creates the supplier's Google Sheet, keeps its tabs and columns in the expected layout, and manages who it is shared with.
- **Primary action:** 'Create sheet' (tonal filled) when the vendor has no sheet; once a sheet exists there are nine outlined buttons of equal weight and no primary.
- **Data shown:** Field 'Vendor Sheet ID' (helper 'The ~44-character Drive file id from the sheet URL, between /d/ and /edit. NOT the Gateway token.'). Under it either (:7623-7628) 'No sheet yet. "Create sheet" builds one with a tab per ticked service, files it in the company Drive and emails this vendor an Editor invite - no Apps Script, no copying. For a LEGACY vendor, paste their Google Sheet URL above (or the id here) and press "Migrate to Gateway".' or 'Gateway will deliver to sheet {id}.' At the bottom, for a saved vendor that has synced (:7741-7746): green 'Last verified by the server: {d MMM, HH:mm}' or red 'Last server sync failed ({time}): {error}'. Status strip while running (:7262-7266): '{operation} on {first 12 characters of the sheet id}… — running, {n}s elapsed. Apps Script can take up to two minutes. Do not press again; the seconds above are still counting, so it has not stopped.' After: the result in green or red, selectable, scrolling inside 170px.
- **Actions available:** No sheet: 'Create sheet' (:7647) — gateway `createVendorSheet`, then stores sheetId/sheetUrl on `vendors/{id}`, then gateway `reshareVendorSheet` (:7036-7098). With a sheet (:7652-7716): 'Sync tabs' — `syncVendorTabs`, 7 minute limit; 'Verify layout' — `verifyLayout`; 'Repair formatting' — `syncVendorTabs` with force; 'Plan migration (dry run)' — `planMigration`, 5 minute limit; 'Re-share' — `reshareVendorSheet`; 'Make private' — `makeSheetPrivate`; 'Revoke access' › G06-S21 › `revokeVendorAccess`; 'Migrate to Gateway' (only when the endpoint URL field is filled) — `allowSheet` then `testGateway`; 'Test now' — `testGateway`. Each start also stamps `lastGatewayAttemptAt`/`lastGatewayAction` on the vendor (:6433-6436); sync results are stored as `lastLayoutCheck`, `syncHealthy`, `lastSyncError`, `lastTabSyncAt` (:6827-6841).
- **Loading / empty / error:** Loading: the pinned strip with a spinner and a seconds counter; all gateway buttons disabled while one runs. Errors: inline in the strip, e.g. 'Sync failed: …', 'Dry run failed: …', 'verifyLayout failed: …', '{action name} failed: …', 'Create sheet FAILED: … Check the Vendors folder in Drive before pressing again — the sheet may exist even though this failed.', and after seven minutes 'STILL RUNNING after seven minutes — this is the browser giving up, NOT the script failing. …' (:6774-6779).
- **Feedback and destructive actions:** Mostly inline in the strip (good). But 'Send code'/'Enter code', 'Migrate to Gateway' and the 'add an email first' checks answer with snackbars behind the dialog (G06-P65). 'Revoke access' confirms; 'Sync tabs' and 'Repair formatting', which rewrite the supplier's live sheet, do not (G06-P66). On 'Add vendor', before any record exists, 'Create sheet' still reports 'ID … — saved on the vendor record.' (G06-P84).
- **Narrow width (~390px):** Ok — the buttons are in a Wrap (:7645) and the strip is full width.
- **Design system:** Older system: Material FilledButton.tonalIcon / OutlinedButton.icon, `cc.success`/`cc.error` tints, `AppType.eyebrow`, `AppType.bodySmall().copyWith(fontSize: 11.5)`.
- **Grid:** loading spinner · empty plain · error raw · feedback mixed · confirms destructive partial · narrow ok · design system old

### G06-S20 Vendor's code

- **Where:** `lib/features/admin/admin_hotel_desk.dart:6576` (dialog). **Reached from:** Text button 'Enter code' on the WhatsApp verification line of the vendor form (G06-S18, :7492), after 'Send code'. **Who:** procurement.manage (:7493). **Purpose:** Takes the 6-digit code the supplier received on WhatsApp to prove the number is theirs.
- **Primary action:** Verify
- **Data shown:** One number field, label '6-digit code the vendor received' (:6585).
- **Actions available:** 'Cancel'; 'Verify' — gateway `vendorOtpCheck` with vendorId and code (:6600-6604).
- **Loading / empty / error:** While checking, the 'Send code' button reads 'Working…'. Failure: snackbar 'Not verified: ' + server text (:6611).
- **Feedback and destructive actions:** Snackbar 'Verified — this vendor's WhatsApp is confirmed reachable.' (:6608), behind the vendor form.
- **Forms:** No length or digit check; an empty code closes the dialog and does nothing (:6597).
- **Narrow width (~390px):** Ok.
- **Design system:** Older system: Material AlertDialog.
- **Grid:** loading none · empty n/a · error raw · feedback snackbar · confirms destructive n/a · narrow ok · design system old

### G06-S21 Revoke this vendor's access?

- **Where:** `lib/features/admin/admin_hotel_desk.dart:7164` (dialog). **Reached from:** Button 'Revoke access' in the Sheet Gateway panel (G06-S19, :7700). **Who:** procurement.manage. **Purpose:** Confirms removing the supplier's access to their Google Sheet.
- **Primary action:** Revoke
- **Data shown:** '{email} loses the sheet immediately. The sheet and its full history stay with MavensFly.' (:7168-7169). The email is the 'Email' field, or failing that the 'Contact person / email' field — which may be a person's name or empty.
- **Actions available:** 'Cancel'; 'Revoke' (default filled colour) — gateway `revokeVendorAccess` with sheetId and email (:7181-7182).
- **Loading / empty / error:** Progress and result in the pinned strip: 'Working on … — running' then 'Access revoked.' or 'revokeVendorAccess failed: …'.
- **Feedback and destructive actions:** Inline, in the strip.
- **Narrow width (~390px):** Ok.
- **Design system:** Older system: Material AlertDialog, default colours.
- **Grid:** loading none · empty n/a · error raw · feedback inline · confirms destructive yes · narrow ok · design system old

### G06-S22 Turn off "{setting}" for {vendor}?

- **Where:** `lib/features/admin/admin_hotel_desk.dart:7190` (dialog). **Reached from:** Switching OFF 'Include in auto fan-out' or 'Active vendor' in the vendor form (G06-S18, :7563, :7579). Switching on asks nothing. **Who:** no gate. **Purpose:** Stops a live supplier being switched off by a stray click.
- **Primary action:** Turn it off
- **Data shown:** Title 'Turn off "Include in auto fan-out" for {name}?' with 'They stay on the books but stop receiving new requests automatically.', or 'Turn off "Active vendor" for {name}?' with 'They will stop receiving requests entirely.' (:7193-7194, :7563-7580).
- **Actions available:** 'Keep it on'; 'Turn it off' (red). Only flips the switch in the form; nothing is written until 'Save'.
- **Loading / empty / error:** None.
- **Feedback and destructive actions:** The switch moves. The dialog does not say the change still needs 'Save'.
- **Narrow width (~390px):** Ok.
- **Design system:** Older system: Material AlertDialog, `cc.error`.
- **Grid:** loading n/a · empty n/a · error n/a · feedback inline · confirms destructive yes · narrow ok · design system old

### G06-S23 HOTELS

- **Where:** `lib/features/admin/admin_hotel_desk.dart:7875` (tab). **Reached from:** Procurement Desk, fourth tab 'HOTELS' (lib/features/admin/admin_hotel_desk.dart:2388). **Who:** none in the UI; writing `hotels` needs super admin or a service department (firestore.rules:347). **Purpose:** Manages the hotel entries shown in the public hotel directory — website content, not procurement.
- **Primary action:** Add hotel
- **Data shown:** Intro (:7885-7886): 'Published hotels appear in the public directory on /hotels with a one-tap availability request.' One row per hotel: a round hotel icon (greyer when hidden); '{name} · {n}-star'; '{city}, {country} · {distance} · HIDDEN' (:7916-7922).
- **Actions available:** 'Add hotel' (:7889-7896) › G06-S24. Per row: one pencil icon with no tooltip (:7927-7932) › G06-S24. No delete, no reorder, no search; tapping the row does nothing.
- **Loading / empty / error:** Loading: none — `adminHotelsProvider.value ?? []` (:7880), so staff see the empty text while it loads and when the read fails. Empty: 'No hotels published yet.' (:7902).
- **Feedback and destructive actions:** None on this tab.
- **Narrow width (~390px):** Risky — the header Row is an Expanded sentence beside a ~130px button; workable, with the sentence wrapping to four or five lines.
- **Design system:** Older system: Material ListTile, CircleAvatar; `cc.ink50`, `cc.mist`, `cc.ink700`, `cc.ink800`.
- **Grid:** loading none · empty plain · error silent · feedback none · confirms destructive n/a · narrow risky · design system old

### G06-S24 Add hotel / Edit {hotel name}

- **Where:** `lib/features/admin/admin_hotel_desk.dart:7941` (dialog). **Reached from:** 'Add hotel' on the HOTELS tab (:7889) or a row's pencil icon (:7927). **Who:** none in the UI; saving needs super admin or a service department (firestore.rules:347). **Purpose:** Creates or edits one hotel entry for the public directory.
- **Primary action:** Save
- **Data shown:** Fields only.
- **Actions available:** 'Cancel'; 'Save' (:8073-8077) — AdminRepo.saveDoc('hotels', id, …) with the log line 'Hotel {name}' (:8008-8010), then closes.
- **Loading / empty / error:** No loading on Save (a re-entry guard only, :8005). Failure: snackbar 'Nothing was saved: ' + raw exception (:8014-8015), behind the dialog.
- **Feedback and destructive actions:** Success: the dialog closes, no message. 'Cancel' drops changes without asking.
- **Forms:** (:8040-8069) 'Hotel name', 'Country' (pre-filled 'Saudi Arabia'), 'City', 'Area (e.g. Ajyad, Central Zone)', 'Distance (e.g. 450m from Haram)', 'Category (Economy / Premium / 5-Star)', 'Main image URL', 'Facilities (comma separated)', 'Room types (comma separated)', 'Description' (3 lines), 'Stars' dropdown ('Unrated', '2-star', '3-star', '4-star', '5-star'; default 4-star) and a switch followed by the word 'Visible' or 'Hidden' (default Visible). No validation and no required markers — an entry with no name can be saved and is visible to the public at once (G06-P72).
- **Narrow width (~390px):** Risky — dialogWidth(context, 460) clamps the dialog; the last line is a Row with a Spacer between the stars dropdown and the switch (:8050-8069), about 260px of fixed content in about 294px.
- **Design system:** Older system: Material AlertDialog, TextField (isDense), DropdownButton, Switch; `AppType.bodySmall`.
- **Grid:** loading none · empty n/a · error raw · feedback none · confirms destructive n/a · narrow risky · design system old

### G06-S25 RECENT SYNC FAILURES / No sync failures recorded.

- **Where:** `lib/features/admin/admin_hotel_desk.dart:8088` (panel). **Reached from:** Inside the 'Confirmed Booking Data' dialog (part 1, lib/features/admin/admin_hotel_desk.dart:795, placed at :910), opened from the 'Booking Data' button in the desk header (:2255), when a booking sheet is connected. **Who:** Reading `bookingMirrorLog` needs bookings.view or crm.edit (firestore.rules:960). **Purpose:** Shows the last five failures of the job that copies confirmed bookings to the booking sheet.
- **Primary action:** none
- **Data shown:** Red heading 'RECENT SYNC FAILURES', then up to five lines '{booking} · attempt {n} · {error text}' (two lines each, 11px, :8116-8121), then 'These are retried automatically every five minutes. A booking that keeps failing is still safe — the CRM is the record.' (:8124-8125). No time is shown on a line.
- **Actions available:** None. The data is read once when the panel opens (:8136-8145); there is no refresh.
- **Loading / empty / error:** Loading: the text 'Checking recent syncs…' (:8096), no spinner. Empty: a green tick and 'No sync failures recorded.' (:8099-8107). Error: a failed read shows the same green tick and 'No sync failures recorded.' (G06-P77).
- **Feedback and destructive actions:** n/a.
- **Narrow width (~390px):** Ok — text only.
- **Design system:** Older system: `AppType.bodySmall`/`eyebrow`, `cc.success`, `cc.error`, `cc.textSecondary`, `cc.textTertiary`.
- **Grid:** loading none · empty designed · error silent · feedback n/a · confirms destructive n/a · narrow ok · design system old

### G06-S26 Vendor row status line: '{n} quotes · {n}% accepted · pull … · tabs …' with expandable 'error: …' [added on verification]

- **Where:** `lib/features/admin/admin_hotel_desk.dart:7784` (widget, `_VendorSubtitle`). **Reached from:** Second line of every vendor row on the VENDORS tab (G06-S13, :5723-5747). **Who:** no gate. **Purpose:** Puts a vendor's quote count, acceptance rate and sync times on one clipped line and, when the last sync left an error, adds a red line that expands to the full text with a copy button.
- **Primary action:** none.
- **Data shown:** Line 1, a single line cut with an ellipsis (:7801-7802, :7808-7809): '{n} quotes · {n}% accepted · pull {date time} · tabs {date time}' plus, when they apply, ' · started {action} {HH:mm}, no result recorded' (:7859) and ' · token not updated in sheet' (:5738). Line 2, only when there is an error: a red chevron and 'error: {text}' on one clipped line (:7822-7825). A dropped connection on the agency's side is shown as 'error: unknown — retrying on the next pull' (:5745, G06-P90).
- **Actions available:** Tapping line 2 opens it to the full, selectable error text, and closes it again (:7810-7811). When open, an icon button with the tooltip 'Copy' copies the error (:7828-7834).
- **Loading / empty / error:** n/a — it draws what the row gives it. The error text is whatever the sync stored, raw exception text included.
- **Feedback and destructive actions:** 'Copy' gives no confirmation (G06-P16). Nothing destructive.
- **Narrow width (~390px):** Risky — the row's trailing icon buttons (G06-S13) leave this line under 100px, so the facts are cut after the first item and the warnings at the end are never seen (G06-P44).
- **Design system:** Older system: `AppType.bodySmall().copyWith(fontSize: 11.5)`, `cc.error`, Material InkWell and IconButton.
- **Grid:** loading n/a · empty n/a · error raw · feedback none · confirms destructive n/a · narrow risky · design system old

## UX problems

90 problems: 5 blocker, 53 major, 32 minor. Entries marked [added on verification] were found on the independent re-read of 2026-12-03.

### Blocker

**G06-P1** · error-state · G06-S6 · `lib/features/admin/admin_hotel_desk.dart:5298`
- Code: `'Approve failed midway: $e — check the '`
- Experience: Approve is a chain of separate writes made from the browser (lib/features/admin/admin_hotel_desk.dart:5157-5281): quotes approved/rejected, vendor tally, request status and customer tracker, private costing, selling price, vendor bill. If a later step fails, staff get a red bar with raw exception text telling them to 'check the quote status before retrying' — but the quote is already approved, and an approved tile shows no Approve, Reopen, Revise or Reject button (:5074-5094), so there is nothing to retry with. If the status step failed, the request has no selected quote, so 'Need booking' and 'Payment received' stay grey for good (:4109, :4131); if the last step failed, the customer has a price and the ledger has no vendor bill. The message is also a snackbar behind the dialog (G06-P5). For staff outside Accounts the last step fails every time — see G06-P2.
- Fix: Show the approval as a visible checklist of steps with the failed step named in plain words and a 'Finish approval' action that resumes from that step; the pricing and posting rules themselves stay untouched.

**G06-P2** · error-state · G06-S6 · `lib/features/admin/admin_hotel_desk.dart:5296`
- Code: `? 'Approving needs the procurement.manage '`
- Experience: The last step of Approve posts the vendor bill through AdminRepo.autoPost, whose first act is to read the ledger (lib/features/admin/admin_providers.dart:1156-1161). The ledger can be read and written only by super admins and staff whose department is Accounts (firestore.rules:641-647, :743-744). So for any other desk user who holds the procurement manage right — a Hotels or Ticketing agent — that step is refused every time. By then the quote is approved, the other suppliers are rejected, and the customer's tracker shows the price. The error handler sees the words 'permission-denied' and shows, in red: 'Approving needs the procurement.manage permission — nothing was changed.' Both halves are untrue: the user has that permission, and everything was changed except the bill. No vendor bill exists and nothing on screen says so. (Read from the code and the rules; not run.) The helper's result is also ignored (:5270): when it reports that a voided bill blocked the posting, or that there was nothing to post, the success message still says 'vendor bill posted'.
- Fix: Report the approval and the ledger posting as two separate outcomes, as the invoice save already does (admin_providers.dart saveInvoice): 'Approved. The vendor bill could not be posted from your account — Accounts has been flagged to post it.' Posting rules and permissions unchanged.

**G06-P3** · error-state · G06-S7 · `lib/features/admin/admin_hotel_desk.dart:4634`
- Code: `await db.collection('hotelQuotes').doc(q.id).update({`
- Experience: 'Revise', 'Reject' and 'Reopen' are shown to every desk user (:5074-5093), but the writes need the procurement.manage right (firestore.rules:380, :502) and are not wrapped in any error handling (:4632-4661). A staff member without that right — or anyone on a failed connection — presses 'Reject' or 'Send request', the dialog closes, and nothing at all is shown: no message, the quote unchanged. Worse for a re-quote: if the first write succeeds and the message write fails, the quote is marked 'Revision requested' and drops out of the comparison while the supplier is never told.
- Fix: Gate the three buttons on the same permission as the write (disabled with the reason), run the writes through the shared guarded-action helper so every failure is reported, and only mark the quote as revision-requested once the message is queued.

**G06-P4** · status-clarity · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:6500`
- Code: `final doc = vendor.toMap();`
- Experience: Saving the Edit vendor form writes the whole vendor record, built from the form (:6477-6499). The form does not carry the sync fields, so Vendor.toMap (lib/data/models/vendor.dart:202-233) writes them back as blanks: last pull time and last tab sync time empty, last error empty, 'sync healthy' true, 'token ok' true, last gateway attempt empty. Only 'Active' is protected (:6506-6508). So after changing a phone number, a vendor that showed the red 'SYNC FAILING' badge and its error now shows a clean row reading 'pull — · tabs —'; pressing 'Sync tabs' (which records a failure) and then 'Save' erases that failure. The quote counters are also written back from when the dialog was opened. A second effect: choosing 'Default (global setting)' for 'Tell us when this vendor quotes' is left out of the write (vendor.dart:232), so an earlier 'Always notify' or 'Never notify' silently stays.
- Fix: Save only the fields the form edits (the same rule the code already applies to Active), and write an explicit 'use default' value for the notification choice.

**G06-P79** [added on verification] · status-clarity · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:7357`
- Code: `'Leave all unticked and this vendor hears about every '`
- Experience: Under the service chips the form says 'Leave all unticked and this vendor hears about every request', and the next line repeats 'This vendor hears about every request' (lib/data/vendor_urls.dart:92-93). The form then saves an empty `services` list (:6479; lib/data/models/vendor.dart:204), and the server's supplier selection gives an empty list no requests at all (functions/request-fanout.js:1054-1060; pinned by tool/rules/gateway.test.mjs:242, 'every service unticked -> NO VENDOR MATCHED'). So a vendor saved the way the form invites receives no automatic requests. The console then gives two more answers: the VENDORS list and the details dialog fall back to the old single `service` field, which this form fills with 'hotel' (:6368, :6478), so the same vendor shows only under the Hotels desk chip and its details read 'Services: hotel'. (Read from the code and the server test; not run.)
- Fix: Make the words match what the system does: require at least one service (inline message 'Choose at least one service'), or offer an explicit 'All services' choice that saves every service. The server rule stays as it is.

### Major

**G06-P5** · feedback · G06-S5 · `lib/features/admin/admin_hotel_desk.dart:4467`
- Code: `'$vendor: sheet updated, but WhatsApp did NOT go out'`
- Experience: Every result raised from inside the request dialog — approval, 'Need booking', 'Payment received', reject, re-quote, 'Cannot approve', voucher issued, status moved — is a snackbar on the page underneath the dialog. It is dimmed by the dialog's dark backdrop, and on a short window it sits behind the dialog (640px tall, :3925). The file's own notes record this exact failure for the vendor form ('a bottom-anchored snackbar clips off short viewports', :6345-6347; :7129-7132) and fixed it there with a pinned strip, but not here. The one message that asks staff to pick up the phone — 'sheet updated, but WhatsApp did NOT go out — call them.' — is shown this way for 12 seconds.
- Fix: Report results inside the request detail (an inline result line and a timeline entry), and keep a toast only as a second signal drawn above dialogs.

**G06-P6** (wording corrected on verification) · responsive · G06-S1 · `lib/features/admin/admin_hotel_desk.dart:4142`
- Code: `Text('Move to:',`
- Experience: The footer is one Row (:4056): three buttons sized to their labels, the label 'Move to:' and an Expanded block of seven chips. The fixed part needs about 500px. On a phone (~326px inside the dialog) the chips get no width and the row overflows, so the status chips cannot be used. At the dialog's full 900px width the chips have about 370px and wrap to three or four lines, taking height from the list of quotations inside a dialog capped at 640px. tool/build/check_toolbars.mjs does not catch this Row: the guard only looks at Rows that contain a Spacer and no Expanded, Flexible or Wrap.
- Fix: Make the footer a wrapping action bar: one primary button, a 'More' menu, and a single 'Change status' menu instead of seven chips.

**G06-P7** · status-clarity · G06-S1 · `lib/data/models/procurement.dart:98`
- Code: `'Awaiting your confirmation'`
- Experience: The chips take their text from the status labels, and the label for AWAITING_CUSTOMER_CONFIRMATION is written for the customer's tracker: 'Awaiting your confirmation'. On the staff screen the chip therefore reads 'Move to: … Awaiting your confirmation', as if the agent's own confirmation were wanted. The same label is the success message ('MF-REQ-… › Awaiting your confirmation', :4188) and the audit entry.
- Fix: Give staff screens their own display text ('Waiting for customer') through a display map, leaving the stored status id and the customer-facing label unchanged.

**G06-P8** · destructive-confirm · G06-S1 · `lib/features/admin/admin_hotel_desk.dart:4172`
- Code: `if (s == RequestStatus.cancelled) {`
- Experience: Each chip writes the new status to the customer's public tracker the moment it is tapped (advanceHotelRequest, :241-288). Only 'Cancelled' asks first. A slip onto 'Confirmed' or 'Completed' — chips a few pixels from 'Payment pending' — tells the customer their booking is confirmed, adds a line to the timeline, and can only be 'undone' by tapping another chip, which adds another line.
- Fix: Confirm any move the customer will see ('Tell the customer this booking is confirmed?') and offer Undo for a few seconds after a status change.

**G06-P9** · feedback · G06-S1 · `lib/features/admin/admin_hotel_desk.dart:4109`
- Code: `onPressed: r.selectedQuoteId.isEmpty ||`
- Experience: 'Need booking' and 'Payment received' are grey until a quotation is approved and the user holds the manage right, and 'Approve' on a tile is grey when the supplier said not available (:5096). None of the three says why. A new agent sees dead buttons. The mail icon on the same tile shows the pattern done properly: its tooltip explains each reason (:4983-4988).
- Fix: Show the reason on every disabled action ('Approve a quotation first', 'Needs the Procurement manage permission', 'Supplier said not available').

**G06-P10** · label-jargon · G06-S1 · `lib/features/admin/admin_hotel_desk.dart:4136`
- Code: `label: const Text('Payment received',`
- Experience: 'Payment received' reads like a note that the customer has paid. What it does is message the supplier to issue the ticket or voucher now — the one step the dialog itself calls not reversible (:4411-4412). 'Need booking' likewise reads like a status, not 'ask the supplier to hold this'. The real meaning appears only in the confirmation's title ('Tell the vendor to issue', 'Ask the vendor to book'). Both are plain outlined buttons, lighter than 'Set final rate'.
- Fix: Label the buttons with what they do ('Ask supplier to hold', 'Tell supplier to issue') and give the money-spending one the confirm step it already has plus a clear visual weight.

**G06-P11** · hierarchy · G06-S1 · `lib/features/admin/admin_hotel_desk.dart:4155`
- Code: `for (final s in [`
- Experience: The footer offers ten things at once — three buttons and seven statuses — with no sign of where the request is now or what comes next. The chip for the current status looks the same as the others, any status can be chosen in any order, and 'Rate selected' can be set by hand without any rate being selected.
- Fix: Show the request's current stage as a stepper and offer one primary next step; put manual status changes in a menu that marks the current one.

**G06-P12** · error-state · G06-S1 · `lib/features/admin/admin_hotel_desk.dart:4184`
- Code: `await runGuarded(`
- Experience: A status change is three writes in a row — the request, the customer's tracker, the audit log (:250-287). If the second or third fails, the shared helper shows red 'Failed: ' plus the raw exception (lib/features/admin/widgets/admin_ui.dart:769), although the request's status has already changed and the customer's tracker has not. Staff are told it failed and may tap again.
- Fix: Report partial results in words ('Status changed here, but the customer's tracker did not update — Retry') and never show raw exception text.

**G06-P15** · status-clarity · G06-S3 · `lib/features/admin/admin_hotel_desk.dart:4293`
- Code: `'Read partially — check the document before issuing'`
- Experience: When the supplier's document was only partly read, could not be read, or reading is switched off, the card says so in one small italic grey line under the summary (:4302-4303). The code comment asks for it to be 'as prominent as the facts themselves' (:4222-4224); it is the least prominent thing on the card. The 'missing' list prints the internal field names.
- Fix: Show a warning badge and banner on the card ('Check this document — travel dates were not read') with the missing items in plain words.

**G06-P17** (wording corrected on verification) · destructive-confirm · G06-S4 · `lib/features/admin/admin_hotel_desk.dart:4349`
- Code: `label: Text(issued.isEmpty ? 'Issue voucher' : 'Open voucher',`
- Experience: One press of 'Issue voucher' allocates a numbered customer voucher with no summary of who it is for and no confirmation (the shared helper's own note speaks of a 'confirmation', lib/features/admin/voucher_action.dart:28, but there is none). (Pressing again is safe — the server returns the same number — but the first press cannot be taken back.) Same finding as G04-P30 for the Vouchers tab.
- Fix: Confirm before the first issue with the traveller, service and supplier reference shown; keep 'Open voucher' as a direct link afterwards. Numbering and money rules unchanged.

**G06-P18** (wording corrected on verification) · error-state · G06-S4 · `lib/features/admin/voucher_action.dart:38`
- Code: `openExternal(link.url);`
- Experience: The voucher opens in a new tab only after the network call returns, which browsers treat as an unrequested pop-up and may block; the card then shows only 'Voucher {number}' and an 'Open voucher' button that repeats the same call-then-open path, plus a snackbar behind the dialog; there is no plain link to click. Any failure other than 'not ready' prints the raw exception text (lib/features/admin/voucher_action.dart:71). Shared code, already recorded as G04-P52 and G04-P53; it affects this screen the same way.
- Fix: After issuing, show 'Open' and 'Download' links on the card itself and plain-language errors.

**G06-P20** (wording corrected on verification) · perceived-performance · G06-S5 · `lib/features/admin/admin_hotel_desk.dart:4452`
- Code: `duration: const Duration(seconds: 20)));`
- Experience: After confirming, the only sign of work is a snackbar ('Telling the vendor to issue…') behind the dialog, and it leaves after 20 seconds although the call may wait up to 90 (lib/data/admin_api.dart:75-76) — for the rest of that time nothing on screen says anything is happening. 'Need booking' and 'Payment received' stay enabled, so an agent who sees nothing happen can open the dialog and send the supplier the same instruction again. The same is true of 'Approve' ('Approving…', :5139-5141).
- Fix: Put the pressed button into a busy state and block a second send until the first has answered.

**G06-P23** · form-validation · G06-S7 · `lib/features/admin/admin_hotel_desk.dart:4649`
- Code: `'body': note.text.trim(),`
- Experience: 'Send request' works with the message box empty. The quote is marked 'Revision requested' and an empty message is queued for the supplier's WhatsApp, with the snackbar 'Revision requested — {vendor} will be messaged.'
- Fix: Require a message for a re-quote, with the inline text 'Tell the supplier what to change'.

**G06-P24** · other · G06-S7 · `lib/features/admin/admin_hotel_desk.dart:4571`
- Code: `final note = TextEditingController(text: q.reviewNote);`
- Experience: The box is pre-filled with the quote's previous note. A quote rejected with an internal reason ('Why (internal)… Not sent anywhere'), then reopened, then sent for a re-quote, opens with that internal reason already typed into the box whose text 'The supplier will read … word for word, on WhatsApp'. Pressing 'Send request' sends it.
- Fix: Keep the internal reason and the supplier message as two separate fields; the supplier message always starts empty.

**G06-P26** · responsive · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:4691`
- Code: `child: Row(children: [`
- Experience: Each quotation is one Row: details, price, up to three icon buttons, 'Revise', 'Reject', 'Approve'. The right-hand part needs about 500px. On a phone the details column gets nothing and the row overflows, so the buttons that decide the request are cut off. On a laptop the details column is about 320px, so the vendor name and its badges (a Row that cannot wrap, :4696) and the long joined facts line are cramped.
- Fix: Make the tile a card that stacks: details, then price, then one primary button and a 'More' menu.

**G06-P27** · label-jargon · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:5316`
- Code: `if (t.isEmpty) return 'no flight details yet';`
- Experience: Whenever a quote has an attachment, the tile shows a read-status badge, the words 'no flight details yet' and a 'Ticket details' link (:4897-4918) — on hotel, transport, visa and tour quotes too. A hotel supplier's rate sheet therefore sits beside 'no flight details yet', and the link opens a form of airline and flight-number fields.
- Fix: Show the flight block only on ticket services; for other services show just the attachment and its read status.

**G06-P31** · destructive-confirm · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:5006`
- Code: `'action': 'emailQuote',`
- Experience: The mail icon sends the quotation to the customer from the company account on one press: no confirmation, no preview, and no busy state, so a double click sends it twice. An email cannot be recalled.
- Fix: Confirm with the recipient and price, show a sending state, then 'Sent {time}' on the card.

**G06-P34** · error-state · G06-S9 · `lib/features/admin/admin_hotel_desk.dart:4886`
- Code: `'media removed by admin at review',`
- Experience: 'Remove' writes to the quote with no error handling and no message either way (:4876-4888). For a user without the manage right, or on a failed connection, the dialog closes and the attachment is still there, with no explanation. The same is true of 'Save (mark reviewed)' and 'Re-run extraction' in the ticket dialog.
- Fix: Run these writes through the shared guarded-action helper and confirm success with a toast.

**G06-P37** · form-validation · G06-S11 · `lib/features/admin/admin_hotel_desk.dart:5373`
- Code: `('departDate', 'Depart date (YYYY-MM-DD)'),`
- Experience: Nineteen free-text boxes with the expected format written in the label. Nothing is checked: '31/12', 'tomorrow' or a time of '25:99' are saved and marked REVIEWED, and these fields go to the customer. A non-number typed in 'Stops (0 = direct)' is saved as empty without a word (:5478-5479).
- Fix: Use date and time pickers, a number stepper for stops, and inline messages on anything unreadable.

**G06-P38** · feedback · G06-S11 · `lib/features/admin/admin_hotel_desk.dart:5468`
- Code: `child: const Text('Re-run extraction'),`
- Experience: 'Re-run extraction' sits beside 'Cancel' and 'Save'. It closes the dialog at once, throws away anything typed, and gives no message; the tile changes to 'PROCESSING'. Neither it nor 'Save (mark reviewed)' has a busy state or error handling (:5456-5463, :5484-5487) — a failed write leaves the dialog open with nothing said.
- Fix: Rename to 'Read again from the image', warn if there are unsaved edits, and report success or failure.

**G06-P41** · status-clarity · G06-S12 · `lib/features/admin/admin_hotel_desk.dart:5624`
- Code: `legacy.where((v) => !vendors.any((n) => n.id == v.id)).toList();`
- Experience: The count compares the old list with `vendors`, which at this point is the list already narrowed by the desk chip (:5615-5620). With a desk selected (say Transport), every old-list supplier that is already moved but serves another desk is counted as 'still in the old list'. Staff press 'Move them across' and are told '0 supplier(s) moved across, {n} already there.' The banner stays.
- Fix: Count against the full vendor list, not the filtered one.

**G06-P42** · loading-state · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5610`
- Code: `final all = ref.watch(vendorsProvider).value ?? const [];`
- Experience: While the list is loading, and when the read fails or is refused, the tab shows 'No vendors yet — add your first supplier.' The file's own comment on the banner (:5499-5503) describes what staff conclude from an empty vendor list: that 'the supplier book has been lost'. The HOTELS tab does the same (G06-P71); the request dialog in the same file handles all three states properly (:3868-3875).
- Fix: Skeleton rows while loading, a designed empty state, and an explained error with 'Try again'.

**G06-P43** · responsive · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5680`
- Code: `label: const Text('Add vendor'),`
- Experience: The header is a Row: an Expanded help sentence, then 'Excel', 'PDF' and 'Add vendor' at their label widths (about 335px, :5630-5682). On a phone the sentence is left about 20px and runs down the screen one or two letters per line. Each vendor row then gives up to five icon buttons (~200px) priority over the vendor's name.
- Fix: Page header with the title, one primary 'Add vendor' button and an overflow menu for exports; row actions in a single menu.

**G06-P44** · label-jargon · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5730`
- Code: `'accepted · pull ${_dt(v.lastSyncAt)}'`
- Experience: The status line under each vendor is engineering shorthand on one clipped line: '12 quotes · 40% accepted · pull 3 Dec 14:02 · tabs — · started Syncing tabs 14:02, no result recorded · token not updated in sheet'. 'pull', 'tabs' and 'token' mean nothing to an agent, and the two warnings that matter come last, where the ellipsis cuts them (:7801-7802).
- Fix: Replace with a status badge ('Connected', 'Needs attention') and 'Last reply {time}'; keep the technical detail in the vendor's connection section.

**G06-P45** · status-clarity · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5697`
- Code: `v.enabled ? cc.ink50 : cc.mist,`
- Experience: An inactive vendor — one that receives no requests — differs from an active one only by a slightly greyer circle behind its initial. The details dialog has an 'INACTIVE' pill (:6088); the list does not. Services, tier and 'Include in auto fan-out' are not shown in the list at all.
- Fix: Add a Status column with an 'Inactive' / 'Not receiving requests' badge and a Services column.

**G06-P46** · feedback · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5771`
- Code: `'Synced $n quotation'`
- Experience: 'Sync this sheet now' shows no progress while it runs. For a vendor on the current set-up (a sheet id and no endpoint address) the function returns straight away without reading anything (:305-307), and the message is 'Synced 0 quotations from {vendor}.' — which reads as 'the supplier has not answered' when the truth is 'replies arrive automatically; this button does not apply'.
- Fix: Hide or disable the manual sync for those vendors with the reason, and show a busy state and an honest result for the rest.

**G06-P47** · consistency · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5751`
- Code: `tooltip: 'Test connection',`
- Experience: There are three different connection checks with near-identical names and different answers: the row icon 'Test connection' (a browser request, G06-S14), 'Test connection' in vendor details (a step list, G06-S17), and 'Test now' in the edit form (a server check of the gateway, :6925). One can say 'Unreachable from this browser' while another says 'Verified just now'.
- Fix: One 'Check connection' action with one result format, run on the server.

**G06-P48** · label-jargon · G06-S14 · `lib/features/admin/admin_hotel_desk.dart:5871`
- Code: `verdict = 'Reachable, but it answered a sign-in PAGE — redeploy '`
- Experience: The result is written for whoever built the integration: 'redeploy the Apps Script with "Who has access: Anyone"', 'the sheet's SHARED_TOKEN does not match', 'a cross-origin limit rather than a real fault'. There is no progress for up to 8 seconds, and if the settings read before the test is refused (:5858-5860, outside the try block) nothing appears at all.
- Fix: Plain result with one next step ('Ask an admin to reconnect this supplier's sheet'), technical text under 'Details', and a visible checking state.

**G06-P52** · status-clarity · G06-S16 · `lib/features/admin/admin_hotel_desk.dart:6141`
- Code: `'NOT CONFIGURED — new requests will not reach them'`
- Experience: For a vendor set up the current way (the company creates the sheet; there is no endpoint address — the form itself says 'the old per-sheet script is no longer used', :6983) the details show, in bold red, 'Sheet endpoint: NOT CONFIGURED — new requests will not reach them'. 'Test connection' adds a red cross 'Outbound: no sheet endpoint. New requests will NOT reach this vendor.' (:5991-5994), and its reply check looks for a 'Request No' column in the sheet's first tab (:6029-6035) — which on a company-created sheet is the instructions page, as the sync function's own note says (:330-335); that function was taught to recognise it, this check was not. The export says 'not configured' (:5834). A correctly connected supplier looks broken, and the advice printed pushes staff toward the old set-up.
- Fix: Base the connection status on how the vendor is actually connected, and show one line: 'Connected through the company sheet' or what is missing.

**G06-P53** · consistency · G06-S16 · `lib/features/admin/admin_hotel_desk.dart:6245`
- Code: `label: const Text('Edit'),`
- Experience: The list hides 'Edit' from staff without the vendor-management right (:5787), on the stated ground that 'a form that fills in and then refuses is not a control' (:5669-5671). The details dialog shows a filled 'Edit' button to everyone. Such a user can fill in the whole form and is refused at Save with 'Nothing was saved: ' plus exception text.
- Fix: Apply the same permission to 'Edit' here.

**G06-P57** · label-jargon · G06-S17 · `lib/features/admin/admin_hotel_desk.dart:5993`
- Code: `'vendor. Deploy tool/sheets/mavensfly-sheet-endpoint.gs on their '`
- Experience: The check's results tell a travel agent to 'Deploy tool/sheets/mavensfly-sheet-endpoint.gs on their sheet and paste the /exec URL into Edit', talk of 'Outbound' and 'Inbound', and print raw exception text for a read failure ('Inbound: …', :6051). The same repository path is the helper text of a form field (:7442-7443).
- Fix: Two plain lines — 'We can send them requests' / 'We can read their replies' — each with one action a non-engineer can take or 'Ask an admin'.

**G06-P58** · form-validation · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:6480`
- Code: `name: _name.text.trim(),`
- Experience: Only the two URL fields and the Sheet ID are checked. 'Save' accepts an empty vendor name (the list then shows a '?' avatar and a blank title), a phone number in any shape although every request is sent to it by WhatsApp, and letters in 'Priority' (saved as 0). Nothing is marked required. The 'Contact person / email' box also doubles as the email address for sheet invites when 'Email' is empty (:7022-7024), which the form does not say.
- Fix: Required markers and inline messages for name and WhatsApp number, a phone-number format check, and one clearly labelled email field.

**G06-P59** (wording corrected on verification) · error-state · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:6522`
- Code: `content: Text('Nothing was saved: $e')));`
- Experience: 'Save' has no visible busy state (a hidden double-press guard only, :6512-6513). On success the dialog just closes. On failure the message is a snackbar with raw exception text on the page behind the dialog — the placement this same dialog's notes call out as invisible on a short window (:6345-6347) — so a refused save can look like a dead button.
- Fix: Saving state on the button, an inline error at the top of the form, and a 'Vendor saved' toast.

**G06-P60** · hierarchy · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:7331`
- Code: `child: Text('Supplies which services?'),`
- Experience: One 460px column holds about 25 controls with a single heading near the bottom: service chips, six text fields, an owner and priority pair, two sheet addresses, a switch, a verification line with up to three buttons, two dropdowns, two guarded switches, the sheet id and up to nine sheet buttons. Contact details, sending rules, WhatsApp and sheet plumbing are not separated.
- Fix: Split into titled sections (About, Sending, WhatsApp, Sheet connection) on a wider panel or page.

**G06-P61** · label-jargon · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:7570`
- Code: `title: const Text('Include in auto fan-out'),`
- Experience: Labels a travel agent must decode: 'Include in auto fan-out', 'Sheet endpoint URL (…/exec)' with the helper 'Apps Script Web App — new requests append themselves. Setup: tool/sheets/mavensfly-sheet-endpoint.gs' (:7437-7443), 'Sheet Gateway', 'Vendor Sheet ID … NOT the Gateway token' (:7603-7606), 'a hole in the pipeline' (:7359), 'Tier … Backup is only reached when the reply-by time passes'.
- Fix: Plain labels ('Send new requests automatically', 'Their Google Sheet') with the technical fields under an 'Advanced' disclosure.

**G06-P62** · responsive · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:7486`
- Code: `const Spacer(),`
- Experience: The WhatsApp verification line is a Row with the sentence in an Expanded, then a Spacer, then 'Send code', 'Enter code' and 'Mark verified' (about 300px). The sentence and the Spacer split what is left, so in the 460px dialog the 150-character sentence 'Not verified — messages will still be SENT to this number. …' is set in a column about 70px wide, a dozen or more lines tall; on a phone the three buttons alone exceed the width and the row overflows. (Worked out from the layout code; not measured.)
- Fix: Put the sentence on its own line above a wrapping row of buttons.

**G06-P63** · consistency · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:7497`
- Code: `onPressed: () => setState(() => _waVerified = true),`
- Experience: Some controls in this dialog take effect at once (the code check, 'Create sheet', 'Sync tabs', 'Revoke access') and some only when 'Save' is pressed ('Mark verified', 'Clear', the switches, the result of 'Migrate to Gateway', every text field). Nothing distinguishes them, the switch confirmation ('Turn it off') does not mention Save, and 'Cancel' or a click outside discards the pending ones without a warning.
- Fix: Separate 'details you save' from 'actions that happen now', and prompt on unsaved changes.

**G06-P65** · consistency · G06-S19 · `lib/features/admin/admin_hotel_desk.dart:6565`
- Code: `'6 digits, then press "Enter code". It expires in 10 minutes.'`
- Experience: The dialog has a pinned result strip because snackbars were not being seen (:6345-6347). But 'Send code' and 'Enter code' (:6550-6555), 'Migrate to Gateway' (:6978-6994) and the 'add the vendor's email first' checks (:6965, :7028, :7151) still answer with snackbars behind the dialog. The instruction that matters after 'Send code' — ask the supplier for the six digits, it expires in ten minutes — is one of them.
- Fix: Send every result from this dialog to the same inline place.

**G06-P66** · destructive-confirm · G06-S19 · `lib/features/admin/admin_hotel_desk.dart:7655`
- Code: `label: const Text('Sync tabs'),`
- Experience: Nine outlined buttons of the same weight sit in one wrapping group. 'Sync tabs' and 'Repair formatting' rewrite the layout of a supplier's live sheet on one click, right beside the harmless 'Verify layout' and 'Plan migration (dry run)'; the file records a mis-click that 'migrated a live supplier sheet' (:7222-7226). 'Revoke access' sits between 'Make private' and 'Migrate to Gateway' and confirms with a default-coloured button.
- Fix: One primary action for the sheet's current state, the rest in an 'Advanced' menu, and a confirm (with the dry-run summary) before anything changes the supplier's sheet.

**G06-P67** · label-jargon · G06-S19 · `lib/features/admin/admin_hotel_desk.dart:6912`
- Code: `'$action failed: ${e.toString().replaceFirst('Exception: ', '')}';`
- Experience: Results print internal names and concepts: 'reshareVendorSheet failed: …', 'revokeVendorAccess failed: …', 'verifyLayout failed: …' (:6884), 'Layout matches the registry on every tab' (:6761), 'UNREACHABLE (behind the hidden columns)' (:6815), and a dry run that reads like a log — 'rename col 3: A › B', 'insert "X" at col 5' (:6657-6661). While running, 'Re-share', 'Revoke access' and 'Test now' all announce themselves as 'Working on {id}…' (:6896, :6926).
- Fix: Name each action in the progress and result text, and translate results into what changed for the supplier.

**G06-P70** · hierarchy · G06-S23 · `lib/features/admin/admin_hotel_desk.dart:7885`
- Code: `'Published hotels appear in the public directory on '`
- Experience: The fourth tab of the Procurement Desk is not procurement: it edits the hotel entries of the public website. Staff looking for website content will look under Website Content or Packages & Services, and procurement staff see a tab they have no use for (and may not be allowed to save in — firestore.rules:347).
- Fix: Move the hotel directory to the website-content area; keep the same collection.

**G06-P71** · loading-state · G06-S23 · `lib/features/admin/admin_hotel_desk.dart:7880`
- Code: `final hotels = ref.watch(adminHotelsProvider).value ?? const [];`
- Experience: While loading, and if the read fails, the tab shows 'No hotels published yet.' — the same words as a genuinely empty directory.
- Fix: Skeleton, designed empty state, explained error.

**G06-P72** · form-validation · G06-S24 · `lib/features/admin/admin_hotel_desk.dart:7989`
- Code: `name: _name.text.trim(),`
- Experience: Nothing in the hotel form is checked. A new entry is 'Visible' by default (:7969), so pressing 'Save' on a half-filled or empty form publishes a hotel with no name or city to the public directory at once. 'Main image URL' is a bare text box with no preview.
- Fix: Require name and city, validate the image address, and default new entries to hidden until complete.

**G06-P73** (wording corrected on verification) · error-state · G06-S24 · `lib/features/admin/admin_hotel_desk.dart:8015`
- Code: `content: Text('Nothing was saved: $e')));`
- Experience: 'Add hotel' and the edit pencil show to every desk user, but only super admins and service departments may save (firestore.rules:347). Others fill in the form and get 'Nothing was saved: ' plus exception text as a snackbar behind the dialog. 'Save' has no visible busy state (a hidden double-press guard only, :8005-8006) and no success message.
- Fix: Hide or disable editing for users who cannot save; inline error and a 'Saved' toast.

**G06-P77** · error-state · G06-S25 · `lib/features/admin/admin_hotel_desk.dart:8094`
- Code: `final rows = async.value ?? const <Map<String, dynamic>>[];`
- Experience: If the read of the failure log itself fails (refused, offline), `async.value` is empty and the panel shows a green tick and 'No sync failures recorded.' (:8098-8107). The comment above the widget says 'an empty panel that says nothing is indistinguishable from one that failed to load' (:8085-8087) — here a failed load is shown as the all-clear.
- Fix: Add a third state: 'Could not check recent syncs' with Retry.

**G06-P80** [added on verification] · status-clarity · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:7405`
- Code: `helperText: 'Higher first. Blank = unranked'),`
- Experience: The 'Priority' box says 'Higher first. Blank = unranked'. A blank box is saved as 0 (:6486), and the server orders suppliers inside a tier by the smaller number first, treating only a missing value as last (functions/request-fanout.js:1070-1071). So a blank vendor is placed ahead of every numbered one, and a vendor given 10 to put them first comes after vendors with 1, 2 or blank — and can be the one left out when the list is capped. The helper text is wrong on both points. (Read from the code; not run. Which direction is intended is a business decision — see the flags.)
- Fix: Replace the free number with a control whose meaning is stated and true (an ordered 'Send to first' list, or '1 = first'), and show the resulting order in the vendor list. Server sorting unchanged unless the business decides otherwise.

**G06-P81** [added on verification] · error-state · G06-S4 · `lib/features/admin/admin_hotel_desk.dart:4345`
- Code: `onPressed: () => _issueVoucher(r),`
- Experience: 'Open voucher' is shown to every desk user once a voucher exists (:4341), on the stated ground that opening 'needs neither' permission (:4338-4340). But the button does not open a stored link: it makes the same server call as 'Issue voucher' (:4375-4376, POST /admin/voucher/{id}), and the server refuses that call without vouchers.issue or procurement.manage (server/app.js:926-927). A staff member without either right presses 'Open voucher', sees the spinner, and gets the server's refusal as raw text in a snackbar behind the dialog (lib/features/admin/voucher_action.dart:71). The voucher never opens. (Read from the code; not run.)
- Fix: Open the stored voucher link directly for staff who may view the request, or show the button disabled with 'Ask a colleague who can issue vouchers'. Server permissions unchanged.

**G06-P82** [added on verification] · error-state · G06-S5 · `lib/data/admin_api.dart:108`
- Code: `'Still running — the Gateway is taking longer than '`
- Experience: When the server has not answered within the wait (90 seconds for these actions, lib/data/admin_api.dart:75-76), the gateway client raises 'Still running — the Gateway is taking longer than usual. It has NOT failed: check again shortly, do not re-click.' Every caller in this range prints that under a failure heading: 'Issue request failed: Still running — … It has NOT failed' (lib/features/admin/admin_hotel_desk.dart:4475-4476), the dialog titled 'Email not sent' (:5030), 'Could not send the code: …' (:6567), '{action} failed: …' (:6912). Staff are told it failed and that it has not failed in one message, and 'check again shortly' has nowhere to check: the request shows no sign that the supplier was told to issue until the supplier answers.
- Fix: Treat 'still running' as its own state — 'Still sending. The result will appear here.' — keep the action locked, and show the outcome on the request when it lands.

**G06-P83** [added on verification] · error-state · G06-S14 · `lib/features/admin/admin_hotel_desk.dart:5882`
- Code: `.update({'tokenOk': true});`
- Experience: 'Test connection' is offered to every desk user (:5750-5753). When the supplier's sheet answers correctly, the code records that on the vendor (`tokenOk`, :5879-5882) inside the same try block as the web request — a write that needs the vendor-management right (firestore.rules:366-367). For a user without that right the write is refused, the catch treats it as a network failure, and the dialog reads 'Unreachable from this browser ([cloud_firestore/permission-denied] …). This can be a cross-origin limit rather than a real fault …' although the connection had just been confirmed. (Read from the code and the rules; not run.)
- Fix: Show the result of the check first and treat the record-keeping write as best effort; or run the check on the server.

**G06-P84** [added on verification] · status-clarity · G06-S19 · `lib/features/admin/admin_hotel_desk.dart:7114`
- Code: `'ID $id — saved on the vendor record.',`
- Experience: 'Create sheet' is available on 'Add vendor' before the vendor has ever been saved (:7646-7651). In that case the new sheet id is only put into the form (:7061-7062); the write to the vendor record is skipped because there is no record yet (:7069-7070). The result strip still says 'Sheet created. ID … — saved on the vendor record. Shared with {email} as Editor.' If staff then press 'Cancel', or 'Save' fails, a sheet exists in Drive and is already shared with the supplier while no vendor points at it — the orphan-sheet situation the code's own notes describe (:7055-7060).
- Fix: On a new vendor, save the vendor as part of 'Create sheet' (or require Save first) and say exactly what was saved; warn before closing a form that holds an unsaved sheet.

**G06-P85** [added on verification] · empty-state · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5687`
- Code: `child: Text('No vendors yet — add your first supplier.',`
- Experience: The list is narrowed by the desk chip in the page header (:5615-5620). When no supplier serves the chosen desk — for example 'Visas' when every vendor is tagged for other services — the tab shows 'No vendors yet — add your first supplier.' and hides 'Excel' and 'PDF' (:5645), although the supplier book is full. Nothing on the tab says a desk filter is applied. With a desk chosen, the exports also hold only that desk's suppliers without saying so (:5650, :5660).
- Fix: Two different states: 'No suppliers serve {desk} yet' with 'Show all suppliers' and 'Add vendor', versus the first-use empty state. Show the active filter on the tab and name it in the export.

**G06-P86** [added on verification] · status-clarity · G06-S16 · `lib/features/admin/admin_hotel_desk.dart:6164`
- Code: `'${q.available ? _rs(q.rate) : 'not available'}'`
- Experience: 'RECENT QUOTES' prints each quote's rate through the rupee formatter — 'MF-REQ-… · Rs 1,500 · Twin' — but `rate` is the number the supplier typed in their own currency (:374-376). A SAR 1,500 quote is listed as 'Rs 1,500'. The approve code in this same file records that reading a SAR figure as rupees once under-priced a stay by PKR 109,500 (:5117-5120); the quotation tile avoids it by showing the converted price, this list does not.
- Fix: Show the supplier's figure with its own currency ('SAR 1,500') and, where the rate is known, the rupee equivalent.

**G06-P87** [added on verification] · navigation-dead-end · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:5074`
- Code: `if (!approved && q.status == ReviewDecision.pending.id) ...[`
- Experience: Once a quotation is approved its tile has no decision button at all — 'Revise', 'Reject', 'Reopen' and 'Approve' are all hidden (:5074-5094). An approval made on the wrong supplier cannot be taken back from the screen. The only route is indirect: 'Reopen' a rival quote and approve that one, which flips the first to rejected (:5162-5171). On a request with a single quotation there is no route. Meanwhile the customer's tracker shows the price and a vendor bill has been posted (business flag 1).
- Fix: Offer 'Change approved supplier' / 'Undo approval' on the approved card, with a confirmation that states what happens to the customer's price and the vendor bill. The money rule behind it needs a business decision first.

### Minor

**G06-P13** · consistency · G06-S1 · `lib/features/admin/admin_hotel_desk.dart:4190`
- Code: `'procurement.manage permission.',`
- Experience: Permission refusals name the right in two ways: the raw key 'procurement.manage' here and in the approval failure (:5296), and 'Procurement · Manage permission' on the mail tooltip and in the vendor form (:4987, :7641).
- Fix: Use one human name for each permission everywhere, matching the User Management screen.

**G06-P14** · consistency · G06-S2 · `lib/features/admin/admin_hotel_desk.dart:4180`
- Code: `confirmLabel: 'Cancel request');`
- Experience: The confirmation has two buttons that both begin with Cancel: 'Cancel' (keep the request) and 'Cancel request' (cancel it). It is easy to read the wrong one.
- Fix: Label the safe button 'Keep request'.

**G06-P16** · feedback · G06-S3 · `lib/features/admin/admin_hotel_desk.dart:4255`
- Code: `onPressed: () => Clipboard.setData(ClipboardData(text: ref)),`
- Experience: Pressing the copy icon beside the booking reference (and the 'Copy' icon on a vendor's error line, :7832) gives no sign that anything was copied, while 'Copy for vendor sheets' in the same dialog does confirm.
- Fix: Confirm every copy the same way (the icon turns to a tick and a short 'Copied').

**G06-P19** · status-clarity · G06-S4 · `lib/features/admin/admin_hotel_desk.dart:4341`
- Code: `if (issued.isNotEmpty ||`
- Experience: A staff member without the voucher or manage right sees 'No customer voucher issued yet' with no button and no explanation of who can issue one.
- Fix: Show the button disabled with the reason, as the mail icon does.

**G06-P21** · status-clarity · G06-S5 · `lib/features/admin/admin_hotel_desk.dart:4413`
- Code: `'The selected supplier for ${r.number} will be told '`
- Experience: The confirmation says 'The selected supplier for {number}' and never names the supplier, although the code comment says this step is 'confirmed with the vendor named' (:4120-4123). The name appears only in the result message afterwards.
- Fix: Name the supplier and the confirmed amount in the confirmation.

**G06-P22** (wording corrected on verification) · error-state · G06-S5 · `lib/features/admin/admin_hotel_desk.dart:4475`
- Code: `content: Text('${pay ? 'Issue request' : 'Booking request'} '`
- Experience: On failure the message is 'Issue request failed: ' plus the server's text. It does not say whether the supplier's sheet was already updated, so staff cannot tell whether to retry or to phone. When the wait simply runs out, the same heading is put in front of a message that says the opposite (G06-P82).
- Fix: State what is known ('Nothing was sent' or 'The sheet may have been updated — check before retrying') in plain words.

**G06-P25** · empty-state · G06-S7 · `lib/features/admin/admin_hotel_desk.dart:4578`
- Code: `_ => 'Reopen this quote',`
- Experience: The 'Reopen this quote' dialog is a title and two buttons with no text. It does not say that the quote goes back to 'Awaiting review' or that another supplier may already be approved.
- Fix: Replace with a one-line explanation, or an Undo link on the tile.

**G06-P28** · label-jargon · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:5341`
- Code: `'done' => ('AI EXTRACTED', StatusTone.good),`
- Experience: The badges speak the system's language: 'AI EXTRACTED', 'EXTRACT FAILED', 'AI OFF', 'MEDIA REMOVED', 'PROCESSING', and on the attachment 'not filed yet' and 'Remove this media from the quote'; the facts line ends 'synced {time}'.
- Fix: Use plain words: 'Details read', 'Checked by staff', 'Please check', 'Could not read', 'Reading…', 'Attachment removed', 'Saving a copy…', 'Received {time}'.

**G06-P29** · accessibility-contrast · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:4716`
- Code: `fontSize: 8.5,`
- Experience: 'BEST VALUE', 'CHEAPEST' and the read-status badges are set at 8.5px (also :4738, :5358), and the cost and margin line at 10.5px (:4944). These carry the comparison's verdict and are the smallest text on the screen.
- Fix: Use the badge component at the standard caption size (11-12px) with checked contrast.

**G06-P30** · hierarchy · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:4757`
- Code: `' · synced ${_dt(q.syncedAt)}',`
- Experience: Availability, room type, meal plan, validity, the supplier's notes and the sync time are joined into one sentence with dots (:4751-4757). 'NOT available' — the fact that disables Approve — is just the first words of that sentence, in the same grey.
- Fix: Show availability as a badge and the other facts as labelled items; show validity with the shared validity indicator.

**G06-P32** · perceived-performance · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:4961`
- Code: `tooltip: 'Quotation PDF (customer price only)',`
- Experience: The PDF icon reads the bank details, builds the document and starts a download with no busy state on the icon; the WhatsApp icon is simply grey when the request has no phone number, with the same tooltip as when it works (:5047-5051).
- Fix: Give icon actions a busy state and a reason when disabled.

**G06-P33** · label-jargon · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:5077`
- Code: `child: const Text('Revise', style: TextStyle(fontSize: 12)),`
- Experience: 'Revise' suggests the agent will edit the quote. It actually asks the supplier for a new price, as its dialog title says ('Ask {vendor} to re-quote').
- Fix: Label it 'Ask for new price'.

**G06-P35** · consistency · G06-S9 · `lib/features/admin/admin_hotel_desk.dart:4872`
- Code: `child: const Text('Remove')),`
- Experience: Destructive confirmations in this range are styled three ways: red ('Delete permanently', 'Reject', 'Turn it off', 'Cancel request'), default blue-navy filled ('Remove', 'Revoke'), and custom navy ('Approve'). The dismiss button is variously 'Cancel', 'Keep' and 'Keep it on'.
- Fix: One destructive-confirm component: red confirm button naming the action, and a 'Keep …' dismiss button.

**G06-P36** · error-state · G06-S10 · `lib/features/admin/admin_hotel_desk.dart:5030`
- Code: `title: const Text('Email not sent'),`
- Experience: The failure dialog shows the exception text with only the word 'Exception: ' removed, so staff may read a server or network error string.
- Fix: Map failures to a short reason and what to do next.

**G06-P39** · responsive · G06-S11 · `lib/features/admin/admin_hotel_desk.dart:5423`
- Code: `child: Row(children: [`
- Experience: The fields are in fixed pairs. On a phone each is about 140px wide, so labels such as 'Depart date (YYYY-MM-DD)' and 'Return flight number' are cut, and the dialog title names only the request, not the supplier.
- Fix: One column on narrow screens; title 'Flight details — {supplier}'.

**G06-P40** (severity corrected: was major) · label-jargon · G06-S12 · `lib/features/admin/admin_hotel_desk.dart:5566`
- Code: `'Suppliers moved from "hotelVendors" to "vendors" — the '`
- Experience: The banner explains itself with database collection names — 'Suppliers moved from "hotelVendors" to "vendors"' — and a failure reads 'Could not migrate: ' plus raw exception text (:5537). The heading and the button are in plain words and the banner only appears while un-moved suppliers exist, so staff can still act on it.
- Fix: Say 'Some suppliers from the old supplier list are not shown here yet' and 'Add them to this list'.

**G06-P49** (wording corrected on verification) · hierarchy · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5748`
- Code: `trailing: Row(mainAxisSize: MainAxisSize.min,`
- Experience: Each row has up to five icon-only buttons in a line (a tooltip is their only label), with the red delete icon next to edit; clicking the row itself does nothing, unlike the REQUESTS table where a row opens. There is no search, sort or status filter on the list.
- Fix: Row click opens the vendor; other actions in a row menu with Delete last and separated; add search and filters.

**G06-P50** · error-state · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5964`
- Code: `.showSnackBar(SnackBar(content: Text('Could not delete: $e')));`
- Experience: Failures across the tab print the raw exception after a short prefix: 'Could not delete: …', 'Could not migrate: …' (:5537), the sync error (:5770), 'Nothing was saved: …' (:6522, :8015).
- Fix: Plain-language error messages with the technical detail available to copy.

**G06-P51** · consistency · G06-S13 · `lib/features/admin/admin_hotel_desk.dart:5653`
- Code: `label: const Text('Excel'),`
- Experience: Here the exports are labelled buttons 'Excel' and 'PDF'; on the REQUESTS tab next door they are unlabelled icons whose tooltip says 'Export these {n} to CSV' (:2428) although the file is .xlsx.
- Fix: One 'Export' menu (Excel, PDF) used the same way on every list.

**G06-P54** · label-jargon · G06-S16 · `lib/features/admin/admin_hotel_desk.dart:6102`
- Code: `: v.serviceKeys.join(', ')),`
- Experience: 'Services' lists the stored keys ('flight, groupTicket') instead of the names used on the chips ('Air tickets', 'Group tickets'). The export's 'Services' column does the same (:5825).
- Fix: Show service names.

**G06-P55** · consistency · G06-S16 · `lib/features/admin/admin_hotel_desk.dart:6255`
- Code: `width: 170,`
- Experience: The label column is 170px for every row except 'Drive folder', which uses 110px (:6113), so that row is out of line. The dialog is described as 'everything known about one supplier' but leaves out tier, priority, owner, email, 'Include in auto fan-out', WhatsApp verified and the tab sync time, and shows 'Last sync' without the 'tabs' time the list shows.
- Fix: One detail-list component with consistent label width and all the fields the form holds.

**G06-P56** · perceived-performance · G06-S16 · `lib/features/admin/admin_hotel_desk.dart:6226`
- Code: `label: const Text('Test connection'),`
- Experience: Pressing 'Test connection' fetches the supplier's sheet with no busy state; for several seconds nothing changes, then a second dialog appears.
- Fix: Busy state on the button and the result inline in the connection section.

**G06-P64** · label-jargon · G06-S18 · `lib/features/admin/admin_hotel_desk.dart:6517`
- Code: `logAs: 'Hotel vendor ${vendor.name}');`
- Experience: Every vendor save is written to the activity log as 'Hotel vendor {name}', including air-ticket, visa and transport suppliers.
- Fix: Log as 'Vendor {name}'.

**G06-P68** · form-validation · G06-S21 · `lib/features/admin/admin_hotel_desk.dart:7168`
- Code: `content: Text('$email loses the sheet immediately. The sheet and '`
- Experience: 'Revoke access' does not check that there is an email first ('Re-share' does, :7150). With no email the dialog reads ' loses the sheet immediately.' and with a contact name it reads 'Mr Ahmed loses the sheet immediately.'; confirming sends that value to the gateway.
- Fix: Disable 'Revoke access' with the reason until an email is on file.

**G06-P69** · form-validation · G06-S20 · `lib/features/admin/admin_hotel_desk.dart:6585`
- Code: `labelText: '6-digit code the vendor received'),`
- Experience: The code box accepts anything. An empty code closes the dialog silently (:6597); a short one is sent to the server and comes back as 'Not verified: …' in a snackbar behind the form.
- Fix: Six-digit input with inline validation and the result shown beside it.

**G06-P74** · consistency · G06-S24 · `lib/features/admin/admin_hotel_desk.dart:8045`
- Code: `f(_category, 'Category (Economy / Premium / 5-Star)'),`
- Experience: 'Category' is free text with the three expected values written in the label; facilities and room types are comma-separated text; the visibility switch is a bare switch followed by the word 'Visible' or 'Hidden', unlike the labelled switches in the vendor form.
- Fix: Dropdown for category, tag inputs for lists, and a labelled 'Show on website' switch.

**G06-P75** · accessibility-contrast · G06-S23 · `lib/features/admin/admin_hotel_desk.dart:7928`
- Code: `icon: const Icon(Icons.edit_outlined, size: 19),`
- Experience: The pencil on each hotel row is the only IconButton in this range with no tooltip or label (11 of 12 have one).
- Fix: Label it 'Edit'.

**G06-P76** · navigation-dead-end · G06-S23 · `lib/features/admin/admin_hotel_desk.dart:7927`
- Code: `trailing: IconButton(`
- Experience: A hotel can be added and hidden but never deleted or re-ordered from the console, and there is no search. A duplicate or test entry stays in the list for ever as 'HIDDEN'.
- Fix: Row menu with Edit, Hide/Show and Delete (confirmed), plus search and drag-to-order if order matters.

**G06-P78** · status-clarity · G06-S25 · `lib/features/admin/admin_hotel_desk.dart:8117`
- Code: `'${r['booking'] ?? ''} · attempt ${r['attempts'] ?? 1} · '`
- Experience: Each failure line is '{booking} · attempt {n} · {raw error}' at 11px with no date or time, limited to five, read once with no refresh. Staff cannot tell whether a failure is from five minutes or five weeks ago.
- Fix: Show the time of each failure, a plain reason, and a Refresh control.

**G06-P88** [added on verification] · status-clarity · G06-S5 · `lib/features/admin/admin_hotel_desk.dart:4469`
- Code: `backgroundColor: waOk ? null : cc.ink800,`
- Experience: The half-failure message ('sheet updated, but WhatsApp did NOT go out — call them.') is given its own background colour, `cc.ink800` — the same navy every ordinary snackbar already has (lib/core/theme/app_theme.dart:303). The warning looks exactly like the success message; only the words, and 12 seconds on screen instead of 5, set it apart.
- Fix: Use the warning style for a partial result, with a 'Call supplier' action, and keep it on the request until dismissed.

**G06-P89** [added on verification] · status-clarity · G06-S8 · `lib/features/admin/admin_hotel_desk.dart:4746`
- Code: `Icon(Icons.verified,`
- Experience: The approved quotation is marked only by a faint green tint, a green border and a 15px tick beside the supplier's name (:4672-4689, :4744-4748). The word 'Approved' is nowhere on the tile and the tick has no tooltip. A rejected quote, or one sent back for a new price, is told apart only by a small red line among the cautions — 'Rejected — {reason} (by {email})' or 'Waiting on a revised quote — …' (lib/features/procurement/quote_comparison.dart:221-226).
- Fix: Put a status badge on every card: 'Approved', 'Rejected', 'New price requested', 'Awaiting review'.

**G06-P90** [added on verification] · status-clarity · G06-S26 · `lib/features/admin/admin_hotel_desk.dart:5745`
- Code: `? 'unknown — retrying on the next pull'`
- Experience: When a vendor's last error was only a dropped connection on the agency's side, the row is meant to stay neutral (:5739-5741). It shows, in red with the expand arrow, 'error: unknown — retrying on the next pull' (:7822-7825). Staff see a red 'error' on a supplier that has nothing wrong.
- Fix: Show a neutral grey note ('Last check did not finish — trying again automatically') and keep red for real faults.

## Business-logic flags (not UX fixes)

1. `lib/features/admin/admin_hotel_desk.dart:5270` — Approving a quote posts a vendor bill (cost of sales debit, Accounts Payable credit) through AdminRepo.autoPost, which is keyed on voucher type + request number (lib/features/admin/admin_providers.dart:1125-1215): a second approval on the same request does not add a bill, it rewrites the existing one (amount, party, description). **Why it looks odd:** A rejected quote can be put back with 'Reopen' and then approved after another supplier was already approved (:5086-5094). The batch flips the first supplier to rejected (:5162-5172) and the one bill is re-pointed at the new supplier, but the first supplier's acceptance tally stays raised, and a bill that Accounts has already paid or voided is silently rewritten or skipped. Whether changing the approved supplier this way is allowed is a business decision.
2. `lib/features/admin/admin_hotel_desk.dart:5270` — The value AdminRepo.autoPost returns (posted / resynced / unchanged / nothingToPost / blockedByVoid, admin_providers.dart:469-485) is not read; the success message always says 'vendor bill posted'. And the ledger collections are open only to super admins and the Accounts department (firestore.rules:641-647, :743-744), while approval is offered to anyone with procurement.manage. **Why it looks odd:** Either approval is meant to be done only by Accounts or a super admin (then the Approve button's gate is wrong), or desk staff are meant to approve and the bill is meant to be posted some other way (then the posting step and its message are wrong). See G06-P2. Money rule — decide, do not guess.
3. `lib/features/admin/admin_hotel_desk.dart:5222` — After the approve/reject batch, three writes are 'best effort' with failures discarded by `.catchError((_) {})`: the vendor's acceptance tally (:5180-5185), the private costing record (:5212-5222) and the selling price on the request (:5223-5228). **Why it looks odd:** The success message still says 'selling Rs … published to the customer tracker, vendor bill posted'. The tally is described as a statistic that must not undo an approval, but a missing selling price on the request is what the quotation PDF and email read first (:234-239). Deliberate for the tally; unclear for the other two.
4. `lib/features/admin/admin_hotel_desk.dart:5148` — When no comparison insight exists for the quote, the selling price is `applyMargin(costPkr, const MarginRule())` — the supplier's cost with an empty margin rule. **Why it looks odd:** Looks like selling at cost with no margin; the code comment at :117-119 says an empty policy means selling at the supplier's own rate, so this may be the intended fallback. Pricing math is a hard constraint — do not change.
5. `lib/features/admin/admin_hotel_desk.dart:5240` — The vendor bill's department is mapped from the request's service: transport › transport; flight and groupTicket › ticketing; umrah and hajj › umrah; visa › visas; tour › tours; anything else › hotels. **Why it looks odd:** Any unrecognised service is booked to Hotels cost of sales. Probably a safe default, but it decides which ledger account is debited.
6. `lib/features/admin/admin_hotel_desk.dart:4959` — The PDF and WhatsApp buttons appear on every quote with a price above zero, whatever its state — undecided, rejected, revision requested, or marked 'NOT available'. Only Email is limited to approved quotes. **Why it looks odd:** Staff can send a customer a branded quotation at a price from a supplier who was rejected or cannot supply. May be intended (quote the customer before approving) or an oversight.
7. `lib/features/admin/admin_hotel_desk.dart:4972` — The desk's 'Quotation PDF (customer price only)' is built by lib/core/utils/export/quotation_pdf.dart:110 and downloaded directly as 'Quotation-{request number}'. **Why it looks odd:** It is a different document from the Quotations module's Premium/Simple PDFs: there is no theme choice and no Urdu/English pre-print language gate on this path. The redesign must not 'unify' it by accident — PDF designs and the language gate are hard constraints; this is recorded so the difference is a decision, not a surprise.
8. `lib/features/admin/admin_hotel_desk.dart:4155` — The 'Move to:' chips let any status be set from any other in one tap: 'Rate selected' without a selected quote or rate, 'Confirmed' or 'Completed' without payment, backwards from 'Completed' to 'Under review'. Three delivery statuses are deliberately withheld (:4148-4154). **Why it looks odd:** No status rules are enforced in the UI. May be deliberate freedom for the desk; it also means the customer's tracker can show a state the request has not reached.
9. `lib/features/admin/admin_hotel_desk.dart:4177` — Cancelling a request updates the customer's tracker and timeline but, as the confirmation says, 'does not notify vendors — release any held space separately'. **Why it looks odd:** A supplier already asked to hold or issue is not told. Stated openly, so probably a known manual step, but it is a place money can be lost.
10. `lib/features/admin/admin_hotel_desk.dart:5055` — The WhatsApp link is built from the request's phone digits: a leading 0 is replaced by 92; anything else is used as typed. **Why it looks odd:** A Pakistani number typed without the leading 0 (3001234567), or a foreign number written locally, opens a chat with the wrong number. Number handling may be relied on elsewhere, so recorded rather than 'fixed'.
11. `lib/features/admin/admin_hotel_desk.dart:4645` — A re-quote request is not sent from the browser: it is written to `vendorMessages` with `sent: false` and a Cloud Function delivers it. The UI then says '{vendor} will be messaged'. **Why it looks odd:** Delivery is never confirmed back on this screen; a supplier with no WhatsApp number or a failed send still shows 'Revision requested'. By design (credentials live on the server), but staff cannot see whether the message went.
12. `lib/features/admin/admin_hotel_desk.dart:5954` — Deleting a vendor removes only the `vendors` document. **Why it looks odd:** If the same supplier still exists in the old `hotelVendors` collection, the banner on the VENDORS tab then counts it as 'still in the old list' and 'Move them across' recreates it (:5621-5624, lib/features/admin/admin_providers.dart:590-599).
13. `lib/features/admin/admin_hotel_desk.dart:5861` — The row icon 'Test connection' reads the shared sheet token from `settings/integrations` in the browser and sends it as a query parameter to the vendor's Apps Script address. **Why it looks odd:** The file elsewhere treats sheet addresses and tokens as credentials (:5831-5834). A token in a browser-side GET may be an accepted trade-off for a quick test or a leak; the vendor form's own notes say verification moved to the server (:6469-6475).
14. `lib/features/admin/admin_hotel_desk.dart:6497` — Saving the vendor form writes `quotesCount` and `acceptedCount` from the copy of the vendor taken when the dialog opened, along with blank sync fields (see G06-P4). **Why it looks odd:** Counters raised by an approval or a sync while the dialog was open are written back to their old values. The code already protects 'Active' from exactly this (:6313-6329); the same reasoning seems to apply to the rest.
15. `lib/features/admin/admin_hotel_desk.dart:7497` — 'Mark verified' sets the vendor's WhatsApp as verified with no code sent; 'Clear' removes it. Both take effect on Save. **Why it looks odd:** Lets any editor attest a number without proof. The comment (:7452-7455) says this is deliberate for suppliers staff already talk to daily, and that verification is not a gate on sending.
16. `lib/features/admin/admin_hotel_desk.dart:7357` (corrected on verification: the first pass stated the opposite) — The form tells staff that a vendor with no service ticked 'hears about every request' (:7357; lib/data/vendor_urls.dart:92-93). The form saves an empty `services` list (:6479), and the server's supplier selection gives an empty list no requests at all (functions/request-fanout.js:1054-1060; tool/rules/gateway.test.mjs:242). Only an older record with NO `services` field receives everything. **Why it looks odd:** The on-screen statement and the server rule are opposites. (The first audit pass recorded the on-screen statement as the rule; corrected on verification.) The console's own list filter uses a third rule — it falls back to the old `service` field (lib/data/models/vendor.dart:199-200). Decide which behaviour is wanted, then make the words match. See G06-P79.
17. `lib/features/admin/admin_hotel_desk.dart:6478` — The legacy single `service` field is saved as the first item of the ticked set (`_vServices.first`), in tick order. **Why it looks odd:** Which service is 'first' depends on the order the chips were ticked, not a rule. Only matters if anything still reads the old field.
18. `lib/features/admin/admin_hotel_desk.dart:5765` — The manual 'Sync this sheet now' adds the number of rows it just read to the vendor's `quotesCount` on every run (:400). **Why it looks odd:** Pressing it twice counts the same quotations twice, which lowers the '% accepted' shown on the row and in the export. May be a known limitation of the legacy sync.
19. `lib/features/admin/admin_hotel_desk.dart:8056` — The hotel form offers stars 'Unrated', 2, 3, 4, 5 — no 1-star — defaults a new hotel to 4-star and Visible, and gives every new hotel `order: 0` (:8001). **Why it looks odd:** Probably a content decision (no 1-star hotels are sold), but new entries publish immediately and all share the same sort position.
20. `lib/features/admin/admin_hotel_desk.dart:7866` — The HOTELS tab reads and writes the `hotels` collection described as 'the public hotel directory' on /hotels. **Why it looks odd:** The public website has moved to static HTML. Whether that page still reads this collection was not verified here; if it does not, this tab edits data nobody sees.
21. `lib/features/admin/admin_hotel_desk.dart:5165` — Quote review states are written as the literal ids 'approved', 'rejected', 'revision', 'pending' (ReviewDecision, lib/data/models/quote_status.dart:19-28), extraction states as 'reviewed', 'removed', and request statuses by `RequestStatus.id`. **Why it looks odd:** These are stored values read by the server and the customer tracker. Display text may change; the ids may not.
22. `lib/features/admin/admin_hotel_desk.dart:6743` — Gateway calls from the vendor form have fixed client time limits: 7 minutes for 'Sync tabs', 5 minutes for the dry run, 45 seconds for 'Make private', 10 seconds for the sheet-id write. **Why it looks odd:** The limits and the 'STILL RUNNING after seven minutes' wording are pinned by tool/rules/migratetab.test.mjs:243-248; they look arbitrary but are deliberate.
23. `lib/features/admin/admin_hotel_desk.dart:4109` [added on verification] — 'Need booking' and 'Payment received' are enabled whenever a quotation is approved and the user holds procurement.manage (:4109-4112, :4131-4134) — before any booking is filed, after one is filed, and after the document is issued. **Why it looks odd:** Nothing in the UI orders the two steps or stops a repeat: the supplier can be told to issue before being asked to hold, or told twice. Whether the server refuses a repeat was not checked here. The confirmation itself calls the issue step not reversible (:4411-4412).
24. `lib/features/admin/admin_hotel_desk.dart:6486` [added on verification] — Vendor 'Priority' is saved as a whole number, blank as 0. The model's note says 'highest first … 0 means unranked' (lib/data/models/vendor.dart:127-128) and the form says 'Higher first. Blank = unranked' (:7405); the server sorts ascending and treats only a missing value as last (functions/request-fanout.js:1070-1071). **Why it looks odd:** The console and the server disagree about direction and about what blank means. One of them is wrong; which is a business decision, not a wording choice. See G06-P80.
25. `lib/features/admin/admin_hotel_desk.dart:4341` [added on verification] — 'Open voucher' is deliberately shown to staff without vouchers.issue or procurement.manage (pinned by tool/rules/voucherperm.test.mjs:96-98), but it calls POST /admin/voucher/{id}, which the server gates on those two rights (server/app.js:926-927). **Why it looks odd:** Either reopening a voucher is meant to be open to all desk staff (then the button should not go through the gated call) or it is not (then the button should not be offered). See G06-P81.

## Must-keep behaviours found here

Not present in this range: autosave drafts with restore, popup-guided quotation creation, the validity indicator, the list KPI strip, the voucher picker, the Urdu/English pre-print language gate, PDF theme selection (see the flags above for the desk quotation PDF, which has neither gate nor theme choice).

- `lib/features/admin/admin_hotel_desk.dart:4315` — Customer voucher control on the request: 'Issue voucher' / 'Open voucher' through the shared issueAndOpenVoucher (lib/features/admin/voucher_action.dart:30), with the 'not ready' list as a dialog rather than an error. Voucher numbering and money rules untouched. tool/rules/voucherperm.test.mjs:84 reads the body of `_voucherRow` for the vouchers.issue / procurement.manage check.
- `lib/features/admin/admin_hotel_desk.dart:4960` — Per-quote customer actions on the quotation tile: Download PDF (customer price only), Email (approved quotes), WhatsApp. These are the desk's equivalent of the keep-list row actions Download / WhatsApp.
- `lib/features/admin/admin_hotel_desk.dart:4939` — Customer price shown large; supplier cost and margin shown small and never sent to the customer. Private costing is written to `hotelRequests/{id}/private/costing` — pinned by tool/rules/costingprivacy.test.mjs:57.
- `lib/features/admin/admin_hotel_desk.dart:4485` — The approval confirmation: names the supplier and price, states the difference from the cheapest quote, lists the cautions, and says what approval does. Dismissing it cancels.
- `lib/features/admin/admin_hotel_desk.dart:5124` — A quote whose rupee cost is unknown (foreign currency with no rate) cannot be approved: 'Cannot approve — {reason}'. Pricing rule; do not change.
- `lib/features/admin/admin_hotel_desk.dart:4148` — The manual status chips never offer 'Sent to vendors', 'Waiting for vendor response' or 'Some vendors have replied' — only the system sets those.
- `lib/features/admin/admin_hotel_desk.dart:4172` — Cancelling a request always asks first, with the customer-tracker consequence stated.
- `lib/features/admin/admin_hotel_desk.dart:4109` — 'Need booking' and 'Payment received' are disabled without an approved quote and without procurement.manage — pinned by tool/rules/apigates.test.mjs:153-154 (the `_can('procurement.manage')` check must stay within 400 / 700 characters before each label).
- `lib/features/admin/admin_hotel_desk.dart:4467` — The vendor-ask result reports both legs separately: sheet updated and WhatsApp sent, or 'sheet updated, but WhatsApp did NOT go out — call them.'
- `lib/features/admin/admin_hotel_desk.dart:4791` — The 'floating-image' marker and its explanation ('Supplier pasted the screenshot FLOATING over the sheet…') — pinned by tool/rules/driveattach.test.mjs:208-211, which also requires `q.extractNote` to be shown (:5406).
- `lib/features/admin/admin_hotel_desk.dart:5340` — Read-status badge on each quote (extracted / reviewed / needs review / failed / off / removed / processing) and the rule that saving the ticket form marks it reviewed (:5487).
- `lib/features/admin/admin_hotel_desk.dart:5712` — The red 'SYNC FAILING' pill on a vendor row with the last error as its tooltip, separate from Active — pinned by tool/rules/vendorhealth.test.mjs:100-107 (the list must not filter on syncHealthy).
- `lib/features/admin/admin_hotel_desk.dart:5730` — The vendor row shows both the last reply pull and the last tab sync (`pull ${_dt(v.lastSyncAt)}` and `tabs ${_dt(v.lastTabSyncAt)}`) and the 'no result recorded' note from _unfinishedGateway (:7848) — source text pinned by tool/rules/vendorhealth.test.mjs:114-115 and :176-181. A redesign that rewords these must update that test.
- `lib/features/admin/admin_hotel_desk.dart:5817` — Vendor exports (Excel and PDF) share one column list, and the export never contains the sheet address, only 'configured' / 'not configured' (:5831-5834).
- `lib/features/admin/admin_hotel_desk.dart:5933` — Delete-vendor confirmation that explains the consequence and recommends switching Active off instead.
- `lib/features/admin/admin_hotel_desk.dart:6329` — 'Active vendor' is written only when a person moved the switch or the vendor is new (`_enabledTouched`, :6506-6508) — pinned by tool/rules/vendorhealth.test.mjs:43-58.
- `lib/features/admin/admin_hotel_desk.dart:6512` — Double-press guards on Save in the vendor form and the hotel form (:8005).
- `lib/features/admin/admin_hotel_desk.dart:7186` — Turning OFF 'Include in auto fan-out' or 'Active vendor' asks for confirmation; turning on does not. The two switches are boxed together (:7552-7592).
- `lib/features/admin/admin_hotel_desk.dart:7219` — The pinned gateway status strip: always reserves its 48px so buttons never move, shows a spinner and a seconds counter while running ('${_gwSeconds}s elapsed', 'press again; the seconds above are still counting', 'up to two minutes'), and a selectable result inside a 170px scroll box — source text pinned by tool/rules/vendorhealth.test.mjs:120-160.
- `lib/features/admin/admin_hotel_desk.dart:6433` — Every gateway attempt stamps `lastGatewayAttemptAt` / `lastGatewayAction` on the vendor before the call — pinned by tool/rules/vendorhealth.test.mjs:169-173.
- `lib/features/admin/admin_hotel_desk.dart:6638` — 'Plan migration (dry run)' calls the separate `planMigration` action (never `syncVendorTabs` with apply:false) and reports 'DRY RUN — nothing was changed.' — pinned by tool/rules/vendorhealth.test.mjs:200-203 and tool/rules/migratetab.test.mjs:235-241.
- `lib/features/admin/admin_hotel_desk.dart:6774` — The seven-minute message 'STILL RUNNING after seven minutes — this is the browser giving up, NOT the script failing.' and the client time limits — pinned by tool/rules/migratetab.test.mjs:243-248.
- `lib/features/admin/admin_hotel_desk.dart:6838` — A failed sync records health (`syncHealthy`, `lastSyncError`) and never touches Active — pinned by tool/rules/vendorhealth.test.mjs:67-90.
- `lib/features/admin/admin_hotel_desk.dart:7061` — 'Create sheet' writes the sheet id into the form and onto the vendor record before sharing it, so a second press cannot create a second sheet.
- `lib/features/admin/admin_hotel_desk.dart:7429` — The sheet-sharing helper text 'Private sheet. Share it with the vendor's email as Editor — use the Re-share button. Never set it to "Anyone with the link".' — tool/build/check_sharing.mjs fails the build if the old 'can view' wording returns; tool/rules/sharing.test.mjs:130 requires the 'Make private' button.
- `lib/features/admin/admin_hotel_desk.dart:7003` — The Sheet ID field refuses a Gateway token, a full link, or a short id, inline as typed (:7613), and blocks Save (:6461-6468).
- `lib/features/admin/admin_hotel_desk.dart:8098` — The booking-sync panel states 'No sync failures recorded.' rather than showing nothing.
- `lib/features/admin/admin_hotel_desk.dart:5368` — Build guards apply to any rewording here: every character must exist in Montserrat and Nunito (tool/build/check_glyphs.mjs; this range already uses the single chevron › and no arrow), and check_toolbars.mjs / check_contrast.mjs must stay green.
- `tool/build/check_dialog_actions.mjs:19` [added on verification] — Further build guards scan this file besides the ones named in the brief: tool/build/check_dialog_actions.mjs (no Spacer or Expanded as a direct child of a dialog's `actions:` list — the vendor details dialog has four action buttons, :6174-6247), tool/build/check_density.mjs (ceilings on padding and type size) and tool/build/check_sharing.mjs.
- `lib/features/admin/admin_hotel_desk.dart:4995` [added on verification] — The email-quotation button checks procurement.manage before `'action': 'emailQuote'` and is disabled, not hidden, without it — pinned by tool/rules/apigates.test.mjs:155-156 (the check must sit within 900 characters before the action).
- `lib/features/admin/admin_hotel_desk.dart:4341` [added on verification] — 'Open voucher' stays visible without either voucher permission (`issued.isNotEmpty ||`) — pinned by tool/rules/voucherperm.test.mjs:96-98; the same test requires the console and the server to name exactly the same two permissions (:102-109). Any change to G06-P81 must keep that test in step.
- `lib/data/admin_api.dart:75` [added on verification] — Gateway calls are asynchronous: the API answers with a job id, the client polls `gatewayJobs/{jobId}` for the per-action wait in `kGatewayWait` (default 90 seconds), and a wait that runs out is reported as 'Still running … It has NOT failed', never as a failure. Backend contract — keep the wait table and the meaning.
- `tool/rules/gateway.test.mjs:242` [added on verification] — Server rule pinned by test: a vendor whose `services` list is empty matches no request ('every service unticked -> NO VENDOR MATCHED'). The form's wording must follow the rule, not the other way round (G06-P79).

## Backend contract touched

| Kind | Name | Where |
|---|---|---|
| gateway | needBooking {requestId, note?} | `lib/features/admin/admin_hotel_desk.dart:4455` |
| gateway | paymentReceived {requestId, note?} | `lib/features/admin/admin_hotel_desk.dart:4455` |
| gateway | emailQuote {requestId} | `lib/features/admin/admin_hotel_desk.dart:5006` |
| gateway | vendorOtpSend {vendorId} | `lib/features/admin/admin_hotel_desk.dart:6561` |
| gateway | vendorOtpCheck {vendorId, code} | `lib/features/admin/admin_hotel_desk.dart:6601` |
| gateway | planMigration {sheetId, services} | `lib/features/admin/admin_hotel_desk.dart:6638` |
| gateway | makeSheetPrivate {sheetId} | `lib/features/admin/admin_hotel_desk.dart:6699` |
| gateway | syncVendorTabs {sheetId, services, force?} | `lib/features/admin/admin_hotel_desk.dart:6736` |
| gateway | verifyLayout {sheetId} | `lib/features/admin/admin_hotel_desk.dart:6854` |
| gateway | testGateway | `lib/features/admin/admin_hotel_desk.dart:6928` |
| gateway | allowSheet {sheetId} then testGateway | `lib/features/admin/admin_hotel_desk.dart:6972` |
| gateway | createVendorSheet {vendorName, services, email} | `lib/features/admin/admin_hotel_desk.dart:7037` |
| gateway | reshareVendorSheet {sheetId, email} | `lib/features/admin/admin_hotel_desk.dart:7095` |
| gateway | reshareVendorSheet {sheetId, email} (Re-share button) | `lib/features/admin/admin_hotel_desk.dart:7155` |
| gateway | revokeVendorAccess {sheetId, email} | `lib/features/admin/admin_hotel_desk.dart:7181` |
| gateway | readLeadsSheet (first path of SheetsSyncService.fetchRows, used by the vendor diagnosis and manual sync) | `lib/data/sheets/sheets_sync.dart:160` |
| http | POST /admin/gateway (client adminGateway) | `lib/data/admin_api.dart:29` |
| http | POST /admin/voucher/{requestId} (issueVoucher, called at admin_hotel_desk.dart:4376) | `lib/data/admin_api.dart:127` |
| http | GET {vendor sheetWebhookUrl}?action=rows&token=… from the browser (row 'Test connection') | `lib/features/admin/admin_hotel_desk.dart:5864` |
| http | https://wa.me/{number}?text=… opened in a new tab | `lib/features/admin/admin_hotel_desk.dart:5064` |
| firestore-write | hotelRequests/{id} update: status, timeline, selectedQuoteId, confirmedRatePkr, sellingPkr (advanceHotelRequest; called from the chips :4186 and approval :5189) | `lib/features/admin/admin_hotel_desk.dart:251` |
| firestore-write | hotelRequestStatus/{number} set-merge (customer tracker mirror, incl. tentativeRatePkr) | `lib/features/admin/admin_hotel_desk.dart:266` |
| firestore-write | hotelQuotes/{id} update: status, reviewNote, reviewedBy, reviewedAt | `lib/features/admin/admin_hotel_desk.dart:4634` |
| firestore-write | vendorMessages add {vendorId, requestRef, kind: 'revision', body, at, sent: false} | `lib/features/admin/admin_hotel_desk.dart:4645` |
| firestore-write | hotelQuotes/{id} update: attachmentUrl, archivedUrl, ticket (deleted), extractStatus 'removed', extractNote | `lib/features/admin/admin_hotel_desk.dart:4878` |
| firestore-write | hotelQuotes batch: winner status 'approved', others 'rejected' | `lib/features/admin/admin_hotel_desk.dart:5164` |
| firestore-write | vendors/{id} set-merge acceptedCount +1 | `lib/features/admin/admin_hotel_desk.dart:5181` |
| firestore-write | hotelRequests/{id}/private/costing set-merge {costPkr, marginPkr, marginSource, at} | `lib/features/admin/admin_hotel_desk.dart:5213` |
| firestore-write | hotelRequests/{id} update {sellingPkr} | `lib/features/admin/admin_hotel_desk.dart:5224` |
| firestore-write | finTxns (vendor bill via AdminRepo.autoPost, called at admin_hotel_desk.dart:5270) | `lib/features/admin/admin_providers.dart:1125` |
| firestore-write | activity add (AdminRepo.logChange audit entry, called at admin_hotel_desk.dart:4654 and from advanceHotelRequest :279) | `lib/features/admin/admin_providers.dart:511` |
| firestore-write | hotelQuotes/{id} update: extractStatus deleted, extractRequestedAt (Re-run extraction) | `lib/features/admin/admin_hotel_desk.dart:5457` |
| firestore-write | hotelQuotes/{id} update {ticket, extractStatus: 'reviewed'} | `lib/features/admin/admin_hotel_desk.dart:5485` |
| firestore-write | vendors/{id} for each hotelVendors document not yet present (AdminRepo.migrateVendors, called at admin_hotel_desk.dart:5522) | `lib/features/admin/admin_providers.dart:590` |
| firestore-write | hotelQuotes/{vendorId}_{requestNumber} set-merge and vendors/{id} lastSyncAt/lastError/quotesCount (syncVendorSheet, called at admin_hotel_desk.dart:5765) | `lib/features/admin/admin_hotel_desk.dart:289` |
| firestore-write | vendors/{id} update {tokenOk: true} | `lib/features/admin/admin_hotel_desk.dart:5880` |
| firestore-write | vendors/{id} delete (AdminRepo.deleteDoc, called at admin_hotel_desk.dart:5954) | `lib/features/admin/admin_providers.dart:645` |
| firestore-write | vendors add / set-merge of the whole vendor map (AdminRepo.saveDoc) | `lib/features/admin/admin_hotel_desk.dart:6515` |
| firestore-write | vendors/{id} set-merge {lastGatewayAttemptAt, lastGatewayAction} | `lib/features/admin/admin_hotel_desk.dart:6433` |
| firestore-write | vendors/{id} set-merge {lastLayoutCheck, syncHealthy, lastSyncError, lastTabSyncAt} | `lib/features/admin/admin_hotel_desk.dart:6827` |
| firestore-write | vendors/{id} set-merge {sheetId, sheetUrl, lastTabSyncAt, syncHealthy, lastSyncError} | `lib/features/admin/admin_hotel_desk.dart:7072` |
| firestore-write | hotels add / set-merge (AdminRepo.saveDoc) | `lib/features/admin/admin_hotel_desk.dart:8008` |
| firestore-read | hotelRequests stream (hotelRequestsProvider) | `lib/features/admin/admin_hotel_desk.dart:65` |
| firestore-read | vendors stream (vendorsProvider) | `lib/features/admin/admin_hotel_desk.dart:78` |
| firestore-read | hotelVendors stream (legacyVendorsProvider) | `lib/features/admin/admin_hotel_desk.dart:96` |
| firestore-read | settings/currencyRates (procurementFxProvider) | `lib/features/admin/admin_hotel_desk.dart:136` |
| firestore-read | settings/margins (marginPolicyProvider) | `lib/features/admin/admin_hotel_desk.dart:166` |
| firestore-read | hotelQuotes stream (hotelQuotesProvider) | `lib/features/admin/admin_hotel_desk.dart:192` |
| firestore-read | settings/payment get (bank block for the quotation PDF) | `lib/features/admin/admin_hotel_desk.dart:4968` |
| firestore-read | hotelQuotes where requestNumber == … (before the approval batch) | `lib/features/admin/admin_hotel_desk.dart:5158` |
| firestore-read | settings/integrations get (sheetToken for the browser connection test) | `lib/features/admin/admin_hotel_desk.dart:5859` |
| firestore-read | hotelVendors get (AdminRepo.migrateVendors) | `lib/features/admin/admin_providers.dart:591` |
| firestore-read | hotels stream ordered by order (adminHotelsProvider) | `lib/features/admin/admin_hotel_desk.dart:7867` |
| firestore-read | bookingMirrorLog ordered by at desc, limit 5, one-off (bookingMirrorFailuresProvider) | `lib/features/admin/admin_hotel_desk.dart:8140` |
| other | PDF build and download: printQuotationPdf (lib/core/utils/export/quotation_pdf.dart:110), file 'Quotation-{request number}' | `lib/features/admin/admin_hotel_desk.dart:4972` |
| other | Excel export exportSheet('mavensfly-vendors', …) | `lib/features/admin/admin_hotel_desk.dart:5647` |
| other | PDF export exportPdf('Vendor list', …) | `lib/features/admin/admin_hotel_desk.dart:5657` |
| firestore-write | parties: lookup by name, created if missing (AdminRepo.partyIdFor(name, type: 'vendor'), called at admin_hotel_desk.dart:5248; failures return null) | `lib/features/admin/admin_providers.dart:1080` |
| firestore-read | finTxns where refNo + voucher (duplicate check inside AdminRepo.autoPost) and finAccounts/{id} (seeded account check, :1050) | `lib/features/admin/admin_providers.dart:1156` |
| firestore-read | gatewayJobs/{jobId} get, polled every 1.5 s by adminGateway until the job finishes or the wait runs out [added on verification] | `lib/data/admin_api.dart:80` |
| firestore-read | settings/serviceRegistry (second half of marginPolicyProvider, per-service margin) [added on verification] | `lib/features/admin/admin_hotel_desk.dart:171` |
| firestore-read | settings/docs stream (docSettingsProvider — document branding for the desk quotation PDF, read at admin_hotel_desk.dart:4976) [added on verification] | `lib/data/finance_providers.dart:70` |
| firestore-read | staff record of the signed-in user (staffSelfProvider — every permission check in this range: :4110, :4318, :5609, :6289) [added on verification] | `lib/features/admin/admin_providers.dart:44` |
| http | Google Sheets API v4, then the public CSV export — fallback reads inside SheetsSyncService.fetchRows after the gateway read fails (vendor diagnosis :6019, manual sync :5765) [added on verification] | `lib/data/sheets/sheets_sync.dart:175` |
| firestore-write | activity add (AdminRepo._log 'save' / 'delete' line written by saveDoc and deleteDoc — vendor and hotel saves, vendor delete) [added on verification] | `lib/features/admin/admin_providers.dart:612` |

## Design-system usage

Counted over lines 4100–8145 only. Commands (run from the repo root):

```
sed -n '4100,8145p' lib/features/admin/admin_hotel_desk.dart > part2.dart
grep -oE 'Color\(0x[0-9A-Fa-f]+\)' part2.dart | wc -l
grep -oE '\bcc\.[a-zA-Z0-9]+' part2.dart | sort | uniq -c | sort -rn
grep -oE 'fontSize: *[0-9.]+' part2.dart | sort | uniq -c | sort -rn
grep -oE 'AppType\.[a-zA-Z0-9]+' part2.dart | sort | uniq -c
grep -oE '(FilledButton|OutlinedButton|TextButton)(\.icon|\.tonalIcon)?\(' part2.dart | sort | uniq -c
grep -c 'IconButton(' part2.dart ; grep -c 'tooltip:' part2.dart
grep -oE '\bSnackBar\(|AlertDialog\(|showDialog<|CircularProgressIndicator|LinearProgressIndicator|[Ss]keleton|Shimmer' part2.dart | sort | uniq -c
grep -oE 'confirmDialog\(|runGuarded\(|EmptyState\(|AsyncSection|AppTable|dialogWidth\(' part2.dart | sort | uniq -c
```

| Item | Count | Notes |
|---|---|---|
| Raw `Color(0x…)` | 1 | `Color(0x111E8E5A)` approved-tile tint (:4679) |
| `Colors.<name>` | 1 | `Colors.white` on the 'BEST VALUE' badge (:4719) |
| `AppColors.*` | 1 | `AppColors.goldGradient` (:4705) |
| `cc.<name>` (older console palette) | 88 | error 27, success 12, textTertiary 11, ink800 8, gold700 5, textSecondary 4, mist 3, line 2, ink700 2, ink50 2, gold500 2, gold300 2, gold100 2, textPrimary 1, paper 1, onAccent 1, ink500 1, ink100 1, info 1 |
| `AdminColors.*` / `AdminSpacing` / `AdminRadius` / `AdminShadow` | 0 | none of the newer tokens |
| `AppSpace.*` / `AppRadius.*` | 34 / 7 | older tokens |
| `fontSize:` literals | 53 | 12 ×17, 11.5 ×13, 11 ×6, 8.5 ×3, 12.5 ×3, 9 ×2, 15 ×2, 14.5 ×2, 14 ×2, 10.5 ×2, 17 ×1 |
| `TextStyle(` | 17 | all raw `TextStyle(fontSize: …)` on button labels and helper lines |
| `AppType.*` | 58 | bodySmall 43, h3 6, eyebrow 5, body 3, price 1 — almost always followed by `.copyWith(fontSize: …)` |
| `GoogleFonts.*` | 0 | |
| `ElevatedButton` | 0 | |
| `FilledButton` (incl. `.icon`, `.tonalIcon`) | 18 | 6 recoloured `cc.ink800`, 3 `cc.error` |
| `OutlinedButton` | 13 | |
| `TextButton` | 29 | |
| `IconButton` | 12 | 11 with a tooltip; 1 without (hotel row edit, :7927) |
| `SnackBar` | 23 | 4 coloured (success/error), the rest default |
| `AlertDialog` | 16 | all hand-built; plus 1 shared `confirmDialog` |
| `showDialog` | 19 | |
| `CircularProgressIndicator` | 3 | voucher row, migrate banner button, gateway strip |
| `LinearProgressIndicator` | 0 | |
| Skeleton / shimmer widgets | 0 | |
| Shared components used | — | `confirmDialog` ×1, `runGuarded` ×1, `dialogWidth` ×6, `_deskPill` ×1, `StatusTone` (badge colours). Not used: `EmptyState`, `AsyncSection`, `AppTable`, `DetailRow`, `InfoHint` |
| Material widgets used raw | — | `SwitchListTile` ×3, `ListTile` ×2, `ActionChip` ×1, `FilterChip` ×1, `DropdownButtonFormField` ×3, `DropdownButton` ×1, `CircleAvatar` ×2 |
| `.catchError(` swallowing a failure | 5 | :5185, :5222, :5228, :6436, :6841 |

## Redesign recommendations

Behaviour and backend calls stay identical in every item below.

**A. Request detail — decision area (G06-S1, G06-S2, G06-S3, G06-S4, G06-S8, G06-S6, G06-S7, G06-S9, G06-S10, G06-S5, G06-S11).** One pattern: a request detail page or wide side panel (full screen on a phone) with a stage stepper at the top showing where the request is.
- *Quotations* as stacked cards: supplier and status badge; the customer's price as the headline with cost and margin beneath; facts as labelled items (availability badge, validity shown with the shared validity indicator, room, meal, notes); the comparison reason and cautions; attachment with its read status. One primary button per card ('Approve') and a 'More' menu: Download PDF, Email to customer, WhatsApp to customer, Ask for a new price, Reject. Flight details only on ticket services.
- *Single primary action per stage* in a sticky footer: approve a quotation › 'Ask supplier to hold' › 'Tell supplier to issue' › 'Issue voucher'. Everything else, including manual status changes, in a 'More' / 'Change status' menu that marks the current status and confirms any change the customer will see.
- *Results stay on the page*: an inline result line under the action and an entry in the timeline ('Supplier told to issue — sheet updated, WhatsApp not delivered: call them'), plus a toast drawn above dialogs. No raw exception text.
- *Approval* keeps its confirmation content and gains a visible step list while it runs, with 'Finish approval' if a step fails.
- *Shared components needed*: QuoteCard, StageStepper, ConfirmDialog (neutral and destructive variants), ActionResult (inline), Toast, Badge, FormDialog with date/time pickers, DisabledReason tooltip.
- *States*: the dialog shell already has loading / gone states in part 1; add busy states to every button, and guarded writes with plain messages for every action.
- *Narrow*: cards stack; the footer shows the primary button full width and a 'More' button; dialogs become full-screen sheets.

**B. Vendors (G06-S13, G06-S12, G06-S16, G06-S15, G06-S14, G06-S17).** The standard list-page pattern shared with Customers / Vendors (finance) / Quotations: page header with title, one primary 'Add vendor', and an overflow for 'Export to Excel' / 'Export to PDF'; search plus filters (service, status); table columns Vendor, Services, Status, Connection, Last reply, Accepted; row click opens the vendor; a row menu holds Edit, Check connection, Delete. Skeleton rows, a designed empty state ('No suppliers yet' + 'Add vendor'), an explained error with 'Try again'. The old-list notice uses the shared notice banner and counts against the unfiltered list. One 'Check connection' feature replaces the three tests and reports in two plain lines. On a phone: cards with name, status badge and a menu.

**C. Vendor form and sheet tools (G06-S18, G06-S19, G06-S20, G06-S21, G06-S22).** A page or wide panel in four titled sections: *About the supplier* (name*, contact person, WhatsApp number*, email, owner); *What we send them* (services, tier, priority, 'Send new requests automatically', 'Active', notify us when they quote); *WhatsApp* (message on every request, verify number as an inline two-step control); *Their Google Sheet* (a status line, one primary action for the current state — 'Create their sheet' or 'Update sheet layout' — and an 'Advanced' menu for Check layout, Repair formatting, Preview changes, Share again, Make private, Remove access, Move to company sheet, Test). Required markers and inline validation; a sticky 'Save' with a saving state and toast; unsaved-changes prompt; details that need Save kept visibly apart from actions that happen now. Keep the pinned progress strip (seconds counter, reserved height, selectable result) and make it the shared 'long-running action' component. Save writes only the fields the form edits.

**D. Hotels (G06-S23, G06-S24).** Same list-page and form patterns as B and C, placed with the other website content: table with thumbnail, name, city, stars and a 'Show on website' toggle; search; 'Add hotel' primary; row menu with Edit, Hide / Show, Delete. Form with required name and city, pickers for category and stars, image preview, hidden by default until complete.

**E. Booking sync failures (G06-S25).** A small 'Sync health' block inside the booking-sheet settings: checking / all clear as of {time} / could not check + Retry, and dated failure lines in plain words.

**Patterns to share across the console (from this range).** (1) Destructive confirm with a named red action and a 'Keep …' dismiss — today six variants here. (2) Guarded action: busy state, inline result, plain error — today each button hand-rolls its own, or has none. (3) Async list: skeleton / empty / error — today 'value ?? []'. (4) Disabled-with-reason. (5) Copy-with-confirmation. (6) Long-running action strip.

**Added on verification.**
- *Words on a form must be true.* The vendor form's two helper texts about services and priority (G06-P79, G06-P80) contradict the server. The redesign must not carry them over: get the business decision first (flags 16 and 24), then write the label to match, and prefer controls that cannot be mis-set (at least one service required, or an explicit 'All services'; an ordered list instead of a free number).
- *'Still running' is a state, not an error* (G06-P82). The shared guarded-action pattern needs three outcomes — done, failed, still running — and the third keeps the action locked and reports on the request when the result lands.
- *Every decision needs a way back* (G06-P87). An approved quotation card carries 'Change approved supplier' once the money rule is decided.
- *Offer only what the server will allow* (G06-P81, G06-P83). A button is enabled only when the call behind it can succeed for this user; otherwise it is disabled with the reason.
- *Filtered-empty is not first-use empty* (G06-P85). The shared list page needs both empty states and a visible active-filter chip.
- *Status as a badge with a word* (G06-P89, G06-P90, G06-P88): approved / rejected / new price requested on quotation cards; neutral, warning and error styles that actually differ.

## Refuted on verification

None. Each of the 78 original problems was opened at its cited line and re-read against the code, the data layer it calls and `firestore.rules`; all 78 describe what the code does. What changed instead:

- **G06-P40** — severity corrected from major to minor (a one-off banner whose heading and button are in plain words).
- **G06-P6, G06-P17, G06-P18, G06-P20, G06-P22, G06-P49, G06-P59, G06-P73** — wording corrected where a detail was imprecise: why the toolbar guard misses the footer Row; the voucher card does keep an 'Open voucher' button; the progress snackbar leaves after 20 seconds of a wait that can last 90; the row icons do have tooltips; Save has a hidden double-press guard but no visible busy state.
- **Business flag 16** — rewritten. The first pass recorded 'a vendor with no service ticked receives every request' as the intended rule because the form says so. The server does the opposite (functions/request-fanout.js:1054-1060, tool/rules/gateway.test.mjs:242). That contradiction is now G06-P79.
- **G06-S4** and **G06-S14** — the 'who can use it' line corrected: 'Open voucher' and the row 'Test connection' both depend on rights the UI does not check.
- Considered and not added: 'a rejected quote carries no label on its tile' — it does, as a red line from lib/features/procurement/quote_comparison.dart:221-226; the smaller G06-P89 records what is left of that. The '{subject} is not ready for a voucher' dialog is reachable from G06-S4 but is shared code already inventoried as G04-S20, so it is cross-referenced, not counted again.
