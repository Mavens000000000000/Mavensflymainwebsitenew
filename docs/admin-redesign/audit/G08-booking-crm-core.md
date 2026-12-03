# Booking CRM — list, detail, quick add, services — audit

Verified 2026-12-03 by an independent re-read: 0 refuted, 7 corrected, 1 screens added, 6 problems added.

Group G08. Phase 0 (describe today). Read-only on the product; every claim is from the code at the cited `path:line`. Nothing here was run in a browser; where a layout result is worked out from the code rather than seen, it says so.

## Summary for synthesis

**What these screens are for.** The sidebar section **Booking CRM** is the operations board for bookings a customer has committed to: a list with nine count tiles ("what could we miss today"), a pop-up holding one booking in full (alerts, money, services, checklist, documents, customer, history), a one-form "Add booking" dialog, and the dialog that adds or edits one service on a booking.

**Count.** 23 audited surfaces: 1 section, 9 dialogs, 7 panels, 4 widgets, 1 banner, 1 menu. 63 problems: 8 blocker, 33 major, 22 minor. 21 business-logic flags. Every one of the original 57 problems was re-opened at its cited line and stands; none was refuted.

**The six worst problems.**
1. **G08-P1 (blocker)** — a booking's Status can never be changed. The filter offers eight statuses; the only code that moves one (`BookingRepo.setStage`) has no caller. Every booking stays CONFIRMED until cancelled, finished trips keep their overdue tasks on the board, nothing can be put on hold or closed.
2. **G08-P2 (blocker)** — "Raise invoice" does not link the invoice to the booking, and nothing else does either. The MONEY panel keeps saying "No invoice raised yet" and keeps offering the button (a duplicate invoice is one click away); the "Payment outstanding" tile, the Payment filter and the Outstanding column can never show a real payment position.
3. **G08-P3 / G08-P4 / G08-P50 (blocker, blocker, major)** — money typed with a comma is silently saved as 0. A refund of `25,000` in "Cancel this booking?" becomes 0 and can never be corrected; a selling price of `45,000` in the service dialog becomes 0; Add booking at least refuses, but with a message that says the price was not entered.
4. **G08-P5 / G08-P6 / G08-P7 (blocker, blocker, major)** — the three main writes on a booking (save a service, cancel, tick a task) have no error handling and no feedback. The dialog closes first; if the write is refused nothing is shown and what was typed is gone.
5. **G08-P8 (blocker)** — when Add booking is opened from a lead, a second save in the same sitting ("Save & New" / "Save & Duplicate") writes nothing, yet the form shows a green "saved" line for it. Related, added on verification: leaving that form with "Done" after "Save & New" creates the booking but never marks the lead Won (P60).
6. **G08-P20 (blocker; severity corrected: was major)** — the service dialog saves every unanswered dropdown as its first option (Meal plan "Room only", Cabin "Economy", Umrah "Visa included: Yes"), and the server copies those answers into the voucher, which prints Cabin and Meal plan.

Also high, added on verification: "Save & New" clears the customer but keeps the last booking's service details, so the next visa form still holds the previous applicant's passport number (P58); a Super Admin's "Department that works it" opens blank and an unpicked booking is filed under "Super Admin", in no desk's list (P59); a check-out before the check-in is accepted (P61).

Also high: department staff never get the "Load older" button once the agency passes 300 bookings (P9); the booking is a 760px pop-up whose only footer action is the red "Cancel booking" (P31); customer details and assignee are read-only for ever and a wrong service cannot be removed (P32, P33); Hajj is shown as "Umrah package" and the service dropdown lists two pairs of identical names (P17, P18); Add booking overflows its dialog on any window under about 750px (P48, worked out from the code); a long typed form is discarded by X with no question and no draft (P52); developer wording throughout (P13, P16, P34, P35, P42).

**What is already good.** The idea is sound and worth keeping: zero-able tiles ordered by urgency; a "Needs doing" column that states the problem in words; one search box that finds a PNR or a hotel confirmation number; a designed empty state ("Nothing needs attention … This is the state to aim for."); Add booking refuses in sentences and keeps the form open on failure; a persistent "saved 14:02" line instead of a toast; cost and margin properly gated; cancelling asks for the refund and chases it; waiving a task needs a reason; a deleted booking says so instead of spinning. The list has a skeleton and an error state with "Try again".

**Design system.** All four files are 100% the OLDER console system: `cc.*` 74 uses, `AppType.*` 45, `AppSpace.*` 60; zero `AdminColors` / `AdminSpacing` / `AdminRadius` / `AdminShadow`, zero raw `Color(0x…)`, zero `Colors.*`. 16 `fontSize:` overrides (8.5 to 19). 7 `AlertDialog`s — every surface except the list is a Material pop-up.

**Hard constraints touched.**
- Numbering: the booking number `MF-BKG-YYMMDD-NNNNN0` is minted in the browser (`booking_quick_add.dart:620`, `lib/data/doc_numbers.dart:74`) and is the document id. Do not change.
- Backend contract: no `/admin/gateway` action is called from these files. One HTTP endpoint, `POST /admin/booking-voucher/{number}/{componentId}` (409 = not ready). Everything else is direct Firestore on `confirmedBookings` through `BookingRepo`.
- Voucher: per-service voucher button and the shared not-ready dialog (`voucher_action.dart`, audited in G04) — keep.
- Money rule: the Booking CRM posts nothing to the ledger; MONEY is a read-only projection of the invoice (pinned by tests).
- Security rules (not in scope, do not change): cancelling needs `bookings.update` and `bookings.cancel` together (`firestore.rules:915`); the console shows the button on `bookings.cancel` alone.
- Must-keep "list KPI strip" is here (the nine tiles). Per-row Open is here; Edit/Download/Print/WhatsApp/Duplicate do not exist on this list.
- No PDF theme choice and no Urdu/English language gate in these files. No autosave draft exists here (see P52).
- Tests pin many labels and source strings in these files (see Must-keep). `check_toolbars`: three `Row`s with a `Spacer` exist (`booking_detail.dart:350-360`, `:400-412`, `:1041-1054`), each with at most one button today.

## Files covered

| File | Lines | Range read |
|---|---|---|
| `lib/features/admin/admin_booking_crm.dart` | 747 | 1–747 |
| `lib/features/admin/booking_detail.dart` | 1,173 | 1–1173 |
| `lib/features/admin/booking_quick_add.dart` | 678 | 1–678 |
| `lib/features/admin/booking_service_form.dart` | 225 | 1–225 |
| `lib/features/admin/booking_repo.dart` | 358 | 1–358 (context: what each action writes) |
| `lib/features/admin/booking_providers.dart` | 219 | 1–219 (context: streams, scoping, money join) |

Also opened to follow calls and to see what staff really get: `widgets/admin_ui.dart` (StatCard, SectionToolbar, AsyncSection, FilterDropdown, StatusPill, DetailRow, confirmDialog, runGuarded, dialogWidth), `widgets/app_table.dart` 1–1047 (the shared table, peek and export), `lib/data/models/booking_crm.dart` (status, task and deadline names; roll-up), `lib/data/models/booking_spec.dart` (service names and fields), `voucher_action.dart`, `lib/data/admin_api.dart:140–180`, `lib/data/doc_numbers.dart:45–74`, `admin_leads.dart:1605–1662` (lead conversion), `admin_invoices.dart:849–870` (invoice editor signature), `server/app.js:1010–1030` (voucher gate), and the tests `booking_lens_test.dart`, `booking_crm_table_test.dart`, `booking_quick_add_widget_test.dart`, `booking_lifecycle_test.dart`.

Not audited here (other files, reached from these screens): the Calendar view (`booking_calendar_view.dart`), the Reports drawer (`booking_reports_panel.dart`), the costing panel (`booking_costing.dart`), the documents panel (`booking_documents_panel.dart`), the invoice editor.

## Screen inventory

How the section is put together: sidebar entry **Booking CRM** (`admin_dashboard.dart:128–130`, gate `bookings.view`) builds `AdminBookingCrmSection`. No URL per booking: the detail is a dialog opened by booking number.

### G08-S1 Booking CRM
- **Where:** `admin_booking_crm.dart:216`. **Reached from:** sidebar "Booking CRM". **Who:** `bookings.view`; rows are the user's own department's bookings plus any assigned to them, except Super Admin, system admin and the Accounts department who see all (`booking_providers.dart:164–178`). **Purpose:** see every confirmed booking and what needs doing before the customer travels.
- **Primary action:** `Add booking` (filled, plus icon, `:322–331`) — opens G08-S20, then opens the new booking. Staff without `bookings.update` see the text `'View only — changes need "bookings.update".'` in its place (`:333`).
- **Data shown:** title "Booking CRM", subtitle "Every confirmed booking, and what needs doing before the customer travels.", a count pill (all bookings the user can see, `:296`). Then tiles (S2), filters (S3), table (S4).
- **Actions:** segmented toggle `List` / `Calendar` (`:298–313`; Calendar replaces tiles, filters and table with the calendar, which ignores the filters by design, `:338–342`); `Reports` (outlined, opens the reports drawer, `:315–319`); `Add booking`; `Load older (showing the newest 300)` under the table (`:436–450`, widens the window by 300).
- **Loading:** shared skeleton (`AsyncSection`, `:235–242`). **Empty:** see S4. **Error:** "Could not load the booking list" + "A connection problem, not lost data. <exception text>" + `Try again` (`admin_ui.dart:368–382`) — raw exception appended; a permission error gets a plain sentence.
- **Feedback:** none of its own. **Destructive:** none.
- **Narrow (~390px):** header stacks (SectionToolbar switches below 640px). Only the table area scrolls (`:348–349`); header + tile row + five wrapped filters stay fixed above it and take most of a phone screen. Risky.
- **Design system:** old (`cc`, `AppSpace`, `AppType`, shared `admin_ui` components).

### G08-S2 Morning board tiles
- **Where:** `admin_booking_crm.dart:384–428` (`StatCard`, 190px wide each, `admin_ui.dart:47`). **Reached from:** top of the List view. **Purpose:** nine counts; tapping one sets the View.
- **Tiles, in order, as shown (upper-cased by the card):** "DEPARTING TODAY" (red), "TOMORROW" (red), "OVERDUE TASKS" (red), "AWAITING SUPPLIER" caption "no supplier reference yet", "CHECK-INS TODAY", "NEXT 7 DAYS", "PAYMENT OUTSTANDING" caption "no invoice raised", "REFUND OWED" caption "cancelled, not repaid" (red), "READY TO TRAVEL" (green).
- **Actions:** tap a tile → `setState(() => _lens = lens)` (`:394`). No selected state on the tile. "Needs attention" (the default view) and "All bookings" have no tile.
- **States:** counts are computed from the loaded window with no filters applied (`:385`).
- **Narrow:** one horizontal scroll row about 1,780px long, no scrollbar or arrows (`:396–398`). At 1440px beside the 248px sidebar not quite six tiles fit. The row does not drag with a mouse (no scroll-behaviour override anywhere in `lib/`; Flutter's default allows drag by touch and trackpad only), so mouse users need Shift + wheel.
- **Design system:** old.

### G08-S3 Filter row
- **Where:** `admin_booking_crm.dart:455–506`. Five bordered dropdowns, each option printed as "Label: value":
  - `View:` Needs attention · Departing today · Tomorrow · Next 7 days · Check-ins today · Awaiting supplier · Overdue tasks · Payment outstanding · Refund owed · Ready to travel · All bookings (`:39–50`)
  - an (i) tooltip: "This list shows your department's bookings and any assigned to you. "Needs attention" is everything with an overdue task, a supplier who has not confirmed, a confirmation with no reference, a deadline about to pass or a refund still owed — the rest of the views narrow it further." (`:469–474`)
  - `Service:` All + each service kind present (shown only when at least one booking has a service)
  - `Status:` All · Confirmed · Processing · Ready for travel · Travelling · Travel completed · Completed · On hold · Cancelled
  - `Payment:` All · No invoice yet · Nothing paid · Part paid · Paid in full (`:63–68`)
  - `Travel:` Any date · Next 7 days · Next 30 days · Next 90 days · Already travelled · No travel date (`:95–101`)
- **Feedback:** the list re-filters at once. No "Clear filters", no indication which filters are active beyond each dropdown's text. Filters reset when the section is left; the table's search does not.
- **Narrow:** a `Wrap`, so it wraps. OK. **Design system:** old.

### G08-S4 Bookings table
- **Where:** `admin_booking_crm.dart:353–371` (shared `AppTable`), columns `:519–674`.
- **Toolbar (from the shared table):** search box with hint "Booking, customer, PNR, invoice…", a row count ("12 rows" / "3 of 12"), chip "Columns · 4 hidden" (menu of all 12 columns with ticks), `Export` (CSV "mavensfly-bookings-YYYY-MM-DD.csv" of the visible columns and filtered rows; snackbar "Exported N rows and M columns — exactly what is on screen, not the whole list.").
- **Columns shown by default:** "In" (days to travel: a number, "—" or "gone", coloured by urgency), "Customer", "Booking" (number), "Status" (status pill, plus a "READY" pill), "Services" (comma list), "Needs doing" (red text such as "2 overdue: Issue ticket · 1 awaiting supplier · confirmed with no reference · refund PKR 25000 owed · Ticketing time limit PASSED", or "—"), "Selling (PKR)" (bare digits), "Done" ("92%"). **Hidden by default:** "Assigned" (an email address), "Phone", "Outstanding" ("no invoice" or digits), "Reference (search)" (the search index).
- **Row actions:** click a row → Quick view (S5). Icon button `Open` (tooltip "Open", 15px "open in new" icon) → booking detail (S6). Click a column header → sort. No bulk selection, no Edit / Download / Print / WhatsApp / Duplicate.
- **Initial order:** soonest travel first, no-date last (`:281–287`). 50 rows per page with a pager.
- **Empty:** on the default view "Nothing needs attention" + "No confirmed booking has an overdue task, a deadline inside a week, or a supplier still to confirm. This is the state to aim for." (`:363–369`); on any other view "Nothing here" + "No booking matches this view." (`:365`, `:370`); when a search hides rows, the shared table's "Nothing matches "…"" + "N rows are loaded — the search is hiding them, nothing is missing." + `Clear the search`.
- **Loading / error:** inherited from S1. Money columns treat invoices that have not loaded as "no invoice" (`:264–265`).
- **Narrow:** the visible set needs about 936px (62 + 120 + 120 + 132 + 120 + 120 + 116 + 70 + 76 action slot), below that the table scrolls sideways (`app_table.dart:447–452`). The Status cell is a non-shrinking Row in a 132px column (`:558–566`).
- **Design system:** old.

### G08-S5 Quick view
- **Where:** `admin_booking_crm.dart:702–747` inside the shared peek (`app_table.dart:938–1005`). **Reached from:** single click on a row; a 380px side panel at 1180px and wider, an 82%-height bottom sheet below.
- **Data shown:** heading "Quick view" with a close X; customer name; booking number; pills (status, "READY", one per service); rows "Phone", "Assigned", "Travels in" ("3 days", "-3 days", "—"), "Selling" ("PKR 240000"), "Outstanding" ("PKR 0" or "no invoice raised"), "Progress" ("92% done"); then "Needs doing" with red bullet lines.
- **Primary action:** `Open` (filled) → booking detail.
- **Narrow:** OK (bottom sheet). **Design system:** old.

### G08-S6 Booking detail
- **Where:** `booking_detail.dart:43–132` (`showBookingDetail`, `:33`; an `AlertDialog`, 760px content, not dismissible by clicking outside). **Reached from:** table `Open`, Quick view `Open`, calendar entries, `Save & Open`, lead conversion, a booking notification. **Who:** read with `bookings.view`; edits need `bookings.update`; cancel needs `bookings.cancel`; costs need Accounts or `accounts.costing`.
- **Header (`:134–171`):** customer name (or the number), icon button "Copy booking number" (snackbar "Booking number copied."), then the booking number, the status pill, "READY TO TRAVEL" when ready, and a days pill: "TRAVELLED", "TRAVELS TODAY" or "N DAYS" (red at 0–2 days).
- **Body, top to bottom:** alert lines (S8), MONEY (S9), the costing panel (only for cost viewers; other file), SERVICES (S10), WORK (S11), the documents panel (other file), CUSTOMER & LINKS (S14), HISTORY (S15).
- **Footer:** `Cancel booking` (red text button; only with `bookings.cancel` and not already cancelled) and `Close`.
- **Primary action:** none. There is no control for the booking's status, customer details or assignee.
- **Loading / missing / error:** see S7. The booking is a live stream, so another person's edit appears without reloading.
- **Feedback:** only "Mark refund paid", "Copy booking number" and a successful or failed "Voucher" give a snackbar. Saving a service, ticking a task and cancelling give none.
- **Destructive:** cancel confirms through its own dialog (S17).
- **Narrow:** `dialogWidth(context, 760)` gives 342px at 390px, and the dialog's own margins reduce the content to about 262px; label/value rows have a fixed 150px label (`admin_ui.dart:815`). Seven or eight stacked cards in one scroll inside a pop-up. Risky.
- **Design system:** old.

### G08-S7 Booking detail — loading, not found, error
- **Where:** `booking_detail.dart:51–76`. Loading: a bare centred spinner in an empty dialog. Not found: "<number> is not there any more. It was deleted, or the reference that brought you here is stale." Error: "That booking could not be loaded. <exception text>". One button: `Close`. No retry.

### G08-S8 Alert lines and "Mark refund paid"
- **Where:** `booking_detail.dart:174–251`. Lines with an error icon, red or blue: "Overdue: <task>"; "<deadline kind> PASSED|due 03/12 14:00 PKT"; "<Service> is marked confirmed with no supplier reference — there is nothing to prove the booking exists."; "Refund of PKR 25000 is owed and has not been paid."
- **Action:** `Mark refund paid` (outlined; `bookings.update`; only while a refund is owed) → confirm (S16) → `BookingRepo.markRefundPaid` → snackbar "Refund marked paid." On failure a red snackbar "Failed: <exception>" (`admin_ui.dart:769`).
- **Empty:** nothing is drawn when there are no alerts.

### G08-S9 MONEY
- **Where:** `booking_detail.dart:254–327`. Heading "MONEY" with an (i) tooltip: "These figures are read from the invoice and the ledger. The Booking CRM posts nothing of its own — a second posting path for one sale would double the revenue."
- **Text when there is no live invoice:** "No invoice raised yet. The figures below are the operator's estimate from the services." / "Invoice <number> was CANCELLED. Nothing is owed on it — the figures below are the estimate from the services again. Raise a new invoice if this booking still stands." / "Invoice <number> is not in the loaded window — open Invoices to see it."
- **Action:** `Raise invoice` (text button; `bookings.update`; when no invoice or a cancelled one) → opens the invoice editor prefilled with name, phone, department and the service names (`:292–301`). The booking number is not passed and no invoice number is written back.
- **Figures:** "SELLING", and for cost viewers "COST" and "MARGIN" with a percentage; with an invoice also "RECEIVED" and "OUTSTANDING" (red above zero, green otherwise). Amounts as "PKR 240000".
- **States:** no loading or error state of its own; invoices not yet loaded read as "no invoice".

### G08-S10 SERVICES
- **Where:** `booking_detail.dart:343–389`, row widget `_ComponentTile` `:561–624`.
- **Header:** "SERVICES" and `Add service` (text button with plus; `bookings.update`) → S18.
- **Each row:** service name, supplier-status pill (Draft, On request, Confirmed, Declined, Waitlisted, Cancelled; green when confirmed with a reference, red when "confirmed" without one), then one line: summary fields · "<reference label>: <ref>" · supplier · "<start label> 03/12 14:00 PKT" · "<end label> 05/12 12:00". Trailing: `Voucher` (text button; becomes the voucher number with an open icon once issued) and a pencil picture.
- **Actions:** click the row → edit (S18). `Voucher` → `issueAndOpenVoucher` → `POST /admin/booking-voucher/{number}/{componentId}`; opens the PDF link in a new tab and a snackbar "Voucher <number> for <booking · service>"; a 409 opens "<booking · service> is not ready for a voucher" with the list of what to fix; any other failure is a snackbar with the exception text (shared helper, audited in G04).
- **Empty:** "Nothing recorded yet. Add the flight, hotel or visa that was actually booked — the checklist and the deadlines come with it."
- **Feedback after add/edit:** none; failures are not caught (`:478–482`).
- **Narrow:** a ListTile with a text button and an icon trailing; the one-line details wrap. Risky.

### G08-S11 WORK
- **Where:** `booking_detail.dart:391–429`, row `_TaskTile` `:626–705`.
- **Header:** "WORK", an (i) tooltip ("Readiness waits on the BLOCKING items only. A booking at 92% with an unissued ticket is not 92% fine, so the percentage is decoration and the blockers are the answer."), and "92% · 2 blocking".
- **Each task:** checkbox (tick = Completed, untick = Pending), title (struck through when done, grey when not required), a line joined by " · ": "blocks travel", "due 03/12 14:00 (set by hand)", "OVERDUE", "not required — <reason>", "done 03/12 14:00 by <email>", "blocked", owner email. A three-dots menu (S12).
- **Empty:** "Add a service and its checklist appears here."
- **Feedback / errors:** none; the write is not awaited (`:421–424`).

### G08-S12 Task menu "Change state"
- **Where:** `booking_detail.dart:684–703`. Items: `Pending`, `Blocked`, `Completed`, `Not required`. "Not required" opens S13 and does nothing if the reason is empty.

### G08-S13 "Why is this not required?"
- **Where:** `booking_detail.dart:707–736` (380px). Field "Reason" with helper "Recorded against your name. Without one this is indistinguishable from having done the work." Buttons `Cancel`, `Mark not required`. No required marker; an empty reason closes the dialog and changes nothing.

### G08-S14 CUSTOMER & LINKS
- **Where:** `booking_detail.dart:431–462`. Rows (empty ones are skipped): "Name", "Phone", "Email", "Department", "Assigned to" (an email), "From lead" or "From website booking" (a database id), "Request", "Quotation", "Invoice", "Notes". All read-only selectable text. No actions.

### G08-S15 HISTORY
- **Where:** `booking_detail.dart:740–800`. Last 40 timeline entries, newest first, each one line: "03/12 14:00 · Added Hotel · <detail> · — <staff email>". **Loading:** the word "Loading…". **Empty:** "Nothing yet." **Error:** not handled; stays on "Loading…".

### G08-S16 "Refund handed back?"
- **Where:** `booking_detail.dart:233–241` (shared `confirmDialog`). Message: "PKR <amount> has been returned to the customer. The refund stops being chased here and on the register; the money itself is posted against the invoice, not by this button." Buttons `Cancel`, `Mark paid`.

### G08-S17 "Cancel this booking?"
- **Where:** `booking_detail.dart:485–542` (420px; can be dismissed by clicking outside).
- **Text:** "The booking stops being chased and drops off every board — except the refund list, which is the point of asking these two numbers."
- **Fields:** "Reason" (free text, not required); "Supplier penalty (PKR)" (starts at 0); "Refund owed to the customer (PKR)" (starts at 0; helper "Zero is a real answer. Leaving it blank is how a refund goes unpaid.").
- **Buttons:** `Keep it`, red filled `Cancel booking` → `BookingRepo.cancel` (status Cancelled, cancellation record, timeline line "Cancelled · <reason> · penalty PKR x · refund due PKR y").
- **Validation:** none. Anything that is not a whole number becomes 0 (`:539–540`). **Feedback / errors:** none (`:536`). The three text controllers are never disposed.

### G08-S18 "Add a service" / "Edit <service>" (the service name is lower-cased: "Edit air ticket", "Edit umrah package", `:869–871`)
- **Where:** `booking_detail.dart:803–1173` (`_ComponentEditor`; 520px; opened by `_editComponent` `:466–483`; can be dismissed by clicking outside).
- **Fields, in order:** "Service" (only when adding; lists Air ticket, Air ticket, Hotel, Visa, Umrah package, Umrah package, Tour, Transport, Other service, `:881–884`); "Status with the supplier" (Draft, On request, Confirmed, Declined, Waitlisted, Cancelled; helper "Confirmed needs a reference below — a tick with nothing behind it is not a booking."); the reference field (label depends on the service: "PNR / airline locator", "Hotel confirmation number", "Application / visa number", "Operator reference", "Supplier reference"); "Supplier"; a start date row and, for most services, an end date row ("Departs"/"Returns", "Check-in"/"Check-out", …; shows "Not set" or "03/12 14:00"; a Clear X and a calendar icon that opens a date picker then a time picker); one row with "Travellers", "Cost (PKR)" (cost viewers only) and "Selling (PKR)"; then the service's own fields (text boxes and dropdowns from the spec, hints as helper text); then "DEADLINES" with an (i) tooltip, `Add` (S19), "None recorded." or a list "<kind> — 03/12 14:00 PKT" each with a bin icon.
- **Buttons:** `Cancel`, `Save`.
- **Validation:** none — no required markers, numbers parsed with a silent fall-back to 0 (`:1158–1160`), empty dropdowns pre-set to their first option (`:850`).
- **Feedback / errors:** the dialog closes, then the write runs unguarded (`:477–482`).
- **Narrow:** three inputs in one row (`:919–942`). Risky.

### G08-S19 "Add a deadline"
- **Where:** `booking_detail.dart:1072–1147` (380px). "What kind" (Ticketing time limit, Void window, Free cancellation ends, Supplier prepayment due, Visa submission due, Visa entry deadline, Service starts, Payment due, Deadline); "Quoted in" (Pakistan, Saudi Arabia, UTC; helper "Whose clock the supplier gave it in."); filled button `Pick the moment` → date picker → time picker → the dialog closes and the deadline is added to the list. `Cancel`.

### G08-S20 "Add booking"
- **Where:** `booking_quick_add.dart:101–119` (`showNewBooking`), dialog `:211–439`. Up to 980px wide at 1080px and above (form + side list), otherwise up to 620px; content height capped at 62% of the window; not dismissible by clicking outside.
- **Who:** `bookings.update`; without it a red snackbar: "Creating a booking needs the "bookings.update" permission." (`:107–112`).
- **Title bar:** "Add booking" and a close X (no tooltip).
- **CUSTOMER:** "Customer name *" (autofocus); "WhatsApp number" (helper "Optional, but it is how the desk reaches them."); "Email"; "Department that works it" (only Super Admin, system admin, Accounts).
- **SERVICE:** "What was booked *" (Air ticket, Hotel, Umrah package, Hajj package, Visa, Tour, Transport, Group ticket, Other service; the user's own trade first); start and end date rows ("Not set" or "03/12/2026 14:00"); "N nights — counted from the dates, never typed."; "Supplier"; the reference field; then the service's own fields with " *" on required ones (S22).
- **PRICE:** "Selling price (PKR) *" (helper "What the customer is paying. Raise the invoice from the booking afterwards.") with an (i) tooltip; "Notes".
- **Footer line:** "Saving this creates the booking, its checklist and its deadlines — everything a <service> needs chasing." or, after a save, a green tick and "<number> saved 14:02". Errors in red under it.
- **Buttons:** `Cancel` (becomes `Done` after the first save), `Save & Duplicate` (save, keep every field), `Save & New` (save; clears customer, price, supplier, reference, notes and dates; keeps department, service **and every one of the service's own answers** — `_clearForNext`, `:540–549`, rebuilds the inputs from the values they already held; see P58), `Save & Open` (filled; shows "Saving…"; save, close, open the booking). All disabled while saving.
- **What Save does (`:590–677`):** one `BookingRepo.create` — a `confirmedBookings/{number}` document with one service "On request", the creator as assignee, the checklist generated from the service, and a timeline line "Booking created".
- **Validation (on Save only, one message at a time):** "A booking needs a customer name — it is how the same person is recognised next time."; "Enter what the customer is paying. A booking saved with no price is one nobody chases for money."; "<Service> still needs: <fields>." Failure: "Could not save the booking, and nothing was written. <exception>" with the form kept.
- **Destructive:** X / Cancel discard the form with no confirm; no draft.
- **Narrow:** the form column has a fixed width inside a Row (`:231–234`); below about 750px it is 80px wider than the space the dialog gives it (worked out from the code). Four footer buttons stack. Breaks.

### G08-S21 "ADDED IN THIS SITTING"
- **Where:** `booking_quick_add.dart:477–531`. Only at 1080px and wider. Empty: "Bookings you save here stay listed, so you can check the run of work without closing the form. "Save & New" leaves this panel open and empties the fields; "Save & Duplicate" leaves them filled." With saves: "ADDED IN THIS SITTING · 3" and rows of customer name / "<number> · <service> · PKR 45000" with a copy icon (tooltip "Use this one as the starting point") that refills the form without the customer or reference. Rows are not clickable.

### G08-S22 Service detail fields and date field
- **Where:** `booking_service_form.dart:24–138` (`BookingFieldInputs`), `:157–225` (`BookingDateField`), `:146–154` (`nightsBetween`). Used only by Add booking; the service dialog (S18) has its own copy of the same loop (`booking_detail.dart:959–990`, `:992–1032`) in spite of this file's header.
- **Inputs:** one per spec field; " *" on required; dropdown for choices (starts blank); 3-line box for long text; everything else a single-line text box (including date fields). **Date row:** small grey label, "Not set" or "03/12/2026 14:00", a Clear X (tooltip "Clear") and a calendar icon (no tooltip); only the icons respond. Picker range: one year back to two years ahead.

### G08-S23 Date picker, then time picker [added on verification]
- **Where:** `booking_service_form.dart:204–224` (Add booking date rows), `booking_detail.dart:1008–1028` (service dialog date rows), `booking_detail.dart:1110–1132` ("Pick the moment" in Add a deadline). Material's stock pop-ups, one after the other.
- **Reached from:** the calendar icon on a date row (no tooltip), or `Pick the moment`. **Who:** `bookings.update`.
- **What staff see:** a month calendar with `Cancel` / `OK`, then a clock dial with `Cancel` / `OK`. Date range: one year back to two years ahead for service dates; 30 days back to two years ahead for a deadline.
- **Result:** the row shows "03/12/2026 14:00" (Add booking) or "03/12 14:00" with no year (service dialog); a deadline closes its dialog and joins the list at once.
- **States:** cancelling the date step changes nothing. Cancelling the time step still saves the date, at 00:00 for a service date (`booking_service_form.dart:222`, `booking_detail.dart:1025`) and 23:59 for a deadline (`booking_detail.dart:1127`), without saying so. No check that an end date is after the start (P61).
- **Depth:** from the list this is the fourth or fifth pop-up on top of one another: booking, service, deadline, date, time.
- **Narrow:** stock pickers adapt. OK. **Design system:** old (Material defaults under the console theme).

## UX problems

Severity: blocker = staff cannot complete a task, or data could be wrong/lost, or a failure is silent; major = likely confusion or a mistake; minor = polish. Full text for each is in the JSON (`experience`, `fix`); this table is the same list.

| ID | Sev | Category | Screen | Where | Quoted | What staff experience → fix |
|---|---|---|---|---|---|---|
| G08-P1 | blocker | navigation-dead-end | S6 | `admin_booking_crm.dart:486` | `items: [null, ...BookingStage.values.map((s) => s.id)],` | Eight statuses offered; nothing can change a booking's status (`setStage`, `booking_repo.dart:142`, has no caller). Bookings stay CONFIRMED for ever. → A status control in the header calling the existing `setStage`. |
| G08-P2 | blocker | status-clarity | S9 | `booking_detail.dart:292` | `onPressed: () => showInvoiceEditor(` | The raised invoice is never linked to the booking; panel still says "No invoice raised yet", button still offered, payment tile/filter/column never true. → Store the invoice number on the booking after the editor saves (owner decision); show "Open invoice". |
| G08-P3 | blocker | form-validation | S17 | `booking_detail.dart:540` | `refundDuePkr: int.tryParse(refund.text.trim()) ?? 0,` | Refund typed as `25,000`, or left blank, is saved as 0; not correctable after cancelling. → Number-only money inputs, explicit value, review line. |
| G08-P4 | blocker | form-validation | S18 | `booking_detail.dart:1160` | `sellPkr: int.tryParse(_sell.text.trim()) ?? 0,` | Selling price `45,000` saves 0 silently (also cost, travellers). → Shared money/number inputs with inline errors. |
| G08-P5 | blocker | error-state | S18 | `booking_detail.dart:479` | `await repo.addComponent(b, saved);` | Dialog closes, then an unguarded write; a refused save (missing right, rules) shows nothing and the typed service is lost; with no connection it appears saved and is not. (Wording corrected on verification: a lost connection does not make the service vanish.) → Busy Save, close on success only, error in the form. |
| G08-P6 | blocker | error-state | S17 | `booking_detail.dart:536` | `await repo.cancel(` | Cancel has no error handling and no feedback. Added on verification: staff holding `bookings.cancel` without `bookings.update` see the red button, and the rules always refuse them (`firestore.rules:915`), silently. → Run inside the dialog; confirm or explain; show the button only when both rights are held. |
| G08-P7 | major | error-state | S11 | `booking_detail.dart:423` | `repo.setTask(b, t.code, state, waivedReason: reason)` | Task tick is not awaited or guarded; a refused tick just does not stay. → Pending state and inline error. |
| G08-P8 | blocker | feedback | S20 | `booking_quick_add.dart:653` | `final result = await repo.create(draft);` | From a lead, a second save in the sitting writes nothing but shows "saved". → Read `alreadyExisted` and say so; limit lead conversions to one booking or drop the link (owner decision). |
| G08-P9 | major | navigation-dead-end | S1 | `admin_booking_crm.dart:438` | `if (loaded < window) return const SizedBox.shrink();` | "Load older" compares the user's scoped count with 300, so department staff never see it; older bookings are unreachable and missing from tiles. → Compare the unscoped count; always state "Showing the newest N". |
| G08-P10 | major | status-clarity | S2 | `admin_booking_crm.dart:47` | `unpaid('unpaid', 'Payment outstanding'),` | The tile counts bookings with no invoice, not unpaid ones. → Rename "No invoice yet". |
| G08-P11 | major | consistency | S3 | `admin_booking_crm.dart:49` | `ready('ready', 'Ready to travel'),` | "View: Ready to travel" works; "Status: Ready for travel" is always empty; table shows CONFIRMED + READY. → One readiness signal. |
| G08-P12 | major | consistency | S2 | `admin_booking_crm.dart:394` | `onTap: () => setState(() => _lens = lens),` | Tile says 7, list shows 2 because other filters stay on; tile shows no selected state. → Highlight tile; show or clear other filters. |
| G08-P13 | major | label-jargon | S4 | `admin_booking_crm.dart:660` | `label: 'Reference (search)',` | "Columns · 4 hidden" and a "Reference (search)" entry; ticking it shows and exports the search index. → Search-only column type. |
| G08-P14 | major | consistency | S4 | `admin_booking_crm.dart:619` | `return '${m.hasInvoice ? m.invoicedPkr : m.sellPkr}';` | Money as bare digits (240000, "PKR 240000") everywhere here. → Shared money formatter. |
| G08-P15 | minor | label-jargon | S4 | `admin_booking_crm.dart:529` | `label: 'In',` | Column "In" with a number, "—" or "gone". → "Travels in" with words. |
| G08-P16 | major | label-jargon | S1 | `admin_booking_crm.dart:333` | `'View only — changes need "bookings.update".'` | A permission key in the header and in a red snackbar (`booking_quick_add.dart:110`). → Plain sentence. |
| G08-P17 | major | consistency | S3 | `admin_booking_crm.dart:480` | `display: (s) => s == null ? 'All' : bookingSpecFor(s).label,` | Hajj shows as "Umrah package", group ticket as "Air ticket"; the Service filter can list each name twice. → One display name per service id. |
| G08-P18 | major | consistency | S18 | `booking_detail.dart:883` | `DropdownMenuItem(value: e.key, child: Text(e.value.label)),` | Service dropdown lists "Air ticket" twice and "Umrah package" twice. → Share Add booking's nine names. |
| G08-P19 | major | form-validation | S18 | `booking_detail.dart:944` | `for (final f in spec.fields) _field(f),` | No required markers or checks in the service dialog, unlike Add booking. → Use the shared field builder in both. |
| G08-P20 | blocker (severity corrected: was major) | form-validation | S18 | `booking_detail.dart:850` | `_choices[f.key] = v.isEmpty ? f.choices.first : v;` | Unanswered dropdowns are saved as their first option on any edit ("Room only", "One way", "Economy", Umrah "Visa included: Yes"). The server copies every field into the voucher (`functions/booking-voucher.js:200`), which prints Cabin and Meal plan (`functions/voucher-model.js:215`, `:233`): wrong data on a customer document. → Leave blank with "Choose…"; never write an answer nobody gave. |
| G08-P21 | major | empty-state | S4 | `admin_booking_crm.dart:370` | `'No booking matches this view.'` | Does not say which filter hides the rows; no "Clear filters". → Name active filters; one clear button. |
| G08-P22 | minor | consistency | S3 | `admin_booking_crm.dart:97` | `week('week', 'Next 7 days'),` | "Next 7 days" exists as a View and as a Travel filter with different rules. → One travel-date control. |
| G08-P23 | minor | consistency | S1 | `admin_booking_crm.dart:225` | `BookingLens _lens = BookingLens.attention;` | Filters reset on leaving; search is remembered. → Remember both, show both. |
| G08-P24 | minor | hierarchy | S1 | `admin_booking_crm.dart:296` | `count: mine.length,` | Header count is all bookings; list shows a subset with its own count. → Label both. |
| G08-P25 | major | responsive | S2 | `admin_booking_crm.dart:397` | `scrollDirection: Axis.horizontal,` | Nine tiles in a 1,780px sideways row; three are off-screen on a 1440px laptop with no cue. Corrected on verification: the row cannot be dragged with a mouse at all, only Shift + wheel or a trackpad. → Wrap or grid. |
| G08-P26 | major | responsive | S1 | `admin_booking_crm.dart:349` | `child: SingleChildScrollView(` | Only the table scrolls; on a phone the fixed header, tiles and filters leave it a short window; table needs 936px. → Whole page scrolls; filter sheet; cards. |
| G08-P27 | minor | responsive | S4 | `admin_booking_crm.dart:564` | `StatusPill('READY', cc.success),` | Two pills in a 132px column: about 135px needed, 116px available (estimate). → One combined badge. |
| G08-P28 | minor | status-clarity | S5 | `admin_booking_crm.dart:727` | `'${b.daysToTravel(now)} days'` | "-3 days", "1 days"; header shows TRAVELLED beside CONFIRMED. → Words. |
| G08-P29 | minor | hierarchy | S4 | `admin_booking_crm.dart:360` | `onOpen: (b) => showBookingDetail(context, b.number),` | Row click peeks; opening needs a second click or a tiny icon. → Row click opens. |
| G08-P30 | minor | status-clarity | S2 | `admin_booking_crm.dart:400` | `tile(BookingLens.departingToday, Icons.flight_takeoff,` | Red tiles at zero. → Colour only above zero. |
| G08-P31 | major | hierarchy | S6 | `booking_detail.dart:124` | `child: Text('Cancel booking',` | A long pop-up whose only footer action is destructive, next to Close. → A page with a primary action; cancel in "More". |
| G08-P32 | major | navigation-dead-end | S14 | `booking_detail.dart:443` | `DetailRow('Assigned to', b.assignedTo),` | Customer details and assignee cannot be edited; phone is not clickable. → Edit customer / Reassign (owner decision). |
| G08-P33 | major | navigation-dead-end | S10 | `booking_detail.dart:357` | `label: const Text('Add service'),` | A wrong service cannot be removed. → "Remove service" with confirm (owner decision). |
| G08-P34 | major | label-jargon | S11 | `booking_detail.dart:401` | `Text('WORK', style: AppType.eyebrow(color: cc.gold600)),` | "WORK", "92% · 2 blocking", "blocks travel", "(set by hand)". → "Checklist" in plain words. |
| G08-P35 | minor | label-jargon | S9 | `booking_detail.dart:284` | `'loaded window — open Invoices to see it.'` | "Loaded window", "operator's estimate"; no link. → Plain text and a link. |
| G08-P36 | major | error-state | S15 | `booking_detail.dart:762` | `if (!snap.hasData) {` | History says "Loading…" for ever on a failed read. → Shared timeline states. |
| G08-P37 | minor | consistency | S15 | `booking_detail.dart:553` | `String _when(DateTime utc) {` | Dates as "03/12 14:00" with no year; three date styles in one section. → Shared date formats. |
| G08-P38 | major | feedback | S10 | `booking_detail.dart:612` | `onPressed: onVoucher,` | One-click voucher with no confirm and no busy state for up to 30 seconds; the PDF tab opens only after the wait, which browsers may block as a pop-up (`lib/core/widgets/external_links.dart:30–35` says so). → Confirm, spinner, then a link. |
| G08-P39 | minor | accessibility-contrast | S10 | `booking_detail.dart:620` | `if (onTap != null) const Icon(Icons.edit_outlined, size: 15),` | The pencil is a picture, not a button. → Real "Edit" button. |
| G08-P40 | major | form-validation | S17 | `booking_detail.dart:538` | `reason: reason.text.trim(),` | Cancel with no reason; explanation hard to follow; reason visible later only in History. → Required reason; "Cancelled" summary card. |
| G08-P41 | minor | responsive | S18 | `booking_detail.dart:941` | `labelText: 'Selling (PKR)', isDense: true))),` | Three inputs in one row at phone width. → Stack. |
| G08-P42 | major | label-jargon | S19 | `booking_detail.dart:1134` | `child: const Text('Pick the moment'),` | Odd button; silent 23:59 default; no review; time zone is a label only. → Visible date, time, zone and "Add deadline". |
| G08-P43 | minor | accessibility-contrast | S18 | `booking_detail.dart:1007` | `icon: const Icon(Icons.calendar_today_outlined, size: 15),` | 4 of 8 icon buttons have no tooltip (`booking_detail.dart:1006`, `:1064`; `booking_service_form.dart:196`; `booking_quick_add.dart:214`); date rows respond only on the icon. → Tooltips; clickable field. |
| G08-P44 | minor | form-validation | S13 | `booking_detail.dart:699` | `if (reason.trim().isEmpty) return;` | Empty reason closes the dialog and silently does nothing. → Disable the button until typed. |
| G08-P45 | minor | label-jargon | S12 | `booking_detail.dart:685` | `tooltip: 'Change state',` | Unlabelled menu; "Blocked" asks no reason; ticking a "Not required" task completes it and drops the reason. → Labelled status menu. |
| G08-P46 | minor | label-jargon | S14 | `booking_detail.dart:452` | `: 'From lead',` | Raw ids and numbers, none of them links. → Named links. |
| G08-P47 | major | error-state | S7 | `booking_detail.dart:62` | `'That booking could not be loaded. '` | Raw exception text; bare spinner; no retry. → Explained states and a skeleton. |
| G08-P48 | major | responsive | S20 | `booking_quick_add.dart:233` | `width: dialogWidth(context, 620),` | Form column 80px wider than its space below about 750px (worked out, not run). → No fixed-width child; full-screen sheet on phones. |
| G08-P49 | major | form-validation | S20 | `booking_quick_add.dart:387` | `Text(_error,` | Validation only on Save, one message at the bottom, field not marked. → Inline, all at once. |
| G08-P50 | major | form-validation | S20 | `booking_quick_add.dart:601` | `'Enter what the customer is paying. A booking saved with no '` | `45,000` is refused as if nothing was typed. → Accept separators; say "numbers only". |
| G08-P51 | major | hierarchy | S20 | `booking_quick_add.dart:427` | `child: const Text('Save & Duplicate'),` | Four footer buttons; "Save & Duplicate" is ambiguous and re-saves the same customer if pressed twice. → One primary, one "Save and add another". |
| G08-P52 | major | destructive-confirm | S20 | `booking_quick_add.dart:216` | `onPressed: _saving ? null : () => Navigator.pop(context),` | X / Cancel discard a long form with no question and no draft; the service dialog also closes on an outside click. → "Discard?" and an autosaved draft. |
| G08-P53 | minor | navigation-dead-end | S21 | `booking_quick_add.dart:485` | `'Bookings you save here stay listed, so you can check the '` | Saved rows are not clickable; list hidden under 1080px. → Rows open; labelled template button. |
| G08-P54 | minor | error-state | S20 | `booking_quick_add.dart:674` | `'Could not save the booking, and nothing was written. $e'` | Raw exception appended. → Plain causes; "Details". |
| G08-P55 | major | form-validation | S22 | `booking_service_form.dart:125` | `keyboardType: f.kind == BookingFieldKind.integer` | Date fields are free text; number fields take any text; a dismissed time picker saves 00:00. → Real pickers and numeric inputs. |
| G08-P56 | minor | consistency | S18 | `booking_detail.dart:887` | `_fields.clear();` | Changing Service wipes typed fields here but not in Add booking. → One behaviour. |
| G08-P57 | minor | feedback | S10 | `booking_detail.dart:378` | `onVoucher: canManage \|\| b.voucherFor(c.id) != null` | View-only staff are shown a voucher button that the server refuses. → Link to the stored voucher or hide. |
| G08-P58 [added on verification] | major | consistency | S20 | `booking_quick_add.dart:548` | `_inputs.switchTo(_spec);` | "Save & New" says it empties the fields but keeps every service answer: the next form still holds the last passport number, traveller list, airline and route, and Save accepts them (worked out from the code; untested). → Clear them, or mark each as "Kept from the last booking". |
| G08-P59 [added on verification] | major | form-validation | S20 | `booking_quick_add.dart:274` | `if (d != Department.superAdmin)` | For a Super Admin "Department that works it" opens blank (their own department is not in the list); saving without picking files the booking under "Super Admin", where no desk sees it (worked out from the code). → Start on a real department; required. |
| G08-P60 [added on verification] | major | status-clarity | S20 | `booking_quick_add.dart:418` | `child: Text(_added.isEmpty ? 'Cancel' : 'Done')),` | From a lead, "Save & New" / "Save & Duplicate" then "Done" creates the booking but the lead is not marked Won and the booking is not opened (`admin_leads.dart:1651`). → Hand back what was saved on any exit; one save button from a lead. |
| G08-P61 [added on verification] | major | form-validation | S22 | `booking_service_form.dart:153` | `return n < 0 ? null : n;` | A check-out or return before the start date is accepted; the only sign is the nights line vanishing (nothing at all in the service dialog). → Inline error; block Save. |
| G08-P62 [added on verification] | minor | navigation-dead-end | S15 | `booking_detail.dart:759` | `.limit(40)` | History stops at 40 lines with no notice and no way to see earlier ones. → "Showing the latest 40 — Show earlier". |
| G08-P63 [added on verification] | minor | label-jargon | S20 | `booking_quick_add.dart:368` | `'${spec.label.toLowerCase()} needs chasing.',` | "…everything a air ticket needs chasing."; title "Edit umrah package"; tile "TOMORROW" beside "DEPARTING TODAY". → Plain sentences; "Departing tomorrow". |

## Business-logic flags (not UX fixes)

1. **Status never moves** — `booking_repo.dart:142`. `setStage` has no caller; only Cancel changes stage. The alert engine and the sheet mirror key on stage, so adding a control changes which alerts fire. Owner decision.
2. **Invoice never linked** — `booking_detail.dart:292`. No code in `lib/`, `server/` or `functions/` writes `confirmedBookings.invoiceNumber`. May be caution about a second posting path, or a missing step.
3. **"Payment outstanding" = no invoice number** — `admin_booking_crm.dart:181`. Deliberate per the comment and pinned by `test/booking_lifecycle_test.dart:343`. Relabel only.
4. **Booking number minted in the browser** — `booking_quick_add.dart:620`. `MF-BKG-YYMMDD-SSSSSR`; two saves in the same second collide one time in ten and the second merges into the first. Format is a hard constraint; note the risk.
5. **create() returns the existing booking for the same lead or request** — `booking_repo.dart:87`. Intentional idempotence; the form ignores the flag (P8).
6. **New bookings start "On request"** — `booking_quick_add.dart:641`. A brand-new booking is immediately under "Awaiting supplier" and "Needs attention". Stated as intended.
7. **Zero price refused** — `booking_quick_add.dart:599`. Blocks complimentary or not-yet-priced bookings. Stated as intended.
8. **Deadline time zone is a label** — `booking_detail.dart:1127`. Time is the browser's local time; "Saudi Arabia" does not convert it; default 23:59. Alerts two hours early for a Saudi deadline, which is the safe direction.
9. **Service edit rebuilds the record** — `booking_detail.dart:1150`. `supplierId`, `tzLabel` and any field key not on the current form are dropped; hidden cost is carried. Nothing lost today.
10. **Whole-booking writes, last save wins** — `booking_repo.dart:134`. Two staff on one booking overwrite each other silently.
11. **Who sees what** — `booking_providers.dart:164`. Own department or assigned; Super Admin, system admin and all of Accounts see everything. The tooltip tells admins they see only their department.
12. **Cost gate** — `booking_providers.dart:206`. Accounts, admins, or `accounts.costing`. Keep.
13. **300-booking window by last update** — `booking_providers.dart:31`. A quota rule; an untouched old booking can be outside the window on its departure day.
14. **Days counted in UTC** — `admin_booking_crm.dart:195`. "Check-ins today" and "Departing today" can be a day early for small-hours Pakistan times.
15. **Cancel is final** — `booking_detail.dart:120`. Own permission; no undo; refund figure not editable; "Mark refund paid" posts no money.
16. **Service ids by count** — `booking_detail.dart:473`. `c` + number of services + 1; safe only while services cannot be removed.
17. **Travel filter includes yesterday** — `admin_booking_crm.dart:112`. "Next 7 days" starts at −1 day; "Already travelled" starts two days after departure.
18. **Cancel needs two rights, the button checks one** [added on verification] — `firestore.rules:915`. The rules require `bookings.update` and `bookings.cancel`; `booking_detail.dart:120` shows "Cancel booking" on `bookings.cancel` alone. A cancel-only role can never cancel, and is not told (P6). Rules are out of scope.
19. **A cancelled booking stays editable** [added on verification] — `booking_detail.dart:354`. "Add service", service edits, task ticks and "Raise invoice" are still offered; only the voucher is refused, by the server (`functions/booking-voucher.js:167`). Owner decision whether cancelled should be read-only.
20. **A lead becomes Won only through "Save & Open"** [added on verification] — `admin_leads.dart:1651`. The other two save buttons, followed by "Done", create the booking and leave the lead open (P60).
21. **Service answers are copied into the voucher** [added on verification] — `booking_detail.dart:1162`. The server maps every field of the service onto the voucher data (`functions/booking-voucher.js:200`); Cabin and Meal plan are printed. This is what turns P20 into a customer-document problem.

## Must-keep behaviours found here

- **List KPI strip** — the nine tiles; counts and list come from the same `applyLens` (`admin_booking_crm.dart:384`, `:131`). Pinned: `test/booking_lens_test.dart:241–243` (source text `int n(BookingLens l) => applyLens(`), and the lens rules by `booking_lens_test.dart` and `booking_lifecycle_test.dart`.
- **Deep search** — one box finds PNR, supplier reference/name, invoice and quotation numbers and any service field value through the hidden `_deep` column (`:658`). Pinned: `test/booking_crm_table_test.dart:59–125`.
- **Stable column ids, numeric sort keys, days sort** — `:519`. Pinned: `booking_crm_table_test.dart:127–176`.
- **"Needs doing" in words** — `bookingProblems`, `:677`. Pinned: `booking_crm_table_test.dart:160–172`.
- **Per-row Open and the Quick view** — `:360`. Source pin `showBookingDetail(context, b.number)`.
- **Load older / CSV export of what is on screen** — `:436`, `:359`. Source pins `bookingWindowProvider.notifier`, `.widen()`.
- **Write actions hidden from view-only staff** — `:244`. Source pins `staffCan(me, 'bookings.update')`, `if (canManage)`.
- **Reports button** — `:318`. Source pin `showBookingReports(context)`.
- **Voucher per service** — issue once, then the button shows the number and re-opens it; not-ready lists what to fix (`booking_detail.dart:378`; shared helper in G04).
- **Posts nothing to the ledger; MONEY says where figures come from; invoice editor offered** — `booking_detail.dart:264`. Source pins `read from the invoice and the ledger`, `showInvoiceEditor`.
- **No waiver without a reason** — `:699`. Source pin `if (reason.trim().isEmpty) return;`.
- **Deadlines are typed moments with a time-zone label** — `:1075`. Source pins `showDatePicker`, `tzLabel`.
- **Cancel has its own permission and records reason, penalty, refund; refund chase ends with "Mark refund paid"** — `:120`. Source pin `staffCan(me, 'bookings.cancel')`.
- **A deleted booking says so** — `:57`. Source pins `async.hasValue && !async.hasError`, `is not there any more`.
- **Service form drawn from the spec** — `:944`. Source pins `bookingSpecFor(_kind).fields`, `for (final f in spec.fields) _field(f)`. A redesign that shares the field builder must update these two pins in the same change.
- **Cost gate, and hidden cost carried through an edit** — `:79`, `:809–813`.
- **Add booking is one form and one write** — `booking_quick_add.dart:211`. The widget test finds by text: "Add booking", "Customer name *", "WhatsApp number", "What was booked *", "Selling price (PKR) *", "Airline *", "Hotel *", "City *", "Save & New", "Save & Duplicate", "Save & Open", "ADDED IN THIS SITTING" (shown at 1600px, absent at 900px). Relabelling any of these means updating `test/booking_quick_add_widget_test.dart`.
- **Add booking never asks for cost** — `:339`. The test finds no text containing "Cost", "Margin" or "Profit".
- **Refusals in words; form kept on failure** — `:593`. Source pins `needs a customer name`, `what the customer is paying`, `still needs:`, `nothing was written`, `labelText: 'WhatsApp number'`.
- **Session list and the persistent "saved HH:MM" line; reuse a saved booking** — `:477`, `:663`.
- **Lead prefill** — `BookingPrefill.fromLead`, `:82`. Source pin in `admin_leads.dart`.
- **Booking number format** — `:620`.
- **Nights counted from dates; shared answers kept when the service changes** — `booking_service_form.dart:146`, `:60`.
- [added on verification] **No dismissal by a stray background click** on the booking pop-up and Add booking — `booking_detail.dart:39`, `booking_quick_add.dart:116` (deliberate per the comment). The service, cancel and deadline dialogs lack it today.
- [added on verification] **Calendar shows the whole scoped list, not the current view or filters** — `admin_booking_crm.dart:338–342`.
- [added on verification] **List opens sorted by soonest travel, no-date last** — `admin_booking_crm.dart:281`.
- [added on verification] **Add booking opens on the lead's service, otherwise the user's own trade** — `booking_quick_add.dart:170`.
- [added on verification] **Reusing a saved booking clears customer and supplier reference** ("a reference belongs to ONE booking") — `booking_quick_add.dart:570`.
- [added on verification] **Customer email saved in lower case** (the customer's My Account page matches on it) — `booking_quick_add.dart:624`.
- [added on verification] **A new booking's service starts "On request"; "Confirmed" only counts with a supplier reference** — `booking_quick_add.dart:641`, `booking_detail.dart:589–595`.
- [added on verification] **"Mark refund paid" confirms first and reports success or failure** (the one guarded write in the booking pop-up) — `booking_detail.dart:226–246`.
- Not present in these files: autosave drafts with restore, popup-guided quotation creation, validity indicator, voucher picker, PDF theme selection, the Urdu/English pre-print gate, row Edit/Download/Print/WhatsApp/Duplicate.

## Backend contract touched

No `POST /admin/gateway` action is called from these four files.

| Kind | Name | Where |
|---|---|---|
| firestore-read | `confirmedBookings` ordered by `updatedAt` desc, limit 300 (+300 per "Load older") | `booking_providers.dart:49` |
| firestore-read | `confirmedBookings/{number}` live | `booking_providers.dart:64` |
| firestore-read | `confirmedBookings/{number}/timeline` ordered by `at` desc, limit 40 | `booking_detail.dart:755` |
| firestore-read | `invoices` (through `invoicesProvider`, joined in memory) | `admin_booking_crm.dart:265` |
| firestore-read | staff self record (`staffSelfProvider`) | `admin_booking_crm.dart:243` |
| firestore-read | `confirmedBookings` where `leadId ==`, limit 1 | `booking_repo.dart:67` |
| firestore-read | `confirmedBookings` where `requestRef ==`, limit 1 | `booking_repo.dart:76` |
| firestore-write | `confirmedBookings/{number}` set-merge + `timeline` "Booking created" (`BookingRepo.create`) | `booking_repo.dart:108` |
| firestore-write | `confirmedBookings/{number}` set-merge + `timeline` entry (`BookingRepo.save`) | `booking_repo.dart:133` |
| firestore-write | `addComponent` / `updateComponent` (service Save) | `booking_detail.dart:479` |
| firestore-write | `setTask` (tick, task menu) | `booking_detail.dart:423` |
| firestore-write | `cancel` | `booking_detail.dart:536` |
| firestore-write | `markRefundPaid` | `booking_detail.dart:243` |
| http | `POST /admin/booking-voucher/{bookingNumber}/{componentId}` (`issueBookingVoucher`, `admin_api.dart:140`; server gate `vouchers.issue` or `bookings.update`; 409 = not ready) | `booking_detail.dart:382` |
| other | `showInvoiceEditor` (writes `invoices`, not the booking) | `booking_detail.dart:292` |
| other | `newBookingNumber` (`lib/data/doc_numbers.dart:74`) | `booking_quick_add.dart:620` |
| other | Clipboard copy of the booking number | `booking_detail.dart:147` |
| other | CSV export through the shared table (`exportSheet`) | `admin_booking_crm.dart:359` |
| firestore-write | `BookingRepo.setStage` (booking + timeline "Status › <label>"); exists, **no caller** [added on verification] | `booking_repo.dart:142` |
| other | `openExternal(link.url)`: the voucher PDF opens in a new tab after the server answers (`voucher_action.dart:40`) [added on verification] | `booking_detail.dart:379` |
| other | Security rules for `confirmedBookings` (read `bookings.view`; create/update `bookings.update`; into or out of cancelled also `bookings.cancel`; delete Super Admin only; timeline append-only). Not called; they decide which writes are refused [added on verification] | `firestore.rules:901` |

## Design-system usage

Command pattern, run from `lib/features/admin/` over `admin_booking_crm.dart booking_detail.dart booking_quick_add.dart booking_service_form.dart`: `cat $F | grep -oE "<pattern>" | wc -l` for totals and `grep -cE "<pattern>" $F` for per-file line counts.

| What | Pattern | list | detail | quick add | service form | Total |
|---|---|---|---|---|---|---|
| Raw `Color(0x…)` | `Color\(0x` | 0 | 0 | 0 | 0 | 0 |
| `Colors.<name>` | `Colors\.[a-zA-Z]+` | 0 | 0 | 0 | 0 | 0 |
| `cc.<name>` (older palette) | `\bcc\.[a-zA-Z0-9]+` | 26 | 38 | 9 | 1 | 74 |
| `AdminColors.*` | `AdminColors\.` | 0 | 0 | 0 | 0 | 0 |
| `AdminSpacing/Radius/Shadow.*` | `Admin(Spacing\|Radius\|Shadow)\.` | 0 | 0 | 0 | 0 | 0 |
| `AppSpace.*` | `AppSpace\.` | 20 | 28 | 12 | 0 | 60 |
| `fontSize:` literals | `fontSize:` | 1 | 11 | 2 | 2 | 16 |
| `TextStyle(` | `TextStyle\(` | 0 | 2 | 0 | 2 | 4 |
| `AppType.*` | `AppType\.` | 8 | 29 | 8 | 0 | 45 |
| `GoogleFonts.*` | `GoogleFonts\.` | 0 | 0 | 0 | 0 | 0 |
| `ElevatedButton` | `ElevatedButton` | 0 | 0 | 0 | 0 | 0 |
| `FilledButton` | `FilledButton(\.icon\|\.tonal)?\(` | 1 | 4 | 1 | 0 | 6 |
| `OutlinedButton` | `OutlinedButton(\.icon)?\(` | 2 | 1 | 2 | 0 | 5 |
| `TextButton` | `TextButton(\.icon)?\(` | 0 | 11 | 1 | 0 | 12 |
| `IconButton` | `IconButton\(` | 0 | 4 | 2 | 2 | 8 |
| — of which no tooltip | read by hand | 0 | 2 (`:1006`, `:1064`) | 1 (`:214`) | 1 (`:196`) | 4 |
| `SnackBar` | `SnackBar\(` | 0 | 2 | 2 | 0 | 4 matches = 2 snackbars built here (`booking_detail.dart:149`, `booking_quick_add.dart:108`; the pattern also matches `showSnackBar(`). Others come from `runGuarded`, the shared table and the voucher helper |
| `AlertDialog` | `AlertDialog\(` | 0 | 6 | 1 | 0 | 7 |
| `showDialog` | `showDialog<` | 0 | 5 | 1 | 0 | 6 |
| `CircularProgressIndicator` | — | 0 | 1 | 0 | 0 | 1 |
| `LinearProgressIndicator` | — | 0 | 0 | 0 | 0 | 0 |
| Skeleton widgets | `Skeleton` | 0 | 0 | 0 | 0 | 0 (the list gets one through `AsyncSection`) |
| `TextField` | `TextField\(` | 0 | 10 | 7 | 1 | 18 |
| `DropdownButtonFormField` | — | 0 | 5 | 2 | 1 | 8 |
| `ListTile` | `ListTile\(` | 0 | 4 | 1 | 1 | 6 |
| date / time pickers | `show(Date\|Time)Picker\(` | 0 | 4 | 0 | 2 | 6 |

Shared components used (from `widgets/admin_ui.dart` and `widgets/app_table.dart`): `SectionToolbar` 1, `StatCard` 1 (drawn 9 times), `FilterDropdown` 5, `InfoHint` 5, `AppTable` 1, `AsyncSection` 1, `StatusPill` 9, `DetailRow` 16, `AdminPanel` 5, `confirmDialog` 1, `runGuarded` 1, `dialogWidth` 8; plus Material `SegmentedButton` 1 and `PopupMenuButton` 1. `EmptyState` and `ConsoleTableSkeleton` are not used here. The shared money (`rs`) and date (`dayOf`, `momentOf`) formatters in `admin_ui.dart:994–1018` are not used here; these files format by hand.

Two forms, two input builders: Add booking uses `BookingFieldInputs` / `BookingDateField` (`booking_service_form.dart`); the service dialog uses its own `_field` / `_dateRow` (`booking_detail.dart:959`, `:992`).

## Redesign recommendations

Behaviour and backend calls identical unless marked "owner decision".

**Pattern A — list page (S1–S5).** Shared with every list in the console.
- Page header: title, labelled count, secondary `Reports` and the `List | Calendar` switch, one primary `Add booking` top right.
- KPI strip (must-keep): wraps to two rows on desktop and a two-column grid on phones; the active tile is highlighted; zero is calm; "No invoice yet" replaces "Payment outstanding". Counts stay `applyLens`.
- One filter bar: View, Service, Status, Payment, Travel as chips with a visible active state and `Clear filters`; remembered with the search for the session; distinct service names.
- Table: money formatted, "Travels in" in words, one readiness badge, row click opens the booking, peek on an eye icon; search-only index out of the Columns menu; cards below about 700px; the whole page scrolls.
- States: skeleton; explained error with `Try again`; empty states that name the active filters; a standing "Showing the newest N bookings — Load older" line for everyone.

**Pattern B — record page (S6–S16).** Shared with the lead, request and invoice records.
- A page or full-height side sheet, not a pop-up: sticky header with customer, copyable number, one status control (owner decision, calls `setStage`), readiness, travel countdown in words, and a primary action that depends on state (`Add service`, `Raise invoice`, `Issue voucher`). `Cancel booking` lives in a "More" menu.
- "Needs attention" card: each line has the button that fixes it.
- Money card: formatted amounts; paid / part-paid / unpaid state; `Raise invoice` or `Open invoice` (linking is an owner decision).
- Service cards: explicit `Edit` and `Voucher` buttons, busy states, issued voucher as a link.
- "Checklist" card: progress, "before travel" group first, labelled status menu, inline save errors.
- Customer card: actionable phone and email; linked lead, request, quotation and invoice as links; edit and reassign are owner decisions.
- Activity timeline: shared component with date and year, skeleton, empty and error states.
- Every write: busy state, success confirmation, explained failure, typed values kept.

**Pattern C — forms (S13, S17–S20, S22).** One form system.
- One service form used by both Add booking and the service editor, built on the existing shared field builder: required markers, inline validation on blur, all errors on submit, scroll to the first.
- Money and number inputs that accept and show thousands separators and never fall back to 0.
- Date and date-time inputs that are whole clickable fields, show the year, and never default a time silently; spec date fields get pickers.
- Add booking: side sheet on desktop, full screen on phones; sections Customer, Service, Price; one primary `Save booking`, a secondary `Save and add another` with a "Keep these details" tick (so what is kept is the agent's choice, P58); a department that is always a real desk (P59); every exit hands back what was saved so a lead is marked Won (P60); discard confirm; an autosaved draft with restore (the quotation builder's pattern); the saved-this-session list on every width with rows that open.
- Cancel booking: required reason, two money inputs, a review line, red confirm, result shown; a "Cancelled" summary on the record.
- Deadline: inline row with kind, date, time and zone visible, and an `Add deadline` button.
- Small confirm and reason dialogs: the shared confirm component; submit disabled until required text is present.

**Narrow width.** Lists become cards; filters a bottom sheet; record sections stack with the header actions in a bottom bar; forms are full screen with one input per row; no fixed-width children inside rows.

## Refuted on verification

None. All 57 original problems were re-opened at their cited lines and each one says what the report claims; none is already handled by a shared wrapper, a parent or a confirm one call up. What was checked for that specifically:
- No global error handler shows a message for the unguarded writes (P5, P6, P7): there is no `runZonedGuarded` or `PlatformDispatcher.onError` in `lib/`; the only `FlutterError.onError` hook is the router's (`lib/core/routing/app_router.dart:713`).
- `BookingRepo.setStage` has no caller in `lib/`, and no server code writes `stage` or `invoiceNumber` on `confirmedBookings` (P1, P2); `showInvoiceEditor` (`admin_invoices.dart:851`) takes no booking number.
- The shared table lists every column in "Columns", including `_deep` (`widgets/app_table.dart:588–593`), and exports whatever is visible (P13).
- The dialog theme sets no `insetPadding` (`lib/core/theme/app_theme.dart:273`), so Material's 40px side margins apply and the Add booking overflow sum holds (P48). The two estimates that could not be run (P27, P48) were re-worked from the code and come out the same.
- The server refuses the voucher endpoint to staff without `vouchers.issue` or `bookings.update` (`server/app.js:1013`) (P57).

Corrected rather than refuted (7): P5 wording (a lost connection does not make the service vanish), P6 (cancel-only staff are always refused), P20 severity (major to blocker), P25 (the tile row cannot be mouse-dragged at all), S18 name (title is lower-cased), S20 ("Save & New" does not empty the service's own fields), and three per-file cells in the design-system table (totals were right).
