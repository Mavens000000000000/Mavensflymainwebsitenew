# Sales flow, end to end (lead > quotation > PDF > send > booking > voucher > payment) - audit

Job FA. Phase 0 (describe today). Read-only on the product; every statement is from the code at the cited `path:line`. Nothing was run in a browser.

STATUS: IN PROGRESS (partial save 1 of n). Sections below marked DONE are final; the rest is still being read.

## Summary for synthesis

(Partial - conclusions confirmed so far.)

- The console has NO way for one section to open another. `admin_dashboard.dart:569` builds the selected section with `visible[index].builder()` and passes nothing in; `_go` (the only thing that changes the section) is called only from the sidebar (`:517`) and the breadcrumb (`:557`). Every hand-off between Leads, Quotations, Booking CRM, Invoices and Finance is therefore either a pop-up opened on top of the current section, or the agent walking to the sidebar and searching again.
- Lead > quotation: DOES NOT EXIST. `admin_leads.dart` contains no reference to the quotation module (grep: only the icon name `request_quote_outlined` on "Create invoice", `:1218`). The quotation popup (`quotation_new_flow.dart:316-379`) asks again for name, WhatsApp, email, travellers, dates and notes the lead already holds.
- Lead > booking: exists ("Convert to booking", `admin_leads.dart:1214`), prefilled, opens the Booking CRM pop-up. It skips the quotation entirely.
- Lead > invoice: exists ("Create invoice", `admin_leads.dart:1220`), prefilled with name, phone, department and one item.

## 1. Enquiry or lead arrives - DONE

Screen: sidebar "Leads & CRM" (`admin_dashboard.dart:119`), `AdminLeadsSection`.

1. Leads land by themselves: empty-state text says "New website inquiries, bookings, Google Sheet campaign leads and manual entries all land here automatically." (`admin_leads.dart:402-404`). A walk-in or phone call is typed with `New Lead` (`:349`) > dialog "New Lead" (`:848`) with "Customer name *", "Phone / WhatsApp *", "Email", "City", "Required service (Umrah 15-day, Turkey visa…)", "Department", "Source", "Campaign name (if from ads)", "Notes / requirement details" (`:860-949`) > `Add Lead` (`:995`). Write: `createManualLead` (Firestore). Feedback: snackbar "<name> added to the CRM." (`:992`); missing name or short phone gives a snackbar, not an inline message (`:962-975`).
2. The agent opens a row > `LeadDetailDialog` (`:391-394`), a pop-up of up to 600px (`:1090`). It shows phone, email, city, "Service required", campaign, source, message, form answers.
3. Actions in the pop-up, all in one unranked wrap (`:1131-1326`): "Status: <x>" dropdown (New, Contacted, Quoted, Won, Lost - `cms_models.dart:905-910`), "Dept: <x>", `Set follow-up`, `Convert to booking`, `Create invoice`, `Receipt`, `Documents`, "Assign: <email>", `Payment pending` / `Payment received`, `Docs pending` / `Docs received`. Then three editable boxes "CUSTOMER REQUIREMENTS", "DEAL VALUE (PKR)", "FINAL RESULT", then "HISTORY & NOTES".
4. There is no "Create quotation" button, no WhatsApp or call button, and no link to any quotation already made for this customer.
5. Changing status, department, assignee, payment or docs closes the whole pop-up each time (`Navigator.pop` at `:1160`, `:1175`, `:1280`, `:1302`, `:1323`), so "mark Contacted, then add a note" is open > change > reopen > type.
6. "Quoted" is a status the agent sets by hand. Nothing in the quotation module sets it.

## 2-9. Notes saved mid-run (partial save 2; to be rewritten into the final numbered flow)

- New quotation: "Quotations" (sidebar, `admin_dashboard.dart:479`) > `New quotation` (`admin_quotation_list.dart:442`) > popup 1 "New quotation — what are you quoting?" (8 service cards, `quotation_new_flow.dart:153`, `:202`) > popup 2 "Who is this quotation for?" (`:154`): "Customer name", "WhatsApp number", "Email (optional)", "Prepared by", "Travellers", "Travel from", "Travel to", "Notes (optional)" > `Create draft & open builder` (`:420`). No customer or lead lookup. Nothing is written yet.
- Builder (`admin_quotation_builder.dart`): steps "Type & customer", then per type "Hotels", "Visas", "Transport & Ziyarat", "Flights / Tours / Other", then "Price summary", "Payments & review" (`:1308-1341`). Bottom bar: `Back`, `Next`; on the last step "Document" menu, `Preview PDF`, `Save quotation` (`:3677-3812`).
- Autosave: new quotations only, every 4 s, one slot per staff name in the browser (`:159-167`, `quotation_draft_store.dart:68-69`). Chip "Autosave on" / "Autosaved HH:MM" (`:1057-1060`). Restore banner `Discard` / `Restore draft` (`:1118-1133`). List card "Continue where you left off" > `Continue building` / `Discard draft` (`admin_quotation_list.dart:719-773`).
- Save: `Save quotation` > gateway `quotationSave` (`quotation_adapter.dart:1454`) > local PDF render > gateway `quotationPdfStore` (`:1530`). Feedback "Saving quotation…", "Rendering PDF…", "Storing in Drive…" with seconds (`admin_quotation_builder.dart:202-213`), then "Saved. Quotation number: MFLY-…" (`:2726`) - inside the last step's scroll area only.
- PDF: language = "Document language" cards "English" / "Urdu — اردو" on the last step (`:2624-2656`); theme = "Proforma theme" cards "Premium — 4-page magazine" / "Simple — 1-page dense" (`:2598-2622`). `showPrintLanguageDialog` (`print_language.dart:44`) has no caller in `lib/`.
- Send: six buttons under the save result: `Preview PDF`, `Print PDF`, `Download PDF`, `WhatsApp`, `Copy link`, `Email` (`quotation_pdf_actions.dart:194-223`). WhatsApp opens `wa.me/<number>?text=…` with a LINK to the stored PDF, not the file (`:64-70`). Status is NOT changed to "Sent" by sending.
- Accept > booking: last step "Change status" > "New status" dropdown > `Update status` (`:2809-2837`) > gateway `quotationStatus` (`quotation_adapter.dart:1630`). Result text "Booking created: MFLY-BKG-…" (`:2857`). No confirmation, no link to the booking.
- Two booking registers that do not know each other: quotation bookings = Firestore `quotationBookings` (`functions/quotation-native.js:1310`), shown under Quotations > "BOOKINGS & VOUCHERS"; Booking CRM = Firestore `confirmedBookings` (`booking_repo.dart:58`), number `MF-BKG-…`. The Booking CRM "Add booking" form has no quotation field (`booking_quick_add.dart:246-362`); `quotationNumber` is only ever copied from a prefill that no caller fills (`:631`).
- Voucher (quotation side): "BOOKINGS & VOUCHERS" > row `Issue voucher` (`admin_quotation_bookings.dart:354`) > "VOUCHERS" tab prefilled > pick "Voucher scope" > `Issue voucher` (`:630`) > gateway `quotationVoucher` (`quotation_adapter.dart:1608`) > "Voucher issued: MFLY-VCH-…" + the six PDF buttons.
- Voucher (Booking CRM side): booking pop-up > SERVICES > per-service voucher button > `POST /admin/booking-voucher/{number}/{componentId}` (`admin_api.dart:140-144`), opens a new tab, snackbar "Voucher <no> for <subject>" (`voucher_action.dart:38-41`).
- Payment: three unrelated places. (a) Builder last step "Add a payment" > `Add payment` (`admin_quotation_builder.dart:2527-2566`): stored inside the quotation on the next Save only. (b) Booking CRM > MONEY > `Raise invoice` (`booking_detail.dart:302`) > invoice editor prefilled with name, phone, department, service names; the booking number is not passed and no code writes `invoiceNumber` back to the booking. (c) "Invoices & Receipts" > `New Invoice` (`admin_invoices.dart:183`) > `Save invoice` (`:1240`) posts sale + advance to the ledger (`admin_providers.dart:1284-1314`); open invoice > `Mark paid › receipt` (`admin_invoices.dart:703`) > "Payment received via" Bank Transfer / Cash / Card (`:832-838`) > receipt voucher posted, receipt PDF opens (`admin_providers.dart:1748-1858`).
