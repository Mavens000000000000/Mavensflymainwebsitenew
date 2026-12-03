# Keep list part A: shell, quotation, voucher. src = indexes into INDEX.json must_keep.
K = []
def add(flow, behaviour, src, why, pats=(), named=None, xwhere=()):
    K.append(dict(flow=flow, behaviour=behaviour, src=list(src), why=why, pats=list(pats), named=named, xwhere=list(xwhere)))

Q = 'Quotation'
add(Q, "Autosave drafts with restore: a new quotation is autosaved every 4 seconds when it changed and once more when the builder closes unsaved; the slot is cleared the moment a save succeeds; the builder offers 'Restore draft' (never applied silently); the list shows 'Continue where you left off' with type, customer, travellers, step progress, 'Autosaved <age>', 'Continue building' and 'Discard draft'; the chip reads 'Autosave on' / 'Autosaved HH:mm'; fields the save does not carry (remarks, agent, document title, theme, language) are kept in the browser copy.",
    [50, 51, 52, 53, 54, 55, 56, 86, 93, 94, 95],
    "Agents are interrupted by calls and walk-ins all day; this is the only thing that stops a half-built quotation being lost. Named in the request.",
    ["Restore draft", "Continue where you left off", "Discard draft", "Autosaved", "autosaveAgeLabel"], named="Autosave drafts with restore")
add(Q, "Popup-guided quotation creation: 'New quotation' opens 'New quotation — what are you quoting?' (service cards with step counts computed from the real builder), then 'Who is this quotation for?' ('Customer name'), then 'Create draft & open builder' opens the builder prefilled; cancelling opens nothing.",
    [57, 58, 59, 96],
    "It turns a 7-step form into two simple questions before the builder; staff learned the console this way. Named in the request.",
    ["what are you quoting?", "Who is this quotation for?", "Create draft & open builder", "showNewQuotationFlow"], named="Popup-guided quotation creation")
add(Q, "Validity indicator: the step rail shows each step as valid, incomplete with the reason under its label, or still to do; the reasons are 'customer name missing', 'travellers missing', 'travel dates missing', 'agent details missing', 'stay dates missing', 'rate missing', 'duration missing', 'no priced lines yet'; display only, never blocks moving between steps.",
    [60, 61],
    "Agents see at a glance what is missing before they try to save. Named in the request.",
    ["customer name missing", "no priced lines yet", "QuotationStepValidity", "travellers missing"], named="Validity indicator")
add(Q, "Save gate: 'Save quotation' (and Ctrl+S / Ctrl+Enter) works only when all five readiness checks pass, and the line 'To save, still needed: …' sits under the buttons on every step.",
    [62, 63],
    "Stops incomplete quotations getting a number; tells the agent exactly what is missing.",
    ["To save, still needed", "Save quotation"])
add(Q, "The quotation number is issued only by the server on save (MFLY-<TYPE>-<YEAR>-<NNNN>, bookings MFLY-BKG-YYYY-NNNN, vouchers MFLY-VCH-YYYY-NNNN); the console only reads it back and shows the formats as patterns. After an 'upsert_failed' save the button 'Retry save with the SAME number' retries without taking a new number.",
    [64, 65, 106],
    "Numbering formats are a hard constraint; the same-number retry prevents gaps and duplicate numbers after a network failure.",
    ["Retry save with the SAME number", "upsert_failed", "MFLY-"])
add(Q, "Staged save progress and results: 'Saving quotation…', 'Rendering PDF…', 'Storing in Drive…' with elapsed seconds; 'Saved. Quotation number: MFLY-…' or 'Not saved. …'; a PDF failure after a successful save is a warning on a saved quotation, never a failed save.",
    [66, 67, 68],
    "A save can take many seconds; honest stages stop agents pressing Save again and creating a second quotation.",
    ["Rendering PDF…", "Storing in Drive…", "Saved. Quotation number", "Not saved."])
add(Q, "The 'Document' menu (Preview PDF, Print PDF, Download PDF, Save PDF to Drive, Preview voucher, Print voucher) plus visible 'Preview PDF' and 'Save quotation'; a PDF build failure says 'Could not build the PDF on this device. Try again.' with no raw error.",
    [69, 70],
    "These are the agent's daily document actions; the plain error replaced a technical one.",
    ["Save PDF to Drive", "Could not build the PDF on this device", "Preview voucher"])
add(Q, "PDF themes Premium and Simple: chosen per quotation on the last step ('Premium — 4-page magazine' / 'Simple — 1-page dense'), stored as 'premium' / 'simple', sent as the theme code, unknown codes fall back to Premium; the owner-only default theme setting; reopening a quotation restores its theme and stored-PDF link; renderQuotationPdf dispatches to the Premium or Simple builder, and the voucher PDF has the same two shells.",
    [73, 87, 125, 126, 134, 135],
    "PDF designs and themes must not change in the redesign (hard constraint). Named in the request.",
    ["Premium — 4-page magazine", "DocumentTheme.premium", "buildQuotationPdfPremium", "buildQuotationPdfSimple", "documentTheme"], named="PDF themes (Premium + Simple)")
add(Q, "Urdu/English pre-print language gate: the gate itself (showPrintLanguageDialog: 'Print language · پرنٹ کی زبان', 'Choose the language for this document.', 'English' / 'اردو (Urdu)', 'Cancel · منسوخ کریں' / 'Print · پرنٹ کریں'; cancelling builds no PDF; the choice is remembered for the session, default English), and in the quotation builder the last-step 'Document language' picker ('English' / 'Urdu — اردو'), which is the one language for preview, print, download and the stored PDF and is remembered for other screens. No PDF action on the Procurement Desk calls the gate today (see BF flag on the language question); nothing may change the gate itself.",
    [71, 72, 127, 128, 167],
    "Hard constraint: customers read Urdu or English; the owner's order is that language is chosen before a document is made. Named in the request.",
    ["showPrintLanguageDialog", "PrintLanguagePreference", "Document language", "Urdu — اردو", "DocumentLanguage.urdu"], named="Urdu/English pre-print language gate",
    xwhere=["lib/core/utils/export/print_language.dart:3"])
add(Q, "Sample and preview marks are decided by the data: a quotation PDF with no number is a sample (isSample) and a voucher with no number is a preview ('PREVIEW — NOT ISSUED'); a stored PDF always has its number stamped in first, so it is never a sample.",
    [74, 136, 129],
    "Stops an unnumbered quotation or voucher being mistaken for a real one.",
    ["isSample", "PREVIEW — NOT ISSUED", "isPreview", "quotationPdfStore"])
add(Q, "Reopening a saved quotation loads every field, with honest banners for not found, failed load and Sheets-only records.",
    [75],
    "Agents reopen old quotations daily; a wrong 'not found' would make them retype.",
    ["reopen hydration", "Sheets"])
add(Q, "Rate lists: the four rate masters load in parallel; a failure for one kind leaves the others working and never blocks typing a line by hand; sample rates are labelled as samples everywhere they can be picked; a rate of 0 prints as a dash; the masters are read-only in the console (edited in the Google Sheets workbook).",
    [76, 77, 90, 118],
    "A slow or failed rate list must not stop a quotation; sample prices must never look real.",
    ["mastersIsMock", "sample", "quotationMasters"])
add(Q, "Stable test handles in the builder: field keys per line ('visa-<n>-type', '-pax', '-rate', 'hotel-<n>-…', 'trn-<n>-…', 'svc-<n>-…'), ValueKey('discount-value'), and the step and button labels 'Visas', 'Hotels', 'Price summary', 'Payments & review', 'Add Adult line', 'Save quotation'.",
    [78, 79],
    "The automated tests find fields by these keys and labels; renaming them breaks the safety net.",
    ["discount-value", "Add Adult line", "Price summary", "Payments & review", "visa-0-"])
add(Q, "Keyboard shortcuts: Ctrl+S save, Ctrl+Enter next or save, Ctrl+P print, Esc back (all obey the save gate).",
    [80],
    "Fast agents work from the keyboard.",
    ["LogicalKeyboardKey.keyS", "LogicalKeyboardKey.enter", "LogicalKeyboardKey.escape"])
add(Q, "Pricing math: on-screen totals, the PDF and the saved totals come from the same functions (liveQuotationPricing, QuotationPricing: gross, discount types including Round To Total, blank discount = no discount, net, default exchange rate 77); the list's instant row uses the same grammar.",
    [81, 108, 109],
    "Pricing math is a hard constraint; one source of truth means the screen and the PDF can never disagree.",
    ["liveQuotationPricing", "QuotationPricing", "Round To Total", "defaultRoe"])
add(Q, "Stored-PDF actions once a quotation has a number (Preview, Print, Download, WhatsApp, Copy link, Email); link rule: stored URL first, else the Drive view link, else disabled with 'PDF not stored yet — save the PDF to Drive first'; 'PDF link copied'.",
    [83, 119, 122],
    "These are how the agent sends the quotation to the customer.",
    ["PDF not stored yet", "PDF link copied", "Copy link"])
add(Q, "List KPI strip on Quotations: four tappable cards 'Drafts', 'Sent to customer', 'Confirmed', 'Follow-up needed' (rendered in capitals) that set the Status filter.",
    [91, 92],
    "The agent's daily picture of their pipeline. Named in the request (the same pattern exists on other lists, listed under their flows).",
    ["SENT TO CUSTOMER", "FOLLOW-UP NEEDED", "DRAFTS"], named="List KPI strip")
add(Q, "Per-row quotation actions: 'Open / Edit', 'Download PDF', 'Print PDF', 'Share on WhatsApp', 'Duplicate', plus 'More actions' (Preview PDF, Copy link, Email) and the row's own Open; PDF actions are disabled with the reason until a PDF is stored.",
    [97, 122],
    "The five things an agent does to a quotation every day, one tap each. Named in the request.",
    ["Open / Edit", "Share on WhatsApp", "Download PDF", "Print PDF", "'Duplicate'"], named="Per-row Open/Edit, Download, Print, WhatsApp, Duplicate")
add(Q, "Duplicate rule: same content, no number, status Draft, payments cleared, 'prepared by' the viewer; a Sheets-only record refuses with 'was saved in the Sheets system — its lines cannot be duplicated'.",
    [98],
    "Lets agents reuse a quotation without copying its number or payments.",
    ["was saved in the Sheets system", "Duplicate"])
add(Q, "PDF status chip per row: 'PDF stored' / 'No PDF yet'.",
    [99],
    "Tells the agent whether the quotation can be sent yet.",
    ["PDF stored", "No PDF yet"])
add(Q, "Refresh keeps rows on screen while reloading (the bookings list reuses its data for 60 seconds, Refresh always re-reads); the list reloads after returning from the builder; a saved row appears at once and the builder tells the list on every successful save.",
    [82, 100, 117],
    "No blank list flashes; the saved quotation is visible immediately.",
    ["onSaved", "Refresh"])
add(Q, "Role scope on the quotation list: the owner sees all quotations, staff see their own (by 'prepared by').",
    [101],
    "Current visibility rule (see the BF flag on who sees other agents' quotations).",
    ["preparedBy"])
add(Q, "Quotation status colours are mapped onto the shared StatusTone grammar (decision written in the code).",
    [102],
    "One colour language across the console.",
    ["StatusTone"])
add(Q, "Loading and error states on the quotation and bookings lists: delayed skeleton keyed 'console-table-skeleton', 'Could not load quotations' with 'Try again'.",
    [103, 104],
    "An empty list is never shown while loading; failures are explained.",
    ["console-table-skeleton", "Could not load quotations"])
add(Q, "Remembered table state 'admin.quotations' and 'admin.quotation.bookings' (search, sort, columns, page survive leaving the section).",
    [105],
    "Agents come back to the list exactly as they left it.",
    ["admin.quotations", "admin.quotation.bookings"])
add(Q, "Wire values: status, client type, discount type, basis and scope labels are sent to and read from the server; the type code is the number prefix; eight quotation types with their section letters decide which builder steps exist; the 'confirmed family' (Confirmed, Partially Paid, Fully Paid, Paid Closed) feeds the Confirmed KPI and the voucher picker. Display wording may change only through a separate display map.",
    [107, 138, 139],
    "Backend contract: changing a label would change what the server receives.",
    ["isConfirmedFamily", "Paid Closed", "Partially Paid", "umrahFullPackage"])
add(Q, "The quotation module is one entry with three tabs (list, bookings and vouchers, masters) sharing one adapter, given the signed-in viewer.",
    [85, 2],
    "Keeps one source of data for all three tabs.",
    ["AdminQuotationModule", "admin_quotation_button"])
add(Q, "Document content sources: terms, included and excluded lists come from settings/docs (quotationTerms, quotationTermsUrdu, quotationIncluded, quotationExcluded); PDF fonts and logos load from assets/pdf/ with a built-in fallback.",
    [131, 132],
    "Document content and fonts are part of the PDF design (hard constraint).",
    ["quotationTermsUrdu", "DocPdfFonts", "quotationIncluded"])
add(Q, "Share text is amount-free (greeting, customer name, document kind and number, link); WhatsApp link rule (digits only, leading 0 becomes 92, no phone opens the share picker); email subject '<kind> <number> — MavensFLY Travel & Tours'.",
    [120, 121],
    "Prices belong in the PDF; vouchers are price-free; the number rule is shared with the desk.",
    ["MavensFLY Travel & Tours", "wa.me", "923"])
add(Q, "Line cards rebuild their text boxes with fresh keys whenever a draft is applied (restore, reopen, duplicate), so loaded values always show.",
    [89],
    "Without it a restored draft shows empty boxes.",
    [])
add(Q, "Golden images that pin today's look and need deliberate re-approval after a restyle: redesign-quotation-builder.png, redesign-quotation-review.png, redesign-quotation-button.png, phase1-builder-step7.png, plus list rows, list skeleton, vouchers tab and stored-PDF panel renders.",
    [84, 133],
    "They are the visual record of today's screens.",
    ["redesign-quotation-builder.png", "phase1-builder-step7", "redesign-quotation-review"])
add(Q, "Developer script that writes eight sample PDFs (Premium and Simple, quotation and voucher, English and Urdu).",
    [137],
    "The quick way to check PDF designs did not change.",
    ["render_sample_pdfs"])

V = 'Voucher'
add(V, "Voucher picker: a searchable list of confirmed quotations and bookings ('<booking> › <quotation>') that fills the number; the typed number stays as the fallback.",
    [110],
    "Staff no longer copy numbers by hand. Named in the request.",
    ["voucher tab: pick fills the number"], named="Voucher picker")
add(V, "A quotation booking row's 'Issue voucher' fills the voucher form's quotation number and switches to the VOUCHERS tab; 'Open quotation' opens the builder; 'Issued this session' lists what was issued.",
    [111, 112],
    "The one-click hand-off from a booking to its voucher.",
    ["Issued this session", "Open quotation", "Issue voucher"])
add(V, "Voucher money rule: vouchers are price-free. The quotation voucher is always requested with carriesAmounts: false and an amount refuses before any call; VoucherDocument.issue throws if any amount is present; bookings carry no money fields; the voucher PDF never prints an amount column.",
    [113, 116, 130, 134],
    "Hard constraint: a voucher sent to a hotel or transporter must never show what the customer paid.",
    ["carriesAmounts", "voucher_amount_local", "price-free", "VoucherDocument"])
add(V, "Voucher error codes and messages are shown as received: voucher_amount_local, voucher_failed (console), voucher_refused, voucher_state_unknown (server).",
    [114],
    "Error codes are a hard constraint; staff and support read them.",
    ["voucher_refused", "voucher_state_unknown", "voucher_failed"])
add(V, "Seven voucher scopes FULL / HOTEL / TRANSPORT / ZIYARAT / VISA / FLIGHT / TOUR, sent as their label.",
    [115],
    "Wire values the server reads.",
    ["ZIYARAT"])
add(V, "Procurement and Booking CRM vouchers: issue once, then the button shows the number and re-opens it ('Issue voucher' / 'Open voucher'); a 409 'not ready' answer is a dialog listing what to fix, never an error; all through the shared issueAndOpenVoucher with no local catch. On the desk, 'Open voucher' stays visible without either voucher right (pinned; see BF flag on buttons the database refuses).",
    [123, 161, 169, 172, 202, 258],
    "Issuing is idempotent on the server for these two routes; the not-ready list tells staff exactly what is missing.",
    ["issueAndOpenVoucher", "VoucherNotReady", "Open voucher"])
add(V, "Finance voucher PDF: per-row download ('Download voucher PDF'), gated on 'export', still available on voided vouchers.",
    [124, 313],
    "Accounts must be able to reprint any voucher, voided ones included, for the audit trail.",
    ["Download voucher PDF", "VoucherPdfDownloadButton"])
