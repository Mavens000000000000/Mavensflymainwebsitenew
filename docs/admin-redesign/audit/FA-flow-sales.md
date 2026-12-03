# Sales flow, end to end: lead > quotation > PDF > send > booking > voucher > payment

Job FA. Phase 0 (describe today). Read-only on the product. Every statement comes from the code at the cited `path:line`; nothing was run in a browser. Paths are under `lib/features/admin/` unless they start with `lib/`, `functions/` or `server/`. Click counts are worked out from the code and exclude typing.

## Summary for synthesis

**The flow is not one flow. It is five separate islands, joined by the agent's memory.**
Leads (`admin_leads.dart`), Quotations (`quotation/`), Booking CRM (`admin_booking_crm.dart`), Invoices & Receipts (`admin_invoices.dart`) and the accounting ledger each keep their own copy of the customer, the price and the payment state. The shell cannot move staff from one section to another: the selected section is built with `visible[index].builder()` and is handed nothing (`admin_dashboard.dart:569`); `_go` is called only by the sidebar and the breadcrumb (`:517`, `:557`). So every hand-off is either a pop-up laid over the current section, or "go to the sidebar and find the customer again".

**Key numbers (Umrah Full Package, one customer, lead to paid).**
- At least 43 clicks before any service line or text is entered; 4 sidebar sections; 16 separate surfaces (3 lists, 6 pop-up pages, a 7-step full-screen builder, 2 tabs, 2 date pickers, 2 new browser tabs).
- Customer name and phone are typed up to 3 times (quotation popup, invoice, and Booking CRM if a booking is added by hand). The price is typed up to 3 times (quotation lines, invoice "Price PKR", Booking CRM "Selling price (PKR) *"). Travel dates twice.
- Payment state lives in 5 unconnected places: lead button "Payment pending", quotation status "Partially Paid / Fully Paid", the builder's "Payments" list, the invoice status, the Booking CRM "Payment" filter.
- "Booking" means 2 different registers and "Voucher" means 3 different things (see F2, F12).

**Hand-offs that DO NOT exist today.**
1. Lead > new quotation. None. `admin_leads.dart` never references the quotation module.
2. Quotation > the lead it came from (no back-link; lead status "Quoted" is set by hand).
3. Quotation > Booking CRM booking. None. A confirmed quotation makes `MFLY-BKG-…` in `quotationBookings`; the Booking CRM reads `confirmedBookings` (`MF-BKG-…`). Nothing copies one to the other.
4. Quotation or quotation booking > invoice. None. Payments typed in the builder never reach Invoices or the ledger.
5. Sending > status "Sent". None; the agent changes a dropdown afterwards.
6. Booking CRM booking > invoice link. "Raise invoice" opens a prefilled editor but the invoice is never tied to the booking, so MONEY keeps saying "No invoice raised yet".
7. Issued quotation voucher > its PDF. The number is issued; no numbered voucher PDF can be opened from the console (native engine).
8. Invoice or receipt > customer (WhatsApp / email). The invoice has print and Excel only.
9. Any existing customer picker when starting a quotation, invoice or booking.

**Hand-offs that exist (keep, restyle).** Lead > Booking CRM booking ("Convert to booking", prefilled, marks the lead Won). Lead > invoice ("Create invoice", prefilled). Quotation booking row > "Open quotation" and > "Issue voucher" (lands on the VOUCHERS tab with the number filled). Invoice > receipt ("Mark paid › receipt", posts to the ledger and opens the receipt PDF). Voucher picker. Autosave + "Continue where you left off".

**Blockers in the flow (detail in "Friction, ranked").**
- F1 Editing a saved quotation and pressing "Save quotation" creates a second quotation number. This is also the only way to store a payment added later.
- F2 Two booking registers; a confirmed quotation never appears in the Booking CRM, where operations actually work.
- F3 An issued quotation voucher has no document: six grey buttons and a hint about Drive that does not apply.
- F4 Payments recorded in the builder go nowhere near Invoices, receipts or the ledger; the agent cannot tell.
- F5 No lead > quotation hand-off: everything the lead knows is retyped.
- F6 The save result and the whole "after save" stage (send, status, booking) live at the bottom of the last builder step, below ten other blocks.

**What the redesign should make one click (in order of value).**
"Create quotation" on a lead (prefilled) > after save, one "Send on WhatsApp" that also marks it Sent > "Mark accepted" on the quotation (confirm dialog, creates the booking, shows it) > "Issue voucher" on that booking > "Raise invoice" prefilled from the quotation's lines > "Record payment" on the invoice. Each record should show links to the others (lead, quotation, booking, voucher, invoice). All of this is UI-level: prefill, navigation, and showing numbers the system already returns. Where a link needs a stored field that the save payload does not carry today, that is a backend-contract question for the owner, not a UI change (see "Hard constraints touched").

**Must keep (found working).** Popup-guided start; autosave with restore; step validity rail; staged save progress with seconds; same-number retry; list KPI strip; per-row Open / Edit, Download, Print, WhatsApp, Duplicate; voucher picker; price-free voucher rule; plain-words error messages on save, PDF and status.

## The flow as a diagram

```
 LEADS & CRM                QUOTATIONS (3 tabs + full-screen builder)             BOOKING CRM          INVOICES & RECEIPTS     ACCOUNTING
 -----------                ------------------------------------------             -----------          -------------------     ----------
 lead row
   | open
 lead pop-up
   |  (no link)  . . . . >  [New quotation] > popup 1 > popup 2 > builder
   |                                                      | 7 steps, autosave
   |                                                [Save quotation]
   |                                                      | number + PDF stored
   |                                                [WhatsApp] [Email] [Copy link]
   |                                                      | (status not changed)
   |                                                "Change status" > Sent
   |                                                "Change status" > Confirmed
   |                                                      | MFLY-BKG created (text only)
   |                                           tab BOOKINGS & VOUCHERS
   |                                                [Issue voucher] > VOUCHERS tab
   |                                                [Issue voucher] > MFLY-VCH (no PDF)
   |                                                      |
   |                                                 (no link) . . . . . . . . . . . . . . . >  [New Invoice] (retype)
   |                                                 (no link) . . . . > [Add booking] (retype)       |
   |                                                                                            [Save invoice] > > > > sale + advance posted
   | [Convert to booking] > > > > > > > > > > > > > > > > > > > > > >  booking pop-up                 |
   |                                                                     [Voucher] per service   [Mark paid › receipt] > receipt posted
   |                                                                     [Raise invoice] > > >  editor (not linked back)
   | [Create invoice] > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > >  editor (prefilled)

 > > >  = a real hand-off in the code          . . . >  = no hand-off: sidebar, search, retype
```

## The flow, step by step

### 1. An enquiry or lead arrives

Screen: sidebar "Leads & CRM" (`admin_dashboard.dart:119`), needs `crm.view`.

1. Leads arrive on their own. The empty state says so: "New website inquiries, bookings, Google Sheet campaign leads and manual entries all land here automatically." (`admin_leads.dart:402-404`). KPI tiles: "Today's leads", "New / untouched", "Follow-ups due", "Converted", "Lost", "Payment pending" (`:648-675`). The tiles are not tappable (no `onTap`, unlike the quotation tiles).
2. A walk-in or phone call is typed by hand: `New Lead` (`:349`) > dialog "New Lead" (`:848`) with "Customer name *", "Phone / WhatsApp *", "Email", "City", "Required service (Umrah 15-day, Turkey visa…)", "Department", "Source", "Campaign name (if from ads)", "Notes / requirement details" (`:860-949`) > `Add Lead` (`:995`). Write: `createManualLead` (Firestore). Feedback: snackbar "<name> added to the CRM." (`:992`). A missing name or short phone is reported in a snackbar behind the dialog, not beside the field (`:962-975`).
3. The agent clicks a row > `LeadDetailDialog` (`:391-394`), a pop-up at most 600px wide (`:1090`): "Phone", "Email", "City", "Service required", "Campaign", "Source", "Google Sheet", "Submitted", "Assigned staff", "Message" (`:1096-1105`), then "WHERE THIS LEAD CAME FROM" and "FORM QUESTIONS & ANSWERS".
4. All actions sit in one unranked wrap of 8 to 10 controls (`:1131-1326`): "Status: <x>" (New, Contacted, Quoted, Won, Lost; `lib/data/models/cms_models.dart:905-910`), "Dept: <x>", `Set follow-up`, `Convert to booking`, `Create invoice`, `Receipt`, `Documents`, "Assign: <email>", `Payment pending` / `Payment received`, `Docs pending` / `Docs received`. Below: "CUSTOMER REQUIREMENTS", "DEAL VALUE (PKR)", "FINAL RESULT", "HISTORY & NOTES" with `Add`.
5. What is missing here: no "Create quotation"; no call or WhatsApp button (the file has no `launchUrl` or `wa.me`); no list of quotations already made for this person.
6. Where the agent gets stuck: choosing a status, department, assignee, or pressing the payment or docs button closes the whole pop-up (`Navigator.pop` at `:1160`, `:1175`, `:1280`, `:1302`, `:1323`). "Mark Contacted and add a note" is open > change > pop-up gone > find the row > open again > type. The department and assignee changes also show no confirmation (`:1174`, `:1279` call the repo without `runGuarded`).
7. "Quoted" is a status the agent must remember to set. Nothing in the quotation module touches a lead.

Clicks: 2 (sidebar, row).

### 2. The agent starts a quotation (popup-guided flow)

No hand-off from the lead. The agent closes the lead, clicks "Quotations" in the sidebar (`admin_dashboard.dart:479-481`, shown to every user), tab "QUOTATIONS" (`widgets/admin_quotation_button.dart:52`).

1. `New quotation` (filled button, `quotation/admin_quotation_list.dart:439-443`) > `showNewQuotationFlow` (`:275`).
2. Popup page 1, title "New quotation — what are you quoting?" (`quotation/quotation_new_flow.dart:153`), sub-line "Pick the service. The builder will open with only the steps that service needs." Progress strip "1 Choose service", "2 Customer", "3 Build quotation" (`:612-616`). Eight cards (`:202`): "Umrah Full Package", "Hotel", "Umrah Visa", "Transport+Ziyarat", "Tour Package", "Visit Visa", "Air Ticket", "Custom/Other" (`quotation/admin_quotation_models.dart:28-35`), each with a blurb and "<n> steps". Clicking a card moves to page 2 at once (`:206-209`). Footer: `Cancel`, "Tip: click a card to continue", `Continue` (`:218-236`).
3. Popup page 2, title "Who is this quotation for?" (`:154`). Summary bar with `Change` (`:288`). "Client type": "B2C — Direct customer" / "B2B — Travel agent" (`:303-308`). Fields: "Customer name", "WhatsApp number" (hint "03XX-XXXXXXX", helper "Quotation PDF is sent on this number."), "Email (optional)", read-only "Prepared by", "Travellers" (Adults "12+ years", Children "2–11 years", Infants "under 2 years"), "Travel from", "Travel to" (each opens a date picker), "Notes (optional)" (`:316-379`). Green note: "Your draft autosaves as you type. Close anytime — continue from the list, exactly where you left off." (`:396-397`).
4. `Create draft & open builder` (`:420`). It is disabled until a name is typed and at least one traveller is set (`:102-104`); nothing says why it is grey.
5. What happens: nothing is written. The dialog returns the choice and the list pushes the builder as a full-screen page (`quotation/admin_quotation_list.dart:260-287`). Despite the button's wording, the "draft" exists only once the builder's first 4-second autosave runs.
6. Re-typing: name, WhatsApp, email, travellers, dates and notes are all on the lead already. There is no search of existing customers or leads.
7. Getting lost: the X, `Cancel`, or a click outside the popup throws away page 2 with no question (plain `showDialog`, `:32-35`).

Clicks: 10 (sidebar, `New quotation`, card, 3 per date picker x 2, `Create draft & open builder`).

### 3. The builder

Full-screen page, title "New quotation — <type>" (`quotation/admin_quotation_builder.dart:1150-1152`). Back is the browser-style arrow of the page's own bar; the console sidebar is hidden.

1. Step rail across the top, one marker per step with a validity state (`:1190-1195`, `quotation/quotation_step_validity.dart`). Steps (`:1308-1341`): "Type & customer", then only the blocks the type needs: "Hotels", "Visas", "Transport & Ziyarat", "Flights / Tours / Other", then "Price summary", "Payments & review". Umrah Full Package and Custom/Other get all 7; Hotel, Umrah Visa, Transport+Ziyarat, Tour Package, Visit Visa and Air Ticket get 4.
2. Step 1 repeats what the popup just asked, plus more: "Quotation type" chips again, "Document title", client type chips again, "Customer name", "Phone", "WhatsApp", "Email", "Nationality", "City", Adults / Children / Infants, "Take-off date", "Return date", "Remarks" (`:1353-1486`). Read-only rows: "Quotation No: Issued on save by the web app", "Status", "Trip days", "Prepared by", "Valid until: 3 days from the save date" (`:1368-1374`, `:1477-1479`).
3. Line steps: `Add hotel line` (`:1524`), `Add transport / ziyarat line` (`:1969`), `Add service from catalog` (`:2159`) and the visa block; each line has a rate picker fed by the rate lists, with hand-typing if the lists fail ("Could not load the rate masters. You can still type each line by hand.", `:403`).
4. Bottom bar on every step: `Back`, `Next` (`:3677`, `:3803-3812`). Under it, in amber, "To save, still needed: <list>." (`:596-603`, `:3821-3828`). The list comes from five checks: "Customer name", "Adults/Children/Infants pax", "Take-off and return dates", "At least one priced line", and an agent check for B2B (`quotation/document/document_wiring.dart:151-166`).
5. Shortcuts: Ctrl+S save, Ctrl+Enter next or save, Ctrl+P print, Esc back one step or leave the builder from step 1 (`:1163-1181`).
6. Three-dot menu "Quotation actions" in the bar: "Save quotation", "Preview PDF", "Print PDF", "Download PDF", "Preview voucher", "Print voucher" (`:1260-1303`).

Clicks: 6 x `Next` for a 7-step type, plus the lines.

### 4. Autosave and draft restore

1. Only quotations with no number autosave (`:159`). Every 4 seconds the draft is written to the browser's storage if it changed (`:161-183`), under one key per staff name (`quotation/quotation_draft_store.dart:68-69`). One slot, one browser.
2. Feedback: green chip in the bar, "Autosave on" then "Autosaved HH:MM" (`:1054-1060`).
3. Restore, path A: back on the list a card appears, "Continue where you left off", "<type> · <customer> · <n> travellers", a progress bar, "Step x of y — <step> · nn% complete", "Autosaved 2 minutes ago", `Continue building`, `Discard draft` (`quotation/admin_quotation_list.dart:683-779`). `Discard draft` deletes at once, no question (`:325-328`).
4. Restore, path B: starting a new quotation while a draft is stored shows a banner in the builder: "You have an autosaved draft for <customer> (<type>, saved <age>). Restore it, or discard it and start fresh." with `Discard` and `Restore draft` (`quotation/admin_quotation_builder.dart:1090-1136`).
5. Where it goes wrong: the new quotation's own autosave overwrites the single slot within 4 seconds, so `Restore draft` only works while the banner is still there and the agent has not been typing for long (same slot, `:174`). `Duplicate` opens the builder with `initialDraft`, so no banner is offered at all and the stored draft is overwritten (`:331-335`, `quotation/admin_quotation_list.dart:371-381`).
6. A saved quotation that is reopened is never autosaved, and leaving the builder asks nothing (`:159`, Esc at `:1175-1180`).

### 5. Save

1. The primary button `Save quotation` exists only on the last step's bottom bar (`:3797-3801`); also Ctrl+S and the three-dot menu from any step.
2. What happens (`quotation/quotation_adapter.dart:1401-1441`): gateway action `quotationSave` with `{quotation, theme}` (`:1448-1454`), the server issues the number; then the PDF is built in the browser and sent with gateway action `quotationPdfStore` (`:1530-1535`). Then the autosave slot is cleared and the list row is updated in place (`quotation/admin_quotation_builder.dart:657-658`, `quotation/admin_quotation_list.dart:227-258`).
3. Feedback while busy: the button reads "Saving quotation…", "Rendering PDF…", "Storing in Drive…", with seconds after 2s (`:202-213`).
4. Feedback after: a green box "Saved. Quotation number: MFLY-…" and "PDF: <link>" (`:2713-2746`); on failure a red box "Not saved. <reason>" and, when a number was already issued, `Retry save with the SAME number` (`:2684-2712`). If only the PDF failed: "Saved, but the PDF could not be rendered: … Tap Save PDF to Drive to try again." (`:2733-2738`).
5. Where the agent gets lost: that box is drawn inside the last step's scroll area, after "Payments", "Add a payment", "Review before save", "Proforma theme", "Document language" and "Readiness check" (`:2466-2746`). A save started from another step shows the result nowhere except the page title changing to the number. Nothing says what to do next; the builder stays open.
6. Every save writes status "Draft" and the saver as preparer (`_draft()` passes no status, `:606-621`; default `quotation/quotation_adapter.dart:199`).

Clicks: 1.

### 6. Preview, print, download (language and theme)

1. Language: on the last step, "Document language" with two cards "English" and "Urdu — اردو" and the note "The one language every document renders in — preview, print, download and the stored PDF all use this choice." (`:2624-2656`). This picker is today's Urdu/English gate for quotations. The separate "Print language" dialog (`lib/core/utils/export/print_language.dart:44`) has no caller anywhere in `lib/`; the builder only writes the remembered choice (`:819`, `:866`, `:2649`).
2. Theme: "Proforma theme" with "Premium — 4-page magazine" and "Simple — 1-page dense" (`:2598-2622`). The note talks about "the admin-only backend setting".
3. Both pickers sit below the payments form, on the last step only. An agent who previews from an earlier step (three-dot menu) gets English + Premium without having seen the choice.
4. From the working draft (built in the browser, works before save): last-step bar `Preview PDF` (`:3792-3796`) opens a new tab; "Document" menu (`:3692-3791`) with "Preview PDF", "Print PDF", "Download PDF", "Save PDF to Drive", "Preview voucher", "Print voucher". Download feedback: snackbar "Saved <file> to your downloads." (`lib/core/utils/export/pdf_deliver.dart:54`). Failure: "Could not build the PDF on this device. Try again." (`:908-913`).
5. From the stored PDF (after save): six outlined buttons `Preview PDF`, `Print PDF`, `Download PDF`, `WhatsApp`, `Copy link`, `Email` (`quotation/quotation_pdf_actions.dart:194-223`). The first three all do the same thing: open the stored link in a new tab (`:134-143`).
6. So the last step offers the same document through up to four doors: the bar's `Preview PDF`, the "Document" menu, the three-dot menu and the six buttons, plus a separate `Save PDF to Drive` button (`:2755-2760`).

### 7. Send to the customer

1. In the builder, after save: `WhatsApp` opens `https://wa.me/<number>?text=…` using the WhatsApp number from step 1 (leading 0 becomes 92) (`quotation/quotation_pdf_actions.dart:64-70`, `:145-147`). The message is fixed: "Assalam-o-Alaikum <name>, your Quotation <number> from MavensFLY Travel & Tours is ready: <link>" (`:49-58`). It is a link to the stored PDF, not the file. If no PDF is stored the six buttons are grey with "PDF not stored yet — save the PDF to Drive first" (`:121-122`, `:226-233`).
2. `Email` opens the staff member's own mail program with subject "Quotation <number> — MavensFLY Travel & Tours" (`:157-163`). `Copy link` > snackbar "PDF link copied" (`:149-155`).
3. From the list row: chat icon "Share on WhatsApp" (`quotation/admin_quotation_list.dart:867-873`) and overflow "Email" (`:895-901`). The row has no phone or email, so WhatsApp opens its contact chooser and the mail has no recipient.
4. Nothing records that the quotation was sent. The agent goes to "Change status" (same step, further down), picks "Sent", presses `Update status` (`:2809-2837`). The list tile "Sent to customer — waiting for reply" (`quotation/admin_quotation_list.dart:651-657`) counts only quotations where someone did that.
5. The message cannot be edited before WhatsApp opens, and the console's own "WhatsApp Templates" section plays no part.

Clicks: 1 to send + 3 to mark Sent.

### 8. Follow-up, validity and expiry

1. The builder shows a fixed sentence, "Valid until: 3 days from the save date" (`:1479`). No date is shown on the list: there is no valid-until column (`quotation/admin_quotation_list.dart:523-612`), and the code says the fourth tile could not be "Expiring in 7 days" because the row does not carry the date (`:623-626`); it is "Follow-up needed" instead.
2. The server moves Sent and Follow-up quotations past their date to "Expired" by itself (`functions/quotation-native.js:1562-1607`; model note `quotation/admin_quotation_models.dart:63-64`). The agent gets no warning before and no notice after; the row's pill simply turns to "Expired".
3. To revive an expired quotation the agent can change status by hand (step 9 below) or use `Duplicate`.
4. There is no follow-up date or reminder on a quotation. Follow-up reminders exist only on leads (`admin_leads.dart:1178-1199`).

### 9. The customer accepts: quotation becomes a booking

There is no customer-facing accept. The agent does it.

1. If the builder was closed: list > `Open / Edit` on the row (`quotation/admin_quotation_list.dart:847-857`). The list passes only number, status, customer and preparer (`:289-305`); the builder loads the rest (`quotation/admin_quotation_builder.dart:415-466`) under a thin progress bar, and warns if it cannot.
2. Click the last step on the rail, scroll to the bottom: "Change status", note "A confirmed status creates the booking (MFLY-BKG-…). Save the quotation first — a status needs its MFLY number." (`:2809-2813`). "New status" dropdown lists all nine: Draft, Sent, Follow-up, Confirmed, Partially Paid, Fully Paid, Paid Closed, Cancelled, Expired (`quotation/admin_quotation_models.dart:65-74`). `Update status` (`:2831-2837`).
3. What happens: gateway action `quotationStatus` with `{quotationNo, status}` (`quotation/quotation_adapter.dart:1628-1640`). For Confirmed, Partially Paid, Fully Paid or Paid Closed the server creates the booking in `quotationBookings` (`functions/quotation-native.js:1310`).
4. Feedback: "Status updated to Confirmed." and "Booking created: MFLY-BKG-…" as plain text (`:2850-2859`), or "Status saved, but the booking could not be created: …" (`:2860-2865`).
5. No confirmation before a booking is created. The booking number is not a link and nothing offers the next step (voucher, invoice).
6. The booking appears under Quotations > tab "BOOKINGS & VOUCHERS" > "CONFIRMED BOOKINGS" (`quotation/admin_quotation_bookings.dart:154`), fetched with gateway action `quotationBookings` (`quotation/quotation_adapter.dart:1340`). Columns "Booking No", "Quotation", "Customer", "Type", "Pax", "Take-off", "Return", "Status" (`:369-415`). Row actions `Open quotation`, `Issue voucher` (`:338-362`).
7. It does NOT appear in the sidebar's "Booking CRM". That board reads a different collection, `confirmedBookings` (`booking_repo.dart:58`, `booking_providers.dart:49`), with numbers `MF-BKG-…` minted in the browser (`booking_quick_add.dart:620`). Bookings get there only by `Add booking` (`admin_booking_crm.dart:324-328`) or a lead's `Convert to booking` (`admin_leads.dart:1645-1661`). The "Add booking" form has no quotation field: "Customer name *", "WhatsApp number", "Email", "Department that works it", "What was booked *", dates, "Supplier", reference, "Selling price (PKR) *", "Notes" (`booking_quick_add.dart:246-362`). The model has a `quotationNumber` and the booking pop-up would show a "Quotation" row (`booking_detail.dart:455-456`), but the only writer copies it from a prefill no caller fills (`booking_quick_add.dart:58`, `:631`).
8. Result: for operations to chase the trip (tasks, deadlines, documents, per-service vouchers, refund on cancel) the agent retypes the customer, the service, the dates and the price into the Booking CRM. Nothing prevents the two records disagreeing.

Clicks: 5 (`Open / Edit`, last step, dropdown, "Confirmed", `Update status`).

### 10. Vouchers

Route A, from the quotation booking (price-free travel voucher, number `MFLY-VCH-…`):

1. Tab "BOOKINGS & VOUCHERS" > row `Issue voucher` (`quotation/admin_quotation_bookings.dart:351-354`) switches to tab "VOUCHERS" with the quotation number filled (`:165-168`).
2. The VOUCHERS tab: "Pick a confirmed quotation" with a search box "Search number or customer…" and a list of confirmed quotations and bookings (the voucher picker, `:723-821`); "Quotation number" box (hint "MFLY-UMR-2026-0001"); "Voucher scope" cards FULL, HOTEL, TRANSPORT, ZIYARAT, VISA, FLIGHT, TOUR (`:587-600`, `quotation/admin_quotation_models.dart:131-138`); a note "Vouchers are price-free with an APPROVED stamp. Any amount in the voucher view-model is refused before a MFLY-VCH-YYYY-NNNN number is issued." (`:617-619`).
3. `Issue voucher` (`:627-631`) > gateway action `quotationVoucher` with `{quotationNo, scope}` (`quotation/quotation_adapter.dart:1608-1611`). No confirmation; each press issues a new number.
4. Feedback: "Voucher issued: MFLY-VCH-…" and the six PDF buttons (`:638-661`); the voucher is also listed under "Issued this session" (`:663-713`).
5. Where the agent is stuck: the native server answers `{quotationNo, voucherNo, scope}` with no PDF link (`functions/quotation-native.js:1474`). So all six buttons are grey with "PDF not stored yet — save the PDF to Drive first". The only screen that renders a voucher PDF is the builder's "Preview voucher" / "Print voucher", which passes an empty number (`quotation/admin_quotation_builder.dart:883`) and therefore prints the "PREVIEW — NOT ISSUED" band (`quotation/document/document_strings.dart:114`). The agent holds a real voucher number and no document to give the traveller.
6. "Issued this session" is emptied when the agent leaves the tab; the page itself says a history view "needs a read action that does not exist yet" (`:668-672`).
7. The builder cannot issue a voucher at all; it can only preview one.

Route B, from the Booking CRM (one voucher per service):

1. Booking CRM > row > booking pop-up > "SERVICES" > button `Voucher` on a service, or the voucher number if one exists (`booking_detail.dart:378-384`, `:611-617`).
2. `POST /admin/booking-voucher/{booking}/{service}` (`lib/data/admin_api.dart:140-144`). The link is opened in a new tab and a snackbar says "Voucher <number> for <booking> · <service>" (`voucher_action.dart:38-41`). If the booking is not ready, a dialog "<subject> is not ready for a voucher" lists what is missing (`:42-67`). Other failures print the raw exception text (`:69-70`).
3. This route does give a document, but only for bookings that live in the Booking CRM (see step 9.7).

Clicks, route A: 5 (back, tab, `Issue voucher`, `Issue voucher`, a PDF button if one were live).

### 11. Payment is taken and recorded

There are three places, and they do not talk to each other.

Place 1, inside the quotation (builder, last step):
1. "Payments" list, then "Add a payment": "Payment date", "Method" (Bank transfer, Cash at office, Other), "Reference", "Amount (PKR)" > `Add payment` (`quotation/admin_quotation_builder.dart:2472-2566`). Error text: "Enter an amount more than 0, in PKR." (`:2446`). Totals "Total Received (PKR)", "Remaining Balance (PKR)" (`:2515-2521`).
2. The row is only in the browser until `Save quotation` is pressed; it travels inside the quotation (`quotation/quotation_adapter.dart:351-360`). Nothing says "not saved yet".
3. For a quotation that already has a number, `Save quotation` sends no number (`_save()` is called without one, `:1233`, `:3798`; the adapter sends `quotationNo` only on the retry path, `quotation/quotation_adapter.dart:1448-1453`; the server issues a new number when none is sent, `functions/quotation-native.js:1084-1086`). So recording a later payment this way creates a second quotation.
4. These payments create no invoice, no receipt and no ledger entry: `functions/quotation-native.js` never mentions `invoices` or `finTxns`. The status "Partially Paid" / "Fully Paid" is a separate hand-set dropdown.

Place 2, Invoices & Receipts (the only route that reaches the books):
1. Sidebar "Invoices & Receipts" (needs `invoices.view`, `admin_dashboard.dart:148-150`) > `New Invoice` (`admin_invoices.dart:181-184`), or from a lead `Create invoice` (`admin_leads.dart:1217-1233`, prefilled name, phone, department, one item), or from a Booking CRM booking `Raise invoice` (`booking_detail.dart:291-303`, prefilled name, phone, department, the service names).
2. Editor (`admin_invoices.dart:851-1246`): customer name, "Phone / WhatsApp", "Department", "Service / category", "LINE ITEMS" ("Item n description", "Qty", "Price PKR", `Add line`), "Discount %", "Discount PKR", "Margin / charges", "Tax / fees", "Paid amount (advance)", "Notes (shown on the PDF)", "Terms & conditions (blank = company default)". Nothing comes from a quotation: every line and price is typed again.
3. `Save invoice` (`:1240`) > Firestore `invoices`, then ledger entries (sale, tax, advance) (`admin_providers.dart:1284-1314`, `:1467`, `:1506`, `:1562`). Feedback: green snackbar "Invoice <no> saved and posted to the ledger." or a red 10-second "Invoice <no> SAVED, but NOT posted to the ledger. <reason>" (`:1216-1227`). For a sales agent outside Accounts the second one is the normal case: "Your account can raise invoices but cannot post to the ledger — only the Accounts department can. The invoice is saved; ask Accounts to post it." (`admin_providers.dart:1318-1323`). Pressing `Save invoice` with no name or no line does nothing and says nothing (`admin_invoices.dart:1170-1172`).
4. Taking the payment: open the invoice row > pop-up "Invoice" > `Mark paid › receipt` (`:697-730`) > dialog "Payment received via" with "Bank Transfer", "Cash", "Card" (`:828-846`) > a receipt entry is posted, a receipt document `RCP…` is created, the invoice becomes paid (`admin_providers.dart:1748-1858`), the pop-up closes and the receipt PDF opens (`:726-728`). It always takes the whole balance; a part-payment means `Edit` and changing "Paid amount (advance)".
5. Sending the invoice or receipt: only "Print / download PDF" and "Export this document to Excel" icon buttons (`:657-681`). No WhatsApp, no email, no language choice.
6. Raised from a Booking CRM booking, the invoice is not tied to it: the editor receives no booking number (`booking_detail.dart:292-301`) and no code in `lib/` writes `invoiceNumber` on a booking (only the model's own read/write, `lib/data/models/booking_crm.dart:946`, `:980`). The booking's "MONEY" panel therefore keeps showing "No invoice raised yet. The figures below are the operator's estimate from the services." and keeps offering `Raise invoice` (`booking_detail.dart:270-303`).

Place 3, the lead: a button that flips between `Payment pending` and `Payment received` (`admin_leads.dart:1284-1304`). It is a label only.

Accounting side (Accounts department only, `admin_dashboard.dart:111-113`): sidebar "Vouchers" is the ledger register, `New Voucher` with types "Sale Invoice", "Customer Receipt", "Vendor Bill", "Vendor Payment", "Expense", "Transfer", "Journal" (`admin_finance.dart:484-522`, `lib/data/models/finance_models.dart:218-225`), and a per-row "Download voucher PDF" (`widgets/voucher_pdf_button.dart:36`). A sales agent never sees it.

Clicks, invoice route: 6 (sidebar, `New Invoice`, `Save invoice`, open row, `Mark paid › receipt`, method).

### 12. Close the loop on the lead

Sidebar "Leads & CRM" > find the row > open > "Status: Won" (the pop-up closes). `Convert to booking` does this by itself (`admin_leads.dart:1656-1658`); the quotation route does not. Clicks: 4.

### Also: edit, duplicate, cancel

- **Edit.** `Open / Edit` (`quotation/admin_quotation_list.dart:850`) or a click on the row. Loads the saved record. Changing anything and pressing `Save quotation` creates a new number (step 11, place 1, point 3) although the warnings on the page say "replace" and "save over" (`quotation/admin_quotation_builder.dart:533-537`, `:453-455`). No autosave and no "leave without saving?" for a saved quotation. "Document title", "Remarks", the agent fields and the Urdu choice are kept only in the browser draft, not in the saved record (`quotation/quotation_draft_store.dart:21-25`).
- **Duplicate.** Copy icon "Duplicate" on the row (`quotation/admin_quotation_list.dart:874-878`): loads the quotation, clears number, status and payments, opens the builder (`:333-381`). No message that this is a copy except the title "New quotation — <type>". It silently replaces any stored autosave draft. Older records answer "<no> was saved in the Sheets system — its lines cannot be duplicated here yet." (`:343-345`).
- **Cancel a quotation.** Same "Change status" dropdown > "Cancelled" > `Update status`. No confirmation, no reason asked. The server updates the linked quotation booking (`functions/quotation-native.js:491`, `:1248`).
- **Cancel a Booking CRM booking.** Booking pop-up footer `Cancel booking` (red text, `booking_detail.dart:120-126`) > "Cancel this booking?" with "Reason", "Supplier penalty (PKR)", "Refund owed to the customer (PKR)" > `Keep it` / `Cancel booking` (`:485-541`). No success or failure message (`repo.cancel` is awaited bare, `:536-541`).
- **Cancel an invoice.** Invoice pop-up `Cancel invoice` (needs the finance "void" right, `admin_invoices.dart:737-777`) > confirm "Cancel <no>?" explaining the refund posting > "<no> cancelled — refund posted.".
- The three cancels are independent. Cancelling the quotation does not touch the Booking CRM booking or the invoice.

## Click and screen count (happy path, Umrah Full Package)

| Stage | Clicks | Surfaces |
|---|---|---|
| 1 Open the lead | 2 | Leads list, lead pop-up |
| 2 Start quotation | 10 | Quotations list, popup page 1, popup page 2, 2 date pickers |
| 3 Build | 6 + lines | builder, 7 steps |
| 5 Save | 1 | builder last step |
| 7 Send + mark Sent | 4 | WhatsApp tab, "Change status" |
| 9 Accept (reopen) | 5 | list, builder last step |
| 10 Voucher (route A) | 5 | BOOKINGS tab, VOUCHERS tab |
| 11 Invoice + paid | 6 | Invoices list, editor, invoice pop-up, method dialog, receipt PDF tab |
| 12 Lead to Won | 4 | Leads list, lead pop-up |
| **Total** | **43 + lines** | **4 sidebar sections, 16 surfaces** |

Adding the booking to the Booking CRM by hand (so operations can work it) adds 3 more clicks and one more full form.

## What is typed more than once

| Fact | Lead | Quotation popup | Builder step 1 | Booking CRM "Add booking" | Invoice editor |
|---|---|---|---|---|---|
| Customer name | has it | typed | shown again, editable | typed (prefilled only from a lead) | typed (prefilled from lead or booking) |
| Phone / WhatsApp | has it | typed | "Phone" and "WhatsApp" | typed | typed |
| Email, city | has it | email typed | email, city typed | email typed | email typed |
| Service wanted | free text | card picked | chip again | "What was booked *" | "Service / category" + line text |
| Travel dates | in message | picked | shown again | picked again | - |
| Price | "DEAL VALUE (PKR)" by hand | - | built from lines | "Selling price (PKR) *" typed | "Price PKR" per line typed |
| Payment received | toggle | - | "Add a payment" | read from invoice (never linked) | "Paid amount (advance)" / Mark paid |

## Friction, ranked

### Blocker

- **F1 Re-saving a saved quotation creates a new number.** `Open / Edit` > any change > `Save quotation` sends no number (`quotation/admin_quotation_builder.dart:629-641`, `:1233`; `quotation/quotation_adapter.dart:1448-1453`; `functions/quotation-native.js:1084-1086`). It is also the only way to store a payment added after the first save. Touches the numbering constraint: the format is untouched, but whether a re-save should update or issue is an owner decision, not a restyle.
- **F2 Two booking registers.** Quotation booking `MFLY-BKG-…` in `quotationBookings`; Booking CRM `MF-BKG-…` in `confirmedBookings`. No hand-off in either direction (`functions/quotation-native.js:1310`, `booking_repo.dart:58`, `booking_quick_add.dart:631`). An agent who confirms a quotation has to know to add the same booking again in another section, and retype it.
- **F3 An issued quotation voucher has no PDF.** Number issued, six grey buttons, a hint that does not apply, and the only renderer prints "PREVIEW — NOT ISSUED" (`functions/quotation-native.js:1474`, `quotation/admin_quotation_bookings.dart:654-659`, `quotation/admin_quotation_builder.dart:883`). Each further press of `Issue voucher` allocates another number.
- **F4 Builder payments are a dead end.** They look like the place to record money ("Add each payment as it arrives", `quotation/admin_quotation_builder.dart:2473-2475`) but reach no invoice, receipt or ledger, and are lost unless the quotation is saved again (F1).
- **F5 No lead > quotation hand-off.** The most common first step of the whole flow has no button; 6 facts are retyped (`admin_leads.dart:1131-1326`, `quotation/quotation_new_flow.dart:316-379`).
- **F6 The "after save" stage is buried.** Save result, PDF buttons, send buttons, status change and booking creation all sit at the bottom of the last step, under ten blocks, and only there (`quotation/admin_quotation_builder.dart:2466-2869`). From any other step a save shows no result.

### Major

- **F7 Sending does not mark the quotation Sent**, and nothing reminds the agent (`quotation/quotation_pdf_actions.dart:145-147`, `quotation/admin_quotation_builder.dart:2809-2837`). The "Sent to customer" tile under-counts.
- **F8 A confirmed status creates a booking with no confirmation and no next step** (`:2831-2859`). The booking number is plain text.
- **F9 "Raise invoice" from a booking is not linked back**; MONEY stays on "No invoice raised yet" and a second invoice is one click away (`booking_detail.dart:270-303`).
- **F10 Invoice is retyped from scratch** after a full quotation exists; no route from a quotation or quotation booking to an invoice at all.
- **F11 Sales staff saving an invoice get a red 10-second message as the normal outcome** ("SAVED, but NOT posted to the ledger…", `admin_invoices.dart:1216-1227`, `admin_providers.dart:1318-1323`). It reads as a failure.
- **F12 Same word, different things.** "Booking": the quotation tab "CONFIRMED BOOKINGS", the sidebar "Booking CRM", the lead type pill "booking" (`admin_leads.dart:1086`). "Voucher": the price-free travel voucher (`MFLY-VCH`), the Booking CRM per-service voucher, and the accounting "Vouchers" register with `New Voucher` (`admin_finance.dart:514-517`).
- **F13 Expiry is invisible.** No valid-until date on the list or the builder (a fixed sentence only, `quotation/admin_quotation_builder.dart:1479`), no warning before the server expires a quotation.
- **F14 The lead pop-up closes after every small change** (`admin_leads.dart:1160`, `:1175`, `:1280`, `:1302`, `:1323`) and has ten equal-weight actions with no primary one.
- **F15 Row WhatsApp and Email on the list have no recipient** (`quotation/admin_quotation_list.dart:867-873`, `:895-901`).
- **F16 Language and theme are chosen after the payments form on the last step**, yet preview, print and download are reachable from every step (`:2598-2656`, `:1260-1303`).
- **F17 One autosave slot**: a new quotation or a Duplicate silently overwrites the unfinished one (`quotation/quotation_draft_store.dart:68-69`, `quotation/admin_quotation_builder.dart:174`, `:331-335`); `Discard draft` and `Discard` ask nothing.
- **F18 Step 1 asks again what the popup just asked** (type, client type, name, WhatsApp, email, travellers, dates, notes shown as "Remarks") (`quotation/admin_quotation_builder.dart:1353-1486`).
- **F19 No message to the customer can be edited or templated**; the fixed text carries no amount and no validity (`quotation/quotation_pdf_actions.dart:49-58`).
- **F20 Cancel has three unrelated forms** (quotation dropdown without confirm, booking dialog without feedback, invoice dialog with both).
- **F21 Invoice and receipt cannot be sent from the console** (print and Excel only, `admin_invoices.dart:657-681`).

### Minor

- **F22** `Create draft & open builder` is grey with no reason shown, and says "Create draft" though nothing is created yet (`quotation/quotation_new_flow.dart:102-104`, `:417-421`).
- **F23** Closing the popup on page 2 loses what was typed, no question (`:32-35`, `:169-173`).
- **F24** `Preview PDF`, `Print PDF`, `Download PDF` for a stored PDF are three names for one action (`quotation/quotation_pdf_actions.dart:134-143`).
- **F25** `Save invoice` with no name or no line does nothing silently (`admin_invoices.dart:1170-1172`).
- **F26** `Mark paid › receipt` cannot take a part-payment (`admin_providers.dart:1766`, `:1826`).
- **F27** Lead KPI tiles are not tappable while quotation tiles are (`admin_leads.dart:647-679` against `quotation/admin_quotation_list.dart:644-675`).
- **F28** System wording in the path: "Issued on save by the web app", "ADMIN view / STAFF view", "masters", "ROE", "Pax", "view-model", "Proforma", "Sheets system" (`quotation/admin_quotation_builder.dart:1371`, `:2178-2179`, `quotation/admin_quotation_list.dart:402-403`, `:466-469`, `quotation/admin_quotation_bookings.dart:617-619`).
- **F29** Voucher failure outside the "not ready" case prints the raw exception (`voucher_action.dart:69-70`).
- **F30** Phone width: the quotation row's action group is a fixed 520px box inside a 560px slot (`quotation/admin_quotation_list.dart:511`, `:839-840`); lead, booking and invoice are pop-ups of 600, 760 and 560px (`admin_leads.dart:1090`, `booking_detail.dart:89`, `admin_invoices.dart:588`). The whole flow at 390px depends on sideways scrolling and stacked pop-ups.

## Hand-offs: exists or not

| From > to | Today | Evidence |
|---|---|---|
| Lead > new quotation | NO | no reference to the quotation module in `admin_leads.dart` |
| Lead > Booking CRM booking | YES, prefilled, opens the booking, lead set to Won | `admin_leads.dart:1614-1662` |
| Lead > invoice | YES, prefilled; invoice not tied back to the lead | `admin_leads.dart:1217-1233` |
| Lead > call / WhatsApp the customer | NO | no link code in the file |
| Quotation > its lead / lead status "Quoted" | NO | no lead field on the quotation header or payload |
| Quotation start > pick an existing customer | NO | free text only, `quotation/quotation_new_flow.dart:316` |
| Popup > builder | YES | `quotation/admin_quotation_list.dart:274-287` |
| Unfinished draft > resume | YES ("Continue building", "Restore draft") | `:764-767`, builder `:1125-1133` |
| Saved quotation > send on WhatsApp / email / copy link | YES in the builder (with number); row version has no recipient | `quotation/quotation_pdf_actions.dart:194-223` |
| Send > status Sent | NO | status only via `Update status` |
| Quotation > quotation booking | YES by status change; number shown as text | builder `:2850-2859` |
| Quotation > Booking CRM booking | NO | two collections, step 9.7 |
| Quotation booking > its quotation | YES `Open quotation` | `quotation/admin_quotation_bookings.dart:338-341` |
| Quotation booking > issue voucher | YES `Issue voucher`, number carried to the VOUCHERS tab | `:165-168`, `:351-354` |
| Builder > issue voucher | NO (preview and print only) | builder `:1274-1277`, `:3749-3765` |
| Issued voucher > PDF / send | NO document in the native engine | step 10.5 |
| Voucher history | NO (this session only) | `quotation/admin_quotation_bookings.dart:668-672` |
| Quotation > invoice | NO | no call into `admin_invoices.dart` from `quotation/` |
| Quotation payments > receipt / ledger | NO | step 11, place 1 |
| Booking CRM booking > invoice | HALF: editor opens prefilled; never linked back | `booking_detail.dart:291-303` |
| Booking CRM booking > its quotation | NO (field exists, nothing fills it) | `booking_quick_add.dart:631` |
| Booking CRM service > voucher | YES, opens in a new tab | `booking_detail.dart:378-384` |
| Invoice > receipt + ledger | YES `Mark paid › receipt` | `admin_invoices.dart:697-730` |
| Invoice / receipt > send to customer | NO | `:657-681` |
| Invoice > its booking or quotation | NO | no such field on the invoice (`lib/data/models/cms_models.dart:715-741`) |
| Any section > any other section | NO mechanism | `admin_dashboard.dart:517`, `:557`, `:569` |

## Hand-offs the redesign should make one click

1. Lead > "Create quotation": opens the popup with name, WhatsApp, email and notes already filled. UI only (prefill of `QuotationHeader`, which the popup already builds, `quotation/quotation_new_flow.dart:106-123`).
2. After save: one result panel at the top of the builder (number, PDF state) with the next action as the primary button: "Send on WhatsApp".
3. Send > offer "Mark as Sent" in the same breath (one extra `quotationStatus` call the screen already makes).
4. Quotation > "Customer accepted": a confirm dialog that says a booking will be created, then shows the booking number as a link to the booking row.
5. Booking created > "Issue voucher" right there (the VOUCHERS form with the number filled, as the row action does today).
6. Quotation or booking > "Raise invoice" prefilled with customer and one line per quotation block and its total (the editor already accepts prefills, `admin_invoices.dart:851-857`; today only one free-text item).
7. Invoice > "Record payment" as the primary action, and "Send invoice / receipt on WhatsApp".
8. Every record shows its relatives: lead, quotation, booking, voucher, invoice numbers as links. Needs the shell to be able to open a given section and record (today it cannot).
9. One vocabulary: decide one meaning each for "booking" and "voucher" and rename the others in the display text only.

## Hard constraints touched by this flow

- **Numbering.** Quotation `MFLY-<TYPE>-<YEAR>-<NNNN>`, quotation booking `MFLY-BKG-<YEAR>-<NNNN>`, voucher `MFLY-VCH-<YEAR>-<NNNN>` are issued by the server (`functions/quotation-native.js:148-155`); Booking CRM `MF-BKG-…` and invoice / receipt numbers are minted in the browser (`booking_quick_add.dart:620`, `admin_invoices.dart:866`, `admin_providers.dart:1780`). F1 is about when a number is issued, not its format. Do not change either without the owner.
- **Gateway actions used by the flow** (payloads must stay as they are): `quotationSave` `{quotation, theme, quotationNo?}`, `quotationPdfStore` `{quotationNo, theme, pdfBase64, fileName}`, `quotationStatus` `{quotationNo, status}`, `quotationBookings` `{}`, `quotationVoucher` `{quotationNo, scope}`, `quotationMasters` `{kind}` (`quotation/quotation_adapter.dart:819`, `:1340`, `:1454`, `:1530`, `:1608`, `:1630`). Plus `POST /admin/booking-voucher/{number}/{componentId}` (`lib/data/admin_api.dart:140-144`). Status, scope, client type and theme are sent as their display labels or codes, so display wording can change only through a separate display map.
- **Linking records.** Hand-offs 1 to 7 above can be done with prefill and navigation alone. A stored link (lead id on a quotation, quotation number on an invoice, invoice number on a booking) needs a field written somewhere: for Firestore-written records (`confirmedBookings`, `invoices`) the fields partly exist already (`quotationNumber`, `invoiceNumber` on the booking); for the quotation payload it would be a contract change and is out of scope.
- **Voucher money rule.** Vouchers are refused if they carry amounts, in the browser and on the server (`quotation/quotation_adapter.dart:1601-1607`, `quotation/admin_quotation_bookings.dart:525-529`). Keep.
- **Ledger money rule.** Only Invoices & Receipts posts to the books; the Booking CRM reads and never posts (`booking_detail.dart:264-267`). A redesign that adds "Record payment" on a quotation or booking must route through the invoice path, not add a second posting path.
- **PDF themes and language gate.** Premium / Simple and English / Urdu are chosen on the builder's last step and feed preview, print, download and the stored PDF (`quotation/admin_quotation_builder.dart:2598-2656`, `:818-858`). `lib/core/utils/export/print_language.dart` must stay untouched; note it has no caller today. Invoice and receipt PDFs have no language choice.
- **Must-keep items seen working in this flow:** popup-guided creation, autosave + restore, validity rail, list KPI strip, row actions Open / Edit, Download PDF, Print PDF, Share on WhatsApp, Duplicate, and the voucher picker.
- **Build guards.** The row actions and the builder's bottom bar already use `Wrap` / `FittedBox` rather than `Row` + `Spacer` for the toolbar check (`quotation/admin_quotation_builder.dart:3678-3681`). The label `Mark paid › receipt` uses the single chevron, as do the picker rows (`quotation/admin_quotation_bookings.dart:747`). The Urdu label "Urdu — اردو" is the one place the flow shows non-Latin text.

## Files read for this flow

`admin_dashboard.dart` 100-577; `admin_leads.dart` 280-530, 636-700, 830-1001, 1060-1459, 1600-1690; `quotation/quotation_new_flow.dart` all; `quotation/admin_quotation_list.dart` 60-939; `quotation/quotation_pdf_actions.dart` all; `quotation/quotation_draft_store.dart` all; `quotation/admin_quotation_builder.dart` 60-1517, 2171-2200, 2440-2920, 3323-3345, 3600-3833; `quotation/quotation_adapter.dart` 183-222, 290-363, 1205-1641; `quotation/admin_quotation_bookings.dart` 60-822; `quotation/admin_quotation_models.dart` 20-85, 131-141; `widgets/admin_quotation_button.dart` 30-70; `booking_quick_add.dart` 40-135, 560-678 and its labels; `booking_detail.dart` 80-549, 596-626; `voucher_action.dart` all; `admin_booking_crm.dart` labels and 324-328; `admin_invoices.dart` 150-215, 280-330, 568-880, 1120-1246; `admin_providers.dart` 684-710, 1255-1330, 1445-1475, 1730-1859; `admin_finance.dart` 429-622, 2372-2395; `widgets/voucher_pdf_button.dart` all; `lib/data/admin_api.dart` 130-185; `lib/core/utils/export/pdf_deliver.dart` 42-65; `lib/data/models/cms_models.dart` 715-741, 905-918; `lib/data/models/finance_models.dart` 218-233; server side, to see what an action really does: `functions/quotation-native.js` 148-155, 1070-1095, 1310, 1474, 1562-1607. The earlier screen audits G03, G04 and G08 in this folder were used for orientation; every claim above was re-read in the code.

Not read line by line (outside this flow or covered by the screen audits): the builder's line blocks 1510-2170 and 2200-2440 beyond their button labels, `admin_finance.dart` outside the ranges above, `booking_documents_panel.dart`, `booking_costing.dart`, the PDF renderers.
