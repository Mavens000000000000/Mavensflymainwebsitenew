# Everything else.
F = []
def add(**k): F.append(dict(sec='rest', **k))

add(title="Most PDF buttons do not ask 'Urdu or English?' first",
 src=[69, 91, 70, 52], xwhere=["lib/core/utils/export/print_language.dart:3", "test/quotation_console_phase1_test.dart:613", "docs/admin-redesign/audit/FB-flow-procurement.md:366"],
 today="The language question `showPrintLanguageDialog` (print_language.dart:44) has no caller anywhere in lib/. The file says every PDF action in the console asks Urdu/English first (3-7). The quotation builder instead has its own 'Document language' picker on the last step ('English' / 'Urdu — اردو', admin_quotation_builder.dart:2632) and stores the choice for other screens (819); this is pinned by test/quotation_console_phase1_test.dart:613. Ctrl+P prints from any step without passing that picker. The Procurement Desk's five PDF actions (staff guide, supplier guide, 'Export these N to PDF', internal costing sheet, 'Quotation PDF (customer price only)') build directly (admin_hotel_desk.dart:2267, 2438, 2554, 4972), as does the finance 'Download voucher PDF' (voucher_pdf_button.dart:38).",
 why="The builder's single picker may be an agreed simplification ('one language truth'), or the dialog was never wired. The gate is a hard constraint: the redesign must not change it without the owner.",
 risk="If the owner's order is 'every PDF asks first', most PDF buttons break it today, and a customer who reads Urdu receives English documents.",
 question="Which PDFs must ask 'Urdu or English?' before they are made?",
 opts=["Only customer quotations, through the builder's 'Document language' picker (as today)", "Every customer-facing PDF (quotation, desk quotation, voucher)", "Every PDF in the console, as print_language.dart says"])

add(title="Reopening a quotation forgets that it was in Urdu",
 src=[54],
 today="Reopening a saved quotation rebuilds it without a language (quotation_adapter.dart:1250), so 'Document language' comes back as English; the theme does come back (admin_quotation_builder.dart:438).",
 why="May be accepted ('this overrides it for this quotation only'). Nothing on screen says the choice is not kept.",
 risk="A quotation issued in Urdu is re-stored in English by the next 'Save PDF to Drive' unless the agent re-picks Urdu; the customer receives an English copy.",
 question="Should a quotation remember its language when reopened?",
 opts=["Yes (needs the language stored with the quotation: backend decision)", "No, but warn 'language reset to English' on reopen"])

add(title="The Procurement Desk's customer quotation PDF is a different document from the Quotations module's",
 src=[107], xwhere=["lib/core/utils/export/quotation_pdf.dart:110"],
 today="The desk's 'Quotation PDF (customer price only)' is built by quotation_pdf.dart:110 and downloaded as 'Quotation-{request number}' (admin_hotel_desk.dart:4972). It has no Premium/Simple choice and no language question.",
 why="PDF designs are a hard constraint; this is recorded so the difference is a decision, not a surprise.",
 risk="Customers receive quotations in two different designs depending on which screen the agent used.",
 question="Keep the desk's quotation PDF as a separate design?",
 opts=["Yes, keep both designs as they are", "No: discuss a later change (outside this redesign)"])

add(title="'Remarks' print on the Simple PDF but not on the Premium PDF",
 src=[55],
 today="'Remarks' is printed in the Simple theme's customer block (quotation_pdf_simple.dart:259) and not at all in the Premium theme, while the input boxes describe it as something 'the desk should remember'.",
 why="Either Premium drops a customer-facing field on purpose, or the field is an internal memo that the Simple design shows the customer. PDF designs are a hard constraint: only the on-screen label can change without the owner.",
 risk="An agent writes an internal note ('customer bargained hard, max 5% off') and it appears on the customer's Simple PDF.",
 question="Is 'Remarks' meant for the customer or for the desk?",
 opts=["For the customer (label it 'Printed on the Simple PDF')", "For the desk only (label it 'internal'; the Simple PDF design question goes to a later decision)"])

add(title="A saved quotation with unsaved edits prints under its real number",
 src=[48], xwhere=["lib/features/admin/quotation/document/document_models.dart:372", "lib/features/admin/quotation/document/quotation_pdf_premium.dart:50"],
 today="Preview, print and download build the PDF from whatever is on screen, at any time (admin_quotation_builder.dart:902); Ctrl+P does the same from any step. Before the first save the PDF carries a sample banner, because a document with no number is a sample (document_models.dart:372; quotation_pdf_premium.dart:50). A saved quotation with unsaved edits prints with its real number and the unsaved prices, and the readiness checklist is not applied.",
 why="Quick drafts may be wanted. The voucher preview carries 'PREVIEW — NOT ISSUED'; an edited quotation carries nothing.",
 risk="An agent changes a price, prints, and hands the customer a numbered quotation whose price is not what is saved.",
 question="When a saved quotation has unsaved changes, should printing be blocked until it is saved (or carry a 'NOT SAVED' mark)?",
 opts=["Block until saved", "Allow, with a warning on screen (PDF design unchanged)", "No change"])

add(title="Quotation vouchers have a number but no PDF yet",
 src=[63, 64],
 today="The voucher's PDF buttons work only when the server returns a PDF link with the number; the native engine stores an empty link (functions/quotation-native.js:1440-1443; admin_quotation_bookings.dart:658). `AdminVoucher.issue` always throws and is not called (78); it is kept as a written statement of the price-free rule.",
 why="A server feature not built yet; the screen deliberately shows no dead PDF button.",
 risk="Staff issue a voucher and have no document to send the hotel.",
 question="Is a printable quotation voucher needed before the redesign ships?",
 opts=["Yes (server work, separate approval)", "No: later"])

add(title="WhatsApp links assume Pakistani numbers written with a leading 0",
 src=[67, 83, 110], xwhere=["test/quotation_pdf_actions_test.dart:77"],
 today="WhatsApp links strip non-digits and turn a leading 0 into 92; a number typed without the 0 (3001234567) is used as it is (quotation_pdf_actions.dart:66; admin_hotel_desk.dart:5055). The rule is pinned by test/quotation_pdf_actions_test.dart:77-93.",
 why="Shared rule, relied on in several places.",
 risk="A number saved as 3001234567, or a Saudi number written locally, opens a chat with the wrong person.",
 question="Should a 10-digit number starting with 3 also get 92 in front?",
 opts=["Yes", "No change"])

add(title="WhatsApp and email messages never include the price",
 src=[68],
 today="The share message carries only the document number, the customer's name and the link (quotation_pdf_actions.dart:56).",
 why="The file header says it is deliberate: prices belong in the PDF; vouchers are price-free.",
 risk="Low: customers ask 'how much?' before opening the PDF.",
 question="Keep messages price-free?",
 opts=["Yes", "No: add the total to quotation messages only"])

add(title="Rates cannot be edited in the console; sample rates appear if the live read is off",
 src=[71, 66],
 today="Rate masters are shown to the owner only and are read-only; rates are edited in the Google Sheets 'Admin workbook' (admin_quotation_masters.dart:40). If the server answers 'unsupported action', the rate lists fall back to built-in sample rows with rate 0, labelled as samples (quotation_adapter.dart:896).",
 why="Editing here would bypass the workbook's locks and audit log (file header).",
 risk="Low: staff look for a rate editor that is not there.",
 question="Keep rate editing in the Google Sheets workbook?",
 opts=["Yes", "No: plan a console editor later"])

add(title="A new row briefly shows today's date after saving",
 src=[73, 222],
 today="After a save the quotation list shows the row at once with today's date and the locally computed total, then replaces it when the reload arrives (admin_quotation_list.dart:239). The invoice detail shows 'Created' as today's date when the date is missing (admin_invoices.dart:606).",
 why="Display-only ('never optimistic money').",
 risk="Low: an old quotation briefly shows today's date; an invoice with no date looks as if it was made today.",
 question="May the redesign show a blank date ('date not recorded') where it is missing?",
 opts=["Yes", "No"])

add(title="Records with no department are treated as Umrah",
 src=[11, 30, 256],
 today="A staff record, report entry or imported lead with an unknown or blank department is treated as 'Umrah Packages' (`Department.byId`, cms_models.dart:28). A CSV lead with an empty or misspelled Department ('Sales', 'visa') lands in the Umrah desk (admin_leads.dart:826).",
 why="Probably a historical default; may be relied on elsewhere.",
 risk="Imported leads go to the Umrah team by mistake and are not followed up by the right desk.",
 question="Where should records with no department go?",
 opts=["Sales", "Refuse in the import preview and ask", "Umrah, as today"])

add(title="Opening the console sends follow-up reminders",
 src=[6, 16],
 today="The first time the lead list loads in a session, up to 15 'Follow-up due' notifications are written and each lead is stamped followupNotified (admin_dashboard.dart:352; admin_providers.dart:918-955). The shell reads the whole lead list for every signed-in person to do this; people without crm.view or bookings.view get a permission error that is not shown.",
 why="It is the current reminder mechanism (one per lead per day).",
 risk="Reminders depend on someone opening the console that day; on a holiday nobody is reminded.",
 question="Should follow-up reminders be sent by the server on a schedule instead?",
 opts=["Yes (server work, separate approval)", "No: keep as is; the redesign keeps the behaviour"])

add(title="Every notification is written twice from the browser",
 src=[8],
 today="Every in-app notification is also copied into the delivery queue for WhatsApp and push, with no transaction (notifications.dart:254).",
 why="Documented as the delivery design.",
 risk="If the second write fails the alert shows in the console but never reaches WhatsApp.",
 question="Accept as is?",
 opts=["Yes", "No: server work later"])

add(title="Shell behaviours that look odd but are intended",
 src=[12, 13, 31, 32], xwhere=["lib/features/admin/firestore_health.dart:88"],
 today="Leaving the console switches dark mode off for the website; the saved choice returns next time (admin_dashboard.dart:329). 'Forgot password?' always answers 'If an account exists for <email>, a reset link is on its way' (admin_screen.dart:258). The connection banner appears only after three failed checks two minutes apart (firestore_health.dart:62); the check writes to a place the rules always refuse, and a refusal counts as healthy (88).",
 why="All four are documented as deliberate.",
 risk="A tab can be unable to save for about four minutes before staff are told.",
 question="Keep all four?",
 opts=["Yes", "No: discuss the four-minute delay"])

add(title="'My notifications' offers fewer choices than the owner's matrix, and misreports the owner's WhatsApp",
 src=[15, 151, 157, 159], xwhere=["test/notify_events_test.dart:162"], xrel=["G07-P95", "G07-P96"],
 today="Staff get two boxes per event, WhatsApp and Push; there is no Email box although the owner can switch Email on per event (admin_notify_matrix.dart:396); pinned by test/notify_events_test.dart:162-163. In-app can never be switched off, and staff can only switch channels off (245). Both dialogs leave out the company 'email enabled' switch when they judge what will be sent (68), although the server honours it. 'My notifications' takes the owner's WhatsApp status from a staff record that has no phone (328), so the owner is told they will receive no WhatsApp.",
 why="Two-channel staff choice and 'in-app is the record' are stated rules. The Email omission and the owner's status look like slips.",
 risk="The owner believes WhatsApp alerts are off for them; staff cannot stop email alerts the owner turned on.",
 question="Should staff also be able to switch Email off for themselves?",
 opts=["Yes", "No (as today)"])

add(title="'Follow-ups due' means 'overdue or due within 24 hours'",
 src=[19, 247],
 today="The Dashboard tile and the Leads KPI 'Follow-ups due' count open leads whose follow-up is before now plus 24 hours (admin_dashboard_home.dart:117; admin_leads.dart:640); the table's 'due' pill marks overdue only (admin_leads.dart:74).",
 why="May be a deliberate look-ahead.",
 risk="The tile says 12, the list shows 5 marked due; staff think leads are missing.",
 question="What should 'Follow-ups due' count?",
 opts=["Overdue only", "Overdue and due today", "Overdue and next 24 hours (as today), labelled so"])

add(title="Dashboard tiles whose words and counts differ",
 src=[20, 21, 22, 23],
 today="'Won this month' uses the win date, or the creation date for older wins (admin_dashboard_home.dart:66). 'Payment pending' counts WON leads not yet paid, not quoted leads (74; cms_models.dart:1028). 'Need booking' counts requests at Rate selected and Awaiting customer (711). The 'Availability rate' tile shows the desk's response rate (755), the same label the desk uses (admin_hotel_desk.dart:2362).",
 why="Each is documented or matches the desk's own term.",
 risk="Low: a customer still deciding is counted as 'needs booking'.",
 question="Keep these definitions and add a one-line explanation under each tile?",
 opts=["Yes", "No: discuss"])

add(title="CRM Insights counting rules",
 src=[27, 28, 29, 254], xwhere=["test/marketing_perf_test.dart:1"],
 today="'Actions today' counts only status, note, assign, update and follow-up actions (admin_crm_insights.dart:60). The staff table leaves out unassigned leads, which the Dashboard shows as '(unassigned)' (48). Tables rank by money won, then pipeline, then count (184), pinned by test/marketing_perf_test.dart; Dashboard panels rank by count. Conversion % = won / all leads, including still-open ones (marketing_perf.dart:62).",
 why="Each is likely intended.",
 risk="Two screens disagree about the same staff member; a new campaign looks worse than it is.",
 question="Keep these rules, explained on screen?",
 opts=["Yes", "No: discuss"])

add(title="Hajj bookings are called 'Umrah package' and miss the per-service reports",
 src=[196, 186],
 today="The booking spec maps 'hajj' to the Umrah spec (booking_spec.dart:578), so the costing panel, documents, calendar and reports print 'Umrah package' for a Hajj booking. Per-service reports are made for every service except 'hajj'; 'flight' and 'groupTicket' both produce a report titled 'Air ticket bookings' (booking_reports.dart:298-307).",
 why="Hajj and Umrah are different products for the agency.",
 risk="Hajj sales are invisible in per-service reporting and mislabelled on documents.",
 question="Should Hajj have its own name and report?",
 opts=["Yes", "No"])

add(title="Booking reports include or leave out the wrong rows",
 src=[187, 188, 189, 192, 198, 195],
 today="'Flight departures' leaves out group tickets (booking_reports.dart:150-154). 'Profit by service' groups a multi-service booking under a combined label ('Hotel, Visa') (373-378). 'Ticketing time limits' and 'Free-cancellation deadlines' include expired ones although their blurbs say 'still ahead' (276-295). Bookings with no date appear only under 'Any time' (96-99) and the 'Undated' group sorts above every month (385, 550). A cost report asked for by someone without cost rights silently becomes another report (booking_reports_panel.dart:51-52, 65-67).",
 why="Some are deliberate (the swap protects cost data); most look like oversights.",
 risk="A group ticket departing today is missing from 'Flight departures'; an expired ticketing deadline is chased as if still open.",
 question="May the redesign fix these report selections to match their descriptions (no change to money figures)?",
 opts=["Yes", "No: change only the descriptions"])

add(title="Times and days are counted in different time zones",
 src=[167, 185, 173, 193, 176],
 today="A deadline's time is taken from the browser's clock and stored as UTC; the chosen 'Quoted in' country is a label only; a dismissed time picker gives 23:59 (booking_detail.dart:1127). The calendar shows local time next to a foreign label such as AST (booking_calendar_view.dart:257-272). 'Check-ins today' and 'Departing today' compare UTC days (admin_booking_crm.dart:195). Hotel check windows use 24-hour blocks (booking_reports.dart:163-167). 'Next 7 days' includes a booking that left yesterday (admin_booking_crm.dart:112).",
 why="Erring early is safe, and the overlap may be deliberate so a trip does not vanish at midnight.",
 risk="A deadline typed as 23:59 Makkah time alerts two hours early and is displayed with the wrong clock; a 02:00 departure shows under 'today' a day early.",
 question="Should deadlines be stored in the time zone they were quoted in (Makkah, Pakistan, UTC)?",
 opts=["Yes (developer to design)", "No: keep Pakistan time and say so on screen"])

add(title="Small booking rules that would break if services could be removed",
 src=[175, 180, 170],
 today="A new service's id is 'c' plus the count plus one (booking_detail.dart:473), safe only because services can never be removed. Every answer in a service's fields, including pre-set dropdown values, is copied onto the voucher (booking_detail.dart:1162; functions/booking-voucher.js:200), so the voucher prints Cabin and Meal plan even when nobody chose them. The 'View' tooltip tells everyone 'This list shows your department's bookings and any assigned to you', also admins who see all (booking_providers.dart:164).",
 why="Each is harmless today.",
 risk="If the redesign adds 'Remove service', ids collide with voucher keys; a default 'Economy' prints on a business-class voucher.",
 question="May the redesign make service dropdowns start empty (staff must choose) so the voucher prints only what was chosen?",
 opts=["Yes", "No"])

add(title="Booking documents are limited to 600 KB each",
 src=[194],
 today="Uploads are capped at 600 KB because the file is stored inside the database (booking_documents.dart:33).",
 why="Infrastructure rule.",
 risk="Phone photos of passports are often larger; staff must shrink them first.",
 question="Keep the 600 KB limit (and tell staff how to shrink a photo)?",
 opts=["Yes", "No: larger files need a storage change (separate approval)"])

add(title="Lead department choices differ between screens",
 src=[248, 281, 249, 253],
 today="The lead detail 'Dept' list includes HR; New Lead and bulk assign exclude it (admin_leads.dart:1168, 902, 1694); a sheet's 'Default department' excludes HR and Super Admin (admin_sheets.dart:545). An overseer's New Lead defaults to 'sales'; a department user's to their own (admin_leads.dart:842). Imported rows without a source get 'excel-import' and never reach suppliers (822).",
 why="Leads are not routed to HR by intent; the detail list may have missed the exclusion.",
 risk="Low: a lead is moved to HR by mistake.",
 question="Remove HR from the lead detail list too?",
 opts=["Yes", "No"])

add(title="Campaign supplier sheets: wrong tab fallback and a name that can differ from the page address",
 src=[255, 257],
 today="'Create campaign sheet' names the sheet 'CAMPAIGN <slug>' and falls back to the 'Air Tickets' tab when the service has no tab (campaign_routing_panel.dart:78). For a new campaign the slug is taken as typed, while Save later lowercases it and replaces other characters with '-' (admin_marketing.dart:1150, 914).",
 why="Look like oversights.",
 risk="A hotel campaign gets an air-ticket sheet; the sheet's name does not match the campaign page.",
 question="Should the console refuse to create a campaign sheet for a service with no tab, and use the cleaned address for its name?",
 opts=["Yes", "No"])

add(title="Campaign save checks only five fields with the server",
 src=[245],
 today="After Save, the server read-back compares only bookingWindowText, countdownAtIso, bookingEndsAtIso, fareFrom and fareTo (admin_marketing.dart:1056).",
 why="Intentional scope after the 14 Aug incident.",
 risk="Low.",
 question="Keep?",
 opts=["Yes", "No: check every field"])

add(title="Group ticket import guesses the trip type",
 src=[267],
 today="Import maps any unrecognised 'Trip type' (including blanks) to one-way, and a Return row without a 'Return date' gets only the outbound flight (admin_group_tickets.dart:422).",
 why="Lenient on purpose so imports do not fail.",
 risk="A typo turns a return group into one-way and the return seats are never sold.",
 question="Should unclear rows be shown as errors in the import preview instead?",
 opts=["Yes", "No"])

add(title="Hotel directory: no 1-star, new hotels published at once, and the page may no longer read it",
 src=[119, 120],
 today="The hotel form offers 'Unrated', 2, 3, 4, 5 stars, defaults a new hotel to 4-star and Visible, and gives every hotel sort position 0 (admin_hotel_desk.dart:8056, 8001). The HOTELS tab edits the `hotels` collection described as 'the public hotel directory' (7866); the public site has moved to static HTML and was not checked.",
 why="A content decision; possibly a tab nobody's customers see.",
 risk="Staff maintain a hotel list nobody sees, or publish a half-filled hotel at once.",
 question="Does the public website still show this hotel directory?",
 opts=["Yes: keep, start new hotels hidden", "No: remove the tab (later)", "Not sure: developer to check"])

add(title="Prices, words and settings saved in the console never reach mavensflytravel.com",
 src=[273, 275, 276, 265],
 xwhere=["lib/main.dart:84",
  "lib/features/admin/admin_services_cms.dart:60", "lib/features/admin/admin_visas.dart:43",
  "lib/features/admin/admin_content_cms.dart:174", "lib/features/admin/admin_content_cms.dart:359",
  "lib/features/admin/admin_packages.dart:290", "lib/features/admin/admin_packages.dart:702",
  "lib/data/cms_providers.dart:22", "docs/enterprise-audit/BRIEF.md:21",
  "mavensflyhtml/assets/js/main.js:84", "mavensflyhtml/assets/js/main.js:252", "mavensflyhtml/assets/js/mf-booking.js:87",
  "docs/admin-redesign/audit/FD-flow-catalogue-content.md:279", "docs/admin-redesign/audit/FD-flow-catalogue-content.md:344"],
 xrel=["FD F1"],
 today="The live website, mavensflytravel.com, is 174 hand-written static pages in a separate repository with no build step (docs/enterprise-audit/BRIEF.md:21). Its prices and words are typed into its own files: the package prices in its scripts (mavensflyhtml assets/js/main.js:84, mf-booking.js:55-68), the booking discount and tax fixed at 0 (main.js:252), the visa fees in each visa page. It reads none of the 13 collections and 4 settings documents that Packages & Services, Group Tickets, Services & Rates, Visas and Website Content write, not live, not at a build and not by a button. Those edits reach only the old Flutter storefront, which still answers at mavensfly.web.app, mavensfly.firebaseapp.com and on the console's own address, and which reads them live (cms_providers.dart:22-24). The screens say the opposite: 'Everything here shows live on the public site' (admin_services_cms.dart:60-62), 'customers see changes instantly' (admin_visas.dart:43-44), 'Saved — live now.' (admin_content_cms.dart:174, 865, 1110), 'It disappears from the public website immediately.' (admin_content_cms.dart:359-361), 'The public page will show this package at PKR 0.' (admin_packages.dart:702). Settings are the same: currency rates feed '≈' prices in the old storefront's widgets (admin_settings.dart:93), 'Card payments' toggles 'Coming soon' at its checkout (225), and the Meta Pixel and GTM IDs are loaded only by the Flutter app (743; main.dart:84-90), which is now the staff console.",
 why="The public website moved to hand-written static HTML; these screens were built for the old storefront and were never connected to the new site. They may still be useful as an internal price list or for the old storefront, but nothing on screen says which website they feed, and every 'live' message points at the wrong one.",
 risk="A staff member lowers a price for a promotion, hides a sold-out group or removes a wrong FAQ, and believes customers now see it; they do not. The live site's booking form writes its own typed price into the customer's booking (mf-booking.js:87-89), so a booking can arrive in the console at a price the console no longer shows. The owner changes a rate or a tracking ID believing customers see it; ad tracking counts staff instead of customers.",
 question="Should prices and words changed in the console appear on mavensflytravel.com?",
 opts=["Yes, add a Publish step (server work, separate approval)", "No, the static site stays hand-edited and the console's catalogue screens are labelled 'internal only'", "Retire the catalogue screens"])

add(title="Two currency tables with different numbers",
 src=[272],
 today="'Currency Rates' in Settings writes settings/currency (for the storefront, admin_settings.dart:23); procurement uses settings/currencyRates, edited on the desk. fx.dart:41-51 documents that they must stay separate.",
 why="Documented as intended.",
 risk="The owner updates one table and expects quotes to change.",
 question="Keep two tables, each labelled with what it is for?",
 opts=["Yes", "No: merge (developer decision)"])

add(title="Push notifications are on by default though there is no app",
 src=[277],
 today="Push notifications default to enabled (admin_settings.dart:427) although the mobile app is not live.",
 why="Harmless default.",
 risk="The switch suggests a working channel.",
 question="Show push as 'not available yet' until the app is live?",
 opts=["Yes", "No"])

add(title="The AI model is a free text box",
 src=[279],
 today="The AI model defaults to 'claude-sonnet-5' and any text is accepted (admin_email_ai.dart:43).",
 why="Model choice affects cost and the quality of reading supplier screenshots.",
 risk="A typo stops supplier quote reading.",
 question="Offer a fixed list of allowed models?",
 opts=["Yes", "No"])

add(title="Google Sheets screen also syncs from the browser every 5 minutes",
 src=[280],
 today="While the Google Sheets screen is open, the browser runs a quiet sync of every auto-sync sheet every 5 minutes, on top of the server's own 5-minute import; if the server call fails it falls back to an in-browser importer that writes leads directly (admin_sheets.dart:60; sheets_sync.dart:289).",
 why="Kept possibly as a safety net.",
 risk="Two importers can run at once; duplicate leads are possible if their checks differ.",
 question="Keep the browser safety net?",
 opts=["Yes", "No: server only"])

add(title="Central Leads and Booking Data: connecting a sheet switches the register back on; slow writes are reported as refused",
 src=[99, 88], xwhere=["server/app.js:2316", "lib/data/admin_api.dart:234"],
 today="After creating or connecting a Central Leads or Booking Data sheet, the server switches that register on (server/app.js:2316-2334; admin_hotel_desk.dart:1032). The test row waits six minutes, but the gateway stops waiting after 90 seconds and says 'Still running … It has NOT failed' (admin_api.dart:234, 108); the desk shows that under 'The Gateway refused it' and adds 'Nothing was written.' (978).",
 why="Server behaviour, out of scope to change; only the messages can change.",
 risk="A register staff paused starts writing again without warning; a slow write is reported as refused and staff press again.",
 question="May the redesign say 'the register will be switched on' before connecting, and report a slow write as still running?",
 opts=["Yes", "No"])

add(title="One-click 'Send to vendors now' skips the preview",
 src=[93],
 today="The inline send icon appears only when the request shows 'NO VENDOR MATCHED' or is held for a reason other than 'pipeline off', and sends at once without the preview (admin_hotel_desk.dart:2586).",
 why="A deliberate shortcut to unblock a request.",
 risk="A double tap sends the request to suppliers twice.",
 question="Should this icon ask 'Send to suppliers now?' first?",
 opts=["Yes", "No"])

add(title="A quote cannot be approved without a currency rate",
 src=[94],
 today="Approval is refused with 'Cannot approve — <reason>' when the quote's currency has no conversion rate (admin_hotel_desk.dart:5124).",
 why="Intentional guard (a SAR quote was once approved as PKR).",
 risk="None if kept.",
 question="Keep (it is also on the keep list)?",
 opts=["Yes"])

add(title="Customer PDF and WhatsApp are offered on rejected or unavailable quotes",
 src=[106],
 today="The PDF and WhatsApp buttons appear on every quote priced above zero, whatever its state (undecided, rejected, revision requested, marked 'NOT available'); only Email is limited to approved quotes (admin_hotel_desk.dart:4959).",
 why="Quoting the customer before approving may be intended.",
 risk="An agent sends a customer a branded quotation at a rejected supplier's price, or for a hotel that has no rooms.",
 question="Should customer PDF and WhatsApp be limited to approved (or at least not rejected) quotes?",
 opts=["Approved only", "Hide on rejected and 'NOT available' only", "No change"])

add(title="A re-quote request is never confirmed as sent",
 src=[111],
 today="A re-quote is written to `vendorMessages` with `sent: false` and delivered by a server function; the screen says '{vendor} will be messaged' (admin_hotel_desk.dart:4645).",
 why="By design (credentials live on the server).",
 risk="A supplier with no WhatsApp number shows 'Revision requested' for days; nobody knows the message never went.",
 question="Should the quote show 'message sent / failed' once the server has tried?",
 opts=["Yes", "No"])

add(title="The supplier form says 'no service ticked = hears about every request'; the server sends such a supplier nothing",
 src=[116, 117], xwhere=["functions/request-fanout.js:1054", "tool/rules/gateway.test.mjs:242"], xrel=["G06-P79"],
 today="The vendor form tells staff that a vendor with no service ticked 'hears about every request' (admin_hotel_desk.dart:7357; vendor_urls.dart:92-93). The form saves an empty list, and the server gives an empty list no requests at all (functions/request-fanout.js:1054-1060; tool/rules/gateway.test.mjs:242). The console's own filter uses a third rule (vendor.dart:199-200). The old single 'service' field is saved as whichever chip was ticked first (6478).",
 why="The words and the server rule are opposites; one is wrong.",
 risk="Staff untick every service expecting a supplier to get everything; the supplier gets nothing and requests go unanswered.",
 question="What should a supplier with no service ticked receive?",
 opts=["Nothing (as the server does today); fix the words", "Every request (server change)"])

add(title="Supplier priority: the console and the server sort in opposite directions",
 src=[124], xwhere=["functions/request-fanout.js:1070"], xrel=["G06-P80"],
 today="Vendor 'Priority' is saved as a whole number, blank as 0. The model and the form say 'Higher first. Blank = unranked' (admin_hotel_desk.dart:7405; vendor.dart:127-128); the server sorts lowest first and treats only a missing value as last (functions/request-fanout.js:1070-1071).",
 why="One of them is wrong.",
 risk="The supplier staff rank highest is asked last, and blank-priority suppliers are asked first.",
 question="Should a higher priority number mean 'asked first'?",
 opts=["Yes (server change)", "No: lower number first; fix the form's words"])

add(title="Stored codes and time limits that look arbitrary but are fixed",
 src=[121, 122], xwhere=["tool/rules/migratetab.test.mjs:243"],
 today="Quote review states are stored as 'approved', 'rejected', 'revision', 'pending' (quote_status.dart:19-28) and read by the server and the customer tracker (admin_hotel_desk.dart:5165). Gateway calls from the vendor form have fixed limits: 7 minutes for 'Sync tabs', 5 for the dry run, 45 seconds for 'Make private', 10 seconds for the sheet id (6743), pinned by tool/rules/migratetab.test.mjs:243-248.",
 why="Deliberate; listed so the redesign does not 'tidy' them.",
 risk="None if kept.",
 question="Keep (also on the keep list)?",
 opts=["Yes"])

add(title="New request form accepts almost anything",
 src=[137, 142, 158],
 today="A request can be raised when any one service field is filled; customer name, phone and email are optional (new_request_dialog.dart:129). Transport keeps its date only when 'Date(s)' is an ISO date (request_intake.dart:378). The success message promises an immediate send to suppliers whenever 'Lead destination' is 'Register + vendors' (new_request_dialog.dart:254), though the server decides from settings the form never reads.",
 why="A desk may record a price enquiry before it has the customer's details; 'Date(s)' may hold a range.",
 risk="A request with no way to contact the customer; a transport request with no date on the desk; staff told suppliers were contacted when they were not.",
 question="Should a phone number (or email) be required on a desk request?",
 opts=["Yes", "No (as today)"])

add(title="Request intake shapes the suppliers' sheets read",
 src=[139, 140, 141], xwhere=["tool/rules/centrallead.test.mjs:285"],
 today="'Lead destination' 'Register only' records the lead and contacts no supplier (`routing: {vendors: 'none'}`, new_request_dialog.dart:176). For non-hotel services `hotelName` holds the composed sub-type and `country` and `city` both hold the destination (184). The Leads & CRM copy is started without waiting and never undoes the request if it fails (224).",
 why="All deliberate and pinned (tool/rules/centrallead.test.mjs).",
 risk="None if kept; the failure of the CRM copy is not reported (see problems).",
 question="Keep?",
 opts=["Yes"])

add(title="Messaging setup safety rules",
 src=[146, 147, 148, 149],
 today="A WhatsApp template saved blank is stored as the default wording (admin_whatsapp_templates.dart:62). Saving Twilio credentials marks them configured but does not switch WhatsApp on (admin_twilio.dart:117). The CEO number is written only when filled in, together with a full credential save (120). A typed sender loses its spaces and gets 'whatsapp:' in front (71).",
 why="Each is a stated safety rule.",
 risk="To change only the CEO number the owner must re-enter the Twilio keys, so it gets changed in Settings instead (FC B7).",
 question="Keep, but let the CEO number be changed without re-entering the keys?",
 opts=["Yes", "Keep exactly as today"])

add(title="Supplier reminder and pull timers accept odd values",
 src=[129, 130, 131],
 today="Quiet hours are stored as value modulo 24, so 24 becomes 0 and 25 becomes 1; a blank box deletes that bound (vendor_pipeline_dialogs.dart:807). 'Remind after (hours)' saves an empty list when blank; the '24 and 72' default promised on screen is applied by the server (820). 'Pull frequency' accepts 2, 5, 15, 30 or 60 and defaults to 5, while the intro text says 'every 15 minutes' (331).",
 why="May be tolerance; the copy may be out of date.",
 risk="Quiet hours set to 24 silence nothing; staff believe quotes are read every 15 minutes when it is 5.",
 question="May the redesign refuse out-of-range hours and correct the '15 minutes' text?",
 opts=["Yes", "No"])

add(title="Testing a supplier template can send the wrong service's sample",
 src=[154, 155], xwhere=["server/app.js:1738", "tool/rules/wavariables.test.mjs:204"],
 today="The template page's Test always sends the 'Test as service' choice (admin_wa_vendor_templates.dart:95); the server takes it first (server/app.js:1738), although its comment says the template's own service wins. The pipelines dialog's Test sends no service, so an all-services template is tested as 'flight' (vendor_pipeline_dialogs.dart:1074).",
 why="The payload is pinned by tool/rules/wavariables.test.mjs:204-205.",
 risk="A Hotels template tested from the Hotels row delivers an air-ticket sample, and staff think the template is wrong.",
 question="Which should win when testing: the template's own service or the picker?",
 opts=["The template's own service", "The picker (as today)"])

add(title="A settings save can report 'Nothing was saved' when it did save",
 src=[136],
 today="The failure message is 'Nothing was saved: <error>' (vendor_pipeline_dialogs.dart:270), but the save writes the settings first and an activity log second (admin_providers.dart:1889-1899); a failure of the log write shows the same message.",
 why="The order may be deliberate.",
 risk="Staff re-enter settings that were saved.",
 question="May the message say 'Saved, but the activity log could not be written' in that case?",
 opts=["Yes", "No"])

add(title="Supplier counters drift",
 src=[85, 118, 114],
 today="Each manual 'Sync this sheet now' adds the rows read to the supplier's quote count, though the same quotes are rewritten (admin_hotel_desk.dart:400, 5765). Saving the vendor form writes the quote and acceptance counts from the copy taken when the form opened (6497), undoing increases made meanwhile.",
 why="May be meant as 'rows processed'; the form already protects 'Active' from the same problem (6313-6329).",
 risk="A supplier's '% accepted' drops every time someone syncs; supplier rankings become meaningless.",
 question="Should the counts be protected from re-syncs and form saves?",
 opts=["Yes", "No"])

add(title="Technical shortcuts with no business effect",
 src=[92, 152],
 today="The Procurement Desk's owner check reads once, so 'Settings' and 'Delete request' do not appear or disappear when the account's department changes until the page redraws (admin_hotel_desk.dart:2575). The settings hub passes a snapshot that is often empty to the vendor pipeline dialog, which reloads by itself (procurement_settings.dart:142).",
 why="Minor; the second is already handled.",
 risk="Low.",
 question="May the redesign tidy these without asking again?",
 opts=["Yes"])

add(title="Negative balances are shown in brackets",
 src=[235],
 today="Statements print negative balances in parentheses, e.g. '(12,000)' (finance_statement.dart:73); money elsewhere uses the same rule ('(Rs 45,000)', admin_ui.dart:994).",
 why="Accounting convention.",
 risk="Sales staff read '(12,000)' as money owed to the agency.",
 question="Keep brackets on accounts screens, and add 'credit' / 'owed' words for sales staff?",
 opts=["Yes", "Brackets only, as today"])
