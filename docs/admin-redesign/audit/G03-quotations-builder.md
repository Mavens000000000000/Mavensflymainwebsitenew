# Quotations — creation flow and builder — audit

Verified 2026-12-03 by an independent re-read: 0 refuted, 15 corrected, 2 screens added, 7 problems added.

Group G03. Read-only audit of today's code, 3 Dec 2026. Data file: `G03-quotations-builder.json` (same IDs).
Nothing here was run in a browser; every statement comes from reading the code. Pixel figures for the 390px
width are worked out from the paddings and fixed widths in the code and are marked "estimate".

## Summary for synthesis

**Purpose.** Making a quotation: "New quotation", two popups (service, customer), then a full-screen step-by-step
builder (customer, service lines, price, payments and review). The last step saves (the server issues the MFLY
number), stores and prints the PDF, and changes status (Confirmed, Partially Paid and Fully Paid create the booking).
**Count.** 27 items: 1 section wrapper (three tabs), 1 unused button, 2 popup pages, 1 builder page, 7 step
panels, 4 sub-panels of the last step, 4 banners, 2 menus, 1 date picker, 4 widgets (step rail, action bar,
rate picker, autosave chip). 50 problems: 4 blocker, 23 major, 23 minor. 16 business-logic flags.

**Five worst problems.**
1. **G03-P1 (blocker)** Saving a quotation that already has a number creates a NEW number: the number is only
   sent on the "Retry save with the SAME number" path. "Open / Edit", change, "Save quotation" gives a second
   quotation; Save twice gives a third. The screen's own warnings say "replace" and "save over". Confirmed in the
   adapter (`quotation_adapter.dart:1448-1454`) and on the server (`functions/quotation-native.js:1084-1086`).
2. **G03-P2 (blocker)** The save result ("Not saved. …", the number, the retry button) is drawn only inside the
   last step's scroll area; Save can be started from any step (Ctrl+S, three-dot menu), where a failure is silent
   and a success shows only as the page title changing.
3. **G03-P3 (blocker)** One autosave slot per staff name: starting a new quotation overwrites the stored
   unfinished draft within 4 seconds. "Restore draft" works only while that banner is still open; "Duplicate"
   overwrites it with no banner at all.
4. **G03-P4 (blocker)** Edits to a saved quotation are never autosaved and nothing guards leaving; Esc on the
   first step closes the builder, even from inside a text box.
5. **G03-P9 / P10 / P11 (major)** Boxes can differ from what is saved: picked rates do not appear in the text
   boxes (checked against the Flutter SDK source), unreadable or cleared numbers silently keep the old value, the
   discount box shows a stale number.

Found on verification: **G03-P44 (major)** "Document title", "Remarks", "Agent / Agency", "Agent code" and the
document language are not kept with the saved quotation (a reopened B2B quotation fails its own checklist, the
agent pair is printed nowhere, an Urdu quotation reopens as English); **G03-P45 (major)** the "Remarks" / "Notes" box reads as an office memo but prints
on the customer's Simple PDF; **G03-P47 (major)** amounts have no thousands separators ("PKR 1250000").

Also: nothing destructive confirms (remove line, discard draft, a confirmed or paid status creates a booking)
P6-P8; system words shown to travel agents ("web app", "masters", "script update", "ROE", "Pax", "B2C") P13-P17,
P49; the last step is ten blocks with the same action in up to four places P19-P20; phone width breaks the service
popup P27 and squeezes three more places P26, P28, P29.

**Already good (keep).** Plain messages wherever a save, PDF or status call fails (no raw errors); staged save
progress with seconds; same-number retry; the "To save, still needed: …" line on every step; the validity rail;
autosave with restore; hand-typing when rates fail to load; one document language; labelled 48px inputs.

**Hard constraints touched.**
- Numbering: P1 / flag 1 (does a re-save update or make a new number?). Owner decision; format untouched.
- Pricing math: flags 3-6 (hidden lines still priced, adult rate on child lines, default exchange rate 77,
  discount with no limit). Record only; do not "fix" in the redesign. P47 is display formatting only.
- Backend contract: flag 13 (the save payload has no remarks, document title, agent fields, validity date or
  language). The redesign must not add keys; it can only say honestly what is kept.
- Urdu/English gate: the builder has no "Print language" dialog on purpose; its "Document language" picker is
  the gate (test-pinned, flag 12). The choice is not stored and comes back as English on reopen (flag 14).
  PDF theme picker (Premium / Simple) stays; documents untouched ("Remarks" prints on Simple only, flag 15).
- Voucher / booking rules: which statuses create a booking is decided on the server (flags 9 and 16).
- Must-keep found here: autosave + restore, popup-guided creation, validity indicator. About 20 labels and
  keys are pinned by tests and four golden images pin today's look (see "Must-keep").
- Build guards: `check_toolbars.mjs` and `check_glyphs.mjs` pass today (run read-only by the first auditor). The
  glyph check exempts Arabic script (`tool/build/check_glyphs.mjs:24-49`), which is what lets "Urdu — اردو" through:
  that label is drawn with Flutter's runtime Noto fallback fetched from fonts.gstatic.com, not with a bundled font
  (corrected on verification). Design system: 100% older console system (`cc.` 159, `AppType.` 74, `AdminColors.` 0).

## Files covered

| File | Lines | Range read |
|---|---|---|
| `lib/features/admin/quotation/admin_quotation_builder.dart` | 3833 | 1-3833 (all) |
| `lib/features/admin/quotation/quotation_new_flow.dart` | 685 | 1-685 (all) |
| `lib/features/admin/quotation/quotation_step_validity.dart` | 141 | 1-141 (all) |
| `lib/features/admin/quotation/quotation_draft_store.dart` | 185 | 1-185 (all) |
| `lib/features/admin/widgets/admin_quotation_button.dart` | 126 | 1-126 (all) |
| `lib/features/admin/quotation/admin_quotation_models.dart` (context) | 686 | enums, labels, getters: 18-290, 517-580 |
| `lib/features/admin/quotation/document/document_wiring.dart` (context) | 490 | 97-175 (priced-line rules, live pricing, the five readiness checks) |
| `lib/features/admin/quotation/quotation_adapter.dart` (data layer) | 1720 | 183-365, 780-830, 975-996, 1228-1250, 1395-1645 |

Also looked at, to follow calls: `admin_quotation_list.dart` 227-391 (how the builder is opened),
`functions/quotation-native.js` 1076-1118 (what the server does with a save), `lib/features/admin/widgets/admin_ui.dart`
839-900 (`ConsoleSelectCard`), `lib/core/utils/export/print_language.dart` 29-59, `lib/core/design/tokens.dart`
(spacing values), `lib/core/design/typography.dart` (type sizes), and the four test files that pin these screens.

Opened again on verification (2026-12-03): all five assigned files line by line; `quotation_adapter.dart` 183-470, 650-662, 700-906, 975-990, 1215-1266, 1395-1470 (payload, masters fallback, reopen, save); `functions/quotation-native.js` 456-488, 785-801, 1060-1118, 1233-1262 (booking rule, agent fields, number issue, status); `admin_quotation_list.dart` 225-395 (how each entry point opens the builder); `admin_quotation_bookings.dart` 250-262; `document/document_wiring.dart` 95-175; `document/quotation_pdf_simple.dart` 245-262 (where Remarks prints); `widgets/admin_ui.dart` 826-935 (`ConsoleSelectCard`); `quotation_pdf_actions.dart` (button labels); `core/storage/local_store_web.dart`; `core/utils/export/print_language.dart` 25-62; `core/utils/export/pdf_branding.dart` 281-295; `core/design/tokens.dart` and `typography.dart` (sizes used in the phone-width estimates); and the Flutter SDK source `/root/flutter-sdk/packages/flutter/lib/src/material/text_form_field.dart` 375-413 and `widgets/form.dart` 798-803 (G03-P9). Still nothing was run in a browser.

## Screen inventory

Permission for everything below: none. The sidebar entry is `_Section(Icons.request_quote_outlined, 'Quotations', () => AdminQuotationModule(viewer: me), _any, …)`
(`lib/features/admin/admin_dashboard.dart:479-480`); `_any` is "every signed-in staff member". No screen in this
group checks a permission key or a department.

Design system for everything below: **older console system only** (`cc.*`, `AppType.*`, `AppSpace.*`, `AppRadius.*`,
`AppShadows.*`), mixed with stock Material 3 widgets left at their defaults (`ChoiceChip`, `SegmentedButton`,
`DropdownButton`, `Card`, `AppBar`, `showDatePicker`). No `AdminColors` / `AdminSpacing` token is used.

### G03-S1 Quotations (tabs: QUOTATIONS / BOOKINGS & VOUCHERS / MASTERS)
- **Where:** `lib/features/admin/widgets/admin_quotation_button.dart:30` (`AdminQuotationModule`).
- **Reached from:** sidebar "Quotations". **Who:** everyone.
- **Purpose:** one wrapper that shows three tabs and hands the same data adapter to each.
- **Primary action:** none (it is only the tab bar).
- **Data shown:** tab labels `'QUOTATIONS'`, `'BOOKINGS & VOUCHERS'`, `'MASTERS'` (lines 52-54). The tab contents belong to other groups.
- **Actions:** the three tabs. Swiping between tabs is on (`TabBarView` default).
- **Loading / empty / error:** n/a here.
- **Feedback / destructive:** n/a.
- **Narrow:** the `TabBar` is not scrollable; three equal tabs on 390px get about 130px each (estimate) and "BOOKINGS & VOUCHERS" is longer than that. Risky.
- **Design system:** old (`cc.ink800`, `cc.textSecondary`, `cc.ink500`), stock Material `TabBar`.

### G03-S2 "Quotation" navy shortcut button
- **Where:** `admin_quotation_button.dart:79` (`AdminQuotationButton`).
- **Reached from:** nowhere. `grep -rn "AdminQuotationButton" lib/` finds only its own file; `test/admin_redesign_golden_test.dart:265` builds it for a golden image. Staff never see it today.
- **Purpose:** a top-bar button that would jump to the Quotations section.
- **Primary action:** `'Quotation'` (line 119); a compact icon-only variant exists (no tooltip on it).
- **Design system:** old (`cc.ink800`, `Colors.white`, literal radius 8, `AppType.labelSmall` forced to 14px).

### G03-S3 Popup page 1: "New quotation — what are you quoting?"
- **Where:** `quotation_new_flow.dart:32` (`showDialog`), page built at 187 (`_servicePage`).
- **Reached from:** "New quotation" on the list (`admin_quotation_list.dart:275`, button at 442). **Who:** everyone.
- **Purpose:** choose the service.
- **Primary action:** `'Continue'` (filled, line 235), but tapping a card also continues (line 206-209).
- **Data shown:** title `'New quotation — what are you quoting?'`, subtitle `'Pick the service. The builder will open with only the steps that service needs.'`; progress strip `'Choose service'` / `'Customer'` / `'Build quotation'` (lines 612-616); eight cards, each with an icon, the type name, a one-line description and `'N steps'`:
  Umrah Full Package (7 steps) "Hotels, visa, transport & ziyarat in one package."; Hotel (4) "Makkah / Madinah hotels only, per room & night."; Umrah Visa (4) "Visa only, priced per traveller by duration."; Transport+Ziyarat (4) "Airport transfers, intercity & ziyarat trips."; Tour Package (4) "Tours & sightseeing packages, custom days."; Visit Visa (4) "Visit visas for other countries."; Air Ticket (4) "Flights only — sectors, dates & fares."; Custom/Other (7) "Anything else — free-form service lines."
- **Actions:** close icon (tooltip `'Cancel'`) closes; each card selects that type and goes to page 2; `'Cancel'` (text button) closes; `'Continue'` goes to page 2 with the current selection, which starts as Umrah Full Package (line 80); grey text `'Tip: click a card to continue'`. Tapping outside the popup closes it (default).
- **Loading / empty / error:** none needed; nothing is fetched.
- **Feedback:** none. Nothing is saved or numbered here (file header, lines 7-11).
- **Destructive:** n/a on this page.
- **Forms:** none.
- **Narrow:** breaks (estimate). `Dialog` keeps its default 40px side insets, content padding 24: about 262px inside on a 390px phone. Below 400px the grid is one column with `childAspectRatio: 2.6` (line 200), so each card is about 100px high, but icon box 36 + 8 + name line 29 + 3 + steps line 24 + 32 padding is about 132px: the description gets no room and the bottom of the card is clipped. The title uses `AppType.h2` (32px) and wraps to four or five lines next to the close button.
- **Design system:** old.

### G03-S4 Popup page 2: "Who is this quotation for?"
- **Where:** `quotation_new_flow.dart:243` (`_customerPage`).
- **Reached from:** card tap or "Continue" on page 1.
- **Purpose:** collect the basics so the builder opens prefilled.
- **Primary action:** `'Create draft & open builder'` (line 420).
- **Data shown:** title `'Who is this quotation for?'`, subtitle `'Just the basics — everything else is filled in the builder, step by step.'`; chosen service row: icon, type name, `'N-step builder · number issued on save'`; "Prepared by" as a grey read-only box with the signed-in name; a green note `'Your draft autosaves as you type. Close anytime — continue from the list, exactly where you left off.'`
- **Actions:** `'Change'` (back to page 1); client type segmented control `'B2C — Direct customer'` / `'B2B — Travel agent'`; traveller counters `'Adults'` "12+ years", `'Children'` "2–11 years", `'Infants'` "under 2 years" with minus / plus icon buttons (no tooltips, lines 533-545); `'Back'`; `'Create draft & open builder'` returns the choice and the list pushes the builder; close icon.
- **Loading / empty:** n/a. **Error:** none shown; the only rule is a disabled button.
- **Feedback:** none.
- **Destructive:** closing (X, tap outside) discards what was typed with no question. Going "Back" / "Change" keeps it.
- **Forms:** `'Customer name'` (hint "Customer name"), `'WhatsApp number'` (hint "03XX-XXXXXXX", helper `'Quotation PDF is sent on this number.'`), `'Email (optional)'`, `'Travel from'` / `'Travel to'` date buttons (`'Pick a date'`, calendar 2024-2032), `'Notes (optional)'` (2 lines; hint `'Anything the desk should remember about this customer…'`; becomes the builder's 'Remarks', which prints on the Simple PDF, G03-P45). Validation: the button is on only when the name is not empty and total travellers > 0 (`_canCreate`, lines 102-104). No required markers, no inline messages, no phone / email format check. Adults start at 2.
- **Narrow:** risky. Two-column rows drop to one column under 560px (line 431) and the footer is a `Wrap`: good. The segmented control has two long labels with icons in about 262px (estimate) and may clip; same 32px title.
- **Design system:** old, plus a stock `SegmentedButton` and `TextField`.

### G03-S5 The builder page: "New quotation — <service>" or "<MFLY number> — <service>"
- **Where:** `admin_quotation_builder.dart:1144` (`Scaffold`), class at 67.
- **Reached from:** popup "Create draft & open builder"; list "Open / Edit" (`admin_quotation_list.dart:289`); continue card "Continue building" (307); row action "Duplicate" (333); Bookings & vouchers "Open quotation" (`admin_quotation_bookings.dart:254`). Always pushed as a full-screen route (`admin_quotation_list.dart:261`): the console sidebar and top bar are not visible while it is open.
- **Who:** everyone.
- **Purpose:** build, price, save and document one quotation.
- **Primary action:** `'Next'` on every step but the last; `'Save quotation'` on the last (action bar, G03-S21).
- **Data shown:** app bar title `'New quotation — ${_type.label}'` or `'${_header.quotationNo} — ${_type.label}'` (lines 1150-1152); autosave chip (G03-S25); three-dot menu (G03-S6); step rail (G03-S7); banners (G03-S8, S9); one white panel, max width 880, holding the open step; sticky action bar.
- **Actions:** back arrow (framework default) leaves; keyboard: Ctrl+S save if ready, Ctrl+Enter next step or save on the last, Ctrl+P print the PDF, Esc previous step or, on step 1, leave (lines 1163-1181). The shortcuts are not shown anywhere on screen.
- **Loading:** on reopening a saved quotation a thin `LinearProgressIndicator` under the rail (line 528); the form is visible and editable meanwhile. Rate masters: text `'Loading rate masters…'` on each line card.
- **Empty:** per step (below).
- **Error:** explained, in plain sentences, for load, save, Drive and status. PDF build failures use a snackbar.
- **Feedback:** mixed. Inline text for save / Drive / status results (only on the last step), snackbars for PDF build failures, nothing for a successful preview / print / download.
- **Destructive:** leaving with unsaved edits (no check), plus the per-step items below. None confirm.
- **Narrow:** risky overall; see each step. App bar title is cut when the chip is shown (estimate: about 165px left for an 18px title).
- **Design system:** old.

### G03-S6 "Quotation actions" (three-dot menu, top right)
- **Where:** `admin_quotation_builder.dart:1261`. Icon `Icons.more_vert`, tooltip `'Quotation actions'`.
- **Purpose:** the document actions from any step.
- **Items and what they do:** `'Save quotation'` (`_save()`; does nothing, silently, when the checks have not passed); `'Preview PDF'` (build locally, open in a new tab); `'Print PDF'` (build, print dialog); `'Download PDF'` (build, save file); `'Preview voucher'`; `'Print voucher'` (price-free voucher preview, no number).
- **Loading:** none. **Error:** snackbar `'Could not build the PDF on this device. Try again.'` / `'Could not build the voucher on this device. Try again.'` **Feedback:** none on success for the PDF items; for Save the only sign off the last step is the page title changing to the MFLY number, and a failure shows nothing (G03-P2).
- **Narrow:** ok. **Design system:** stock `PopupMenuButton`.

### G03-S7 Step rail with the validity indicator
- **Where:** `admin_quotation_builder.dart:3445` (`_StepRail`), one step at 3504 (`_RailStep`); rules in `quotation_step_validity.dart`.
- **Purpose:** where am I, and is each step complete.
- **Data shown:** numbered circles and titles from `_steps()` (line 1308): `'Type & customer'`, then `'Hotels'`, `'Visas'`, `'Transport & Ziyarat'`, `'Flights / Tours / Other'` as the type requires, then `'Price summary'`, `'Payments & review'`. States: open step = navy circle with its number; valid = green circle with a tick; incomplete = amber ring, amber number and a reason under the title; not started = grey number. Reasons: "customer name missing", "travellers missing", "travel dates missing", "agent details missing", "stay dates missing", "rate missing", "duration missing", "no priced lines yet", and on the last step the first failing check in lower case plus " missing" (`quotation_step_validity.dart:140`), e.g. "adults/children/infants pax missing".
- **Actions:** tap any step to jump to it (no gate).
- **Feedback:** inline, live as fields change. The state and reason are hidden for the step that is open (`!current && incomplete`, lines 3545, 3586).
- **Narrow:** a horizontal `SingleChildScrollView` (line 3472) with no scroll hint; it does not follow the open step. About two steps fit on a phone (estimate).
- **Design system:** old.

### G03-S8 Restore banner: "You have an autosaved draft for …"
- **Where:** `admin_quotation_builder.dart:1090`.
- **Reached from:** a brand-new builder (no number, no draft passed in) when the browser already holds a draft for this staff name (lines 338-342). Not shown for "Continue building" or "Duplicate": those open with a draft already loaded (line 331), so a Duplicate overwrites the stored draft with no banner.
- **Text:** `'You have an autosaved draft for $who (${d.type.label}, saved ${autosaveAgeLabel(...)}). Restore it, or discard it and start fresh.'` e.g. "…for Ahmed Khan (Hotel, saved 12 minutes ago)". An unnamed draft reads "an unnamed customer". A draft 45 to 59 seconds old reads "saved 0 minutes ago" (G03-P48).
- **Primary action:** `'Restore draft'` (filled): replaces the form with the stored draft and jumps to its step.
- **Other action:** `'Discard'` (text): empties the stored slot at once.
- **Feedback:** the banner disappears; nothing else.
- **Destructive:** "Discard" does not confirm. Doing neither is also destructive: the autosave tick overwrites the stored slot with the new draft after 4 seconds; "Restore draft" still works from memory while the banner stays open, and the old draft is gone once the builder is closed or the new quotation is saved (G03-P3).
- **Narrow:** one Row, two buttons that cannot wrap (lines 1105-1134); the sentence is squeezed into about 100px (estimate).

### G03-S9 Saved-quotation load banner
- **Where:** `admin_quotation_builder.dart:524` (`_existingBanner`), loader at 415.
- **Reached from:** opening a quotation that has a number.
- **States (exact text):**
  - loading: a bare `LinearProgressIndicator`, no words;
  - not found: `'Quotation $number was not found in the console records. The fields below start blank — check the number before saving.'`
  - failed with a server message: `'Could not load the saved quotation: ${e.message} The fields below may be incomplete — do not save over this quotation until it loads.'`
  - failed otherwise: `'Could not load the saved quotation. Check the connection and reopen it — do not save over it until it loads.'`
  - Sheets-only record: `'This quotation was saved in the Sheets system — its lines and prices are stored there and cannot be loaded here yet, so the fields below start blank. Do not save from this screen unless you mean to replace the saved quotation.'`
- **Actions:** none. No "Try again". Save is not blocked in any of these states.
- **Narrow:** ok (icon + wrapping text).

### G03-S10 Step 1: "Type & customer"
- **Where:** `admin_quotation_builder.dart:1349`.
- **Purpose:** what is being quoted and for whom.
- **Primary action:** `'Next'`.
- **Data shown / fields, in order:**
  - heading `'Quotation type'`: eight chips `'${t.label} (${t.code})'`, e.g. "Umrah Full Package (UMR)", "Hotel (HTL)", "Umrah Visa (VSA)", "Transport+Ziyarat (TRN)", "Tour Package (TUR)", "Visit Visa (VIS)", "Air Ticket (TKT)", "Custom/Other (OTH)";
  - heading `'Header'`: read-only `'Quotation No'` = `'Issued on save by the web app'` or the number; read-only `'Status'`; input `'Document title'` (helper `'Shown on the PDF. Leave blank for the default title.'`); two chips with no label: `'B2C'`, `'B2B'`;
  - heading `'Customer & trip'`: `'Customer name'` (helper `'Full name of the person this price is for.'`), `'Phone'`, `'WhatsApp'`, `'Email'`, `'Nationality'`, `'City'` (helper "The customer's home city."); steppers `'Adults'`, `'Children'`, `'Infants'` (icon tooltips `'One less'` / `'One more'`); read-only `'Total travellers'`; date buttons `'Take-off date'`, `'Return date'` (`'Choose date'` when empty); read-only `'Trip days'`, `'Prepared by'`, `'Valid until'` = `'3 days from the save date'`; `'Remarks'` (helper `'Anything the desk should remember. Optional.'`); for B2B only: `'Agent / Agency'`, `'Agent code'`.
- **Actions:** every chip, input, stepper and date button above; changing the type chip changes which steps exist.
- **Not kept on save:** `'Document title'`, `'Remarks'`, `'Agent / Agency'` and `'Agent code'` are not in the save payload (`quotation_adapter.dart:235-362`) and are blank when the quotation is reopened (G03-P44). The title prints on the PDF built in the same sitting; `'Remarks'` prints on the Simple PDF only (G03-P45); the agent pair prints on no PDF.
- **Loading / empty:** n/a. **Error:** none on this step.
- **Forms / validation:** none inline, no required markers. What is required (name, at least one traveller, both dates, agent pair for B2B) is only told by the rail reason after leaving the step, the orange `'To save, still needed: …'` line in the action bar, and the checklist on the last step. No format checks on phone, WhatsApp, email. No date-order check (a return before take-off shows a negative "Trip days").
- **Narrow:** risky. Read-only rows and steppers use a fixed 170px label column (lines 3121, 3423): stepper row needs 302px of about 324px available (estimate). Two-field rows never stack. The client-type chips sit in a plain Row (line 1383), fine for two short chips.
- **Design system:** old + stock `ChoiceChip`.

### G03-S11 Step: "Hotels" (panel heading "Hotel lines")
- **Where:** `admin_quotation_builder.dart:1510`, card at 1534.
- **Purpose:** the hotel stays.
- **Primary action:** `'Next'`; the working button is `'Add hotel line'` (outlined, below the cards).
- **Data shown:** note `'Pick a hotel from the masters — the rate fills in. Change any field after picking. Nights count from check-in to check-out.'`; per card: title `'Hotel line N'`, picker `'Hotel — pick from masters'` (G03-S24), inputs `'Hotel name'`, `'City'`, `'Stars'`, `'Room type'`, `'Meters from Haram'`, dropdown `'Rate basis'` (Per Person, Per Adult, Per Child, Per Infant, Per Room, Per Night, Per Vehicle, Per Trip, Per Group, Per Ticket, Per Service), `'Rooms'`, `'Travellers in room'`, `'Check-in date'`, `'Check-out date'`, read-only `'Nights (auto)'`, `'Rate (SAR)'`, `'Extra beds'`, `'Extra-bed rate / night (SAR)'`, read-only `'Line total (SAR)'`.
- **Actions:** `'Add hotel line'`; bin icon, tooltip `'Remove line'` (deletes at once); the picker; all inputs.
- **Loading:** `'Loading rate masters…'` in place of the picker. **Empty:** `'No hotel lines yet — add the first below.'` (grey italic). **Error:** note `'Masters could not load (<message>). You can still type each line by hand.'` (G03-S26); picker replaced by `'No master rows loaded — type the name by hand below.'`
- **Feedback:** the line total recalculates as fields change.
- **Destructive:** remove line, no confirm, no undo.
- **Validation:** none inline. Number boxes drop unreadable input silently (lines 3017-3019, 3050-3052). Check-out before check-in is accepted.
- **Narrow:** risky; three inputs share one row (lines 1659-1679).

### G03-S12 Step: "Visas" (panel heading "Visa lines")
- **Where:** `admin_quotation_builder.dart:1687`.
- **Data shown:** note `'One line per group: Adult, Child, or Infant. Pick the visa type from the masters — the rate fills in.'`; per card: title `'Visa line N — Adult'` (or Child / Infant), picker `'Visa type — pick from masters'`, inputs `'Visa type'`, `'Duration'`, `'Travellers'`, `'Rate (SAR)'`, read-only `'Line total (SAR)'`.
- **Actions:** `'Add Adult line'`, `'Add Child line'`, `'Add Infant line'` (three outlined buttons in a Wrap); bin `'Remove line'`.
- **Empty:** `'No visa lines yet.'` Loading / error: as Hotels.
- **Destructive:** remove line, no confirm. **Validation:** none inline; the rail later says "duration missing" or "rate missing".
- **Narrow:** two-field rows only; ok to risky.

### G03-S13 Step: "Transport & Ziyarat" (panel heading "Transport & Ziyarat lines")
- **Where:** `admin_quotation_builder.dart:1804`.
- **Data shown:** note `'Pick a service from the masters — the rate fills in. Change any field after picking.'`; per card: title `'Line N — <service or —>'`, picker `'Service — pick from masters'`, inputs `'Service'`, `'Route'`, `'Vehicle'`, `'Category'`, date `'Date'`, dropdown `'Rate basis'`, `'Quantity'`, `'Rate'`, dropdown `'Currency'` (SAR, PKR), read-only `'Line total'` with the currency.
- **Actions:** `'Add transport / ziyarat line'`; bin `'Remove line'`.
- **Empty:** `'No transport lines yet.'` Loading / error / destructive / validation: as Hotels.

### G03-S14 Step: "Flights / Tours / Other" (panel heading "Flights / Tours / Other services")
- **Where:** `admin_quotation_builder.dart:1979`.
- **Data shown:** note `'Pick a service from the catalog — the rate fills in. Change any field after picking.'`; per card: title `'Line N — <service or —>'`, picker `'Service — pick from catalog'`, inputs `'Service'`, `'Route'`, `'Details'`, `'Class'`, `'Type'`, `'Category'`, date `'Date'`, dropdown `'Rate basis'`, `'Quantity'`, `'Rate'`, dropdown `'Currency'`, read-only `'Line total'`.
- **Actions:** `'Add service from catalog'` (adds a blank line; the name suggests a catalogue opens, it does not, G03-P49); bin `'Remove line'`.
- **Empty:** `'No service lines yet.'` Rest as Hotels.

### G03-S15 Step: "Price summary"
- **Where:** `admin_quotation_builder.dart:2171`.
- **Purpose:** see the totals, set the exchange rate and the discount.
- **Primary action:** `'Next'`.
- **Data shown:** note `'SAR is the calculation currency. A saved quotation FREEZES its rates + ROE — later master changes never re-price old quotes.'`; rows `'Subtotal — Hotels (SAR)'`, `'Subtotal — Visas (SAR)'`, `'Subtotal — Transport (SAR)'`, `'Subtotal — Other (SAR)'`, `'GROSS TOTAL (SAR)'`; `'ROE (1 SAR = PKR)'` with a 96px box and `'per quotation'`; `'SAR in PKR'`, `'PKR items'`, `'GROSS TOTAL (PKR)'`; `'Discount'` dropdown (None, Percentage, SAR Amount, PKR Amount, Round To Total) + a 140px value box (hint "—", "%", "SAR", "PKR", "PKR total"); helper per type (`'Choose a discount type first.'`, `'Percent off the total. Example: 10 means 10% off.'`, `'Amount off, in SAR.'`, `'Amount off, in PKR.'`, `'The final total in PKR. The discount is the difference.'`); `'Discount (PKR)'`; navy band `'NET TOTAL (PKR)'`, `'PKR <amount>'` at 34px, `'NET (SAR) <amount> · ROE <rate>'`. All subtotal rows show even for blocks this type does not have. Amounts have no thousands separators (`toStringAsFixed(0)`, line 2428; G03-P47).
- **Actions:** exchange-rate box, discount type, discount value.
- **Loading / empty / error:** none. With no lines every figure reads 0.
- **Feedback:** figures recalculate as you type.
- **Validation:** none shown. Unreadable exchange rate keeps the old one (line 2246); a blank discount value means no discount; the discount box is not cleared when the type changes (G03-P11).
- **Narrow:** breaks (estimate): the exchange-rate Row (lines 2210-2255) has no flexible child and needs about 335px of about 285px.
- **Design system:** old; one stock `DropdownButton` styled by hand, others `DropdownButtonFormField`.

### G03-S16 Last step: "Payments & review"
- **Where:** `admin_quotation_builder.dart:2466`.
- **Purpose:** payments, final check, document choices, save and its result, Drive, status. Ten blocks in one scroll; four of them are listed separately below (S17-S20).
- **Primary action:** `'Save quotation'` (in the action bar).
- **Blocks in order:**
  1. `'Payments'`: note `'Add each payment as it arrives: date, method, reference, amount in PKR.'`; list rows `'<d MMM yyyy> — <method> — PKR <amount> (<reference>)'` with bin `'Remove payment'`; `'Total Received (PKR)'`, `'Remaining Balance (PKR)'`.
  2. `'Add a payment'`: `'Payment date'` (`'Choose date'`), `'Method'` (Bank transfer, Cash at office, Other), `'Reference'` (helper `'Bank reference, if any.'`), `'Amount (PKR)'` (helper `'Amount the customer paid, in PKR.'`), button `'Add payment'`.
  3. `'Review before save'`: `'Type'`, `'Client'`, `'Pax'` ("2A / 0C / 0I"), `'Status'`, `'NET TOTAL'`, `'Readiness'` (`'All checks pass'` / `'Some checks incomplete'`), `'Terms'` = `'Terms 1–6 + payment note (company settings)'`.
  4. `'Proforma theme'` (S17). 5. `'Document language'` (S17). 6. `'Readiness check'` (S18).
  7. Save messages (inventoried on their own as G03-S27): the orange `'To save, still needed: …'`; while saving the stage text and a progress bar; red box `'Not saved. <message>'` with, when a number was already issued, `'Retry save with the SAME number'`; green box `'Saved. Quotation number: <number>'`, optional warning `'Saved, but the PDF could not be rendered: <message>. Tap Save PDF to Drive to try again.'`, optional `'PDF: <web address>'`.
  8. Grey explainer `'Save sends this quotation to the web app. The web app issues the MFLY number and stores it. Download PDF saves the same document to this device. Save PDF to Drive puts the same document in Drive.'`
  9. `'Save PDF to Drive'` and the stored-PDF buttons (S20). 10. `'Change status'` (S19).
- **Empty:** `'No payments added yet — add the first one below.'`
- **Loading:** stage label + `LinearProgressIndicator` while saving (lines 2669-2683).
- **Error:** explained; server messages are shown as given by the adapter, with a plain fallback `'Could not save this quotation. Nothing was saved. Check the connection and try again.'`
- **Feedback:** inline only, in this scroll area.
- **Destructive:** `'Remove payment'` deletes at once.
- **Validation:** payment amount only: `'Enter an amount more than 0, in PKR.'` (inline, red, line 2446). A payment with no date is dated today without saying so.
- **Narrow:** risky: long, and the two theme / language cards sit side by side in fixed Rows.

### G03-S17 "Proforma theme" and "Document language"
- **Where:** `admin_quotation_builder.dart:2598` and 2624.
- **Data / actions:** two pill cards `'Premium — 4-page magazine'` / `'Simple — 1-page dense'`; two pill cards `'English'` / `'Urdu — اردو'`. Selected = navy fill. Notes: `'Which proforma renders on Export PDF. Defaults to the admin-only backend setting (Premium); this overrides it for this quotation only.'` and `'The one language every document renders in — preview, print, download and the stored PDF all use this choice. Urdu is fully right-to-left in Naskh type — for clients who read Urdu. Defaults to English; this overrides it for this quotation only.'`
- **What they do:** set the theme and language used by every local PDF build and by the stored PDF; the language is also remembered for other screens' print-language dialogs (line 2649). No server call.
- **Feedback:** the pill fills. **Narrow:** two `Expanded` cards per row; labels wrap; ok.
- **Design system:** shared `ConsoleSelectCard` (`admin_ui.dart:839`).

### G03-S18 "Readiness check"
- **Where:** `admin_quotation_builder.dart:3323`; the five checks come from `document_wiring.dart:142`.
- **Data shown:** heading `'Readiness check'`, pill `'N/5 ready'`, a progress bar, five rows: `'Customer name'`, `'Adults/Children/Infants pax'`, `'Take-off and return dates'`, `'At least one priced line'`, and `'Client type B2C'` (or `'Agent / Agency + Agent Code (B2B)'`). A passed row is a navy pill with a white tick icon, a pending row a white pill with an empty circle icon (`admin_ui.dart:902-909`).
- **Actions:** none; the rows look like the selectable pills above them but are display only.
- **Narrow:** ok.

### G03-S19 "Change status"
- **Where:** `admin_quotation_builder.dart:2809`.
- **Data / actions:** note `'A confirmed status creates the booking (MFLY-BKG-…). Save the quotation first — a status needs its MFLY number.'`; dropdown `'New status'` (Draft, Sent, Follow-up, Confirmed, Partially Paid, Fully Paid, Paid Closed, Cancelled, Expired); button `'Update status'` (off until the quotation has a number; reads `'Updating…'` while busy). Calls `quotationStatus`.
- **Error:** `'Save the quotation first — a status needs its MFLY number.'`; the server's message; fallback `'Could not change the status. Nothing changed. Try again.'`
- **Feedback:** `'Status updated to <status>.'`, `'Booking created: <MFLY-BKG-…>'`, or `'Status saved, but the booking could not be created: <message>'`.
- **Destructive:** Confirmed, Partially Paid, Fully Paid (each issues a booking number, `functions/quotation-native.js:486`), Cancelled, Expired (mark an existing booking): no confirmation.
- **Narrow:** ok (dropdown expands, button keeps its width).

### G03-S20 "Save PDF to Drive" and the stored-PDF buttons
- **Where:** `admin_quotation_builder.dart:2755` and 2793-2807 (`QuotationPdfActions`, defined in `quotation_pdf_actions.dart`, another group).
- **Actions:** `'Save PDF to Drive'` (builds the PDF from the form and stores it; label becomes the stage, e.g. "Rendering PDF… (3s)", "Storing in Drive…"); once the quotation has a number: `'Preview PDF'`, `'Print PDF'`, `'Download PDF'`, `'WhatsApp'`, `'Copy link'`, `'Email'` for the stored PDF.
- **Error:** `'Save the quotation first — Drive needs its MFLY number.'`; server message; fallback `'Could not save the PDF to Drive. Download PDF still works.'`
- **Feedback:** `'PDF saved to Drive.'` and the raw web address as selectable text.
- **Narrow:** depends on `QuotationPdfActions` (six buttons); risky.

### G03-S21 Sticky action bar
- **Where:** `admin_quotation_builder.dart:3608` (`_ActionBar`).
- **Data / actions:** `'Back'` (text button, hidden on step 1); on every step but the last a filled `'Next'` with an arrow icon; on the last step `'Document'` menu (S22), outlined `'Preview PDF'`, filled `'Save quotation'` (off until all five checks pass; while saving its label is the stage with seconds). Under the buttons, on every step, the orange `'To save, still needed: <labels>.'`
- **Feedback:** the Save label changes while saving; the result itself is not shown here.
- **Narrow:** ok: a `Wrap` inside `Expanded` (line 3680), written to satisfy `check_toolbars.mjs`.
- **Note:** "Next" never checks anything; after a successful save the bar still offers "Save quotation".

### G03-S22 "Document" menu (tooltip "Document actions")
- **Where:** `admin_quotation_builder.dart:3692`.
- **Items:** `'Preview PDF'`, `'Print PDF'`, `'Download PDF'`, `'Save PDF to Drive'` (shows the stage and is disabled while busy), divider, `'Preview voucher'`, `'Print voucher'`. The button itself reads `'Document'`, or the Drive stage while storing.
- **What they do:** as in S6 and S20. PDFs are built in the browser (`renderQuotationPdf`, `renderVoucherPdf`), then `previewPdf` / `printPdf` / `deliverPdf`. Voucher: price-free, no number, so it is a preview.
- **Loading:** none for preview / print / download. **Error:** snackbars as S6. **Feedback:** none on success.
- **Narrow:** ok.

### G03-S23 Date picker
- **Where:** `admin_quotation_builder.dart:3093` (`showDatePicker`, 2020-2100) and `quotation_new_flow.dart:489` (2024-2032).
- **Stock Material calendar**, default colours and buttons. Dates display as "5 Dec 2026" in both places (two separate formatters: `_fmtDate` and `dayOf`).

### G03-S24 "Pick from masters" rate picker
- **Where:** `admin_quotation_builder.dart:3192` (`_masterPicker`); load at 376.
- **Data shown:** label per step (`'Hotel — pick from masters'`, `'Visa type — pick from masters'`, `'Service — pick from masters'`, `'Service — pick from catalog'`); dropdown hint `'Pick from masters'`; options `'<name> — <city>'` or `'<name>'` (no rate shown). When the data is sample data: `'Sample rows — not real workbook rates yet. The live masters need the approved script update.'`
- **What it does:** copies name, city, stars, room type, rate, extra-bed rate (hotel); type, duration, rate (visa); service, route, vehicle, rate, currency (transport); service, route, rate, currency (other) into the line. The rate is the adult B2C or B2B rate by client type. Source: gateway `quotationMasters`.
- **Loading:** `'Loading rate masters…'` **Empty:** `'No master rows loaded — type the name by hand below.'` **Error:** the step note `'Masters could not load (…). You can still type each line by hand.'`
- **Feedback:** none of its own; see G03-P9 on whether the boxes show the picked values.
- **Narrow:** ok (full-width dropdown, long names ellipsised).

### G03-S25 Autosave chip
- **Where:** `admin_quotation_builder.dart:1054`; store in `quotation_draft_store.dart`.
- **Data shown:** green pill with a cloud-tick icon: `'Autosave on'` until the first write, then `'Autosaved HH:mm'`. Hidden when the quotation was opened with a number.
- **What happens:** every 4 seconds, if the draft changed, it is written to this browser's storage under the staff name; once more on close; cleared after a successful save.
- **Error:** silent. When the browser refuses to store, `save` returns false and the chip stays on "Autosave on" (line 174).
- **After a save:** autosave stops and the stored draft is cleared (line 187), but the chip stays on screen with its last "Autosaved HH:mm" because it is tied to how the page was opened (line 159).
- **Narrow:** ok, but it takes title space.

### G03-S26 "Masters could not load (…)" note [added on verification]
- **Where:** `admin_quotation_builder.dart:3265` (`_mastersNote`); message set at 381-389 from `_fetchMaster` (392-406).
- **Reached from:** top of the Hotels, Visas, Transport & Ziyarat and Flights / Tours / Other steps, when the saved-rates read failed for at least one of the four kinds.
- **Text:** `'Masters could not load ($_mastersError). You can still type each line by hand.'` in a pale box. The bracket holds the first error: the server's message, or `'Could not load the rate masters. You can still type each line by hand.'` (which repeats the ending, G03-P24).
- **Actions:** none. No "Try again"; the rates are fetched once, when the builder opens.
- **What else happens:** the pickers of the kinds that did load keep working; a kind that failed shows `'No master rows loaded — type the name by hand below.'` in place of its picker.
- **Narrow:** ok (wrapping text). **Design system:** old.

### G03-S27 Save result box [added on verification]
- **Where:** `admin_quotation_builder.dart:2684` (failure) and 2713 (success); progress line at 2669.
- **Reached from:** inside the "Payments & review" step, under the readiness checklist, after any save attempt (button, three-dot menu, Ctrl+S, Ctrl+Enter). It is not drawn on any other step.
- **States (exact text):**
  - saving: the stage (`'Saving quotation…'`, `'Rendering PDF…'`, `'Storing in Drive…'`, with seconds after 2s) over a `LinearProgressIndicator`;
  - failed: red box `'Not saved. <message>'`; when the number was already issued, the button `'Retry save with the SAME number'`;
  - saved: green box `'Saved. Quotation number: <number>'`; optional amber `'Saved, but the PDF could not be rendered: <message>. Tap Save PDF to Drive to try again.'` (the message can repeat the same sentence, G03-P46); optional selectable `'PDF: <web address>'`.
- **Primary action:** `'Retry save with the SAME number'` (failure with an issued number only).
- **Feedback:** inline only; no toast, no change in the header except the title taking the number.
- **Narrow:** ok. **Design system:** old.

## UX problems

Severity: blocker = staff cannot finish, data could be wrong or lost, or a failure is silent; major = likely confusion or a mistake; minor = polish. Listed blockers first, then majors, then minors, each in ID order.

### G03-P1 — blocker — other

- **Screen:** G03-S21 (Sticky action bar (bottom of the builder))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:641`
- **Quote:** `retryQuotationNo: retryNo,`
- **What staff experience:** Save only ever sends an existing number on the 'Retry save with the SAME number' path. A staff member who opens MFLY-UMR-2026-0012 with 'Open / Edit', corrects a rate and presses 'Save quotation' gets 'Saved. Quotation number: MFLY-UMR-2026-0013': a second quotation, while the original stays as it was. Pressing 'Save quotation' again after any successful save (the button stays on) issues yet another number. The banners on the same screen say 'replace the saved quotation' and 'do not save over this quotation', so staff believe they are updating.
- **Fix:** Owner decision first (see business flags); then the Save button must say what it will do ('Save changes to MFLY-…' or 'Save as a new quotation') and turn into a saved state after success instead of staying live.

### G03-P2 — blocker — feedback

- **Screen:** G03-S16 (Payments & review (last step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2697`
- **Quote:** `'Not saved. ${_saveError!}'`
- **What staff experience:** The save result ('Not saved. …', 'Saved. Quotation number: …', the retry button, the PDF warning) is drawn only inside the last step's scrolling content, below payments, review, theme, language and the checklist. Save can also be started with Ctrl+S or the three-dot menu from any step: there the staff member sees no progress and no error. A success shows only as the page title changing from 'New quotation — …' to the MFLY number (line 1150); a failure shows nothing at all. On the last step the result is often below the fold while the button simply goes back to 'Save quotation'. A failed save looks like nothing happened.
- **Fix:** Show save progress and result in the page header on every step, plus a toast; keep the full message and the same-number retry next to the Save button.

### G03-P3 — blocker — other

- **Screen:** G03-S8 (You have an autosaved draft for <customer> … (restore banner))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:174`
- **Quote:** `if (_draftStore.save(widget.viewer.name, draft, step: _step)) {`
- **What staff experience:** There is one draft slot per staff name. When a new quotation opens while an older draft is stored, the banner offers 'Restore draft' or 'Discard', but the 4-second autosave has no check for the open offer (`_autosaveTick`, lines 169-183) and writes the new draft over the old one in the browser. While the banner stays on screen 'Restore draft' still works (the old draft is held in memory), but the moment the staff member closes the builder, reloads the page or saves the new quotation, the earlier draft (possibly 20 minutes of work) is gone without any message; the banner never says that ignoring it means losing it. 'Duplicate' from the list is worse: it opens the builder with a draft already loaded, so no banner is shown at all (line 331 skips the offer) and the copy overwrites the stored draft 4 seconds later.
- **Fix:** Make the choice blocking before the new draft (or a duplicate) starts autosaving: 'Continue the draft for <customer>' or 'Start new (replaces that draft)'.

### G03-P4 — blocker — destructive-confirm

- **Screen:** G03-S5 (New quotation — <service>  /  <MFLY number> — <service> (the builder page))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:159`
- **Quote:** `bool get _autosaveEnabled => widget.header.quotationNo.isEmpty;`
- **What staff experience:** Edits to an already saved quotation are never autosaved, and nothing guards leaving (no leave check anywhere in the file): the back arrow, or Esc on the first step (`Navigator.of(context).maybePop()`, line 1179), closes the builder at once. Esc is caught even while typing in a text box, so a staff member who presses Esc by habit on step 1 loses every change with no warning; on later steps Esc silently jumps back one step.
- **Fix:** Add a 'You have unsaved changes: Save, Discard, Keep editing' check on every way out, and stop Esc from closing the page.

### G03-P6 — major — destructive-confirm

- **Screen:** G03-S11 (Hotels (step: Hotel lines))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1561`
- **Quote:** `tooltip: 'Remove line',`
- **What staff experience:** The bin icon on a hotel, visa, transport or service card deletes the whole card (a hotel line has 13 inputs) at once: no question, no undo. The same for 'Remove payment' (line 2505).
- **Fix:** Remove with an 'Undo' toast for lines; a confirm for a recorded payment.

### G03-P7 — major — destructive-confirm

- **Screen:** G03-S8 (You have an autosaved draft for <customer> … (restore banner))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1123`
- **Quote:** `child: const Text('Discard'),`
- **What staff experience:** One click on 'Discard' in the restore banner erases the stored draft for good; the banner vanishes with no confirmation and no way back.
- **Fix:** Confirm ('Delete the draft for <customer>? This cannot be undone.') or offer Undo.

### G03-P8 — major — destructive-confirm

- **Screen:** G03-S19 (Change status (on the last step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2836`
- **Quote:** `Text(_statusBusy ? 'Updating…' : 'Update status'),`
- **What staff experience:** Choosing 'Confirmed', 'Partially Paid' or 'Fully Paid' and pressing 'Update status' creates a booking number (MFLY-BKG-…) immediately (server list BK_CONFIRMED, functions/quotation-native.js:486); 'Cancelled' and 'Expired' mark an existing booking at once. The only warning is a grey note above the dropdown, and it names only 'a confirmed status'. A slip of the mouse in a nine-item dropdown issues a booking.
- **Fix:** Confirm dialog for statuses with consequences, stating the consequence; same quotationStatus call.

### G03-P9 — major — form-validation

- **Screen:** G03-S24 (Pick from masters (rate picker on every line card))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2978`
- **Quote:** `initialValue: initialValue,`
- **What staff experience:** Read from the code and checked against the Flutter SDK source installed for this project (/root/flutter-sdk/packages/flutter/lib/src/material/text_form_field.dart:380-413: `initialValue` is read once in initState and never again); not yet seen in a running console. Line text boxes are `TextFormField`s with a fixed key and an `initialValue`. Picking a row in 'Hotel — pick from masters' updates the line data and the 'Line total (SAR)', but the boxes 'Hotel name', 'City', 'Stars', 'Rate (SAR)' keep showing what they showed before (blank, or 0) until the staff member leaves the step and comes back. The note above says 'the rate fills in'. Staff either retype everything or trust boxes that do not match what will be saved.
- **Fix:** The shared line card must show the picked values in the fields (controller-backed inputs) and confirm with a short 'Filled from saved rates' note.

### G03-P10 — major — form-validation

- **Screen:** G03-S11 (Hotels (step: Hotel lines))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:3019`
- **Quote:** `if (parsed != null) onChanged(parsed);`
- **What staff experience:** Number boxes ignore anything they cannot read and keep the previous value without saying so. Typing '1,500' in 'Rate (SAR)' leaves the rate at 1; clearing a box that held 350 leaves the rate at 3 (the last readable keystroke) while the box looks empty. The same for 'Rooms', 'Quantity', 'Travellers' and the exchange rate (line 2246). The only clue is the line total.
- **Fix:** Numeric inputs that accept thousands separators, show an inline 'Enter a number' message, and treat an empty box as empty.

### G03-P11 — major — form-validation

- **Screen:** G03-S15 (Price summary (step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2289`
- **Quote:** `_discountValue = null;`
- **What staff experience:** Switching the discount type to 'None' clears the stored value but not the box; switching back to 'Percentage' shows the old number in an enabled box while no discount is applied ('Discount (PKR)' reads 0). Going straight from 'PKR Amount' 5000 to 'Percentage' keeps 5000 as a percentage and the net total goes negative with no warning.
- **Fix:** Clear and refocus the value box whenever the type changes; show the discount result next to the box; inline message when the discount exceeds the total.

### G03-P12 — major — status-clarity

- **Screen:** G03-S10 (Type & customer (step 1))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1362`
- **Quote:** `onSelected: (_) => setState(() => _type = t),`
- **What staff experience:** The 'Quotation type' chips can be changed at any time. Steps then disappear from the rail, but lines already entered on the hidden steps stay in the quotation: they are still added into the totals, saved and printed, and the staff member can no longer see or remove them.
- **Fix:** Ask before changing the service when lines exist ('Hotel lines will be removed / kept?'), or show hidden lines as a visible 'other items' list.

### G03-P13 — major — label-jargon

- **Screen:** G03-S16 (Payments & review (last step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2748`
- **Quote:** `'Save sends this quotation to the web app. The web app issues '`
- **What staff experience:** System words are shown to travel agents throughout: 'Issued on save by the web app' (1371), 'Save sends this quotation to the web app…', 'Defaults to the admin-only backend setting (Premium)' (2601), 'This quotation was saved in the Sheets system' (533), 'A saved quotation FREEZES its rates + ROE — later master changes never re-price old quotes' (2178), 'Terms 1–6 + payment note (company settings)' (2592).
- **Fix:** Rewrite every helper line in desk language: 'The number is given when you save', 'Saving keeps today's rates for this quotation', and so on.

### G03-P14 — major — label-jargon

- **Screen:** G03-S24 (Pick from masters (rate picker on every line card))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:3254`
- **Quote:** `'Sample rows — not real workbook rates yet. The live '`
- **What staff experience:** While the server answers in Sheets mode (the picker falls back to built-in sample rows, lib/features/admin/quotation/quotation_adapter.dart:880-906), staff read under every picker 'Sample rows — not real workbook rates yet. The live masters need the approved script update.' and the options are named 'SAMPLE — Mock Hotel (not a real rate)' with a rate of 0. They are told the rates in front of them are not real, in words (workbook, masters, script update, mock) that mean nothing to them, with no instruction on what to do. In every mode 'masters' is the word for saved rates ('Hotel — pick from masters', 'Loading rate masters…', 'No master rows loaded').
- **Fix:** Say 'Example rates only: type the real rate for each line' in a clear warning, and call the list 'saved rates'.

### G03-P18 — major — consistency

- **Screen:** G03-S4 (Who is this quotation for?)
- **Where:** `lib/features/admin/quotation/quotation_new_flow.dart:370`
- **Quote:** `_dateField('Travel from', _from, (d) => setState(() => _from = d)),`
- **What staff experience:** The popup and the builder's first step ask for the same things under different names: 'Travel from' / 'Travel to' against 'Take-off date' / 'Return date'; 'Notes (optional)' against 'Remarks'; 'WhatsApp number' against 'WhatsApp'; 'B2C — Direct customer' against 'B2C'; empty date buttons say 'Pick a date' in one and 'Choose date' in the other; the calendars allow 2024 to 2032 in one and 2020 to 2100 in the other. Staff then meet their own answers again on step 1 and wonder whether it is a second form.
- **Fix:** One set of field components and labels used by both; step 1 opens showing the popup answers as already filled.

### G03-P19 — major — hierarchy

- **Screen:** G03-S16 (Payments & review (last step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2568`
- **Quote:** `_blockTitle('Review before save'),`
- **What staff experience:** The last step is one long scroll of ten blocks: Payments, Add a payment, Review before save, Proforma theme, Document language, Readiness check, save messages, Save PDF to Drive, stored-PDF buttons, Change status. The review sits under the payment form, and the status control is at the very bottom of the last step although the status shows read-only at the top of the first.
- **Fix:** Three cards (Review, Documents, Payments) and a header that carries status and Save.

### G03-P20 — major — consistency

- **Screen:** G03-S22 (Document (drop-down in the action bar, tooltip 'Document actions'))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:3716`
- **Quote:** `title: Text('Preview PDF'),`
- **What staff experience:** 'Preview PDF' can be started from four places on the last step (three-dot menu, 'Document' menu, the 'Preview PDF' button beside it, and the stored-PDF panel); 'Print PDF' and 'Download PDF' from three; 'Save PDF to Drive' from two; 'Save quotation' from two. The stored-PDF panel acts on the PDF in Drive while the others build a fresh one from the form, so identically named buttons can show different documents.
- **Fix:** One Documents card and one menu; label which copy is opened ('Preview current draft' / 'Open stored PDF').

### G03-P21 — major — perceived-performance

- **Screen:** G03-S22 (Document (drop-down in the action bar, tooltip 'Document actions'))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:921`
- **Quote:** `Future<void> _previewPdf() async {`
- **What staff experience:** Preview, print and download (quotation and voucher) load settings and fonts and build the PDF with no busy sign and no disabled state. The click appears dead for some seconds; staff click again and get two tabs or two print dialogs. Only a failure speaks: 'Could not build the PDF on this device. Try again.'
- **Fix:** Busy state on the trigger ('Building PDF…') and block a second start.

### G03-P22 — major — loading-state

- **Screen:** G03-S9 (Saved-quotation load banner (loading bar / could not load / saved in the Sheets system))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:528`
- **Quote:** `child: LinearProgressIndicator(),`
- **What staff experience:** Opening a saved quotation shows only a thin moving line; the whole form is on screen and editable, blank except for the customer name. Nothing is locked: anything typed while it loads is replaced when the record arrives. Save is off only because the blank form fails the checklist, not because the record is still loading.
- **Fix:** Skeleton form with inputs and Save locked until the record is in.

### G03-P23 — major — error-state

- **Screen:** G03-S9 (Saved-quotation load banner (loading bar / could not load / saved in the Sheets system))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:462`
- **Quote:** `'Could not load the saved quotation. Check the connection '`
- **What staff experience:** The failed-load banner says 'reopen it' but offers no button; the staff member must leave and find the row again. It also says 'do not save over it until it loads' while nothing locks Save: once the blank form is filled in, 'Save quotation' is live (and, per G03-P1, makes a new number rather than saving over anything). The not-found case ('The fields below start blank — check the number before saving', line 428) is the same.
- **Fix:** 'Try again' in the banner and Save locked while the record is not loaded.

### G03-P25 — major — status-clarity

- **Screen:** G03-S25 (Autosave chip ('Autosave on' / 'Autosaved 14:32'))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1073`
- **Quote:** `Icon(Icons.cloud_done_outlined, size: 14, color: cc.success),`
- **What staff experience:** The green chip with a cloud-and-tick icon reads 'Autosaved 14:32', and the popup promises 'Your draft autosaves as you type. Close anytime — continue from the list, exactly where you left off.' The draft is kept only in this browser's storage, one draft per staff name. On another computer, or after starting a second new quotation, it is not there. When the browser refuses storage the chip stays on 'Autosave on' for ever. After the first successful save autosave stops for good (`_finishAutosave`, line 187) but the chip keeps showing the old 'Autosaved HH:mm' (it is tied to how the page was opened, line 159), so later edits look protected and are not.
- **Fix:** Truthful wording and icon ('Draft kept on this computer'), a warning state when the draft cannot be stored, and after a save replace the chip with the saved state ('Saved as MFLY-…' / 'Unsaved changes').

### G03-P27 — major — responsive

- **Screen:** G03-S3 (New quotation — what are you quoting?)
- **Where:** `lib/features/admin/quotation/quotation_new_flow.dart:200`
- **Quote:** `childAspectRatio: cols == 1 ? 2.6 : 0.88,`
- **What staff experience:** On a phone the popup is about 262 pixels wide inside, the grid goes to one column and each service card is forced to about 100 pixels high; the icon, name and step count alone need about 100 pixels plus 32 of padding, so the description vanishes and the bottom of every card is cut. The popup title uses the 32-pixel page headline style (`AppType.h2`, line 155) and wraps over four or five lines beside the close button.
- **Fix:** Cards sized by content (a list on phone), dialog title in the dialog size, full-screen sheet below 600 pixels.

### G03-P33 — major — form-validation

- **Screen:** G03-S4 (Who is this quotation for?)
- **Where:** `lib/features/admin/quotation/quotation_new_flow.dart:418`
- **Quote:** `onPressed: _canCreate ? _create : null,`
- **What staff experience:** 'Create draft & open builder' stays grey until a customer name is typed and at least one traveller is set, but nothing says so: no required mark on 'Customer name', no message. 'WhatsApp number' says 'Quotation PDF is sent on this number.' yet may be left empty or hold any text; email is not checked. Tapping outside the popup, or the X, throws away everything typed without asking.
- **Fix:** Required markers, inline messages, a reason line by the disabled button, phone and email format checks, and a discard check on close.

### G03-P37 — major — status-clarity

- **Screen:** G03-S16 (Payments & review (last step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2565`
- **Quote:** `label: const Text('Add payment'),`
- **What staff experience:** 'Add payment' puts the payment in the list on screen and updates 'Remaining Balance (PKR)', which looks final. It is only kept when the whole quotation is saved; nothing says so. On an already saved quotation (the natural case: 'Add each payment as it arrives') it is lost on leaving (see G03-P4), and pressing 'Save quotation' to keep it issues a new quotation number while the original stays unpaid (see G03-P1). A payment with no date chosen is silently dated today (line 2452) although the button still reads 'Choose date'.
- **Fix:** Mark unsaved payments ('Not saved yet'), default the date visibly to today, and tie into the unsaved-changes check.

### G03-P40 — major — consistency

- **Screen:** G03-S5 (New quotation — <service>  /  <MFLY number> — <service> (the builder page))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1145`
- **Quote:** `backgroundColor: cc.paper,`
- **What staff experience:** The builder is pushed as its own full-screen page (lib/features/admin/quotation/admin_quotation_list.dart:261): the console sidebar and top bar disappear, there is no 'Quotations' breadcrumb, only a bare back arrow, and the four keyboard shortcuts (Ctrl+S, Ctrl+Enter, Ctrl+P, Esc) are not mentioned anywhere. It is a third navigation style after the sidebar and the tabs, drawn entirely in the older console palette with stock Material chips, dropdowns and segmented buttons.
- **Fix:** Builder inside the console frame with a breadcrumb, shared components and the new tokens; a small 'Keyboard shortcuts' hint.

### G03-P44 — major — status-clarity [added on verification]

- **Screen:** G03-S10 (Type & customer (step 1))
- **Where:** `lib/features/admin/quotation/quotation_draft_store.dart:85`
- **Quote:** `'headerExtras': {`
- **What staff experience:** Four things staff type on step 1 are never sent with 'Save quotation': 'Document title', 'Remarks', 'Agent / Agency' and 'Agent code'. The save payload has no place for them (lib/features/admin/quotation/quotation_adapter.dart:235-362; the draft store keeps them only in the browser and says they 'never reach the server', lines 21-25). The title prints on the PDF made in that sitting and the remarks on the Simple PDF; all four are blank when the quotation is reopened. The agent pair is the strangest: the checklist will not let a travel-agent (B2B) quotation be saved without it, yet it is neither stored nor printed on any PDF, and a reopened B2B quotation fails its own checklist ('To save, still needed: Agent / Agency + Agent Code (B2B).') until both are typed again. The 'Document language' choice is not kept either: a quotation saved in Urdu reopens with 'English' selected (quotation_adapter.dart:1250 passes no language), so the next 'Save PDF to Drive' stores an English PDF unless the staff member notices the picker at the bottom of the last step.
- **Fix:** UI only, no payload change: mark 'Document title' and 'Remarks' as 'Printed on this PDF only — not kept with the saved quotation', and on reopen show a clear notice listing what must be re-entered (agent details, document title, remarks, language) before any PDF is made. Whether the fields should be stored, and what the agent pair is for, are owner decisions (backend contract).

### G03-P45 — major — other [added on verification]

- **Screen:** G03-S4 (Who is this quotation for?)
- **Where:** `lib/features/admin/quotation/quotation_new_flow.dart:377`
- **Quote:** `hint: 'Anything the desk should remember about this customer…',`
- **What staff experience:** The popup's 'Notes (optional)' box (hint 'Anything the desk should remember about this customer…') and the builder's 'Remarks' box (helper 'Anything the desk should remember. Optional.', line 1485 of the builder) read as a private office memo. The text is in fact printed on the customer's quotation under 'Remarks' when the 'Simple — 1-page dense' theme is used (lib/features/admin/quotation/document/quotation_pdf_simple.dart:259), and is not printed at all on the Premium theme. A note such as 'bargains hard, do not go below 250k' can reach the customer; a note meant for the customer can silently not print.
- **Fix:** Label the field for what it does: 'Remarks for the customer (printed on the Simple PDF)'. One name in both places. The document design itself is untouched.

### G03-P47 — major — other [added on verification]

- **Screen:** G03-S15 (Price summary (step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2355`
- **Quote:** `'PKR ${p.netTotalPkr.toStringAsFixed(0)}',`
- **What staff experience:** Every amount on the price step, the review card and the payments list is printed as bare digits with no thousands separators (`toStringAsFixed(0)`, lines 2355, 2362, 2428, 2498, 2587): the 34-pixel headline reads 'PKR 1250000', a payment row 'PKR 500000'. A sales agent reading the price to a customer over the phone has to count digits, and a slip of one digit is a factor of ten. The exchange rate shows as 'ROE 77.0'.
- **Fix:** Display formatting only (the figures and the maths stay): 'PKR 1,250,000', 'SAR 16,234', '1 SAR = 77 PKR'.

### G03-P5 — minor — feedback (severity corrected: was major)

- **Screen:** G03-S6 (Quotation actions (three-dot menu in the builder's top bar))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1281`
- **Quote:** `PopupMenuItem(value: 'save', child: Text('Save quotation')),`
- **What staff experience:** The menu item always looks available. When the checks have not passed, `_save()` returns silently (`if (!_ready || _saving) return;`, line 630): the menu closes and nothing happens. Ctrl+S behaves the same. The only explanation is the standing orange line at the bottom of the page ('To save, still needed: …'), which does not react to the click.
- **Fix:** Disable the item with the reason shown ('Still needed: customer name, dates'), or jump to the first missing field.

### G03-P15 — minor — label-jargon

- **Screen:** G03-S10 (Type & customer (step 1))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1360`
- **Quote:** `label: '${t.label} (${t.code})',`
- **What staff experience:** Type chips read 'Umrah Full Package (UMR)', 'Transport+Ziyarat (TRN)'. The client-type chips are just 'B2C' and 'B2B' with no label above them (the popup spelled them out as 'Direct customer' and 'Travel agent'). The section is headed 'Header'. The review card labels traveller counts 'Pax' as '2A / 1C / 0I' (2583).
- **Fix:** Plain names without codes; 'Client type: Direct customer / Travel agent'; 'Travellers: 2 adults, 1 child'.

### G03-P16 — minor — label-jargon

- **Screen:** G03-S15 (Price summary (step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2213`
- **Quote:** `'ROE (1 SAR = PKR)'`
- **What staff experience:** 'ROE', 'GROSS TOTAL (SAR)', 'NET (SAR)', 'SAR in PKR', 'PKR items' and the discount type 'Round To Total' are finance shorthand in mixed capitals; a new sales agent cannot tell which figure the customer pays without reading the navy band.
- **Fix:** 'Exchange rate', 'Total before discount', 'Customer pays'; keep the existing one-line help under the discount box and show it for 'Round To Total' before the type is picked, not only after.

### G03-P17 — minor — label-jargon

- **Screen:** G03-S18 (Readiness check (checklist card on the last step))
- **Where:** `lib/features/admin/quotation/document/document_wiring.dart:152`
- **Quote:** `(label: 'Adults/Children/Infants pax', ok: header.totalPax > 0),`
- **What staff experience:** The checklist and the orange line under the buttons use these labels: 'To save, still needed: Adults/Children/Infants pax, At least one priced line.' One row, 'Client type B2C', is not a task at all and is always ticked for direct customers; for agents it reads 'Agent / Agency + Agent Code (B2B)'.
- **Fix:** Checklist wording as actions ('Add at least one traveller', 'Add a line with a price'); drop the always-true row. Display wording only, the five checks stay.

### G03-P24 — minor — error-state

- **Screen:** G03-S24 (Pick from masters (rate picker on every line card))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:3278`
- **Quote:** `'Masters could not load ($_mastersError). You can still type '`
- **What staff experience:** When the load fails with the general message the note reads 'Masters could not load (Could not load the rate masters. You can still type each line by hand.). You can still type each line by hand.' The sentence is doubled inside brackets.
- **Fix:** One sentence, one 'Try again' link.

### G03-P26 — minor — responsive (severity corrected: was major)

- **Screen:** G03-S15 (Price summary (step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2213`
- **Quote:** `'ROE (1 SAR = PKR)'`
- **What staff experience:** Estimate from the code, not seen on a phone. The exchange-rate row is a fixed Row: label, a 96-pixel box, and 'per quotation', with nothing flexible. Inside the page, panel and card paddings about 285 pixels remain on a 390-pixel phone and the row needs about 340, so the grey 'per quotation' caption runs over the card edge; the box itself stays usable. The discount row keeps a fixed 140-pixel box (line 2297) beside the dropdown.
- **Fix:** Stack label over input below a breakpoint; no fixed-width rows.

### G03-P28 — minor — responsive (severity corrected: was major)

- **Screen:** G03-S8 (You have an autosaved draft for <customer> … (restore banner))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1132`
- **Quote:** `child: const Text('Restore draft'),`
- **What staff experience:** Estimate from the code. The restore banner is one Row: icon, sentence, 'Discard', 'Restore draft'. On a phone the two buttons take about 210 pixels and the three-line sentence is squeezed into about 100 pixels, running to a dozen short lines above the form. Both buttons stay reachable.
- **Fix:** Text above, buttons below on narrow widths.

### G03-P29 — minor — responsive

- **Screen:** G03-S11 (Hotels (step: Hotel lines))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1674`
- **Quote:** `label: 'Extra-bed rate / night (SAR)',`
- **What staff experience:** Paired fields never stack (`_fieldRow`, line 3064, always a Row). The hotel card puts three inputs in one row ('Rate (SAR)', 'Extra beds', 'Extra-bed rate / night (SAR)'): on a phone each is about 85 pixels wide, the long label wraps to three lines and the boxes no longer line up. Label columns are fixed at 170 pixels in the read-only rows and the traveller steppers (lines 3121, 3423).
- **Fix:** Responsive form grid: two columns on desktop, one on phone.

### G03-P30 — minor — responsive

- **Screen:** G03-S7 (Step rail (numbered steps with the validity indicator))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:3473`
- **Quote:** `scrollDirection: Axis.horizontal,`
- **What staff experience:** On a phone the rail shows about two of up to seven steps and scrolls sideways with no arrow or fade to say so; it does not move to keep the open step in view after 'Next'.
- **Fix:** Compact 'Step N of M' header with a step list on phone.

### G03-P31 — minor — status-clarity

- **Screen:** G03-S7 (Step rail (numbered steps with the validity indicator))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:3586`
- **Quote:** `if (!current && incomplete && state.reason != null)`
- **What staff experience:** The amber ring and the reason ('travel dates missing') are hidden on the step that is open, so staff only learn what the step lacked after leaving it. On step 1 the orange 'To save, still needed: …' line under the buttons covers the same points; on the line steps the reasons 'duration missing', 'rate missing' and 'stay dates missing' appear nowhere while the step is open.
- **Fix:** Show the state and reason on the open step as well.

### G03-P32 — minor — status-clarity

- **Screen:** G03-S18 (Readiness check (checklist card on the last step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:3378`
- **Quote:** `child: ConsoleSelectCard(`
- **What staff experience:** The checklist rows are the same pill used a few centimetres above for the theme and language choices, where navy means 'selected' and the pill can be tapped. Here navy means 'done' and nothing can be tapped. The shared component (lib/features/admin/widgets/admin_ui.dart:902-909) adds a white tick to a done row and an empty radio circle to an unfinished one, so unfinished rows look even more like options waiting to be chosen.
- **Fix:** Checklist rows that do not share the selector's shape: a plain list with a tick or a warning icon (not an empty radio circle) and a 'Go to step' link.

### G03-P34 — minor — hierarchy

- **Screen:** G03-S3 (New quotation — what are you quoting?)
- **Where:** `lib/features/admin/quotation/quotation_new_flow.dart:225`
- **Quote:** `'Tip: click a card to continue'`
- **What staff experience:** The first popup has two ways forward that disagree: tapping a card moves on at once, while 'Continue' moves on with 'Umrah Full Package', which is pre-selected. A staff member who presses 'Continue' without choosing gets a full Umrah package builder. The third progress dot, 'Build quotation', never lights in the popup.
- **Fix:** Nothing pre-selected, 'Continue' off until a card is chosen, or cards only.

### G03-P35 — minor — form-validation

- **Screen:** G03-S10 (Type & customer (step 1))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1465`
- **Quote:** `label: 'Take-off date',`
- **What staff experience:** Dates are not checked against each other: a return date before take-off gives a negative 'Trip days'; check-out before check-in is accepted on a hotel line; any date from 2020 to 2100 can be chosen, including years in the past (line 3096).
- **Fix:** Inline 'Return must be on or after take-off' and a sensible range.

### G03-P36 — minor — status-clarity

- **Screen:** G03-S10 (Type & customer (step 1))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1479`
- **Quote:** `_kv('Valid until', '3 days from the save date'),`
- **What staff experience:** 'Valid until' is a fixed sentence, not a date, and cannot be changed here; before saving staff cannot tell the customer the actual expiry date.
- **Fix:** Show the computed date ('Valid until 6 Dec 2026') once the rule and save date are known; rule unchanged.

### G03-P38 — minor — feedback

- **Screen:** G03-S20 (Save PDF to Drive and stored-PDF actions (on the last step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2741`
- **Quote:** `'PDF: ${_saved!.pdfUrl}'`
- **What staff experience:** After saving, the stored PDF is shown as a raw Drive web address in selectable text ('PDF: https://drive.google.com/…'), and again under 'PDF saved to Drive.' It cannot be clicked.
- **Fix:** 'Open stored PDF' and 'Copy link' buttons.

### G03-P39 — minor — consistency

- **Screen:** G03-S12 (Visas (step: Visa lines))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:1796`
- **Quote:** `child: Text('Add $cat line'),`
- **What staff experience:** The visa step has three add buttons ('Add Adult line', 'Add Child line', 'Add Infant line') and the empty text 'No visa lines yet.'; the other steps have one button and differently worded empty texts ('No hotel lines yet — add the first below.', 'No transport lines yet.', 'No service lines yet.'). All empty states are a grey italic sentence.
- **Fix:** One designed empty state and one add pattern for all line steps.

### G03-P41 — minor — label-jargon

- **Screen:** G03-S1 (Quotations (tabs: QUOTATIONS / BOOKINGS & VOUCHERS / MASTERS))
- **Where:** `lib/features/admin/widgets/admin_quotation_button.dart:54`
- **Quote:** `Tab(text: 'MASTERS'),`
- **What staff experience:** The three tabs are in capitals; the first repeats the sidebar name ('QUOTATIONS' under 'Quotations') and the third, 'MASTERS', does not say it holds hotel, visa and transport rates. On a phone three fixed tabs leave about 130 pixels each and 'BOOKINGS & VOUCHERS' is cut.
- **Fix:** 'Quotations', 'Bookings and vouchers', 'Saved rates' in sentence case, scrollable on phone.

### G03-P42 — minor — other

- **Screen:** G03-S4 (Who is this quotation for?)
- **Where:** `lib/features/admin/quotation/quotation_new_flow.dart:534`
- **Quote:** `icon: const Icon(Icons.remove, size: 16),`
- **What staff experience:** The traveller plus and minus buttons in the popup are small (16-pixel icons, compact density) and have no tooltip or spoken label; the builder's own steppers are 48 pixels with 'One less' / 'One more'.
- **Fix:** One shared number stepper with 44-pixel targets and labels.

### G03-P43 — minor — consistency

- **Screen:** G03-S17 (Proforma theme and Document language (pickers on the last step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2600`
- **Quote:** `'Which proforma renders on Export PDF. Defaults to the '`
- **What staff experience:** The note names a button that does not exist ('Export PDF'; the buttons say 'Download PDF') and calls the document a 'proforma' although every other label says 'quotation' or 'PDF'. The language note is five lines long.
- **Fix:** 'Document style' with one line of help that uses the real button names.

### G03-P46 — minor — error-state [added on verification]

- **Screen:** G03-S16 (Payments & review (last step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2735`
- **Quote:** `'Saved, but the PDF could not be rendered: '`
- **What staff experience:** When the PDF cannot be built after a successful save, the warning doubles itself. The adapter's message is 'The PDF could not be rendered on this device. Tap Save PDF to Drive to try again.' (lib/features/admin/quotation/quotation_adapter.dart:1437) and the builder wraps it, so staff read: 'Saved, but the PDF could not be rendered: The PDF could not be rendered on this device. Tap Save PDF to Drive to try again.. Tap Save PDF to Drive to try again.'
- **Fix:** One sentence, with the 'Save PDF to Drive' action as a button inside the warning.

### G03-P48 — minor — status-clarity [added on verification]

- **Screen:** G03-S8 (You have an autosaved draft for <customer> … (restore banner))
- **Where:** `lib/features/admin/quotation/quotation_draft_store.dart:177`
- **Quote:** `return m == 1 ? '1 minute ago' : '$m minutes ago';`
- **What staff experience:** A draft stored between 45 and 59 seconds ago is described as 'saved 0 minutes ago' in the restore banner (and on the list's continue card): under 45 seconds reads 'just now', and the next branch prints whole minutes, which is still 0.
- **Fix:** 'just now' up to one minute, then '1 minute ago'.

### G03-P49 — minor — label-jargon [added on verification]

- **Screen:** G03-S14 (Flights / Tours / Other (step))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:2159`
- **Quote:** `_addLineButton('Add service from catalog', () {`
- **What staff experience:** The add button on the Flights / Tours / Other step reads 'Add service from catalog'. It does not open a catalogue: it adds an empty line card, exactly like 'Add hotel line' and 'Add transport / ziyarat line' on the other steps. Staff expect a list to pick from and get a blank form.
- **Fix:** 'Add service line', the same pattern as the other steps; the picker stays inside the card.

### G03-P50 — minor — other [added on verification]

- **Screen:** G03-S10 (Type & customer (step 1))
- **Where:** `lib/features/admin/quotation/admin_quotation_builder.dart:3147`
- **Quote:** `tooltip: 'One more',`
- **What staff experience:** Traveller counts can only be changed one at a time with the minus and plus buttons, in the popup (lib/features/admin/quotation/quotation_new_flow.dart:533-545) and on step 1; the number between them is plain text, not a box. A group of 45 pilgrims is 43 taps on plus, and there is no upper limit or way to type the figure.
- **Fix:** A number stepper whose value can also be typed.


## Business-logic flags (not UX fixes)

Each looks like a bug but may be an intended rule. None should be changed by the redesign without the owner's decision.

1. **`lib/features/admin/quotation/admin_quotation_builder.dart:641`** Save passes a quotation number to the adapter only on the retry path (`retryQuotationNo: retryNo`); `_save()` from the button, the menu and Ctrl+S sends none, `QuotationDraft.toJson()` carries no number (lib/features/admin/quotation/quotation_adapter.dart:236), and the server issues a new number whenever `quotationNo` is absent (functions/quotation-native.js:1084).
   - *Why it looks odd:* Editing and saving a reopened quotation, or pressing Save twice, creates a new MFLY number each time instead of updating. This may be intended (each save is a new frozen version) or a bug: the on-screen warnings talk about 'replacing' and 'saving over' the saved quotation, and the server has an UPDATE path that this screen never reaches. Numbering is a hard constraint, so the owner must decide.
2. **`lib/features/admin/quotation/admin_quotation_builder.dart:606`** `_draft()` does not pass `status`, so the payload always carries the default 'Draft' (lib/features/admin/quotation/quotation_adapter.dart:199), and `preparedBy` is always the signed-in staff member (line 620).
   - *Why it looks odd:* A reopened Confirmed or Paid quotation is sent as Draft and re-attributed to whoever pressed Save. Harmless if every save is a new quotation; wrong if saves are ever made to update the original.
3. **`lib/features/admin/quotation/admin_quotation_builder.dart:569`** Totals, the saved payload and the PDFs use all four line lists whatever the current type; the type only decides which steps are visible (lines 1315-1330).
   - *Why it looks odd:* After a type change, lines on hidden steps still count in the price and print. Could be deliberate (nothing is silently deleted) or an oversight.
4. **`lib/features/admin/quotation/admin_quotation_builder.dart:1742`** A picked master fills the ADULT rate for the quotation's client type (`_masterRate`, line 564) on every line, including visa lines created as 'Child' or 'Infant'; the child and infant rate columns and the child/infant rule on the master row are not used. Rates already picked do not change when the client type is switched between B2C and B2B.
   - *Why it looks odd:* Looks like under-used master data, but the desk may price children by hand on purpose. Pricing math is a hard constraint: do not 'fix' in the redesign.
5. **`lib/features/admin/quotation/admin_quotation_builder.dart:2246`** The exchange rate starts at a hard-coded 77 (`QuotationPricing.defaultRoe`, lib/features/admin/quotation/admin_quotation_models.dart:530) and any staff member can change it per quotation; unreadable input keeps the old value; 0 is accepted.
   - *Why it looks odd:* A fixed default and free editing may be the agreed rule ('per quotation'), or may be waiting for a daily rate from Settings.
6. **`lib/features/admin/quotation/admin_quotation_builder.dart:2317`** A blank discount value means no discount for every type; the value typed for one type is kept when the type is changed; there is no upper limit, so the net total can go below zero (lib/features/admin/quotation/admin_quotation_models.dart:578).
   - *Why it looks odd:* Blank-means-none is a documented sheet rule (V-19 D1). The missing limit and the carried value look like gaps but touch pricing math.
7. **`lib/features/admin/quotation/admin_quotation_builder.dart:1479`** 'Valid until' is shown as the fixed text '3 days from the save date'; the builder never sets `validUntil` on the header.
   - *Why it looks odd:* The 3-day validity is presumably applied elsewhere (server or PDF). Staff cannot change it per customer; may be policy.
8. **`lib/features/admin/quotation/admin_quotation_builder.dart:902`** Preview, print and download build the PDF from whatever is on screen at any time: before the first save (no number; file named 'quotation-<customer>'), with the checklist failing, and with unsaved edits on a saved quotation. Ctrl+P does the same from any step.
   - *Why it looks odd:* Lets staff hand a customer an unnumbered or unsaved price. May be wanted for quick drafts; the voucher preview carries a 'PREVIEW — NOT ISSUED' band but nothing here shows the quotation PDF does.
9. **`lib/features/admin/quotation/admin_quotation_builder.dart:2821`** The status dropdown lists all nine statuses and sends whichever is chosen (`quotationStatus`); the screen applies no order (Draft straight to Paid Closed, Cancelled back to Confirmed, Expired by hand).
   - *Why it looks odd:* Transition rules may live on the server, or free movement may be intended. 'Confirmed', 'Partially Paid' and 'Fully Paid' create a booking number (functions/quotation-native.js:486); 'Cancelled' and 'Expired' mark an existing booking.
10. **`lib/features/admin/quotation/admin_quotation_builder.dart:2443`** Payments are typed into the quotation itself (date, one of 'Bank transfer' / 'Cash at office' / 'Other', reference, PKR amount, recorded by the signed-in name) and saved inside the quotation payload; they can be removed with one click; 'Remaining Balance (PKR)' can go negative.
   - *Why it looks odd:* This is a second place to record money beside the finance vouchers and receipts. It mirrors the old Sheets form, but may conflict with the voucher money rules.
11. **`lib/features/admin/quotation/quotation_draft_store.dart:68`** The autosave slot is keyed by the staff member's display name in lower case, one slot per name, in this browser only; an edit of a saved quotation is never autosaved (lines 11-14).
   - *Why it looks odd:* Two staff with the same display name on a shared computer share a draft; a renamed user loses theirs. Single slot and new-only are documented design choices.
12. **`lib/features/admin/quotation/admin_quotation_builder.dart:819`** The builder never shows the 'Print language' dialog used elsewhere. Its 'Document language' picker on the last step is the language gate (default English), and each render stores the choice for other screens (`PrintLanguagePreference.remember`).
   - *Why it looks odd:* Deliberate ('one language truth', pinned by test/quotation_console_phase1_test.dart:613), but it means a PDF printed with Ctrl+P from step 1 never passes a visible language question. The pre-print language gate is a hard constraint: keep this exact behaviour unless the owner says otherwise.
13. **`lib/features/admin/quotation/quotation_adapter.dart:235`** [added on verification] `QuotationDraft.toJson()` (the body of quotationSave) carries no `remarks`, `documentTitle`, `agentOrAgency`, `agentCode`, `validUntil` or language. The builder collects all of them, and requires the agent pair before a B2B quotation can be saved (lib/features/admin/quotation/document/document_wiring.dart:165-172). Only the locally built PDF sees the title (both themes) and the remarks (Simple theme); the agent pair is not printed by any PDF file either (no use in lib/features/admin/quotation/document/quotation_pdf_*.dart). The server reads `quotation.agent` for B2B and, finding none, records the customer name as the agent name (functions/quotation-native.js:795).
   - *Why it looks odd:* Looks like fields that were never wired to the payload, but the payload is a backend contract and must not change in the redesign. Owner decision: store them (contract change, out of scope) or tell staff plainly they are PDF-only.
14. **`lib/features/admin/quotation/quotation_adapter.dart:1250`** [added on verification] Reopening a saved quotation rebuilds the draft without a language (`QuotationDraft.fromJson(payload, quotationNo:, theme:, preparedByFallback:)`), so 'Document language' always comes back as English; the theme does come back (builder line 438).
   - *Why it looks odd:* Touches the Urdu/English language gate (hard constraint). A quotation issued in Urdu is silently re-stored in English by the next 'Save PDF to Drive' unless staff re-pick Urdu. May be accepted ('this overrides it for this quotation only'), but nothing on screen says the choice is not kept.
15. **`lib/features/admin/quotation/document/quotation_pdf_simple.dart:259`** [added on verification] 'Remarks' is printed on the Simple theme's customer block and not printed at all on the Premium theme, while the two input boxes describe it as something 'the desk should remember'.
   - *Why it looks odd:* Either the Premium design drops a customer-facing field on purpose, or the field is meant as an internal memo and the Simple design leaks it. Document designs are a hard constraint: only the UI label can change without the owner's decision.
16. **`functions/quotation-native.js:486`** [added on verification] The server creates a booking for 'Confirmed', 'Partially Paid' and 'Fully Paid'. The builder's status list offers 'Paid Closed' (lib/features/admin/quotation/admin_quotation_models.dart:72), which is not in the server's list (the workbook word is 'Closed'), so it creates no booking; the Dart model calls all four the 'confirmed family' (line 80) and the on-screen note says only 'A confirmed status creates the booking'.
   - *Why it looks odd:* Documented on the server as reproducing the live sheet exactly. The mismatch between the note, the Dart list and the server rule is for the owner to settle; the redesign must not change it.

## Must-keep behaviours found here

Restyle, never remove. Test references are in brackets; a changed label or key breaks that test.

- Autosave of new-quotation drafts: 4-second tick that writes only when the draft changed — `lib/features/admin/quotation/admin_quotation_builder.dart:161`
- Autosave: one last write when the builder closes unsaved — `lib/features/admin/quotation/admin_quotation_builder.dart:352`
- Autosave: the slot is cleared the moment a save succeeds — `lib/features/admin/quotation/admin_quotation_builder.dart:187`
- Autosave store: one browser-storage slot per staff name; payload is exactly the save JSON plus local-only extras (pinned by test/quotation_phase2_test.dart:172-218) — `lib/features/admin/quotation/quotation_draft_store.dart:60`
- Autosave age wording 'just now' / 'N minutes ago' (pinned by test/quotation_phase2_test.dart:218) — `lib/features/admin/quotation/quotation_draft_store.dart:172`
- Restore offer for an autosaved draft: 'Restore draft' applies it and returns to the saved step; never applied silently (pinned by test/quotation_phase2_test.dart:579-593) — `lib/features/admin/quotation/admin_quotation_builder.dart:1090`
- Autosave chip 'Autosave on' / 'Autosaved HH:mm' (test/quotation_phase2_test.dart:573 looks for 'Autosaved') — `lib/features/admin/quotation/admin_quotation_builder.dart:1054`
- Popup-guided creation: service popup, then customer popup, then the builder opens prefilled; cancelling opens nothing — `lib/features/admin/quotation/quotation_new_flow.dart:28`
- Popup texts pinned by test/quotation_phase2_test.dart:396-410: 'New quotation — what are you quoting?', 'Who is this quotation for?', '7 steps', '4-step builder · number issued on save', 'Create draft & open builder', field label 'Customer name' — `lib/features/admin/quotation/quotation_new_flow.dart:153`
- Step counts on the cards are computed from the real builder (3 + visible blocks), never typed in (pinned by test/quotation_phase2_test.dart:360) — `lib/features/admin/quotation/quotation_new_flow.dart:67`
- Validity indicator: step rail with valid / incomplete (reason) / todo per step — `lib/features/admin/quotation/admin_quotation_builder.dart:3445`
- Validity rules and reason texts ('customer name missing', 'travellers missing', 'travel dates missing', 'agent details missing', 'stay dates missing', 'rate missing', 'duration missing', 'no priced lines yet'), display only (pinned by test/quotation_phase2_test.dart:242-358) — `lib/features/admin/quotation/quotation_step_validity.dart:42`
- Save gate: Save is on only when all five readiness checks pass; shortcuts obey the same gate (pinned by test/phase1_wizard_test.dart:459-510 and test/quotation_phase2_test.dart:598) — `lib/features/admin/quotation/admin_quotation_builder.dart:630`
- 'To save, still needed: …' line shown under the buttons on every step — `lib/features/admin/quotation/admin_quotation_builder.dart:3821`
- Numbering: the number is issued by the server on save and only read back here; the builder never makes one — `lib/features/admin/quotation/admin_quotation_builder.dart:652`
- Same-number retry after an 'upsert_failed' save: button 'Retry save with the SAME number' (error code and label pinned by test/phase1_wizard_test.dart:591-620) — `lib/features/admin/quotation/admin_quotation_builder.dart:2707`
- Staged save labels 'Saving quotation…', 'Rendering PDF…', 'Storing in Drive…' with elapsed seconds (pinned by test/quotation_console_phase1_test.dart:658-690) — `lib/features/admin/quotation/admin_quotation_builder.dart:202`
- Save result texts 'Saved. Quotation number: MFLY-…' and 'Not saved. …' (pinned by test/phase1_wizard_test.dart:567, 587) — `lib/features/admin/quotation/admin_quotation_builder.dart:2726`
- A PDF failure after a landed save is a warning on a saved quotation, never a failed save — `lib/features/admin/quotation/admin_quotation_builder.dart:2733`
- 'Document' menu with Preview PDF, Print PDF, Download PDF, Save PDF to Drive, Preview voucher, Print voucher, plus visible 'Preview PDF' and 'Save quotation' (pinned by test/quotation_console_phase1_test.dart:559-580) — `lib/features/admin/quotation/admin_quotation_builder.dart:3692`
- PDF build failure message 'Could not build the PDF on this device. Try again.' with no raw error (pinned by test/quotation_console_phase1_test.dart:632-652) — `lib/features/admin/quotation/admin_quotation_builder.dart:911`
- Urdu/English: the last-step 'Document language' picker ('English' / 'Urdu — اردو') is the one language for preview, print, download and stored PDF; the builder shows no separate 'Print language' dialog (pinned by test/quotation_console_phase1_test.dart:584-613) — `lib/features/admin/quotation/admin_quotation_builder.dart:2632`
- The chosen language is remembered for other screens' print-language dialogs — `lib/features/admin/quotation/admin_quotation_builder.dart:819`
- PDF theme selection per quotation: 'Premium — 4-page magazine' / 'Simple — 1-page dense' — `lib/features/admin/quotation/admin_quotation_builder.dart:2604`
- Voucher preview is price-free and carries no number (renders with the 'PREVIEW — NOT ISSUED' band) — `lib/features/admin/quotation/admin_quotation_builder.dart:877`
- Reopening a saved quotation loads every field; honest banners for not found, failed load and Sheets-only records (pinned by test/phase1_wizard_test.dart:625-758) — `lib/features/admin/quotation/admin_quotation_builder.dart:415`
- Rate masters load in parallel and a failure never blocks typing a line by hand (pinned by test/quotation_console_phase1_test.dart:456-483) — `lib/features/admin/quotation/admin_quotation_builder.dart:376`
- Sample rates are labelled as samples wherever they can be picked — `lib/features/admin/quotation/admin_quotation_builder.dart:3250`
- Stable field keys per line ('visa-<n>-type', '-pax', '-rate', 'hotel-<n>-…', 'trn-<n>-…', 'svc-<n>-…') and ValueKey('discount-value'): tests find fields by these keys (test/phase1_wizard_test.dart:253-270) — `lib/features/admin/quotation/admin_quotation_builder.dart:1748`
- Step titles and button labels tests tap: 'Visas', 'Hotels', 'Price summary', 'Payments & review', 'Add Adult line', 'Save quotation' — `lib/features/admin/quotation/admin_quotation_builder.dart:1308`
- Keyboard shortcuts Ctrl+S save, Ctrl+Enter next or save, Ctrl+P print, Esc back (pinned by test/quotation_phase2_test.dart:598-630) — `lib/features/admin/quotation/admin_quotation_builder.dart:1163`
- Pricing on screen comes from the same functions as the PDF and the saved totals (`liveQuotationPricing`); blank discount means no discount — `lib/features/admin/quotation/admin_quotation_builder.dart:569`
- On every successful save the list is told at once so its row updates without a reload — `lib/features/admin/quotation/admin_quotation_builder.dart:658`
- Stored-PDF actions panel (Preview, Print, Download, WhatsApp, Copy link, Email) shown once the quotation has a number — `lib/features/admin/quotation/admin_quotation_builder.dart:2795`
- Golden images that pin today's look and will need re-approval after a restyle: goldens/redesign-quotation-builder.png, redesign-quotation-review.png, redesign-quotation-button.png (test/admin_redesign_golden_test.dart:218-269) and goldens/phase1-builder-step7.png (test/phase1_goldens_test.dart:175-212) — `lib/features/admin/quotation/admin_quotation_builder.dart:67`
- Three-tab module entry: one widget, one shared adapter for list, bookings/vouchers and masters — `lib/features/admin/widgets/admin_quotation_button.dart:30`
- Autosave keeps the fields the save payload does not carry (remarks, agent / agency, agent code, document title) plus theme and language in a browser-only envelope, so 'Restore draft' and 'Continue building' bring them back (pinned by test/quotation_phase2_test.dart:138-192) [added on verification] — `lib/features/admin/quotation/quotation_draft_store.dart:85`
- Reopening a saved quotation restores its PDF theme and its stored-PDF pointer, so the stored-PDF actions work before any new save [added on verification] — `lib/features/admin/quotation/admin_quotation_builder.dart:436`
- Action bar buttons sit in a Wrap inside Expanded (not Row + Spacer): this is what keeps tool/build/check_toolbars.mjs green [added on verification] — `lib/features/admin/quotation/admin_quotation_builder.dart:3681`
- Line cards rebuild their text boxes with fresh keys whenever a draft is applied (restore, reopen, duplicate), so loaded values always show [added on verification] — `lib/features/admin/quotation/admin_quotation_builder.dart:507`
- A failed rates load for one kind leaves the other kinds' pickers working; the first error is shown once per line step [added on verification] — `lib/features/admin/quotation/admin_quotation_builder.dart:381`

## Backend contract touched

The builder never calls the gateway directly; it calls the adapter (`quotation_adapter.dart`), which posts to `POST /admin/gateway`. None of this may change.

| Kind | Name | Where |
|---|---|---|
| gateway | quotationSave (POST /admin/gateway; payload {quotation, theme, quotationNo only on retry}) via adapter.saveQuotation | `lib/features/admin/quotation/admin_quotation_builder.dart:639` |
| gateway | quotationSave — adapter side: `_transport.call('quotationSave', params)` | `lib/features/admin/quotation/quotation_adapter.dart:1454` |
| gateway | quotationPdfStore (PDF rendered in the browser, stored in Drive) — after every save and from 'Save PDF to Drive' via adapter.savePdfToDrive | `lib/features/admin/quotation/admin_quotation_builder.dart:746` |
| gateway | quotationPdfStore — adapter side: {quotationNo, theme, pdfBase64, fileName} | `lib/features/admin/quotation/quotation_adapter.dart:1530` |
| gateway | quotationStatus ({quotationNo, status}; a confirmed status returns bookingNo) via adapter.changeStatus | `lib/features/admin/quotation/admin_quotation_builder.dart:699` |
| gateway | quotationStatus — adapter side | `lib/features/admin/quotation/quotation_adapter.dart:1630` |
| gateway | quotationMasters ({kind}: hotel, visa, transport + ziyarat, service) via adapter.getMasters, four kinds in parallel | `lib/features/admin/quotation/admin_quotation_builder.dart:395` |
| gateway | quotationMasters — adapter side | `lib/features/admin/quotation/quotation_adapter.dart:819` |
| firestore-read | quotations/{number} (reopen an existing quotation) via adapter.getQuotation | `lib/features/admin/quotation/admin_quotation_builder.dart:422` |
| firestore-read | quotations/{number} — adapter side | `lib/features/admin/quotation/quotation_adapter.dart:983` |
| firestore-read | gatewayJobs/{id} (error code and issuedNumber re-read after a failed gateway job) | `lib/features/admin/quotation/quotation_adapter.dart:659` |
| firestore-read | settings/docs (document settings: terms, included, excluded) via mfDocSettings(), cached 60 seconds, for local PDF builds (lib/core/utils/export/pdf_branding.dart:291) | `lib/features/admin/quotation/admin_quotation_builder.dart:820` |
| other | Browser localStorage key 'mf.quotation.autosave.<staff name>' (autosaved draft; never sent to the server) | `lib/features/admin/quotation/quotation_draft_store.dart:69` |
| other | Local PDF build and hand-off to the browser: renderQuotationPdf / renderVoucherPdf, then deliverPdf (download), previewPdf (new tab), printPdf (print dialog) | `lib/features/admin/quotation/admin_quotation_builder.dart:854` |
| other | PDF font assets loaded from the app bundle: assets/pdf/<name> | `lib/features/admin/quotation/admin_quotation_builder.dart:792` |
| other | PrintLanguagePreference.remember (in-memory, this browser session only): the builder's language choice pre-selects the 'Print language' dialog on other screens (lib/core/utils/export/print_language.dart:29-33) [added on verification] | `lib/features/admin/quotation/admin_quotation_builder.dart:2649` |
| gateway | quotationSave payload keys, for the record: typeCode, clientType, customer{name, contact, whatsapp, email, nationality, city}, trip{adults, children, infants, takeOff, return, preparedBy}, lines{hotels, visas, transport, services}, pricing{roe, discountType, discountValue, discBlank, grossTotalSar, grossTotalPkr, netTotalSar, netTotalPkr}, payments[], status. No quotation.agent, remarks, documentTitle or validUntil is sent [added on verification] | `lib/features/admin/quotation/quotation_adapter.dart:235` |

Not called from these files: `quotationVoucher` and `quotationBookings` (Bookings & vouchers tab), the quotation list query, any direct Firestore write. The two popups and the step rail make no calls at all.


## Design-system usage

Numbers from grep over the five assigned files only. Columns: builder / new flow / step validity / draft store / quotation button.

```
cd /home/user/Mavensflymainwebsitenew
F="lib/features/admin/quotation/admin_quotation_builder.dart lib/features/admin/quotation/quotation_new_flow.dart \
   lib/features/admin/quotation/quotation_step_validity.dart lib/features/admin/quotation/quotation_draft_store.dart \
   lib/features/admin/widgets/admin_quotation_button.dart"
for p in 'Color\(0x' 'Colors\.[a-z]+' '\bcc\.[a-zA-Z0-9]+' 'AdminColors\.' 'Admin(Spacing|Radius|Shadow)\.' \
         'AppSpace\.' 'AppRadius\.' 'AppShadows\.' 'fontSize:' 'TextStyle\(' 'AppType\.' 'GoogleFonts\.' \
         'ElevatedButton' 'FilledButton(\.icon)?\(' 'OutlinedButton(\.icon)?\(' 'TextButton(\.icon)?\(' \
         '\bIconButton\(' 'PopupMenuButton<' '\bSnackBar\(' 'AlertDialog' '\bDialog\(' 'showDialog' 'showDatePicker' \
         'CircularProgressIndicator' 'LinearProgressIndicator' '[Ss]keleton' 'ConsoleSelectCard\(' 'ChoiceChip\(' \
         'SegmentedButton<' 'DropdownButton(FormField)?<' '\b(TextFormField|TextField)\(' '\bCard\(' 'tooltip:' \
         'width: [0-9]{2,}' 'BorderRadius\.circular\([0-9]'; do
  printf "%-40s" "$p"; for f in $F; do printf "%5s" "$(grep -oE "$p" $f | wc -l)"; done; echo
done
```

| Pattern | Builder | New flow | Validity | Draft store | Button | Total |
|---|---|---|---|---|---|---|
| raw `Color(0x…)` | 1 | 0 | 0 | 0 | 0 | 1 |
| `Colors.<name>` (all are `Colors.white`) | 6 | 3 | 0 | 0 | 3 | 12 |
| `cc.<name>` (older console palette) | 111 | 41 | 0 | 0 | 7 | 159 |
| `AdminColors.*` | 0 | 0 | 0 | 0 | 0 | 0 |
| `AdminSpacing.` / `AdminRadius.` / `AdminShadow.` | 0 | 0 | 0 | 0 | 0 | 0 |
| `AppSpace.` | 27 | 28 | 0 | 0 | 0 | 55 |
| `AppRadius.` | 22 | 10 | 0 | 0 | 0 | 32 |
| `AppShadows.` | 3 | 0 | 0 | 0 | 0 | 3 |
| `fontSize:` literals | 10 | 1 | 0 | 0 | 1 | 12 |
| `TextStyle(` | 0 | 0 | 0 | 0 | 0 | 0 |
| `AppType.*` | 53 | 20 | 0 | 0 | 1 | 74 |
| `GoogleFonts.*` | 0 | 0 | 0 | 0 | 0 | 0 |
| `ElevatedButton` | 0 | 0 | 0 | 0 | 0 | 0 |
| `FilledButton` | 3 | 2 | 0 | 0 | 1 | 6 |
| `OutlinedButton` | 8 | 2 | 0 | 0 | 0 | 10 |
| `TextButton` | 2 | 2 | 0 | 0 | 0 | 4 |
| `IconButton` | 7 | 3 | 0 | 0 | 0 | 10 |
| `IconButton` with no tooltip | 0 | 2 | 0 | 0 | 0 | 2 |
| `PopupMenuButton` | 2 | 0 | 0 | 0 | 0 | 2 |
| `SnackBar` | 5 | 0 | 0 | 0 | 0 | 5 |
| `AlertDialog` | 0 | 0 | 0 | 0 | 0 | 0 |
| `Dialog(` / `showDialog` | 0 | 1 / 1 | 0 | 0 | 0 | 1 / 1 |
| `showDatePicker` | 1 | 1 | 0 | 0 | 0 | 2 |
| `CircularProgressIndicator` | 0 | 0 | 0 | 0 | 0 | 0 |
| `LinearProgressIndicator` | 3 | 0 | 0 | 0 | 0 | 3 |
| skeleton widgets | 0 | 0 | 0 | 0 | 0 | 0 |
| `ConsoleSelectCard` (shared) | 3 | 0 | 0 | 0 | 0 | 3 |
| stock `ChoiceChip` / `SegmentedButton` | 1 / 0 | 0 / 1 | 0 | 0 | 0 | 1 / 1 |
| `DropdownButton` + `DropdownButtonFormField` | 3 | 0 | 0 | 0 | 0 | 3 |
| `TextFormField` / `TextField` | 6 | 1 | 0 | 0 | 0 | 7 |
| `Card(` | 7 | 0 | 0 | 0 | 0 | 7 |
| `tooltip:` | 9 | 1 | 0 | 0 | 0 | 10 |
| fixed `width: NN` | 11 | 3 | 0 | 0 | 0 | 14 |
| literal `BorderRadius.circular(N)` | 7 | 0 | 0 | 0 | 2 | 9 |

Reading the numbers:
- **One system, the old one.** 159 `cc.` uses and 74 `AppType.` uses against zero new tokens. The task brief lists `quotation/*.dart` among the newer "Mavens Live" files; these five are not: they import `core/design/console_palette.dart`, `tokens.dart`, `typography.dart` and `widgets/admin_ui.dart` only.
- **Palette spread** (`grep -oh '\bcc\.[a-zA-Z0-9]*' $F | sort | uniq -c`): textPrimary 32, line 26, success 15, textTertiary 14, ink800 13, warning 12, ink500 11, textSecondary 10, surface 8, error 6, mist 4, ink50 4, ink700 2, paper 1, ink100 1.
- **The one raw colour:** `Color(0x14004577)` for the action bar's upward shadow (`admin_quotation_builder.dart:3664`).
- **Font sizes forced by hand** (12 places) on top of `AppType`: 11, 11.5, 12.5, 13, 10.5, 34 and others, so there are more text sizes on screen than the type scale defines. The popup title uses the 32px page headline.
- **Buttons:** only stock Material buttons with default styling (plus one private navy style in the unused button). No shared primary / secondary button component.
- **Icon buttons without a tooltip:** the two traveller steppers in the popup (`quotation_new_flow.dart:533`, `541`). The builder's seven all have one.
- **Snackbars:** five, all the same two failure sentences for local PDF building. No success toast anywhere.
- **Dialogs:** one custom `Dialog`; no `AlertDialog`, which is also why nothing destructive confirms.
- **Progress:** three linear bars (reopen load, saving, the determinate checklist bar); no spinner, no skeleton. Three PDF actions have no indicator at all.
- **Shared components used:** `ConsoleSelectCard` (theme, language, checklist rows), `QuotationPdfActions`, `dayOf()`. Everything else (field with label, date button, stepper, dropdown field, line card, banners, chip, step rail, action bar) is private to the builder file; the popup re-implements field, date field and stepper a second time with different sizes and wording.

## Redesign recommendations

Behaviour and every backend call stay exactly as they are; this is layout, wording and states.

### A. Starting a quotation (G03-S3, S4, S8)
- Keep the popup-guided start as one shared modal component: centred dialog on desktop, full-screen sheet under 600px, normal dialog title size.
- Page 1: service cards that size to their content (grid on desktop, list on phone), nothing pre-selected, one way forward.
- Page 2: the same field components and the same labels as the builder's first step, required markers, inline messages, a reason line under the disabled button, a "discard what you typed?" check on close.
- If an unfinished draft exists, ask here, before anything is overwritten: "Continue the draft for <customer>" or "Start a new one (this replaces that draft)". The restore banner inside the builder then becomes unnecessary; keep the restore behaviour itself.

### B. The builder page frame (G03-S5, S6, S7, S21, S22, S25)
- One page layout shared with any other long form in the console: breadcrumb "Quotations › New quotation" (or the number), a header row with title, status badge, saved state, the single **Save quotation** primary, and one **Documents** menu.
- Steps: a left-hand list on desktop and a "Step 2 of 7 · Hotels" control on phone that opens the list. Same three validity states and the same reasons, shown on the open step too.
- Sticky bottom bar: "Back" left, "Next" right; the "To save, still needed" line stays and each item links to its step.
- Save feedback in the header on every step (progress stages with seconds, success with the number, failure with the message and the same-number retry) plus a toast. Nothing about how save works changes.
- "Unsaved changes" check on back, breadcrumb, browser back and Esc. Autosave indicator worded truthfully ("Draft kept on this computer · 14:32"), with a warning state when storage is refused.
- A small "Keyboard shortcuts" hint; shortcuts unchanged.

### C. The four line steps share one pattern (G03-S11, S12, S13, S14, S24)
- One **line-item card**: collapsed row (name, dates or route, line total), expands to edit; remove with an Undo toast; duplicate line as a possible later addition.
- One **saved-rate picker**: searchable, shows the rate in each option, visibly fills the fields, says "Filled from saved rates". Sample data and failed loads in one plain warning with "Try again". Same `quotationMasters` call.
- One **form grid**: two columns on desktop, one on phone; shared text, number (thousands separators, inline "Enter a number"), date and select fields.
- One designed empty state with the add button inside it; one add button per step (visa group chosen inside the card).

### D. Type & customer (G03-S10)
- Service shown as a summary with "Change" (asks first when lines exist) instead of eight chips with codes.
- "Client type": Direct customer / Travel agent, labelled.
- Customer, travellers, dates in grouped sections with required markers and inline checks (date order, phone and email shape). "Valid until" as a date once known.
- Traveller counts as steppers whose number can also be typed (G03-P50).
- Say plainly which fields are printed on the PDF only and not kept with the saved quotation (document title, remarks, agent details), and name "Remarks" for what it is: text printed for the customer on the Simple PDF (G03-P44, P45). No payload change.

### E. Price summary (G03-S15)
- One summary card: only the subtotals this quotation has, then "Total before discount", exchange rate, discount, and the navy "Customer pays" band. Same figures, same maths, thousands separators everywhere an amount is shown (G03-P47).
- Discount control whose box always shows the applied value; clears on type change; inline message when it exceeds the total.
- Every row stacks label over value below the phone breakpoint.

### F. Payments & review (G03-S16, S17, S18, S19, S20)
- Three cards, in this order: **Review** (summary in plain words and a "Before you can save" checklist with tick / warning icons and links to the step), **Documents** (document style, document language, one row per document with its stored state and Preview / Print / Download / Store in Drive / share; "Open stored PDF" instead of a raw address), **Payments** (table of payments, add-payment form, unsaved payments marked, remove with confirm).
- Status moves to the header beside the badge; Confirmed and Cancelled open a confirm dialog that states the consequence. Same `quotationStatus` call.
- The one-language rule and the Premium / Simple choice stay exactly; only their presentation changes (labelled radio cards).

### G. Loading, error and empty states (G03-S9 and all steps)
- Reopening a saved quotation: skeleton form, inputs and Save locked until the record arrives; error state with "Try again"; Sheets-only records as a read-only notice with Save locked unless the owner decides otherwise. After the load, a notice listing what did not come back and must be re-entered before a PDF is made (agent details, document title, remarks, document language).
- Local PDF actions: busy state on the trigger and no second start.
- Shared components this group needs from the design system: page header with primary action, stepper (rail and compact), form field set (text, number, date, select, stepper, radio cards), line-item card, searchable picker, summary card, checklist, banner (info / warning / error with action), toast, confirm dialog, modal / sheet, menu, skeleton, empty state, status badge.

### H. Decisions the owner must make before this group is designed
1. Does saving an already numbered quotation update it, or make a new number (G03-P1, flag 1)? The button label and the whole "Open / Edit" flow depend on the answer.
2. May a quotation PDF be printed or downloaded before it is saved and numbered (flag 8)?
3. Should the type be changeable after lines exist, and what happens to hidden lines (flag 3)?
4. Are payments typed here meant to stay beside the finance vouchers (flag 10)?
5. Should document title, remarks, agent details and the document language be kept with the saved quotation (flags 13, 14)? That is a payload change, outside the redesign; until then the screen must say they are not kept.
6. Is "Remarks" a note for the customer or for the office (flag 15)? Today it prints on the Simple PDF only.
7. Which statuses should warn "this creates a booking" (flags 9, 16)?

## Refuted on verification

None. Every one of the 43 original problems was opened at its cited line and the code says what was claimed; none is handled by a shared wrapper, a parent or a confirm one call up (the file has no `PopScope`, no `AlertDialog` and no second save path). Fifteen were corrected instead: three severities (G03-P5, P26, P28: major to minor) and twelve descriptions or fixes (G03-P2, P3, P4, P8, P14, P16, P22, P23, P25, P31, P32, P37). G03-P9 was re-checked against the Flutter SDK source and stands.
