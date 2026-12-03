# Quotations list, quotation bookings, masters, PDF actions and vouchers — audit

Verified 2026-12-03 by an independent re-read: 2 refuted, 5 corrected, 1 screens added, 7 problems added.

Group G04. Phase 0 (describe today). Read-only on the product; evidence is the code at the cited `path:line` and the project's own golden renders in `test/goldens/`. Nothing here was run in a browser.

## Summary for synthesis

**What these screens are for.** The sidebar section **Quotations** opens a module with three tabs: `QUOTATIONS` (the list of saved quotations and the way into the builder), `BOOKINGS & VOUCHERS` (confirmed bookings created from quotations, and the form that issues price-free travel vouchers), and `MASTERS` (read-only rate lists, admin only). Three shared pieces also live here: the six-button stored-PDF action set, the helper that issues and opens a voucher for the Procurement Desk and the Booking CRM, and the finance register's per-row voucher PDF download.

**Count.** 22 audited surfaces: 8 tabs, 3 panels, 3 banners, 2 menus, 1 dialog, 5 shared or embedded widgets. 62 problems: 4 blocker, 32 major, 26 minor. 20 business-logic flags. 2 of the first report's problems were refuted on verification (listed at the end).

**The five worst problems.**
1. **G04-P1 / G04-P2 (blocker)** — the quotations table and the bookings table do not scroll up and down. They sit in an `Expanded` box and `AppTable` only scrolls sideways; every other section wraps the same table in a scroll view. Past roughly 8–11 rows the rest of the list and the pager are below the screen and unreachable.
2. **G04-P29 (blocker)** — "Issued this session" is wiped when staff leave the VOUCHERS tab (for example to pick the next booking). The voucher number and its download buttons are gone, the console has no voucher history, and issuing again allocates a new number.
3. **G04-P5 (blocker)** — Duplicate silently replaces the autosaved draft shown on the "Continue where you left off" card (one autosave slot, written every 4 seconds and again when the builder closes). "New quotation" at least shows a restore banner in the builder; Duplicate does not. **G04-P6** — "Discard draft" deletes it in one click with no confirm.
4. **G04-P3 / G04-P4 / G04-P28 (major)** — the list needs 1,640px and the bookings table 1,380px, so on every laptop the row actions start off-screen and the quotation number prints as `MFLY-UMR-20…` (visible in the project's own 1440px golden). On a phone the page above the table is taller than the screen (G04-P21).
5. **G04-P30 / G04-P31 / G04-P59 (major)** — one click issues a numbered voucher with no confirmation and no summary of who it is for; when the server returns no PDF link (always, in the native engine) staff get six grey buttons and an instruction that does not apply to vouchers; and a slow or refused request is reported as "Could not reach the quotation system … try again" although the gateway's own message says the job has not failed and must not be re-clicked — each extra press allocates another voucher number.

Also high: KPI numbers that do not match what their tap shows (P7, P8); three buttons — Preview, Print, Download — that all do the same thing (P14, P49); failures that say nothing (P10, P11, P12, P55) or print raw exception text (P52); the Procurement / Booking CRM voucher opens in a new tab only after a network wait, which the project's own notes say browsers block, and leaves no link on screen (P53, raised to major); developer wording on screen throughout (P15, P24, P34, P38, P43, P44, P47).

**Found on verification.** Seven problems were added (P58–P64): row WhatsApp and Email open with no recipient; the gateway's "still running" and refusal messages are replaced by a connection error; the green "Voucher issued" line names no quotation and outlives the form; filters reset on every tab switch while search is remembered; the voucher picker re-downloads everything each time; "New quotation" wraps into the middle of the page at 1440px; the "Sample rows" note shows before the rate lists have loaded. One business-logic flag matters for the list above all: **every save from the builder writes the saver's name as preparer and status Draft**, so a quotation an admin corrects leaves its owner's "Your quotations" list (flag 18).

**What is already good.** Honest states are the house style: the list has a delayed table skeleton, an explained error with "Try again", and a background refresh that keeps rows on screen. PDF buttons are disabled with the reason rather than faking a file. The voucher "not ready" case is a dialog listing what to fix, not an error. The voucher picker, the booking-row prefill, the resume card, the PDF status chip and the status-colour mapping are all sound ideas that only need restyling. Every `IconButton` in these files has a tooltip.

**Design system.** All seven files are 100% the OLDER console system (`cc.*` 71 uses, `AppType.*` 39, `AppSpace/AppRadius/AppShadows` 12); zero `AdminColors` / `AdminSpacing` / `AdminRadius` / `AdminShadow`. The task brief lists `quotation/*.dart` under the newer "Mavens Live" tokens — for these files that is not the case.

**Hard constraints touched.** Numbering patterns (`admin_quotation_models.dart:166`); pricing math (`:517`); voucher money rule (`admin_quotation_bookings.dart:525`, `quotation_adapter.dart:1601`); gateway actions `quotationBookings`, `quotationVoucher`, `quotationMasters`, `quotationSave`, `quotationPdfStore`, `quotationStatus`; enum **labels are wire values** (status, client type, discount type, rate basis, voucher scope) so display text can only change through a separate display map; PDF theme (Premium/Simple, an admin-only default) and language entry points, including the voucher renderer's own theme dispatch; the gateway's "still running, do not re-click" rule; and one surprise for the language gate — `showPrintLanguageDialog` has **no caller in `lib/`** today (see Business-logic flags).

## Files covered

| File | Lines | Range read |
|---|---|---|
| `lib/features/admin/quotation/admin_quotation_list.dart` | 939 | 1–939 |
| `lib/features/admin/quotation/admin_quotation_bookings.dart` | 822 | 1–822 |
| `lib/features/admin/quotation/admin_quotation_masters.dart` | 350 | 1–350 |
| `lib/features/admin/quotation/quotation_pdf_actions.dart` | 324 | 1–324 |
| `lib/features/admin/voucher_action.dart` | 73 | 1–73 |
| `lib/features/admin/widgets/voucher_pdf_button.dart` | 46 | 1–46 |
| `lib/features/admin/quotation/admin_quotation_models.dart` | 686 | 1–686 |
| `lib/features/admin/quotation/quotation_adapter.dart` | 1,720 | 1–1720 (what each action does; must-keep record; not audited as a screen) |
| `lib/core/utils/export/print_language.dart` | 174 | 1–174 (must-keep record only) |
| `lib/features/admin/quotation/document/document_pdf.dart` | 41 | 1–41 (entry points) |
| `lib/features/admin/quotation/document/document_models.dart` | 543 | 1–66, 405–470, class list (theme, language, voucher guard) |
| `lib/features/admin/quotation/document/document_wiring.dart` | 490 | 1–40, 100–180, 420–490, function list |
| `lib/features/admin/quotation/document/voucher_pdf.dart` | 301 | 1–35, function list |
| `lib/features/admin/quotation/document/document_pdf_fonts.dart` | 137 | 55–80, class list |
| `lib/features/admin/quotation/document/render_sample_pdfs.dart` | 54 | 1–30 |
| `quotation_pdf_premium.dart` (819), `quotation_pdf_simple.dart` (516), `document_pdf_theme.dart` (648), `document_strings.dart` (641), `document_samples.dart` (489) | — | function list only: PDF design is out of scope |

Also opened to follow calls and to see what staff really get: `widgets/admin_quotation_button.dart` (the module's three tabs), `widgets/admin_ui.dart` and `widgets/app_table.dart` (shared components these screens use), `quotation_draft_store.dart`, parts of `admin_quotation_builder.dart` (autosave and reopen), `lib/data/admin_api.dart:115–215`, the three call sites of the shared voucher pieces, and the golden renders `test/goldens/phase1-list-rows.png` and `phase1-vouchers-tab.png`.

## Screen inventory

How the module is put together (`lib/features/admin/widgets/admin_quotation_button.dart:42–68`): the sidebar entry **Quotations** (`admin_dashboard.dart:479–481`, gate `_any`) builds `AdminQuotationModule`, a `TabBar` with `'QUOTATIONS'`, `'BOOKINGS & VOUCHERS'`, `'MASTERS'` over a `TabBarView`. There is no URL per tab.

### G04-S1 Quotations
- **Where:** `admin_quotation_list.dart:78` (`AdminQuotationList`). **Reached from:** sidebar "Quotations" › tab `QUOTATIONS`. **Who:** every signed-in user; a super admin sees all rows, everyone else only rows where `preparedBy == viewer.name` (`:175–177`). **Purpose:** find a saved quotation, open it, get its PDF, start a new one.
- **Primary action:** `New quotation` (filled button with a plus, `:439–443`) — opens the popup flow `showNewQuotationFlow`, then the builder (`:274–287`).
- **Data shown:** title "Quotations", subtitle `'All quotations — ADMIN view'` or `'Your quotations — STAFF view'` (`:400–403`). Table columns (`:523–612`): "Quotation No", "Date" (21 Oct 2026 form), "Customer", "Type", "Client" (B2C/B2B), "Pax", "Net Total (PKR)" (as `Rs 45,000`, bold), "Status" (coloured pill), "PDF" (dot + `'PDF stored'` / `'No PDF yet'`). Above the table: the table's own search box (hint `'Search number, customer…'`), a row count ("2 rows") and a "Columns" chip (from `AppTable`). No "Prepared by" column, no valid-until.
- **Actions:** filter dropdowns `Status` ("Status: All statuses" + the nine statuses), `Type` ("Type: All types" + eight types), `Client` ("Client: All", B2C, B2B) (`:405–425`); refresh icon, tooltip `'Refresh'`, turns into a small spinner while reloading (`:428–438`); `New quotation`; column header click sorts; clicking anywhere on a row opens it in the builder (`onOpen: _openExisting`, `:516`); the row action cluster G04-S5.
- **Loading:** `ConsoleTableSkeleton` in place of the table (`:487–488`); the toolbar, resume card and notice stay. **Empty:** `'No quotations'` with `'Quotations issued in the system will appear here.'` (admin) or `'Quotations you prepare will appear here.'` (`:512–515`) — the same text when a filter hides everything. Search with no match: the table's own "Nothing matches …" with "Clear the search". **Error (first load):** cloud-off icon, `'Could not load quotations'`, the adapter's message or `'Could not load the quotations. Check the connection and try again.'`, button `Try again` (`:489–500`). **Error (refresh):** nothing shown — rows stay (`:155–156`, `:163`).
- **Feedback:** a save in the builder puts the row in the list at once and a background reload follows (`:227–258`, `:260–269`). No message on refresh success or failure.
- **Destructive:** none on the list itself (see S3 and S5).
- **Forms:** none. Filters apply at once.
- **Narrow (~390px):** breaks. The table is in `Expanded` with no vertical scroll (`:502–503`); its minimum width is 9 × 120 + 560 = 1,640px (`:511`, `app_table.dart:329–338`), so it scrolls sideways on anything narrower; the fixed blocks above it (wrapped toolbar, four 190px cards, notice, resume card) are taller than a phone screen.
- **Design system:** old (`cc`, `AppType`, `AppSpace`, `SectionToolbar`, `FilterDropdown`, `AppTable`, `StatCard`, `StatusPill`, `EmptyState`).

### G04-S2 KPI strip (Drafts / Sent to customer / Confirmed / Follow-up needed)
- **Where:** `admin_quotation_list.dart:627` (`_kpiStrip`). **Reached from:** top of the list once it has loaded without error (`:446`). **Who:** as the list; counts the viewer's rows before the dropdown filters. **Purpose:** four counts that double as shortcuts to the Status filter.
- **Primary action:** none.
- **Data:** four `StatCard`s, label in capitals: "DRAFTS" (caption `'incl. 1 autosaved draft'` when a draft is autosaved), "SENT TO CUSTOMER" (`'waiting for reply'`), "CONFIRMED" (`'bookings created'`), "FOLLOW-UP NEEDED" (`'follow up soon'`, warning colour).
- **Actions:** tapping a card sets the Status filter to Draft, Sent, Confirmed, or Follow-up (`:649`, `:656`, `:663–664`, `:672–673`). No selected state; a second tap does nothing new.
- **Counting rules** (`:630–637`): Drafts = status Draft; Sent to customer = Sent **or** Follow-up; Confirmed = Confirmed, Partially Paid, Fully Paid, Paid Closed; Follow-up needed = Follow-up.
- **Loading / Empty / Error:** hidden while loading or on error; shows zeros when there are no rows.
- **Narrow:** risky — fixed 190px cards (`admin_ui.dart:47`) in a `Wrap`; one per row on a phone (about 400px of height); "FOLLOW-UP NEED…" is already cut at desktop width (golden).
- **Design system:** old.

### G04-S3 Continue where you left off
- **Where:** `admin_quotation_list.dart:683` (`_continueCard`). **Reached from:** shown when the browser holds an autosaved draft for the signed-in name (`:447`, store key `mf.quotation.autosave.<name>`). **Who:** the viewer's own draft on this computer. **Purpose:** resume or drop the one unfinished new quotation.
- **Primary action:** `Continue building` (filled) — opens the builder with the draft at the saved step (`:308–323`).
- **Data:** heading `'Continue where you left off'`; `'<Type> · <customer or Unnamed customer> · <n> travellers'`; a progress bar; `'Step 2 of 7 — Hotels · 29% complete'`; green `'Autosaved 2 minutes ago'`.
- **Actions:** `Continue building`; `Discard draft` (small red text button, `:768–774`) — clears the slot at once (`:325–328`).
- **Feedback:** the card disappears. No message, no Undo. **Destructive:** `Discard draft` does not confirm.
- **Narrow:** risky — a three-part `Row` (icon, text, button column) that cannot wrap (`:702`).
- **Design system:** old (one `Colors.white` literal at `:711`).

### G04-S4 Numbering notice ('Numbers are issued by the web app on save…')
- **Where:** `admin_quotation_list.dart:452`. **Reached from:** above the table until dismissed. **Who:** everyone. **Purpose:** explain where numbers come from and that old quotations are elsewhere.
- **Text:** `'Numbers are issued by the web app on save (MFLY-<TYPE>-<YEAR>-<NNNN>) — this screen never invents one. Older quotations live in the Sheets system until the full-history list lands.'` with a lock icon.
- **Actions:** close icon, tooltip `'Dismiss'`; remembered in localStorage `mf.quotation.numberingBanner.dismissed` (errors reading or writing it are swallowed, `:122–124`, `:479–481` — harmless).
- **Narrow:** ok (text wraps). **Design system:** old.

### G04-S5 Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp, Duplicate, More actions, Open)
- **Where:** `admin_quotation_list.dart:797` (`_rowActions`), plus the table's own trailing icon (`app_table.dart:890–902`). **Reached from:** right end of each row, in a 560px slot. **Purpose:** act on one quotation.
- **Primary action:** `Open / Edit` (filled, pencil icon) — opens the builder for that number (`:847–857`, `_openExisting` `:289–305`; the builder then loads the record with `getQuotation`).
- **Actions, left to right:**
  - `Open / Edit` — as above.
  - `Download PDF` (outlined) — `openExternal(link)`: opens the stored PDF link in a new tab (`:824–834`). Disabled with tooltip `'PDF not stored yet — save the PDF to Drive first'` when no link.
  - printer icon, tooltip `'Print PDF'` — the same `openExternal(link)` (`:862–866`).
  - chat icon, tooltip `'Share on WhatsApp'` — opens `https://wa.me/?text=…` with the share text (no phone number is passed, so WhatsApp asks who to send to) (`:867–873`).
  - copy icon, tooltip `'Duplicate'` — reads the quotation, opens the builder with a copy: no number, status Draft, payments cleared, prepared by the viewer (`:333–391`).
  - three-dot icon, tooltip `'More actions'` — menu G04-S6.
  - the table's small "open in new" icon, tooltip `'Open'` — the same as `Open / Edit`.
- **Link rule:** stored `pdfUrl`, else `https://drive.google.com/file/d/<id>/view` (`quotation_pdf_actions.dart:39–45`).
- **Loading:** none while Duplicate reads the record. **Error:** Duplicate shows a snackbar — the adapter's message, or `'Could not load that quotation to duplicate it.'`, or for a Sheets-only record `'<number> was saved in the Sheets system — its lines cannot be duplicated here yet. Open it to work on the original.'` (`:340–349`, `:382–390`). The link actions never report a failure.
- **Destructive:** Duplicate replaces any existing autosaved draft without warning (see G04-P5).
- **Narrow:** breaks — the cluster is a fixed 520px box (`:839–840`) inside the 560px slot.
- **Design system:** old; two hard-coded `fontSize: 12.5` button styles (`:832`, `:855`).

### G04-S6 More actions (Preview PDF / Copy link / Email)
- **Where:** `admin_quotation_list.dart:879`. **Reached from:** the three-dot icon in S5.
- **Items:** `Preview PDF` (opens the link in a new tab — the same as Download and Print), `Copy link` (clipboard, snackbar `'PDF link copied'`), `Email` (opens `mailto:` with subject `'Quotation <number> — MavensFLY Travel & Tours'` and the share text; no address filled in).
- **Empty / Error:** all three items are greyed out when there is no PDF, with no reason shown. **Design system:** old (Material `PopupMenuButton` + `ListTile`).

### G04-S7 Bookings & vouchers
- **Where:** `admin_quotation_bookings.dart:104`. **Reached from:** sidebar "Quotations" › tab `BOOKINGS & VOUCHERS`. **Who:** every signed-in user; no staff scope. **Purpose:** container for two inner tabs.
- **Primary action:** none.
- **Shown:** title `'Bookings & vouchers'`, subtitle `'Confirmed work — money-free by design'`, a second tab bar `'CONFIRMED BOOKINGS'` / `'VOUCHERS'` directly under the module's tab bar.
- **Narrow:** risky (two stacked tab bars plus a title take about 170px before any content). **Design system:** old.

### G04-S8 CONFIRMED BOOKINGS
- **Where:** `admin_quotation_bookings.dart:179` (`_BookingsTab`). **Who:** everyone, all bookings. **Purpose:** see the bookings created when quotations were confirmed and act on one.
- **Primary action:** `Issue voucher` (filled, on every row) — does not issue; it fills the quotation number into the VOUCHERS tab and switches to it (`:165–168`, `:351–354`).
- **Data:** an explanatory paragraph `'Setting a quotation to a confirmed status creates MFLY-BKG-YYYY-NNNN in the confirmed bookings register. Bookings carry no money columns — operations work from the itinerary, never the price.'` (`:299–302`); table columns "Booking No", "Quotation", "Customer", "Type", "Pax", "Take-off", "Return", "Status" (plain text) (`:368–416`); search hint `'Search bookings'`. No money columns by design (`:29–54`).
- **Actions:** refresh icon, tooltip `'Refresh'` (`:306–310`); row click and `Open quotation` (outlined) open the quotation in the builder (`:251–268`); `Issue voucher`; the table's own `'Open'` icon; column sort.
- **Loading:** `ConsoleTableSkeleton` replaces the whole tab, including on Refresh and on return from the builder (`:272–274`, `:267`). A result less than 60 seconds old is reused without loading (`:199–216`). **Empty:** `'No bookings yet'` / `'Confirmed quotations appear here as MFLY-BKG-YYYY-NNNN bookings.'` **Error:** `'Could not load bookings'`, message, `Try again` (`:275–288`).
- **Feedback:** none. **Destructive:** none.
- **Narrow:** breaks — same non-scrolling `Expanded` table (`:314–315`); minimum width 8 × 120 + 420 = 1,380px (`:320`).
- **Design system:** old.

### G04-S9 VOUCHERS
- **Where:** `admin_quotation_bookings.dart:425` (`_VouchersTab`). **Reached from:** the inner tab, or a booking row's `Issue voucher`. **Who:** no gate in the UI. **Purpose:** issue a travel voucher for a confirmed quotation.
- **Primary action:** `Issue voucher` (filled, receipt icon; reads `'Issuing…'` and is disabled while busy, `:627–631`) — calls `adapter.issueVoucher(quotationNo, scope, carriesAmounts: false)` → gateway `quotationVoucher` (`:525–529`, `quotation_adapter.dart:1608`).
- **Layout, top to bottom:** heading `'Pick a confirmed quotation'` and the picker (G04-S10); heading `'Quotation number'` and a text box (hint `'MFLY-UMR-2026-0001'`); heading `'Voucher scope'` and seven pill choices `FULL` `HOTEL` `TRANSPORT` `ZIYARAT` `VISA` `FLIGHT` `TOUR` (FULL preselected); an info box `'Vouchers are price-free with an APPROVED stamp. Any amount in the voucher view-model is refused before a MFLY-VCH-YYYY-NNNN number is issued.'`; the button; then the result and "Issued this session" (G04-S11).
- **Validation:** only on submit — empty number gives `'Pick a quotation above, or enter its number — a voucher needs its MFLY number.'` in red under the button (`:512–517`). No format check, no required mark. Typing clears the error.
- **Error:** the adapter or server message as received, in red under the button (for example a refusal, or `'The quotation system did not return a voucher number.'`), or `'Could not issue the voucher. Nothing was issued. Try again.'` (`:536–549`).
- **Feedback:** green `'Voucher issued: MFLY-VCH-…'` under the button, then the six stored-PDF buttons (G04-S17) for it (`:638–662`). No toast.
- **Destructive / irreversible:** issuing allocates a real number; there is no confirmation.
- **Narrow:** risky — the form scrolls and the scope pills wrap, but the issued rows (S11) do not.
- **Design system:** old (`ConsoleSelectCard`, raw `TextField` with a hand-built border).

### G04-S10 Pick a confirmed quotation (voucher picker)
- **Where:** `admin_quotation_bookings.dart:723` (`_picker`). **Purpose:** choose the quotation instead of typing its number (must-keep).
- **Data:** a search box (hint `'Search number or customer…'`) over a list, at most 220px tall, of every quotation with a confirmed-family status (`'<number>'` / `'<customer> · <type> · <status>'`) followed by every booking (`'<booking no> › <quotation no>'` / `'<customer> · <type> · booking'`) (`:735–750`). It is loaded with `listQuotations()` + `listBookings()` when the tab opens (`:483–505`); not scoped to the viewer.
- **Actions:** tap a line → the number goes into the text box and the line gets a green tick.
- **Loading:** a thin `LinearProgressIndicator`. **Empty:** `'No confirmed quotations match — type the number below.'` **Error:** amber `'Could not load the confirmed list — type the number below.'`, no retry (`catch (_)` at `:497`).
- **Narrow:** ok. **Design system:** old.

### G04-S11 Issued this session
- **Where:** `admin_quotation_bookings.dart:663`. **Reached from:** appears after the first voucher is issued. **Purpose:** keep the vouchers just issued at hand.
- **Data:** heading `'Issued this session'`; `'Vouchers issued here stay listed for re-download and sharing. The full voucher log stays in the system record — a console history view needs a read action that does not exist yet.'`; one card per voucher: number, scope pill, `'for <quotation no>'`, and the six stored-PDF buttons.
- **State:** the list is a field of the tab's own state (`:457`); it is lost when the tab is left.
- **Narrow:** risky — the title row cannot wrap (`:687–701`). **Design system:** old.

### G04-S12 Rate masters
- **Where:** `admin_quotation_masters.dart:21`. **Reached from:** sidebar "Quotations" › tab `MASTERS`. **Who:** `Department.superAdmin` only (`:40`, `:90`). **Purpose:** look at the rate lists the builder picks from.
- **Primary action:** none (read-only by design).
- **Shown:** title `'Rate masters'`, subtitle `'Single source of truth — edited in the ADMIN workbook'`; a note `'Rates edited here would bypass the workbook's locks, the rate-change log, and the sync fingerprints — so this screen is intentionally read-only. Edit in the Admin workbook; staff copies refresh on sync (~2 min, or SYNC ALL).'`; when sample data is in use a second note `'Sample rows for now — the live masters need the approved script update. Rates shown are 0 (no rate stored).'` (`:127–142`); then a scrollable tab bar `HOTEL`, `VISA`, `TRANSPORT + ZIYARAT`, `SERVICE CATALOG`, `QUOTATION TYPES`, `RATE CHANGE LOG`.
- **Data calls:** `getMasters` for hotel, visa, transport, service in parallel (`:57–59`) → gateway `quotationMasters` (transport also asks for `ziyarat`).
- **Narrow:** ok. **Design system:** old.

### G04-S13 HOTEL / VISA / TRANSPORT + ZIYARAT / SERVICE CATALOG (rate master tabs)
- **Where:** `admin_quotation_masters.dart:196` (`_masterTab`). **Purpose:** show one list.
- **Data:** heading such as `'HOTEL — rate master'`; `'<n> rows from the ADMIN workbook — read-only here.'` or `'No rows in this master yet. Rows are edited in the ADMIN workbook.'`; a wrap of chips naming the workbook's columns (16 for hotel, 11 for the others; `admin_quotation_models.dart:623–685`); one card per row: name, then city · stars · room type (hotel) / duration (visa) / route · vehicle (transport) / route (service), then `'B2C adult: SAR 450 · B2B adult: SAR 420'` and `' · Extra bed: SAR 60'` when set; a rate of 0 prints `—`; a closing paragraph about the six rate columns and the child/infant rule.
- **Actions:** none (the chips are not tappable).
- **Loading:** centred `CircularProgressIndicator` (`:197–199`). **Empty:** the sentence above. **Error:** `'Could not load masters'` + message + `Try again` — shown on all four tabs if any one list failed (`:200–213`).
- **Narrow:** ok. **Design system:** old (Material `Chip`, `Card`, `ListTile`).

### G04-S14 QUOTATION TYPES
- **Where:** `admin_quotation_masters.dart:293`. **Data:** heading `'Quotation types'`; `'Quotation types are DATA (QUOTATION TYPES tab): a new business line is a new row, not new code.'`; eight cards such as `'Umrah Full Package (UMR)'` / `'Sections: Hotel · Visa · Transport & Ziyarat · Flights / Tours / Other'`. Built from the code's own list (`QuotationType.values`), not loaded. **Actions:** none. **Design system:** old (default elevated `Card`, unlike the flat cards in S13).

### G04-S15 RATE CHANGE LOG
- **Where:** `admin_quotation_masters.dart:338`. **Data:** a history icon, `'Rate change log'`, `'Every master edit in the Admin workbook is logged here with who, what, and when. Staff cannot edit or clear this log.'` Nothing is loaded; the tab never shows an entry. **Design system:** old.

### G04-S16 Masters are admin-only
- **Where:** `admin_quotation_masters.dart:91`. **Reached from:** the `MASTERS` tab for anyone who is not a super admin. **Data:** lock icon, `'Masters are admin-only'`, `'Rate masters live in the ADMIN workbook. Your workspace carries a read-only copy, refreshed automatically on sync.'` **Actions:** none. The four rate requests are still sent (`initState` `:43–46`). **Design system:** old.

### G04-S17 Stored-PDF actions (Preview PDF / Print PDF / Download PDF / WhatsApp / Copy link / Email)
- **Where:** `quotation_pdf_actions.dart:172` (`QuotationPdfActions`, panel form). **Reached from:** VOUCHERS tab under "Voucher issued" and in each issued row (`admin_quotation_bookings.dart:654`, `:704`); the builder's review step once a number exists (`admin_quotation_builder.dart:2795`). **Purpose:** open or share one stored PDF.
- **Primary action:** none (six equal outlined buttons in a `Wrap`).
- **Actions:** `Preview PDF`, `Print PDF`, `Download PDF` — all three `openExternal(link)` (`:134–143`); `WhatsApp` — `wa.me` with the customer's number when the caller passes one, else the share picker (`:145–147`); `Copy link` — clipboard + snackbar `'PDF link copied'` (`:149–155`); `Email` — `mailto:` with subject `'<Quotation|Voucher> <number> — MavensFLY Travel & Tours'` (`:157–163`).
- **Share text:** `'Assalam-o-Alaikum <customer>, your <Quotation|Voucher> <number> from MavensFLY Travel & Tours is ready: <link>'` — never an amount (`:49–58`).
- **Empty (no PDF):** all six disabled, each with a tooltip, and a grey line `'PDF not stored yet — save the PDF to Drive first'` under them (`:226–233`). **Error:** none reported for the link actions.
- **Narrow:** ok (wraps). **Design system:** old.

### G04-S18 PDF actions (compact menu)
- **Where:** `quotation_pdf_actions.dart:238`. **Reached from:** nowhere in `lib/` today — only tests build `compact: true`. A 32px share icon, tooltip `'PDF actions'` (or the not-stored reason, disabled), with the items `Preview PDF`, `Print PDF`, `Download PDF`, `Share on WhatsApp`, `Copy link`, `Email`. **Design system:** old.

### G04-S19 Issue-and-open voucher (snackbar 'Voucher <number> for <subject>')
- **Where:** `voucher_action.dart:30` (`issueAndOpenVoucher`). **Reached from:** Procurement Desk request card `Issue voucher` / `Open voucher` (`admin_hotel_desk.dart:4344–4350`, call at `:4375`, → `POST /admin/voucher/<requestId>`); Booking CRM booking detail, the `Voucher` button (or the voucher number once issued) on each booked service (`booking_detail.dart:377–383`, `:611–619`, → `POST /admin/booking-voucher/<booking>/<component>`). **Who:** decided by the callers. **Purpose:** get the voucher link, open it, report.
- **Flow:** await the call → `openExternal(link.url)` (new tab) → snackbar `'Voucher <number> for <subject>'` (`:37–40`). On HTTP 409 → dialog G04-S20. Any other failure → snackbar with the raw exception text (`:70–72`).
- **Loading:** none in the helper (the Procurement Desk shows its own 15px spinner; the Booking CRM shows none). **Design system:** old.

### G04-S20 <subject> is not ready for a voucher
- **Where:** `voucher_action.dart:43`. **Data:** title `'<subject> is not ready for a voucher'`; `'A voucher states what a traveller has been promised, so it is only issued once the booking behind it exists:'`; one line per blocker from the server, each starting `- `. **Actions:** `Close`. **Narrow:** ok (standard `AlertDialog`). **Design system:** old (plain Material dialog, `AppType.bodySmall`).

### G04-S21 Download voucher PDF (finance row button)
- **Where:** `voucher_pdf_button.dart:19`. **Reached from:** each row of the finance vouchers register, shown when the user has the `export` finance permission (`admin_finance.dart:792–797`). **Purpose:** save one accounting voucher as a PDF.
- **Action:** a 16px download icon, tooltip `'Download voucher PDF'` → `printVoucherPdf(...)`, a PDF built in the browser and handed to `deliverPdf` (`lib/core/utils/export/voucher_pdf.dart:391–403`). Shown for voided vouchers too (stamped VOID in the PDF).
- **Loading / feedback / error:** none; the call is not awaited and errors are not caught.
- **Design system:** old (`cc.ink500`).

### G04-S22 Sample rows notice ('Sample rows for now — the live masters need the approved script update…') [added on verification]
- **Where:** `admin_quotation_masters.dart:127`. **Reached from:** above the six inner tabs of Rate masters whenever `widget.adapter.mastersIsMock` is true. **Who:** super admin only. **Purpose:** warn that the rows below are built-in samples with no rates.
- **Text:** `'Sample rows for now — the live masters need the approved script update. Rates shown are 0 (no rate stored).'` in the same pale box as the read-only note above it (`:108–123`); no icon, no action.
- **State rule:** the flag is a static that starts as "sample" and turns off only after a live list has loaded (`quotation_adapter.dart:889–899`); the notice does not wait for the load to finish (see G04-P64).
- **Narrow:** ok (text wraps). **Design system:** old.

## UX problems

Severity: blocker = staff cannot finish a task, or data can be lost or wrong, or a failure is silent; major = likely confusion or a mistake; minor = polish. Ordered by ID; the screen each belongs to is in brackets.

- blocker: 4
- major: 32
- minor: 26

### G04-P1 — blocker — responsive [G04-S1]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:503`
- **Code / label:** `child: AppTable<QuotationRow>(`
- **What staff experience:** The table sits in an Expanded box with nothing that scrolls up and down (AppTable only scrolls sideways, lib/features/admin/widgets/app_table.dart:466; Invoices, Leads and Booking CRM wrap the same table in a SingleChildScrollView, e.g. lib/features/admin/admin_invoices.dart:269). Each row is about 46px, so on a 900px-high window roughly 8 to 11 quotations fit — fewer when the resume card and the notice are showing. Every quotation below that, and the page arrows (50 rows per page), are cut off under the bottom edge and cannot be reached except by searching or re-sorting.
- **Fix:** Give the list one scrolling region (table body scrolls, header and toolbar stay), so every row and the pager are reachable at any window height.

### G04-P2 — blocker — responsive [G04-S8]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:315`
- **Code / label:** `child: AppTable<AdminBooking>(`
- **What staff experience:** Same defect as the quotations list: the bookings table is placed in an Expanded box with no vertical scrolling, so bookings past the first screenful and the pager cannot be reached.
- **Fix:** Same scrolling list pattern as the quotations table.

### G04-P3 — major — responsive [G04-S5]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:511`
- **Code / label:** `actionsWidth: 560,`
- **What staff experience:** The table needs 9 columns x 120px + 560px of actions = 1,640px (minimum-width rule at lib/features/admin/widgets/app_table.dart:329-338). On every laptop the content area is narrower, so the table scrolls sideways and Print, WhatsApp, Duplicate and 'More actions' start off the right edge; the project's own 1440px-wide golden (test/goldens/phase1-list-rows.png) shows 'Download PDF' already clipped. At 390px the actions are four screen-widths away.
- **Fix:** Keep the number, customer and one actions menu inside the visible width at every size; move secondary actions into a row menu and switch to cards on a phone.

### G04-P4 — major — status-clarity [G04-S1]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:526`
- **Code / label:** `label: 'Quotation No',`
- **What staff experience:** At the scrolled layout each flexible column gets about 108px, so 'MFLY-UMR-2026-0315' prints as 'MFLY-UMR-20…' and 'Umrah Full Package' as 'Umrah Full Pac…' (both visible in test/goldens/phase1-list-rows.png). Every Umrah quotation of the year shows the same truncated number; staff cannot tell rows apart without opening them.
- **Fix:** Give the number column a fixed width that fits the full MFLY number in tabular figures and never truncate it.

### G04-P5 — blocker — destructive-confirm [G04-S5] (text corrected on verification)
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:377`
- **Code / label:** `initialDraft: copy,`
- **What staff experience:** Duplicate opens the builder with the copy as an unsaved new quotation (no number). The builder autosaves any unsaved new quotation into the single per-user draft slot every 4 seconds, and once more when it closes (lib/features/admin/quotation/admin_quotation_builder.dart:159-176 and 347-354). So if the 'Continue where you left off' card was showing another unfinished quotation, pressing Duplicate replaces that draft with the copy - even if staff back out at once - with no warning and no way back. 'New quotation' behaves differently: there the builder shows a banner 'You have an autosaved draft for ... Restore it, or discard it and start fresh.' (builder lines 1090-1137); the Duplicate path passes initialDraft and skips that offer (builder lines 331-343). Leaving a new quotation without pressing 'Restore draft' still overwrites the old draft on the way out.
- **Fix:** Before opening a copy while an autosaved draft exists, ask 'You have an unfinished quotation for <customer>. Continue it, or replace it with this copy?', and never overwrite the stored draft until staff have answered.

### G04-P6 — major — destructive-confirm [G04-S3]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:771`
- **Code / label:** `'Discard draft',`
- **What staff experience:** One click on the small red text under 'Continue building' deletes the autosaved quotation at once: no question, no Undo, no message. A slip of the mouse loses the work the card exists to protect.
- **Fix:** Confirm ('Discard the unfinished quotation for <customer>?') or delete with a 10-second Undo toast.

### G04-P7 — major — status-clarity [G04-S2]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:652`
- **Code / label:** `label: 'Sent to customer',`
- **What staff experience:** The card counts Sent plus Follow-up (lines 631-635) but tapping it filters to Sent only (line 656), so whenever there are follow-up quotations the card's number is larger than the rows it opens (corrected after the consolidated audit's check: the earlier '5 and 3' was an illustration, not a measurement). 'Confirmed' counts four statuses — Confirmed, Partially Paid, Fully Paid, Paid Closed (line 636) — and its tap shows only Confirmed (line 664). The same follow-up quotations are counted again under 'Follow-up needed', so the four cards do not add up to anything.
- **Fix:** Make every card's number equal the rows its tap shows (filter by the same set it counts) and count each quotation once.

### G04-P8 — major — status-clarity [G04-S2]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:648`
- **Code / label:** `caption: _autosave != null ? 'incl. 1 autosaved draft' : null,`
- **What staff experience:** The Drafts card says 'incl. 1 autosaved draft', but the number counts only saved quotations with status Draft (line 630); the autosaved draft lives in this browser and is not in the list. A staff member with one autosaved draft and nothing saved reads '0 — incl. 1 autosaved draft'.
- **Fix:** Either add the autosaved draft to the count or word it '+ 1 unsaved draft on this computer'.

### G04-P9 — minor — status-clarity [G04-S2]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:667`
- **Code / label:** `label: 'Follow-up needed',`
- **What staff experience:** A tapped card shows no selected state and a second tap does not clear it; the only sign is the Status dropdown changing, and the only way back is to pick 'Status: All statuses'. The label is cut to 'FOLLOW-UP NEED…' on the fixed 190px card (lib/features/admin/widgets/admin_ui.dart:47; visible in test/goldens/phase1-list-rows.png).
- **Fix:** Selected state on the active card, tap again to clear, and a card wide enough for its own label.

### G04-P10 — major — error-state [G04-S1]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:156`
- **Code / label:** `if (!keepRows) _error = e.message;`
- **What staff experience:** Pressing Refresh, or coming back from the builder, reloads in the background. If that reload fails the spinner simply stops: the old rows stay and nothing says the list is out of date. Staff believe they are looking at the current list.
- **Fix:** On a failed refresh keep the rows and show a toast or inline note 'Could not refresh — showing the list from <time>' with Retry.

### G04-P11 — major — error-state [G04-S1]
- **Where:** `lib/features/admin/quotation/quotation_adapter.dart:1227`
- **Code / label:** `_lastListSkipped = skipped;`
- **What staff experience:** A saved quotation whose record has an unknown type, client type or status, or no date, is dropped from the list (lines 1269-1300). The count of dropped rows is kept in lastListSkipped but no screen reads it (no use outside the adapter), so the quotation is simply missing and nobody is told.
- **Fix:** Show 'N quotations could not be shown' with the numbers when the adapter reports skipped rows.

### G04-P12 — major — error-state [G04-S8]
- **Where:** `lib/features/admin/quotation/quotation_adapter.dart:1356`
- **Code / label:** `_lastBookingsSkipped = skipped;`
- **What staff experience:** A booking with no take-off or return date, or an unknown type, client type or status, is dropped from the bookings list (lines 1360-1386); the skipped count is never shown. The booking exists on the server but is invisible here, and so cannot be picked for a voucher from the row.
- **Fix:** Show the skipped count with the booking numbers; list incomplete bookings with a 'missing dates' mark instead of hiding them.

### G04-P13 — major — empty-state [G04-S1]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:512`
- **Code / label:** `emptyTitle: 'No quotations',`
- **What staff experience:** When a filter (or a tapped KPI card) hides every row, the table says 'No quotations — Quotations you prepare will appear here.', the same words as a brand-new account. Nothing says a filter is on and there is no 'Clear filters'.
- **Fix:** Two empty states: first use ('No quotations yet' with a 'New quotation' button) and filtered ('Nothing matches these filters' with 'Clear filters').

### G04-P14 — major — consistency [G04-S5]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:864`
- **Code / label:** `tooltip: enabled ? 'Print PDF' : notStoredTip,`
- **What staff experience:** 'Download PDF', 'Print PDF' and 'Preview PDF' all run the same line, openExternal(link): each opens the stored file in a new browser tab. Nothing is downloaded and no print dialog opens. Staff try all three looking for the one that prints.
- **Fix:** One action 'Open PDF' (print and download happen in the viewer), or make Print and Download do what they say.

### G04-P15 — major — label-jargon [G04-S4]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:466`
- **Code / label:** `'Numbers are issued by the web app on save (MFLY-<TYPE>-<YEAR>-<NNNN>) — this screen never invents one. Older quotations live in the Sheets system until the full-history list lands.'`
- **What staff experience:** A travel agent reads a note about 'the web app', angle-bracket placeholders, a screen that 'never invents' numbers and a 'full-history list' that has not 'landed'. The one useful fact — older quotations are not in this list — is buried at the end.
- **Fix:** Plain words: 'A quotation gets its number when you save it. Quotations made before <date> are still in Google Sheets.'

### G04-P16 — minor — label-jargon [G04-S1]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:402`
- **Code / label:** `? 'All quotations — ADMIN view'`
- **What staff experience:** The subtitle reads 'All quotations — ADMIN view' or 'Your quotations — STAFF view': role names in capitals from the old spreadsheet system, not something staff call themselves.
- **Fix:** 'All quotations' for admins, 'Your quotations' for everyone else.

### G04-P17 — major — hierarchy [G04-S5]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:850`
- **Code / label:** `label: const Text('Open / Edit'),`
- **What staff experience:** Every row carries its own filled navy 'Open / Edit' button, the same weight as 'New quotation' in the header and 'Continue building' on the resume card. A full page shows a dozen primary buttons, and each row has three ways to do the same thing: click the row, 'Open / Edit', and the table's own small 'Open' icon (lib/features/admin/widgets/app_table.dart:890-902), which uses the 'opens in a new tab' glyph although it opens in the same window.
- **Fix:** One primary button per screen ('New quotation'); the row opens by its number link, with quiet icon actions and one menu.

### G04-P18 — minor — feedback [G04-S5]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:336`
- **Code / label:** `final saved = await widget.adapter.getQuotation(r.number);`
- **What staff experience:** Duplicate reads the quotation from the server before anything happens. On a slow connection the icon gives no sign it was pressed, so staff press again and can open two copies.
- **Fix:** Show a busy state on the row (or a 'Copying…' toast) until the builder opens.

### G04-P19 — minor — label-jargon [G04-S5]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:343`
- **Code / label:** `'${r.number} was saved in the Sheets system — its lines cannot be duplicated here yet. Open it to work on the original.'`
- **What staff experience:** The refusal is honest but speaks of 'the Sheets system' and 'its lines'; and the advice to open it leads to a builder that warns saving would replace the stored quotation.
- **Fix:** 'This quotation was made in Google Sheets, so it cannot be copied here.' and disable Duplicate on such rows with that reason.

### G04-P20 — minor — navigation-dead-end [G04-S5] (text corrected on verification)
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:801`
- **Code / label:** `const notStoredTip = 'PDF not stored yet — save the PDF to Drive first';`
- **What staff experience:** The row already says 'No PDF yet' in its PDF column (lines 587-611), but the reason the PDF buttons are greyed out appears only as a tooltip (hover on a computer, long press on a touch screen), and it tells staff to 'save the PDF to Drive first' - an action that is not on this screen (the 'Save PDF to Drive' button is on the builder's last step, lib/features/admin/quotation/admin_quotation_builder.dart:2759). In the 'More actions' menu all three items are simply grey with no reason.
- **Fix:** Beside 'No PDF yet' offer a direct 'Create PDF' action that opens the quotation at the step where the PDF is saved; give the greyed menu items the same plain reason.

### G04-P21 — major — responsive [G04-S1]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:446`
- **Code / label:** `if (!_loading && _error == null) _kpiStrip(),`
- **What staff experience:** On a phone the fixed blocks above the table stack up: the toolbar wraps to several rows, the four 190px KPI cards stack one per row, the notice wraps to five lines and the resume card keeps a three-part Row (line 702). Together they are taller than the screen, and because the page itself does not scroll the table gets no room at all.
- **Fix:** Let the whole page scroll on narrow screens: collapsed filters, a horizontally scrolling KPI strip, the resume card stacked, quotations as cards.

### G04-P22 — major — status-clarity [G04-S1]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:176`
- **Code / label:** `.where((r) => _isAdmin || r.preparedBy == widget.viewer.name)`
- **What staff experience:** An admin sees every staff member's quotations in one list, but no column shows who prepared each one and there is no filter by staff member, so the admin cannot see whose quotation it is without opening it.
- **Fix:** Add a 'Prepared by' column and filter to the admin view.

### G04-P23 — major — hierarchy [G04-S7]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:154`
- **Code / label:** `Tab(text: 'CONFIRMED BOOKINGS'),`
- **What staff experience:** Inside the sidebar section there is a tab bar (QUOTATIONS / BOOKINGS & VOUCHERS / MASTERS), then the heading 'Bookings & vouchers', then a second tab bar (CONFIRMED BOOKINGS / VOUCHERS). Rate masters stacks a six-tab bar the same way. Two rows of capital-letter tabs with no URL: staff lose track of where they are and cannot link a colleague to it.
- **Fix:** One navigation model: Quotations, Bookings, Vouchers and Rates as sibling views with one level of tabs at most.

### G04-P24 — major — label-jargon [G04-S8]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:299`
- **Code / label:** `'Setting a quotation to a confirmed status creates MFLY-BKG-YYYY-NNNN in the confirmed bookings register. Bookings carry no money columns — operations work from the itinerary, never the price.'`
- **What staff experience:** The paragraph above the table, and the subtitle 'Confirmed work — money-free by design' (line 146), describe the system's design rules ('register', 'money columns', 'by design') rather than telling staff what the list is for.
- **Fix:** 'Bookings are created when a quotation is confirmed. Prices are not shown here.'

### G04-P25 — minor — consistency [G04-S8]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:354`
- **Code / label:** `label: const Text('Issue voucher'),`
- **What staff experience:** The filled 'Issue voucher' button on a booking row does not issue anything: it switches to the VOUCHERS tab with the number filled in, where a second 'Issue voucher' button does the work. A filled button on every row again competes for attention.
- **Fix:** Label the row action 'Create voucher…' (it opens the form) and keep 'Issue voucher' for the one button that issues.

### G04-P26 — minor — consistency [G04-S8]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:413`
- **Code / label:** `label: 'Status',`
- **What staff experience:** Booking status is plain text here while the same statuses are coloured pills in the Quotations list (admin_quotation_list.dart:582).
- **Fix:** Use the same status pill everywhere a quotation status is shown.

### G04-P27 — minor — status-clarity [G04-S8]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:211`
- **Code / label:** `DateTime.now().difference(at) < const Duration(seconds: 60)) {`
- **What staff experience:** Reopening the tab within 60 seconds reuses the last list. A booking created a moment ago by confirming a quotation is not there, and nothing says the list is a minute old; staff think the confirmation failed. Pressing Refresh, or coming back from 'Open quotation', blanks the whole table to a skeleton instead of keeping the rows.
- **Fix:** Show 'Updated <time>' beside Refresh, refresh in the background keeping rows, and reload after a status change.

### G04-P28 — major — responsive [G04-S8]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:320`
- **Code / label:** `actionsWidth: 420,`
- **What staff experience:** The bookings table needs 8 x 120px + 420px = 1,380px, so it scrolls sideways on a 1366px laptop and the two row buttons start off-screen; on a phone they are three screen-widths away.
- **Fix:** Fit the row into the available width (number, customer, dates, one action); cards on a phone.

### G04-P29 — blocker — navigation-dead-end [G04-S11]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:457`
- **Code / label:** `final List<QuotationVoucherResult> _sessionIssued = [];`
- **What staff experience:** The text promises 'Vouchers issued here stay listed for re-download and sharing', but the list is held inside the VOUCHERS tab's own state, which Flutter throws away when the tab is left (no keep-alive; the bookings tab next door needs a static cache for the same reason, lines 199-203). Going back to CONFIRMED BOOKINGS to pick the next booking — the flow the row button sets up — wipes the list. The voucher number and its buttons are gone, there is no voucher history anywhere in the console, and issuing again allocates another number.
- **Fix:** Hold the issued-vouchers list at module level for the whole session, and show the last voucher on its booking row.

### G04-P30 — major — destructive-confirm [G04-S9]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:630`
- **Code / label:** `label: Text(_busy ? 'Issuing…' : 'Issue voucher'),`
- **What staff experience:** One click issues a numbered voucher that cannot be taken back, with no step that says who it is for: the form shows only a quotation number in a text box and a scope chip. Each press allocates a new MFLY-VCH number (the server counts re-issues, functions/quotation-native.js:1453-1460), so a wrong pick or a second click leaves stray vouchers in the log.
- **Fix:** Show the chosen booking as a summary (number, customer, dates) and confirm 'Issue a <scope> voucher for <customer>?'; warn when one was already issued.

### G04-P31 — major — navigation-dead-end [G04-S9]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:657`
- **Code / label:** `kindLabel: 'Voucher',`
- **What staff experience:** When the server returns a voucher number without a PDF link, all six buttons under 'Voucher issued' are grey with the line 'PDF not stored yet — save the PDF to Drive first'. There is no such action for a voucher anywhere on this tab. The native server engine always returns an empty link (functions/quotation-native.js:1440-1443, 'No native voucher PDF renderer yet'), so in that mode a number is used and staff can never get the document here.
- **Fix:** When there is no PDF say 'Voucher issued. The PDF is not available yet' with what to do next; hide share buttons that can never work.

### G04-P32 — minor — consistency [G04-S10]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:748`
- **Code / label:** `sub: '${b.customer} · ${b.type.label} · booking',`
- **What staff experience:** Each confirmed quotation appears twice in the picker: once as the quotation and once as its booking ('MFLY-BKG-… › MFLY-UMR-…'). Both fill the same number and both light up as selected, so the list looks twice as long as it is.
- **Fix:** One line per booking showing booking number, quotation number and customer.

### G04-P33 — minor — error-state [G04-S10]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:502`
- **Code / label:** `'Could not load the confirmed list — type the number below.'`
- **What staff experience:** Any failure loading the picker is caught without detail (catch (_) at line 497) and shown as one amber line with no Retry; staff must leave the tab and come back to try again.
- **Fix:** Add a Retry link and keep the typed-number fallback.

### G04-P34 — major — label-jargon [G04-S9]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:617`
- **Code / label:** `'Vouchers are price-free with an APPROVED stamp. Any amount in the voucher view-model is refused before a MFLY-VCH-YYYY-NNNN number is issued.'`
- **What staff experience:** Staff are told about a 'voucher view-model' and a number pattern in the middle of a form. The useful part — vouchers never show prices — is lost.
- **Fix:** 'Vouchers never show prices. They are stamped APPROVED.'

### G04-P35 — minor — label-jargon [G04-S9]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:587`
- **Code / label:** `Text('Voucher scope', style: AppType.h3()),`
- **What staff experience:** The choices read FULL, HOTEL, TRANSPORT, ZIYARAT, VISA, FLIGHT, TOUR in capitals under the heading 'Voucher scope'. 'Scope' and 'FULL' are system words; a new agent does not know FULL means every service on the booking. (The capital words are also the values sent to the server, lib/features/admin/quotation/quotation_adapter.dart:1610, so only the display text may change.)
- **Fix:** Heading 'What should the voucher cover?' with 'Everything', 'Hotel only', … as display text mapped to the same server values.

### G04-P36 — minor — form-validation [G04-S9]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:577`
- **Code / label:** `hintText: 'MFLY-UMR-2026-0001',`
- **What staff experience:** The number box has no label inside, no required mark and no format check; its grey hint looks like a filled-in value (see test/goldens/phase1-vouchers-tab.png). Errors, including the server's own ('No booking found for …'), appear under the button, not at the field.
- **Fix:** Label and validate the field inline, look the number up before enabling 'Issue voucher', and show errors at the field.

### G04-P37 — minor — feedback [G04-S9]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:656`
- **Code / label:** `customer: '',`
- **What staff experience:** The share buttons for a voucher are built with an empty customer name and no phone, so WhatsApp opens the contact picker and the message reads 'Assalam-o-Alaikum, your Voucher MFLY-VCH-… is ready' with no name — although the booking's customer is known on this screen.
- **Fix:** Pass the picked booking's customer (and WhatsApp number when known) into the share actions.

### G04-P38 — minor — label-jargon [G04-S11]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:668`
- **Code / label:** `'Vouchers issued here stay listed for re-download and sharing. The full voucher log stays in the system record — a console history view needs a read action that does not exist yet.'`
- **What staff experience:** Staff are told the console 'needs a read action that does not exist yet' — a note to developers printed on the screen.
- **Fix:** 'Vouchers you issue today are listed here. Older vouchers are not shown in the console yet.'

### G04-P39 — minor — responsive [G04-S11]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:698`
- **Code / label:** `'for ${v.quotationNo}',`
- **What staff experience:** Each issued-voucher row puts the voucher number, the scope pill and 'for MFLY-…' in one Row with no wrapping (lines 687-701); at about 390px the three do not fit and the text is clipped.
- **Fix:** Stack the row on narrow screens.

### G04-P40 — major — consistency [G04-S7]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:145`
- **Code / label:** `title: 'Bookings & vouchers',`
- **What staff experience:** The console has two different things called confirmed bookings (this tab reads the quotation system's MFLY-BKG list through the gateway; the sidebar 'Booking CRM' reads the Firestore collection confirmedBookings, lib/features/admin/booking_repo.dart:58) and four things called vouchers: this tab's MFLY-VCH travel voucher, the Procurement Desk 'Issue voucher', the Booking CRM per-service 'Voucher', and the finance 'Vouchers' section, which are accounting entries. A new staff member cannot tell which screen is the real booking or where to make the document a traveller needs.
- **Fix:** Name them apart everywhere ('Travel voucher' against 'Accounting voucher'; 'Quotation bookings' against 'Booking CRM') and cross-link the two booking views.

### G04-P41 — major — error-state [G04-S13]
- **Where:** `lib/features/admin/quotation/admin_quotation_masters.dart:200`
- **Code / label:** `if (_error != null) {`
- **What staff experience:** The four lists load separately so that 'one failing tab never hides the others' (comment at lines 53-56), but every tab checks the single shared _error, so one failed list replaces all four tabs with 'Could not load masters'.
- **Fix:** Keep an error per list: show the lists that loaded and a Retry on the one that failed.

### G04-P42 — major — empty-state [G04-S15]
- **Where:** `lib/features/admin/quotation/admin_quotation_masters.dart:343`
- **Code / label:** `title: 'Rate change log',`
- **What staff experience:** The tab says 'Every master edit in the Admin workbook is logged here with who, what, and when' — and shows nothing, ever. No log is loaded; the tab is a description of a feature dressed as an empty state. An admin waits for entries that will never appear.
- **Fix:** Remove the tab, or say 'The change log is kept in the rates workbook; it is not shown here.'

### G04-P43 — major — label-jargon [G04-S12]
- **Where:** `lib/features/admin/quotation/admin_quotation_masters.dart:117`
- **Code / label:** `'Rates edited here would bypass the workbook\'s locks, the rate-change log, and the sync fingerprints — so this screen is intentionally read-only. Edit in the Admin workbook; staff copies refresh on sync (~2 min, or SYNC ALL).'`
- **What staff experience:** The admin reads about 'locks', 'sync fingerprints' and 'SYNC ALL' and is told to 'Edit in the Admin workbook' with no link to it. The subtitle is 'Single source of truth — edited in the ADMIN workbook' (line 106).
- **Fix:** 'Rates are view-only here. Change them in the rates workbook.' with an 'Open rates workbook' link if the address is known.

### G04-P44 — major — status-clarity [G04-S13]
- **Where:** `lib/features/admin/quotation/admin_quotation_masters.dart:138`
- **Code / label:** `'Sample rows for now — the live masters need the approved script update. Rates shown are 0 (no rate stored).'`
- **What staff experience:** When the live lists are not available the tab shows invented rows named 'SAMPLE — Mock Hotel (not a real rate)' (lib/features/admin/quotation/quotation_adapter.dart:736). The note says rates are shown as 0, but they print as a dash (line 191), and the line under each heading still says 'N rows from the ADMIN workbook — read-only here.' (line 226) about rows that are not from the workbook.
- **Fix:** A clear 'Sample data — real rates are not connected yet' badge on the table itself, and no claim that the rows come from the workbook.

### G04-P45 — minor — consistency [G04-S13]
- **Where:** `lib/features/admin/quotation/admin_quotation_masters.dart:198`
- **Code / label:** `return const Center(child: CircularProgressIndicator());`
- **What staff experience:** The rate lists load behind a bare spinner while the quotations and bookings tables in the same module show a table skeleton.
- **Fix:** Same table skeleton for all three.

### G04-P46 — major — hierarchy [G04-S13]
- **Where:** `lib/features/admin/quotation/admin_quotation_masters.dart:237`
- **Code / label:** `label: Text(c, style: AppType.bodySmall()),`
- **What staff experience:** Each list starts with up to 16 chips naming columns ('B2B Child', 'Season', 'Validity', …). They look like filters and do nothing. The cards below show only two of the six rates (B2C adult and B2B adult, lines 282-284), so child and infant rates, the child/infant rule, meal, season and validity are named but never shown. With no search or sorting, a few hundred hotels is one long scroll.
- **Fix:** A real read-only table with those columns, a search box and sorting; drop the chips.

### G04-P47 — minor — label-jargon [G04-S14]
- **Where:** `lib/features/admin/quotation/admin_quotation_masters.dart:302`
- **Code / label:** `'Quotation types are DATA (QUOTATION TYPES tab): a new business line is a new row, not new code.'`
- **What staff experience:** A sentence for programmers ('DATA', 'not new code') heads the list, and each type is followed by 'Sections: Hotel · Visa · …' with a three-letter code in brackets and no explanation that the code is the number prefix.
- **Fix:** 'The kinds of quotation you can make, the prefix each number starts with, and the sections each one includes.'

### G04-P48 — major — navigation-dead-end [G04-S16]
- **Where:** `lib/features/admin/quotation/admin_quotation_masters.dart:93`
- **Code / label:** `title: 'Masters are admin-only',`
- **What staff experience:** Every staff member sees the 'MASTERS' tab, opens it and gets a lock: 'Rate masters live in the ADMIN workbook. Your workspace carries a read-only copy, refreshed automatically on sync.' — words about a spreadsheet workspace they may not use. The four rate requests are still sent for them in the background (initState at line 45 runs before the admin check).
- **Fix:** Hide the tab from staff who cannot use it and do not load its data for them.

### G04-P49 — major — consistency [G04-S17]
- **Where:** `lib/features/admin/quotation/quotation_pdf_actions.dart:143`
- **Code / label:** `void _print(String link) => openExternal(link);`
- **What staff experience:** In the shared six-button panel 'Preview PDF', 'Print PDF' and 'Download PDF' are three buttons with one behaviour: each opens the stored link in a new tab (lines 134-143). Staff press 'Print PDF' and get a browser tab.
- **Fix:** One 'Open PDF' button, plus real Print and Download only if they do those things.

### G04-P50 — minor — consistency [G04-S17]
- **Where:** `lib/features/admin/quotation/quotation_pdf_actions.dart:211`
- **Code / label:** `label: 'WhatsApp',`
- **What staff experience:** The same six actions exist in three forms with different words: the panel says 'WhatsApp', the compact menu says 'Share on WhatsApp' (line 301), and the list row has its own hand-built copy (admin_quotation_list.dart:797-938) with icon-only buttons. The compact menu itself is used nowhere in lib/.
- **Fix:** One shared document-actions component with one set of labels.

### G04-P51 — minor — error-state [G04-S17]
- **Where:** `lib/features/admin/quotation/quotation_pdf_actions.dart:134`
- **Code / label:** `void _download(String link) => openExternal(link);`
- **What staff experience:** Preview, Print, Download, WhatsApp and Email all hand a link to the browser and never check the result; if the browser blocks the new tab or no mail program is set up, nothing happens and nothing is said. Only 'Copy link' confirms ('PDF link copied').
- **Fix:** If the link could not be opened, say so and offer 'Copy link' instead.

### G04-P52 — major — error-state [G04-S19]
- **Where:** `lib/features/admin/voucher_action.dart:71`
- **Code / label:** `messenger.showSnackBar(SnackBar(content: Text('$e')));`
- **What staff experience:** Any failure other than 'not ready' prints the raw exception text in a snackbar — for example 'Exception: API answered 502 with no JSON.' or 'Exception: Sign in as staff first.' (lib/data/admin_api.dart:149 and 163), or a timeout's technical name after 30 seconds.
- **Fix:** Map failures to plain sentences ('Could not reach the server. The voucher was not issued. Try again.') with a Retry.

### G04-P53 — major — feedback [G04-S19] (severity corrected: was minor)
- **Where:** `lib/features/admin/voucher_action.dart:40`
- **Code / label:** `SnackBar(content: Text('Voucher ${link.number} for $subject')));`
- **What staff experience:** The helper waits for the server and only then opens the voucher in a new browser tab (lines 37-38). The project's own note says browsers block a tab that is opened after a wait ('awaiting ... first pushes the launch into a later microtask and Chrome and Safari block it', lib/core/widgets/external_links.dart:30-36). When that happens the only result is a snackbar that reads like a label ('Voucher V-123 for REQ-45') with no 'Open' link, and pressing the button again repeats the same wait-then-open. The helper shows no progress itself; the Booking CRM caller adds none (lib/features/admin/booking_detail.dart:378-383), so the button can sit idle for up to 30 seconds.
- **Fix:** Busy state on the pressed button; when the voucher is ready show 'Voucher <number> is ready' with an 'Open' button the user presses (a direct click is never blocked).

### G04-P55 — major — error-state [G04-S21]
- **Where:** `lib/features/admin/widgets/voucher_pdf_button.dart:38`
- **Code / label:** `onPressed: () => printVoucherPdf(`
- **What staff experience:** The icon starts building a PDF and returns at once: no busy state while it builds, no message when the file is saved, and if the build fails the error is never caught, so nothing at all happens. Staff click again and again.
- **Fix:** Await the build: spinner on the icon, 'Voucher PDF downloaded' toast, plain error with Retry.

### G04-P57 — minor — consistency [G04-S1]
- **Where:** `lib/features/admin/quotation/admin_quotation_models.dart:31`
- **Code / label:** `transportZiyarat('TRN', 'Transport+Ziyarat', 'T'),`
- **What staff experience:** The same thing is written three ways: the type is 'Transport+Ziyarat' (Type filter and Type column), the builder step is 'Transport & Ziyarat' (admin_quotation_list.dart:787) and the rates tab is 'TRANSPORT + ZIYARAT' (admin_quotation_masters.dart:151). 'Custom/Other' and the status 'Paid Closed' are spreadsheet labels shown as they are.
- **Fix:** One display name per thing ('Transport & Ziyarat'), kept apart from the codes and status words the server expects.

### G04-P58 — minor — feedback [G04-S5] [added on verification]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:871`
- **Code / label:** `? () => openExternal(quotationWhatsAppUrl(text: shareText()))`
- **What staff experience:** 'Share on WhatsApp' on a row is built without a phone number, and 'Email' in the More actions menu without an address (lines 896-901), because the list row carries only the customer's name (QuotationRow, lines 35-70). WhatsApp opens its 'choose a contact' screen and the mail window opens with an empty To line; staff have to find the customer again by hand although the number and email were typed into the quotation.
- **Fix:** Carry the customer's WhatsApp number and email on the row (they are in the stored quotation the list already reads) and pass them, so the chat or email opens addressed to the customer; keep the contact picker only as the fallback.

### G04-P59 — major — error-state [G04-S9] [added on verification]
- **Where:** `lib/features/admin/quotation/quotation_adapter.dart:676`
- **Code / label:** `'Could not reach the quotation system. Check the connection '`
- **What staff experience:** Voucher issue, the bookings list and the rate lists all go through one gateway call. If that call ends in anything other than a finished job - the server refuses the request (lib/data/admin_api.dart:51-53), or the job is still running after 90 seconds ('Still running — the Gateway is taking longer than usual. It has NOT failed: check again shortly, do not re-click.', lib/data/admin_api.dart:107-108) - the adapter throws that message away and shows 'Could not reach the quotation system. Check the connection and try again.' (lines 674-679). On the VOUCHERS tab that tells staff to press 'Issue voucher' again while the first request may still be issuing a number, and every press allocates a new voucher number. A refusal for lack of permission reads as a network fault.
- **Fix:** Keep the gateway's own meaning: 'The voucher is still being issued. Do not press again; check in a minute.' for a slow job, the server's reason for a refusal, and 'check the connection' only for a real network failure.

### G04-P60 — minor — status-clarity [G04-S9] [added on verification]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:645`
- **Code / label:** `'Voucher issued: ${_issued!.voucherNo}',`
- **What staff experience:** After a voucher is issued the green line reads only 'Voucher issued: MFLY-VCH-…'; it does not say for which quotation or what it covers. It stays on screen when staff pick the next quotation or type another number (picking and typing clear the error but not this line, lines 583 and 811-814), so a new number in the box sits above the previous voucher's success message and buttons until 'Issue voucher' is pressed again.
- **Fix:** 'Voucher MFLY-VCH-… issued for <customer> (<quotation no>, Hotel only)'; move it into the issued list as soon as the form changes.

### G04-P61 — minor — consistency [G04-S1] [added on verification]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:98`
- **Code / label:** `QuotationStatus? _statusFilter;`
- **What staff experience:** The Status, Type and Client filters (and a tapped KPI card) live only in this tab's own state (lines 98-100). Switching to BOOKINGS & VOUCHERS or MASTERS and back, or leaving the Quotations section, rebuilds the list: the filters silently return to 'All' and the table reloads behind a skeleton, while the search text, sort and page of the same table are remembered for the session (lib/features/admin/widgets/app_table.dart:173-185). Staff come back to a list that is half as they left it.
- **Fix:** Remember the filters with the rest of the table state for the session and show active filters as removable chips.

### G04-P62 — minor — perceived-performance [G04-S10] [added on verification]
- **Where:** `lib/features/admin/quotation/admin_quotation_bookings.dart:486`
- **Code / label:** `widget.adapter.listQuotations(),`
- **What staff experience:** Every time the VOUCHERS tab opens, the picker downloads the whole 'quotations' collection again (every quotation with its full contents, lib/features/admin/quotation/quotation_adapter.dart:924-931) and starts a second bookings job through the gateway, which is checked every 1.5 seconds (lib/data/admin_api.dart:106); the 60-second reuse kept by the CONFIRMED BOOKINGS tab (lines 199-216) is not shared with it. Staff who press 'Issue voucher' on a booking row wait behind a thin progress bar for a list the previous tab had just loaded. The Quotations list makes the same full download on every open, Refresh and return from the builder (lib/features/admin/quotation/admin_quotation_list.dart:143).
- **Fix:** One session cache of quotations and bookings shared by the module's tabs: show the picker at once from it and refresh in the background.

### G04-P63 — minor — hierarchy [G04-S1] [added on verification]
- **Where:** `lib/features/admin/quotation/admin_quotation_list.dart:442`
- **Code / label:** `label: const Text('New quotation'),`
- **What staff experience:** The header gives the title half the width and the controls the other half (SectionToolbar, lib/features/admin/widgets/admin_ui.dart:323-328). Three filters, Refresh and the button do not fit in that half at 1440px, so 'New quotation' drops to a second line and sits in the middle of the page under the filters, about twice the height of the controls above it (test/goldens/phase1-list-rows.png). The one primary action is neither at the top right nor lined up with anything.
- **Fix:** Primary button fixed at the top right of the page header; filters in their own bar under the KPI strip.

### G04-P64 — minor — status-clarity [G04-S22] [added on verification]
- **Where:** `lib/features/admin/quotation/admin_quotation_masters.dart:127`
- **Code / label:** `if (widget.adapter.mastersIsMock)`
- **What staff experience:** The note 'Sample rows for now — the live masters need the approved script update. Rates shown are 0 (no rate stored).' is driven by a flag that starts as 'sample' and only turns off after a live list has loaded (lib/features/admin/quotation/quotation_adapter.dart:889-899). The note does not wait for the load: the first time the tab is opened in a session it shows above the spinner even where real rates are connected and disappears when the rows arrive, and if that first load fails for a network reason it stays, next to 'Could not load masters'. An admin is told the rates are samples when they are not.
- **Fix:** Decide 'sample or live' from the finished load and show the sample badge only on a list that actually returned sample rows.

## Business-logic flags (not UX fixes)

Each of these looks like a bug on screen but may be an intended business rule. None should be changed by the redesign without the owner's decision.

1. `lib/features/admin/quotation/admin_quotation_list.dart:176` — Staff scope is applied in the browser by comparing the row's preparedBy text with the viewer's display name, after the whole 'quotations' collection has been read (quotation_adapter.dart:924-927). **Why it looks odd:** A renamed staff member, or two people with the same name, see the wrong list; and every staff browser downloads every quotation with its totals before hiding them. It may be the intended 'ADMIN sees all, STAFF sees their own' rule, enforced only on screen.
2. `lib/features/admin/quotation/admin_quotation_bookings.dart:225` — The bookings tab and the voucher picker (lines 486-494) list every booking and every confirmed quotation to every signed-in user; 'Open quotation' (lines 251-266) then opens anyone's quotation, with prices, in the builder. **Why it looks odd:** The Quotations tab hides other people's quotations from staff, but the tab next to it lets the same staff open them. Operations may need all bookings, so it may be intended.
3. `lib/features/admin/quotation/admin_quotation_list.dart:631` — KPI 'Sent to customer' counts Sent plus Follow-up; 'Follow-up needed' counts Follow-up again; 'Confirmed' counts Confirmed, Partially Paid, Fully Paid and Paid Closed. Taps filter by one status only. **Why it looks odd:** Looks like a counting bug, but test/quotation_phase2_test.dart:479-480 records 'Sent 2 (sent+followUp)' as the intended numbers.
4. `lib/features/admin/quotation/admin_quotation_list.dart:351` — Duplicate keeps the original's frozen rates, exchange rate and discount, clears payments, sets status Draft and number empty, sets the draft's preparedBy to the viewer but leaves header.preparedBy as the original preparer (header copyWith at lines 354-357). **Why it looks odd:** A copy of an old quotation carries old rates and an old exchange rate instead of today's, and two 'prepared by' values that differ. Snapshot pricing is a stated rule of the system, so the frozen rates may be intended.
5. `lib/features/admin/quotation/admin_quotation_list.dart:570` — The Net Total cell prints rs(r.netTotalPkr.toInt()) (decimals cut off) while the same column's search and sort text uses toStringAsFixed(0) (rounded), line 564. **Why it looks odd:** Rs 373,450.60 shows as 'Rs 373,450' but is searched as '373451'. Stored totals are already rounded to whole rupees on save (quotation_adapter.dart:349), so this may never differ in practice.
6. `lib/features/admin/quotation/admin_quotation_bookings.dart:525` — Each press of 'Issue voucher' calls quotationVoucher, which allocates a new MFLY-VCH number every time (native engine: voucherCount + 1 and 'Re-issued', functions/quotation-native.js:1453-1460). **Why it looks odd:** The other two voucher paths are idempotent on purpose (lib/data/admin_api.dart:119-122: 'every press after the first returns the same number'). Re-issue with a new number may be the Sheets system's intended rule.
7. `lib/features/admin/quotation/admin_quotation_bookings.dart:658` — The voucher's PDF buttons work only when the server returns pdfUrl with the voucher number; the native engine stores pdfUrl '' (functions/quotation-native.js:1440-1443). **Why it looks odd:** Looks like a broken download, but it is a server feature that is not built yet; the UI rule 'never a dead button that pretends a PDF exists' is deliberate.
8. `lib/features/admin/quotation/admin_quotation_bookings.dart:78` — AdminVoucher.issue always throws (StateError when amounts are present, otherwise UnimplementedError) and is not called by any screen; the real issue path is adapter.issueVoucher with carriesAmounts: false. **Why it looks odd:** Dead-looking code, kept as a written statement of the price-free rule.
9. `lib/features/admin/quotation/quotation_adapter.dart:1367` — Bookings without both a take-off and a return date are skipped by the list parser; quotations with an unknown type, client type or status, or no date, are skipped too (lines 1269-1300). **Why it looks odd:** Looks like data loss on screen; the stated rule is 'skipped, never invented'. The counts are kept but never displayed.
10. `lib/features/admin/quotation/quotation_adapter.dart:896` — When the server answers 'unsupported action' for quotationMasters, the rate lists fall back to built-in sample rows with rate 0. **Why it looks odd:** Sample hotels on a rates screen look like a bug; it is a deliberate labelled fallback until the live read is switched on.
11. `lib/features/admin/quotation/quotation_pdf_actions.dart:66` — WhatsApp numbers: non-digits are stripped and a leading 0 becomes 92; a number typed without the leading 0 (3001234567) is used as it is. **Why it looks odd:** A number saved without 0 or +92 opens a chat with the wrong country code. The 0-to-92 rule is shared with the hotel desk and pinned by test/quotation_pdf_actions_test.dart:77-93.
12. `lib/features/admin/quotation/quotation_pdf_actions.dart:56` — The share message carries only the document number, the customer name and the link — never an amount. **Why it looks odd:** A quotation message with no price can look incomplete; the file header states it is deliberate (prices belong in the PDF, vouchers are price-free).
13. `lib/core/utils/export/print_language.dart:44` — showPrintLanguageDialog has no caller anywhere in lib/ (grep finds only its own file); the builder only calls PrintLanguagePreference.remember from its 'Document language' picker (admin_quotation_builder.dart:819, 866, 2649). **Why it looks odd:** The owner's order says every PDF action asks Urdu or English first. Today the choice is made once in the builder's last step, and the screens in this group open PDFs that were already rendered. It may be an agreed simplification ('one language truth'), or the dialog was never wired.
14. `lib/features/admin/widgets/voucher_pdf_button.dart:38` — The finance 'Download voucher PDF' button builds the accounting voucher PDF straight away, with no language question, and stays available on voided vouchers. **Why it looks odd:** No Urdu/English gate before a PDF is generated; accounting vouchers may be English-only by intent. Showing the button on voided rows is deliberate (file comment lines 15-18).
15. `lib/features/admin/quotation/admin_quotation_masters.dart:40` — Rate masters are shown only to Department.superAdmin and are read-only for everyone; rates are edited in the Google Sheets 'Admin workbook'. **Why it looks odd:** A console with no way to change rates looks unfinished; the file header says editing here would bypass the workbook's locks and audit log.
16. `lib/features/admin/quotation/admin_quotation_list.dart:203` — Status colours: Draft = waiting, Sent and Partially Paid = working, Follow-up = needs review, Confirmed / Fully Paid / Paid Closed = good, Cancelled = idle grey, Expired = bad red. **Why it looks odd:** Partially Paid sharing a colour with Sent, and Cancelled being quieter than Expired, may surprise; the mapping is written out as a decision in the comment at lines 191-202.
17. `lib/features/admin/quotation/admin_quotation_list.dart:239` — After a save in the builder the list shows the row at once with today's date and the locally computed total, then replaces it when the background reload returns. **Why it looks odd:** An edited old quotation briefly shows today's date; described as display-only ('never optimistic money').
18. `lib/features/admin/quotation/admin_quotation_list.dart:245` — [added on verification] Every save from the builder sends preparedBy = the signed-in person and status 'Draft' (lib/features/admin/quotation/admin_quotation_builder.dart:606-620; the draft's default status, quotation_adapter.dart:199 and 361), and the native server writer takes the payload's values first (functions/quotation-native.js:322-323). The list's instant row shows exactly that (lines 245-246). So when an admin, or a colleague who opened it from the bookings tab, saves someone else's quotation, it moves into the editor's name and out of the original preparer's 'Your quotations' list (scope rule at line 176), and its status pill reads Draft. **Why it looks odd:** A staff member's quotation vanishing from their list after a correction, and a Confirmed quotation showing Draft, look like bugs. 'The last person to save owns it' may be the intended rule; the status reset is also recorded as a builder flag in group G03. It needs the owner's decision, not a UI workaround.
19. `lib/features/admin/quotation/admin_quotation_bookings.dart:617` — [added on verification] The voucher form states 'Vouchers are price-free with an APPROVED stamp'. The native server stamps the voucher CANCELLED when the booking is cancelled, and refuses a booking that is neither confirmed nor cancelled (functions/quotation-native.js:1396-1404). **Why it looks odd:** A cancelled booking still gets a numbered voucher, stamped CANCELLED. It looks like a mistake but is written as a rule ('a cancelled booking prints a CANCELLED voucher'); the sentence on screen is then not always true.
20. `lib/features/admin/quotation/admin_quotation_bookings.dart:262` — [added on verification] 'Open quotation' on a booking row hands the builder a header with preparedBy = the viewer's own name; the bookings list carries no preparer at all (AdminBooking, lines 31-54). **Why it looks odd:** For a record whose lines cannot be loaded (made in Google Sheets, or a failed load) the builder keeps the header it was given (lib/features/admin/quotation/admin_quotation_builder.dart:439-446), so 'Prepared by' shows the person looking at it. Harmless when the full record loads and replaces the header; possibly intended as a placeholder.

## Must-keep behaviours found here

Restyle, never remove. Test files are listed where a test pins the exact text or key.

- List KPI strip: four tappable cards Drafts / Sent to customer / Confirmed / Follow-up needed that set the Status filter — `lib/features/admin/quotation/admin_quotation_list.dart:627`
- Test pins the four KPI labels as rendered ('DRAFTS', 'SENT TO CUSTOMER', 'CONFIRMED', 'FOLLOW-UP NEEDED'), the PDF chip texts, 'Open / Edit', 'Download PDF' and the 'Refresh' tooltip — `test/quotation_phase2_test.dart:482`
- Autosave draft restore: 'Continue where you left off' card with type, customer, travellers, step progress, 'Autosaved <age>', 'Continue building' and 'Discard draft' — `lib/features/admin/quotation/admin_quotation_list.dart:683`
- Test pins the continue card: 'Continue where you left off', 'Continue building', tapping 'Discard draft' removes the card — `test/quotation_phase2_test.dart:522`
- Autosave store: one localStorage slot per staff name ('mf.quotation.autosave.<name>'), new quotations only, cleared on successful save — `lib/features/admin/quotation/quotation_draft_store.dart:68`
- Popup-guided creation: 'New quotation' calls showNewQuotationFlow and opens the builder prefilled; cancelling opens nothing — `lib/features/admin/quotation/admin_quotation_list.dart:274`
- Per-row actions: Open / Edit, Download PDF, Print PDF, Share on WhatsApp, Duplicate, plus More actions (Preview PDF, Copy link, Email) and the row's Open — `lib/features/admin/quotation/admin_quotation_list.dart:797`
- Duplicate rule: same content, no number, status Draft, payments cleared, preparedBy = viewer; a Sheets-only record refuses with a message — `lib/features/admin/quotation/admin_quotation_list.dart:333`
- PDF status chip per row: 'PDF stored' / 'No PDF yet'; PDF actions disabled with the reason until a PDF link exists — `lib/features/admin/quotation/admin_quotation_list.dart:587`
- Refresh keeps rows on screen (background reload) and the list reloads after returning from the builder; saved row appears at once (optimistic row) — `lib/features/admin/quotation/admin_quotation_list.dart:133`
- Role scope: super admin sees all quotations, staff see their own (preparedBy) — `lib/features/admin/quotation/admin_quotation_list.dart:175`
- Quotation status colour mapping onto the shared StatusTone grammar — `lib/features/admin/quotation/admin_quotation_list.dart:203`
- List loading skeleton keyed 'console-table-skeleton' (delayed), error state 'Could not load quotations' with 'Try again' — `lib/features/admin/quotation/admin_quotation_list.dart:487`
- Tests pin the list error state text and the skeleton key for list and bookings — `test/quotation_console_phase1_test.dart:523`
- Remembered table state keys 'admin.quotations' and 'admin.quotation.bookings' (search, sort, columns, page survive leaving the section) — `lib/features/admin/quotation/admin_quotation_list.dart:504`
- Numbering formats are display patterns only; the UI never allocates MFLY-<TYPE>-<YEAR>-<NNNN>, MFLY-BKG-YYYY-NNNN or MFLY-VCH-YYYY-NNNN — `lib/features/admin/quotation/admin_quotation_models.dart:166`
- Enum labels are wire values: status.label, clientType.label, discountType.label, basis.label and scope.label are sent to and parsed from the server; type.code is the number prefix. Display text may change only through a separate display map — `lib/features/admin/quotation/quotation_adapter.dart:254`
- Pricing math: QuotationPricing (gross, discount types incl. Round To Total, blank discount = no discount, net) and default ROE 77 — `lib/features/admin/quotation/admin_quotation_models.dart:517`
- liveQuotationPricing — the one line-total grammar shared by screen and PDF; used by the list's optimistic row — `lib/features/admin/quotation/document/document_wiring.dart:107`
- Voucher picker: searchable list of confirmed quotations and bookings that fills the number; typed number stays as the fallback — `lib/features/admin/quotation/admin_quotation_bookings.dart:723`
- Booking row 'Issue voucher' pre-fills the voucher form's quotation number and switches to the VOUCHERS tab; 'Open quotation' opens the builder — `lib/features/admin/quotation/admin_quotation_bookings.dart:165`
- Test pins booking row actions, the prefill and 'Issued this session' after issuing — `test/quotation_phase2_test.dart:668`
- Voucher money rule: vouchers are price-free; issueVoucher is always called with carriesAmounts: false, a true value refuses before any call, and a server refusal is shown verbatim — `lib/features/admin/quotation/admin_quotation_bookings.dart:525`
- Voucher error codes and messages from the adapter (voucher_amount_local, voucher_failed) and server (voucher_refused, voucher_state_unknown) are shown as received — `lib/features/admin/quotation/quotation_adapter.dart:1601`
- Seven voucher scopes FULL / HOTEL / TRANSPORT / ZIYARAT / VISA / FLIGHT / TOUR (sent as scope.label) — `lib/features/admin/quotation/admin_quotation_models.dart:131`
- Bookings carry no money fields by construction (AdminBooking has no amount) — `lib/features/admin/quotation/admin_quotation_bookings.dart:31`
- Bookings list session reuse for 60 seconds; Refresh always re-reads — `lib/features/admin/quotation/admin_quotation_bookings.dart:199`
- Rate masters are read-only in the console; sample rows are labelled as samples (mastersIsMock) and a rate of 0 prints as a dash; four lists load in parallel — `lib/features/admin/quotation/admin_quotation_masters.dart:127`
- Stored-PDF link rule: stored URL first, else Drive view link from the file id, else disabled with 'PDF not stored yet — save the PDF to Drive first' — `lib/features/admin/quotation/quotation_pdf_actions.dart:39`
- Share text is amount-free: greeting, customer name, document kind and number, link — `lib/features/admin/quotation/quotation_pdf_actions.dart:49`
- WhatsApp link rule (digits only, leading 0 becomes 92, no phone opens the share picker) and mailto with subject '<kind> <number> — MavensFLY Travel & Tours' — `lib/features/admin/quotation/quotation_pdf_actions.dart:64`
- Tests pin the six action labels, the disabled reason text, 'PDF link copied' and the compact menu labels — `test/quotation_pdf_actions_test.dart:118`
- Voucher 409 'not ready' is a dialog listing blockers, not an error; issue is idempotent on the server for Procurement and Booking CRM — `lib/features/admin/voucher_action.dart:41`
- Finance voucher download stays available on voided vouchers; tooltip 'Download voucher PDF' pinned by test/voucher_pdf_button_test.dart:36 — `lib/features/admin/widgets/voucher_pdf_button.dart:37`
- PDF entry points (do not change designs): renderQuotationPdf dispatches on doc.theme to buildQuotationPdfPremium / buildQuotationPdfSimple; renderVoucherPdf to buildVoucherPdf — `lib/features/admin/quotation/document/document_pdf.dart:20`
- PDF theme choice: DocumentTheme premium ('premium') and simple ('simple'); stored per quotation and sent as theme.code; unknown codes fall back to premium — `lib/features/admin/quotation/document/document_models.dart:20`
- Document language: DocumentLanguage english ('en') and urdu ('ur'), per quotation, default English — `lib/features/admin/quotation/document/document_models.dart:42`
- Urdu/English pre-print language gate: showPrintLanguageDialog - title 'Print language · پرنٹ کی زبان', the line 'Choose the language for this document.', two choices 'English' and 'اردو (Urdu)' (Urdu can be shown disabled with a reason), buttons 'Cancel · منسوخ کریں' and 'Print · پرنٹ کریں'; cancelling returns nothing and the caller must not build the PDF; PrintLanguagePreference.last remembers the choice for the session (default English) (labels corrected on verification) — `lib/core/utils/export/print_language.dart:44`
- Stored PDF is rendered locally from the draft with the saved number (no SAMPLE banner) via buildQuotationDocumentFromDraft and stored with quotationPdfStore — `lib/features/admin/quotation/quotation_adapter.dart:1101`
- Voucher documents are price-free by construction: VoucherDocument.issue throws if any amount is present — `lib/features/admin/quotation/document/document_models.dart:414`
- Terms, included and excluded lists come from settings/docs (quotationTerms, quotationTermsUrdu, quotationIncluded, quotationExcluded) — `lib/features/admin/quotation/document/document_wiring.dart:426`
- PDF fonts and logos load through DocPdfFonts.init from assets/pdf/ with a built-in fallback — `lib/features/admin/quotation/document/document_pdf_fonts.dart:63`
- Golden renders that will need re-approval after a restyle: list rows, list skeleton, vouchers tab, stored-PDF actions panel — `test/phase1_goldens_test.dart:226`
- [added on verification] Voucher PDF entry points: buildVoucherDocument dispatches on doc.theme to the premium or simple voucher shell; buildVoucherPdf saves it; the renderer never prints an amount column (tables built price-free) — `lib/features/admin/quotation/document/voucher_pdf.dart:23`
- [added on verification] Default PDF theme is an admin-only setting: DocumentSettings.documentTheme, default premium, stored as {'documentTheme': code} — `lib/features/admin/quotation/document/document_models.dart:68`
- [added on verification] SAMPLE / PREVIEW rule on the PDF: a quotation document with no number is a sample (isSample: header.quotationNo.isEmpty) and a voucher with no number is a preview (isPreview) - the banner is decided by the data, never by the screen — `lib/features/admin/quotation/document/document_models.dart:372`
- [added on verification] Sample-PDF script (developer tool, not part of the app): main() writes eight sample PDFs - premium and simple, quotation and voucher, English and Urdu — `lib/features/admin/quotation/document/render_sample_pdfs.dart:19`
- [added on verification] Eight quotation types with their number prefix and section letters (H hotel, V visa, T transport and ziyarat, O flights / tours / other); the letters decide which builder steps exist and the list's resume card mirrors them (admin_quotation_list.dart:783-791) — `lib/features/admin/quotation/admin_quotation_models.dart:27`
- [added on verification] 'Confirmed family' = Confirmed, Partially Paid, Fully Paid, Paid Closed (isConfirmedFamily); it feeds the Confirmed KPI and the voucher picker — `lib/features/admin/quotation/admin_quotation_models.dart:80`
- [added on verification] One date shape and one money shape in the list: dayOf ('21 Oct 2026') and rs ('Rs 45,000') — `lib/features/admin/widgets/admin_ui.dart:994`
- [added on verification] Gateway honesty rule: a job that has not finished in time is reported as 'Still running … do not re-click', never as failed; a failed job keeps its recorded message and job id so code / issuedNumber can be re-read — `lib/data/admin_api.dart:107`

**Not found in these files:** the quotation *validity indicator* (the list row carries no valid-until date — see the comment at `lib/features/admin/quotation/admin_quotation_list.dart:623-626`; it lives in the builder, group G03).

## Backend contract touched

| Kind | Name | Where |
|---|---|---|
| firestore-read | quotations (whole collection, orderBy date desc) — the list | `lib/features/admin/quotation/quotation_adapter.dart:925` |
| firestore-read | quotations/{number} — reopen and Duplicate | `lib/features/admin/quotation/quotation_adapter.dart:984` |
| firestore-read | gatewayJobs/{jobId} — re-read of a failed job for code / issuedNumber | `lib/features/admin/quotation/quotation_adapter.dart:659` |
| firestore-read | settings/docs — terms and included/excluded for the local PDF render | `lib/features/admin/quotation/quotation_adapter.dart:697` |
| http | POST /admin/gateway (adminGateway) — transport for every quotation action | `lib/features/admin/quotation/quotation_adapter.dart:654` |
| gateway | quotationBookings | `lib/features/admin/quotation/quotation_adapter.dart:1340` |
| gateway | quotationVoucher {quotationNo, scope} | `lib/features/admin/quotation/quotation_adapter.dart:1608` |
| gateway | quotationMasters {kind: hotel|visa|transport|ziyarat|service} | `lib/features/admin/quotation/quotation_adapter.dart:819` |
| gateway | quotationSave {quotation, theme, quotationNo?} (reached through the builder opened from the list) | `lib/features/admin/quotation/quotation_adapter.dart:1454` |
| gateway | quotationPdfStore {quotationNo, theme, pdfBase64, fileName} | `lib/features/admin/quotation/quotation_adapter.dart:1530` |
| gateway | quotationStatus {quotationNo, status} | `lib/features/admin/quotation/quotation_adapter.dart:1630` |
| other | adapter.listQuotations() call from the list | `lib/features/admin/quotation/admin_quotation_list.dart:143` |
| other | adapter.getQuotation(number) call from Duplicate | `lib/features/admin/quotation/admin_quotation_list.dart:336` |
| other | adapter.listBookings() call from the bookings tab | `lib/features/admin/quotation/admin_quotation_bookings.dart:225` |
| other | adapter.listQuotations() + listBookings() for the voucher picker | `lib/features/admin/quotation/admin_quotation_bookings.dart:486` |
| other | adapter.issueVoucher(quotationNo, scope, carriesAmounts: false) | `lib/features/admin/quotation/admin_quotation_bookings.dart:525` |
| other | adapter.getMasters(kind) x4 in parallel | `lib/features/admin/quotation/admin_quotation_masters.dart:75` |
| http | POST /admin/voucher/{requestId} (Procurement Desk voucher; 409 = not ready with blockers) | `lib/data/admin_api.dart:128` |
| http | POST /admin/booking-voucher/{bookingNumber}/{componentId} (Booking CRM voucher) | `lib/data/admin_api.dart:142` |
| auth | Firebase ID token as Bearer on the voucher endpoints | `lib/data/admin_api.dart:151` |
| other | External link https://drive.google.com/file/d/{id}/view (stored PDF) | `lib/features/admin/quotation/quotation_pdf_actions.dart:43` |
| other | External link https://wa.me/{phone}?text=… (share) | `lib/features/admin/quotation/quotation_pdf_actions.dart:68` |
| other | mailto:{email}?subject=…&body=… (share) | `lib/features/admin/quotation/quotation_pdf_actions.dart:80` |
| other | Clipboard.setData (Copy link) | `lib/features/admin/quotation/quotation_pdf_actions.dart:150` |
| other | localStorage 'mf.quotation.numberingBanner.dismissed' | `lib/features/admin/quotation/admin_quotation_list.dart:114` |
| other | localStorage 'mf.quotation.autosave.<name>' (read, cleared by Discard draft) | `lib/features/admin/quotation/admin_quotation_list.dart:326` |
| other | Local PDF build printVoucherPdf (accounting voucher, no network) | `lib/features/admin/widgets/voucher_pdf_button.dart:38` |
| firestore-read | gatewayJobs/{jobId} — polled every 1.5 s until the job leaves 'running' (90 s default wait) [added on verification] | `lib/data/admin_api.dart:81` |
| http | Voucher link: kApiBase + the url returned by the voucher endpoint, opened in a new browser tab [added on verification] | `lib/data/admin_api.dart:177` |
| other | Bundled assets assets/pdf/<name> (PDF fonts and logos) loaded for the local render [added on verification] | `lib/features/admin/quotation/quotation_adapter.dart:1571` |
| other | In-memory table state '_tableMemory' keyed 'admin.quotations' / 'admin.quotation.bookings' (session only, not stored) [added on verification] | `lib/features/admin/widgets/app_table.dart:185` |

No Firestore **write** is made from any of these seven files; every write goes through a gateway action or one of the two voucher endpoints.

## Design-system usage (numbers from grep over these seven files only)

Commands (run from the repo root):

```
F="lib/features/admin/quotation/admin_quotation_list.dart \
   lib/features/admin/quotation/admin_quotation_bookings.dart \
   lib/features/admin/quotation/admin_quotation_masters.dart \
   lib/features/admin/quotation/quotation_pdf_actions.dart \
   lib/features/admin/voucher_action.dart \
   lib/features/admin/widgets/voucher_pdf_button.dart \
   lib/features/admin/quotation/admin_quotation_models.dart"
grep -Eo '<pattern>' $F | wc -l            # occurrences
grep -Eoh '<pattern>' $F | sort | uniq -c  # by name
```

| What | Pattern | Count | Notes |
|---|---|---|---|
| Raw colour literals | `Color\(0x` | 0 | |
| Material named colours | `Colors\.[a-zA-Z]+` | 1 | `Colors.white`, list `:711` |
| Older console palette | `\bcc\.[a-zA-Z0-9]+` | 71 | textSecondary 13, line 11, ink700 7, textTertiary 6, textPrimary 6, success 6, ink500 6, ink50 5, surface 3, ink800 3, warning 2, error 2, mist 1 |
| Newer tokens | `AdminColors\.` | 0 | |
| Newer tokens | `AdminSpacing\.\|AdminRadius\.\|AdminShadow\.` | 0 | |
| Font-size literals | `fontSize:` | 4 | all `12.5`, the four compact row buttons (list `:832`, `:855`; bookings `:347`, `:360`) |
| Inline text styles | `TextStyle\(` | 4 | the same four lines |
| Older type scale | `AppType\.[a-zA-Z0-9]+` | 39 | bodySmall 28, h3 7, body 4 |
| Google Fonts direct | `GoogleFonts\.` | 0 | (fonts come through `AppType`) |
| Older spacing / radius / shadow tokens | `AppSpace\.` / `AppRadius\.` / `AppShadows\.` | 7 / 4 / 1 | |
| Hand-typed radii | `BorderRadius\.circular\([0-9]+\)` | 8 | seven `8`, one `3` |
| Hand-typed paddings | `EdgeInsets\.[a-zA-Z]+\([^A)]*[0-9]` | 28 | 16, 12, 10, 8 mixed |
| Hand-typed gaps | `SizedBox\((width\|height): [0-9]+` | 33 | 2, 4, 5, 6, 8, 12 … |
| `ElevatedButton` | `ElevatedButton` | 0 | |
| `FilledButton` | `FilledButton(\.icon)?\(` | 8 | list 4, bookings 3, masters 1 |
| `OutlinedButton` | `OutlinedButton(\.icon)?\(` | 3 | |
| `TextButton` | `TextButton(\.icon)?\(` | 2 | "Discard draft", dialog "Close" |
| `IconButton` | `IconButton\(` | 5 | all five have a tooltip; 0 without |
| `PopupMenuButton` | `PopupMenuButton` | 2 | both have a tooltip |
| `SnackBar` | `\bSnackBar\(` | 7 | list 4, voucher_action 2, pdf_actions 1; none has an action button |
| `AlertDialog` | `AlertDialog\(` | 1 | voucher "not ready" |
| Spinners | `CircularProgressIndicator` | 2 | list refresh icon, masters loading |
| Progress bars | `LinearProgressIndicator` | 2 | resume-card progress (not a loader), picker loading |
| Skeletons | `ConsoleTableSkeleton` | 2 | list, bookings |
| All-capitals tab labels | `text: '[A-Z +&]{4,}'` | 8 | plus three more in `admin_quotation_button.dart` |

Shared components used (older set, `widgets/admin_ui.dart` and `widgets/app_table.dart`): `SectionToolbar` 3, `FilterDropdown` 3, `AppTable` 2, `StatCard` 4, `StatusPill` 2, `ConsoleSelectCard` 1, `EmptyState` 5, `ConsoleTableSkeleton` 2; helpers `rs`, `dayOf`. Plain Material used directly: `TabBar` 2, `Chip` 1, `Card` 2, `ListTile` 12, `Tooltip` 2, `TextField` 2 (each with a hand-built border), `showDialog` 1.

Reading of the numbers: these screens are consistent with each other and with the older system, and not at all with the newer tokens. The gaps the redesign has to fill are components, not colours — there is no shared row-actions menu, no confirm dialog, no toast with an action, no inline form field with label and error, and the three loading styles (skeleton, spinner, thin bar) are chosen screen by screen.

## Redesign recommendations

Behaviour and backend calls stay identical in every item below. Numbers, pricing, voucher rules, error codes and PDF output are not touched.

### Pattern A — list page (Quotations G04-S1 to S6, Bookings G04-S8)
- **Layout:** page header (title, one-line plain subtitle, the single primary button on the right) › KPI strip › filter bar › table. The page has one vertical scroll; the table header and filter bar stay visible. The numbering notice (S4) becomes a help tooltip and one line in the first-use empty state.
- **Primary action:** `New quotation` in the page header and nowhere else. On Bookings there is no page-level primary; the row action is `Create voucher…`.
- **Rows:** the quotation number is the link that opens the record and is never truncated; customer second; status as the shared pill; PDF state as a small chip. Row actions: Open (the link), one or two icon actions that stay on screen (PDF, WhatsApp), then one menu holding every other action exactly once — Open / Edit, Open PDF (Download and Print are the viewer's job, or made real), Share on WhatsApp, Copy link, Email, Duplicate. All eight of today's actions remain reachable.
- **KPI strip (must-keep):** the four counts as compact selectable cards; the active one is highlighted and a second tap clears it; each number equals the rows its tap shows. An admin gets a "Prepared by" column and filter.
- **Resume card (must-keep):** a slim banner above the table; `Continue` is its one button; `Discard` asks first or offers Undo; starting a copy or a new quotation while a draft exists asks which to keep.
- **States:** table skeleton on first load; background refresh keeps rows and reports failure with the time of the last good load; first-use empty state with the `New quotation` button; filtered empty state with `Clear filters`; "N quotations could not be shown" when the adapter reports skipped rows. Filters are remembered for the session with the rest of the table state and shown as removable chips (G04-P61).
- **Narrow (~390px):** filters collapse into one `Filters` button, the KPI strip scrolls sideways, each row becomes a card (number, customer, total, status, PDF chip, a menu button), and the resume banner stacks.
- **Shared components needed:** page header, KPI/filter card, data table with fixed identity column and row menu, row card for phones, status pill, toast with action, confirm dialog, empty-state and error-state blocks.

### Pattern B — issue-a-document form (Vouchers G04-S9 to S11)
- **Layout:** a single column no wider than about 640px: 1) "Which booking?" — the picker (must-keep) as a search-select, one line per booking, with "Enter a number instead" as the fallback; the choice is then shown as a summary card (booking no, quotation no, customer, dates). 2) "What should the voucher cover?" — seven plain-language choices mapped to the same seven server values. 3) one line: "Vouchers never show prices." 4) the button.
- **Primary action:** `Issue voucher`, disabled until a booking is chosen; a confirm names the customer and the cover, and warns when a voucher was already issued for that booking.
- **After issuing:** a success card with the voucher number and the shared document actions; if the server sent no PDF, say so in plain words instead of six grey buttons. The issued list is kept for the whole session at module level and survives tab changes.
- **States:** picker skeleton and Retry; inline field errors; server refusals shown verbatim in an error block at the form; a job that is still running says so and tells staff not to press again (G04-P59); the success line names the customer and quotation and does not outlive the form (G04-P60).
- **Narrow:** already a single column; issued rows stack.
- **Navigation:** Bookings and Vouchers become two sibling views (or the voucher form opens as a side panel from a booking row) — no second tab bar under the first (G04-S7).

### Pattern C — read-only reference tables (Rate masters G04-S12 to S16)
- **Layout:** one page "Rates used in quotations", admin only (the entry is hidden from everyone else), with a simple switch between Hotel, Visa, Transport & Ziyarat, Services and Quotation types. Each list is a real table: name, details, the six rates, child/infant rule; search and sort; a "Sample data" badge on the table when the live list is not connected, decided only after the load has finished (G04-P64).
- **Primary action:** none — optionally a secondary "Open rates workbook" link if the address is available.
- **States:** table skeleton per list; error and Retry per list; the change-log tab is removed until there is something to show.
- **Narrow:** table scrolls sideways with the name column fixed, or rows become cards.

### Pattern D — document actions (G04-S17, S18, and the row copy in S5/S6)
- One shared component in two sizes (button group and row menu) with one set of labels and one behaviour per label: `Open PDF`, `Share on WhatsApp`, `Email`, `Copy link` (and real `Print` / `Download` only if they are made to do that). When there is no PDF it shows the reason inline and, where possible, the action that fixes it. The link rule, the amount-free share text, the WhatsApp number rule and the mailto subject stay exactly as they are (tests pin them). Callers pass the customer's name, WhatsApp number and email when they know them — the list rows included (G04-P58).

### Pattern E — issue, open and report (G04-S19, S20, S21)
- One helper for "press, wait, get a document": the pressed control shows progress; success is a toast "Voucher <number> is ready" with an `Open` action that the user presses (a tab opened after a network wait can be blocked; a direct click is not — G04-P53); "not ready" stays a dialog with the list of what to fix plus a way to the record; every other failure is a plain sentence with Retry. The finance download icon (S21) uses the same helper: busy state, "Downloaded" toast, plain error; it stays available on voided vouchers.

### Naming to settle before design starts
- "Voucher" means four things in the console (G04-P40). Suggested: **Travel voucher** (customer document — this module, Procurement Desk, Booking CRM) and **Accounting voucher** (finance).
- "Confirmed bookings" exists twice (this tab and Booking CRM). Decide whether the quotation module's list is renamed ("Quotation bookings") or folded into Booking CRM's navigation; either way the two should link to each other.
- All-capitals tab labels (`QUOTATIONS`, `CONFIRMED BOOKINGS`, `RATE CHANGE LOG`, …) become sentence case in the one navigation model.

## Refuted on verification

Removed from the problem list after opening the cited code. IDs are not reused.

- **G04-P54** — the dialog opens on top of the record it talks about (the Procurement Desk request card, lib/features/admin/admin_hotel_desk.dart:4344-4376, or the Booking CRM booking detail, lib/features/admin/booking_detail.dart:378-383), so 'Close' returns staff to the place where the missing items are fixed; hyphens as bullets (voucher_action.dart:59) are a styling note, not something staff trip over. The restyle of the dialog is already covered by redesign Pattern E.
- **G04-P56** — the button has a tooltip that shows on hover and on a long press ('Download voucher PDF', voucher_pdf_button.dart:37), only the glyph is 16px (iconSize) - the IconButton keeps its default hit area - and the Void button beside it does not act on a slip: it opens a 'Void this voucher?' confirm dialog (lib/features/admin/admin_finance.dart:813-817). The row's layout and the one-click 'Approve entry' icon next to it (admin_finance.dart:798-808) belong to the finance register's group, not to this widget.
