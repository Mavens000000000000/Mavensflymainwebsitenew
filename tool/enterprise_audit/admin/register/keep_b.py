# Keep list part B: procurement, booking.
K = []
def add(flow, behaviour, src, why, pats=(), named=None, xwhere=()):
    K.append(dict(flow=flow, behaviour=behaviour, src=list(src), why=why, pats=list(pats), named=named, xwhere=list(xwhere)))

P = 'Procurement'
add(P, "Desk KPI strip above the request list: 13 tiles computed from loaded requests and quotes, never stored.",
    [142], "The desk's live picture of what needs doing (same pattern as the quotation KPI strip).",
    ["deskMetricsProvider", "DeskMetrics"])
add(P, "Per-row request actions: row menu (retry customer message, send / re-send to vendors, internal costing PDF, communications log, delete) plus Open; a single click opens Quick view (side panel or bottom sheet), which prints the 'To suppliers' and 'To customer' reasons in words and is the touch-screen route to them.",
    [143, 144, 248], "Daily desk actions; restyle, never remove (same rule as the quotation row actions).",
    ["Quick view", "Communications log"])
add(P, "Request list: CSV and PDF export follow the active status chip, desk chip and search from one column definition; table state key 'desk-requests'; the notice 'Showing the latest 400 requests — older ones are not on this board or in its search.'; skeleton, 'Could not load the desk queue' and 'Try again' while loading or failed.",
    [145, 146, 147, 148], "What is exported is what is on screen; staff are told when the board is partial; an empty queue is never shown while loading.",
    ["desk-requests", "Showing the latest 400 requests", "Could not load the desk queue"])
add(P, "Permission gates pinned by tests: Diagnostics on procurement.manage; 'Central Leads' and 'Booking Data' on crm.edit; 'Need booking', 'Payment received' and the email quotation on procurement.manage (disabled, not hidden, without it); 'Settings' and 'Delete request' for the owner only.",
    [149, 150, 151, 152, 179, 201], "The tests read the source to make sure each check sits right before its button.",
    ["procurement.manage", "Booking Data", "emailQuote"])
add(P, "Central Leads dialog with 'Send test row' (reports inline, disabled while running) and the complete submission view ('Everything submitted', document tiles, image viewer).",
    [153, 154], "Staff check the register works before relying on it.",
    ["Send test row", "_showCentralLeads", "Everything submitted"])
add(P, "Diagnostics rows 'Vendor sheet privacy' / 'PUBLIC LINK on' and 'SYNC FAILING', a scrolling body and 'Copy report'.",
    [155], "How the owner and support find out why suppliers are not answering.",
    ["PUBLIC LINK on", "SYNC FAILING", "Copy report"])
add(P, "Send-to-vendors dialog: vendor preview, re-send warning, per-vendor result streamed live, and an honest 45-second stop that never says 'failed' ('do not click again').",
    [156], "Prevents double sends to suppliers.",
    [])
add(P, "Delete request removes its documents in the same batch (owner only).",
    [157], "No half-deleted request.",
    ["documents"])
add(P, "Cancelling a request always asks first and states the effect on the customer's tracker.",
    [158, 178], "The customer sees CANCELLED immediately.",
    ["does not notify vendors"])
add(P, "Approval confirmation names the supplier and price, shows selling price, cost, margin, difference from the cheapest and the cautions from the comparison, and says what approval does; dismissing cancels. A quote whose rupee cost is unknown (foreign currency, no rate) cannot be approved: 'Cannot approve — {reason}'.",
    [159, 175, 176], "The last check before a price goes to the customer; the currency guard exists because a SAR quote was once approved as PKR.",
    ["Cannot approve", "compareQuotes"])
add(P, "Private costing: approval writes cost and margin to hotelRequests/{id}/private/costing and the selling price on the request; the customer price is shown large, supplier cost and margin small and never sent to the customer. Pricing maths (compareQuotes, costOf, applyMargin) untouched.",
    [160, 174], "Supplier cost must never reach a customer document.",
    ["private/costing", "costingprivacy"])
add(P, "Floating-screenshot notice on a quote ('floating-image' marker, 'Supplier pasted the screenshot FLOATING over the sheet…') and the extraction note shown.",
    [162, 181], "Tells staff why a supplier's price could not be read automatically.",
    ["floating-image", "FLOATING over", "extractNote"])
add(P, "Desk PDFs: customer quotation from a quote (selling price only) and the WhatsApp-to-customer link; internal costing sheet from the row menu, labelled never to be sent to a customer; per-quote customer actions Download PDF, Email (approved quotes), WhatsApp. Document designs unchanged.",
    [163, 164, 173], "The desk's equivalent of the quotation row actions; PDF designs are a hard constraint.",
    ["printQuotationPdf", "printInternalCostingPdf"])
add(P, "Request numbers: MF-REQ-YYYYMMDD-NNNN from nextRequestNumber, shown exactly as stored; test rows numbered TEST-<milliseconds>; the success message names the new number.",
    [165, 217, 247], "Numbering is a hard constraint; the number is what staff and suppliers quote.",
    ["nextRequestNumber", "MF-REQ"])
add(P, "Request status words: the summary line, supplier and customer state labels, tones, ranks and the order of checks ('NO VENDOR MATCHED', 'HELD', 'PIPELINE OFF', 'DELIVERY FAILED', 'DELIVERED n', 'NOT SENT', 'EMAILED + WHATSAPP', 'EMAIL FAILED'); requestNeedsAttention is the single 'needs a human' rule.",
    [166, 223, 224], "These words are what the desk scans all day.",
    ["NO VENDOR MATCHED", "requestNeedsAttention", "EMAILED + WHATSAPP"])
add(P, "'Set final rate' writes the confirmed rate and the selling price together.",
    [168], "The two must never disagree (see BF flag on decimals in this box).",
    ["confirmedRatePkr: rate,"])
add(P, "Create / Connect / Repair for the Central Leads and Booking Data registers stay single gateway calls (the server refuses a second press); the redesign adds a busy state and no automatic retries.",
    [170], "A retry could create a second sheet.",
    ["createCentralLeadsSheet", "createBookingSheet"])
add(P, "Row action 'Refresh this row in the vendor sheets (no messages sent)' (writes rowRepair: true) exists but is unreachable today; the redesign restores it and must not delete it as dead code.",
    [171], "It repairs a supplier sheet row without messaging anyone.",
    ["rowRepair"])
add(P, "The manual status chips never offer 'Sent to vendors', 'Waiting for vendor response' or 'Some vendors have replied'; only the system sets those.",
    [177], "Stops staff faking supplier progress.",
    ["Some vendors have replied"])
add(P, "'Need booking' / 'Payment received' result reports both legs separately: sheet updated and WhatsApp sent, or 'sheet updated, but WhatsApp did NOT go out — call them.'",
    [180], "Staff know when to pick up the phone.",
    ["did NOT go out"])
add(P, "Read-status badge on each quote (extracted / reviewed / needs review / failed / off / removed / processing); saving the ticket form marks it reviewed.",
    [182], "Shows which supplier prices were read by the machine and which a person checked.",
    ["needs review"])
add(P, "Vendor health: red 'SYNC FAILING' pill with the last error as tooltip, separate from Active; a failed sync records health and never touches Active; 'Active vendor' is written only when a person moved it; the row shows last reply pull and last tab sync and 'no result recorded'; every gateway attempt is stamped on the vendor before the call.",
    [183, 184, 187, 191, 194], "A broken sheet must be visible without switching the supplier off.",
    ["SYNC FAILING", "syncHealthy", "lastGatewayAttemptAt", "_enabledTouched"])
add(P, "Supplier sheet addresses are credentials: exports show only 'configured' / 'not configured'; supplier health never shows the sheet URL; sheet-sharing help text says 'Private sheet. Share it with the vendor's email as Editor … Never set it to \"Anyone with the link\".' and a 'Make private' button exists.",
    [185, 41, 196], "Anyone with a sheet address can change supplier prices.",
    ["Anyone with the link", "Make private", "not configured"])
add(P, "Delete-vendor confirmation explains the consequence and recommends switching Active off instead; turning OFF 'Include in auto fan-out' or 'Active vendor' asks first (turning on does not).",
    [186, 189], "Removing a supplier by accident stops requests reaching them.",
    ["Include in auto fan-out"])
add(P, "Double-press guards on Save in the vendor form and the hotel form.",
    [188], "No duplicate suppliers or hotels.",
    [])
add(P, "Pinned gateway status strip in the vendor form: reserves its space so buttons never move, shows a spinner and a seconds counter while running ('s elapsed', 'up to two minutes'), and a selectable result in a scroll box.",
    [190], "The one good 'long wait' pattern in the console; the model for other waits.",
    ["_gwSeconds", "elapsed"])
add(P, "'Plan migration (dry run)' calls planMigration and reports 'DRY RUN — nothing was changed.'; the 7-minute message 'STILL RUNNING after seven minutes — this is the browser giving up, NOT the script failing.' and the fixed client time limits.",
    [192, 193], "Honest long-running jobs; tests pin the wording and limits.",
    ["DRY RUN — nothing was changed", "STILL RUNNING after seven minutes", "planMigration"])
add(P, "'Create sheet' writes the sheet id into the form and the vendor record before sharing, so a second press cannot create a second sheet; the Sheet ID field refuses a token, a full link or a short id as typed and blocks Save.",
    [195, 197], "Prevents duplicate supplier sheets and pasted credentials.",
    ["sheetId"])
add(P, "The booking-sync panel says 'No sync failures recorded.' rather than showing nothing.",
    [198], "An empty panel looks broken.",
    ["No sync failures recorded"])
add(P, "Server rule: a vendor whose services list is empty matches no request ('NO VENDOR MATCHED'); the form's wording must follow this rule (see BF flag on 'no service ticked').",
    [204], "Pinned by the gateway tests.",
    ["every service unticked"])
add(P, "Status glossaries: the supplier and customer lists in the procurement settings keep every backend status as a quoted string; the customer tracker glossary has seven plain steps and no supplier stage.",
    [206, 207, 205], "The build fails if a status goes missing (check_glossary).",
    ["REQUEST CANCELLED", "check_glossary"])
add(P, "Settings dialogs: the hub opens child panels on the desk after closing itself; the vendor pipeline reloads its settings on every open so a stale copy can never be saved over real values; a failed save keeps the dialog open with everything typed.",
    [208, 209, 213], "Stops 'the button does nothing' and silent overwrites.",
    ["settings/procurement"])
add(P, "Credentials in the vendor pipeline: the sheet token is masked by default, revealed on purpose and copied without being shown; rotating asks first and rotates both ends in one call; a blank token or Gateway URL never overwrites the stored one (the redesign must keep this guard and close the hole after a failed load).",
    [210, 211, 212], "Credential safety.",
    ["rotateToken", "sheetToken"])
add(P, "First-time warning before customer emails start; sheet and WhatsApp switches are separate per service, with template coverage shown beside the switch.",
    [214, 215], "Prevents customers being emailed by surprise.",
    [])
add(P, "New request form: 'Lead source', 'Campaign (optional)', 'Lead destination' with 'Register only' and routing {vendors: …}; calendar date pickers writing YYYY-MM-DD with a warning for unreadable dates; customer email lower-cased; every desk request also writes the Leads & CRM copy; the note that customer details never reach supplier sheets; intake field keys per service checked against the supplier sheet columns.",
    [216, 218, 219, 220, 221, 222], "The request shape is what supplier sheets and the customer's account read.",
    ["Lead destination", "Register only", "check_intake", "Campaign (optional)"])
add(P, "Supplier WhatsApp templates: Test sends the chosen service; the preview comes from the server (no hard-coded sample); a just-saved template is validated at once; coverage is computed across every event and service after the list loads; delete asks first and explains the fallback; template ids are masked in lists.",
    [225, 226, 227, 228, 229, 230], "Pinned by the WhatsApp template tests.",
    ["previewWaVariables", "_testService", "testWaTemplate"])
add(P, "Gateway honesty: gateway calls answer with a job id and the console waits per action (default 90 seconds); a wait that runs out is 'Still running … It has NOT failed', never a failure; a failed job keeps its message and job id.",
    [141, 203], "Backend contract; stops staff repeating actions that are still running.",
    ["kGatewayWait", "It has NOT failed", "gatewayJobs"])
add(P, "Delivery tab: send-out records parsed with delivered / failed / not-configured counts; supplier health has six states including the neutral 'Unknown — the last read was cut off mid-flight' (never red); held send-outs amber ('HELD — nothing sent: <reason>'), failures red with plain wording for pii_in_payload and empty_requirement_payload (server codes, do not rename); only failing suppliers are expanded.",
    [40, 42, 43, 44], "The desk's answer to 'did it go out?'.",
    ["FanoutRecord", "HELD — nothing sent", "isTransientVendorError", "pii_in_payload"])

B = 'Booking'
add(B, "Booking CRM KPI strip: nine tappable tiles whose counts come from the same lens rules as the list (applyLens, BookingLens ids and labels).",
    [249, 250], "Operations' daily picture; counts and list can never disagree.",
    ["applyLens", "BookingLens"])
add(B, "Deep search: one box finds a booking by PNR, supplier reference, supplier name, invoice or quotation number and any service field, through a hidden column that is not exported.",
    [251], "Staff search by whatever the customer or supplier quotes.",
    ["_deep"])
add(B, "Booking table: stable unique column ids, numeric sort keys, days-to-travel sorts by number with no date last; opens sorted by soonest travel; 'Needs doing' states the problem in words (bookingProblems).",
    [252, 253, 275], "Pinned by the table tests.",
    ["bookingProblems", "days-to-travel"])
add(B, "Per-row Open and the Quick view peek with its own Open button; booking alerts in the bell open the booking.",
    [254], "Restyle, never remove.",
    ["showBookingDetail(context, b.number)"])
add(B, "'Load older' widens the 300-booking window; CSV export of what is on screen.",
    [255], "The only way to reach older bookings (see BF flag on partial totals).",
    ["Load older"])
add(B, "Write actions are hidden from view-only staff (bookings.update; canManage).",
    [256], "Pinned as source text.",
    ["staffCan(me, 'bookings.update')"])
add(B, "Booking reports: 'Reports' opens the drawer; preview, Excel and PDF are the same table; exports through the shared branded writers (report number MF-RPT-, design unchanged); department-scoped via myBookingsProvider; the hint keeps the words 'Load more'; preview capped at 60 rows with 'Showing the first N of M. The export contains all of them.'; exports disabled when empty or busy; file names mavensfly-bookings-<report>-<period>-<yyyymmdd>; the PDF note states filter, row count and date; no placeholder text; cost reports hidden from staff without costing rights and no non-cost report carries a cost column.",
    [257, 293, 294, 295, 296, 297, 298, 300, 301, 302, 303, 305], "Pinned by the reports tests; the PDF design is a hard constraint.",
    ["showBookingReports(context)", "buildBookingReport(", "table.isEmpty || _busy", "needsCosts", "Load more"])
add(B, "Report money rules: Selling = invoice revenue net of tax, cancelled invoices excluded; Outstanding = the invoice balance.",
    [299], "Money rule pinned by tests (see the BF flag on profit figures for the wording).",
    ["invoiceSellingTotals", "balancePkr"])
add(B, "The booking detail posts nothing to the ledger; MONEY says its figures are 'read from the invoice and the ledger' and offers the invoice editor; the costing panel shows only to costing users, editing needs bookings.update, and posts nothing.",
    [259, 292], "Ledger money rule: only Invoices & Receipts posts.",
    ["read from the invoice and the ledger", "canSeeBookingCosts"])
add(B, "A task cannot be marked 'Not required' without a reason.",
    [260], "Audit of skipped work.",
    ["if (reason.trim().isEmpty) return;"])
add(B, "Deadlines are chosen with a date picker and carry a time-zone label.",
    [261], "Supplier deadlines are quoted in Saudi or Pakistan time (see BF flag on time zones).",
    ["tzLabel", "showDatePicker"])
add(B, "Cancelling needs bookings.cancel and records reason, penalty and refund owed; 'Mark refund paid' is the only control that ends the refund chase, asks first and reports success or failure.",
    [262, 280], "Refunds are money owed to customers.",
    ["Mark refund paid", "bookings.cancel"])
add(B, "A booking that no longer exists says so ('is not there any more') instead of spinning.",
    [263], "No endless spinner.",
    ["is not there any more"])
add(B, "The service form is drawn from the service spec; nights are counted from the dates, never typed; switching service keeps the answers both services share.",
    [264, 272], "One definition of each service's fields for form, documents and voucher.",
    ["bookingSpecFor(_kind).fields", "for (final f in spec.fields) _field(f)"])
add(B, "Cost and margin hidden unless Accounts or accounts.costing, and hidden cost is carried through an edit, never zeroed; Add booking never asks for cost, margin or profit.",
    [265, 267], "Owner directive: supplier cost is secret.",
    ["accounts.costing", "margin"])
add(B, "Add booking is one form and one write: 'Add booking', 'Customer name *', 'WhatsApp number', 'What was booked *', 'Selling price (PKR) *', 'Save & New', 'Save & Duplicate', 'Save & Open' and the service fields; refusals in words ('needs a customer name', 'what the customer is paying', 'still needs:', 'nothing was written' with the form kept open); 'ADDED IN THIS SITTING' panel and '<number> saved HH:MM'; reusing a saved booking clears the customer and supplier reference.",
    [266, 268, 269, 277], "Fast entry for operations; pinned by the Add booking widget test.",
    ["Save & Duplicate", "Selling price (PKR) *", "ADDED IN THIS SITTING", "nothing was written"])
add(B, "Lead conversion hands the booking form everything the lead knows (BookingPrefill.fromLead), keeps the lead id and request reference, and Add booking opens on the lead's service or the user's department.",
    [270, 276], "No retyping between lead and booking.",
    ["BookingPrefill.fromLead"])
add(B, "Booking number format MF-BKG-YYMMDD-NNNNN0, made once per save and used as the record id.",
    [271], "Numbering is a hard constraint (see BF flag on numbers made in the browser).",
    ["MF-BKG"])
add(B, "The booking pop-up and Add booking cannot be closed by a click on the dimmed background (to be extended to the service, cancel and deadline dialogs).",
    [273], "Prevents losing a half-typed booking.",
    ["barrierDismissible: false"])
add(B, "Calendar: reachable from Booking CRM ('Calendar'); draws every booking the user may see, not the current filter; events only from calendarEvents(); month and week share one grid and clicking an event opens the booking; Monday-first weeks; cancelled and on-hold bookings add no events; done tasks stay, struck through.",
    [274, 287, 288, 289, 290, 291], "Pinned by the calendar tests.",
    ["calendarEvents", "BookingCalendar(bookings: mine)", "_grid("])
add(B, "A new booking's service starts as 'On request', never 'Confirmed'; Confirmed needs a supplier reference to count.",
    [279], "Stops unconfirmed services looking confirmed.",
    ["On request"])
add(B, "The customer's email is saved in lower case (the customer's My Account page matches on it).",
    [278], "Customers find their bookings.",
    ["toLowerCase"])
add(B, "Booking documents are never deleted: uploading into a filled slot supersedes and keeps the old file; required slots come from each service's spec, cancelled services skipped; file bytes fetched only on Open; 600 KB limit with its message; upload notifies the booking's department and assignee ('booking.docs'); the panel is embedded in the booking detail.",
    [281, 282, 283, 284, 285, 286, 304], "Passports and tickets are evidence; tests forbid deletion.",
    ["supersededAt", "kBookingDocMaxBytes", "booking.docs", "BookingDocumentsPanel("])
add(B, "The cost dialog accepts a negative amount as a refund or downward correction.",
    [306], "Pinned by test ('a negative line is a correction downwards, not an error').",
    ["a negative line is a correction downwards"])
