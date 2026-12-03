# Behaviours the redesign must keep (KP)

Phase 0 of the staff console redesign. Read-only: nothing here has been changed in the console.

## What this is

The auditors listed 404 things that work today and must survive the redesign (restyled, never removed). Many were listed by several auditors, so they are merged here into **172 items**, grouped by the job staff are doing. For each: what the behaviour is, where it lives in the code, why it matters to the business, and which automated test or build check pins it today. "no test" means nothing in `test/`, `tool/rules/` or `tool/build/` checks it, so the redesign must take extra care there (or add a test).

Items per flow: Quotation 32, Booking 24, Voucher 7, Procurement 38, Accounts 22, Leads and marketing 11, Catalogue 10, Staff and settings 10, Shell 18. Items with no test: 64.

## The eight the request names

The owner's request names six behaviours to keep, plus the PDF themes and the Urdu/English pre-print language gate:

- **KP-001** Autosave drafts with restore: pinned by 4 test reference(s)
- **KP-002** Popup-guided quotation creation: pinned by 4 test reference(s)
- **KP-003** Validity indicator: pinned by 2 test reference(s)
- **KP-008** PDF themes (Premium + Simple): pinned by 2 test reference(s)
- **KP-009** Urdu/English pre-print language gate: pinned by 4 test reference(s)
- **KP-017** List KPI strip: pinned by 2 test reference(s)
- **KP-018** Per-row Open/Edit, Download, Print, WhatsApp, Duplicate: pinned by 2 test reference(s)
- **KP-057** Voucher picker: pinned by 1 test reference(s)

The list KPI strip and the per-row actions are named for the Quotations list; the same patterns on other lists (Procurement Desk, Booking CRM, Invoices, Leads, Group Tickets, Dashboard) are listed under their flows and should be kept the same way.

---

## Quotation (32)

### KP-001 **[named in the request: Autosave drafts with restore]**

Autosave drafts with restore: a new quotation is autosaved every 4 seconds when it changed and once more when the builder closes unsaved; the slot is cleared the moment a save succeeds; the builder offers 'Restore draft' (never applied silently); the list shows 'Continue where you left off' with type, customer, travellers, step progress, 'Autosaved <age>', 'Continue building' and 'Discard draft'; the chip reads 'Autosave on' / 'Autosaved HH:mm'; fields the save does not carry (remarks, agent, document title, theme, language) are kept in the browser copy.

**Why it matters.** Agents are interrupted by calls and walk-ins all day; this is the only thing that stops a half-built quotation being lost. Named in the request.

**Pinned by.** `test/quotation_phase2_test.dart:587 (pins "Restore draft")`; `test/quotation_phase2_test.dart:522 (pins "Continue where you left off")`; `test/quotation_phase2_test.dart:528 (pins "Discard draft")`; `test/quotation_phase2_test.dart:218 (pins "autosaveAgeLabel")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:161`; `lib/features/admin/quotation/admin_quotation_builder.dart:352`; `lib/features/admin/quotation/admin_quotation_builder.dart:187`; `lib/features/admin/quotation/quotation_draft_store.dart:60`; `lib/features/admin/quotation/quotation_draft_store.dart:172`; `lib/features/admin/quotation/admin_quotation_builder.dart:1090`; `lib/features/admin/quotation/admin_quotation_builder.dart:1054`; `lib/features/admin/quotation/quotation_draft_store.dart:85`; `lib/features/admin/quotation/admin_quotation_list.dart:683`; `test/quotation_phase2_test.dart:522`; `lib/features/admin/quotation/quotation_draft_store.dart:68`
- Audit groups: G03, G04 (11 source entries merged)

</details>

### KP-002 **[named in the request: Popup-guided quotation creation]**

Popup-guided quotation creation: 'New quotation' opens 'New quotation — what are you quoting?' (service cards with step counts computed from the real builder), then 'Who is this quotation for?' ('Customer name'), then 'Create draft & open builder' opens the builder prefilled; cancelling opens nothing.

**Why it matters.** It turns a 7-step form into two simple questions before the builder; staff learned the console this way. Named in the request.

**Pinned by.** `test/quotation_phase2_test.dart:396 (pins "what are you quoting?")`; `test/quotation_phase2_test.dart:403 (pins "Who is this quotation for?")`; `test/quotation_phase2_test.dart:407 (pins "Create draft & open builder")`; `test/quotation_phase2_test.dart:384 (pins "showNewQuotationFlow")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/quotation_new_flow.dart:28`; `lib/features/admin/quotation/quotation_new_flow.dart:153`; `lib/features/admin/quotation/quotation_new_flow.dart:67`; `lib/features/admin/quotation/admin_quotation_list.dart:274`
- Audit groups: G03, G04 (4 source entries merged)

</details>

### KP-003 **[named in the request: Validity indicator]**

Validity indicator: the step rail shows each step as valid, incomplete with the reason under its label, or still to do; the reasons are 'customer name missing', 'travellers missing', 'travel dates missing', 'agent details missing', 'stay dates missing', 'rate missing', 'duration missing', 'no priced lines yet'; display only, never blocks moving between steps.

**Why it matters.** Agents see at a glance what is missing before they try to save. Named in the request.

**Pinned by.** `test/quotation_phase2_test.dart:249 (pins "QuotationStepValidity")`; `test/quotation_phase2_test.dart:256 (pins "travellers missing")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:3445`; `lib/features/admin/quotation/quotation_step_validity.dart:42`
- Audit groups: G03 (2 source entries merged)

</details>

### KP-004

Save gate: 'Save quotation' (and Ctrl+S / Ctrl+Enter) works only when all five readiness checks pass, and the line 'To save, still needed: …' sits under the buttons on every step.

**Why it matters.** Stops incomplete quotations getting a number; tells the agent exactly what is missing.

**Pinned by.** `test/phase1_wizard_test.dart:459 (pins "group('readiness gating'")`; `test/phase1_wizard_test.dart:439 (pins "quotationReadinessChecks")`; `test/quotation_phase2_test.dart:324 (pins "quotationReadinessChecks")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:630`; `lib/features/admin/quotation/admin_quotation_builder.dart:3821`
- Audit groups: G03 (2 source entries merged)

</details>

### KP-005

The quotation number is issued only by the server on save (MFLY-<TYPE>-<YEAR>-<NNNN>, bookings MFLY-BKG-YYYY-NNNN, vouchers MFLY-VCH-YYYY-NNNN); the console only reads it back and shows the formats as patterns. After an 'upsert_failed' save the button 'Retry save with the SAME number' retries without taking a new number.

**Why it matters.** Numbering formats are a hard constraint; the same-number retry prevents gaps and duplicate numbers after a network failure.

**Pinned by.** `test/phase1_wizard_test.dart:607 (pins "Retry save with the SAME number")`; `test/phase1_wizard_test.dart:9 (pins "upsert_failed")`; `test/quotation_adapter_test.dart:571 (pins "upsert_failed")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:652`; `lib/features/admin/quotation/admin_quotation_builder.dart:2707`; `lib/features/admin/quotation/admin_quotation_models.dart:166`
- Audit groups: G03, G04 (3 source entries merged)

</details>

### KP-006

Staged save progress and results: 'Saving quotation…', 'Rendering PDF…', 'Storing in Drive…' with elapsed seconds; 'Saved. Quotation number: MFLY-…' or 'Not saved. …'; a PDF failure after a successful save is a warning on a saved quotation, never a failed save.

**Why it matters.** A save can take many seconds; honest stages stop agents pressing Save again and creating a second quotation.

**Pinned by.** `test/phase1_wizard_test.dart:567 (pins "Saved. Quotation number")`; `test/quotation_console_phase1_test.dart:683 (pins "Saved. Quotation number")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:202`; `lib/features/admin/quotation/admin_quotation_builder.dart:2726`; `lib/features/admin/quotation/admin_quotation_builder.dart:2733`
- Audit groups: G03 (3 source entries merged)

</details>

### KP-007

The 'Document' menu (Preview PDF, Print PDF, Download PDF, Save PDF to Drive, Preview voucher, Print voucher) plus visible 'Preview PDF' and 'Save quotation'; a PDF build failure says 'Could not build the PDF on this device. Try again.' with no raw error.

**Why it matters.** These are the agent's daily document actions; the plain error replaced a technical one.

**Pinned by.** `test/d09_local_pdf_test.dart:468 (pins "Save PDF to Drive")`; `test/quotation_console_phase1_test.dart:578 (pins "Save PDF to Drive")`; `test/quotation_console_phase1_test.dart:648 (pins "Could not build the PDF on this device")`; `test/quotation_console_phase1_test.dart:574 (pins "Preview voucher")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:3692`; `lib/features/admin/quotation/admin_quotation_builder.dart:911`
- Audit groups: G03 (2 source entries merged)

</details>

### KP-008 **[named in the request: PDF themes (Premium + Simple)]**

PDF themes Premium and Simple: chosen per quotation on the last step ('Premium — 4-page magazine' / 'Simple — 1-page dense'), stored as 'premium' / 'simple', sent as the theme code, unknown codes fall back to Premium; the owner-only default theme setting; reopening a quotation restores its theme and stored-PDF link; renderQuotationPdf dispatches to the Premium or Simple builder, and the voucher PDF has the same two shells.

**Why it matters.** PDF designs and themes must not change in the redesign (hard constraint). Named in the request.

**Pinned by.** `test/d09_local_pdf_test.dart:56 (pins "DocumentTheme.premium")`; `test/document_theme_test.dart:17 (pins "DocumentTheme.premium")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:2604`; `lib/features/admin/quotation/admin_quotation_builder.dart:436`; `lib/features/admin/quotation/document/document_pdf.dart:20`; `lib/features/admin/quotation/document/document_models.dart:20`; `lib/features/admin/quotation/document/voucher_pdf.dart:23`; `lib/features/admin/quotation/document/document_models.dart:68`
- Audit groups: G03, G04 (6 source entries merged)

</details>

### KP-009 **[named in the request: Urdu/English pre-print language gate]**

Urdu/English pre-print language gate: the gate itself (showPrintLanguageDialog: 'Print language · پرنٹ کی زبان', 'Choose the language for this document.', 'English' / 'اردو (Urdu)', 'Cancel · منسوخ کریں' / 'Print · پرنٹ کریں'; cancelling builds no PDF; the choice is remembered for the session, default English), and in the quotation builder the last-step 'Document language' picker ('English' / 'Urdu — اردو'), which is the one language for preview, print, download and the stored PDF and is remembered for other screens. No PDF action on the Procurement Desk calls the gate today (see BF flag on the language question); nothing may change the gate itself.

**Why it matters.** Hard constraint: customers read Urdu or English; the owner's order is that language is chosen before a document is made. Named in the request.

**Pinned by.** `test/quotation_console_phase1_test.dart:319 (pins "PrintLanguagePreference")`; `test/quotation_console_phase1_test.dart:595 (pins "Urdu — اردو")`; `test/quotation_adapter_test.dart:364 (pins "DocumentLanguage.urdu")`; `test/quotation_console_phase1_test.dart:379 (pins "DocumentLanguage.urdu")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:2632`; `lib/features/admin/quotation/admin_quotation_builder.dart:819`; `lib/features/admin/quotation/document/document_models.dart:42`; `lib/core/utils/export/print_language.dart:44`; `lib/features/admin/admin_hotel_desk.dart:2267`; `lib/core/utils/export/print_language.dart:3`
- Audit groups: G03, G04, G05 (5 source entries merged)

</details>

### KP-010

Sample and preview marks are decided by the data: a quotation PDF with no number is a sample (isSample) and a voucher with no number is a preview ('PREVIEW — NOT ISSUED'); a stored PDF always has its number stamped in first, so it is never a sample.

**Why it matters.** Stops an unnumbered quotation or voucher being mistaken for a real one.

**Pinned by.** `test/d09_local_pdf_test.dart:290 (pins "isSample")`; `test/quotation_console_phase1_test.dart:376 (pins "PREVIEW — NOT ISSUED")`; `test/phase1_goldens_test.dart:347 (pins "isPreview")`; `test/quotation_console_phase1_test.dart:337 (pins "isPreview")`; `test/d09_local_pdf_test.dart:14 (pins "quotationPdfStore")`; `test/quotation_adapter_test.dart:523 (pins "quotationPdfStore")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:877`; `lib/features/admin/quotation/document/document_models.dart:372`; `lib/features/admin/quotation/quotation_adapter.dart:1101`
- Audit groups: G03, G04 (3 source entries merged)

</details>

### KP-011

Reopening a saved quotation loads every field, with honest banners for not found, failed load and Sheets-only records.

**Why it matters.** Agents reopen old quotations daily; a wrong 'not found' would make them retype.

**Pinned by.** `test/phase1_wizard_test.dart:56 (pins "reopen hydration")`; `test/quotation_adapter_test.dart:271 (pins "reopen hydration")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:415`
- Audit groups: G03 (1 source entries merged)

</details>

### KP-012

Rate lists: the four rate masters load in parallel; a failure for one kind leaves the others working and never blocks typing a line by hand; sample rates are labelled as samples everywhere they can be picked; a rate of 0 prints as a dash; the masters are read-only in the console (edited in the Google Sheets workbook).

**Why it matters.** A slow or failed rate list must not stop a quotation; sample prices must never look real.

**Pinned by.** `test/phase1_goldens_test.dart:89 (pins "mastersIsMock")`; `test/phase1_wizard_test.dart:161 (pins "mastersIsMock")`; `test/quotation_adapter_test.dart:894 (pins "quotationMasters")`; `tool/rules/quotationnative.test.mjs:427 (pins "quotationMasters")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:376`; `lib/features/admin/quotation/admin_quotation_builder.dart:3250`; `lib/features/admin/quotation/admin_quotation_builder.dart:381`; `lib/features/admin/quotation/admin_quotation_masters.dart:127`
- Audit groups: G03, G04 (4 source entries merged)

</details>

### KP-013

Stable test handles in the builder: field keys per line ('visa-<n>-type', '-pax', '-rate', 'hotel-<n>-…', 'trn-<n>-…', 'svc-<n>-…'), ValueKey('discount-value'), and the step and button labels 'Visas', 'Hotels', 'Price summary', 'Payments & review', 'Add Adult line', 'Save quotation'.

**Why it matters.** The automated tests find fields by these keys and labels; renaming them breaks the safety net.

**Pinned by.** `test/phase1_goldens_test.dart:185 (pins "Add Adult line")`; `test/phase1_wizard_test.dart:240 (pins "Add Adult line")`; `test/phase1_wizard_test.dart:687 (pins "Price summary")`; `test/admin_redesign_golden_test.dart:237 (pins "Payments & review")`; `test/phase1_goldens_test.dart:207 (pins "Payments & review")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:1748`; `lib/features/admin/quotation/admin_quotation_builder.dart:1308`
- Audit groups: G03 (2 source entries merged)

</details>

### KP-014

Keyboard shortcuts: Ctrl+S save, Ctrl+Enter next or save, Ctrl+P print, Esc back (all obey the save gate).

**Why it matters.** Fast agents work from the keyboard.

**Pinned by.** `test/quotation_phase2_test.dart:617 (pins "LogicalKeyboardKey.keyS")`; `test/quotation_phase2_test.dart:624 (pins "LogicalKeyboardKey.enter")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:1163`
- Audit groups: G03 (1 source entries merged)

</details>

### KP-015

Pricing math: on-screen totals, the PDF and the saved totals come from the same functions (liveQuotationPricing, QuotationPricing: gross, discount types including Round To Total, blank discount = no discount, net, default exchange rate 77); the list's instant row uses the same grammar.

**Why it matters.** Pricing math is a hard constraint; one source of truth means the screen and the PDF can never disagree.

**Pinned by.** `test/phase1_wizard_test.dart:193 (pins "liveQuotationPricing")`; `test/phase1_wizard_test.dart:189 (pins "QuotationPricing")`; `test/quotation_adapter_test.dart:441 (pins "QuotationPricing")`; `test/phase1_wizard_test.dart:328 (pins "Round To Total")`; `tool/rules/quotationadapter.test.mjs:274 (pins "Round To Total")`; `test/quotation_adapter_test.dart:441 (pins "defaultRoe")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:569`; `lib/features/admin/quotation/admin_quotation_models.dart:517`; `lib/features/admin/quotation/document/document_wiring.dart:107`
- Audit groups: G03, G04 (3 source entries merged)

</details>

### KP-016

Stored-PDF actions once a quotation has a number (Preview, Print, Download, WhatsApp, Copy link, Email); link rule: stored URL first, else the Drive view link, else disabled with 'PDF not stored yet — save the PDF to Drive first'; 'PDF link copied'.

**Why it matters.** These are how the agent sends the quotation to the customer.

**Pinned by.** `test/quotation_pdf_actions_test.dart:127 (pins "PDF not stored yet")`; `test/quotation_pdf_actions_test.dart:192 (pins "PDF link copied")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:2795`; `lib/features/admin/quotation/quotation_pdf_actions.dart:39`; `test/quotation_pdf_actions_test.dart:118`
- Audit groups: G03, G04 (3 source entries merged)

</details>

### KP-017 **[named in the request: List KPI strip]**

List KPI strip on Quotations: four tappable cards 'Drafts', 'Sent to customer', 'Confirmed', 'Follow-up needed' (rendered in capitals) that set the Status filter.

**Why it matters.** The agent's daily picture of their pipeline. Named in the request (the same pattern exists on other lists, listed under their flows).

**Pinned by.** `test/quotation_phase2_test.dart:483 (pins "SENT TO CUSTOMER")`; `test/quotation_phase2_test.dart:485 (pins "FOLLOW-UP NEEDED")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_list.dart:627`; `test/quotation_phase2_test.dart:482`
- Audit groups: G04 (2 source entries merged)

</details>

### KP-018 **[named in the request: Per-row Open/Edit, Download, Print, WhatsApp, Duplicate]**

Per-row quotation actions: 'Open / Edit', 'Download PDF', 'Print PDF', 'Share on WhatsApp', 'Duplicate', plus 'More actions' (Preview PDF, Copy link, Email) and the row's own Open; PDF actions are disabled with the reason until a PDF is stored.

**Why it matters.** The five things an agent does to a quotation every day, one tap each. Named in the request.

**Pinned by.** `test/quotation_phase2_test.dart:492 (pins "Open / Edit")`; `test/quotation_pdf_actions_test.dart:206 (pins "Share on WhatsApp")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_list.dart:797`; `test/quotation_pdf_actions_test.dart:118`
- Audit groups: G04 (2 source entries merged)

</details>

### KP-019

Duplicate rule: same content, no number, status Draft, payments cleared, 'prepared by' the viewer; a Sheets-only record refuses with 'was saved in the Sheets system — its lines cannot be duplicated'.

**Why it matters.** Lets agents reuse a quotation without copying its number or payments.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_list.dart:333`
- Audit groups: G04 (1 source entries merged)

</details>

### KP-020

PDF status chip per row: 'PDF stored' / 'No PDF yet'.

**Why it matters.** Tells the agent whether the quotation can be sent yet.

**Pinned by.** `test/quotation_phase2_test.dart:488 (pins "PDF stored")`; `test/quotation_phase2_test.dart:489 (pins "No PDF yet")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_list.dart:587`
- Audit groups: G04 (1 source entries merged)

</details>

### KP-021

Refresh keeps rows on screen while reloading (the bookings list reuses its data for 60 seconds, Refresh always re-reads); the list reloads after returning from the builder; a saved row appears at once and the builder tells the list on every successful save.

**Why it matters.** No blank list flashes; the saved quotation is visible immediately.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:658`; `lib/features/admin/quotation/admin_quotation_list.dart:133`; `lib/features/admin/quotation/admin_quotation_bookings.dart:199`
- Audit groups: G03, G04 (3 source entries merged)

</details>

### KP-022

Role scope on the quotation list: the owner sees all quotations, staff see their own (by 'prepared by').

**Why it matters.** Current visibility rule (see the BF flag on who sees other agents' quotations).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_list.dart:175`
- Audit groups: G04 (1 source entries merged)

</details>

### KP-023

Quotation status colours are mapped onto the shared StatusTone grammar (decision written in the code).

**Why it matters.** One colour language across the console.

**Pinned by.** `test/console_states_test.dart:141 (pins "StatusTone")`; `tool/build/check_contrast.mjs:131 (pins "StatusTone")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_list.dart:203`
- Audit groups: G04 (1 source entries merged)

</details>

### KP-024

Loading and error states on the quotation and bookings lists: delayed skeleton keyed 'console-table-skeleton', 'Could not load quotations' with 'Try again'.

**Why it matters.** An empty list is never shown while loading; failures are explained.

**Pinned by.** `test/quotation_console_phase1_test.dart:523 (pins "console-table-skeleton")`; `test/phase1_wizard_test.dart:792 (pins "Could not load quotations")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_list.dart:487`; `test/quotation_console_phase1_test.dart:523`
- Audit groups: G04 (2 source entries merged)

</details>

### KP-025

Remembered table state 'admin.quotations' and 'admin.quotation.bookings' (search, sort, columns, page survive leaving the section).

**Why it matters.** Agents come back to the list exactly as they left it.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_list.dart:504`
- Audit groups: G04 (1 source entries merged)

</details>

### KP-026

Wire values: status, client type, discount type, basis and scope labels are sent to and read from the server; the type code is the number prefix; eight quotation types with their section letters decide which builder steps exist; the 'confirmed family' (Confirmed, Partially Paid, Fully Paid, Paid Closed) feeds the Confirmed KPI and the voucher picker. Display wording may change only through a separate display map.

**Why it matters.** Backend contract: changing a label would change what the server receives.

**Pinned by.** `test/d09_local_pdf_test.dart:58 (pins "umrahFullPackage")`; `test/phase1_goldens_test.dart:239 (pins "umrahFullPackage")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/quotation_adapter.dart:254`; `lib/features/admin/quotation/admin_quotation_models.dart:27`; `lib/features/admin/quotation/admin_quotation_models.dart:80`
- Audit groups: G04 (3 source entries merged)

</details>

### KP-027

The quotation module is one entry with three tabs (list, bookings and vouchers, masters) sharing one adapter, given the signed-in viewer.

**Why it matters.** Keeps one source of data for all three tabs.

**Pinned by.** `test/admin_redesign_golden_test.dart:28 (pins "admin_quotation_button")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/widgets/admin_quotation_button.dart:30`; `lib/features/admin/admin_dashboard.dart:479`
- Audit groups: G03, G01 (2 source entries merged)

</details>

### KP-028

Document content sources: terms, included and excluded lists come from settings/docs (quotationTerms, quotationTermsUrdu, quotationIncluded, quotationExcluded); PDF fonts and logos load from assets/pdf/ with a built-in fallback.

**Why it matters.** Document content and fonts are part of the PDF design (hard constraint).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/document/document_wiring.dart:426`; `lib/features/admin/quotation/document/document_pdf_fonts.dart:63`
- Audit groups: G04 (2 source entries merged)

</details>

### KP-029

Share text is amount-free (greeting, customer name, document kind and number, link); WhatsApp link rule (digits only, leading 0 becomes 92, no phone opens the share picker); email subject '<kind> <number> — MavensFLY Travel & Tours'.

**Why it matters.** Prices belong in the PDF; vouchers are price-free; the number rule is shared with the desk.

**Pinned by.** `test/quotation_pdf_actions_test.dart:59 (pins "MavensFLY Travel & Tours")`; `tool/rules/quotationnative5.test.mjs:172 (pins "MavensFLY Travel & Tours")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/quotation_pdf_actions.dart:49`; `lib/features/admin/quotation/quotation_pdf_actions.dart:64`
- Audit groups: G04 (2 source entries merged)

</details>

### KP-030

Line cards rebuild their text boxes with fresh keys whenever a draft is applied (restore, reopen, duplicate), so loaded values always show.

**Why it matters.** Without it a restored draft shows empty boxes.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:507`
- Audit groups: G03 (1 source entries merged)

</details>

### KP-031

Golden images that pin today's look and need deliberate re-approval after a restyle: redesign-quotation-builder.png, redesign-quotation-review.png, redesign-quotation-button.png, phase1-builder-step7.png, plus list rows, list skeleton, vouchers tab and stored-PDF panel renders.

**Why it matters.** They are the visual record of today's screens.

**Pinned by.** `test/admin_redesign_golden_test.dart:224 (pins "redesign-quotation-builder.png")`; `test/phase1_goldens_test.dart:212 (pins "phase1-builder-step7")`; `test/admin_redesign_golden_test.dart:248 (pins "redesign-quotation-review")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_builder.dart:67`; `test/phase1_goldens_test.dart:226`
- Audit groups: G03, G04 (2 source entries merged)

</details>

### KP-032

Developer script that writes eight sample PDFs (Premium and Simple, quotation and voucher, English and Urdu).

**Why it matters.** The quick way to check PDF designs did not change.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/document/render_sample_pdfs.dart:19`
- Audit groups: G04 (1 source entries merged)

</details>

## Booking (24)

### KP-033

Booking CRM KPI strip: nine tappable tiles whose counts come from the same lens rules as the list (applyLens, BookingLens ids and labels).

**Why it matters.** Operations' daily picture; counts and list can never disagree.

**Pinned by.** `test/booking_lens_test.dart:59 (pins "applyLens")`; `test/booking_lifecycle_test.dart:232 (pins "applyLens")`; `test/booking_lens_test.dart:58 (pins "BookingLens")`; `test/booking_lifecycle_test.dart:232 (pins "BookingLens")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_booking_crm.dart:384`; `lib/features/admin/admin_booking_crm.dart:131`
- Audit groups: G08 (2 source entries merged)

</details>

### KP-034

Deep search: one box finds a booking by PNR, supplier reference, supplier name, invoice or quotation number and any service field, through a hidden column that is not exported.

**Why it matters.** Staff search by whatever the customer or supplier quotes.

**Pinned by.** `test/booking_crm_table_test.dart:108 (pins "_deep")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_booking_crm.dart:658`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-035

Booking table: stable unique column ids, numeric sort keys, days-to-travel sorts by number with no date last; opens sorted by soonest travel; 'Needs doing' states the problem in words (bookingProblems).

**Why it matters.** Pinned by the table tests.

**Pinned by.** `test/booking_crm_table_test.dart:162 (pins "bookingProblems")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_booking_crm.dart:519`; `lib/features/admin/admin_booking_crm.dart:677`; `lib/features/admin/admin_booking_crm.dart:281`
- Audit groups: G08 (3 source entries merged)

</details>

### KP-036

Per-row Open and the Quick view peek with its own Open button; booking alerts in the bell open the booking.

**Why it matters.** Restyle, never remove.

**Pinned by.** `test/booking_lens_test.dart:382 (pins "showBookingDetail(context, b.number)")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_booking_crm.dart:360`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-037

'Load older' widens the 300-booking window; CSV export of what is on screen.

**Why it matters.** The only way to reach older bookings (see BF flag on partial totals).

**Pinned by.** `test/booking_lens_test.dart:354 (pins "bookingWindowProvider.notifier")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_booking_crm.dart:436`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-038

Write actions are hidden from view-only staff (bookings.update; canManage).

**Why it matters.** Pinned as source text.

**Pinned by.** `test/booking_lens_test.dart:267 (pins "staffCan(me, 'bookings.update')")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_booking_crm.dart:244`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-039

Booking reports: 'Reports' opens the drawer; preview, Excel and PDF are the same table; exports through the shared branded writers (report number MF-RPT-, design unchanged); department-scoped via myBookingsProvider; the hint keeps the words 'Load more'; preview capped at 60 rows with 'Showing the first N of M. The export contains all of them.'; exports disabled when empty or busy; file names mavensfly-bookings-<report>-<period>-<yyyymmdd>; the PDF note states filter, row count and date; no placeholder text; cost reports hidden from staff without costing rights and no non-cost report carries a cost column.

**Why it matters.** Pinned by the reports tests; the PDF design is a hard constraint.

**Pinned by.** `test/booking_lens_test.dart:443 (pins "showBookingReports(context)")`; `test/booking_costs_test.dart:128 (pins "buildBookingReport(")`; `test/booking_lifecycle_test.dart:245 (pins "buildBookingReport(")`; `test/booking_reports_test.dart:526 (pins "table.isEmpty || _busy")`; `test/booking_costs_test.dart:100 (pins "needsCosts")`; `test/booking_lens_test.dart:351 (pins "Load more")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_booking_crm.dart:318`; `lib/features/admin/booking_reports_panel.dart:80-82`; `lib/features/admin/booking_reports_panel.dart:237-250`; `lib/features/admin/booking_reports_panel.dart:68`; `lib/features/admin/booking_reports_panel.dart:227`; `lib/features/admin/booking_reports_panel.dart:140`; `lib/features/admin/booking_reports_panel.dart:303-308`; `lib/features/admin/booking_reports.dart:617-624`; `lib/features/admin/booking_reports.dart:631-640`; `lib/features/admin/booking_reports_panel.dart:235`; `lib/features/admin/booking_reports.dart:239-273`; `lib/features/admin/booking_reports_panel.dart:34`
- Audit groups: G08, G09 (12 source entries merged)

</details>

### KP-040

Report money rules: Selling = invoice revenue net of tax, cancelled invoices excluded; Outstanding = the invoice balance.

**Why it matters.** Money rule pinned by tests (see the BF flag on profit figures for the wording).

**Pinned by.** `test/booking_reports_outstanding_test.dart:3 (pins "invoiceSellingTotals")`; `test/booking_reports_test.dart:581 (pins "invoiceSellingTotals")`; `test/invoice_ledger_test.dart:72 (pins "balancePkr")`; `test/invoice_table_test.dart:84 (pins "balancePkr")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_reports.dart:654-684`
- Audit groups: G09 (1 source entries merged)

</details>

### KP-041

The booking detail posts nothing to the ledger; MONEY says its figures are 'read from the invoice and the ledger' and offers the invoice editor; the costing panel shows only to costing users, editing needs bookings.update, and posts nothing.

**Why it matters.** Ledger money rule: only Invoices & Receipts posts.

**Pinned by.** `test/booking_lens_test.dart:312 (pins "read from the invoice and the ledger")`; `test/booking_costs_test.dart:41 (pins "canSeeBookingCosts")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_detail.dart:264`; `lib/features/admin/booking_costing.dart:46-58`
- Audit groups: G08, G09 (2 source entries merged)

</details>

### KP-042

A task cannot be marked 'Not required' without a reason.

**Why it matters.** Audit of skipped work.

**Pinned by.** `test/booking_lens_test.dart:320 (pins "if (reason.trim().isEmpty) return;")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_detail.dart:699`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-043

Deadlines are chosen with a date picker and carry a time-zone label.

**Why it matters.** Supplier deadlines are quoted in Saudi or Pakistan time (see BF flag on time zones).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_detail.dart:1075`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-044

Cancelling needs bookings.cancel and records reason, penalty and refund owed; 'Mark refund paid' is the only control that ends the refund chase, asks first and reports success or failure.

**Why it matters.** Refunds are money owed to customers.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_detail.dart:120`; `lib/features/admin/booking_detail.dart:226`
- Audit groups: G08 (2 source entries merged)

</details>

### KP-045

A booking that no longer exists says so ('is not there any more') instead of spinning.

**Why it matters.** No endless spinner.

**Pinned by.** `test/booking_lens_test.dart:369 (pins "is not there any more")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_detail.dart:57`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-046

The service form is drawn from the service spec; nights are counted from the dates, never typed; switching service keeps the answers both services share.

**Why it matters.** One definition of each service's fields for form, documents and voucher.

**Pinned by.** `test/booking_lens_test.dart:375 (pins "bookingSpecFor(_kind).fields")`; `test/booking_lens_test.dart:376 (pins "for (final f in spec.fields) _field(f)")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_detail.dart:944`; `lib/features/admin/booking_service_form.dart:146`
- Audit groups: G08 (2 source entries merged)

</details>

### KP-047

Cost and margin hidden unless Accounts or accounts.costing, and hidden cost is carried through an edit, never zeroed; Add booking never asks for cost, margin or profit.

**Why it matters.** Owner directive: supplier cost is secret.

**Pinned by.** `test/booking_quick_add_widget_test.dart:94 (pins "it never asks the desk what the booking cost")`; `test/booking_costs_test.dart:41 (pins "canSeeBookingCosts")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_detail.dart:79`; `lib/features/admin/booking_quick_add.dart:339`
- Audit groups: G08 (2 source entries merged)

</details>

### KP-048

Add booking is one form and one write: 'Add booking', 'Customer name *', 'WhatsApp number', 'What was booked *', 'Selling price (PKR) *', 'Save & New', 'Save & Duplicate', 'Save & Open' and the service fields; refusals in words ('needs a customer name', 'what the customer is paying', 'still needs:', 'nothing was written' with the form kept open); 'ADDED IN THIS SITTING' panel and '<number> saved HH:MM'; reusing a saved booking clears the customer and supplier reference.

**Why it matters.** Fast entry for operations; pinned by the Add booking widget test.

**Pinned by.** `test/booking_quick_add_widget_test.dart:138 (pins "Save & Duplicate")`; `test/booking_quick_add_widget_test.dart:89 (pins "Selling price (PKR) *")`; `test/booking_quick_add_widget_test.dart:146 (pins "ADDED IN THIS SITTING")`; `test/booking_lens_test.dart:467 (pins "nothing was written")`; `tool/rules/gateway.test.mjs:235 (pins "nothing was written")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_quick_add.dart:211`; `lib/features/admin/booking_quick_add.dart:593`; `lib/features/admin/booking_quick_add.dart:477`; `lib/features/admin/booking_quick_add.dart:570`
- Audit groups: G08 (4 source entries merged)

</details>

### KP-049

Lead conversion hands the booking form everything the lead knows (BookingPrefill.fromLead), keeps the lead id and request reference, and Add booking opens on the lead's service or the user's department.

**Why it matters.** No retyping between lead and booking.

**Pinned by.** `test/booking_lens_test.dart:260 (pins "BookingPrefill.fromLead")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_quick_add.dart:82`; `lib/features/admin/booking_quick_add.dart:170`
- Audit groups: G08 (2 source entries merged)

</details>

### KP-050

Booking number format MF-BKG-YYMMDD-NNNNN0, made once per save and used as the record id.

**Why it matters.** Numbering is a hard constraint (see BF flag on numbers made in the browser).

**Pinned by.** `test/doc_number_test.dart:34 (pins "does not repeat itself across a run of documents")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_quick_add.dart:620`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-051

The booking pop-up and Add booking cannot be closed by a click on the dimmed background (to be extended to the service, cancel and deadline dialogs).

**Why it matters.** Prevents losing a half-typed booking.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_detail.dart:39`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-052

Calendar: reachable from Booking CRM ('Calendar'); draws every booking the user may see, not the current filter; events only from calendarEvents(); month and week share one grid and clicking an event opens the booking; Monday-first weeks; cancelled and on-hold bookings add no events; done tasks stay, struck through.

**Why it matters.** Pinned by the calendar tests.

**Pinned by.** `test/booking_calendar_test.dart:250 (pins "calendarEvents")`; `test/booking_lifecycle_test.dart:279 (pins "calendarEvents")`; `test/booking_calendar_test.dart:370 (pins "BookingCalendar(bookings: mine)")`; `test/booking_calendar_test.dart:365 (pins "_grid(")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_booking_crm.dart:342`; `lib/features/admin/booking_calendar_view.dart:36-37`; `lib/features/admin/booking_calendar_view.dart:210`; `lib/features/admin/booking_calendar_view.dart:20`; `lib/features/admin/booking_calendar.dart:209-231`; `lib/features/admin/booking_calendar.dart:96`
- Audit groups: G08, G09 (6 source entries merged)

</details>

### KP-053

A new booking's service starts as 'On request', never 'Confirmed'; Confirmed needs a supplier reference to count.

**Why it matters.** Stops unconfirmed services looking confirmed.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_quick_add.dart:641`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-054

The customer's email is saved in lower case (the customer's My Account page matches on it).

**Why it matters.** Customers find their bookings.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_quick_add.dart:624`
- Audit groups: G08 (1 source entries merged)

</details>

### KP-055

Booking documents are never deleted: uploading into a filled slot supersedes and keeps the old file; required slots come from each service's spec, cancelled services skipped; file bytes fetched only on Open; 600 KB limit with its message; upload notifies the booking's department and assignee ('booking.docs'); the panel is embedded in the booking detail.

**Why it matters.** Passports and tickets are evidence; tests forbid deletion.

**Pinned by.** `test/booking_documents_test.dart:47 (pins "supersededAt")`; `test/booking_documents_test.dart:236 (pins "kBookingDocMaxBytes")`; `test/booking_documents_test.dart:250 (pins "BookingDocumentsPanel(")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_documents.dart:242-245`; `lib/features/admin/booking_documents.dart:133-156`; `lib/features/admin/booking_documents.dart:225`; `lib/features/admin/booking_documents_panel.dart:223-230`; `lib/features/admin/booking_documents_panel.dart:263-275`; `lib/features/admin/booking_documents_panel.dart:34`; `lib/features/admin/booking_documents.dart:33`
- Audit groups: G09 (7 source entries merged)

</details>

### KP-056

The cost dialog accepts a negative amount as a refund or downward correction.

**Why it matters.** Pinned by test ('a negative line is a correction downwards, not an error').

**Pinned by.** `test/booking_costs_test.dart:165 (pins "a negative line is a correction downwards")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/booking_costing.dart:267-268`
- Audit groups: G09 (1 source entries merged)

</details>

## Voucher (7)

### KP-057 **[named in the request: Voucher picker]**

Voucher picker: a searchable list of confirmed quotations and bookings ('<booking> › <quotation>') that fills the number; the typed number stays as the fallback.

**Why it matters.** Staff no longer copy numbers by hand. Named in the request.

**Pinned by.** `test/quotation_phase2_test.dart:634 (pins "voucher tab: pick fills the number")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_bookings.dart:723`
- Audit groups: G04 (1 source entries merged)

</details>

### KP-058

A quotation booking row's 'Issue voucher' fills the voucher form's quotation number and switches to the VOUCHERS tab; 'Open quotation' opens the builder; 'Issued this session' lists what was issued.

**Why it matters.** The one-click hand-off from a booking to its voucher.

**Pinned by.** `test/quotation_phase2_test.dart:685 (pins "Issued this session")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_bookings.dart:165`; `test/quotation_phase2_test.dart:668`
- Audit groups: G04 (2 source entries merged)

</details>

### KP-059

Voucher money rule: vouchers are price-free. The quotation voucher is always requested with carriesAmounts: false and an amount refuses before any call; VoucherDocument.issue throws if any amount is present; bookings carry no money fields; the voucher PDF never prints an amount column.

**Why it matters.** Hard constraint: a voucher sent to a hotel or transporter must never show what the customer paid.

**Pinned by.** `test/phase1_goldens_test.dart:74 (pins "carriesAmounts")`; `test/phase1_wizard_test.dart:141 (pins "carriesAmounts")`; `test/quotation_adapter_test.dart:707 (pins "voucher_amount_local")`; `test/document_theme_test.dart:1 (pins "price-free")`; `test/document_theme_test.dart:53 (pins "VoucherDocument")`; `test/phase1_goldens_test.dart:306 (pins "VoucherDocument")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_bookings.dart:525`; `lib/features/admin/quotation/admin_quotation_bookings.dart:31`; `lib/features/admin/quotation/document/document_models.dart:414`; `lib/features/admin/quotation/document/voucher_pdf.dart:23`
- Audit groups: G04 (4 source entries merged)

</details>

### KP-060

Voucher error codes and messages are shown as received: voucher_amount_local, voucher_failed (console), voucher_refused, voucher_state_unknown (server).

**Why it matters.** Error codes are a hard constraint; staff and support read them.

**Pinned by.** `test/quotation_adapter_test.dart:677 (pins "voucher_refused")`; `tool/rules/quotationadapter.test.mjs:359 (pins "voucher_refused")`; `tool/rules/quotationadapter.test.mjs:31 (pins "voucher_state_unknown")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/quotation_adapter.dart:1601`
- Audit groups: G04 (1 source entries merged)

</details>

### KP-061

Seven voucher scopes FULL / HOTEL / TRANSPORT / ZIYARAT / VISA / FLIGHT / TOUR, sent as their label.

**Why it matters.** Wire values the server reads.

**Pinned by.** `tool/rules/quotationnative2.test.mjs:729 (pins "ZIYARAT")`; `tool/rules/quotationnative5.test.mjs:127 (pins "ZIYARAT")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/quotation/admin_quotation_models.dart:131`
- Audit groups: G04 (1 source entries merged)

</details>

### KP-062

Procurement and Booking CRM vouchers: issue once, then the button shows the number and re-opens it ('Issue voucher' / 'Open voucher'); a 409 'not ready' answer is a dialog listing what to fix, never an error; all through the shared issueAndOpenVoucher with no local catch. On the desk, 'Open voucher' stays visible without either voucher right (pinned; see BF flag on buttons the database refuses).

**Why it matters.** Issuing is idempotent on the server for these two routes; the not-ready list tells staff exactly what is missing.

**Pinned by.** `tool/rules/bookingvoucher.test.mjs:266 (pins "issueAndOpenVoucher")`; `tool/rules/bookingvoucher.test.mjs:260 (pins "VoucherNotReady")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/voucher_action.dart:41`; `lib/features/admin/admin_hotel_desk.dart:4315`; `lib/features/admin/admin_hotel_desk.dart:4375`; `lib/features/admin/admin_hotel_desk.dart:4341`; `lib/features/admin/booking_detail.dart:378`
- Audit groups: G04, G05, G06, G08 (6 source entries merged)

</details>

### KP-063

Finance voucher PDF: per-row download ('Download voucher PDF'), gated on 'export', still available on voided vouchers.

**Why it matters.** Accounts must be able to reprint any voucher, voided ones included, for the audit trail.

**Pinned by.** `test/voucher_pdf_button_test.dart:36 (pins "Download voucher PDF")`; `test/voucher_pdf_button_test.dart:28 (pins "VoucherPdfDownloadButton")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/widgets/voucher_pdf_button.dart:37`; `lib/features/admin/admin_finance.dart:793`
- Audit groups: G04, G10 (2 source entries merged)

</details>

## Procurement (38)

### KP-064

Desk KPI strip above the request list: 13 tiles computed from loaded requests and quotes, never stored.

**Why it matters.** The desk's live picture of what needs doing (same pattern as the quotation KPI strip).

**Pinned by.** `test/admin_menu_drawer_test.dart:47 (pins "deskMetricsProvider")`; `test/admin_menu_drawer_test.dart:47 (pins "DeskMetrics")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:2333`
- Audit groups: G05 (1 source entries merged)

</details>

### KP-065

Per-row request actions: row menu (retry customer message, send / re-send to vendors, internal costing PDF, communications log, delete) plus Open; a single click opens Quick view (side panel or bottom sheet), which prints the 'To suppliers' and 'To customer' reasons in words and is the touch-screen route to them.

**Why it matters.** Daily desk actions; restyle, never remove (same rule as the quotation row actions).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:2583`; `lib/features/admin/admin_hotel_desk.dart:2487`; `lib/features/admin/admin_hotel_desk.dart:2731`
- Audit groups: G05, G07 (3 source entries merged)

</details>

### KP-066

Request list: CSV and PDF export follow the active status chip, desk chip and search from one column definition; table state key 'desk-requests'; the notice 'Showing the latest 400 requests — older ones are not on this board or in its search.'; skeleton, 'Could not load the desk queue' and 'Try again' while loading or failed.

**Why it matters.** What is exported is what is on screen; staff are told when the board is partial; an empty queue is never shown while loading.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:2890`; `lib/features/admin/admin_hotel_desk.dart:2472`; `lib/features/admin/admin_hotel_desk.dart:2460`; `lib/features/admin/admin_hotel_desk.dart:2121`
- Audit groups: G05 (4 source entries merged)

</details>

### KP-067

Permission gates pinned by tests: Diagnostics on procurement.manage; 'Central Leads' and 'Booking Data' on crm.edit; 'Need booking', 'Payment received' and the email quotation on procurement.manage (disabled, not hidden, without it); 'Settings' and 'Delete request' for the owner only.

**Why it matters.** The tests read the source to make sure each check sits right before its button.

**Pinned by.** `tool/rules/apigates.test.mjs:156 (pins "emailQuote")`; `tool/rules/gatewaycontract.test.mjs:10 (pins "emailQuote")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:2218`; `lib/features/admin/admin_hotel_desk.dart:2251`; `lib/features/admin/admin_hotel_desk.dart:4110`; `lib/features/admin/admin_hotel_desk.dart:2574`; `lib/features/admin/admin_hotel_desk.dart:4109`; `lib/features/admin/admin_hotel_desk.dart:4995`
- Audit groups: G05, G06 (6 source entries merged)

</details>

### KP-068

Central Leads dialog with 'Send test row' (reports inline, disabled while running) and the complete submission view ('Everything submitted', document tiles, image viewer).

**Why it matters.** Staff check the register works before relying on it.

**Pinned by.** `tool/rules/centrallead.test.mjs:278 (pins "Send test row")`; `tool/rules/centrallead.test.mjs:278 (pins "_showCentralLeads")`; `tool/rules/centrallead.test.mjs:280 (pins "Everything submitted")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:724`; `lib/features/admin/admin_hotel_desk.dart:3671`
- Audit groups: G05 (2 source entries merged)

</details>

### KP-069

Diagnostics rows 'Vendor sheet privacy' / 'PUBLIC LINK on' and 'SYNC FAILING', a scrolling body and 'Copy report'.

**Why it matters.** How the owner and support find out why suppliers are not answering.

**Pinned by.** `tool/rules/sharing.test.mjs:114 (pins "PUBLIC LINK on")`; `tool/rules/vendorhealth.test.mjs:100 (pins "SYNC FAILING")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:1425`
- Audit groups: G05 (1 source entries merged)

</details>

### KP-070

Send-to-vendors dialog: vendor preview, re-send warning, per-vendor result streamed live, and an honest 45-second stop that never says 'failed' ('do not click again').

**Why it matters.** Prevents double sends to suppliers.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:3031`
- Audit groups: G05 (1 source entries merged)

</details>

### KP-071

Delete request removes its documents in the same batch (owner only).

**Why it matters.** No half-deleted request.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:3791`
- Audit groups: G05 (1 source entries merged)

</details>

### KP-072

Cancelling a request always asks first and states the effect on the customer's tracker.

**Why it matters.** The customer sees CANCELLED immediately.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:4172`
- Audit groups: G05, G06 (2 source entries merged)

</details>

### KP-073

Approval confirmation names the supplier and price, shows selling price, cost, margin, difference from the cheapest and the cautions from the comparison, and says what approval does; dismissing cancels. A quote whose rupee cost is unknown (foreign currency, no rate) cannot be approved: 'Cannot approve — {reason}'.

**Why it matters.** The last check before a price goes to the customer; the currency guard exists because a SAR quote was once approved as PKR.

**Pinned by.** `test/fx_quote_cost_test.dart:128 (pins "compareQuotes")`; `test/pdf_gallery_test.dart:225 (pins "compareQuotes")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:4485`; `lib/features/admin/admin_hotel_desk.dart:5124`
- Audit groups: G05, G06 (3 source entries merged)

</details>

### KP-074

Private costing: approval writes cost and margin to hotelRequests/{id}/private/costing and the selling price on the request; the customer price is shown large, supplier cost and margin small and never sent to the customer. Pricing maths (compareQuotes, costOf, applyMargin) untouched.

**Why it matters.** Supplier cost must never reach a customer document.

**Pinned by.** `tool/rules/costingprivacy.test.mjs:17 (pins "private/costing")`; `tool/rules/vendorpull.test.mjs:473 (pins "private/costing")`; `tool/rules/costingprivacy.test.mjs:226 (pins "costingprivacy")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:5212`; `lib/features/admin/admin_hotel_desk.dart:4939`
- Audit groups: G05, G06 (2 source entries merged)

</details>

### KP-075

Floating-screenshot notice on a quote ('floating-image' marker, 'Supplier pasted the screenshot FLOATING over the sheet…') and the extraction note shown.

**Why it matters.** Tells staff why a supplier's price could not be read automatically.

**Pinned by.** `tool/rules/driveattach.test.mjs:108 (pins "floating-image")`; `tool/rules/gateway.test.mjs:965 (pins "floating-image")`; `tool/rules/driveattach.test.mjs:8 (pins "FLOATING over")`; `tool/rules/driveattach.test.mjs:211 (pins "extractNote")`; `tool/rules/server.test.mjs:898 (pins "extractNote")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:4791`
- Audit groups: G05, G06 (2 source entries merged)

</details>

### KP-076

Desk PDFs: customer quotation from a quote (selling price only) and the WhatsApp-to-customer link; internal costing sheet from the row menu, labelled never to be sent to a customer; per-quote customer actions Download PDF, Email (approved quotes), WhatsApp. Document designs unchanged.

**Why it matters.** The desk's equivalent of the quotation row actions; PDF designs are a hard constraint.

**Pinned by.** `test/pdf_gallery_test.dart:200 (pins "printQuotationPdf")`; `test/pdf_gallery_test.dart:234 (pins "printInternalCostingPdf")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:4972`; `lib/features/admin/admin_hotel_desk.dart:2554`; `lib/features/admin/admin_hotel_desk.dart:4960`
- Audit groups: G05, G06 (3 source entries merged)

</details>

### KP-077

Request numbers: MF-REQ-YYYYMMDD-NNNN from nextRequestNumber, shown exactly as stored; test rows numbered TEST-<milliseconds>; the success message names the new number.

**Why it matters.** Numbering is a hard constraint; the number is what staff and suppliers quote.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:957`; `lib/features/procurement/new_request_dialog.dart:145`; `lib/features/procurement/new_request_dialog.dart:250`
- Audit groups: G05, G07 (3 source entries merged)

</details>

### KP-078

Request status words: the summary line, supplier and customer state labels, tones, ranks and the order of checks ('NO VENDOR MATCHED', 'HELD', 'PIPELINE OFF', 'DELIVERY FAILED', 'DELIVERED n', 'NOT SENT', 'EMAILED + WHATSAPP', 'EMAIL FAILED'); requestNeedsAttention is the single 'needs a human' rule.

**Why it matters.** These words are what the desk scans all day.

**Pinned by.** `test/request_state_test.dart:46 (pins "NO VENDOR MATCHED")`; `tool/rules/gateway.test.mjs:242 (pins "NO VENDOR MATCHED")`; `test/request_state_test.dart:167 (pins "requestNeedsAttention")`; `test/request_state_test.dart:113 (pins "EMAILED + WHATSAPP")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:437`; `lib/features/admin/request_state.dart:55`; `lib/features/admin/request_state.dart:164`
- Audit groups: G05, G07 (3 source entries merged)

</details>

### KP-079

'Set final rate' writes the confirmed rate and the selling price together.

**Why it matters.** The two must never disagree (see BF flag on decimals in this box).

**Pinned by.** `tool/rules/quotedoc.test.mjs:221 (pins "confirmedRatePkr: rate,")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:4090`
- Audit groups: G05 (1 source entries merged)

</details>

### KP-080

Create / Connect / Repair for the Central Leads and Booking Data registers stay single gateway calls (the server refuses a second press); the redesign adds a busy state and no automatic retries.

**Why it matters.** A retry could create a second sheet.

**Pinned by.** `tool/rules/centrallead.test.mjs:42 (pins "createCentralLeadsSheet")`; `tool/rules/gatewaycontract.test.mjs:212 (pins "createCentralLeadsSheet")`; `tool/rules/apigates.test.mjs:142 (pins "createBookingSheet")`; `tool/rules/bookingmirror.test.mjs:180 (pins "createBookingSheet")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:1003`
- Audit groups: G05 (1 source entries merged)

</details>

### KP-081

Row action 'Refresh this row in the vendor sheets (no messages sent)' (writes rowRepair: true) exists but is unreachable today; the redesign restores it and must not delete it as dead code.

**Why it matters.** It repairs a supplier sheet row without messaging anyone.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:3481`
- Audit groups: G05 (1 source entries merged)

</details>

### KP-082

The manual status chips never offer 'Sent to vendors', 'Waiting for vendor response' or 'Some vendors have replied'; only the system sets those.

**Why it matters.** Stops staff faking supplier progress.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:4148`
- Audit groups: G06 (1 source entries merged)

</details>

### KP-083

'Need booking' / 'Payment received' result reports both legs separately: sheet updated and WhatsApp sent, or 'sheet updated, but WhatsApp did NOT go out — call them.'

**Why it matters.** Staff know when to pick up the phone.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:4467`
- Audit groups: G06 (1 source entries merged)

</details>

### KP-084

Read-status badge on each quote (extracted / reviewed / needs review / failed / off / removed / processing); saving the ticket form marks it reviewed.

**Why it matters.** Shows which supplier prices were read by the machine and which a person checked.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:5340`
- Audit groups: G06 (1 source entries merged)

</details>

### KP-085

Vendor health: red 'SYNC FAILING' pill with the last error as tooltip, separate from Active; a failed sync records health and never touches Active; 'Active vendor' is written only when a person moved it; the row shows last reply pull and last tab sync and 'no result recorded'; every gateway attempt is stamped on the vendor before the call.

**Why it matters.** A broken sheet must be visible without switching the supplier off.

**Pinned by.** `tool/rules/vendorhealth.test.mjs:100 (pins "SYNC FAILING")`; `tool/rules/vendorhealth.test.mjs:25 (pins "syncHealthy")`; `test/staff_list_timestamp_sweep_test.dart:19 (pins "lastGatewayAttemptAt")`; `tool/rules/vendorhealth.test.mjs:169 (pins "lastGatewayAttemptAt")`; `tool/rules/vendorhealth.test.mjs:43 (pins "_enabledTouched")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:5712`; `lib/features/admin/admin_hotel_desk.dart:5730`; `lib/features/admin/admin_hotel_desk.dart:6329`; `lib/features/admin/admin_hotel_desk.dart:6433`; `lib/features/admin/admin_hotel_desk.dart:6838`
- Audit groups: G06 (5 source entries merged)

</details>

### KP-086

Supplier sheet addresses are credentials: exports show only 'configured' / 'not configured'; supplier health never shows the sheet URL; sheet-sharing help text says 'Private sheet. Share it with the vendor's email as Editor … Never set it to "Anyone with the link".' and a 'Make private' button exists.

**Why it matters.** Anyone with a sheet address can change supplier prices.

**Pinned by.** `tool/rules/apigates.test.mjs:120 (pins "Anyone with the link")`; `tool/rules/leadsheet.test.mjs:158 (pins "Anyone with the link")`; `tool/rules/sharing.test.mjs:130 (pins "Make private")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:5817`; `lib/features/admin/admin_delivery.dart:315`; `lib/features/admin/admin_hotel_desk.dart:7429`
- Audit groups: G06, G02 (3 source entries merged)

</details>

### KP-087

Delete-vendor confirmation explains the consequence and recommends switching Active off instead; turning OFF 'Include in auto fan-out' or 'Active vendor' asks first (turning on does not).

**Why it matters.** Removing a supplier by accident stops requests reaching them.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:5933`; `lib/features/admin/admin_hotel_desk.dart:7186`
- Audit groups: G06 (2 source entries merged)

</details>

### KP-088

Double-press guards on Save in the vendor form and the hotel form.

**Why it matters.** No duplicate suppliers or hotels.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:6512`
- Audit groups: G06 (1 source entries merged)

</details>

### KP-089

Pinned gateway status strip in the vendor form: reserves its space so buttons never move, shows a spinner and a seconds counter while running ('s elapsed', 'up to two minutes'), and a selectable result in a scroll box.

**Why it matters.** The one good 'long wait' pattern in the console; the model for other waits.

**Pinned by.** `tool/rules/vendorhealth.test.mjs:151 (pins "_gwSeconds")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:7219`
- Audit groups: G06 (1 source entries merged)

</details>

### KP-090

'Plan migration (dry run)' calls planMigration and reports 'DRY RUN — nothing was changed.'; the 7-minute message 'STILL RUNNING after seven minutes — this is the browser giving up, NOT the script failing.' and the fixed client time limits.

**Why it matters.** Honest long-running jobs; tests pin the wording and limits.

**Pinned by.** `tool/rules/vendorhealth.test.mjs:203 (pins "DRY RUN — nothing was changed")`; `tool/rules/migratetab.test.mjs:246 (pins "STILL RUNNING after seven minutes")`; `tool/rules/headerplan.test.mjs:285 (pins "planMigration")`; `tool/rules/migrateexec.test.mjs:173 (pins "planMigration")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:6638`; `lib/features/admin/admin_hotel_desk.dart:6774`
- Audit groups: G06 (2 source entries merged)

</details>

### KP-091

'Create sheet' writes the sheet id into the form and the vendor record before sharing, so a second press cannot create a second sheet; the Sheet ID field refuses a token, a full link or a short id as typed and blocks Save.

**Why it matters.** Prevents duplicate supplier sheets and pasted credentials.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:7061`; `lib/features/admin/admin_hotel_desk.dart:7003`
- Audit groups: G06 (2 source entries merged)

</details>

### KP-092

The booking-sync panel says 'No sync failures recorded.' rather than showing nothing.

**Why it matters.** An empty panel looks broken.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_hotel_desk.dart:8098`
- Audit groups: G06 (1 source entries merged)

</details>

### KP-093

Server rule: a vendor whose services list is empty matches no request ('NO VENDOR MATCHED'); the form's wording must follow this rule (see BF flag on 'no service ticked').

**Why it matters.** Pinned by the gateway tests.

**Pinned by.** `tool/rules/gateway.test.mjs:242 (pins "every service unticked")`

<details><summary>Technical: where it lives</summary>

- `tool/rules/gateway.test.mjs:242`
- Audit groups: G06 (1 source entries merged)

</details>

### KP-094

Status glossaries: the supplier and customer lists in the procurement settings keep every backend status as a quoted string; the customer tracker glossary has seven plain steps and no supplier stage.

**Why it matters.** The build fails if a status goes missing (check_glossary).

**Pinned by.** `tool/build/check_glossary.mjs (build guard) (pins "check_glossary")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/procurement_settings.dart:65`; `lib/features/admin/procurement_settings.dart:111`; `lib/features/admin/procurement_settings.dart:1`
- Audit groups: G07 (3 source entries merged)

</details>

### KP-095

Settings dialogs: the hub opens child panels on the desk after closing itself; the vendor pipeline reloads its settings on every open so a stale copy can never be saved over real values; a failed save keeps the dialog open with everything typed.

**Why it matters.** Stops 'the button does nothing' and silent overwrites.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/procurement_settings.dart:211`; `lib/features/admin/vendor_pipeline_dialogs.dart:291`; `lib/features/admin/vendor_pipeline_dialogs.dart:826`
- Audit groups: G07 (3 source entries merged)

</details>

### KP-096

Credentials in the vendor pipeline: the sheet token is masked by default, revealed on purpose and copied without being shown; rotating asks first and rotates both ends in one call; a blank token or Gateway URL never overwrites the stored one (the redesign must keep this guard and close the hole after a failed load).

**Why it matters.** Credential safety.

**Pinned by.** `tool/rules/apigates.test.mjs:191 (pins "rotateToken")`; `tool/rules/gateway.test.mjs:409 (pins "rotateToken")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/vendor_pipeline_dialogs.dart:490`; `lib/features/admin/vendor_pipeline_dialogs.dart:529`; `lib/features/admin/vendor_pipeline_dialogs.dart:776`
- Audit groups: G07 (3 source entries merged)

</details>

### KP-097

First-time warning before customer emails start; sheet and WhatsApp switches are separate per service, with template coverage shown beside the switch.

**Why it matters.** Prevents customers being emailed by surprise.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/vendor_pipeline_dialogs.dart:719`; `lib/features/admin/vendor_pipeline_dialogs.dart:930`
- Audit groups: G07 (2 source entries merged)

</details>

### KP-098

New request form: 'Lead source', 'Campaign (optional)', 'Lead destination' with 'Register only' and routing {vendors: …}; calendar date pickers writing YYYY-MM-DD with a warning for unreadable dates; customer email lower-cased; every desk request also writes the Leads & CRM copy; the note that customer details never reach supplier sheets; intake field keys per service checked against the supplier sheet columns.

**Why it matters.** The request shape is what supplier sheets and the customer's account read.

**Pinned by.** `tool/rules/centrallead.test.mjs:164 (pins "Lead destination")`; `tool/rules/fanout.test.mjs:1399 (pins "Lead destination")`; `tool/rules/centrallead.test.mjs:290 (pins "Register only")`; `tool/rules/fanout.test.mjs:1399 (pins "Register only")`; `tool/build/check_intake.mjs (build guard) (pins "check_intake")`

<details><summary>Technical: where it lives</summary>

- `lib/features/procurement/new_request_dialog.dart:176`; `lib/features/procurement/new_request_dialog.dart:78`; `lib/features/procurement/new_request_dialog.dart:171`; `lib/features/procurement/new_request_dialog.dart:224`; `lib/features/procurement/new_request_dialog.dart:398`; `lib/features/procurement/request_intake.dart:32`
- Audit groups: G07 (6 source entries merged)

</details>

### KP-099

Supplier WhatsApp templates: Test sends the chosen service; the preview comes from the server (no hard-coded sample); a just-saved template is validated at once; coverage is computed across every event and service after the list loads; delete asks first and explains the fallback; template ids are masked in lists.

**Why it matters.** Pinned by the WhatsApp template tests.

**Pinned by.** `tool/rules/wavariables.test.mjs:198 (pins "previewWaVariables")`; `tool/rules/wavariables.test.mjs:205 (pins "_testService")`; `tool/rules/server.test.mjs:656 (pins "testWaTemplate")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_wa_vendor_templates.dart:95`; `lib/features/admin/admin_wa_vendor_templates.dart:154`; `lib/features/admin/admin_wa_vendor_templates.dart:478`; `lib/features/admin/admin_wa_vendor_templates.dart:494`; `lib/features/admin/admin_wa_vendor_templates.dart:864`; `lib/features/admin/admin_wa_vendor_templates.dart:891`
- Audit groups: G07 (6 source entries merged)

</details>

### KP-100

Gateway honesty: gateway calls answer with a job id and the console waits per action (default 90 seconds); a wait that runs out is 'Still running … It has NOT failed', never a failure; a failed job keeps its message and job id.

**Why it matters.** Backend contract; stops staff repeating actions that are still running.

**Pinned by.** `test/quotation_console_phase1_test.dart:326 (pins "kGatewayWait")`; `tool/rules/gateway.test.mjs:391 (pins "gatewayJobs")`; `tool/rules/rules.test.mjs:798 (pins "gatewayJobs")`

<details><summary>Technical: where it lives</summary>

- `lib/data/admin_api.dart:107`; `lib/data/admin_api.dart:75`
- Audit groups: G04, G06 (2 source entries merged)

</details>

### KP-101

Delivery tab: send-out records parsed with delivered / failed / not-configured counts; supplier health has six states including the neutral 'Unknown — the last read was cut off mid-flight' (never red); held send-outs amber ('HELD — nothing sent: <reason>'), failures red with plain wording for pii_in_payload and empty_requirement_payload (server codes, do not rename); only failing suppliers are expanded.

**Why it matters.** The desk's answer to 'did it go out?'.

**Pinned by.** `test/delivery_test.dart:9 (pins "FanoutRecord")`; `tool/rules/fanout.test.mjs:654 (pins "pii_in_payload")`; `tool/rules/gateway.test.mjs:354 (pins "pii_in_payload")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_delivery.dart:94`; `lib/features/admin/admin_delivery.dart:266`; `lib/features/admin/admin_delivery.dart:71`; `lib/features/admin/admin_delivery.dart:418`
- Audit groups: G02 (4 source entries merged)

</details>

## Accounts (22)

### KP-102

Finance Dashboard KPI strip (eight tiles) and the home screen's Accounts Pulse rule: 'Sales today' / 'Received today' count only live (approved, not voided) vouchers dated today.

**Why it matters.** Money rule pinned by test ('Sales today counts what the rest of the screen counts').

**Pinned by.** `test/dashboard_and_aging_test.dart:63 (pins "Sales today counts what the rest of the screen counts")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:255`; `lib/features/admin/admin_dashboard_home.dart:814`
- Audit groups: G10, G02 (2 source entries merged)

</details>

### KP-103

File Costing totals readout 'Sell · Cost · Margin' for the current filter.

**Why it matters.** Accounts' quick check of file profit.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:2376`
- Audit groups: G10 (1 source entries merged)

</details>

### KP-104

Accounts numbering: vouchers docNumber('MF-VCH'), booking files docNumber('MF-FILE') with the existing number kept on edit, stable import numbers MF-FILE / MF-VCH-BK plus '-TAX' that make re-import safe, and the invoice number made once per editor with a double-submit guard (one invoice per Save however many taps).

**Why it matters.** Numbering formats are a hard constraint; stable import numbers stop double posting on re-import.

**Pinned by.** `test/import_refund_test.dart:34 (pins "stableImportRef")`; `test/doc_number_test.dart:27 (pins "keeps the invoice shape already printed on issued PDFs")`; `test/doc_number_test.dart:12 (pins "carries the full date, day included")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:1434`; `lib/features/admin/admin_finance.dart:2741`; `lib/features/admin/admin_finance.dart:2195`; `lib/features/admin/admin_invoices.dart:866`
- Audit groups: G10, G11 (4 source entries merged)

</details>

### KP-105

Tax split on booking import: sale posted net of tax plus a tax journal to Taxes Payable; both dated on the booking's date, not the import date.

**Why it matters.** Money rule; keeps the sale in the right month's P&L.

**Pinned by.** `test/booking_tax_split_test.dart:31 (pins "revenue is the total MINUS the tax")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:2295`; `lib/features/admin/admin_finance.dart:2264`
- Audit groups: G10 (2 source entries merged)

</details>

### KP-106

Debit/credit mapping per voucher type (sale, receipt, bill, payment, expense, transfer, journal).

**Why it matters.** The core accounting rule.

**Pinned by.** `test/dashboard_and_aging_test.dart:128 (pins "VoucherType.receipt")`; `test/finance_math_test.dart:64 (pins "VoucherType.receipt")`; `test/finance_math_test.dart:44 (pins "kAccountsReceivableId")`; `test/import_refund_test.dart:24 (pins "kAccountsReceivableId")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:1422`
- Audit groups: G10 (1 source entries merged)

</details>

### KP-107

Currency rule: the PKR figure is filled from amount x rate and must pass fxAgreesPkr, the same check as the database rule; the voucher dialog shows the conversion live as you type.

**Why it matters.** Money rule; the database refuses a voucher that does not agree.

**Pinned by.** `test/fintxn_currency_test.dart:144 (pins "fxAgreesPkr")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:1364`
- Audit groups: G10 (1 source entries merged)

</details>

### KP-108

Void keeps the voucher for the audit trail and asks first ('Void this voucher?').

**Why it matters.** Vouchers are never deleted.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:816`
- Audit groups: G10 (1 source entries merged)

</details>

### KP-109

Approval flow: entries by users without 'approve' post as PENDING and approvers see 'Approve entry'; a compound journal posts all lines in one batch and only when balanced.

**Why it matters.** The only separation of duties the console has (see BF flag on self-approval).

**Pinned by.** `tool/rules/rules.test.mjs:539 (pins "finance approval control")`; `tool/rules/rules.test.mjs:571 (pins "an ungoverned accounts member still posts approved")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:1312`; `lib/features/admin/admin_journal.dart:103`
- Audit groups: G10, G11 (2 source entries merged)

</details>

### KP-110

Voucher attachments stored in finTxns/{id}/blob/main and fetched only when viewed.

**Why it matters.** Keeps the ledger fast.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:1467`
- Audit groups: G10 (1 source entries merged)

</details>

### KP-111

Party handling: search-as-you-type by name or phone; create a new customer or vendor from inside the voucher form and have it selected; typing past a selection clears it; Posting Center sale tiles limit the picker to customers; the voucher date allows two years ahead; decimals rounded; the 'is not a number' message.

**Why it matters.** Pinned by the party-matching source guards.

**Pinned by.** `tool/rules/partymatch.test.mjs:221 (pins "partymatch")`; `tool/rules/partymatch.test.mjs:78 (pins "nameKey")`; `test/parse_pkr_test.dart:41 (pins "is not a number")`; `tool/rules/docextract.test.mjs:105 (pins "is not a number")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:1078`; `lib/features/admin/admin_finance.dart:979`; `lib/features/admin/admin_finance_saas.dart:75`
- Audit groups: G10, G11 (3 source entries merged)

</details>

### KP-112

CSV party import skips existing parties by phone then name and never re-applies an opening balance.

**Why it matters.** Prevents doubled opening balances.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:1786`
- Audit groups: G10 (1 source entries merged)

</details>

### KP-113

Statement and report PDFs (Statement of Account, report PDFs, party statement 'PDF in new tab' / 'Download statement' with scope label, opening, lines and aging) built by the shared branded writer; aging computed as of the period's last moment so lines and buckets agree.

**Why it matters.** Document designs are a hard constraint.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:2069`; `lib/features/admin/finance_statement.dart:243`; `lib/features/admin/finance_statement.dart:173`
- Audit groups: G10, G11 (3 source entries merged)

</details>

### KP-114

Delete booking file asks first with an honest explanation; account edit keeps fields the dialog does not show (parent, currency, notes).

**Why it matters.** No silent loss of account data.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance.dart:2703`; `lib/features/admin/admin_finance.dart:2952`
- Audit groups: G10 (2 source entries merged)

</details>

### KP-115

Invoices & Receipts KPI strip: 'Outstanding', 'Collected (receipts)', 'Invoices'.

**Why it matters.** Same pattern as the quotation KPI strip (see BF flag on company-wide totals).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_invoices.dart:192`
- Audit groups: G11 (1 source entries merged)

</details>

### KP-116

Invoice table: per-row Open (row click) and quick-view peek; per-row 'Delete' with the ledger-consequence confirmation ('receivables and revenue go back', 'its receipt is a separate', 'needs the Super Admin account', 'you are signed in as …'); invoiceColumns() with numeric sorts, Outstanding from the balance, receipts labelled RECEIPT; 'Load older (showing newest N)'.

**Why it matters.** Pinned by the invoice table test and source guards.

**Pinned by.** `tool/rules/b2cspeed.test.mjs:333 (pins "receivables and revenue go back")`; `test/invoice_table_test.dart:40 (pins "invoiceColumns")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_invoices.dart:282`; `lib/features/admin/admin_invoices.dart:288`; `tool/rules/b2cspeed.test.mjs:327`; `lib/features/admin/admin_invoices.dart:461`; `lib/features/admin/admin_invoices.dart:312`
- Audit groups: G11 (5 source entries merged)

</details>

### KP-117

Invoice document actions: Print / download PDF (design and theme unchanged), Excel export, Edit, 'Mark paid › receipt' (prints the receipt PDF after posting), 'Cancel invoice' (void plus refund) offered only to holders of the finance 'void' right; 'Mark paid' hidden for receipts, paid, cancelled or nothing-outstanding invoices.

**Why it matters.** The accountant's daily invoice actions (see BF flags on part payments and cancellations).

**Pinned by.** `test/pdf_gallery_test.dart:111 (pins "printInvoicePdf")`; `test/invoice_ledger_test.dart:37 (pins ""Mark paid" on a cancelled invoice")`; `test/invoice_ledger_test.dart:66 (pins "the amount that would post is the REMAINDER")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_invoices.dart:660`; `lib/features/admin/admin_invoices.dart:663`; `test/invoice_ledger_test.dart:37`; `lib/features/admin/admin_invoices.dart:739`
- Audit groups: G11 (4 source entries merged)

</details>

### KP-118

New invoices are B2C with no chooser; historical B2B documents still render ('B2B — Travel Agent').

**Why it matters.** The business is B2C; old documents must still open.

**Pinned by.** `tool/rules/b2cspeed.test.mjs:274 (pins "B2B — Travel Agent")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_invoices.dart:444`
- Audit groups: G11 (1 source entries merged)

</details>

### KP-119

Invoice save result says plainly whether it was 'saved and posted to the ledger' or 'SAVED, but NOT posted to the ledger'.

**Why it matters.** The only signal that an invoice is not in the books (see BF flag on unposted invoices).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_invoices.dart:1222`
- Audit groups: G11 (1 source entries merged)

</details>

### KP-120

Tax posting repair: a dry run ('Check what would change') before a confirmed re-post, naming skipped invoices.

**Why it matters.** The model pattern for any bulk money change.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance_saas.dart:1115`
- Audit groups: G11 (1 source entries merged)

</details>

### KP-121

Document Branding fields feed every PDF (invoice, receipt, statement, quotation, server-sent quotation); PDF layouts and the Premium / Simple themes must not change.

**Why it matters.** Hard constraint.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_finance_saas.dart:1045`
- Audit groups: G11 (1 source entries merged)

</details>

### KP-122

Visa CSV import skips rows whose reference is already in the ledger and derives a stable reference per row.

**Why it matters.** No double posting on re-import.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/finance_statement.dart:625`
- Audit groups: G11 (1 source entries merged)

</details>

### KP-123

Reconciliation ticks are saved on each voucher, so an accountant can stop and resume.

**Why it matters.** Month-end work survives interruptions.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_reconcile.dart:168`
- Audit groups: G11 (1 source entries merged)

</details>

## Leads and marketing (11)

### KP-124

Leads KPI strip: Today's leads, New / untouched, Follow-ups due, Converted, Lost, Payment pending.

**Why it matters.** Same pattern as the quotation KPI strip.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_leads.dart:634`
- Audit groups: G12 (1 source entries merged)

</details>

### KP-125

Per-row Open (full lead) and quick-view peek in the leads table; Excel and PDF export with 19 columns including Reference and Value (PDF through the house document theme).

**Why it matters.** Daily actions; PDF design unchanged.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_leads.dart:391`; `lib/features/admin/admin_leads.dart:1038`
- Audit groups: G12 (2 source entries merged)

</details>

### KP-126

Convert to booking refuses a second booking for the same lead (bookingForLead) and opens the full form prefilled.

**Why it matters.** A lead converts once.

**Pinned by.** `test/booking_lens_test.dart:258 (pins "bookingForLead")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_leads.dart:1627`
- Audit groups: G12 (1 source entries merged)

</details>

### KP-127

Attribution panel 'WHERE THIS LEAD CAME FROM' with the source shown in words (sourceLabel).

**Why it matters.** Marketing spend decisions depend on it.

**Pinned by.** `test/attribution_labels_test.dart:77 (pins "sourceLabel")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_leads.dart:1101`
- Audit groups: G12 (1 source entries merged)

</details>

### KP-128

Bulk delete confirmation that counts inquiries and bookings and warns about passport/CNIC documents; source guards on 'Load older leads', the 250 ms search pause, 'Delete', 'passport / CNIC', 'needs the Super Admin account', 'you are signed in as …'.

**Why it matters.** Leads carry identity documents.

**Pinned by.** `tool/rules/b2cspeed.test.mjs:53 (pins "Load older leads")`; `tool/rules/b2cspeed.test.mjs:101 (pins "needs the Super Admin account")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_leads.dart:437`; `lib/features/admin/admin_leads.dart:599`
- Audit groups: G12 (2 source entries merged)

</details>

### KP-129

The notes box clears only after the note is saved; the New Lead dialog stays open on a failed save; bulk 'Set status' skips booking leads the account cannot change and reports the count.

**Why it matters.** No lost notes or silent partial updates.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_leads.dart:1395`; `lib/features/admin/admin_leads.dart:580`
- Audit groups: G12 (2 source entries merged)

</details>

### KP-130

Campaign draft and publish are separate, and Publish asks first naming the campaign and dates; Save is acknowledged by the server (bounded write, read-back, dialog stays open on failure); page and routing are written in one batch at Save and Duplicate; Save merges over the draft and carries the countdown title; the editor cannot be closed by clicking outside; new campaigns default to No-index; fare mismatch hint warns but never blocks; Duplicate asks for the new address and refuses an existing one; form question keys cannot be renamed; the routing banner says whether supplier routing is configured.

**Why it matters.** A campaign page is a live advert; these stop accidental publishing and broken lead routing.

**Pinned by.** `test/campaign_service_key_test.dart:182 (pins "campaignDocuments")`; `test/campaign_content_keys_test.dart:96 (pins "countdownTitle")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_marketing.dart:349`; `lib/features/admin/admin_marketing.dart:1049`; `lib/features/admin/admin_marketing.dart:1028`; `lib/features/admin/admin_marketing.dart:930`; `lib/features/admin/admin_marketing.dart:623`; `lib/features/admin/admin_marketing.dart:673`; `lib/features/admin/admin_marketing.dart:743`; `lib/features/admin/admin_marketing.dart:442`; `lib/features/admin/campaign_form_panel.dart:364`; `lib/features/admin/campaign_routing_panel.dart:379`
- Audit groups: G12 (10 source entries merged)

</details>

### KP-131

Campaign index and seed guards: Save adds the slug to doc('_index'); the list ignores '_index'; the Saudi seed writes its routing record with merge.

**Why it matters.** Pinned by source guards (see BF flag on the Saudi seed).

**Pinned by.** `tool/rules/rules.test.mjs:381 (pins "campaignRouting/saudi-promo-tickets")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_marketing.dart:60`; `lib/features/admin/admin_marketing.dart:601`
- Audit groups: G12 (2 source entries merged)

</details>

### KP-132

Lead performance and CRM Insights arithmetic: pipeline, won and lost PKR, ranking by money, campaign and source as separate tables; the screen table and both exports built from the same headers and rows; Excel and branded PDF export.

**Why it matters.** Pinned by the marketing performance test; PDF design unchanged.

**Pinned by.** `test/marketing_perf_test.dart:172 (pins "rankedByValue")`; `test/marketing_perf_test.dart:119 (pins "groupLeads")`; `test/marketing_perf_test.dart:47 (pins "LeadPerf")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/marketing_perf.dart:140`; `lib/features/admin/admin_crm_insights.dart:44`; `lib/features/admin/admin_crm_insights.dart:193`; `lib/features/admin/admin_crm_insights.dart:221`
- Audit groups: G12, G02 (4 source entries merged)

</details>

### KP-133

Dashboard lead figures and the activity feed are narrowed to the user's own department unless owner or Accounts.

**Why it matters.** A privacy rule, not a layout choice.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_dashboard_home.dart:49`
- Audit groups: G02 (1 source entries merged)

</details>

### KP-134

Follow-up reminders are sent once per console session when the lead list first loads.

**Why it matters.** Today's only reminder mechanism (see BF flag).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_dashboard.dart:352`
- Audit groups: G01 (1 source entries merged)

</details>

## Catalogue (10)

### KP-135

Per-row 'Download PDF' of the package brochure and 'Fare sheet PDF' of a group ticket (designs unchanged).

**Why it matters.** Sales send these to customers; PDF designs are a hard constraint.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_packages.dart:261`; `lib/features/admin/admin_group_tickets.dart:277`
- Audit groups: G13 (2 source entries merged)

</details>

### KP-136

Group Tickets KPI strip (Active groups, Seats available, Filling fast, Sold out) counts all tickets, while the list count follows the filters.

**Why it matters.** Same pattern as the quotation KPI strip.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_group_tickets.dart:126`; `lib/features/admin/admin_group_tickets.dart:81`
- Audit groups: G13 (2 source entries merged)

</details>

### KP-137

Group ticket cost price hidden from non-cost users in the list, editor, Excel and PDF export (export columns mirror each other).

**Why it matters.** Supplier cost is secret.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_group_tickets.dart:359`
- Audit groups: G13 (1 source entries merged)

</details>

### KP-138

Group status follows seats: 0 seats = Sold Out; Closed stays manual.

**Why it matters.** Stated rule (see BF flag).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_group_tickets.dart:855`
- Audit groups: G13 (1 source entries merged)

</details>

### KP-139

Packages: 'Save with no price?' guard before a package goes public at PKR 0 and the 'not a number' price check; the editor cannot be closed by clicking outside; package type is free text with suggestions.

**Why it matters.** Stops a free package appearing on the website.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_packages.dart:698`; `lib/features/admin/admin_packages.dart:422`; `lib/features/admin/admin_packages.dart:28`
- Audit groups: G13 (3 source entries merged)

</details>

### KP-140

Confirmation before deleting packages, group tickets, services and rates, content items, and before resetting a visa; content and service dialogs stay open with the reason when a save is refused.

**Why it matters.** Website content is live.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_visas.dart:231`; `lib/features/admin/admin_content_cms.dart:427`
- Audit groups: G13 (2 source entries merged)

</details>

### KP-141

Import flow: sample template, required-column check, per-row error list with row numbers, preview before writing, only valid rows imported.

**Why it matters.** The model import pattern.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/core/utils/export/import_preview.dart:168`
- Audit groups: G13 (1 source entries merged)

</details>

### KP-142

Visa address (slug) cannot change after creation; visas override built-ins by slug.

**Why it matters.** Website addresses and links depend on it.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_visas.dart:194`
- Audit groups: G13 (1 source entries merged)

</details>

### KP-143

Row action gates follow the database rule keys: packages.publish for Show / Hide, packages.delete and groupTickets.delete for Delete.

**Why it matters.** Buttons match what the database allows.

**Pinned by.** `tool/rules/rules.test.mjs:113 (pins "packages.publish")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_packages.dart:265`
- Audit groups: G13 (1 source entries merged)

</details>

### KP-144

Import website content is idempotent: each collection is seeded only while it is empty, so real data is never overwritten.

**Why it matters.** Keep this if the button is rescoped (see BF flag on sample group tickets).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/data/seed_frontend_data.dart:21`
- Audit groups: G13 (1 source entries merged)

</details>

## Staff and settings (10)

### KP-145

Permission prerequisites ticked automatically and enforced again at save (withPermPrerequisites); permsConfigured: true written on every save so an emptied account is not treated as unrestricted; department admins locked to their department and to permissions they hold; 'Apply department defaults' skips deliberately emptied accounts.

**Why it matters.** Pinned by the permission tests; security rules.

**Pinned by.** `test/permission_prereq_test.dart:15 (pins "withPermPrerequisites")`; `test/booking_costs_test.dart:31 (pins "permsConfigured")`; `test/permissions_test.dart:212 (pins "permsConfigured")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_staff.dart:887`; `lib/features/admin/admin_staff.dart:896`; `lib/features/admin/admin_staff.dart:536-539`; `lib/features/admin/admin_staff.dart:122`
- Audit groups: G14 (4 source entries merged)

</details>

### KP-146

Staff mobile number normalised to +92 form and the WhatsApp-verified flag forced off without a valid number; password-reset success claimed only on success, with a specific 'has no login yet' message; Delete user asks first.

**Why it matters.** Honest staff administration.

**Pinned by.** `test/phone_test.dart:13 (pins "checkPhone(")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_staff.dart:902`; `lib/features/admin/admin_staff.dart:267-284`; `lib/features/admin/admin_staff.dart:309`
- Audit groups: G14 (3 source entries merged)

</details>

### KP-147

Owner's 'Notification events' matrix: untouched events follow the built-in default (only changes stored); In-app is always ticked; Settings opens it with showNotifyMatrix(context) ('Event & channel matrix').

**Why it matters.** Pinned by the notification tests.

**Pinned by.** `test/notify_events_test.dart:177 (pins "showNotifyMatrix(context)")`; `test/notify_events_test.dart:50 (pins "notifyChannelLive(")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_notify_matrix.dart:245`; `lib/features/admin/admin_settings.dart:578`; `lib/features/admin/admin_notify_matrix.dart:36`
- Audit groups: G01, G14, G07 (3 source entries merged)

</details>

### KP-148

My notifications: a person can only switch a channel off for themselves; ticks the owner disabled are greyed, not ignored; in-app can never be switched off; staff are offered WhatsApp and Push; the unverified-number warning says 'not verified'; the dashboard calls showMyNotifications(context).

**Why it matters.** Pinned by the notification tests (see BF flag on the Email channel).

**Pinned by.** `test/notify_events_test.dart:163 (pins "for (final ch in ['whatsapp', 'push'])")`; `test/notify_events_test.dart:162 (pins "ch == 'inApp' || !enabled")`; `test/notify_events_test.dart:169 (pins "not verified")`; `tool/rules/apigates.test.mjs:222 (pins "not verified")`; `test/notify_events_test.dart:178 (pins "showMyNotifications(context)")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_notify_matrix.dart:406`; `lib/features/admin/admin_notify_matrix.dart:396`; `lib/features/admin/admin_notify_matrix.dart:242`; `lib/features/admin/admin_notify_matrix.dart:245`; `lib/features/admin/admin_notify_matrix.dart:351`
- Audit groups: G01, G07 (7 source entries merged)

</details>

### KP-149

Settings: the muted-events banner and 'MUTED' / 'on' chip labels; Marketing & Tracking save reported only after reading the values back from the server.

**Why it matters.** The read-back is one of the two model save confirmations in the console.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_settings.dart:448`; `lib/features/admin/admin_settings.dart:786-806`
- Audit groups: G14 (2 source entries merged)

</details>

### KP-150

Email & AI: credentials go to write-only vault records and the password and key boxes are cleared after save; 'Send test email' shows its result inline.

**Why it matters.** Credentials never sit in readable settings.

**Pinned by.** `tool/rules/configreport.test.mjs:61 (pins "secrets/smtp")`; `tool/rules/rules.test.mjs:334 (pins "secrets/smtp")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_email_ai.dart:110-125`; `lib/features/admin/admin_email_ai.dart:169-189`
- Audit groups: G14 (2 source entries merged)

</details>

### KP-151

Google Sheets lead import: 'Sync now' asks the server first and uses the browser importer only as a fallback; row 'Test connection' dry run; health pills 'connected' / 'never synced' / 'sync error'; sync allowed for sheets.sync, sheets.manage or crm.edit and managing for sheets.manage; Edit keeps server-owned status fields; Remove asks first and says imported leads stay.

**Why it matters.** Pinned by the lead-sync and permission source guards.

**Pinned by.** `tool/rules/apigates.test.mjs:86 (pins "_canSync")`; `tool/rules/leadsync.test.mjs:262 (pins "never synced")`; `tool/rules/leadsync.test.mjs:312 (pins "leadsync")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_sheets.dart:90-98`; `lib/features/admin/admin_sheets.dart:351`; `lib/features/admin/admin_sheets.dart:318-325`; `lib/features/admin/admin_sheets.dart:44-54`; `lib/features/admin/admin_sheets.dart:598-601`; `lib/features/admin/admin_sheets.dart:401`
- Audit groups: G14 (6 source entries merged)

</details>

### KP-152

Staff WhatsApp templates: 'Reset all to defaults' asks first; live WhatsApp-style preview beside each editor; the default messages keep their emoji and symbols (shown with a fallback font; do not strip the wording to satisfy the glyph check, which skips this message file at tool/build/check_glyphs.mjs:166).

**Why it matters.** These are the messages staff and the owner receive.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_whatsapp_templates.dart:114`; `lib/features/admin/admin_whatsapp_templates.dart:186`; `lib/features/admin/admin_whatsapp_templates.dart:221`
- Audit groups: G07 (3 source entries merged)

</details>

### KP-153

Twilio / WhatsApp setup: credential boxes never pre-filled; changing the sending number shows old and new and asks first; a blank sender keeps the stored one; saving credentials never switches WhatsApp on; the test verdict is printed inside the card.

**Why it matters.** Credential safety and honest tests.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_twilio.dart:34`; `lib/features/admin/admin_twilio.dart:82`; `lib/features/admin/admin_twilio.dart:122`; `lib/features/admin/admin_twilio.dart:235`
- Audit groups: G07 (4 source entries merged)

</details>

### KP-154

System Logs: read-only, newest first (limit 120); loading, denied and empty shown differently; rows kept while refreshing; 'Failures only' filter on all four tabs; phone numbers masked.

**Why it matters.** The owner's audit view.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_logs.dart:44`; `lib/features/admin/admin_logs.dart:383`; `lib/features/admin/admin_logs.dart:95`; `lib/features/admin/admin_logs.dart:199`
- Audit groups: G02 (4 source entries merged)

</details>

## Shell (18)

### KP-155

Sidebar: order, labels and gates of the 36 sections (plus 'Quotations' after 'Dashboard'); the rail receives only the already-filtered list; the owner-documents guard reads section names from this table; 'AdminBookingCrmSection' with _perm('bookings.view'); no 'Agents' ledger entry (historical agent vouchers explained in a comment).

**Why it matters.** The build fails if an owner document names a missing section; several tests read this file.

**Pinned by.** `test/booking_lens_test.dart:250 (pins "AdminBookingCrmSection")`; `tool/build/check_owner_docs.mjs (build guard) (pins "check_owner_docs")`; `tool/rules/b2cspeed.test.mjs:266 (pins "HISTORICAL agent vouchers keep")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_dashboard.dart:115`; `lib/features/admin/admin_dashboard.dart:116`; `lib/features/admin/admin_dashboard.dart:129`; `lib/features/admin/admin_dashboard.dart:181`
- Audit groups: G01 (4 source entries merged)

</details>

### KP-156

Sidebar source pins: 'if (inGroup.isEmpty) continue;', the item label as tooltip, the department label, 'Pre-filtered, permission-visible destinations in nav order.', 'active: i == selected,', '_CollapseToggle', 'onToggleCollapse'.

**Why it matters.** Pinned by the console states test.

**Pinned by.** `test/console_states_test.dart:199 (pins "if (inGroup.isEmpty) continue;")`; `test/console_states_test.dart:228 (pins "_CollapseToggle")`; `test/console_states_test.dart:222 (pins "Pre-filtered, permission-visible destinations in nav order.")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/widgets/admin_sidebar.dart:110`
- Audit groups: G01 (1 source entries merged)

</details>

### KP-157

Menu icon at 960 px wide opens the drawer.

**Why it matters.** Pinned by the menu drawer test.

**Pinned by.** `test/admin_menu_drawer_test.dart:81 (pins "find.byIcon(Icons.menu)")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_dashboard.dart:306`
- Audit groups: G01 (1 source entries merged)

</details>

### KP-158

Sign-in: never reveals whether an email exists (one message for wrong password and unknown account; 'If an account exists…' reset wording); password managers can fill it; Enter submits; the button truly disables with a spinner; no public registration link.

**Why it matters.** Security and convenience.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_screen.dart:194`; `lib/features/admin/admin_screen.dart:296`; `lib/features/admin/admin_screen.dart:486`
- Audit groups: G01 (3 source entries merged)

</details>

### KP-159

Forced password change before the console opens while mustChangePassword is true; the flag is cleared on success.

**Why it matters.** New staff must replace the temporary password.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_screen.dart:45`
- Audit groups: G01 (1 source entries merged)

</details>

### KP-160

'Connecting' screen retries with a widening gap; three access states: still checking (spinner), could not check (retry), confirmed no access (sign out); 'no answer yet' is never shown as 'no access'.

**Why it matters.** A slow network must not lock staff out.

**Pinned by.** `test/staff_gate_test.dart:35 (pins "the lockout still works")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_screen.dart:76`; `lib/features/admin/admin_dashboard.dart:374`
- Audit groups: G01 (2 source entries merged)

</details>

### KP-161

Dark mode: top-bar toggle, saved in the browser ('mf.console.dark'), loaded before first paint, navy rail in both modes, reset when the console is left.

**Why it matters.** Staff preference; the reset protects the old storefront.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_dashboard.dart:314`
- Audit groups: G01 (1 source entries merged)

</details>

### KP-162

Notification bell with unread count; Notifications dialog with 'Unread' and group filters, 'Mark all read', the loud pill only on unread urgent / high alerts, booking alerts opening the booking; source pins in the notification test.

**Why it matters.** Pinned by the notification tests.

**Pinned by.** `test/notify_events_test.dart:219 (pins "Nothing matches that filter.")`; `test/notify_events_test.dart:226 (pins "if (loud && unread)")`; `test/notify_events_test.dart:235 (pins "tap to open")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_dashboard.dart:620`; `lib/features/admin/admin_dashboard.dart:599`
- Audit groups: G01 (2 source entries merged)

</details>

### KP-163

Connection banner: a write probe every 120 seconds, three strikes before the alarm, clears on the first success, 'Reload now'.

**Why it matters.** Stops false alarms (see BF flag).

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/firestore_health.dart:62`; `lib/features/admin/firestore_health.dart:83`
- Audit groups: G01, G02 (2 source entries merged)

</details>

### KP-164

The console code loads only when /admin is opened, in its own theme and error boundary; part of how the bundle budget (1,050,000 bytes brotli) is met.

**Why it matters.** Hard constraint: bundle size.

**Pinned by.** `tool/build/check_bundle_size.mjs (build guard) (pins "check_bundle_size")`

<details><summary>Technical: where it lives</summary>

- `lib/core/routing/app_router.dart:93`
- Audit groups: G01 (1 source entries merged)

</details>

### KP-165

Build guards that apply to any change in the console: check_glyphs (single chevron U+203A, never U+2192), check_toolbars (a Row with a Flexible; action bars as Wrap), check_contrast, check_motion, check_density ('// density: generous' on wide padding), check_dialog_actions (no Spacer or Expanded directly in a dialog's actions), check_sharing, check_package_consistency.

**Why it matters.** The request requires these to stay green.

**Pinned by.** `tool/build/check_glyphs.mjs (build guard) (pins "check_glyphs")`; `tool/build/check_toolbars.mjs (build guard) (pins "check_toolbars")`; `tool/build/check_contrast.mjs (build guard) (pins "check_contrast")`; `tool/build/check_motion.mjs (build guard) (pins "check_motion")`; `tool/build/check_package_consistency.mjs (build guard) (pins "check_package_consistency")`; `tool/build/check_density.mjs (build guard) (pins "check_density")`; `tool/build/check_dialog_actions.mjs (build guard) (pins "check_dialog_actions")`; `tool/build/check_sharing.mjs (build guard) (pins "check_sharing")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/widgets/admin_topbar.dart:101`; `tool/build/check_density.mjs:62`; `lib/features/admin/quotation/admin_quotation_builder.dart:3681`; `lib/features/admin/admin_hotel_desk.dart:5368`; `tool/build/check_dialog_actions.mjs:19`; `lib/features/admin/vendor_pipeline_dialogs.dart:1105`; `lib/features/procurement/new_request_dialog.dart:413`; `lib/features/admin/admin_wa_vendor_templates.dart:541`
- Audit groups: G01, G02, G03, G06, G07 (8 source entries merged)

</details>

### KP-166

Rail contrast contract: navigation text, icon and group colours measured against the rail gradient's lightest stop and kept AA.

**Why it matters.** Readability; check_contrast.

**Pinned by.** `tool/build/check_contrast.mjs (build guard) (pins "check_contrast")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/widgets/admin_sidebar.dart:11`
- Audit groups: G01 (1 source entries merged)

</details>

### KP-167

The server serves the console only at the exact path /admin and redirects the admin host's root there; any per-section address must stay on /admin (query or fragment) or needs a server change.

**Why it matters.** Outside the UI layer; gated by check_spa_fallback.

**Pinned by.** `tool/build/check_spa_fallback.mjs (build guard) (pins "check_spa_fallback")`

<details><summary>Technical: where it lives</summary>

- `docker/nginx.conf:171`
- Audit groups: G01 (1 source entries merged)

</details>

### KP-168

Golden test constructors: AdminSidebar and AdminTopBar with their current parameters and kAdminNavItems; DashboardSectionHeader, DashboardKpiCard and DashboardPanel in 'redesign: dashboard components'.

**Why it matters.** A restyle must keep these compiling or update them on purpose.

**Pinned by.** `test/admin_redesign_golden_test.dart:113 (pins "kAdminNavItems")`; `test/admin_redesign_golden_test.dart:165 (pins "redesign: dashboard components")`; `test/admin_redesign_golden_test.dart:181 (pins "DashboardKpiCard")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/widgets/admin_sidebar.dart:34`; `lib/features/admin/dashboard/dashboard_kpi_card.dart:13`
- Audit groups: G01, G02 (2 source entries merged)

</details>

### KP-169

dialogWidth keeps every dialog inside the viewport.

**Why it matters.** Pinned by the console states test.

**Pinned by.** `test/console_states_test.dart:107 (pins "dialogWidth")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_dashboard.dart:646`; `lib/features/admin/admin_finance.dart:941`
- Audit groups: G01, G10 (2 source entries merged)

</details>

### KP-170

AsyncSection: loading skeleton 'console-skeleton', 'Could not load <what>' and 'Try again'.

**Why it matters.** The shared loading and error pattern.

**Pinned by.** `test/console_states_test.dart:43 (pins "console-skeleton")`

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/widgets/admin_ui.dart:339`; `lib/features/admin/admin_finance.dart:118`
- Audit groups: G02, G10 (2 source entries merged)

</details>

### KP-171

Dashboard KPI strip (Leads Pulse, Pipeline & Payments tiles; 5/4/3/2 columns by pane width, measured on the content pane); department pulses gated before subscribing; the procurement tile is 'Awaiting payment', not 'Payment pending' (different things).

**Why it matters.** Same pattern as the quotation KPI strip; labels must not collide.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/admin_dashboard_home.dart:322`; `lib/features/admin/admin_dashboard_home.dart:651`; `lib/features/admin/admin_dashboard_home.dart:387`; `lib/features/admin/admin_dashboard_home.dart:749`
- Audit groups: G02 (4 source entries merged)

</details>

### KP-172

Money and date shapes: rs() gives 'Rs 45,000' and '(Rs 45,000)' for negatives; dayOf gives '21 Oct 2026'.

**Why it matters.** One money and date language across the console.

**Pinned by.** no test

<details><summary>Technical: where it lives</summary>

- `lib/features/admin/widgets/admin_ui.dart:994`
- Audit groups: G02, G04 (2 source entries merged)

</details>

---

## Items no test pins (64)

These depend on care during the redesign; each is a candidate for a new test before its screen is restyled.

- **KP-019** (Quotation) Duplicate rule: same content, no number, status Draft, payments cleared, 'prepared by' the viewer; a Sheets-only record refuses with 'was sa…
- **KP-021** (Quotation) Refresh keeps rows on screen while reloading (the bookings list reuses its data for 60 seconds, Refresh always re-reads); the list reloads a…
- **KP-022** (Quotation) Role scope on the quotation list: the owner sees all quotations, staff see their own (by 'prepared by').
- **KP-025** (Quotation) Remembered table state 'admin.quotations' and 'admin.quotation.bookings' (search, sort, columns, page survive leaving the section).
- **KP-028** (Quotation) Document content sources: terms, included and excluded lists come from settings/docs (quotationTerms, quotationTermsUrdu, quotationIncluded,…
- **KP-030** (Quotation) Line cards rebuild their text boxes with fresh keys whenever a draft is applied (restore, reopen, duplicate), so loaded values always show.
- **KP-032** (Quotation) Developer script that writes eight sample PDFs (Premium and Simple, quotation and voucher, English and Urdu).
- **KP-043** (Booking) Deadlines are chosen with a date picker and carry a time-zone label.
- **KP-044** (Booking) Cancelling needs bookings.cancel and records reason, penalty and refund owed; 'Mark refund paid' is the only control that ends the refund ch…
- **KP-051** (Booking) The booking pop-up and Add booking cannot be closed by a click on the dimmed background (to be extended to the service, cancel and deadline…
- **KP-053** (Booking) A new booking's service starts as 'On request', never 'Confirmed'; Confirmed needs a supplier reference to count.
- **KP-054** (Booking) The customer's email is saved in lower case (the customer's My Account page matches on it).
- **KP-065** (Procurement) Per-row request actions: row menu (retry customer message, send / re-send to vendors, internal costing PDF, communications log, delete) plus…
- **KP-066** (Procurement) Request list: CSV and PDF export follow the active status chip, desk chip and search from one column definition; table state key 'desk-reque…
- **KP-070** (Procurement) Send-to-vendors dialog: vendor preview, re-send warning, per-vendor result streamed live, and an honest 45-second stop that never says 'fail…
- **KP-071** (Procurement) Delete request removes its documents in the same batch (owner only).
- **KP-072** (Procurement) Cancelling a request always asks first and states the effect on the customer's tracker.
- **KP-077** (Procurement) Request numbers: MF-REQ-YYYYMMDD-NNNN from nextRequestNumber, shown exactly as stored; test rows numbered TEST-<milliseconds>; the success m…
- **KP-081** (Procurement) Row action 'Refresh this row in the vendor sheets (no messages sent)' (writes rowRepair: true) exists but is unreachable today; the redesign…
- **KP-082** (Procurement) The manual status chips never offer 'Sent to vendors', 'Waiting for vendor response' or 'Some vendors have replied'; only the system sets th…
- **KP-083** (Procurement) 'Need booking' / 'Payment received' result reports both legs separately: sheet updated and WhatsApp sent, or 'sheet updated, but WhatsApp di…
- **KP-084** (Procurement) Read-status badge on each quote (extracted / reviewed / needs review / failed / off / removed / processing); saving the ticket form marks it…
- **KP-087** (Procurement) Delete-vendor confirmation explains the consequence and recommends switching Active off instead; turning OFF 'Include in auto fan-out' or 'A…
- **KP-088** (Procurement) Double-press guards on Save in the vendor form and the hotel form.
- **KP-091** (Procurement) 'Create sheet' writes the sheet id into the form and the vendor record before sharing, so a second press cannot create a second sheet; the S…
- **KP-092** (Procurement) The booking-sync panel says 'No sync failures recorded.' rather than showing nothing.
- **KP-095** (Procurement) Settings dialogs: the hub opens child panels on the desk after closing itself; the vendor pipeline reloads its settings on every open so a s…
- **KP-097** (Procurement) First-time warning before customer emails start; sheet and WhatsApp switches are separate per service, with template coverage shown beside t…
- **KP-103** (Accounts) File Costing totals readout 'Sell · Cost · Margin' for the current filter.
- **KP-108** (Accounts) Void keeps the voucher for the audit trail and asks first ('Void this voucher?').
- **KP-110** (Accounts) Voucher attachments stored in finTxns/{id}/blob/main and fetched only when viewed.
- **KP-112** (Accounts) CSV party import skips existing parties by phone then name and never re-applies an opening balance.
- **KP-113** (Accounts) Statement and report PDFs (Statement of Account, report PDFs, party statement 'PDF in new tab' / 'Download statement' with scope label, open…
- **KP-114** (Accounts) Delete booking file asks first with an honest explanation; account edit keeps fields the dialog does not show (parent, currency, notes).
- **KP-115** (Accounts) Invoices & Receipts KPI strip: 'Outstanding', 'Collected (receipts)', 'Invoices'.
- **KP-119** (Accounts) Invoice save result says plainly whether it was 'saved and posted to the ledger' or 'SAVED, but NOT posted to the ledger'.
- **KP-120** (Accounts) Tax posting repair: a dry run ('Check what would change') before a confirmed re-post, naming skipped invoices.
- **KP-121** (Accounts) Document Branding fields feed every PDF (invoice, receipt, statement, quotation, server-sent quotation); PDF layouts and the Premium / Simpl…
- **KP-122** (Accounts) Visa CSV import skips rows whose reference is already in the ledger and derives a stable reference per row.
- **KP-123** (Accounts) Reconciliation ticks are saved on each voucher, so an accountant can stop and resume.
- **KP-124** (Leads and marketing) Leads KPI strip: Today's leads, New / untouched, Follow-ups due, Converted, Lost, Payment pending.
- **KP-125** (Leads and marketing) Per-row Open (full lead) and quick-view peek in the leads table; Excel and PDF export with 19 columns including Reference and Value (PDF thr…
- **KP-129** (Leads and marketing) The notes box clears only after the note is saved; the New Lead dialog stays open on a failed save; bulk 'Set status' skips booking leads th…
- **KP-133** (Leads and marketing) Dashboard lead figures and the activity feed are narrowed to the user's own department unless owner or Accounts.
- **KP-134** (Leads and marketing) Follow-up reminders are sent once per console session when the lead list first loads.
- **KP-135** (Catalogue) Per-row 'Download PDF' of the package brochure and 'Fare sheet PDF' of a group ticket (designs unchanged).
- **KP-136** (Catalogue) Group Tickets KPI strip (Active groups, Seats available, Filling fast, Sold out) counts all tickets, while the list count follows the filter…
- **KP-137** (Catalogue) Group ticket cost price hidden from non-cost users in the list, editor, Excel and PDF export (export columns mirror each other).
- **KP-138** (Catalogue) Group status follows seats: 0 seats = Sold Out; Closed stays manual.
- **KP-139** (Catalogue) Packages: 'Save with no price?' guard before a package goes public at PKR 0 and the 'not a number' price check; the editor cannot be closed…
- **KP-140** (Catalogue) Confirmation before deleting packages, group tickets, services and rates, content items, and before resetting a visa; content and service di…
- **KP-141** (Catalogue) Import flow: sample template, required-column check, per-row error list with row numbers, preview before writing, only valid rows imported.
- **KP-142** (Catalogue) Visa address (slug) cannot change after creation; visas override built-ins by slug.
- **KP-144** (Catalogue) Import website content is idempotent: each collection is seeded only while it is empty, so real data is never overwritten.
- **KP-149** (Staff and settings) Settings: the muted-events banner and 'MUTED' / 'on' chip labels; Marketing & Tracking save reported only after reading the values back from…
- **KP-152** (Staff and settings) Staff WhatsApp templates: 'Reset all to defaults' asks first; live WhatsApp-style preview beside each editor; the default messages keep thei…
- **KP-153** (Staff and settings) Twilio / WhatsApp setup: credential boxes never pre-filled; changing the sending number shows old and new and asks first; a blank sender kee…
- **KP-154** (Staff and settings) System Logs: read-only, newest first (limit 120); loading, denied and empty shown differently; rows kept while refreshing; 'Failures only' f…
- **KP-158** (Shell) Sign-in: never reveals whether an email exists (one message for wrong password and unknown account; 'If an account exists…' reset wording);…
- **KP-159** (Shell) Forced password change before the console opens while mustChangePassword is true; the flag is cleared on success.
- **KP-161** (Shell) Dark mode: top-bar toggle, saved in the browser ('mf.console.dark'), loaded before first paint, navy rail in both modes, reset when the cons…
- **KP-163** (Shell) Connection banner: a write probe every 120 seconds, three strikes before the alarm, clears on the first success, 'Reload now'.
- **KP-171** (Shell) Dashboard KPI strip (Leads Pulse, Pipeline & Payments tiles; 5/4/3/2 columns by pane width, measured on the content pane); department pulses…
- **KP-172** (Shell) Money and date shapes: rs() gives 'Rs 45,000' and '(Rs 45,000)' for negatives; dayOf gives '21 Oct 2026'.

<details><summary>Technical: how the test column was made</summary>

For each item, its distinctive labels, keys and class names were searched with `grep -rnF` in `test/`, `tool/rules/` and `tool/build/`, counting only real test files (`*_test.dart`, `*.test.mjs`) and the `tool/build/check_*.mjs` build guards. Up to two places per search term are listed, as file:line plus the term found. Terms too general to mean anything (for example "Refresh" or a number prefix used as sample data) were not counted. A listed place shows the term is checked there; it does not prove every part of the item is covered.

</details>
