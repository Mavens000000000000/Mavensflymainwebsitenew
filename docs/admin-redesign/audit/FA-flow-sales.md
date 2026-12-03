# Sales flow, end to end: lead > quotation > PDF > send > booking > voucher > payment

Job FA. Phase 0 (describe today). Read-only on the product. Every statement comes from the code at the cited `path:line`; nothing was run in a browser. Paths are under `lib/features/admin/` unless they start with `lib/`, `functions/` or `server/`. Click counts are worked out from the code and exclude typing.

[added on verification] **Which quotation server answers is not in the repository.** The console calls the same gateway actions either way, but the server picks one of two engines from a setting on the live server: `QUOTATION_ENGINE=native` sends them to the Firestore engine in `functions/quotation-native.js`; unset or anything else sends them to the old Google Sheets engine through `functions/quotation-channel.js` ("Unset or anything else = "sheet" — the Apps Script web app stays the engine until the Phase C cutover", `functions/quotation-native.js:13-18`; `server/app.js:2229-2255`). The setting lives in the server's environment (Coolify), not in this repository, so this study cannot say which engine is live today. Where a step below describes what the server does, it now says which engine the evidence comes from. Every break this study calls a blocker holds on both engines except the missing voucher PDF (F3), which is certain only on the native engine.

## Summary for synthesis

**The flow is not one flow. It is five separate islands, joined by the agent's memory.**
Leads (`admin_leads.dart`), Quotations (`quotation/`), Booking CRM (`admin_booking_crm.dart`), Invoices & Receipts (`admin_invoices.dart`) and the accounting ledger each keep their own copy of the customer, the price and the payment state. The shell cannot move staff from one section to another: the selected section is built with `visible[index].builder()` and is handed nothing (`admin_dashboard.dart:569`); `_go` is called only by the sidebar and the breadcrumb (`:517`, `:557`). So every hand-off is either a pop-up laid over the current section, or "go to the sidebar and find the customer again".

**Key numbers (Umrah Full Package, one customer, lead to paid).**
- At least 43 clicks before any service line or text is entered; 4 sidebar sections; 16 separate surfaces (3 lists, 6 pop-up pages, a 7-step full-screen builder, 2 tabs, 2 date pickers, 1 new browser tab for WhatsApp and 1 downloaded receipt file) (corrected on verification: was "2 new browser tabs"; the receipt PDF is downloaded, not opened in a tab: `printInvoicePdf` ends in `deliverPdf` (`lib/core/utils/export/invoice_pdf.dart:314`), which downloads and says "Saved <file> to your downloads." (`lib/core/utils/export/pdf_deliver.dart:42-54`)).
- Customer name and phone are typed up to 3 times (quotation popup, invoice, and Booking CRM if a booking is added by hand). The price is typed up to 3 times (quotation lines, invoice "Price PKR", Booking CRM "Selling price (PKR) *"). Travel dates twice.
- Payment state lives in 5 unconnected places: lead button "Payment pending", quotation status "Partially Paid / Fully Paid", the builder's "Payments" list, the invoice status, the Booking CRM "Payment" filter.
- "Booking" means 2 different registers and "Voucher" means 3 different things (see F2, F12).

**Hand-offs that DO NOT exist today.**
1. Lead > new quotation. None. `admin_leads.dart` never references the quotation module.
2. Quotation > the lead it came from (no back-link; lead status "Quoted" is set by hand).
3. Quotation > Booking CRM booking. None. A confirmed quotation makes `MFLY-BKG-…` in the quotation system's own bookings list (corrected on verification: was "in `quotationBookings`"; that Firestore collection is the native engine's, `functions/quotation-native.js:1310`; the Sheets engine keeps the booking in its workbook and the console reads it through the `bookings` call, `functions/quotation-channel.js:666-676`, `:699-700`); the Booking CRM reads `confirmedBookings` (`MF-BKG-…`). Nothing copies one to the other.
4. Quotation or quotation booking > invoice. None. Payments typed in the builder never reach Invoices or the ledger.
5. Sending > status "Sent". None; the agent changes a dropdown afterwards.
6. Booking CRM booking > invoice link. "Raise invoice" opens a prefilled editor but the invoice is never tied to the booking, so MONEY keeps saying "No invoice raised yet".
7. Issued quotation voucher > its PDF. The number is issued; no numbered voucher PDF can be opened from the console (native engine).
8. Invoice or receipt > customer (WhatsApp / email). The invoice has print and Excel only.
9. Any existing customer picker when starting a quotation, invoice or booking.

**Hand-offs that exist (keep, restyle).** Lead > Booking CRM booking ("Convert to booking", prefilled, marks the lead Won). Lead > invoice ("Create invoice", prefilled). Quotation booking row > "Open quotation" and > "Issue voucher" (lands on the VOUCHERS tab with the number filled). Invoice > receipt ("Mark paid › receipt", posts to the ledger and downloads the receipt PDF (corrected on verification: was "opens the receipt PDF"; see the key numbers above); [added on verification] it works only for the Accounts department: for a sales agent it fails, see step 11). Voucher picker. Autosave + "Continue where you left off".

**Blockers in the flow (detail in "Friction, ranked").**
- F1 Editing a saved quotation and pressing "Save quotation" creates a second quotation number. This is also the only way to store a payment added later.
- F2 Two booking registers; a confirmed quotation never appears in the Booking CRM, where operations actually work.
- F3 An issued quotation voucher has no document: six grey buttons and a hint about Drive that does not apply (corrected on verification: was stated for every case; it is certain on the native engine only. The Sheets engine passes on a PDF link whenever the Sheets system returns one, `functions/quotation-channel.js:639-641`, and the repository cannot show whether it does).
- F4 Payments recorded in the builder go nowhere near Invoices, receipts or the ledger; the agent cannot tell.
- F5 No lead > quotation hand-off: everything the lead knows is retyped.
- F6 The save result and the whole "after save" stage (send, status, booking) live at the bottom of the last builder step, below six other titled blocks (corrected on verification: was "ten other blocks"; the blocks above the result are "Payments", "Add a payment", "Review before save", "Proforma theme", "Document language" and the "Readiness check" card, `quotation/admin_quotation_builder.dart:2472`, `:2527`, `:2568`, `:2598`, `:2624`, `:2658`, `:3340`).
- [added on verification] F31 For a sales agent outside the Accounts department, "Mark paid › receipt" on an invoice always fails, so the last step of this flow cannot be finished by the person who ran the rest of it (step 11; already owner question BF-22).

**What the redesign should make one click (in order of value).**
"Create quotation" on a lead (prefilled) > after save, one "Send on WhatsApp" that also marks it Sent > "Mark accepted" on the quotation (confirm dialog, creates the booking, shows it) > "Issue voucher" on that booking > "Raise invoice" prefilled from the quotation's lines > "Record payment" on the invoice. Each record should show links to the others (lead, quotation, booking, voucher, invoice). All of this is UI-level: prefill, navigation, and showing numbers the system already returns. Where a link needs a stored field that the save payload does not carry today, that is a backend-contract question for the owner, not a UI change (see "Hard constraints touched").

**Must keep (found working).** Popup-guided start; autosave with restore; step validity rail; staged save progress with seconds; same-number retry; list KPI strip; per-row Open / Edit, Download, Print, WhatsApp, Duplicate; voucher picker; price-free voucher rule; plain-words error messages on save, PDF and status. [added on verification] Keep-list ids: KP-002 popup-guided creation, KP-001 autosave with restore, KP-003 validity indicator, KP-004 server numbering and same-number retry, KP-005 staged save progress, KP-017 list KPI strip, KP-018 per-row actions, KP-057 voucher picker, KP-058 voucher money rule, KP-125 Convert to booking refuses a second booking.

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
2. A walk-in or phone call is typed by hand: `New Lead` (`:349`) > dialog "New Lead" (`:848`) with "Customer name *", "Phone / WhatsApp *", "Email", "City", "Required service (Umrah 15-day, Turkey visa…)", "Department", "Source", "Campaign name (if from ads)", "Notes / requirement details" (`:860-949`) > `Add Lead` (`:995`). Write: `createManualLead` (Firestore). Feedback: snackbar "<name> added to the CRM." (`:992`). A missing name or short phone is reported in a snackbar behind the dialog, not beside the field (`:962-975`). [added on verification] The `New Lead` button is shown only to staff holding `crm.create` (`if (staffCan(me, 'crm.create'))`, `:343`).
3. The agent clicks a row > `LeadDetailDialog` (`:391-394`), a pop-up at most 600px wide (`:1090`): "Phone", "Email", "City", "Service required", "Campaign", "Source", "Google Sheet", "Submitted", "Assigned staff", "Message" (`:1096-1105`), then "WHERE THIS LEAD CAME FROM" and "FORM QUESTIONS & ANSWERS".
4. All actions sit in one unranked wrap of 8 to 10 controls (`:1131-1326`): "Status: <x>" (New, Contacted, Quoted, Won, Lost; `lib/data/models/cms_models.dart:905-910`), "Dept: <x>", `Set follow-up`, `Convert to booking`, `Create invoice`, `Receipt`, `Documents`, "Assign: <email>", `Payment pending` / `Payment received`, `Docs pending` / `Docs received`. Below: "CUSTOMER REQUIREMENTS", "DEAL VALUE (PKR)", "FINAL RESULT", "HISTORY & NOTES" with `Add`.
5. What is missing here: no "Create quotation"; no call or WhatsApp button (the file has no `launchUrl` or `wa.me`); no list of quotations already made for this person.
6. Where the agent gets stuck: choosing a status, department, assignee, or pressing the payment or docs button closes the whole pop-up (`Navigator.pop` at `:1160`, `:1175`, `:1280`, `:1302`, `:1323`). "Mark Contacted and add a note" is open > change > pop-up gone > find the row > open again > type. The department and assignee changes also show no confirmation (`:1174`, `:1279` call the repo without `runGuarded`). [added on verification] The payment and documents buttons are unguarded in the same way (`repo.setLeadFields(...)` at `:1300` and `:1321`, then `Navigator.pop`), so a refused write is silent (screen problem G12-P2, blocker); the status change starts its write and closes before it lands (G12-P3). A successful `Set follow-up` also closes the pop-up (`if (set && context.mounted) Navigator.pop(context);`, `:1198`).
7. "Quoted" is a status the agent must remember to set. Nothing in the quotation module touches a lead.
8. [added on verification] `Convert to booking` needs `bookings.update`; without it the agent gets a red snackbar 'Creating a booking needs the "bookings.update" permission.' after pressing it (`admin_leads.dart:1617-1622`). A lead already converted answers "This lead is already booking <number> — open the Booking CRM to work it." (`:1631-1632`) and offers no way to open it.

Clicks: 2 (sidebar, row).

### 2. The agent starts a quotation (popup-guided flow)

No hand-off from the lead. The agent closes the lead, clicks "Quotations" in the sidebar (`admin_dashboard.dart:479-481`, shown to every user), tab "QUOTATIONS" (`widgets/admin_quotation_button.dart:52`).

1. `New quotation` (filled button, `quotation/admin_quotation_list.dart:439-443`) > `showNewQuotationFlow` (`:275`).
2. Popup page 1, title "New quotation — what are you quoting?" (`quotation/quotation_new_flow.dart:153`), sub-line "Pick the service. The builder will open with only the steps that service needs." Progress strip "1 Choose service", "2 Customer", "3 Build quotation" (`:612-616`). Eight cards (`:202`): "Umrah Full Package", "Hotel", "Umrah Visa", "Transport+Ziyarat", "Tour Package", "Visit Visa", "Air Ticket", "Custom/Other" (`quotation/admin_quotation_models.dart:28-35`), each with a blurb and "<n> steps". Clicking a card moves to page 2 at once (`:206-209`). Footer: `Cancel`, "Tip: click a card to continue", `Continue` (`:218-236`).
3. Popup page 2, title "Who is this quotation for?" (`:154`). Summary bar with `Change` (`:288`). "Client type": "B2C — Direct customer" / "B2B — Travel agent" (`:303-308`). Fields: "Customer name", "WhatsApp number" (hint "03XX-XXXXXXX", helper "Quotation PDF is sent on this number."), "Email (optional)", read-only "Prepared by", "Travellers" (Adults "12+ years", Children "2–11 years", Infants "under 2 years"), "Travel from", "Travel to" (each opens a date picker), "Notes (optional)" (`:316-379`). Green note: "Your draft autosaves as you type. Close anytime — continue from the list, exactly where you left off." (`:396-397`).
4. `Create draft & open builder` (`:420`). It is disabled until a name is typed and at least one traveller is set (`:102-104`); nothing says why it is grey. [added on verification] Travellers start at 2 adults (`int _adults = 2;`, `:87`), so in practice the only thing that keeps it grey is an empty name. Travel dates are optional here but required to save later ("Take-off and return dates", `quotation/document/document_wiring.dart:153-156`).
5. What happens: nothing is written. The dialog returns the choice and the list pushes the builder as a full-screen page (`quotation/admin_quotation_list.dart:260-287`). Despite the button's wording, the "draft" exists only once the builder's first 4-second autosave runs.
6. Re-typing: name, WhatsApp, email, travellers, dates and notes are all on the lead already. There is no search of existing customers or leads.
7. Getting lost: the X, `Cancel`, or a click outside the popup throws away page 2 with no question (plain `showDialog`, `:32-35`). [added on verification] This contradicts the green note on the same page, "Close anytime — continue from the list, exactly where you left off." (`:396-397`): nothing typed in the popup is stored until the builder's first autosave (related screen problem G03-P25).

Clicks: 10 (sidebar, `New quotation`, card, 3 per date picker x 2, `Create draft & open builder`).

### 3. The builder

Full-screen page, title "New quotation — <type>" (`quotation/admin_quotation_builder.dart:1150-1152`). Back is the browser-style arrow of the page's own bar; the console sidebar is hidden.

1. Step rail across the top, one marker per step with a validity state (`:1190-1195`, `quotation/quotation_step_validity.dart`). Steps (`:1308-1341`): "Type & customer", then only the blocks the type needs: "Hotels", "Visas", "Transport & Ziyarat", "Flights / Tours / Other", then "Price summary", "Payments & review". Umrah Full Package and Custom/Other get all 7; Hotel, Umrah Visa, Transport+Ziyarat, Tour Package, Visit Visa and Air Ticket get 4.
2. Step 1 repeats what the popup just asked, plus more: "Quotation type" chips again, "Document title", client type chips again, "Customer name", "Phone", "WhatsApp", "Email", "Nationality", "City", Adults / Children / Infants, "Take-off date", "Return date", "Remarks" (`:1353-1486`). Read-only rows: "Quotation No: Issued on save by the web app", "Status", "Trip days", "Prepared by", "Valid until: 3 days from the save date" (`:1368-1374`, `:1477-1479`).
3. Line steps: `Add hotel line` (`:1524`), `Add transport / ziyarat line` (`:1969`), `Add service from catalog` (`:2159`) and the visa block; each line has a rate picker fed by the rate lists, with hand-typing if the lists fail ("Could not load the rate masters. You can still type each line by hand.", `:403`). [added on verification] On the Sheets engine the rate lists are not served at all and the pickers show sample rows labelled SAMPLE ("sheet mode answers unsupported" and falls back to "mock rows, labelled SAMPLE", `quotation/quotation_adapter.dart:868-872`); only the native engine answers real rates.
4. Bottom bar on every step: `Back`, `Next` (`:3677`, `:3803-3812`). Under it, in amber, "To save, still needed: <list>." (`:596-603`, `:3821-3828`). The list comes from five checks: "Customer name", "Adults/Children/Infants pax", "Take-off and return dates", "At least one priced line", and an agent check for B2B (`quotation/document/document_wiring.dart:151-166`).
5. Shortcuts: Ctrl+S save, Ctrl+Enter next or save, Ctrl+P print, Esc back one step or leave the builder from step 1 (`:1163-1181`).
6. Three-dot menu "Quotation actions" in the bar: "Save quotation", "Preview PDF", "Print PDF", "Download PDF", "Preview voucher", "Print voucher" (`:1260-1303`).

Clicks: 6 x `Next` for a 7-step type, plus the lines.

### 4. Autosave and draft restore

1. Only quotations with no number autosave (`:159`). Every 4 seconds the draft is written to the browser's storage if it changed (`:161-183`), under one key per staff name (`quotation/quotation_draft_store.dart:68-69`). One slot, one browser.
2. Feedback: green chip in the bar, "Autosave on" then "Autosaved HH:MM" (`:1054-1060`).
3. Restore, path A: back on the list a card appears, "Continue where you left off", "<type> · <customer> · <n> travellers", a progress bar, "Step x of y — <step> · nn% complete", "Autosaved 2 minutes ago", `Continue building`, `Discard draft` (`quotation/admin_quotation_list.dart:683-779`). `Discard draft` deletes at once, no question (`:325-328`).
4. Restore, path B: starting a new quotation while a draft is stored shows a banner in the builder: "You have an autosaved draft for <customer> (<type>, saved <age>). Restore it, or discard it and start fresh." with `Discard` and `Restore draft` (`quotation/admin_quotation_builder.dart:1090-1136`).
5. Where it goes wrong: the new quotation's own autosave overwrites the single slot within 4 seconds, so `Restore draft` only works while the banner is still there (same slot, `:174`) (corrected on verification: was "and the agent has not been typing for long". `Restore draft` applies the copy read when the builder opened, kept in memory (`_restoreOffer = _draftStore.load(...)`, `:342`; `_applyDraft(offer.draft)`, `:1126-1131`), so it works for as long as the banner shows, however long the agent has typed, and replaces what was typed. What is lost is the stored copy: once the new quotation has autosaved, leaving the builder without pressing `Restore draft` loses the old draft for good). `Duplicate` opens the builder with `initialDraft`, so no banner is offered at all and the stored draft is overwritten (`:331-335`, `quotation/admin_quotation_list.dart:371-381`).
6. A saved quotation that is reopened is never autosaved, and leaving the builder asks nothing (`:159`, Esc at `:1175-1180`).

### 5. Save

1. The primary button `Save quotation` exists only on the last step's bottom bar (`:3797-3801`); also Ctrl+S and the three-dot menu from any step.
2. What happens (`quotation/quotation_adapter.dart:1401-1441`): gateway action `quotationSave` with `{quotation, theme}` (`:1448-1454`), the server issues the number; then the PDF is built in the browser and sent with gateway action `quotationPdfStore` (`:1530-1535`). Then the autosave slot is cleared and the list row is updated in place (`quotation/admin_quotation_builder.dart:657-658`, `quotation/admin_quotation_list.dart:227-258`).
3. Feedback while busy: the button reads "Saving quotation…", "Rendering PDF…", "Storing in Drive…", with seconds after 2s (`:202-213`).
4. Feedback after: a green box "Saved. Quotation number: MFLY-…" and "PDF: <link>" (`:2713-2746`); on failure a red box "Not saved. <reason>" and, when a number was already issued, `Retry save with the SAME number` (`:2684-2712`). If only the PDF failed: "Saved, but the PDF could not be rendered: … Tap Save PDF to Drive to try again." (`:2733-2738`).
5. Where the agent gets lost: that box is drawn inside the last step's scroll area, after "Payments", "Add a payment", "Review before save", "Proforma theme", "Document language" and "Readiness check" (`:2466-2746`). A save started from another step shows the result nowhere except the page title changing to the number. Nothing says what to do next; the builder stays open. [added on verification] `Save quotation` stays enabled after a successful save (`onPressed: (ready && !saving) ? onSave : null`, `:3798`), and the payload never carries the number (`toJson` has no `quotationNo`, `quotation/quotation_adapter.dart:254-362`), so pressing it a second time in the same sitting issues a second number too (F1).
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
4. Nothing records that the quotation was sent. The agent goes to "Change status" (same step, further down), picks "Sent", presses `Update status` (`:2809-2837`). The list tile "Sent to customer — waiting for reply" (`quotation/admin_quotation_list.dart:651-657`) counts only quotations where someone did that. [added on verification] It counts Sent plus Follow-up (`:631-635`) but a click filters to Sent only (`:656`), so the number can be larger than the rows it opens (screen problem G04-P7).
5. The message cannot be edited before WhatsApp opens, and the console's own "WhatsApp Templates" section plays no part.

Clicks: 1 to send + 3 to mark Sent.

### 8. Follow-up, validity and expiry

1. The builder shows a fixed sentence, "Valid until: 3 days from the save date" (`:1479`). No date is shown on the list: there is no valid-until column (`quotation/admin_quotation_list.dart:523-612`), and the code says the fourth tile could not be "Expiring in 7 days" because the row does not carry the date (`:623-626`); it is "Follow-up needed" instead. [added on verification] On the native engine the validity period is a setting (`validityDays: Number(d.validityDays) > 0 ? Number(d.validityDays) : 3`, read from `settings/quotation`, `functions/quotation-native.js:442-449`), so the builder's fixed "3 days" sentence would be wrong if that setting is changed (owner question BF-07).
2. The server moves Sent and Follow-up quotations past their date to "Expired" by itself (`functions/quotation-native.js:1562-1607`; model note `quotation/admin_quotation_models.dart:63-64`). (corrected on verification: the cited job is the native engine's and does nothing unless the native engine is on, "Ships dark: returns `{ skipped: true }` unless QUOTATION_ENGINE=native", `functions/quotation-native.js:1575-1582`, `server/crons.js:374-383`; on the Sheets engine the same rule is the workbook's own daily job, per the model note and `functions/quotation-native.js:1566-1569`, which this study could not read.) The agent gets no warning before and no notice after; the row's pill simply turns to "Expired".
3. To revive an expired quotation the agent can change status by hand (step 9 below) or use `Duplicate`.
4. There is no follow-up date or reminder on a quotation. Follow-up reminders exist only on leads (`admin_leads.dart:1178-1199`).

### 9. The customer accepts: quotation becomes a booking

There is no customer-facing accept. The agent does it.

1. If the builder was closed: list > `Open / Edit` on the row (`quotation/admin_quotation_list.dart:847-857`). The list passes only number, status, customer and preparer (`:289-305`); the builder loads the rest (`quotation/admin_quotation_builder.dart:415-466`) under a thin progress bar, and warns if it cannot.
2. Click the last step on the rail, scroll to the bottom: "Change status", note "A confirmed status creates the booking (MFLY-BKG-…). Save the quotation first — a status needs its MFLY number." (`:2809-2813`). "New status" dropdown lists all nine: Draft, Sent, Follow-up, Confirmed, Partially Paid, Fully Paid, Paid Closed, Cancelled, Expired (`quotation/admin_quotation_models.dart:65-74`). `Update status` (`:2831-2837`).
3. What happens: gateway action `quotationStatus` with `{quotationNo, status}` (`quotation/quotation_adapter.dart:1628-1640`). For Confirmed, Partially Paid or Fully Paid the server creates the booking (corrected on verification: was "Confirmed, Partially Paid, Fully Paid or Paid Closed ... in `quotationBookings`". "Paid Closed" creates no booking: the server's list is `["Confirmed", "Partially Paid", "Fully Paid", "Closed"]` and "the Dart enum word "Paid Closed" is NOT in this list ... in the live sheet, "Paid Closed" creates no booking" (`functions/quotation-native.js:478-487`, used at `:1264-1269`); yet the builder note says any "confirmed status creates the booking" and the list's "Confirmed — bookings created" tile counts Paid Closed (`isConfirmedFamily`, `quotation/admin_quotation_models.dart:80-84`). The `quotationBookings` collection is the native engine's (`functions/quotation-native.js:1310`); the Sheets engine creates the booking in the workbook, `functions/quotation-channel.js:661-665`).
4. Feedback: "Status updated to Confirmed." and "Booking created: MFLY-BKG-…" as plain text (`:2850-2859`), or "Status saved, but the booking could not be created: …" (`:2860-2865`). [added on verification] On the Sheets engine the booking is made by the workbook and the server only looks its number up; when the look-up comes back empty it returns "Status updated. The booking number was not found in the bookings list yet — check Bookings & Vouchers before issuing anything." (`functions/quotation-channel.js:684-691`), which the builder shows after "Status saved, but the booking could not be created:", so the agent is told the booking failed when it was probably made.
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
5. Where the agent is stuck: the native server answers `{quotationNo, voucherNo, scope}` with no PDF link (`functions/quotation-native.js:1474`). So all six buttons are grey with "PDF not stored yet — save the PDF to Drive first". (corrected on verification: this is certain only on the native engine; on the Sheets engine the server adds `pdfUrl` whenever the Sheets system returns one, `if (pdfUrl) result.pdfUrl = pdfUrl;`, `functions/quotation-channel.js:639-641`, and whether it does cannot be read from this repository.) [added on verification] Even with a link, the voucher's six buttons are given no customer name and no phone or email (`customer: ''`, no `whatsappPhone`, `quotation/admin_quotation_bookings.dart:654-659`), so `WhatsApp` opens the contact chooser and `Email` has no recipient; the message reads "Assalam-o-Alaikum, your Voucher …" with no name. The only screen that renders a voucher PDF is the builder's "Preview voucher" / "Print voucher", which passes an empty number (`quotation/admin_quotation_builder.dart:883`) and therefore prints the "PREVIEW — NOT ISSUED" band (`quotation/document/document_strings.dart:114`). The agent holds a real voucher number and no document to give the traveller.
6. "Issued this session" is emptied when the agent leaves the tab; the page itself says a history view "needs a read action that does not exist yet" (`:668-672`).
7. The builder cannot issue a voucher at all; it can only preview one.

Route B, from the Booking CRM (one voucher per service):

1. Booking CRM > row > booking pop-up > "SERVICES" > button `Voucher` on a service, or the voucher number if one exists (`booking_detail.dart:378-384`, `:611-617`).
2. `POST /admin/booking-voucher/{booking}/{service}` (`lib/data/admin_api.dart:140-144`). The link is opened in a new tab and a snackbar says "Voucher <number> for <booking> · <service>" (`voucher_action.dart:37-40`). If the booking is not ready, a dialog "<subject> is not ready for a voucher" lists what is missing (`:41-69`). Other failures print the raw exception text (`:70-71`). (corrected on verification: was `:38-41`, `:42-67`, `:69-70`; each range was one line off.) [added on verification] Unlike route A, this server call is idempotent: "every press after the first returns the same number and the same link" (`lib/data/admin_api.dart:119-122`).
3. This route does give a document, but only for bookings that live in the Booking CRM (see step 9.7).

Clicks, route A: 5 (back, tab, `Issue voucher`, `Issue voucher`, a PDF button if one were live).

### 11. Payment is taken and recorded

There are three places, and they do not talk to each other.

Place 1, inside the quotation (builder, last step):
1. "Payments" list, then "Add a payment": "Payment date", "Method" (Bank transfer, Cash at office, Other), "Reference", "Amount (PKR)" > `Add payment` (`quotation/admin_quotation_builder.dart:2472-2566`). Error text: "Enter an amount more than 0, in PKR." (`:2446`). Totals "Total Received (PKR)", "Remaining Balance (PKR)" (`:2515-2521`).
2. The row is only in the browser until `Save quotation` is pressed; it travels inside the quotation (`quotation/quotation_adapter.dart:351-360`). Nothing says "not saved yet".
3. For a quotation that already has a number, `Save quotation` sends no number (`_save()` is called without one, `:1233`, `:3798`; the adapter sends `quotationNo` only on the retry path, `quotation/quotation_adapter.dart:1448-1453`; the server issues a new number when none is sent, `functions/quotation-native.js:1084-1086`). So recording a later payment this way creates a second quotation. [added on verification] The Sheets engine does the same: "`next` runs ONLY when the caller does not already hold one" (`let number = String(params.quotationNo || ""); if (!number) { ... call("next", ...)`, `functions/quotation-channel.js:472-483`), so this holds whichever engine is live.
4. These payments create no invoice, no receipt and no ledger entry: `functions/quotation-native.js` never mentions `invoices` or `finTxns` ([added on verification] nor does `functions/quotation-channel.js`; a search of both files for either word finds nothing). The status "Partially Paid" / "Fully Paid" is a separate hand-set dropdown.

Place 2, Invoices & Receipts (the only route that reaches the books):
1. Sidebar "Invoices & Receipts" (needs `invoices.view`, `admin_dashboard.dart:148-150`) > `New Invoice` (`admin_invoices.dart:181-184`), or from a lead `Create invoice` (`admin_leads.dart:1217-1233`, prefilled name, phone, department, one item), or from a Booking CRM booking `Raise invoice` (`booking_detail.dart:291-303`, prefilled name, phone, department, the service names).
2. Editor (`admin_invoices.dart:851-1246`): customer name, "Phone / WhatsApp", "Department", "Service / category", "LINE ITEMS" ("Item n description", "Qty", "Price PKR", `Add line`), "Discount %", "Discount PKR", "Margin / charges", "Tax / fees", "Paid amount (advance)", "Notes (shown on the PDF)", "Terms & conditions (blank = company default)". Nothing comes from a quotation: every line and price is typed again. [added on verification] A price typed the usual way, "85,000", fails `int.tryParse(row.$3.text) ?? 0` and is saved as 0 with no warning (`admin_invoices.dart:1167`; the same for "Paid amount (advance)", `:1174`; screen problem G11-P61, blocker).
3. `Save invoice` (`:1240`) > Firestore `invoices`, then ledger entries (sale, tax, advance) (`admin_providers.dart:1284-1314`, `:1467`, `:1506`, `:1562`). Feedback: green snackbar "Invoice <no> saved and posted to the ledger." or a red 10-second "Invoice <no> SAVED, but NOT posted to the ledger. <reason>" (`:1216-1227`). For a sales agent outside Accounts the second one is the normal case: "Your account can raise invoices but cannot post to the ledger — only the Accounts department can. The invoice is saved; ask Accounts to post it." (`admin_providers.dart:1318-1323`). Pressing `Save invoice` with no name or no line does nothing and says nothing (`admin_invoices.dart:1170-1172`).
4. Taking the payment: open the invoice row > pop-up "Invoice" > `Mark paid › receipt` (`:697-730`) > dialog "Payment received via" with "Bank Transfer", "Cash", "Card" (`:828-846`) > a receipt entry is posted, a receipt document `RCP…` is created, the invoice becomes paid (`admin_providers.dart:1748-1858`), the pop-up closes and the receipt PDF is downloaded (`:726-728`) (corrected on verification: was "the receipt PDF opens"; `printInvoicePdf` ends in `deliverPdf`, which downloads the file and shows "Saved <file> to your downloads.", `lib/core/utils/export/invoice_pdf.dart:314`, `lib/core/utils/export/pdf_deliver.dart:42-54`; no success message of its own). It always takes the whole balance; a part-payment means `Edit` and changing "Paid amount (advance)" (owner question BF-24; screen problem G11-P16).
   [added on verification] **For a sales agent this step fails.** `markInvoicePaid` posts the receipt voucher to the ledger first (`await autoPost(...)`, `admin_providers.dart:1822-1833`), and the repository's rules let only the Accounts department read or write ledger entries (`match /finTxns/{id}` ... `allow read: if isAccounts(); allow create: if isAccounts() ...`, `firestore.rules:736-748`; `isAccounts()` is department `accounts` or Super Admin, `:641-646`). The button is shown to anyone who can open the invoice (`admin_invoices.dart:697-700`, no permission check), and the failure appears as the red "<no> not marked paid — <raw error>" (`:720-723`). Nothing is posted and the invoice stays unpaid, so the agent who ran the whole sale cannot record the payment (owner question BF-22 already says "'Mark paid › receipt', which always fails for them"). The deployed rules may differ from the repository's (BL-baseline.md; not checked here).
5. Sending the invoice or receipt: only "Print / download PDF" and "Export this document to Excel" icon buttons (`:657-681`). No WhatsApp, no email, no language choice. [added on verification] The "Excel" button writes a `.csv` file (`exportSheet('${doc.number}.csv', ...)`, `:666-667`).
6. Raised from a Booking CRM booking, the invoice is not tied to it: the editor receives no booking number (`booking_detail.dart:292-301`) and no code in `lib/` writes `invoiceNumber` on a booking (only the model's own read/write, `lib/data/models/booking_crm.dart:946`, `:980`). The booking's "MONEY" panel therefore keeps showing "No invoice raised yet. The figures below are the operator's estimate from the services." and keeps offering `Raise invoice` (`booking_detail.dart:270-303`).

Place 3, the lead: a button that flips between `Payment pending` and `Payment received` (`admin_leads.dart:1284-1304`). It is a label only.

Accounting side (Accounts department only, `admin_dashboard.dart:111-113`): sidebar "Vouchers" is the ledger register, `New Voucher` with types "Sale Invoice", "Customer Receipt", "Vendor Bill", "Vendor Payment", "Expense", "Transfer", "Journal" (`admin_finance.dart:484-522`, `lib/data/models/finance_models.dart:218-225`), and a per-row "Download voucher PDF" (`widgets/voucher_pdf_button.dart:37`) (corrected on verification: was `:36`, the line above the tooltip). A sales agent never sees it.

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
| 11 Invoice + paid | 6 | Invoices list, editor, invoice pop-up, method dialog, downloaded receipt PDF (corrected on verification: was "receipt PDF tab"; for a sales agent the last two clicks end in an error, step 11) |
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

- **F1 Re-saving a saved quotation creates a new number.** `Open / Edit` > any change > `Save quotation` sends no number (`quotation/admin_quotation_builder.dart:629-641`, `:1233`; `quotation/quotation_adapter.dart:1448-1453`; `functions/quotation-native.js:1084-1086`). It is also the only way to store a payment added after the first save. [added on verification] It also happens on a second press of `Save quotation` in the same sitting (step 5), and on both server engines (`functions/quotation-channel.js:472-483`). Owner question BF-01. Touches the numbering constraint: the format is untouched, but whether a re-save should update or issue is an owner decision, not a restyle.
- **F2 Two booking registers.** Quotation booking `MFLY-BKG-…` in the quotation system (`quotationBookings` on the native engine, the workbook on the Sheets engine; corrected on verification: was "in `quotationBookings`" without the engine); Booking CRM `MF-BKG-…` in `confirmedBookings`. [added on verification] Screen problem G04-P40. No hand-off in either direction (`functions/quotation-native.js:1310`, `booking_repo.dart:58`, `booking_quick_add.dart:631`). An agent who confirms a quotation has to know to add the same booking again in another section, and retype it.
- **F3 An issued quotation voucher has no PDF.** Number issued, six grey buttons, a hint that does not apply, and the only renderer prints "PREVIEW — NOT ISSUED" (`functions/quotation-native.js:1474`, `quotation/admin_quotation_bookings.dart:654-659`, `quotation/admin_quotation_builder.dart:883`). Each further press of `Issue voucher` allocates another number. (corrected on verification: was stated as certain; it is certain on the native engine only, the Sheets engine passes on a link when the Sheets system returns one, `functions/quotation-channel.js:639-641`.) [added on verification] Screen problems G04-P30, G04-P31; owner question BF-08 (a new number on each press).
- **F4 Builder payments are a dead end.** They look like the place to record money ("Add each payment as it arrives", `quotation/admin_quotation_builder.dart:2473-2475`) but reach no invoice, receipt or ledger, and are lost unless the quotation is saved again (F1). [added on verification] Screen problem G03-P37; owner question BF-02.
- **F5 No lead > quotation hand-off.** The most common first step of the whole flow has no button; 6 facts are retyped (`admin_leads.dart:1131-1326`, `quotation/quotation_new_flow.dart:316-379`).
- **F6 The "after save" stage is buried.** Save result, PDF buttons, send buttons, status change and booking creation all sit at the bottom of the last step, under six titled blocks (corrected on verification: was "under ten blocks"; see the summary), and only there (`quotation/admin_quotation_builder.dart:2466-2869`). From any other step a save shows no result.

### Major

- **F7 Sending does not mark the quotation Sent**, and nothing reminds the agent (`quotation/quotation_pdf_actions.dart:145-147`, `quotation/admin_quotation_builder.dart:2809-2837`). The "Sent to customer" tile under-counts.
- **F8 A confirmed status creates a booking with no confirmation and no next step** (`:2831-2859`). The booking number is plain text. [added on verification] Screen problem G03-P8.
- **F9 "Raise invoice" from a booking is not linked back**; MONEY stays on "No invoice raised yet" and a second invoice is one click away (`booking_detail.dart:270-303`). [added on verification] Screen problem G08-P2.
- **F10 Invoice is retyped from scratch** after a full quotation exists; no route from a quotation or quotation booking to an invoice at all.
- **F11 Sales staff saving an invoice get a red 10-second message as the normal outcome** ("SAVED, but NOT posted to the ledger…", `admin_invoices.dart:1216-1227`, `admin_providers.dart:1318-1323`). It reads as a failure. [added on verification] Nothing lists those unposted invoices afterwards, and the same agent's `Mark paid › receipt` fails (F31); owner question BF-22.
- **F12 Same word, different things.** "Booking": the quotation tab "CONFIRMED BOOKINGS", the sidebar "Booking CRM", the lead type pill "booking" (`admin_leads.dart:1086`). "Voucher": the price-free travel voucher (`MFLY-VCH`), the Booking CRM per-service voucher, and the accounting "Vouchers" register with `New Voucher` (`admin_finance.dart:514-517`).
- **F13 Expiry is invisible.** No valid-until date on the list or the builder (a fixed sentence only, `quotation/admin_quotation_builder.dart:1479`), no warning before the server expires a quotation. [added on verification] Owner question BF-07.
- **F14 The lead pop-up closes after every small change** (`admin_leads.dart:1160`, `:1175`, `:1280`, `:1302`, `:1323`) and has ten equal-weight actions with no primary one. [added on verification] Screen problems G12-P2 and G12-P3.
- **F15 Row WhatsApp and Email on the list have no recipient** (`quotation/admin_quotation_list.dart:867-873`, `:895-901`). [added on verification] Screen problem G04-P58; the voucher's buttons have the same gap (step 10.5).
- **F16 Language and theme are chosen after the payments form on the last step**, yet preview, print and download are reachable from every step (`:2598-2656`, `:1260-1303`).
- **F17 One autosave slot**: a new quotation or a Duplicate silently overwrites the unfinished one (`quotation/quotation_draft_store.dart:68-69`, `quotation/admin_quotation_builder.dart:174`, `:331-335`); `Discard draft` and `Discard` ask nothing.
- **F18 Step 1 asks again what the popup just asked** (type, client type, name, WhatsApp, email, travellers, dates, notes shown as "Remarks") (`quotation/admin_quotation_builder.dart:1353-1486`).
- **F19 No message to the customer can be edited or templated**; the fixed text carries no amount and no validity (`quotation/quotation_pdf_actions.dart:49-58`).
- **F20 Cancel has three unrelated forms** (quotation dropdown without confirm, booking dialog without feedback, invoice dialog with both).
- **F21 Invoice and receipt cannot be sent from the console** (print and Excel only, `admin_invoices.dart:657-681`).

### Minor

- **F22** `Create draft & open builder` is grey with no reason shown, and says "Create draft" though nothing is created yet (`quotation/quotation_new_flow.dart:102-104`, `:417-421`).
- **F23** Closing the popup on page 2 loses what was typed, no question (`:32-35`, `:169-173`).
- **F24** `Preview PDF`, `Print PDF`, `Download PDF` for a stored PDF are three names for one action (`quotation/quotation_pdf_actions.dart:134-143`). [added on verification] Screen problem G04-P14.
- **F25** `Save invoice` with no name or no line does nothing silently (`admin_invoices.dart:1170-1172`).
- **F26** `Mark paid › receipt` cannot take a part-payment (`admin_providers.dart:1766`, `:1826`). [added on verification] Screen problem G11-P16; owner question BF-24.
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
| Quotation > quotation booking | YES by status change (Confirmed, Partially Paid, Fully Paid; not Paid Closed, corrected on verification, step 9.3); number shown as text | builder `:2850-2859`; `functions/quotation-native.js:478-487` |
| Quotation > Booking CRM booking | NO | two collections, step 9.7 |
| Quotation booking > its quotation | YES `Open quotation` | `quotation/admin_quotation_bookings.dart:338-341` |
| Quotation booking > issue voucher | YES `Issue voucher`, number carried to the VOUCHERS tab | `:165-168`, `:351-354` |
| Builder > issue voucher | NO (preview and print only) | builder `:1274-1277`, `:3749-3765` |
| Issued voucher > PDF / send | NO document in the native engine (Sheets engine: only if the Sheets system returns a link) | step 10.5 |
| Voucher history | NO (this session only) | `quotation/admin_quotation_bookings.dart:668-672` |
| Quotation > invoice | NO | no call into `admin_invoices.dart` from `quotation/` |
| Quotation payments > receipt / ledger | NO | step 11, place 1 |
| Booking CRM booking > invoice | HALF: editor opens prefilled; never linked back | `booking_detail.dart:291-303` |
| Booking CRM booking > its quotation | NO (field exists, nothing fills it) | `booking_quick_add.dart:631` |
| Booking CRM service > voucher | YES, opens in a new tab | `booking_detail.dart:378-384` |
| Invoice > receipt + ledger | YES `Mark paid › receipt` for the Accounts department; [added on verification] fails for a sales agent | `admin_invoices.dart:697-730`; `admin_providers.dart:1822-1833`; `firestore.rules:743-748` |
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

- **Numbering.** Quotation `MFLY-<TYPE>-<YEAR>-<NNNN>`, quotation booking `MFLY-BKG-<YEAR>-<NNNN>`, voucher `MFLY-VCH-<YEAR>-<NNNN>` are issued by the server (`functions/quotation-native.js:148-155`; [added on verification] on the Sheets engine by the workbook's `next` and `voucher` calls, `functions/quotation-channel.js:480`, `:616`); Booking CRM `MF-BKG-…` and invoice / receipt numbers are minted in the browser (`booking_quick_add.dart:620`, `admin_invoices.dart:866`, `admin_providers.dart:1780`). F1 is about when a number is issued, not its format. Do not change either without the owner.
- **Gateway actions used by the flow** (payloads must stay as they are): `quotationSave` `{quotation, theme, quotationNo?}`, `quotationPdfStore` `{quotationNo, theme, pdfBase64, fileName}`, `quotationStatus` `{quotationNo, status}`, `quotationBookings` `{}`, `quotationVoucher` `{quotationNo, scope}`, `quotationMasters` `{kind}` (`quotation/quotation_adapter.dart:819`, `:1340`, `:1454`, `:1530`, `:1608`, `:1630`). Plus `POST /admin/booking-voucher/{number}/{componentId}` (`lib/data/admin_api.dart:140-144`). Status, scope, client type and theme are sent as their display labels or codes, so display wording can change only through a separate display map.
- **Linking records.** Hand-offs 1 to 7 above can be done with prefill and navigation alone. A stored link (lead id on a quotation, quotation number on an invoice, invoice number on a booking) needs a field written somewhere: for Firestore-written records (`confirmedBookings`, `invoices`) the fields partly exist already (`quotationNumber`, `invoiceNumber` on the booking); for the quotation payload it would be a contract change and is out of scope.
- **Voucher money rule.** Vouchers are refused if they carry amounts, in the browser and on the server (`quotation/quotation_adapter.dart:1601-1607`, `quotation/admin_quotation_bookings.dart:525-529`). Keep. [added on verification] The server side was not cited: the native engine refuses with "Voucher refused — financial wording found in …" before numbering (`functions/quotation-native.js:1400-1419`); the Sheets path passes the workbook's "Voucher refused" through unchanged (`functions/quotation-channel.js:619-623`). The VOUCHERS tab always sends `carriesAmounts: false` (`quotation/admin_quotation_bookings.dart:528`), so the browser check is a guard for other callers.
- **Ledger money rule.** Only Invoices & Receipts posts to the books; the Booking CRM reads and never posts (`booking_detail.dart:264-267`). A redesign that adds "Record payment" on a quotation or booking must route through the invoice path, not add a second posting path.
- **PDF themes and language gate.** Premium / Simple and English / Urdu are chosen on the builder's last step and feed preview, print, download and the stored PDF (`quotation/admin_quotation_builder.dart:2598-2656`, `:818-858`). `lib/core/utils/export/print_language.dart` must stay untouched; note it has no caller today. Invoice and receipt PDFs have no language choice.
- **Must-keep items seen working in this flow:** popup-guided creation, autosave + restore, validity rail, list KPI strip, row actions Open / Edit, Download PDF, Print PDF, Share on WhatsApp, Duplicate, and the voucher picker.
- **Build guards.** The row actions and the builder's bottom bar already use `Wrap` / `FittedBox` rather than `Row` + `Spacer` for the toolbar check (`quotation/admin_quotation_builder.dart:3678-3681`). The label `Mark paid › receipt` uses the single chevron, as do the picker rows (`quotation/admin_quotation_bookings.dart:747`). The Urdu label "Urdu — اردو" is the one place the flow shows non-Latin text.

## Files read for this flow

`admin_dashboard.dart` 100-577; `admin_leads.dart` 280-530, 636-700, 830-1001, 1060-1459, 1600-1690; `quotation/quotation_new_flow.dart` all; `quotation/admin_quotation_list.dart` 60-939; `quotation/quotation_pdf_actions.dart` all; `quotation/quotation_draft_store.dart` all; `quotation/admin_quotation_builder.dart` 60-1517, 2171-2200, 2440-2920, 3323-3345, 3600-3833; `quotation/quotation_adapter.dart` 183-222, 290-363, 1205-1641; `quotation/admin_quotation_bookings.dart` 60-822; `quotation/admin_quotation_models.dart` 20-85, 131-141; `widgets/admin_quotation_button.dart` 30-70; `booking_quick_add.dart` 40-135, 560-678 and its labels; `booking_detail.dart` 80-549, 596-626; `voucher_action.dart` all; `admin_booking_crm.dart` labels and 324-328; `admin_invoices.dart` 150-215, 280-330, 568-880, 1120-1246; `admin_providers.dart` 684-710, 1255-1330, 1445-1475, 1730-1859; `admin_finance.dart` 429-622, 2372-2395; `widgets/voucher_pdf_button.dart` all; `lib/data/admin_api.dart` 130-185; `lib/core/utils/export/pdf_deliver.dart` 42-65; `lib/data/models/cms_models.dart` 715-741, 905-918; `lib/data/models/finance_models.dart` 218-233; server side, to see what an action really does: `functions/quotation-native.js` 148-155, 1070-1095, 1310, 1474, 1562-1607. The earlier screen audits G03, G04 and G08 in this folder were used for orientation; every claim above was re-read in the code.

[added on verification] Also read during verification: `functions/quotation-channel.js` 40-90, 465-500, 605-700 (the Sheets engine); `functions/quotation-native.js` 5-30, 120-135, 440-455, 476-502, 1240-1316, 1400-1480, 1540-1612; `server/app.js` 2215-2262; `server/crons.js` 85-100, 370-385; `quotation/quotation_adapter.dart` 226-285, 862-876, 1395-1460, 1596-1612; `quotation/admin_quotation_builder.dart` 150-215, 300-470, 520-545, 590-735, 810-920, 1040-1200, 3323-3345; `quotation/document/document_wiring.dart` 139-170; `quotation/admin_quotation_bookings.dart` 251-268, 515-535; `admin_invoices.dart` 420-446, 930-1010, 1160-1240; `admin_providers.dart` 1080-1100, 1125-1200, 1255-1335, 1444-1480; `lib/core/utils/export/invoice_pdf.dart` 1-60, 314; `lib/core/utils/export/print_language.dart` 30-50; `booking_repo.dart` 55-60, 260-300; `firestore.rules` 641-647, 736-759 (read only).

Not read line by line (outside this flow or covered by the screen audits): the builder's line blocks 1510-2170 and 2200-2440 beyond their button labels, `admin_finance.dart` outside the ranges above, `booking_documents_panel.dart`, `booking_costing.dart`, the PDF renderers.

## How this study was verified

Re-read on 2026-12-03 by a second auditor working as a skeptic, read-only: every cited file was opened at the cited lines in the working tree; nothing was changed except this study, and nothing was built, run or tested. The code under `lib/`, `functions/` and `server/` differs from the commit the study was written on (`2670a56`) by one comment on `quotation/quotation_new_flow.dart:139` (`git diff --stat 2670a56 HEAD`), so every line number still points at the same text.

- **Claims checked.** About 265 path:line references outside the "Files read" list, and every quoted label, in the summary, the diagram, steps 1 to 12, the click table, the retyping table, the ranked friction list F1 to F30, the hand-off tables and the hard constraints. **Confirmed:** all but the references inside the 9 corrections below. The main conclusions stand: five islands with no hand-off between them, the 43-click count, F1 (a re-save issues a new number, now shown on both server engines), F2, F4, F5 and F6.
- **Corrected: 9 errors, marked in 17 places.** (1) The receipt PDF after "Mark paid › receipt" is downloaded, not opened in a tab (4 places). (2) The quotation booking lives in `quotationBookings` only on the native engine; the Sheets engine keeps it in the workbook (3 places, one shared with 7). (3) The missing voucher PDF (F3) is certain only on the native engine (3 places). (4) The "after save" stage sits under six titled blocks, not ten (2 places). (5) `Restore draft` works from memory for as long as the banner shows; typing time does not matter, the stored copy is what is lost (1). (6) The cited expiry job is the native engine's and does nothing unless that engine is on (1). (7) "Paid Closed" creates no booking (2 places, one shared with 2). (8) `voucher_action.dart` line ranges were one line off (1). (9) `widgets/voucher_pdf_button.dart:36` is `:37` (1).
- **Added: 22 points, marked in 37 places (one is the extra files-read note).** The two server engines and that the live one is set outside the repository; F31, "Mark paid › receipt" always fails for a sales agent (repository rules; BF-22); `New Lead` needs `crm.create`; the lead pop-up's payment and documents writes are unguarded and `Set follow-up` also closes it; travellers default to 2 adults; the popup's "Close anytime" promise is untrue for the popup itself; the Sheets engine shows SAMPLE rates; a second `Save quotation` in the same sitting issues another number; the "Sent to customer" tile counts Sent plus Follow-up but opens Sent only; the validity period is a server setting; on the Sheets engine a made booking can be reported as "could not be created"; the voucher's share buttons have no customer, phone or email; the Booking CRM voucher is idempotent; the Sheets engine also issues a new number when none is sent; neither engine touches invoices or the ledger; an invoice price typed "85,000" saves as 0; the "Excel" export is a `.csv`; `Convert to booking` needs `bookings.update` and an already-converted lead has no link; the server side of the voucher money rule; numbering on the Sheets engine; the keep-list ids; the screen-problem and owner-question ids beside the friction items.
- **Removed: 0.**
- **Ids.** The original study named no screen, problem, BF or KP id. The 30 ids added on verification (14 problems: G03-P8, G03-P25, G03-P37, G04-P7, G04-P14, G04-P30, G04-P31, G04-P40, G04-P58, G08-P2, G11-P16, G11-P61, G12-P2, G12-P3; 6 owner questions: BF-01, BF-02, BF-07, BF-08, BF-22, BF-24; 10 keep items: KP-001, KP-002, KP-003, KP-004, KP-005, KP-017, KP-018, KP-057, KP-058, KP-125) were each looked up in `INDEX.json`, `BF-business-flags.md` and `KP-keep-list.md` and mean what the text says. No U+2192 arrow anywhere in the file.
- **Not done.** Which quotation engine is live, and what the Sheets workbook returns for a voucher, could not be checked from the repository. The deployed database rules were not compared with `firestore.rules`. Nothing was run in a browser.
