# G12 Leads, CRM and marketing pages — audit

Verified 2026-12-03 by an independent re-read: 0 refuted, 12 corrected, 2 screens added, 15 problems added.

Data file: `docs/admin-redesign/audit/G12-leads-marketing.json` (validator: `OK — 30 screens, 60 problems, 0 refuted`).

## Summary for synthesis

- **What these screens are for.** *Leads & CRM* (sidebar, gate `crm.view`) is where every department works its inquiries and booking leads all day: KPI strip, filters, a sortable table, bulk assign/status/delete for Super Admin and Accounts, manual entry, CSV import, Excel/PDF export. A large **Lead detail** dialog handles status, department, assignee, follow-up, payment/docs flags, deal value, notes, *Convert to booking* and *Create invoice*. *Marketing Pages* (gate `marketing.view`, writes `marketing.manage`) is the CMS for `/promo/<slug>` ad landing pages: a card list with Publish/Pause/Duplicate/Archive, plus a ~60-field **campaign editor** that holds the **Campaign routing** panel (which suppliers quote, which team works the leads) and the **form-questions** panel.
- **Count.** 30 screens: 2 sections, 15 dialogs, 3 panels, 1 menu, 1 banner, 8 widgets. `marketing_perf.dart` has no UI. It is the pure-Dart money arithmetic that CRM Insights uses.
- **Problems.** 60 in total: 3 blockers, 29 major, 28 minor. There are also 18 business-logic flags.
- **The 5 worst:**
  1. **G12-P1 (blocker):** the Marketing empty state is driven by the *filtered* list. Choosing the 'paused' or 'archived' chip with no matches shows "No campaigns yet" and 'Create Saudi Promo campaign'. That button merge-writes the seed over the live `saudi-promo-tickets` page with no confirmation. It sets status published, resets views/leads counters to 0, clears the visibility dates (flag 18) and resets supplier routing to unconfigured.
  2. **G12-P2 / P20 (blockers):** in Lead detail, Dept, Assign, Payment and Docs writes are fire-and-forget (not awaited, not caught), and the dialog closes at once; the inline 'Save' on Requirements, Deal value and Final result has no try/catch and no message. A refused or failed write is silent. G12-P3: the status change also closes before the write lands, so its error snackbar is lost with the dialog.
  3. **G12-P4 (major):** Publish is hidden on a published campaign. After editing a live page the save message says "Publish from the card when ready", but there is no Publish button. The only route is Pause (page shows "promotion ended") and then Publish.
  4. **G12-P12 (major), responsive:** the Leads header (toolbar, six 190px KPI cards, a search box and up to six filter dropdowns) sits outside the scroll view. At 390px it is taller than the screen and the table gets no height. Marketing cards (P13) and question rows (P14) also break at phone width.
  5. **G12-P46 / P6 / P59 (major):** destructive actions without a proper warning. Deleting one booking lead also deletes its passport/CNIC scans, but only the bulk confirm says so. The campaign editor's Cancel throws away about 60 fields without asking, although a code comment claims it asks. Removing a form question that a later question depends on hides that later question on the live form.
- **Silent failures (major):** Duplicate (P18) and the Saudi seed (P19) have no error handling; the Customer documents loader spins forever on an error (P40). 'Add Lead' can be pressed twice and creates two leads (P49).
- **Also notable:** 'Assign staff' › '— Unassign —' reports 'N leads assigned to .' (P47); bulk messages print department ids such as 'visas' (P48); typing a campaign Sheet ID by hand loses focus after every character (P56); an account without booking access silently sees no booking leads (P52). Two search boxes with the same hint that search different things (P7). A "Select all in view" checkbox wired to nothing (P8). Permission keys such as `bookings.update`, `marketing.manage` and `procurement.view` in staff-facing text (P9–P11). Developer labels in the editor such as 'Slug', 'ISO date-time', 'Primary CTA', 'No-index' and 'H1' (P15). Dates typed as free text in two formats, and the booking-window dates are never validated (P16). Duplicate FAQ, terms and fare-small-print fields (P17).
- **What is already good:**
  - The bulk delete confirmation: it counts inquiries and bookings and warns that passport/CNIC scans go too (the single-lead one does not, P46).
  - `runGuarded` on most lead writes.
  - The New Lead dialog stays open on a failed save.
  - The notes box clears only after the note is saved.
  - Bulk status skips booking leads the account cannot change and counts them.
  - The Marketing save is acknowledged by the server and read back. The page and its routing are written in one batch.
  - Publish asks for confirmation and names the campaign and its dates.
  - The editor is not barrier-dismissible.
  - The routing status banner is explicit: "Vendor routing is not configured…".
  - The fare-mismatch hint warns without blocking.
  - Form-question keys are locked to keys the supplier sheet can read.
  - Leads loading uses the shared skeleton, and errors are explained with 'Try again'.
- **Design system:** all old console (`cc.*`, `AppSpace`, `AppType`, `admin_ui.dart`, `AppTable`). Zero `AdminColors` uses.
- **Hard constraints touched:**
  - The Leads PDF export goes through `exportPdf` with the house document theme (`admin_leads.dart:1038`). Do not restyle the PDF.
  - The gateway action `createVendorSheet` is called from the routing panel (`campaign_routing_panel.dart:79`). Keep its payload unchanged.
  - Booking numbering is shown, not generated, here: "This lead is already booking ${existing.number}".
  - Source-pinning tests read `admin_leads.dart` and `admin_marketing.dart` text directly: `test/*` and also `tool/rules/b2cspeed.test.mjs` and `tool/rules/campaignlead.test.mjs`. See *Must-keep*.
  - No quotation, voucher or print-language code lives in these files.

## Files covered

| File | Lines | Range read |
|---|---|---|
| lib/features/admin/admin_leads.dart | 1734 | 1-1734 |
| lib/features/admin/admin_marketing.dart | 1544 | 1-1544 |
| lib/features/admin/campaign_form_panel.dart | 431 | 1-431 |
| lib/features/admin/campaign_routing_panel.dart | 516 | 1-516 |
| lib/features/admin/marketing_perf.dart | 154 | 1-154 |

I also read these, without auditing them, to learn what the actions do:
- `admin_providers.dart:205-400` and `:680-1010`: the lead providers and repo methods.
- `widgets/admin_ui.dart`: `SectionToolbar`, `AsyncSection`, `runGuarded`, `confirmDialog`, `dialogWidth`, `StatCard` (width 190).
- `widgets/app_table.dart`: its own search box at 502-530, bulk confirm at 702-724, empty state at 936-960.
- `core/utils/export/import_preview.dart:53-130` and `exporter.dart:27-76`.
- `data/models/marketing_page.dart`: `toMap` at 196-222, `liveNow` at 135, `contentKeys` at 987.

## Screen inventory

### G12-S1 Leads & CRM
- **Where:** `admin_leads.dart:56` (class), build at `:258`.
- **Reached from:** the sidebar item 'Leads & CRM' (`admin_dashboard.dart:119`).
- **Who:** `crm.view`.
  - Toolbar buttons are gated on `crm.import`, `crm.export` and `crm.create` (`:322-350`).
  - Bulk selection is for "overseers" only, meaning the Super Admin or Accounts department (`:51-54`). (The JSON's permission line said "only for Super Admin"; corrected on verification.)
- **Purpose:** the working list of every inquiry and booking lead.
- **Primary action:** 'New Lead', a FilledButton (`:349`).
- **Data shown:**
  - Title 'Leads & CRM' with a count pill.
  - Subtitle. Overseers see 'All departments — select leads to assign them to a department or staff member.'; other staff see '<Dept> pipeline'.
  - KPI strip (S2), filters (S3), table (S4).
  - 'Load older leads' (`:416`), shown when the 250-row window is full.
- **Actions:**
  - 'Import Excel' opens S11.
  - 'Excel' and 'PDF' export the filtered list. The PDF is titled 'Leads & CRM Report' and built by `exportPdf` (`:1038`). The Excel file is `mavensfly-leads-<date>` and becomes .xlsx through `exportSheet`.
  - 'New Lead' opens S10.
  - 'Load older leads' calls `leadsWindowProvider.widen()`, which adds 250 rows.
  - A department user whose share of the window is starved is widened automatically, up to 1000 rows (`:297-304`).
- **Loading:** shared skeleton (`AsyncSection`, `:265`).
- **Empty:** the table shows 'No leads match the filters' and 'New website inquiries, bookings, Google Sheet campaign leads and manual entries all land here automatically.' (`:401-404`).
- **Error:**
  - 'Could not load the leads' plus 'A connection problem, not lost data. $e', with 'Try again'.
  - The raw `$e` is appended (admin_ui.dart AsyncSection).
- **Feedback:** export has none (P35). Other actions use snackbars.
- **Destructive:** see S9 and S17.
- **Narrow:**
  - Breaks. The header (`:309-362`) is not inside the scroll view (P12).
  - `StatCard` width is 190, so the cards stack one per row.
- **Design system:** old.

### G12-S2 Leads KPI strip
- **Where:** `admin_leads.dart:634`.
- **Data:** six KPI tiles. Each has its own colour and counts over the user's own scope:

  | Tile | Colour | Counts |
  |---|---|---|
  | "Today's leads" | default | leads created today |
  | 'New / untouched' | `cc.gold600` | status New |
  | 'Follow-ups due' | `cc.error` | open leads with a follow-up before now + 24h |
  | 'Converted' | `cc.success` | status Won |
  | 'Lost' | `cc.textTertiary` (corrected on verification: was "default") | status Lost |
  | 'Payment pending' | `cc.ink500` | payment pending |

- **Actions:** none. The tiles are not clickable.
- **Narrow:** breaks. Six fixed 190px tiles in a Wrap means six rows on a phone.
- **Problems:** 'Converted' vs 'Won' (P26). Two definitions of "due" (business flag).
- **Design system:** old.

### G12-S3 Leads filter bar and 'Select all in view' row
- **Where:** `admin_leads.dart:683` and `:766`.
- **Controls:**
  - A `ToolbarSearch` with hint 'Search name / phone / campaign…'. It is debounced 250ms and searches name, reference, phone, email, city, campaign and details.
  - Dropdown filters, each with an 'All' option. They filter in memory; no backend call.

    | Filter | Options |
    |---|---|
    | 'Status' | 'All', 'New', 'Contacted', 'Quoted', 'Won', 'Lost' |
    | 'Dept' | department names (overseers only) |
    | 'Source' | source names via `sourceLabel` |
    | 'Campaign' | campaign names (shown only when any lead has one) |
    | 'Payment' | 'All', 'pending', 'received' (raw, P24) |
    | 'Type' | 'All', 'Inquiries', 'Bookings' |

  - Select-all row (overseers only): a checkbox labelled 'Select all in view', or 'All N selected' when ticked, plus 'N selected'.
- **Problems:**
  - The select-all row writes to `_selected`, which nothing reads (P8).
  - The table renders a second search box with the same hint (P7).
- **Narrow:** risky. The Wrap gives five or more rows of controls at 390px.
- **Design system:** old.

### G12-S4 Leads table (with quick-view peek)
- **Where:** `admin_leads.dart:376`. Columns are defined at `:73-192`.
- **Visible columns:** 'Date', 'Name', 'Phone', 'Service', 'Value (PKR)', 'Status' (pill plus a red 'due' pill when overdue), 'Department', 'Assigned'.
- **Hidden columns:** 'Follow-up', 'Reference', 'Email', 'City', 'Source', 'Campaign', 'Payment', 'Type' (raw `kind.name`), 'Details'.
- **Actions:**
  - Row click opens the peek (`_leadPeek`, `:488`). It shows the name, reference, pills, Phone, Email, City, Service, Value, Assigned, Follow-up and the summary.
  - Open shows `LeadDetailDialog` (S12, `:391`).
  - Column chooser and sort come from `AppTable`.
  - Row checkboxes are for overseers only.
- **Empty:** designed (quoted under S1). While searching it says 'Nothing matches "<q>"' and '<n> rows are loaded — the search is hiding them, nothing is missing.' (app_table).
- **Narrow:** risky. The table scrolls horizontally, and the peek becomes a sheet below 1180px.
- **Design system:** old.

### G12-S5 Bulk action bar
- **Where:** `admin_leads.dart:528`. It is rendered by `AppTable` while rows are selected.
- **Actions:**
  - 'Assign department' opens S6, then calls `bulkAssignLeads(dept)`. Success message: 'N leads moved to <dept id>.' The raw dept id is shown, e.g. 'sales' (`:540`).
  - 'Assign staff' opens S7, then calls `bulkAssignLeads(staffEmail)`. Success message: 'N leads assigned to <email>.'
  - 'Set status' opens S8, then calls `bulkSetLeadStatus`. Rows without permission are skipped. Messages:
    - 'None of the selected leads can be changed by this account — booking leads need the bookings.update permission.'
    - '… N booking leads skipped — bookings.update needed.'
  - 'Delete' (destructive) uses its own confirm, S9, then `bulkDeleteLeads`.
    - Success: 'Deleted N leads with their notes and documents.'
    - Failure: 'Delete failed: $e — you are signed in as <email>; deleting leads needs the Super Admin account.' (P21)
- **Feedback:** a snackbar via `runGuarded`. Errors read 'Failed: $e' (raw).
- **Confirms destructive:** yes.
- **Design system:** old.

### G12-S6 Assign selection to department
- **Where:** a `SimpleDialog` at `admin_leads.dart:1687`.
- **Options:** department names, excluding Super Admin and HR.
- **Design system:** old.

### G12-S7 Assign selection to staff member
- **Where:** `admin_leads.dart:1705`.
- **Options:** '— Unassign —', then '<name or email> · <department>' for each enabled staff member.
- **States:** no loading or empty state. If the staff list has not loaded, only '— Unassign —' shows.
- **Design system:** old.

### G12-S8 Set status for selection
- **Where:** `admin_leads.dart:561`.
- **Options:** 'New', 'Contacted', 'Quoted', 'Won', 'Lost'.
- **Design system:** old.

### G12-S9 Delete N leads?
- **Where:** `admin_leads.dart:437`.
- **Content:**
  - Title: 'Delete N lead(s)?'
  - Count line: 'X inquiries and Y bookings'.
  - Warning: 'This is permanent — the lead, its notes thread and its history are removed and there is no undo.'
  - For bookings, in bold: 'The N booking(s) may carry customer-uploaded passport / CNIC documents. Those are deleted too.'
- **Buttons:** 'Keep them' and a red 'Delete N'.
- **Gaps:** no busy state while deleting.
- **Design system:** old.

### G12-S10 New Lead
- **Where:** `admin_leads.dart:833`. Width `dialogWidth(500)`.
- **Fields:**
  - 'Customer name *', 'Phone / WhatsApp *', 'Email', 'City'.
  - 'Required service (Umrah 15-day, Turkey visa…)'.
  - 'Department': excludes Super Admin and HR. It defaults to 'sales' for overseers, otherwise the user's own department.
  - 'Source': 'Manual', 'Meta ads', 'Campaign form', 'Referral', 'Walk-in', 'Phone call'.
  - 'Campaign name (if from ads)'.
  - 'Notes / requirement details'.
- **Validation:** on submit only, by snackbar:
  - "Enter the customer's name before adding the lead."
  - 'Enter a real phone number — at least 7 digits.'
- **Primary:** 'Add Lead'. It calls `createManualLead` through `runGuarded`. Success message: '<name> added to the CRM.' The dialog stays open on failure.
- **Narrow:** risky. The form uses two-column Rows (P33).
- **Design system:** old.

### G12-S11 Import Leads
- **Where:** `_import` at `admin_leads.dart:797` calls the shared `showCsvImportDialog`.
- **Steps:**
  1. Dialog 'Import Leads': 'Upload an Excel-compatible CSV file…', with column chips such as 'Name *' and 'Phone *', and buttons 'Cancel', 'Sample template' and 'Choose file'.
  2. Preview: 'Import N row(s)'.
- **Writes:** `importLeads` creates deterministic `excel_…` ids and stamps fan-out as done.
- **Errors:** 'Import failed: $e' (raw).
- **Problem:** the button label says Excel (P34).

### G12-S12 Lead detail
- **Where:** `LeadDetailDialog` at `admin_leads.dart:1054`. An `AlertDialog` with width `dialogWidth(600)`.
- **Title:** the customer name plus a gold pill reading 'booking' or 'inquiry' (lower case).
- **Data shown:**
  - Rows: 'Phone', 'Email', 'City', 'Service required', 'Campaign', 'Source' (in words), 'Google Sheet', 'Submitted', 'Assigned staff', 'Message'.
  - 'WHERE THIS LEAD CAME FROM': attribution rows.
  - 'FORM QUESTIONS & ANSWERS'.
- **Controls, in one Wrap (`:1131-1327`):**
  - Dropdown 'Status: <label>'. Calls `setLeadStatus` via `runGuarded` (not awaited), then pops. Disabled when `canChangeStatus` is false, with no visible reason (P45).
  - Dropdown 'Dept: <label>'. Calls `setLeadDept` (not awaited, not caught), then pops (P2).
  - 'Set follow-up' or 'Follow-up: <date>'. Opens a date picker, then `setFollowUp`. Success: 'Follow-up set for <day>.' Then pops.
  - 'Convert to booking' (S15).
  - 'Create invoice'. Opens `showInvoiceEditor`, prefilled with name, phone, dept and item.
  - 'Receipt' (only for a data: URL receipt). Opens S13.
  - 'Documents' (booking leads only). Opens S14.
  - Dropdown 'Assign: nobody' or 'Assign: <email>'. Calls `assignLead` (not caught), then pops.
  - 'Payment pending' / 'Payment received' toggle. Calls `setLeadFields` (not caught), then pops.
  - 'Docs pending' / 'Docs received' toggle. Same behaviour.
- **Inline fields (S16):** 'CUSTOMER REQUIREMENTS', 'DEAL VALUE (PKR)', 'FINAL RESULT'.
- **'HISTORY & NOTES':**
  - A text field 'Add a note…' and an 'Add' button. It calls `addNote` and clears only on success. Empty text is ignored silently.
  - The note list shows a `LinearProgressIndicator` while loading.
  - Errors read "Your account cannot read this lead's notes." or 'Could not load the notes — a connection problem, not lost notes.'
  - An empty list shows nothing.
- **Footer:** 'Delete' (red TextButton, Super Admin department only) opens S17. 'Close'.
- **Primary action:** none (P28).
- **Feedback:** mixed. Follow-up and notes report back. Status, Dept, Assign, Payment and Docs say nothing.
- **Confirms destructive:** partial. Delete confirms. A Dept move that removes the lead from your own queue does not.
- **Narrow:** risky. The Wrap of 8–10 controls inside a 600px-ideal dialog is long but wraps.
- **Design system:** old.

### G12-S13 Receipt image viewer
- **Where:** `admin_leads.dart:1239`.
- **Behaviour:** a bare `Dialog(InteractiveViewer(Image.memory))`. There is no title, no close button and no download; it is dismissed by clicking the barrier.
- **Design system:** old.

### G12-S14 Customer documents
- **Where:** `admin_leads.dart:1526`. Width `dialogWidth(480)`.
- **Data:** a one-shot `FutureBuilder` read of `bookings/{id}/documents`. Each row shows the title (or 'Document'), the file name, and an image or PDF icon.
- **Actions:** tapping an image opens a zoom view. PDFs cannot be opened (P41).
- **States:**
  - Loading: a spinner.
  - Empty: 'No documents were uploaded with this booking.'
  - Error: the spinner never stops (P40). An account without `bookings.view` is refused by the rules on `bookings/{id}/documents`, so this is a normal case, not a rare one.
- **Design system:** old.

### G12-S15 Convert to booking
- **Where:** `_convertToBooking` at `admin_leads.dart:1614`.
- **Steps:**
  1. If the user lacks `bookings.update`, a red snackbar says 'Creating a booking needs the "bookings.update" permission.'
  2. `bookingForLead`. If a booking exists: 'This lead is already booking <number> — open the Booking CRM to work it.'
  3. Otherwise `showNewBooking` opens with `BookingPrefill.fromLead`, and the service is guessed by `departmentServiceGuess`.
  4. On save: `setLeadStatus(won)` (unguarded, P42), pop, then `showBookingDetail(number)`.
- **Gaps:** no busy state during the lookup.
- **Design system:** old.

### G12-S16 CUSTOMER REQUIREMENTS / DEAL VALUE (PKR) / FINAL RESULT
- **Where:** `_EditableField` at `admin_leads.dart:1463`.
- **Layout:** an eyebrow label, a two-line text field and an outlined 'Save' button, enabled once the text changes.
- **Hints:**
  - 'What exactly does the customer need?'
  - 'What this is worth if it closes — an estimate is worth more than a blank'
  - 'Outcome — package sold, visa filed, not interested…'
- **Deal value parsing:** strips every non-digit (business flag).
- **Who can save:** the rules ask for `crm.edit` on an inquiry lead and `bookings.update` on a booking lead (corrected on verification: the JSON said only `crm.edit`).
- **Feedback:** none. Errors are uncaught (P20).
- **Design system:** old.

### G12-S17 Delete lead?
- **Where:** `confirmDialog` at `admin_leads.dart:1438`.
- **Content:** 'Delete lead?' and 'This permanently removes "<name>" and its history.'
- **Buttons:** 'Cancel' and a red 'Delete'.
- **On delete:** `runGuarded(deleteLead)`. Success: '"<name>" deleted.'
- **Gap:** unlike S9, this dialog does not warn about passport/CNIC documents on booking leads, although `deleteLead` runs `bulkDeleteLeads([lead])` and deletes them (P46).
- **Design system:** old.

### G12-S18 Marketing Pages
- **Where:** `admin_marketing.dart:93`.
- **Reached from:** the sidebar item 'Marketing Pages' (`admin_dashboard.dart:131`).
- **Who:** `marketing.view`.
  - Writes need `marketing.manage`.
  - Without it, the primary button is replaced by the text 'View only — campaign changes need the "marketing.manage" permission.'
- **Header:**
  - Title 'Marketing Pages' with a count.
  - Subtitle: 'Campaign landing pages, managed without a deploy. Ads land on /promo/<slug>; leads carry the campaign and UTM into CRM.'
- **Primary:** 'New campaign' opens S23.
- **Filter chips:** 'all', 'live', 'draft', 'published', 'paused', 'archived', in raw lower case (P25).
- **List:** S19 cards, sorted by `updatedAt`.
- **Loading:** shared skeleton. The comment notes the old empty-state flash was fixed.
- **Error:** 'Could not load the campaign list' with 'Try again'.
- **Empty:** S20.
- **Narrow:** breaks (P13).
- **Design system:** old.

### G12-S19 Campaign card
- **Where:** `_pageCard` at `admin_marketing.dart:296`.
- **Title row:**
  - The internal name, or the slug if there is none.
  - Status pill: 'LIVE', 'DRAFT', 'SCHEDULED / WINDOW', 'PAUSED' or 'ARCHIVED'.
  - Routing pill: 'ROUTED' or 'NO ROUTING'. When the viewer cannot read routing it shows 'routing hidden' instead.
  - Form pill: e.g. 'AIR TICKET FORM', 'NO FORM — WHATSAPP ONLY', or 'SHOWS air ticket FORM — RE-SAVE'.
- **Subtitle:** '/promo/<slug> · N views · N WhatsApp · N leads · X% conv · from … · until … · <routing summary>'.
- **Icon actions** (all have tooltips):
  - 'Preview / open live page': opens `https://mavensflytravel.com/promo/<slug>` (P44).
  - 'Edit content & settings': opens S23.
  - 'Publish (copies draft to the live page)': only when status is not 'published'. Opens S21.
  - 'Pause (page shows "promotion ended")': only when published. No confirm (P5).
  - 'Duplicate as a new campaign': opens S22.
  - 'Archive' / 'Restore': no confirm. Restore sets status to draft.
- **Status-change feedback:**
  - Writes use `_setStatus` (`:391`): a write bounded to 10s, then a read-back from the server.
  - Success: '<slug> published — the live page now shows the draft content.' or '<slug> › <status>.'
  - Failure, in red: '<slug> › <status> FAILED — the live page is unchanged. $e'.
- **Narrow:** breaks.
- **Design system:** old.

### G12-S20 No campaigns yet
- **Where:** `admin_marketing.dart:154`.
- **Text:**
  - 'No campaigns yet'
  - 'The Saudi Promo Tickets page runs on its built-in defaults until you create its campaign here and take over the content.'
- **Button:** 'Create Saudi Promo campaign' (managers only). It runs `_createSaudiSeed`, a batch to `marketingPages/saudi-promo-tickets`, `campaignRouting/saudi-promo-tickets` and `_index`.
- **Feedback:** no success message, no error handling, no confirmation.
- **Visibility:** it appears whenever the selected filter is empty (P1, P19).

### G12-S21 Publish /promo/<slug>?
- **Where:** `confirmDialog` at `admin_marketing.dart:349`.
- **Text:** 'The draft goes live for everyone the moment you confirm. Campaign: <name> · from … · until ….'
- **Buttons:** 'Cancel' and 'Publish'. The Publish button is not styled red.
- **Gap:** no busy state during the up-to-20s write and read-back.

### G12-S22 Duplicate campaign
- **Where:** `admin_marketing.dart:436`. Width `dialogWidth(380)`.
- **Field:** 'New page URL (slug)', prefilled with '<slug>-2'. Helper: 'Lowercase letters, numbers and dashes — this becomes /promo/<slug> in the ad link.'
- **Buttons:** 'Cancel' and 'Duplicate'.
- **Validation:** after the dialog closes, by snackbar:
  - 'Slug must be 3-60 lowercase letters, numbers or dashes.'
  - '"<slug>" already exists — pick another slug so the live campaign is not overwritten.'
- **Success:** 'Duplicated as <slug> (draft) — edit and publish when ready.'
- **Failure:** silent (P18).

### G12-S23 New campaign / Edit — <slug>
- **Where:** `_CampaignEditor` at `admin_marketing.dart:628`, build at `:1093`.
  - `AlertDialog` with width `dialogWidth(640)` and a fixed height of 560 (P43).
  - Not barrier-dismissible.
- **Sections, in order:**
  1. 'Internal campaign name' and 'Slug (/promo/...)'. The slug has helper 'Fixed after creation — ads link to it' and is disabled when editing.
  2. 'Page visible from (YYYY-MM-DD HH:MM, blank = now)' and 'Page visible until (blank = no end)', with helpers.
  3. Campaign routing panel (S24).
  4. Form questions panel (S26).
  5. 'Page content': the `contentKeys` labels:
     - 'Main heading (H1)', 'Subheading', 'Header badge chip'
     - 'Airline artwork/logo URL (hero right side, desktop)', 'Airline wordmark in the hero (default SAUDIA)'
     - 'Fare small print'
     - 'WhatsApp number (digits, intl format)', 'WhatsApp pre-filled message'
     - 'Form headline', 'Terms & conditions (short)'
  6. Two free-text boxes: 'Trust strip lines (one per line)' and 'FAQs (one per line: Question || Answer)'.
  7. 'Campaign content': 30 text fields, each with its label. Among them:
     - Hero: 'Hero title (huge headline)'.
     - Booking window: 'Booking window text (optional — overrides the dates below)', 'Booking OPENS at (ISO date-time)', 'Booking CLOSES at (ISO date-time)'.
     - Fares: 'Promotional fare FROM (number as text, e.g. 115,000)', 'Promotional fare TO', 'Fare currency', 'Fare showcase label', 'Indicative fare note', 'Fare disclaimer (small print)'.
     - Passport section: 'Passport-in-advance note', and the passport titles, bullets and CTA.
     - Terms: 'Advance payment terms (shown VERBATIM; empty hides the section)', 'Campaign terms & conditions (one per line)'.
     - Buttons: 'Primary CTA (scrolls to the form)', 'Secondary CTA (scrolls to details)'.
     - Section titles: group rewards, fare, advance-payment, how-it-works (with steps), FAQ.
     - Other copy: 'Ticket form subtitle line', the countdown labels, 'Footer contact line', 'Campaign-ended title (shown when the page is off)', 'Campaign-ended message'.
  8. Switches:
     - 'Show the ticket requirement form'
     - 'Show the passport-in-advance section'
     - 'Show the sticky WhatsApp bar (mobile)'
  9. 'Group booking reward tiers': 'Add tier', with rows of 'Tickets' (90px wide), 'Benefit (e.g. 1 Umrah visa free)' and 'Remove tier'.
  10. 'Campaign FAQ': 'Add FAQ', with rows of 'Question', 'Answer' and 'Remove FAQ'.
  11. 'SEO': 'SEO title', 'Meta description', 'Social share image URL', and the switch 'No-index (hide from search engines)', which shows a red WARNING paragraph when turned off.
- **Validation:** on Save only, by snackbar:
  - 'A slug is required — it is the ad URL: /promo/<slug>'
  - The date problems quoted in P16.
  - On create, an existing slug is refused as 'Save failed: Bad state: a campaign with the url … already exists …'.
  - The fare-mismatch helper turns amber `0xFFB26A00` live while typing.
- **Primary:** 'Save draft' (shows 'Saving…' while busy).
  - Writes one batch, then reads it back from the server.
  - Success closes the dialog with: 'Saved as draft — verified on the server. Publish from the card when ready — /promo/<slug>'.
  - On timeout: 'Save NOT confirmed by the server — nothing was lost from this form. Check your connection, close every other tab of this site, and press Save draft again.' (10s).
  - Other errors: 'Save failed: $e'.
- **Cancel:** discards without asking (P6).
- **Design system:** old.

### G12-S24 Campaign routing
- **Where:** `campaign_routing_panel.dart:33`.
- **Banner:**
  - Green 'Routing configured — <mode>, N vendor(s).', or
  - Red 'Vendor routing is not configured. Requests will be stored in the system but will NOT be sent to vendors.'
- **Permission notes** (in the warning colour): the procurement.view and procurement.manage texts (P11).
- **'Campaign type':**
  - Options: Air ticket, Hotel, Transport, Visa, Umrah, Hajj, Tours, Group tickets, Other / independent.
  - Helper: 'Sets the sheet columns and the wording vendors see. It does NOT choose vendors.'
- **'Lead handling (our team)':**
  - 'Department that works these leads': 'From the campaign type', then the departments.
  - The 'Assign to' chips list staff by email (P39). The label reads 'Assign to (nobody — the lead sits in the department queue)', or 'Assign to · <first> owns it'. The list shows 'Loading the staff list…' or 'No staff accounts to assign to yet.'
  - Switch 'Notify the team when a lead arrives'.
- **'Vendor routing':** radio options, each with an explanation:
  - 'No vendor routing'
  - 'Existing service vendors'
  - 'Campaign-specific vendors' (shows S25)
  - 'Manual vendor selection'
- **Vendor list:** 'Vendors for this campaign (N selected)', with 'Only these suppliers receive this campaign…'.
  - A checkbox list, 220px max height.
  - Subtitle per vendor: services, 'INACTIVE', 'no sheet'.
  - When empty: 'No vendors found. Add them in Procurement Desk › Vendors.'
- **Number fields:** 'Max vendors per request' ('Blank = use the global limit') and 'Reply deadline (hours)' ('Blank = the service default') (P38).
- **Switches:** 'Deliver rows to the Google Sheet', 'Notify vendors on WhatsApp'.
- **Saving:** none of these write by themselves. They save with 'Save draft'.
- **Narrow:** risky. There are two side-by-side number fields.

### G12-S25 Campaign Google Sheet
- **Where:** `campaign_routing_panel.dart:416`.
- **Status text:**
  - 'Not connected. Create a sheet, or paste an existing sheet id below.'
  - 'The selected vendor quotes into this book.'
  - In red when more than one vendor is ticked: 'A book holds ONE row per request…'.
- **Fields and buttons:**
  - Field 'Sheet ID'.
  - 'Create campaign sheet'. While busy it shows 'Creating…' with a spinner. Once connected it reads 'Sheet connected'. It is disabled without procurement.manage. It calls the gateway action `createVendorSheet`.
  - 'Open sheet'.
  - 'Disconnect': no confirm, but it is undone by Cancel.
- **Results:**
  - Success: 'Campaign sheet created. Rows land in the "<tab>" tab. Remember to press Save draft.'
  - With no slug yet: 'Save the campaign once first — the sheet is named after its slug.'
  - Failure: raw `$e` (P23).

### G12-S26 The questions this page asks
- **Where:** `campaign_form_panel.dart:54`.
- **Header:** pill 'EDITED FOR THIS CAMPAIGN' or 'DEFAULT FOR THIS SERVICE', and a 'Back to the default' button when edited, with no confirm.
- **Explanation text:**
  - When edited: 'This campaign keeps its own questions…'
  - When default: 'Editing anything here gives this campaign its own copy…'
- **Contents:** question rows (S27) and 'Add back:' (S28).
- **Footer note:** 'Name, WhatsApp number and email are always asked, always last…'.
- **No-form state:** 'This service has no form. Its landing page offers WhatsApp instead… Adding one is an entry in kMarketingForms — in code…'. This exposes code jargon to marketing staff.
- **Changing the campaign type resets custom questions silently (P36).**
- **Narrow:** the header Row (`:140`) holds Text, Pill, Spacer and TextButton. It passes `check_toolbars.mjs` (only one button) but has no Flexible, so it is risky at 390px.

### G12-S27 Question row
- **Where:** `campaign_form_panel.dart:213`.
- **Controls:**
  - 'Question' and 'Example answer' fields.
  - The field key as raw text, with a tooltip.
  - A 'Required' checkbox.
  - Icon buttons 'Move up', 'Move down', 'Remove this question'.
- **Condition row:** 'Only ask when', a dropdown ('always' or an earlier choice question), 'is', and a dropdown of choices.
- **Narrow:** breaks (P14).

### G12-S28 Add back: chips
- **Where:** `campaign_form_panel.dart:364`.
- **Content:** ActionChips for the built-in questions not on the form. When all are present: 'Every question this service can ask is on the form.'

### G12-S29 Set follow-up date picker [added on verification]
- **Where:** `showDatePicker` at `admin_leads.dart:1184`.
- **Reached from:** Lead detail button 'Set follow-up' / 'Follow-up: <date>'.
- **Behaviour:** stock Material date picker, from yesterday to a year ahead (`:1186-1191`). Date only: no time of day and no way to clear a follow-up.
- **Feedback:** 'Follow-up set for <day>.' through `runGuarded`, then the lead dialog closes. A refusal is reported and the dialog stays open.
- **Design system:** old.

### G12-S30 Document image zoom view [added on verification]
- **Where:** `admin_leads.dart:1576`.
- **Reached from:** tapping an image row in 'Customer documents' (S14).
- **Behaviour:** a bare `Dialog(InteractiveViewer(Image.memory))`, the same as the Receipt viewer (S13): no title, no close button, no download. Closed by clicking outside.
- **Design system:** old.

## UX problems

| ID | Sev | Category | Screen | Where | Quote | What a new staff member experiences | Fix |
|---|---|---|---|---|---|---|---|
| G12-P1 | blocker | empty-state | S20 | admin_marketing.dart:163 | 'Create Saudi Promo campaign' | Filter chip with no matches shows "No campaigns yet" + this button; pressing it overwrites the live Saudi campaign (status published, counters 0, routing reset) with no confirm. | Separate "no match" state with 'Clear filter'; seed only if the doc does not exist, with a confirm. |
| G12-P2 | blocker | error-state | S12 | admin_leads.dart:1174 | `if (d != null) repo.setLeadDept(lead, d);` | Dept/Assign/Payment/Docs writes not awaited or caught (also 1279, 1300, 1321); dialog closes; failures silent. | Guarded writes, panel stays open, saved/failed shown at the field. |
| G12-P3 | major | feedback | S12 | admin_leads.dart:1154 | `() => repo.setLeadStatus(lead, s),` | Status change pops immediately; no success message; error snackbar may be lost with the popped context. | Await, show saved state, then refresh. |
| G12-P4 | major | navigation-dead-end | S19 | admin_marketing.dart:339 | `if (_canManage && p.status != 'published')` | Edited a live campaign; told "Publish from the card"; no Publish button; must Pause (page goes offline) first. | 'Publish changes' on live campaigns with a pending draft. |
| G12-P5 | major | destructive-confirm | S19 | admin_marketing.dart:365 | 'Pause (page shows "promotion ended")' | One click takes a paid-ads page offline; Archive same; Restore returns it to draft with only '<slug> › draft.' (corrected: was "silently"). | Confirm Pause/Archive; say what Restore does. |
| G12-P6 | major | destructive-confirm | S23 | admin_marketing.dart:1537 | `child: const Text('Cancel')),` | Cancel discards ~60 fields without asking (comment at 620 claims it asks; there is no dirty check in the file). (corrected: the claim that Escape also closes it was dropped; the dialog is not barrier-dismissible.) | Dirty-state guard. |
| G12-P7 | major | consistency | S3 | admin_leads.dart:696 | 'Search name / phone / campaign…' | Two search boxes, same hint, different fields; export ignores the table's box. | One search box feeding table and export. |
| G12-P8 | major | other | S3 | admin_leads.dart:786 | 'Select all in view' | Ticking it says "All N selected" but no bulk bar appears; it is wired to nothing. | Remove; use the table header checkbox. |
| G12-P9 | major | label-jargon | S8 | admin_leads.dart:586 | 'bookings.update permission.' | Permission keys in messages (also 596, 1157, 1620). | Plain-words access messages. |
| G12-P10 | major | label-jargon | S18 | admin_marketing.dart:136 | '"marketing.manage" permission.' | Read-only users see a permission key where the main button would be. | "View only — ask an admin…" |
| G12-P11 | major | label-jargon | S24 | campaign_routing_panel.dart:120 | 'The supplier list needs the procurement.view permission — ' | procurement.view / procurement.manage in warnings. | Plain words. |
| G12-P12 | major | responsive | S1 | admin_leads.dart:309 | `final headerChildren = <Widget>[` | On a phone the non-scrolling header (toolbar, six 190px KPI cards, a search box and up to six dropdowns) is taller than the screen; table has no room. (corrected: was "seven filter dropdowns".) | Header inside the scroll; KPI strip scrolls sideways; Filters sheet. |
| G12-P13 | major | responsive | S19 | admin_marketing.dart:324 | `trailing: Wrap(spacing: 0, children: [` | Five icon buttons + three pills crush the card at 390px. | Overflow menu; pills on second line. |
| G12-P14 | major | responsive | S27 | campaign_form_panel.dart:292 | 'Move up' | One Row of 2 fields + key + checkbox + 3 icons; fields collapse on phones. | Stacked card under 600px. |
| G12-P15 | major | label-jargon | S23 | admin_marketing.dart:1220 | 'Booking OPENS at (ISO date-time)' | Slug, H1, CTA, ISO, SEO, No-index labels. | Plain labels + pickers. |
| G12-P16 | major | form-validation | S23 | admin_marketing.dart:1126 | 'Page visible from (YYYY-MM-DD HH:MM, blank ' | Two typed date formats; booking open/close never validated, and the public page reads them with `DateTime.tryParse`, so a typo silently drops the countdown. (corrected: effect on the live page stated from campaign_screen.dart:502.) | Date-time pickers, inline errors. |
| G12-P17 | major | hierarchy | S23 | admin_marketing.dart:1190 | 'FAQs (one per line: Question \|\| Answer)' | Two FAQ inputs, three fare small-print fields, two terms fields. | One field per page element, grouped by page section. |
| G12-P18 | major | error-state | S22 | admin_marketing.dart:546 | `await batch.commit();` | Duplicate fails silently (existence check at 480 and the commit are both uncaught). (severity corrected: was blocker; nothing is lost, the copy simply does not appear.) | Busy state + explained error. |
| G12-P19 | major | error-state | S20 | admin_marketing.dart:564 | `await (db.batch()` | Seed has no success, busy or error feedback. (severity corrected: was blocker; the data-loss part is P1.) | Busy + result message. |
| G12-P20 | blocker | error-state | S16 | admin_leads.dart:1513 | `await widget.onSave(_controller.text.trim());` | Requirements / Deal value / Final result: no confirmation, refusal silent. | Saved/failed at the field. |
| G12-P21 | major | consistency | S5 | admin_leads.dart:624 | 'Delete failed: $e — you are signed in ' | Accounts users are offered bulk Delete that always fails, with a raw error. | Hide Delete from non-Super-Admin. |
| G12-P22 | major | error-state | S23 | admin_marketing.dart:1086 | 'Save failed: $e' | Raw exceptions (also status change at 422). | Mapped plain messages; raw behind Details. |
| G12-P23 | minor | error-state | S25 | campaign_routing_panel.dart:96 | `_sheetResult = '$e';` | Raw exception under the sheet buttons. | Plain message. |
| G12-P24 | minor | label-jargon | S4 | admin_leads.dart:115 | `StatusPill('due', cc.error)` | Raw lower-case 'due', 'inquiry', 'booking', 'pending', 'received'. | Proper labels. |
| G12-P25 | minor | label-jargon | S18 | admin_marketing.dart:143 | `['all', 'live', 'draft', 'published', 'paused',` | Raw chip keys; 'live' vs 'published' unexplained. | Labelled chips with counts. |
| G12-P26 | minor | consistency | S2 | admin_leads.dart:663 | 'Converted' | KPI says Converted, status says Won. | One word. |
| G12-P27 | minor | consistency | S12 | admin_leads.dart:1171 | 'Dept: ${d.label}' | HR offered here but not at create/bulk. | One department list. |
| G12-P28 | major | status-clarity | S12 | admin_leads.dart:1138 | `underline: const SizedBox(),` | Dropdowns look like text among up to seven outlined buttons (corrected: was "ten equal-weight controls" / "eight outlined buttons"); no primary; dept move silently removes lead from own queue. | Labelled property panel + one primary. |
| G12-P29 | minor | status-clarity | S19 | admin_marketing.dart:110 | `_routingBySlug = routingAsync.value ?? const {};` | Red 'NO ROUTING' flashes on every card while loading. | Neutral loading chip. |
| G12-P30 | minor | status-clarity | S19 | admin_marketing.dart:279 | 'SCHEDULED / WINDOW' | Unclear if not started or ended. | "Starts …" / "Ended …". |
| G12-P31 | major | label-jargon | S19 | admin_marketing.dart:204 | 'ROUTED' / 'NO ROUTING' | Routing/form pills and '% conv', '/promo/<slug>', 'UTM'. | Business words. |
| G12-P32 | minor | form-validation | S10 | admin_leads.dart:972 | 'Enter a real phone number — ' | Validation only on submit, via snackbar; no busy state. | Inline errors + busy. |
| G12-P33 | minor | responsive | S10 | admin_leads.dart:924 | 'Campaign form' | Two-per-row fields at 390px; dropdowns may overflow. | Single column on phones. |
| G12-P34 | minor | label-jargon | S11 | admin_leads.dart:327 | 'Import Excel' | Button says Excel, dialog and picker accept only .csv/.txt; the .xlsx the 'Excel' export makes cannot be imported back. | 'Import from CSV' (or accept .xlsx). |
| G12-P35 | minor | feedback | S1 | admin_leads.dart:331 | `onPressed: () => _export(leads, pdf: false),` | No busy state or error for export. | Busy + result. |
| G12-P36 | major | destructive-confirm | S26 | campaign_form_panel.dart:93 | `if (old.serviceKey != widget.serviceKey && _custom != null) {` | Changing campaign type or 'Back to the default' silently drops custom questions. | Confirm with count of edits lost. |
| G12-P37 | minor | label-jargon | S27 | campaign_form_panel.dart:275 | `child: Text(field.key,` | Internal keys like makkahNights shown mid-row. | Caption / info icon. |
| G12-P38 | minor | form-validation | S24 | campaign_routing_panel.dart:285 | `int.tryParse(v.trim()) ?? 0` | '48h' silently becomes "use the default". | Number inputs + inline error. |
| G12-P39 | minor | other | S24 | campaign_routing_panel.dart:350 | `label: Text(m.email, ...)` | Email-only chips sorted by email; the first ticked owns the lead, which the label 'Assign to · <email> owns it' does state (corrected: was "silently owns"). | People picker with names; owner marked. |
| G12-P40 | major | error-state | S14 | admin_leads.dart:1540 | `if (!snap.hasData) {` | Documents load error spins forever; Close still works. (severity corrected: was blocker.) | Explained error + Try again. |
| G12-P41 | major | navigation-dead-end | S14 | admin_leads.dart:1575 | `onTap: isImage` | PDF documents cannot be opened or downloaded. | Open/download for all types. |
| G12-P42 | major | error-state | S15 | admin_leads.dart:1657 | `await ref.read(adminRepoProvider).setLeadStatus(lead, LeadStatus.won);` | Booking made but lead not marked Won on failure; uncaught; no busy during lookup. | Guard + explicit partial-success message. |
| G12-P43 | minor | responsive | S23 | admin_marketing.dart:1101 | `height: 560,` | Fixed-height editor overflows with phone keyboard. | Full-screen editor on phones. |
| G12-P44 | major | status-clarity | S19 | admin_marketing.dart:326 | 'Preview / open live page' | "Preview" shows the published page, not the draft just edited. | Rename; add draft preview in editor. |
| G12-P45 | minor | status-clarity | S12 | admin_leads.dart:1148 | `onChanged: !canChangeStatus(` | Status dropdown disabled with no reason shown. | Reason under the control. |
| G12-P46 [added on verification] | major | destructive-confirm | S17 | admin_leads.dart:1440 | 'This permanently removes "${lead.name}" and its ' | Deleting one booking lead also deletes its passport/CNIC scans (deleteLead › bulkDeleteLeads), but this confirm does not say so. | Reuse the bulk confirm text. |
| G12-P47 [added on verification] | minor | feedback | S7 | admin_leads.dart:554 | 'assigned to $email.' | '— Unassign —' reports 'N leads assigned to .' | 'Assignment cleared on N leads.' |
| G12-P48 [added on verification] | minor | label-jargon | S6 | admin_leads.dart:540 | 'moved to $dept.' | Message prints the department id: 'moved to visas.', 'groupTickets', 'digitalMarketing'. | Department label. |
| G12-P49 [added on verification] | major | feedback | S10 | admin_leads.dart:995 | 'Add Lead' | Button stays enabled during the write; a double press adds the lead twice (add() with a new id) and sends two notifications. | Disable + 'Adding…'. |
| G12-P50 [added on verification] | minor | status-clarity | S12 | admin_leads.dart:1265 | 'Assign: nobody' | Shows 'nobody' when the assignee is disabled or the staff list has not loaded, contradicting 'Assigned staff'; options are bare emails. | Show current assignee, loading state, names. |
| G12-P51 [added on verification] | minor | consistency | S4 | admin_leads.dart:163 | `text: (l) => l.source,` | Source column and export print the raw slug while filter and detail use words. | sourceLabel everywhere. |
| G12-P52 [added on verification] | minor | status-clarity | S1 | admin_leads.dart:260 | `ref.watch(leadsProvider)` | Without bookings.view, booking leads are silently dropped (admin_providers.dart:330-346); nothing says so. | Quiet access note above the table. |
| G12-P53 [added on verification] | minor | empty-state | S4 | admin_leads.dart:401 | 'No leads match the filters' | Same title for "no leads at all" and "filtered out"; no reset for the toolbar filters (only the table's 'Clear the search'). | 'Clear filters' + separate first-run state. |
| G12-P54 [added on verification] | minor | form-validation | S23 | admin_marketing.dart:915 | `RegExp(r'[^a-z0-9-]'), '-');` | Slug silently rewritten on Save ('Umrah Offer!' › 'umrah-offer-'); no format/length check unlike Duplicate. | Live check + show final link. |
| G12-P55 [added on verification] | minor | form-validation | S23 | admin_marketing.dart:862 | `int.tryParse(t.text.trim()) ?? 0` | Tier '10+' saves as 0 tickets; a tier with blank Benefit is dropped on Save. | Number input + warning. |
| G12-P56 [added on verification] | minor | other | S25 | campaign_routing_panel.dart:451 | `ValueKey('campaign-sheet-${_r.sheetId}')` | Field key changes on every keystroke, so typing a Sheet ID loses focus after each character; only paste works. | Stable key. |
| G12-P57 [added on verification] | minor | responsive | S26 | campaign_form_panel.dart:141 | 'The questions this page asks' | Header Row (text, pill, Spacer, button) has nothing flexible and overflows in a phone-width dialog once edited. | Wrap the header. |
| G12-P58 [added on verification] | minor | label-jargon | S26 | campaign_form_panel.dart:131 | 'Adding one is an entry in kMarketingForms' | Code constant name shown to marketing staff. | Plain sentence. |
| G12-P59 [added on verification] | major | destructive-confirm | S27 | campaign_form_panel.dart:185 | `_edit([...fields]..removeAt(i)),` | Removing or moving a question that a later 'Only ask when' depends on gives no warning; per the file's own comment (393-396) that hides the dependent question on the live form for ever. | Warn and clear dependent conditions. |
| G12-P60 [added on verification] | minor | label-jargon | S24 | campaign_routing_panel.dart:264 | `v.serviceKeys.join(', ')` | Supplier rows show raw service keys ('flight, groupTicket') and 'no sheet'. | Service names in words. |

## Business-logic flags (not UX fixes)

1. `admin_marketing.dart:570`: the Saudi seed writes status 'published' directly, both draft and published equal to the seed. Through `toMap` it also writes views, waClicks and leads as 0. The routing is written unconfigured, with merge:true. The comment at 599 says merge "never overwrites routing somebody has since configured". But `CampaignRouting.toMap` (marketing_page.dart:426-438) writes mode, vendorIds, sheetId and assignTo explicitly, so a re-run does overwrite them. This may be intended for first run only.
2. `admin_marketing.dart:405`: publishing `saudi-promo-tickets` with an empty draft publishes the built-in seed.
3. `admin_marketing.dart:384`: Restore from archive gives 'draft', not the previous status.
4. `admin_marketing.dart:339`: Publish is not offered while the campaign is published. Pushing an edited draft to a live page requires Pause first.
5. `admin_marketing.dart:1056`: the server echo check after Save compares only five fields: the booking window text, the open/close times and the fare from/to.
6. `admin_leads.dart:1354`: Deal value strips every non-digit. '1.5 lakh' saves as 15, and '450,000.50' saves as 45000050. This number feeds the marketing ROI in `marketing_perf.dart`.
7. `admin_leads.dart:640` vs `:74`: the 'Follow-ups due' KPI includes the next 24h, while the 'due' pill means overdue only.
8. `admin_leads.dart:1168`: HR is a valid department in Lead detail but excluded at create (902) and in bulk assign (1694).
9. `admin_leads.dart:842`: an overseer's manual lead defaults to the 'sales' department.
10. `admin_leads.dart:297`: the window is the newest 250 leads across all departments, filtered client-side. Department users are auto-widened up to 1000. This is a documented trade-off: there is no composite index.
11. `admin_leads.dart:599`: bulk Delete is offered to Accounts, but only Super Admin passes the rules.
12. `admin_leads.dart:1656`: Won is written after the booking is created. If that write fails, the booking exists and the lead stays open.
13. `admin_leads.dart:822`: imported rows default to source 'excel-import'. The repo stamps fan-out as done, so imported leads never reach suppliers.
14. `marketing_perf.dart:62`: conversion = won / total, and total includes open leads.
15. `campaign_routing_panel.dart:78`: `createVendorSheet` uses the name 'CAMPAIGN <slug>' and falls back to the 'Air Tickets' tab when the service key has no tab name (e.g. 'other', which `kServiceTabNames` in admin_api.dart:253 does not list).
16. [added on verification] `admin_leads.dart:826`: imported rows go through `Department.byId`, which returns Umrah Packages for a blank or unknown id (`cms_models.dart:28-29`). A CSV row with an empty or misspelled Department lands in the Umrah desk.
17. [added on verification] `admin_marketing.dart:1150`: for a new campaign the routing panel receives the slug exactly as typed, so 'Create campaign sheet' names the sheet 'CAMPAIGN <typed text>', while Save lowercases and dash-replaces the slug (`:914`). The sheet name and the page address can differ.
18. [added on verification] `admin_marketing.dart:583`: the Saudi seed also writes `startAt` and `endAt` as null (`MarketingPage.toMap` always writes both keys), so re-running it clears the live campaign's visibility window.

## Must-keep behaviours found here

None of the named keep-list items (autosave drafts, popup quotation creation, validity indicator, voucher picker, Urdu/English print gate, PDF theme selection) live in these files except the **list KPI strip** and **per-row Open**. Found here:

- **List KPI strip** on Leads & CRM: `admin_leads.dart:634`.
- **Per-row Open and quick-view peek**: `admin_leads.dart:391`, `:395`.
- **Leads Excel/PDF export:**
  - The PDF uses the house theme through `exportPdf` (`:1038`). Do not change the PDF design.
  - The export has 19 columns, including Reference and Value.
- **Convert to booking:**
  - It is idempotent: `bookingForLead` refuses a second booking.
  - It opens the full form prefilled, via `BookingPrefill.fromLead(`.
  - Pinned by `test/booking_lens_test.dart:254-264`, which reads the source for 'Convert to booking', 'bookingForLead' and 'BookingPrefill.fromLead('.
- **Attribution panel:**
  - It renders labelled rows, and Source is shown in words.
  - Pinned by `test/attribution_labels_test.dart:216-227`. The test requires `attributionRows(lead.attribution)` and `DetailRow('Source', sourceLabel(lead.source))` in `admin_leads.dart`, and forbids the text `utm_term`.
- **Bulk delete confirm** with counts and the documents warning: `:437`.
- **Notes and New Lead keep the operator's typing on failure:** `:1395`, `:993`.
- **Bulk Set status** skips rows the account cannot change and counts them: `:580`.
- **Campaign draft/publish separation** and the publish confirmation: `admin_marketing.dart:349`.
- **Server-acknowledged campaign Save:** `:1004-1090`.
- **campaignDocuments one-batch pairing** at Save and Duplicate. Pinned by `test/campaign_service_key_test.dart:172-256`, which counts:
  - exactly 2 `campaignDocuments(` calls;
  - exactly 2 `set(db.collection('campaignRouting')` writes, each followed by `docs.routing`;
  - the anchors `set(ref, pageMap` and `set(target, docs.page` inside a `db.batch()` and `batch.commit()` window;
  - no `['serviceKey']`.
- **Draft merge** `...(widget.existing?.draft ?? const {})` and `countdownTitle: _cfg.countdownTitle`. Pinned by `test/campaign_content_keys_test.dart:72-99`, which also requires that 'Why-us bullets' and `_campCountdownTitle` are absent.
- **Editor not barrier-dismissible** (`:623`). **New campaigns default to no-index** (`:673`). **Fare mismatch hint** (`:743`). **Duplicate** asks for the slug first and copies routing (`:442`, `:499`).
- **Form-question keys are locked** and Add back offers only built-in keys: `campaign_form_panel.dart:272`, `:364`.
- **Routing status banner:** `campaign_routing_panel.dart:379`.
- **Lead performance arithmetic:** `marketing_perf.dart`, pinned by `test/marketing_perf_test.dart`.
- [added on verification] **`tool/rules/b2cspeed.test.mjs` source pins on `admin_leads.dart`:** 'Load older leads' with `all.length >= ref.watch(leadsWindowProvider)`, the 250ms search debounce and its dispose, `label: 'Delete',`, `_confirmDeleteLeads(context, leads)`, `confirms: false,`, the inquiry/inquiries plural, 'passport / CNIC', 'needs the Super Admin account' and 'you are signed in as $who'. A plain-words rewrite for P21 must keep these strings or change the guard on purpose.
- [added on verification] **Same file, on `admin_marketing.dart`:** `doc('_index')` with `FieldValue.arrayUnion([slug])`, and `d.id != '_index'` in the list stream.
- [added on verification] **`tool/rules/campaignlead.test.mjs`:** the Saudi seed must write `campaignRouting/saudi-promo-tickets` with `SetOptions(merge: true)` beside the page. A P1 fix keeps that document in the seed.

## Backend contract touched

| Kind | Name | Where |
|---|---|---|
| firestore-read | `inquiries` + `bookings`, orderBy createdAt, limit window (leadsProvider) | admin_leads.dart:260 (providers 213-238) |
| firestore-read | `{collection}/{id}/notes` | admin_leads.dart:1078 |
| firestore-read | `bookings/{id}/documents` | admin_leads.dart:1534 |
| firestore-write | bulkAssignLeads (dept/assignedTo/assignedAt/assignedBy + note) | admin_leads.dart:538, 552 |
| firestore-write | bulkSetLeadStatus (status or crmStatus, handled, wonAt + note) | admin_leads.dart:590 |
| firestore-write | bulkDeleteLeads (notes, documents, parent) | admin_leads.dart:613 |
| firestore-write | importLeads (`inquiries/excel_<hash>`, fanout done) | admin_leads.dart:813 |
| firestore-write | createManualLead (`inquiries` add + notification) | admin_leads.dart:980 |
| firestore-write | setLeadStatus / setLeadDept / setFollowUp / assignLead / setLeadFields / addNote / deleteLead | admin_leads.dart:1154, 1174, 1195, 1279, 1300, 1394, 1447 |
| firestore-read | BookingRepo.bookingForLead | admin_leads.dart:1627 |
| other | showNewBooking (booking create), showInvoiceEditor (invoice create), showBookingDetail | admin_leads.dart:1645, 1221, 1661 |
| auth | FirebaseAuth.currentUser email | admin_leads.dart:621 |
| firestore-read | `campaignRouting` stream; `marketingPages` stream (skips `_index`) | admin_marketing.dart:43, 54 |
| firestore-write | `marketingPages/{slug}` status (+published) then server read-back | admin_marketing.dart:402, 410 |
| firestore-read/write | Duplicate: existence check, source routing read, batch page+routing+`_index` | admin_marketing.dart:480, 499, 540 |
| firestore-write | Seed batch: `marketingPages/saudi-promo-tickets`, `campaignRouting/saudi-promo-tickets`, `_index` | admin_marketing.dart:564 |
| firestore-write | Save draft: existence check (create), batch page (merge) + routing (merge) + `_index`, server read-back | admin_marketing.dart:1011, 1035, 1049 |
| http | `https://mavensflytravel.com/promo/{slug}` | admin_marketing.dart:328 |
| gateway | `createVendorSheet` {vendorName: 'CAMPAIGN <slug>', services: [tab]} | campaign_routing_panel.dart:79 |
| firestore-read | vendors, staff list | campaign_routing_panel.dart:105, 326 |
| http | campaign sheet URL | campaign_routing_panel.dart:480 |
| firestore-read | `hotelRequests` where campaignId (campaignRequestsStream; no caller found in lib/) | campaign_routing_panel.dart:508 |
| firestore-write | notifications + activity log written by the lead repo methods (`pushNotification`, `_log`) [added on verification] | admin_leads.dart:980 |
| other | Leads .xlsx (`exportSheet`) and PDF (`exportPdf`, house theme) built in the browser, no server call [added on verification] | admin_leads.dart:1038 |

## Design-system usage

These are counts per file over the five files only. They were run from `lib/features/admin` with:

```
F="admin_leads.dart admin_marketing.dart campaign_form_panel.dart campaign_routing_panel.dart marketing_perf.dart"
grep -c -E '<pattern>' $F
```

| Pattern | leads | marketing | form_panel | routing_panel | perf |
|---|---|---|---|---|---|
| `Color\(0x` | 0 | 1 (`0xFFB26A00` at 1370) | 0 | 0 | 0 |
| `Colors\.` | 0 | 0 | 0 | 0 | 0 |
| `\bcc\.` (older palette) | 25 | 22 | 7 | 21 | 0 |
| `AdminColors\.` / `AdminSpacing\.` | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |
| `AppSpace\.` | 37 | 8 | 0 | 1 | 0 |
| `fontSize:` | 3 | 9 | 0 | 2 | 0 |
| `TextStyle\(` | 2 | 3 | 0 | 2 | 0 |
| `AppType\.` | 15 | 13 | 9 | 19 | 0 |
| `GoogleFonts\.` | 0 | 0 | 0 | 0 | 0 |
| `ElevatedButton` | 0 | 0 | 0 | 0 | 0 |
| `FilledButton` | 5 | 4 | 0 | 0 | 0 |
| `OutlinedButton` | 12 | 0 | 0 | 2 | 0 |
| `TextButton` | 5 | 4 | 1 | 1 | 0 |
| `IconButton\(` (without tooltip) | 0 (0) | 8 (0) | 3 (0) | 0 | 0 |
| `SnackBar\(` | 9 | 11 | 0 | 0 | 0 |
| `AlertDialog\(` / `SimpleDialog\(` | 4 / 3 | 2 / 0 | 0 | 0 | 0 |
| `CircularProgressIndicator` / `LinearProgressIndicator` | 1 / 1 | 0 / 0 | 0 | 1 / 0 | 0 |
| skeleton widgets | 0 direct (via `AsyncSection`: 2) | 0 direct (via `AsyncSection`: 1) | 0 | 0 | 0 |
| `withOpacity` (deprecated) | 0 | 1 | 0 | 1 | 0 |

Shared components used:
- `admin_leads.dart`: `SectionToolbar`, `StatCard` ×6, `StatusPill` ×6, `FilterDropdown` ×6, `ToolbarSearch`, `AsyncSection`, `AppTable` (with `AppColumn` and `AppBulkAction`), `DetailRow` ×19, `runGuarded` ×8, `confirmDialog` ×1, `dialogWidth` ×3. It also uses `showCsvImportDialog`, `exportPdf` and `exportSheet`.
- `admin_marketing.dart`: `SectionToolbar`, `AsyncSection`, `EmptyState`, `AdminPanel`, `confirmDialog`, `dialogWidth` ×2.
- `campaign_form_panel.dart`: private `_Pill` and `_Note`.
- `campaign_routing_panel.dart`: all styling is inline (`cc.*` and `AppType`).
- All four UI files are in the old console system; none uses the new Mavens Live tokens.

## Redesign recommendations

**Pattern A: list page with KPIs (S1–S4, S18–S19).**
- Use one shared list-page template:
  - a page header with title, count and one primary button ('New lead' / 'New campaign');
  - secondary actions (Import, Export) in an overflow menu;
  - a KPI strip that scrolls sideways on phones, where each tile applies its filter;
  - **one** search box with filter chips, and a 'Filters' sheet under 600px;
  - then the table, which becomes a card list under 600px.
- Everything above the table scrolls with it.
- Designed empty states should tell "nothing yet" apart from "nothing matches", with 'Clear filters'. Use skeleton loading and explained errors (already in place).
- Campaigns become rows with a single status chip in words, a health line ('Suppliers set' / 'No suppliers', 'Form out of date'), and an overflow menu holding: Open live page, Edit, Publish changes, Pause, Duplicate, Archive/Restore.
- Pause and Archive confirm. Publish is available whenever the draft differs from the live page.
- The Saudi seed only shows when that document is absent, and asks for confirmation.
- Firestore reads and writes stay exactly as today.

**Pattern B: record workspace (S12–S17).**
- Replace the Lead detail AlertDialog with a right-side drawer on desktop and a full-screen page on phones:
  - a header with name, reference, Inquiry/Booking chip and status chip;
  - **one primary action** that depends on state: 'Convert to booking' for a won or quoted lead, otherwise 'Add follow-up';
  - a labelled property panel: Status, Department, Assigned to, Follow-up, Payment, Documents, Deal value;
  - collapsible sections: "Where this lead came from", "Form answers", "Requirements", "Final result";
  - the notes timeline.
- Every field saves through `runGuarded` with an inline 'Saving… / Saved / Couldn't save — <reason>' and never closes the panel by itself.
- Documents and Receipt open in a shared file viewer that handles images and PDFs, with Download and an explained error.
- Delete stays in a danger zone with the shared destructive confirm, including the passport/CNIC warning for bookings.
- Keep `setLeadStatus`, `setLeadDept`, `assignLead`, `setLeadFields`, `setFollowUp`, `addNote`, `deleteLead`, `bookingForLead`, `showNewBooking`, `showInvoiceEditor` and the source strings the tests pin.

**Pattern C: pickers and confirms (S6–S9, S17, S21, S22).**
- One shared picker sheet (search, title stating how many rows are affected).
- One shared confirm dialog with variants for neutral and destructive, a busy state, and plain-language results.
- Duplicate validates the address inline as it is typed.

**Pattern D: create/edit forms (S10, S11, S23–S28).**
- New Lead becomes a drawer, or a full-screen sheet on phones: single column, inline errors, busy state on 'Add lead'.
- Import becomes a shared three-step wizard labelled CSV.
- The campaign editor becomes a full-page editor with:
  - a left section list: Basics, Schedule, Who works the leads, Suppliers, Form questions, Page text, Offer & fares, Group rewards, FAQ, Search & sharing;
  - a sticky footer with 'Save draft' and the server-verified result;
  - an unsaved-changes guard;
  - date-time pickers in PKT for all four date fields;
  - one field per page element (merge the duplicate FAQ, terms and fare small-print inputs; keep the stored legacy values untouched);
  - plain-English labels, with developer terms ('slug', 'CTA', 'H1', 'ISO', 'No-index') moved to helper text or removed.
- Routing becomes radio cards plus a people picker with names.
- Form questions become draggable cards that stack on phones.
- 'Back to the default' and changing the campaign type confirm before custom questions are dropped.
- `campaignDocuments`, the single batch, the `_index` write, the server read-back, `createVendorSheet` and its payload stay byte-identical.

## Refuted on verification

None. Every one of the 45 original problems was confirmed in the code. Twelve entries needed correcting: three severities (P18, P19, P40: blocker to major), wording in P5, P6, P12, P16, P28 and P39, and three screen facts (S1 bulk permission, S2 'Lost' colour, S16 permission).
