# G09 Booking CRM — documents, calendar, costing and reports — audit

Verified 2026-12-03 by an independent re-read: 0 refuted, 8 corrected, 0 screens added, 6 problems added.

(Corrections: G09-P5 severity major to minor and wording; G09-P8 and G09-P36 wording (tooltips also open on long-press); G09-P27 wording with measured widths; S13 report count 27; business flag 1 line number; business flag 13 arithmetic; must-keep 1 test wording; the MF-RPT line in exporter.dart is :73, not :72. Every screen, label and line in the inventory was re-checked against the source; the completeness grep found no screen, dialog, tab or menu the auditor missed.)

## Summary for synthesis

- **What these screens are for.** Four pieces of the Booking CRM section: the **DOCUMENTS** checklist and the **COSTING & PROFIT** panel inside the booking detail dialog, the **Calendar** view (the 'List' | 'Calendar' switch on the Booking CRM header), and the **Booking reports** dialog (the 'Reports' button). Three of the seven files hold only logic (booking_documents.dart, booking_calendar.dart, booking_reports.dart). They set the labels, the report definitions and the Firestore writes.
- **Count.** 42 problems (2 blocker, 14 major, 26 minor). 15 inventory entries: 2 panels, 1 tab (calendar), 4 dialogs (file upload, document viewer, 'Add a cost', 'Booking reports') and 8 notable sub-widgets. All use the **older** console system (`cc.*`, `AppType`, `AppSpace`, `AdminPanel`, `InfoHint`, `StatusPill`). None uses `AdminColors`.
- **None of these screens calls the gateway.** Everything is a direct Firestore stream or write, or a client-side export.
- **The 5 worst problems:**
  1. **G09-P1 (blocker):** 'Open' on an uploaded **PDF** shows only a PDF icon and 'Close'. Staff cannot view, download or print a stored e-ticket or visa PDF.
  2. **G09-P2 (blocker):** the X ('Remove this cost') deletes a cost line on one click. There is no confirm and no undo, and the timeline only says 'Booking updated'.
  3. **G09-P3 (major):** while documents load, or if loading fails, every required document shows as missing with a red 'N MISSING' pill, which invites duplicate uploads.
  4. **G09-P7 / P6 (major):** calendar times are converted to the browser's clock but labelled with the booking's timezone ('01:59 AST' for a 23:59 Makkah deadline). Calendar colours also don't match the legend.
  5. **G09-P11 / P13 / P14 / P12 / P37 (major):** the money figures disagree:
     - The costing panel's Selling includes tax, but the margin report's Selling excludes it.
     - In the margin report, 'Invoiced' is net while 'Outstanding' is gross.
     - 'Profit by service' gives one row per *combination* of services, not per service.
     - 'Air ticket bookings' appears twice in the picker.
     - The costing panel says 'estimate — no invoice yet' on a booking whose invoice is cancelled, still loading or older than the newest 250 (P37).
- **Also notable:**
  - **G09-P39 (major):** the reports hint promises "Load more" widens the window, but the list's button says 'Load older …' and is hidden for most department users, so their reports and calendar can never reach older bookings.
  - A Hajj booking is called 'Umrah package' everywhere these screens print a service name (P40).
  - The calendar is useless at phone width (cells about 50px wide, chips cut to 'Ahm…').
  - Earlier versions of documents are counted but cannot be opened.
  - Uploads have no progress state (minor; a duplicate needs the file re-picked). A missing stored file looks like a PDF (P41), and a wrong loose file can never be replaced (P42).
  - Money reports silently fall back to estimates while invoices are loading.
- **What is already good:**
  - The documents "never delete, supersede" model, with clear explanatory copy.
  - The size limit is checked before upload, with a human message.
  - Reports are defined as data: the preview and the export are the same table, a 60-row preview cap comes with an honest note, and filenames are dated.
  - Cost-only reports are hidden from staff who can't see costs.
  - The calendar is built from events (Monday-first, DST-safe), with a designed empty state for a day.
  - The cost dialog has required markers and a human error message.
- **Hard constraints touched:**
  - The reports PDF goes through the shared branded `exportPdf`. Its design and its report number format `MF-RPT-yymmdd-nnnn` (exporter.dart:73) must not change.
  - The reports PDF does **not** go through the Urdu/English print-language gate.
  - The money rules in booking_reports.dart:642-684 (Selling net of tax, cancelled invoices excluded, Outstanding = balancePkr) are pinned by tests and are business rules.
  - Many source-text tests pin these files (see "Must-keep").

## Files covered

| File | Lines | Range read |
|---|---|---|
| lib/features/admin/booking_documents_panel.dart | 331 | 1-331 |
| lib/features/admin/booking_documents.dart | 256 | 1-256 |
| lib/features/admin/booking_calendar.dart | 276 | 1-276 |
| lib/features/admin/booking_calendar_view.dart | 298 | 1-298 |
| lib/features/admin/booking_costing.dart | 301 | 1-301 |
| lib/features/admin/booking_reports.dart | 684 | 1-684 |
| lib/features/admin/booking_reports_panel.dart | 318 | 1-318 |

I also read these for context, without auditing them:
- admin_booking_crm.dart:228-345 (entry points)
- booking_detail.dart:60-115 (where the panels sit)
- booking_providers.dart:35-219 (bookingMoney, canSeeBookingCosts, windows)
- booking_repo.dart:118-138 (save)
- admin_ui.dart (runGuarded, dialogWidth, FilterDropdown)
- admin_responsive.dart (DualPane)
- exporter.dart:1-110
- notifications.dart:236-265
- booking_spec.dart:568-590

## Screen inventory

### G09-S1 DOCUMENTS (panel in the booking detail)
- **Where:** booking_documents_panel.dart:34 `BookingDocumentsPanel`.
- **Reached from:** Booking CRM → click a booking → the booking detail dialog. The panel sits below the tasks (booking_detail.dart:106).
- **Who:** anyone who can open the booking. Bookings are scoped by department in `visibleBookings`. 'Upload', 'Replace' and 'Upload another document' only show when `canManage` (= `bookings.update`).
- **Purpose:** a checklist of the documents this booking's services need, plus any extra files on record.
- **Primary action:** 'Upload another document' (:92). In practice the per-row 'Upload' is the main action.
- **Data shown:**
  - Eyebrow 'DOCUMENTS' (:54) and an info hint: 'The required list comes from the services on this booking. Uploading over a file keeps the old one — a document trail is evidence, and nothing here deletes.' (:58-60).
  - A pill: '${missing.length} MISSING' in red, or 'COMPLETE' in green (:63-65).
  - One row per slot (S2).
  - 'ALSO ON FILE' (:83) with loose files (S3).
- **Actions:** 'Upload another document' (TextButton.icon, :90-95) opens S4 with no slot.
- **Loading:** none. `async.value ?? const <BookingDocument>[]` (:43) means that while loading, every slot renders as missing (G09-P3).
- **Empty:** 'Add a service and the paperwork it needs appears here.' (:72-74). Plain text.
- **Error:** raw: 'Could not load the documents: ${async.error}' (:69), and the checklist below it still shows everything as missing.
- **Feedback / destructive:** toasts come from S4. Nothing here deletes, which is pinned by tests.
- **Narrow:** the header Row has a Text, InfoHint, Spacer and one pill, which is fine. The rows use Expanded plus up to two text buttons (see S2).
- **Design system:** old (`cc.gold600`, `cc.error`, `cc.success`, `AppType.eyebrow`, `AdminPanel`).

### G09-S2 Required document row ('<label>' / '<label> (optional)')
- **Where:** booking_documents_panel.dart:103 `_SlotRow`.
- **Who:** 'Open' for everyone; 'Upload'/'Replace' need bookings.update.
- **Data shown:**
  - Status icon: green check when filled, red error_outline when required and empty, grey circle when optional (:122-129).
  - Label plus ' (optional)' (:134-137).
  - A grey 11px line (:138-150) joining: the service label, the file name, the uploader email, '${n} earlier version(s)', and the hint when empty.
- **Actions:**
  - 'Open' (:153-158) when filled → S5.
  - 'Upload' or 'Replace' (:159-169) → S4 with `supersedes` set.
- **States:** n/a, per row.
- **Problems:** earlier versions are counted but cannot be opened (G09-P4). The uploader shows as an email with no date (G09-P18).
- **Narrow:** two 11.5px text buttons beside an Expanded column. On a phone the column is about 150px, so the meta line wraps into several lines. Risky but it does not overflow.
- **Design system:** old. Hard-coded `fontSize: 13`, `11`, `TextStyle(fontSize: 11.5)` ×2.

### G09-S3 ALSO ON FILE line
- **Where:** booking_documents_panel.dart:175 `_FileLine`.
- **Shows:** a file icon, the file name (ellipsised), and 'Open' (:192-196).
- Loose files are named after the file because the upload never asks for a name (G09-P19). Superseded loose files are hidden by `looseDocuments` (booking_documents.dart:159-162), but nothing in the UI can supersede a loose file: the line has only 'Open' (G09-P42, added on verification).
- **Design system:** old.

### G09-S4 Upload a document (system file chooser 'Images & PDF')
- **Where:** booking_documents_panel.dart:207 `uploadBookingDocument`.
- **Reached from:** 'Upload', 'Replace' or 'Upload another document'.
- **Flow:**
  1. `openFile` with the type group 'Images & PDF' (png/jpg/jpeg/webp/pdf) (:216-219). If the user cancels, it returns silently.
  2. Size check: over 600 KB (`kBookingDocMaxBytes`, booking_documents.dart:33) shows a red toast: '${file.name} is N KB. The limit is 600 KB — photograph the page rather than scanning it, or reduce the quality.' (:224-229). Good.
  3. The MIME type is guessed from the extension (:232-239).
  4. `runGuarded` → `BookingDocRepo.upload`, a batch that writes the metadata doc, blob/main and a timeline 'Document uploaded', and merges `supersededAt` onto the previous file (booking_documents.dart:198-247).
  5. Toast on denial: 'Uploading a booking document needs "bookings.update".' Toast on success: '${file.name} saved.' or '${file.name} saved. The previous version is kept.' (:254-257). Any other error: 'Failed: <raw>' (runGuarded).
  6. `pushNotification` with event 'booking.docs' to the department and the assignee (:263-275). This is unguarded (G09-P20).
- **Loading/progress:** none. Buttons stay active during the encode and write (G09-P5).
- **Destructive:** 'Replace' does not delete; the old file is kept. No confirm is needed.
- **Narrow:** OS dialog, fine.
- **Design system:** old (`cc.error` toast).

### G09-S5 Document viewer (dialog titled with the file name)
- **Where:** booking_documents_panel.dart:281 `viewBookingDocument`, showDialog at :296.
- **Flow:**
  - Fetches the blob first, with no indicator (:285-293).
  - On failure it shows the toast 'Could not open it: $e' (:290), which is raw.
  - Then a `Dialog` shows: the file name (`AppType.h3`); a meta line of label · 'N KB' · uploader email; either an image in an `InteractiveViewer` (pinch/scroll zoom), **or for a PDF only `Icon(Icons.picture_as_pdf_outlined, size: 44)`** (:318-322); and 'Close' (:324-326).
- **Primary action:** 'Close'. A PDF has **no way to be opened** (G09-P1, blocker). The comment at :278-280 says a PDF "is offered as a card", but the card has no action.
- **Empty:** if the blob is missing, `data` is '' and the dialog shows the PDF icon. Nothing says the file is missing (G09-P41, added on verification).
- **Narrow:** the default Dialog insets are fine. The image is Flexible.
- **Design system:** old.

### G09-S6 Booking CRM > Calendar
- **Where:** booking_calendar_view.dart:20 `BookingCalendar`.
- **Reached from:** the 'List' | 'Calendar' SegmentedButton on the Booking CRM header (admin_booking_crm.dart:298-313). Shown at admin_booking_crm.dart:342 with the department-scoped `mine`.
- **Who:** anyone with Booking CRM access.
- **Layout:** toolbar (S7), chips (S8), then the grid (S9) or the day list (S10). Month view is the default (:29).
- **Data:**
  - Events come from `calendarEvents` (booking_calendar.dart:168): service start ('<startLabel> — <service>', e.g. 'Check-in — Hotel'), service end, each deadline (its kind label), and each task due date.
  - Cancelled and on-hold bookings give nothing (booking_calendar.dart:96).
  - Waived tasks are skipped. Done tasks are shown struck through.
- **Loading:** none of its own. The parent shows `AsyncSection` until the first value (admin_booking_crm.dart:234-241).
- **Empty:** a blank grid (G09-P23).
- **Error:** handled by the parent.
- **The loaded-window limit is not stated** (G09-P10).
- **Narrow:** breaks for practical use (G09-P8).
- **Design system:** old.

### G09-S7 Calendar toolbar
- **Where:** booking_calendar_view.dart:56 `_header`, a `Wrap`.
- **Controls:**
  - SegmentedButton 'Day' / 'Week' / 'Month' (labels from booking_calendar.dart:194-196).
  - IconButton tooltip 'Previous' (chevron_left) and IconButton tooltip 'Next' (chevron_right).
  - Range title (`spanTitle`: 'Wed 3 December 2026', '1–7 December 2026', or 'December 2026').
  - TextButton 'Today'.
  - Grey text '$count events loaded' (:88). The count covers all dates, not the visible range (G09-P22).
  - InfoHint: 'One booking puts several events on the calendar — a departure, each check-in and check-out, every deadline and every task due date. Cancelled and on-hold bookings show nothing.' (:90-94).
- **Narrow:** Wrap, ok.

### G09-S8 Event-type chips
- **Where:** booking_calendar_view.dart:99 `_legend`.
- **Controls:**
  - Four `FilterChip`s with coloured dots: 'Service starts' (`cc.ink500`), 'Service ends' (`cc.textTertiary`), 'Deadline' (`cc.error`), 'Task due' (`cc.gold700`) (:286-291).
  - Selecting chips narrows the calendar to only those kinds.
  - 'Show everything' (TextButton) appears when any chip is selected and clears them (:115-119).
- **Problems:** the chips double as a legend and a filter (G09-P21). The colours drawn are overridden by urgency (G09-P6).
- **Narrow:** Wrap, ok.

### G09-S9 Month / week grid with event chips
- **Where:** booking_calendar_view.dart:123 `_grid`, :168 `_cell`, :205 `_chip`.
- **Header row:** day names 'Mon'…'Sun' (Monday first).
- **Cells:**
  - Cell width is `box.maxWidth / 7`. Height is `(maxHeight-26)/rows` clamped between 96 and 320 (:130-154).
  - Today has a gold border. Days from other months use the paper colour.
  - Each event is a one-line chip: '<customer or booking no.> · <title>', 10.5px, ellipsised. The left bar colour comes from `_eventColour`, and done events are struck through (:224-236).
  - Each chip has a Tooltip (hover only) with the title, customer · booking number and detail (:211-214).
  - Tapping a chip calls `showBookingDetail` (:210).
- **Overflow:** a cell's events scroll inside it with no '+N more' (G09-P9). The comment at :131-132 promises a "+3" that does not exist.
- **Empty:** blank cells (G09-P23).
- **Narrow:** at 390px the cells are about 50px wide and the chips are unreadable (G09-P8). **Breaks.**

### G09-S10 Day list
- **Where:** booking_calendar_view.dart:244 `_dayList`.
- **Empty (designed):** `EmptyState` with 'Nothing on this day' / 'No service starts, no deadline and no task falls here.' (:246-250).
- **Rows:** an `AdminPanel` with a `ListTile`. Each row has:
  - a 4px colour bar;
  - the title at 14px, struck through if done;
  - a subtitle 'HH:MM <tzLabel> · customer · booking no. · detail' (:270-276). The time is the browser-local time but the label is the event's own zone (G09-P7);
  - a trailing `StatusPill(kind.label)`.
- **Tap:** opens the booking.
- **Narrow:** ok.

### G09-S11 COSTING & PROFIT (panel in the booking detail)
- **Where:** booking_costing.dart:49 `BookingCostingPanel`.
- **Reached from:** booking detail, rendered only when `canSeeBookingCosts(me)` (booking_detail.dart:97-99). That means the Accounts department, or the `accounts.costing` permission. The InfoHint calls this 'View & manage costing'.
- **Who edits:** `canManage` = bookings.update.
- **Purpose:** what the booking cost and the gross profit. "Nothing here posts" (header comment :10-13).
- **Primary action:** 'Add a cost' (TextButton.icon, :89-94) → S12.
- **Data shown:**
  - Eyebrow 'COSTING & PROFIT' with the InfoHint: 'Only staff with "View & manage costing" see this panel at all. Nothing here posts to the ledger — the invoice does that. These figures decide the margin the owner reads, not the books.' (:84-87).
  - 'PER SERVICE' (9px eyebrow): '<service> · <supplier or —>' and 'PKR <int>' for every component, including cancelled ones (:99-110).
  - 'OTHER COSTS' with the InfoHint 'A courier, a bank charge, an internal expense, or a correction when a supplier's final invoice did not match the quote.' Each line can have an X IconButton, tooltip 'Remove this cost' (:176-182). Empty state: 'None recorded.' (:124).
  - Three figures:
    - 'SELLING' 'PKR n', captioned 'from invoice <no.>' or 'estimate — no invoice yet';
    - 'TOTAL COST';
    - 'GROSS PROFIT' with '<pct>%', green or red (:142-151).
  - A loss warning: 'This booking is being sold below what it cost. That is either a mistake in the figures or a loss somebody decided to take — worth knowing which.' (:155-159).
- **Actions:**
  - 'Add a cost' → S12 → `_write` → `BookingRepo.save(b.copyWith(otherCosts: …))`. That is a Firestore set/merge of the whole booking, plus the timeline entry 'Booking updated'.
  - X 'Remove this cost' → `_removeCost` immediately (:136-138, :210-214). **No confirm** (G09-P2).
- **Loading:** none. Invoices come from `bookingMoneyProvider` and are `value ?? []`, so while they load Selling is shown as the estimate, captioned 'estimate — no invoice yet' (G09-P37, added on verification).
- **Error:** a failed save shows the toast 'Failed: <raw>' (runGuarded).
- **Feedback:** none on success (G09-P24).
- **Amounts:** no thousands separators (G09-P26).
- **Narrow:** the header Row with a Spacer and the 'Add a cost' button overflows at 390px (G09-P27: about 330px of content in about 230px).
- **Design system:** old. Several `fontSize:` overrides (9, 9, 9, 15, 10).

### G09-S12 Add a cost
- **Where:** booking_costing.dart:225 `_CostLineDialog` (AlertDialog, width `dialogWidth(context, 400)`).
- **Fields:**
  - 'What was it for *' (hint 'Courier, bank charge, supplier correction', autofocus).
  - 'Paid to'.
  - 'Amount (PKR) *' (helper text 'A negative amount records a refund or a correction downwards.').
- **Validation:** on submit only. `int.tryParse`, so '12,000' and decimals are rejected (G09-P25). The error appears as a red line under the form: 'A cost needs a description and a whole number of rupees. An unnamed figure in a margin is a figure nobody can check.' (:288-290).
- **Buttons:** 'Cancel' (TextButton) and 'Add' (FilledButton). There is no saving state; the write happens after the dialog closes.
- **Narrow:** dialogWidth clamps, ok.
- **Design system:** old.

### G09-S13 Booking reports (dialog)
- **Where:** booking_reports_panel.dart:34 `showBookingReports`, :41 `_BookingReportsDialog`. A `Dialog` with `dialogWidth(context, 1100)` and 86% of the screen height.
- **Reached from:** 'Reports' (OutlinedButton.icon) on the Booking CRM header (admin_booking_crm.dart:315-318).
- **Count:** 27 reports (12 operations, 7 money, 8 by service); 20 for staff without costing.
- **Who:** everyone with Booking CRM access. Bookings come from `myBookingsProvider` (department-scoped). Cost reports are hidden unless `bookingCostsVisibleProvider`. A requested cost report is swapped for the first non-cost one (:65-67).
- **Header:** 'Booking reports' (`AppType.h2Page`) with the subtitle 'Run over the N bookings loaded in this console, within your department.' (:99-104). The close X IconButton has **no tooltip** (:108-111).
- **Body:** a `DualPane`. On narrow screens the picker sits on top in a 220px box and the body goes below.
- **Loading:** none. Invoices are `value ?? []` (G09-P15).
- **Error:** silent for invoices. Export failure shows 'Failed: <raw>'.
- **Narrow:** risky (G09-P35).
- **Design system:** old.

### G09-S14 Report picker
- **Where:** booking_reports_panel.dart:128 `_picker`.
- **Groups:**
  - **'OPERATIONS':** 'All bookings', 'Upcoming travel', 'Flight departures', 'Hotel check-ins', 'Hotel check-outs', 'Visa status', 'Pending bookings', 'Overdue tasks', 'Awaiting supplier confirmation', 'Completed bookings', 'Ticketing time limits', 'Free-cancellation deadlines'.
  - **'MONEY':** 'No invoice raised', 'Refunds owed', 'Cancelled bookings', plus for costing staff 'Profit and margin — per booking', 'Profit by service', 'Profit by day', 'Profit by month'.
  - **'BY SERVICE':** one '<Service label> bookings' per spec key except hajj. This gives 'Air ticket bookings' ×2, 'Hotel bookings', 'Visa bookings', 'Umrah package bookings', 'Tour bookings', 'Transport bookings' and 'Other service bookings' (G09-P12).
- The selected row has a gold background and bold text (:166-183). There is no other indicator.

### G09-S15 Report preview and export
- **Where:** booking_reports_panel.dart:185 `_body`, :268 `_preview`.
- **Header:** the report title (`AppType.h3`) and its blurb, plus the `FilterDropdown` 'Booked' with the options 'Any time', 'Booked today', 'Booked this week', 'Booked this month' and 'Booked last month'. These render as 'Booked: Booked today' (G09-P32).
- **Toolbar:**
  - 'N rows' in gold, with an InfoHint: 'Reports run over the bookings currently loaded in the console (the newest 300 by default — "Load more" on the list widens it), and only over the departments you can see.' (:225-229).
  - OutlinedButton 'Excel / CSV' (:232-241), which produces an .xlsx file.
  - FilledButton 'PDF' (:243-251), which produces a branded PDF and opens the print/save dialog.
  - Both are disabled when the table is empty or `_busy`. There is no spinner and no success message (G09-P30).
- **Preview:** a `DataTable` inside two-way scrolling, up to 60 rows (`kReportPreviewRows`). Then: 'Showing the first 60 of N. The export contains all of them.' (:305-307).
- **Columns:**
  - Default report: 'Booking', 'Customer', 'Phone', 'Service(s)', 'Status', 'Department', 'Assigned', 'Travel', 'Return', 'Days', 'Ready', 'Open work', 'Overdue', 'Awaiting supplier', 'Request', 'Invoice' (booking_reports.dart:399-403).
  - Margin report: 'Booking', 'Customer', 'Service(s)', 'Department', 'Travel', 'Selling', 'Cost', 'Margin', 'Margin %', 'Invoice', 'Invoiced', 'Received', 'Outstanding'.
  - Profit-by reports: '<Service(s)|Day|Month>', 'Bookings', 'Selling', 'Cost', 'Profit', 'Margin %', with a 'TOTAL' row.
  - Cancellation reports: 'Booking', 'Customer', 'Phone', 'Service(s)', 'Cancelled on', 'By', 'Reason', 'Supplier penalty', 'Refund owed', 'Refund paid', 'Still owed'.
  - Service reports: the columns come from the spec.
- **Empty (designed):** `EmptyState` 'Nothing in this report', '<blurb> Nothing currently matches — which for most of these is the state to aim for.' (:256-261, G09-P31).
- **Narrow:** the inner `Row` uses Expanded plus two buttons. The comment explains why, and the guard is satisfied. The table scrolls horizontally. Risky because of the limited height.

## UX problems

| ID | Sev | Category | Screen | Where | Quote | What a new staff member experiences | Fix |
|---|---|---|---|---|---|---|---|
| G09-P1 | blocker | navigation-dead-end | S5 | booking_documents_panel.dart:321 | `child: Icon(Icons.picture_as_pdf_outlined, size: 44),` | 'Open' on a PDF shows an icon and 'Close'. The PDF cannot be seen, downloaded or printed. | Real PDF preview, or 'Open in new tab' / 'Download' from the same blob. |
| G09-P2 | blocker | destructive-confirm | S11 | booking_costing.dart:137 | `? () => _removeCost(context, ref, b, i)` | One click on the X deletes a cost line. There is no confirm and no undo, and the timeline says only 'Booking updated'. | Confirm naming the line and amount; timeline detail; undo toast. |
| G09-P3 | major | loading-state | S1 | booking_documents_panel.dart:43 | `final docs = async.value ?? const <BookingDocument>[];` | While loading or after an error, every document shows as missing ('4 MISSING'), which invites duplicate uploads. | Skeleton until loaded; explained error instead of the checklist. |
| G09-P4 | major | navigation-dead-end | S2 | booking_documents_panel.dart:145 | `'${s.history.length} earlier version'` | '1 earlier version' cannot be opened, although the trail is the promise of the panel. | A 'Show earlier versions' disclosure with Open. |
| G09-P5 | minor (severity corrected: was major) | feedback | S4 | booking_documents_panel.dart:241 | `final ok = await runGuarded(` | No progress while the file encodes and writes; only the toast at the end. Re-clicking and re-picking the file stores it twice (one copy then hidden). | 'Uploading…' row state with buttons disabled. |
| G09-P6 | major | status-clarity | S9 | booking_calendar_view.dart:296 | `e.tier == AlertTier.critical \|\| e.tier == AlertTier.high` | Gold means 'Task due' but also unconfirmed starts. Red means 'Deadline' but also overdue tasks. The legend lies. | One colour per type plus a separate urgency marker. |
| G09-P7 | major | status-clarity | S10 | booking_calendar_view.dart:257 | `final l = e.at.toLocal();` | A 23:59 Makkah deadline reads '01:59 AST'. | Show the time in the event's zone, or label local time as PKT. |
| G09-P8 | major | responsive | S9 | booking_calendar_view.dart:130 | `final cellW = box.maxWidth / columns;` | On a phone the cells are about 50px and the chips are cut to 'Ahm…'. The details are only in a tooltip (hover or long-press); a tap opens the whole booking. (wording corrected) | Agenda list under tablet width. |
| G09-P9 | major | status-clarity | S9 | booking_calendar_view.dart:195 | `: ListView.builder(` | Extra events scroll invisibly inside a 96px cell. | Cap the chips and show '+N more'. |
| G09-P10 | major | status-clarity | S6 | booking_calendar_view.dart:93 | `'every task due date. Cancelled and on-hold bookings show '` | Bookings outside the loaded 300 are absent from the calendar and nothing says so. | State the window and offer 'Load more', or load by date range. |
| G09-P11 | major | consistency | S11 | booking_costing.dart:68 | `final sell = money.hasInvoice ? money.invoicedPkr : b.sellPkr;` | The panel profit uses the tax-inclusive invoice total; the report uses the net figure. Two profits for one booking. | One labelled basis everywhere (a business decision). |
| G09-P12 | major | consistency | S14 | booking_reports.dart:302 | `title: '${e.value.label} bookings',` | 'Air ticket bookings' is listed twice. | Unique titles per service kind. |
| G09-P13 | major | status-clarity | S15 | booking_reports.dart:485 | `'Selling', 'Cost', 'Margin', 'Margin %', 'Invoice', 'Invoiced',` | 'Invoiced' is net and 'Outstanding' is gross, so the columns don't add up. | Rename 'Invoiced' to 'Revenue (net of tax)' or add the gross figure. |
| G09-P14 | major | status-clarity | S14 | booking_reports.dart:251 | `'One row per service — what each line of business sold, what '` | 'Profit by service' gives one row per combination ('Hotel, Visa'). | Fix the description, or split per service (a business decision). |
| G09-P15 | major | error-state | S15 | booking_reports_panel.dart:70 | `ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];` | Money reports silently use estimates and 0 received while invoices load or after they fail. | A loading/error band, with export disabled until invoices load. |
| G09-P16 | minor | error-state | S5 | booking_documents_panel.dart:290 | `'Could not open it: $e'` | No loading cue. A raw exception on failure. | Open the viewer at once with a loader; plain message plus Retry. |
| G09-P17 | minor | error-state | S1 | booking_documents_panel.dart:69 | `Text('Could not load the documents: ${async.error}',` | A raw error above an "all missing" list. | Explained error plus Retry. |
| G09-P18 | minor | label-jargon | S2 | booking_documents_panel.dart:143 | `s.current!.uploadedBy,` | The uploader shows as an email with no date. | Name plus date. |
| G09-P19 | minor | form-validation | S4 | booking_documents_panel.dart:94 | `booking: booking, slot: '', label: '', componentId: ''),` | Loose files are listed by their camera file name. | Ask for a short name. |
| G09-P20 | minor | error-state | S4 | booking_documents_panel.dart:263 | `await pushNotification(` | If the notification fails, the failure is silent. | Guard it and warn quietly. |
| G09-P21 | minor | consistency | S8 | booking_calendar_view.dart:102 | `FilterChip(` | The legend chips act as "show only" filters. | Separate the legend from a 'Show:' filter. |
| G09-P22 | minor | status-clarity | S7 | booking_calendar_view.dart:88 | `Text('$count ${count == 1 ? "event" : "events"} loaded',` | The count is for all dates, not the visible range. | Count the visible range. |
| G09-P23 | minor | empty-state | S9 | booking_calendar_view.dart:193 | `? const SizedBox.shrink()` | An empty month is a blank grid. | 'Nothing scheduled this week'. |
| G09-P24 | minor | feedback | S12 | booking_costing.dart:221 | `context, () => repo.save(b.copyWith(otherCosts: lines)));` | No saving state and no 'Cost added'. | Toasts plus a saving state. |
| G09-P25 | minor | form-validation | S12 | booking_costing.dart:286 | `final amount = int.tryParse(_amount.text.trim());` | '12,000' is rejected with a generic message, and only on submit. | Inline per-field validation; accept separators. |
| G09-P26 | minor | other | S11 | booking_costing.dart:175 | `Text('PKR $pkr', style: AppType.bodySmall()),` | 'PKR 1245000'. | Shared PKR formatter, right-aligned. |
| G09-P27 | minor | responsive | S11 | booking_costing.dart:88 | `const Spacer(),` | At 390px the header needs about 330px ('COSTING & PROFIT' eyebrow ~185px with letter-spacing 3, the hint, 'Add a cost' ~120px) in about 230px, so it overflows and 'Add a cost' is clipped. (wording corrected with measured widths) | Wrap, or put the action on its own line. |
| G09-P28 | minor | accessibility-contrast | S13 | booking_reports_panel.dart:109 | `icon: const Icon(Icons.close),` | The close X has no label. | Tooltip 'Close'. |
| G09-P29 | minor | label-jargon | S15 | booking_reports_panel.dart:234 | `label: const Text('Excel / CSV'),` | The button says CSV but the file is .xlsx. | 'Excel'. |
| G09-P30 | minor | feedback | S15 | booking_reports_panel.dart:314 | `setState(() => _busy = true);` | The buttons just grey out, there is no success message, and failures are raw. | Spinner, success toast, plain failure message. |
| G09-P31 | minor | empty-state | S15 | booking_reports_panel.dart:259 | `message: '${_report.blurb} Nothing currently matches — '` | "State to aim for" is shown on an empty 'All bookings'. | A neutral or per-report empty message. |
| G09-P32 | minor | label-jargon | S15 | booking_reports_panel.dart:203 | `label: 'Booked',` | 'Booked: Booked this month'. | Rename to 'Period'. |
| G09-P33 | minor | label-jargon | S15 | booking_reports.dart:401 | `'Assigned', 'Travel', 'Return', 'Days', 'Ready', 'Open work',` | Terse columns, 'yes'/'no', emails, raw numbers. | Plain headers; formatted values in the preview. |
| G09-P34 | minor | status-clarity | S13 | booking_reports_panel.dart:101 | `'Run over the ${bookings.length} bookings loaded '` | Accounts and Admin are told 'within your department'. | 'within the departments you can see'. |
| G09-P35 | minor | responsive | S15 | booking_reports_panel.dart:202 | `FilterDropdown<ReportPeriod>(` | On a phone the dropdown squeezes the title, and the table is pushed below a 220px picker. | Stack vertically; picker as a select. |
| G09-P36 | minor | accessibility-contrast | S11 | booking_costing.dart:83 | `'Only staff with "View & manage costing" see this '` | Essential rules are hidden in 'i' tooltips that open only on hover or long-press (5 InfoHints across these files). (wording corrected) | Visible helper text for essentials. |
| G09-P37 [added on verification] | major | status-clarity | S11 | booking_costing.dart:146 | `'estimate — no invoice yet'` | Shown whenever no live invoice is found: while invoices load, when the invoice was cancelled, and when it is older than the newest 250. Accounts read 'no invoice yet' on a booking with an invoice number. | Name the case ('Invoice cancelled', 'Invoice not loaded', 'Loading…'); never 'no invoice yet' when an invoice number exists. |
| G09-P38 [added on verification] | minor | label-jargon | S15 | booking_reports.dart:243 | `'Where an invoice exists its total is the selling figure.'` | The margin report says the invoice TOTAL is Selling, but it uses revenue net of tax (:654-656). A row checked against the invoice is lower by the tax with no explanation. | Say 'invoice amount before tax', or add a Tax column. Wording only. |
| G09-P39 [added on verification] | major | navigation-dead-end | S15 | booking_reports_panel.dart:227 | `the list widens it), and only over the departments` | The hint promises "Load more" on the list widens the reports. The button is labelled 'Load older (showing the newest 300)' (admin_booking_crm.dart:446) and is drawn only when the department-scoped count reaches 300 (`_loadOlder(mine.length)`, :372/:437), so most department users never get it: their reports and calendar cannot reach older bookings. | One shared 'Showing bookings updated since <date> · Load older' control, shown whenever the raw window is full. Keep the test-pinned literal or update the test. |
| G09-P40 [added on verification] | minor | label-jargon | S15 | booking_reports.dart:410 | `[for (final c in b.components) bookingSpecFor(c.kind).label]` | 'hajj' uses kUmrahSpec (booking_spec.dart:578), so a Hajj booking reads 'Umrah package' in reports, costing, document slots and calendar titles. | Own label for Hajj (a spec decision). |
| G09-P41 [added on verification] | minor | error-state | S5 | booking_documents_panel.dart:295 | `final isImage = data.startsWith('data:image');` | A missing stored file opens the viewer with the PDF icon, as if it were a PDF. Nothing says it is missing. | 'This file could not be found' state. |
| G09-P42 [added on verification] | minor | navigation-dead-end | S3 | booking_documents_panel.dart:192 | `child: const Text('Open', style: TextStyle(fontSize: 11.5)),` | An 'ALSO ON FILE' line has only 'Open'. A file uploaded there by mistake can never be replaced or marked wrong. | 'Replace' (supersede) on loose files; still never delete. |

## Business-logic flags (not UX fixes)

1. **booking_costing.dart:68:** the panel's Selling is `money.invoicedPkr`, which is the invoice **totalPkr**, including tax (booking_providers.dart:144). The reports use **revenuePkr**, which is net of tax (booking_reports.dart:654). The two profits disagree.
2. **booking_costing.dart:210-214:** removing a cost line deletes it. The timeline gets only 'Booking updated'. This contradicts the house rule in booking_documents.dart:17-18 that "nothing in this system deletes".
3. **booking_costing.dart:103-108 and booking_crm.dart:856:** cancelled components are listed and counted in Total cost and margin, without any mark.
4. **booking_calendar.dart:99-143:** calendar events include cancelled components of live bookings. docSlots skips them (booking_documents.dart:137).
5. **booking_calendar_view.dart:257-272 and booking_reports.dart:471:** a local clock time is printed with a foreign zone label (tzLabel). See the intent at booking_crm.dart:253-254.
6. **booking_reports.dart:298-307:** hajj is excluded from the per-service reports, so hajj components appear in none. 'groupTicket' produces a second report titled 'Air ticket bookings'.
7. **booking_reports.dart:150-154:** 'Flight departures' counts only kind 'flight', not 'groupTicket'.
8. **booking_reports.dart:373-378:** 'Profit by service' groups by the combination of services, not by service.
9. **booking_reports.dart:276-295:** the ticketing and free-cancel reports include deadlines that have already passed, although their blurbs say 'still ahead'.
10. **booking_reports.dart:483-512:** in the margin report, Invoiced is net while Received and Outstanding are gross. This is deliberate, but confusing.
11. **booking_reports_panel.dart:68-70:** reports run over the newest 300 bookings by updatedAt and the newest 250 invoices. A booking whose invoice is older falls back to the estimate silently.
12. **booking_reports.dart:96-99:** bookings with no createdAt are only in 'Any time'. This is intentional.
13. **booking_reports.dart:163-167:** the check-in/out windows use 24-hour `inDays`, not local days. `inDays` truncates, so a check-in 3 hours ago still counts and one 14 days 20 hours away is also included: 'within 14 days' really means up to just under 15. (corrected on verification)
14. **booking_documents.dart:33:** the 600 KB cap exists because of base64 in Firestore. It is an infrastructure rule.
15. **booking_reports_panel.dart:51-52:** an unknown report id falls back to 'All bookings', and a cost report requested by non-costing staff is silently swapped.
16. **booking_spec.dart:578 [added on verification]:** 'hajj' maps to kUmrahSpec, so every spec-derived label calls a Hajj component 'Umrah package' (and hajj has no per-service report).
17. **booking_reports.dart:242-243 [added on verification]:** the margin blurb (and the `_profitBy` comment at :523-525) say the invoice "total" is Selling; the figure is revenuePkr, net of tax. The rule is deliberate and pinned; the wording contradicts it.
18. **booking_reports.dart:385 [added on verification]:** bookings with no createdAt group as 'Undated' in Profit by day/month, and the newest-first string sort (:550) puts 'Undated' above every dated row.
19. **admin_booking_crm.dart:437-438 [added on verification]:** 'Load older' compares the department-scoped count with the raw 300 window, so department users rarely see it; the reports hint and the calendar depend on it. Outside this group's files.

## Must-keep behaviours found here

- **Documents never delete.**
  - Replacing a file supersedes it and keeps the history (booking_documents.dart:242-245).
  - Tests pin the absence of `.delete()` in booking_documents.dart and of `.delete(` and 'remove document' in booking_documents_panel.dart (test/booking_documents_test.dart:184-196). (corrected on verification)
- **Slots are derived from the specs, per component** (booking_documents.dart:133-156). Tests in booking_documents_test.dart pin `missingDocuments` text such as 'Air ticket: Passport copy — …'.
- **The bytes are split into blob/main** (test pins `collection('blob')` and no `'dataUri'` in the metadata).
- **Client-side 600 KB check and message** (booking_documents_panel.dart:223-230).
- **`BookingDocumentsPanel(` stays in booking_detail.dart** (test, line 250).
- **Calendar:**
  - The view uses only `calendarEvents(`.
  - It must not contain `.deadlines`, `.tasks`, `startAt`, `endAt` or `confirmedBookingsProvider`.
  - `_grid(` occurs exactly 2 times.
  - `showBookingDetail(` occurs exactly 2 times.
  - admin_booking_crm.dart keeps `BookingCalendar(bookings: mine)` and `label: Text('Calendar')`.
  - (test/booking_calendar_test.dart:349-382)
- **Calendar titles and dates:** event titles such as 'Check-in — Hotel', 'Departs — Air ticket' and 'Returns — Air ticket' (test lines 85-88), and the spanTitle formats, e.g. '31 August – 6 September 2026'.
- **Costing:** the panel is shown only when `canSeeBookingCosts`; it never posts to the ledger.
- **Reports:**
  - `buildBookingReport(` is called exactly once in the panel.
  - The panel uses `table.headers` and `table.rows`, the exporter import, `exportSheet(` and `exportPdf(`.
  - It uses `myBookingsProvider` and not `confirmedBookingsProvider`.
  - The InfoHint keeps the literal `"Load more"`.
  - No 'TODO', 'Placeholder' or 'is coming' (test/booking_reports_test.dart:495-520; test/booking_lens_test.dart:350-361, 431-446).
  - admin_booking_crm.dart keeps `showBookingReports(context)`.
- **Money rules** in booking_reports.dart:642-684 (test/booking_reports_outstanding_test.dart).
- **Preview cap of 60 rows** with its note; dated export filenames; the PDF note line.
- **[added on verification]** Exports disabled when the table is empty or busy: the literal `table.isEmpty || _busy` is test-pinned (test/booking_reports_test.dart:524-526).
- **[added on verification]** The four profit reports declare `needsCosts`; no operational report does; no non-cost report has a Cost/Margin/Margin %/Profit column (test/booking_costs_test.dart:99-135).
- **[added on verification]** `kBookingDocMaxBytes == 600 * 1024` is test-pinned.
- **[added on verification]** A negative cost line is a correction, not an error (test/booking_costs_test.dart:165); the dialog's helper text says so.
- **Not in these files:** the PDF theme selection, the Urdu/English pre-print gate, voucher picker, autosave drafts, the list KPI strip and per-row actions. The reports PDF uses `exportPdf`, which does **not** pass through print_language.dart.

## Backend contract touched

No `POST /admin/gateway` action is called from these files (`grep gateway|AdminApi` gives 0 hits).

| Kind | Name | Where |
|---|---|---|
| firestore-read | confirmedBookings/{n}/documents (stream) | booking_documents.dart:175-179 |
| firestore-write | confirmedBookings/{n}/documents/{id} (batch) | booking_documents.dart:212 |
| firestore-write | …/documents/{id}/blob/main | booking_documents.dart:225 |
| firestore-write | confirmedBookings/{n}/timeline 'Document uploaded' | booking_documents.dart:230-241 |
| firestore-write | …/documents/{prev} merge supersededAt | booking_documents.dart:243-244 |
| firestore-read | …/blob/main get | booking_documents.dart:251-253 |
| firestore-write | notifications + notificationOutbox (event booking.docs) | booking_documents_panel.dart:263 |
| firestore-write | confirmedBookings/{n} set-merge of the whole booking (BookingRepo.save) + timeline 'Booking updated' | booking_costing.dart:219-221 |
| firestore-read | invoices (bookingMoneyProvider / invoicesProvider, newest 250) | booking_costing.dart:63; booking_reports_panel.dart:70 |
| firestore-read | confirmedBookings (myBookingsProvider, newest 300) | booking_reports_panel.dart:68 |
| other | file_selector openFile | booking_documents_panel.dart:219 |
| other | exportSheet (.xlsx) / exportPdf (branded PDF) | booking_reports_panel.dart:237, :248 |

## Design-system usage (my 7 files only)

Commands were run from `lib/features/admin` with `F="booking_documents_panel.dart booking_documents.dart booking_calendar.dart booking_calendar_view.dart booking_costing.dart booking_reports.dart booking_reports_panel.dart"`, then `grep -c -- "<pattern>" $F` summed per pattern:

| Pattern | Count | Per file |
|---|---|---|
| `Color(0x` | 0 | — |
| `Colors.` | 0 | — |
| `cc.` (older palette) | 44 | docs_panel 12, calendar_view 13, costing 11, reports_panel 8 |
| `AdminColors.` | 0 | — |
| `fontSize:` literals | 16 | docs_panel 6, calendar_view 2, costing 5, reports_panel 3 |
| `TextStyle(` | 3 | docs_panel 3 (all `TextStyle(fontSize: 11.5)`) |
| `AppType.` | 37 | docs_panel 9, calendar_view 7, costing 11, reports_panel 10 |
| `GoogleFonts.` | 0 | — |
| ElevatedButton / FilledButton / OutlinedButton / TextButton | 0 / 2 / 1 / 9 | — |
| `IconButton(` | 4 | 3 with a tooltip; the reports close X has none |
| `SnackBar(` | 2 | plus 3 `runGuarded(` which raise SnackBars |
| `AlertDialog(` | 1 | costing; plus 2 raw `Dialog(` (viewer, reports) |
| Circular/LinearProgressIndicator | 0 | — |
| skeleton / shimmer | 0 | — |
| Shared components | — | `AdminPanel` 4, `InfoHint` 5, `StatusPill` 3, `EmptyState` 2, `FilterDropdown` 1, `DualPane` 1, `dialogWidth` 2, `runGuarded` 3; `AppSpace.` 31, `AppRadius.` 1 |

Everything here is the older console system. Nothing uses the Mavens Live `AdminColors`/`AdminSpacing` tokens. Commit 6f3fb05 ("Mavens Live redesign: responsive booking reports panel") only added `DualPane`.

## Redesign recommendations

**Pattern A: "record cards inside the booking" (S1-S3, S11).** The documents checklist and the costing panel should become two cards in the same booking-detail layout. Each card has:
- a header with a title, a one-line visible explanation (replacing the InfoHints), a status/KPI summary, and **one** card action ('Upload document' / 'Add a cost');
- a skeleton on first load, and an explained error with Retry;
- rows built from one shared list-row component (status icon, title, meta line with a person's name and date, trailing action).

For documents:
- The row's single button follows its state (Upload → Replace).
- A 'Versions (n)' disclosure lists the superseded files with Open.

For costing:
- Three KPI tiles (Selling with its basis caption, Total cost, Gross profit and %).
- Formatted PKR, right-aligned.
- Remove sits behind a confirm dialog that names the line and amount, followed by an undo toast.
- The same `BookingDocRepo.upload` and `BookingRepo.save` calls.

**Pattern B: "action dialog with a progress state" (S4, S12).**
- Inline field validation and a saving state on the primary button.
- A success toast ('passport.jpg saved. The previous version is kept.', 'Cost added').
- Plain-language failures, keeping the 600 KB message.
- Optional name field for loose uploads.

**Pattern C: "file preview sheet" (S5).**
- Open at once with a loader.
- Show an image preview, or a PDF preview with 'Download' / 'Open in new tab' as the primary action.
- File details, Close. Shareable with any other in-console document viewer.

**Pattern D: "calendar page" (S6-S10).**
- **Toolbar:** a Wrap with the segmented Day/Week/Month, the chevrons around the range title, 'Today', and an event count for the visible range.
- **Filters:** a static legend for the four types plus urgency, and a separate 'Show:' filter.
- **Month cells:** at most 3 chips, then '+N more' → day.
- **Phones (under about 600px):** default to an agenda list (the S10 card) with a compact month strip.
- **Time and window:** times in the event's own zone; a visible note about the loaded window with 'Load more'.
- **Unchanged:** the events still come only from `calendarEvents`, and `_grid` and `showBookingDetail` keep their single definitions, which the tests pin.

**Pattern E: "reports workspace" (S13-S15).**
- **Promote to a full page** inside Booking CRM rather than an 86%-height dialog.
- **Left:** a grouped report list with unique titles and a clear selected state. On phones it becomes a searchable select at the top.
- **Header:** title, one-line description and a 'Period' filter, stacked on phones.
- **Table:** a shared data table with a sticky header, formatted PKR and dates, and plain column names.
- **Primary action:** one 'Download' split button (Excel / PDF) with a spinner and success toast.
- **Money reports:** a band saying "Invoices still loading", with downloads disabled until loaded.
- **Neutral empty state.**
- **Unchanged:** `buildBookingReport` is still called once, through the same `exportSheet`/`exportPdf` and the same PDF design.

The money-basis disagreements (P11, P13, P14) and the report-definition quirks (hajj, groupTicket, past deadlines) need an owner decision first. The redesign must not change the figures on its own.

## Refuted on verification

None. Every one of the 36 original problems was confirmed at its cited line; four were corrected (P5 severity, P8, P27 and P36 wording) rather than refuted.
