# Procurement Desk (part 1 of 2) — audit

Verified 2026-12-03 by an independent re-read: 1 refuted, 12 corrected, 0 screens added, 6 problems added.

Group G05. File audited: `lib/features/admin/admin_hotel_desk.dart` lines 1-4100, continued to line 5312 to finish the request dialog (`_RequestDialog` starts at 3849). Data file: `G05-procurement-desk-1.json` (27 screens, 64 problems, 1 refuted). All line numbers below are in `lib/features/admin/admin_hotel_desk.dart` unless another path is given.

## Summary for synthesis

- What it is: the desk where staff send customer requests to suppliers, watch quotes come back, approve one, set the final price, ask the supplier to book and issue, and move the request through its statuses. It also hosts two Google Sheet registers (Central Leads, Confirmed Booking Data), a Diagnostics check, and the margin and currency settings.
- Size: 1 section shell, 1 tab (REQUESTS; the VENDORS, DELIVERY and HOTELS tabs are in part 2 or other files), 1 side panel, 2 menus, 3 widgets, 19 dialogs. 27 in all (S1-S27). 64 problems: 4 blockers, 41 major, 19 minor. 24 business-logic flags. 1 claim refuted on verification.
- Everything is the OLDER console styling: `cc.*` 101 uses, `AppType.*` 92, `AppSpace.*` 77, `AdminColors.*` 0, new tokens 0. 60 `fontSize:` overrides down to 8.5px.

The five worst problems:
1. G05-P60 (blocker, added on verification) — "Margins & currency" opens with every margin blank when the saved rules have not been loaded yet in this session (the page never loads them; only the request dialog does). "Save" then writes 0 for the house default and all eight services, and quotes are priced at supplier cost.
2. G05-P4 and G05-P5 (blockers) — the same dialog saves any unreadable margin ("12%") as 0 and any blank or unreadable currency box as a deletion, with no message; the three default currency boxes start blank while saved rates load.
3. G05-P6 (blocker) — "Set final rate" publishes a price to the customer's tracker with no validation message, no success message and no error message; "185000.50" is saved as Rs 18,500,050.
4. G05-P20 (major) — the row action "Refresh this row in the vendor sheets (no messages sent)" was lost when the row buttons were folded into a menu; it can no longer be reached.
5. G05-P53, G05-P55 and G05-P65 (major) — messages that leave the building can go out twice or with the wrong words: "Need booking" / "Payment received" and the email icon stay pressable for up to two minutes with no busy sign, and the re-quote note sent to the supplier opens pre-filled with the last internal note.

Corrected on verification, so synthesis does not repeat the first draft:
- "Create the sheet" / "Create the booking sheet" do NOT create duplicate Google Sheets. The server runs one such job at a time and answers a second press with "that job is already running" (server/app.js:1488-1496), and the Gateway re-uses the registered sheet (tool/sheets/mavensfly-gateway.gs:2311, 2750). What is true: no busy state for up to three minutes and every result is a snackbar behind the dialog (G05-P1, P2: major, were blocker). The "five sheets in four minutes" comment at 1319-1323 is about vendor sheets (part 2), not these registers.
- `adminGateway` does not give up after 30 seconds. It posts (30-second limit to be accepted), then watches the job for 90 seconds or the per-action time in `kGatewayWait` (lib/data/admin_api.dart:44, 75-76, 221-245), then throws "Still running ... It has NOT failed". Waits quoted in G05-P25, P53, P55 are corrected.
- firestore.rules: the settings write rule is line 834.

Also structural: the page and the request dialog do not work at 390px (G05-P9, P14, P46, P34); feedback for actions taken inside dialogs is shown behind the dialog (G05-P32); two search boxes on one tab (G05-P13); three places read data once instead of waiting for it and show blank or missing content (G05-P60, P61, P63); engineering words throughout ("fan-out", "idempotent", "Gateway", raw database keys: G05-P24, P30, P36, P42).

What is already good and should survive the redesign:
- The queue never shows "empty" while loading (skeleton, then "Could not load the desk queue" with "Try again").
- "Send to vendors" previews who will receive it, shows a per-vendor result, and stops honestly after 45 seconds.
- "Approve this quotation?" states selling price, cost, margin, the difference from the cheapest quote and the consequences.
- "Send test row" reports inside the dialog and disables itself while running — the pattern every other button here needs.
- Delete and Cancel confirm and say exactly what happens. Permission gates match the server for most buttons.
- Status and delivery are sortable columns; exports follow the filters; the 400-row cap is announced.
- The email icon on a quote explains in its tooltip why it is disabled (4983-4988) — the pattern the other disabled buttons need.

Hard constraints touched:
- Pricing and money: margin rules, currency table, approval writes, vendor bill auto-post, final rate. UI-only changes; see business flags (20-22 are new).
- Backend contract: 12 gateway actions plus the voucher route (`issueVoucher`), about 20 Firestore paths (listed below). None may change. Three gateway actions (needBooking, paymentReceived, emailQuote) are not held to one at a time by the server, so the UI must hold the button.
- Numbering: request numbers shown as stored; nothing generated here except `TEST-<ms>` test rows.
- Print language gate: none of the five PDF actions in this range calls it today; a search of lib/ finds no caller of `showPrintLanguageDialog` at all (business flag 15).
- Voucher: "Issue voucher" / "Open voucher" goes through the shared `issueAndOpenVoucher`.
- Source-pinning tests in `tool/rules/*.test.mjs` match exact code text in this file (labels, gates, write shapes); a restyle that moves code must keep them green. Two more found on verification: quotedoc.test.mjs and bookingvoucher.test.mjs.
- check_toolbars: passes today (run on verification: "no Row pushes buttons off the screen with a Spacer"). The REQUESTS filter line (2396-2451) is a Row with a Spacer that cannot wrap, but the guard only counts labelled buttons, not chips and icon buttons, so it does not flag it.

## Files covered

| File | Lines | Range read |
|---|---|---|
| lib/features/admin/admin_hotel_desk.dart | 8145 | 1-4100 (assigned), continued to 5312 to finish `_RequestDialog` |
| lib/features/admin/request_state.dart | 166 | 1-166 (labels of the "To suppliers" / "To customer" columns) |
| lib/features/admin/widgets/app_table.dart | 1047 | 190-260, 318-345, 396-575, 812-905, 938-1000 (what the shared table adds) |
| lib/features/admin/widgets/admin_ui.dart | 1030 | 339-386, 566-569, 644-672, 715-774, 800-828, 994-1018 |
| lib/data/admin_api.dart | 262 | 1-130, 218-262 (re-read on verification: the gateway call starts a job and polls it) |
| lib/data/models/procurement.dart | 199 | 15-40, 85-125 (service and status labels) |
| lib/data/models/margin.dart | 228 | 1-228 (added on verification) |
| lib/data/models/fx.dart | 213 | 1-120 (added on verification) |
| lib/data/models/hotel_procurement.dart | 623 | 76-84, 288-298 (defaults behind the export; added on verification) |
| lib/features/admin/admin_providers.dart | 1922 | 462-488, 1887-1900 (added on verification) |
| server/app.js | 2479 | 105-128, 160-225, 1484-1498, 2305-2345 (read only, to check what a repeated press does) |
| tool/sheets/mavensfly-gateway.gs | 3249 | 2296-2345, 2740-2790 (read only) |
| firestore.rules | 1081 | 825-835 (read only) |

Not audited here (opened from these screens, owned by other files): `NewRequestDialog` (lib/features/procurement/new_request_dialog.dart, opened by "New request" at 2298), the "Procurement settings" hub (lib/features/admin/procurement_settings.dart, opened by "Settings" at 2202), `AdminDeliveryTab` (admin_delivery.dart), `_VendorsTab` and `_HotelsTab` (this file, after line 5596 — part 2), `_extractBadge` and `_editTicketDialog` ("Ticket details", lines 5335 and 5367 — part 2), the voucher not-ready dialog (voucher_action.dart, covered by G04).

## Screen inventory

### G05-S1 Procurement Desk
- Where: `_AdminHotelDeskState.build`, line 2114. Reached from: sidebar "Procurement Desk". Who: section gate is the sidebar's; inside, "Settings" = super admin (2200), "Diagnostics" = `procurement.manage` (2218), "Central Leads" and "Booking Data" = `crm.edit` (2238, 2251).
- Purpose: the supplier-request desk shell: title, toolbar, KPI strip, four tabs.
- Primary action: "New request" (filled, 2310) — but "Sync all vendor sheets" is also filled (dark, 2323).
- Data shown: title "Procurement Desk"; KPI strip (S3); tabs "REQUESTS", "VENDORS", "DELIVERY", "HOTELS" (2385-2388).
- Actions, all in one Wrap (2175-2325):
  - Desk chips: "All desks"; "Hotels", "Transport & Ziyarat", "Air Tickets" always; "Umrah", "Hajj", "Visas", "Tours & Holidays", "Group Tickets", "Ground Handling", "Other Services" when a request of that service exists (labels from lib/data/models/procurement.dart:25-34); "Campaigns" (522-539). Set `_service`; filter REQUESTS and VENDORS only.
  - "Settings" — opens the Procurement settings hub, which opens S11 and S12.
  - "Diagnostics" — S10. "Central Leads" — S7. "Booking Data" — S8. "Guides" — S2.
  - "New request" — opens `NewRequestDialog` with the selected desk ("flight" when "All desks" or "Campaigns") and the published campaigns. The campaign list is a one-time read (2293) and is empty unless the Marketing Pages screen was visited in this session; the form then shows no campaign field (G05-P63).
  - "Sync all vendor sheets" — `_syncAll` (565): reads the public CSV of every enabled vendor that still has a legacy webhook, writes `hotelQuotes`, may advance requests to "Quotations received".
- Loading: skeleton (`AsyncSection`, 2121-2127). Empty: n/a at shell level. Error: "Could not load the desk queue" + "A connection problem, not lost data. <error>" or the permission sentence + "Try again" (admin_ui.dart:361-381). Quotes and vendors are not covered: they fall back to empty lists silently (2129-2130).
- Feedback: snackbar "Synced N quotation(s) from all vendor sheets." or "Synced N. Issues: <vendor>: <error> · ..." (585-589). Sync button shows a spinner and disables while running.
- Destructive: none at shell level.
- Narrow (~390px): breaks. Fixed Column with an Expanded tab body (2162, 2392); toolbar and 13 tiles wrap to many rows and leave the table no height. Worked out from code.
- Design system: old (`cc`, `AppType`, `AppSpace`; ChoiceChip, TabBar with `cc.gold500` indicator).

### G05-S2 Guides (menu)
- Where: `MenuAnchor`, line 2261. Reached from: toolbar "Guides". Who: anyone on the desk.
- Purpose: print the two manuals. Primary: none.
- Actions: "Staff guide (PDF)" → `printAdminGuidebook`; "Supplier guide (PDF)" → `printVendorGuidebook`.
- Loading / feedback: none while the PDF is built. Error: nothing caught here. Language gate: not asked.
- Narrow: ok. Design system: old.

### G05-S3 KPI strip
- Where: `Builder`, line 2333; tiles `_kpi` (2747) and `_stat` (2913). Always visible under the toolbar.
- Purpose: read-only summary of the whole desk.
- Data: count tiles "TODAY", "AWAITING VENDORS", "QUOTES IN", "AVAILABLE", "NOT AVAILABLE", "UNDER REVIEW", "AWAITING CUSTOMER", "CONFIRMED", "CANCELLED", "VENDORS" (labels upper-cased at 2759); text tiles "Availability rate" (percent or "—"), "Typical reply" (median duration), "Quote range" ("Rs x – Rs y", only when quotes exist).
- Actions: none. Tiles are not clickable. Two tiles ("Availability rate", "Typical reply") have hover tooltips (2363-2372).
- Loading: none — shows 0 until quotes and vendors arrive. Error: silent zeros. Empty: zeros and "—".
- Narrow: risky — 13 tiles wrap to about seven rows; tooltips do not exist on touch.
- Design system: old; count labels 9px, text-tile labels 11px.

### G05-S4 REQUESTS (tab)
- Where: first child of `TabBarView`, line 2395. Reached from: tab "REQUESTS" (default).
- Purpose: the request queue.
- Primary action: none on the tab (rows open the Quick view).
- Data: filter chips "Open", "Quoted", "Approved", "Completed", "All" (541-547); desk search box "Search number, name, hotel…" (2413); notice "Showing the latest 400 requests — older ones are not on this board or in its search." when the cap is hit (2460); table columns "Request", "Customer", "What was asked for", "To suppliers", "To customer", "Quotes", "Status", and hidden by default "Service", "Phone", "City / route", "Check-in" (2781-2878). The shared table adds its own toolbar: a second search box "Request no, customer, phone, city…", "N rows", and "Columns" (app_table.dart:502-553), paging at 50 rows.
- "To suppliers" values: "NO VENDOR MATCHED", "PIPELINE OFF", "HELD", "DELIVERY FAILED", "DELIVERED n", "DELIVERED 0", "NOT SENT". "To customer": "—", "EMAIL FAILED", "WHATSAPP FAILED", "EMAIL + WHATSAPP FAILED", "EMAILED", "WHATSAPP", "EMAILED + WHATSAPP" (request_state.dart:55-155). Both have hover tooltips explaining why.
- Actions: status chips; search (250ms debounce, 496); icon button "Export these N to CSV" → `exportSheet('mavensfly-requests', ...)`; icon button "Export these N to PDF" → `exportPdf('Procurement requests', ..., note: 'Filter: OPEN · desk: ... · search: ... · N request(s).')`; column header sort; "Columns" menu; row click → Quick view (S5); row actions (S6); row "Open" icon → S16.
- Loading: n/a (the shell handles it). Empty: plain centred text "No requests here yet." (2469) for every cause; the table's designed empty state ("No requests here yet." + "New enquiries land on this board as they are submitted." or "Nothing matches "<term>"" + "Clear the search") only appears for the table's own search. Error: n/a.
- Feedback: the two exports give none here.
- Narrow: breaks. The filter line is a Row with a Spacer and a 220px box (2396-2409). The table itself scrolls sideways below about 928px (app_table.dart:451-470).
- Design system: old.

### G05-S5 Quick view (request peek)
- Where: `_requestPeek`, line 2702; frame from app_table.dart (side panel 380px at 1180px and wider, bottom sheet at 82% height below).
- Reached from: single click on a row. Purpose: what the row could not fit.
- Primary action: "Open" (app_table.dart:1037).
- Data: customer name (or number), number, status pill, "To suppliers" pill, "To customer" pill, summary line, rows "Service" (raw code), "Phone", "City / route", "Quotes" ("none yet" or a count), headings "To suppliers" and "To customer" with the reason in words.
- Actions: "Open", close ("Close" tooltip). No row actions inside the panel.
- States: n/a. Narrow: ok (bottom sheet). Design system: old.

### G05-S6 More actions (request row menu)
- Where: `_requestRowActions`, line 2583; items from `_legacyRequestRowActions` (2628). Reached from: "..." on each row (tooltip "More actions"), plus an inline send icon (tooltip "Send to vendors now") when the state is "NO VENDOR MATCHED" or the request is held for a reason other than "pipeline off".
- Who: "Delete request" super admin only; the rest ungated in the UI.
- Menu items (label = the old tooltip):
  - "Retry customer email + WhatsApp" (only when "To customer" is a failure) → `hotelRequests/{id}.update({notifyCustomerRetry: true})`; snackbar "Queued — the server retries both channels now." or "Could not queue the retry: <error>".
  - "Send to vendors" / "Re-send to vendors" → S13.
  - "Internal costing sheet (PDF) — supplier costs & margins. Never send to a customer" → reads the request, `private/costing`, `settings/docs`; `printInternalCostingPdf`.
  - "Communications log — every sheet, WhatsApp and email touch for this request" → S14.
  - "Delete request" (super admin) → S15.
- Missing: "Refresh this row in the vendor sheets (no messages sent)" (3481) — dropped by the `w is IconButton` filter at 2622. Checked on verification: `_repairRowButton` is used nowhere else (grep), so the action is unreachable.
- "Internal costing sheet (PDF)" prices from a one-time read of the margin rules (2530); before any request dialog has been opened in the session the sheet shows no margins (G05-P61).
- Inline "Send to vendors now": `hotelRequests/{id}.update({fanoutRetry: true})` with a 10-second limit; snackbars "Sending — the server fans this out now. Sheets already holding the row are updated in place, never duplicated.", "NOT sent — the database did not respond within 10 seconds. Nothing was queued. Check Diagnostics, then try again.", "NOT sent — <error>".
- Destructive: Delete confirms (S15). The inline send does not ask.
- Narrow: risky — long labels in a non-wrapping Row (2604-2608); 76px action slot.
- Design system: old.

### G05-S7 Central Leads register
- Where: `_showCentralLeads`, line 599. Reached from: toolbar "Central Leads". Who: `crm.edit`.
- Purpose: manage the internal master leads sheet.
- Primary action: "Create the sheet" (only when not set up). When connected there is no primary.
- Data: intro text; status line with icon — "Connected — new leads append automatically; statuses refresh every 5 minutes." / "Connected but PAUSED — nothing is being appended." / "Not set up yet. Create the sheet (one click) or connect an existing one."; test-row result box; the sheet URL (selectable, 11px).
- Actions: "Create the sheet" → gateway `createCentralLeadsSheet`; "Connect existing sheet" / "Connect a different sheet" → S9 then gateway `setCentralLeadsSheet`; "Open sheet" → new tab; "Send test row" → gateway `appendCentralLead` with a `TEST-<ms>` row; "Pause" / "Resume" → `settings/integrations {centralLeadsEnabled}`; "Close".
- Loading: none — settings read as `value ?? const {}` (606), so "Not set up yet" shows while loading. Error: raw ("Failed: <error>" snackbar; "The Gateway refused it: <error>" inline); Pause/Resume errors are not caught.
- Repeat presses [corrected on verification]: "Create the sheet" and "Connect" cannot make a second register. The server runs one such job at a time and answers a second press "that job is already running for this target — let it finish first" (server/app.js:1488-1496); the Gateway re-uses the registered sheet (tool/sheets/mavensfly-gateway.gs:2311-2320). A successful Create or Connect also switches the register back on (server/app.js:2316-2322).
- Feedback: mixed — "Send test row" inline with spinner and disabled button; everything else a snackbar under the dialog ("Central Leads sheet created", "Sheet connected as the Central Leads register.").
- Destructive: swapping the sheet and pausing do not confirm.
- Narrow: risky — `dialogWidth(context, 520)` shrinks to the screen; buttons wrap; long URL wraps.
- Design system: old.

### G05-S8 Confirmed Booking Data
- Where: `_showBookingSheet`, line 781. Reached from: toolbar "Booking Data". Who: `crm.edit`.
- Purpose: manage the sheet that mirrors confirmed bookings.
- Primary action: "Create the booking sheet" (when not set up).
- Data: intro; status line — "Connected — bookings sync as they change, and anything missed is picked up within five minutes." / "Connected but PAUSED — nothing is being written. The CRM is unaffected." / "Not set up yet. Nothing is lost while it is off: ..."; URL; a paragraph on "Repair & repaint"; the `_BookingSyncFailures` list (line 8088, part 2); a paragraph on "Internal Remarks".
- Actions: "Create the booking sheet" → gateway `createBookingSheet`; "Connect existing sheet" / "Connect a different sheet" → S9 then `setBookingSheet`; "Open sheet"; "Repair & repaint" → `refreshBookingSheet {sheetId}` (snackbar "Dashboard, per-service views and colours rebuilt. No booking data was touched." plus "Added the X tab(s)." when tabs were added); "Pause" / "Resume" → `settings/integrations {bookingMirrorEnabled}`; "Close".
- Loading: none. Error: "Failed: <error>" snackbar; Pause/Resume uncaught. Feedback: snackbars behind the dialog; no busy state on any button. Repeat presses are refused by the server, as in S7.
- Note for part 2: `_BookingSyncFailures` (8088) shows the green "No sync failures recorded." when its read fails (8094-8108: an error leaves `rows` empty).
- Destructive: swap and pause do not confirm.
- Narrow: risky — five paragraphs of 12px text plus buttons; the AlertDialog content is not scrollable.
- Design system: old.

### G05-S9 Connect existing sheet
- Where: `_askForSheetLink`, line 1040. Reached from: "Connect existing sheet" / "Connect a different sheet" in S7 and S8.
- Primary action: "Connect". Other: "Cancel".
- Form: one field "Google Sheet link" (hint "https://docs.google.com/spreadsheets/d/…"). No required marker. Validation after the dialog closes: snackbar "That is not a Google Sheet link." (1069). "Connect" is enabled when empty.
- Feedback: snackbar from `_centralAction`. Narrow: ok (`dialogWidth(context, 460)`). Design system: old.

### G05-S10 Diagnostics
- Where: `_showDiagnostics`, line 1080. Reached from: toolbar "Diagnostics". Who: `procurement.manage`.
- Purpose: live health check. Primary action: none.
- Data: intro "Live answers from each integration — nothing here is static text."; rows with an icon (spinner / green tick / red error), a 130px title and the answer: "API server", "Email channel", "AI extraction", "Sheet Gateway", "Gateway config", "WhatsApp (Twilio)", "Vendor templates", "Vendor mapping", "Firestore reads"; added later: "Suppliers needing attention", "Gateway can reach the vendor sheets", "Vendors can open their sheet", "Vendor sheet privacy", "Vendor sheets in Drive".
- Calls: GET `/healthz`, GET `/healthz/reads?limit=3`, gateway `testGateway`, `listVendorSheets`, `auditVendorSheets`; reads `settings/integrations`, `settings/notifications`, `vendorWaTemplates`, `vendors`.
- Actions: "Copy report" (title bar) → clipboard, snackbar "Diagnostics report copied."; "Close". No "Run again".
- Loading: spinner per row with "checking…", "reading settings…", "asking the Gateway itself…". Error: raw — "UNREACHABLE — <error>", "read failed — <error>"; two failures are drawn as a spinner (1313, 1457).
- Narrow: risky — 130px title column leaves about 110px for long answers; body scrolls (1502-1504).
- Design system: old.

### G05-S11 Sheet codes
- Where: `_showSheetCodes`, line 1593. Reached from: "Settings" hub → Sheet codes. Who: super admin.
- Purpose: read-only shared codes with copy. Primary action: none.
- Data: rows "Sheet Gateway URL", "Sheet access token" (first six characters then dots), "Quote pull cadence" ("every N min", only when set), "Bank name", "Account title", "IBAN / Account no."; empty value shows "not configured".
- Actions: copy icon per row (tooltip "Copy <label>") → clipboard (the full token), snackbar "<label> copied"; "Close".
- Loading: blank — two reads finish before the dialog appears. Error: silent — the catch at 1611 leaves every row "not configured".
- Narrow: risky — 150px label + value + icon. Design system: old.

### G05-S12 Margins & currency
- Where: `_editMargins`, line 1724. Reached from: "Settings" hub → Margins. Who: super admin.
- Purpose: margin rules and the currency table that price supplier quotes.
- Primary action: "Save". Other: "Cancel".
- Form:
  - "HOUSE DEFAULT": chips "Fixed amount" / "Percentage"; field "Percent added to the supplier cost" or "Rupees added to the supplier cost" with helper "e.g. 12 — a PKR 100,000 cost is quoted at 112,000"; field "Round up to the nearest (optional)" with helper.
  - "PER SERVICE (overrides the default)" + "Leave the margin blank to use the house default.": one row per service — name, dropdown "%" / "PKR", "Margin", "Round up".
  - "PER SUPPLIER (negotiated deals — beat everything)": same row plus a remove icon (tooltip "Remove this deal"); dropdown "Add a supplier deal…".
  - "CURRENCY › PKR (foreign supplier quotes)": rows "1 SAR", "1 USD", "1 AED" (and any stored) with a "PKR" box; "Add currency" (3 letters, hint "e.g. GBP") + "Add".
- Validation: none. Unreadable margin → 0 (1846, 2069). Blank or unreadable rate → deleted (2092-2099). "Add" silently ignores a code that is not three letters or already listed. No required markers.
- Loading: none — stored rates load in the background with no sign (1856-1881). The margins themselves come from a one-time `ref.read` (1725-1726): opened before any request dialog in the session, the house default and every service margin are blank although saved (G05-P60) [added on verification]. Error: "Failed: <error>" or the permission sentence, via `runGuarded`.
- Feedback: snackbar "Margins and rates saved." then the dialog closes. Destructive: removing a deal or a currency takes effect on Save with no confirmation; clicking outside discards edits without asking.
- Writes: `settings/margins {default, byService, byVendor}` and `settings/currencyRates`.
- Narrow: breaks — fixed 118px + 88px in each rule row (1793, 1799).
- Design system: old (gold eyebrow headings).

### G05-S13 Send <number> to vendors / Re-send <number> to vendors?
- Where: `_SendToVendorsDialog`, line 3012 (opened by `showResendDialog`, 2959). Reached from: row menu "Send to vendors" / "Re-send to vendors"; request dialog "Send to vendors".
- Purpose: preview, send, per-vendor result.
- Primary action: "Send" / "Re-send" (disabled with a tooltip when no vendor matches). Other: "Cancel" → "Close" after sending.
- Data: "This will deliver to N vendor(s):" + names; on re-send the note that rows are refreshed in place; "Delivery result" with one line per vendor ("<name>: delivered" or the error).
- Loading: spinner + "Delivering…"; on a connection error "Still delivering — connection blip, result will appear when it recovers. Do not re-click."; after 45 seconds "No result after 45s. The send WAS queued — do not click again, a second click is a second fan-out. Check Recent distributions, or Diagnostics if the backend looks down; the result appears there when it lands."
- Empty: 'No enabled vendor covers "<service code>". Add one under Vendor pipeline, or tick the service on an existing vendor, then send.' Error: "HELD — not sent: <reason> (<missing fields>). Nothing reached any vendor."; "FAILED: the request has no requirement details to send — fill the request fields first."; "FAILED: <code>". A refused write on Send is not caught (3055).
- Feedback: inline. Destructive: re-send states what happens first.
- Writes: `hotelRequests/{id} {fanoutRetry: true}`; reads `requestFanout/hotelRequests_{id}`.
- Narrow: ok. Design system: old.

### G05-S14 Communications — <number>
- Where: `showCommsLogDialog`, line 3296. Reached from: row menu "Communications log — ...".
- Purpose: read-only log. Primary action: none ("Close").
- Data: sections "GOOGLE SHEET DELIVERY", "VENDOR WHATSAPP", "QUOTATIONS RECEIVED", "CUSTOMER DELIVERY"; each line an icon, a text and a detail.
- Loading: centred spinner. Empty lines: "No fan-out record yet — The request has not been sent to vendors."; "No vendor WhatsApp recorded — Quiet hours queueing or notifications off."; "No quotation yet — Vendors quote in their sheets; the pull imports them here automatically."; "Not yet delivered to the customer — Happens on quote approval, after your review." Error: silent — no error branch (3318).
- Narrow: ok [corrected on verification] — the 480px body (3304) is clamped by the dialog and its list scrolls. Design system: old.

### G05-S15 Delete <number>?
- Where: `_confirmDeleteRequest`, line 3757. Reached from: row menu "Delete request". Who: super admin.
- Text: "Removes the request, its public tracking entry, its quotes, its delivery record and any customer-attached passport documents. Rows already on vendor sheets stay there. This cannot be undone."
- Primary action: "Delete" (red). Other: "Cancel".
- Writes: one batch deleting `hotelRequests/{id}/documents/*`, `hotelRequests/{id}`, `hotelRequestStatus/{number}`, `requestFanout/hotelRequests_{id}`, matching `hotelQuotes`.
- Feedback: snackbar "<number> deleted (N quote(s) and N attached document(s) with it)." Error: "Delete failed: <error> — you are signed in as <email>; deleting requests needs the Super Admin account." No busy state.
- Narrow: ok. Design system: old.

### G05-S16 <number> — <customer> (request dialog)
- Where: `_RequestDialog`, line 3849 (to 5312). Reached from: "Open" on a row or in the Quick view.
- Purpose: the whole request.
- Primary action: "Set final rate" is the only filled footer button; "Approve" is filled on each pending quote. No single primary.
- Data: header "<number> — <customer>" + status pill + close icon; summary line (service-aware, plus stars, meal plan, phone); "Quotations (N)"; supplier booking card (S21); quote tiles (S25).
- Actions: "Complete submission & documents" → S17; sort dropdown "Lowest price" / "Vendor" / "Response time"; "Send to vendors" → S13; "Copy for vendor sheets" → clipboard (`vendorCopyText`), snackbar "Request row copied — paste into vendor sheets."; footer: "Set final rate" → S19; "Need booking" and "Payment received" → S22 (disabled without an approved quote or without `procurement.manage`); "Move to:" chips "Under review", "Rate selected", "Awaiting your confirmation", "Payment pending", "Confirmed", "Completed", "Cancelled" → `advanceHotelRequest` (writes `hotelRequests/{id}` and `hotelRequestStatus/{number}`, audit log); "Cancelled" asks first (S20).
- Loading: skeleton, rendered outside the dialog frame (3869-3875; rarely reached, the desk opens a request only after the queue has loaded). Prices: margin rules and exchange rates are read as `value ?? empty` (3915-3917), so until they arrive quotes show at supplier cost with no loading sign (G05-P61). Empty: 'No quotations yet. Sync vendor sheets or copy the request into them.' Not found: "This request is no longer on the desk — It was deleted, or it belongs to a department your account cannot see. Go back to the queue to pick another." (no button). Error: status moves use `runGuarded` ("Moving a request needs the procurement.manage permission." or "Failed: <error>").
- Feedback: snackbars under the dialog ("<number> › <status>").
- Destructive: Cancelled confirms; other status moves do not.
- Narrow: breaks — footer Row (4056-4197) and quote tile Row (4691); dialog capped at 900 x 640.
- Design system: old.

### G05-S17 <number> — complete submission
- Where: `_showFullSubmission`, line 3566. Reached from: "Complete submission & documents".
- Data: sections "CUSTOMER INFORMATION" (Name, Phone / WhatsApp, Email, City, Source, Campaign), "REQUEST" (Request number, Service, Status, Submitted), "EVERYTHING SUBMITTED" (every other stored field under its database key, plus `details` and `formAnswers`), "DOCUMENTS (N)" (kind · traveller · gender; file name · KB · upload time).
- Actions: close icon (no tooltip); "Open" on image documents → S18; other files show "unsupported type".
- Loading: blank (reads finish before the dialog opens). Empty: "None attached." Error: silent (no try/catch at 3569).
- Narrow: risky — 150px label column. Design system: old.

### G05-S18 Document image viewer
- Where: `showDialog` at 3737. A bare `Dialog` with a zoomable image. No title, no close button, no download. Narrow: ok.

### G05-S19 Final confirmed rate (PKR)
- Where: `showDialog<int>` at 4060. Reached from: "Set final rate".
- Form: one number field, hint "e.g. 185000", autofocus. Non-digits are stripped (4078), so "185000.50" becomes 18500050. No inline validation; empty or 0 closes silently.
- Primary action: "Confirm rate". Other: "Cancel".
- Writes (4087): `advanceHotelRequest(r, rateSelected, note: 'Final rate confirmed: Rs ...', confirmedRatePkr)` → request status, `confirmedRatePkr`, `sellingPkr`, timeline; public tracker mirror; audit log.
- Feedback: none. Error: silent (unguarded). Narrow: ok. Design system: old.

### G05-S20 Cancel <number>?
- Where: `confirmDialog` at 4173. Text: "The customer's tracker will immediately show CANCELLED. This does not notify vendors — release any held space separately."
- Buttons: "Cancel" (dismiss, lib/features/admin/widgets/admin_ui.dart:728) and "Cancel request" (red). Two buttons that both start with "Cancel" (G05-P62).
- Feedback: snackbar "<number> › Cancelled". Narrow: ok.

### G05-S21 Supplier booking card with voucher row
- Where: `_bookingCard`, line 4214; `_voucherRow`, 4315. Shown in the request dialog once the supplier filed a booking or issued document.
- Data: "Booking filed by <vendor> · Ref <ref>" or "ISSUED by <vendor> · Ref <ref>"; a summary of what was read from the document; "No customer voucher issued yet" or "Voucher <number>"; extraction notes "Read partially — check the document before issuing (missing: ...)", "Not read — no AI key configured (Admin › Email & AI Setup)", "Could not be read automatically — open it above".
- Actions: copy icon (tooltip "Copy booking reference", no feedback); "Open document"; "Issue voucher" / "Open voucher" → `issueAndOpenVoucher` → `issueVoucher(requestId)`; shown when a voucher exists or the account has `vouchers.issue` or `procurement.manage`.
- Loading: small spinner while the voucher call runs. Empty: the card is absent until a booking exists. Error: the shared voucher not-ready dialog (voucher_action.dart).
- Narrow: risky — one Row of text, icon and "Open document". Design system: old.

### G05-S22 Ask the vendor to book / Tell the vendor to issue
- Where: `_vendorAsk`, line 4394. Reached from: "Need booking" / "Payment received". Who: `procurement.manage`.
- Text explains what the supplier will be told; "Only do this once the money is in." for issue.
- Form: "Extra instruction (optional)" (2 lines).
- Primary action: "Send booking request" / "Confirm payment & issue". Other: "Cancel".
- Calls: gateway `needBooking` / `paymentReceived` `{requestId, note}`.
- Feedback: snackbars behind the request dialog — "Asking the vendor to book…" / "Telling the vendor to issue…" (shown 20 seconds; the call can run about two minutes), then "<vendor> asked to book — sheet updated and WhatsApp sent." or "<vendor>: sheet updated, but WhatsApp did NOT go out (<why>) — call them." (12 seconds), or "Booking request failed: <error>".
- Narrow: risky — the content Column has no width limit or scroll. Design system: old.

### G05-S23 Approve this quotation?
- Where: `_confirmApproval`, line 4485. Reached from: "Approve" on a quote.
- Data: "<vendor> — Rs <selling> to the customer"; "Supplier cost Rs x · your margin Rs y (<rule source>)"; "This is Rs x more than the cheapest quote on this request." (red) or "This is the cheapest quote on this request."; caution lines; "Every other supplier on this request will be marked rejected, and a bill will be posted to the ledger."; "Rs x will show on the customer's tracker. The supplier's cost and your margin stay internal."
- Primary action: "Approve" (dark). Other: "Cancel". Dismissing by clicking outside cancels.
- After confirm (5131-5300): snackbar "Approving…"; batch on `hotelQuotes` (winner approved, others rejected); vendor `acceptedCount`; `advanceHotelRequest` to "Rate selected" with `tentativeRatePkr`; `private/costing`; `sellingPkr`; `partyIdFor`; `autoPost` vendor bill. Result snackbar "<vendor> approved — selling Rs x published to the customer tracker, vendor bill posted." or red "Approving needs the procurement.manage permission — nothing was changed." / "Approve failed midway: <error> — check the quote status before retrying."
- Before the dialog: "Cannot approve — <reason>" when the cost in rupees is unknown (5124).
- Narrow: risky (unbounded Column). Design system: old.

### G05-S24 Ask <vendor> to re-quote / Reject this quote / Reopen this quote
- Where: `_review`, line 4568. Reached from: "Revise", "Reject", "Reopen" on a quote.
- Form: "What should they change?" (helper "The supplier will read this, word for word, on WhatsApp.") or "Why (internal)" (helper "Kept on the record. Not sent anywhere."); Reopen has no field and no text. The box opens pre-filled with the quote's last review note (4571) and may be sent empty (G05-P65).
- Primary action: "Send request" / "Reject" (red) / "Reopen". Other: "Cancel".
- Writes: `hotelQuotes/{id} {status, reviewNote, reviewedBy, reviewedAt}`; for re-quote `vendorMessages.add({kind: 'revision', ...})`; audit log.
- Feedback: snackbar "Revision requested — <vendor> will be messaged." or "<vendor>: rejected." Error: silent (unguarded).
- Narrow: ok. Design system: old.

### G05-S25 Quotation tile
- Where: `_quoteTile`, line 4670. One per quote in the request dialog.
- Data: vendor name; badge "BEST VALUE" (gold gradient) or "CHEAPEST"; approved tick; a line "Available / NOT available · room · meal · valid ... · notes · synced <time>"; the reason for best value; caution lines; attachment row ("Attachment (filed in Drive)" / "Supplier attachment" + "not filed yet"); floating-screenshot notice; extraction badge + ticket summary + "Ticket details" (part 2); right side: customer price (17px), "cost Rs x · margin Rs y", "+Rs x for the customer".
- Actions: icon "Quotation PDF (customer price only)" → reads `settings/payment`, `printQuotationPdf`; mail icon "Email the quotation to <email>" (approved quotes; disabled with a reason in the tooltip) → gateway `emailQuote` → S27; chat icon "WhatsApp this quote to the customer" → `wa.me` link with `quotationWhatsAppMessage`; attachment icon "Remove this media from the quote" → S26; "Revise", "Reject", "Reopen" → S24; "Approve" → S23 (disabled when the supplier said not available).
- Feedback: mixed (snackbars, dialogs, none). Narrow: breaks — a single Row. Design system: old, plus `AppColors.goldGradient`, `Colors.white`, `Color(0x111E8E5A)`.

### G05-S26 Remove media?
- Where: `showDialog` at 4855. Text: "Detaches the supplier's file and any AI-extracted details from this quote. The supplier's sheet keeps its own copy. This cannot be undone here."
- Buttons: "Keep", "Remove" (default colour). Write: `hotelQuotes/{id}` clears `attachmentUrl`, `archivedUrl`, `ticket`; sets `extractStatus: 'removed'`. Feedback: none. Error: silent.

### G05-S27 Quotation emailed / Email not sent
- Where: `showDialog` at 5010 and 5027. "Sent to <email> from the company Google account." or the error text; button "Close". No confirmation before sending, no busy state; the call can run for about two minutes and the server does not hold back a second press.

## UX problems

Full text for each (experience and fix) is in the JSON file; one line each here. Path is `lib/features/admin/admin_hotel_desk.dart` unless given.

Blockers (4)
- G05-P60 [added on verification] loading-state, S12, :1726 `ref.read(marginPolicyProvider).value ?? const MarginPolicy();` — the form is filled from a one-time read; nothing on the desk page keeps the margin rules loaded (the only watcher is the request dialog, 3915). Opened before any request dialog in the session, every margin is blank; "Save" writes 0 for the house default and all eight services (2073-2080). Fix: load the saved margins first; no Save until they are known.
- G05-P4 form-validation, S12, :1846 `'value': double.tryParse(row.$2.text.trim()) ?? 0,` — "12%" is saved as 0 margin, silently. Fix: numeric fields with inline errors; block Save.
- G05-P5 form-validation, S12, :2099 `e.key: FieldValue.delete(),` — a blank or unreadable rate deletes the currency; default boxes start blank while loading. Fix: loading state, inline validation, explicit Remove.
- G05-P6 error-state, S19, :4063 `title: const Text('Final confirmed rate (PKR)'),` — publishes a price to the customer with no validation, success or error message; non-digits are stripped (4078), so "185000.50" is saved as Rs 18,500,050. Fix: validated whole-rupee form, busy state, toast, visible error, permission gate.

Major (41)
- G05-P1 feedback, S7, :689 `label: const Text('Create the sheet'),` (severity corrected: was blocker) — no busy state for a call that can run three minutes; result is a snackbar behind the dialog; a second press is answered "that job is already running" by the server, also behind the dialog. It does not create a second sheet (server lock, server/app.js:1488-1496; Gateway re-uses the registered sheet). Fix: in-button busy state and in-panel result.
- G05-P2 feedback, S8, :859 `label: const Text('Create the booking sheet'),` (severity corrected: was blocker) — same for "Create the booking sheet", "Repair & repaint", "Connect a different sheet": a 90-second wait with a dead-looking button; nothing is duplicated. Fix: same.
- G05-P3 error-state, S7 and S8, :748 `label: Text(enabled ? 'Pause' : 'Resume'),` (severity corrected: was blocker; rule line corrected to firestore.rules:834) — unguarded settings write; only the super admin may write; everyone else gets nothing, and nothing is damaged. Fix: guarded action and a matching gate.
- G05-P7 hierarchy, S1, :2323 `label: const Text('Sync all vendor sheets'),` — chips, five outlined and two filled buttons in one Wrap. Fix: one primary, filters on their own row, overflow menu.
- G05-P8 status-clarity, S1, :587 `'Synced $total quotation${total == 1 ? '' : 's'} from all '` — skips Gateway-managed vendors and reports "Synced 0". Fix: say what was checked; demote the button.
- G05-P9 responsive, S1, :2162 `child: Column(` — nothing scrolls; no room for the table at 390px. Fix: one scrolling page with a sticky tab bar.
- G05-P10 error-state, S1, :2129 `final quotes = ref.watch(hotelQuotesProvider).value ?? const [];` — loading or failed quotes look like zero quotes. Fix: skeleton and an error banner.
- G05-P11 accessibility-contrast, S3, :2761 `.copyWith(fontSize: 9, letterSpacing: 1.4)` — 9px labels, 8.5px status pills, 9.5px state pills. Fix: 11-12px minimum from the type scale.
- G05-P13 consistency, S4, :2477 `'Request no, customer, phone, city…',` — two search boxes. Fix: one.
- G05-P14 responsive, S4, :2407 `const Spacer(),` — filter Row cannot wrap; overflows below about 700px. The check_toolbars guard passes only because it does not count chips and icon buttons. Fix: wrapping filter bar.
- G05-P15 empty-state, S4, :2469 `child: Text('No requests here yet.',` — same text for no data, filter and search. Fix: three designed states.
- G05-P16 status-clarity, S4, :561 `'done' => r.status.isTerminal,` — "Completed" includes cancelled. Fix: rename or split.
- G05-P17 status-clarity, S4, :2904 `DateFormat('d MMM yyyy').format(r.checkIn),` — exports print "1 Jan 2000", "1" room and "2" pax for requests without them. Fix: blank when absent.
- G05-P20 navigation-dead-end, S6, :2622 `if (w is IconButton && w.onPressed != null)` — "Refresh this row in the vendor sheets" unreachable. Fix: actions as data; restore it.
- G05-P21 responsive, S6, :2677 `tooltip: 'Internal costing sheet (PDF) — supplier costs & '` — tooltip sentences as menu labels. Fix: short labels; Delete separated.
- G05-P22 consistency, S6, :3516 `tooltip: 'Send to vendors now',` — two send controls with different behaviour. Fix: one, always with the preview.
- G05-P27 destructive-confirm, S7 and S8, :697 `? 'Connect a different sheet'` — replaces the live register without a warning. Fix: named confirmation.
- G05-P28 form-validation, S9, :1069 `content: Text('That is not a Google Sheet link.')));` — validation after closing, under the parent dialog. Fix: inline, disable "Connect".
- G05-P29 status-clarity, S10, :1457 `put('Vendor sheets in Drive', null, 'could not list — $e');` — a failed check spins for ever. Fix: "Could not check" state.
- G05-P30 label-jargon, S10, :1242 `: 'MISSING — free-form fallback only (24h window)')` — engineering titles and answers. Fix: plain verdicts, details expandable.
- G05-P32 feedback, S10 and others, :1492 `content: Text('Diagnostics report copied.')));` — snackbars from dialogs appear under the dialog. Fix: feedback in the dialog.
- G05-P33 error-state, S11, :1671 `shown.isEmpty ? 'not configured' : shown,` — a failed read looks like "not configured"; blank wait before opening. Fix: loading and error states.
- G05-P34 responsive, S12, :1828 `labelText: 'Round up', isDense: true),` — rule rows unusable at 390px. Fix: stacked rule cards.
- G05-P36 label-jargon, S13 and S4, :3095 `'fan-out. Check Recent distributions, or Diagnostics if '` — "fan-out", "HELD", "PIPELINE OFF", error codes; places named but not linked. Fix: plain words and links.
- G05-P37 error-state, S13, :3056 `.update({'fanoutRetry': true});` — no busy state for up to 10 seconds; refusal silent. Fix: busy state and inline error.
- G05-P38 error-state, S14, :3318 `if (!snap.hasData) {` — endless spinner on failure. Fix: error state with retry.
- G05-P39 status-clarity, S14, :3424 `line(true, 'No quotation yet',` — green tick for "nothing yet", red for "none recorded"; vendor ids; no times. Fix: three states, names, timestamps.
- G05-P41 loading-state, S17, :3569 `final results = await Future.wait([` — nothing happens while reading; nothing on failure. Fix: open at once with loading and error states.
- G05-P42 label-jargon, S17, :3671 `section('Everything submitted', [` — database keys and internal flags as labels. Fix: form labels; system fields collapsed.
- G05-P43 navigation-dead-end, S17, :3748 `: Text('unsupported type',` — PDFs cannot be opened. Fix: Open or Download for every file.
- G05-P46 responsive, S16 and S25, :4142 `Text('Move to:',` — footer Row needs about 500px before the chips and overflows on a phone; quote tile Row cannot wrap. Fix: sticky footer with one button and a menu; stacking quote cards.
- G05-P47 hierarchy, S16, :4098 `label: const Text('Set final rate',` — no single next step; current status not marked among the chips. Fix: status-aware primary action and a stepper.
- G05-P48 label-jargon, S16, lib/data/models/procurement.dart:98 `'Awaiting your confirmation', 7),` — customer wording shown to staff. Fix: staff-facing label in the console only.
- G05-P49 destructive-confirm, S16, :4172 `if (s == RequestStatus.cancelled) {` — other status moves change the customer's tracker on one tap, in any direction. Fix: confirm customer-visible moves; Undo.
- G05-P53 feedback, S22, :4450 `? 'Telling the vendor to issue…'` — progress and result as snackbars behind the dialog; the progress message lasts 20 seconds, the call up to about two minutes; buttons stay enabled and the server does not hold back a repeat. Fix: busy state; result kept on the request.
- G05-P54 error-state, S24, :4578 `_ => 'Reopen this quote',` — unguarded writes; half-done re-quote; empty Reopen dialog. Fix: guarded writes; explain Reopen.
- G05-P55 destructive-confirm, S25, :4988 `: 'Email the quotation to ${r.email}',` — one click emails the customer; no busy state for up to about two minutes, a second click sends again; result in its own dialog. Fix: confirm, disable, toast.
- G05-P57 error-state, S1 (whole desk), :1024 `.showSnackBar(SnackBar(content: Text('Failed: $e')));` — raw exception text in errors. Fix: one error component.
- G05-P61 [added on verification] loading-state, S6 and S16, :2530 `ref.read(marginPolicyProvider).value ?? const MarginPolicy(),` — "Internal costing sheet (PDF)" prices from a one-time read: before any request dialog has been opened it prints every quote with no margin. The request dialog has the same fallback while rules load or fail (3915): tiles show cost as the customer price and "Approve" would publish it. Fix: wait for rules and rates; block Approve and the PDF until known.
- G05-P63 [added on verification] loading-state, S1, :2293 `in ref.read(marketingPagesProvider).value ??` — "New request" gets its campaign list from a one-time read; unless the Marketing Pages screen was visited in the session the list is empty and the form has no campaign field (lib/features/procurement/new_request_dialog.dart:285). Fix: load campaigns when the form opens.
- G05-P65 [added on verification] form-validation, S24, :4571 `final note = TextEditingController(text: q.reviewNote);` — the re-quote note that the supplier reads on WhatsApp opens pre-filled with the last review note, including an earlier internal reject reason; it can also be sent empty. Fix: start empty, require text, preview what will be sent.

Minor (19)
- G05-P24 label-jargon, S7, :985 `'Already there — $written was not written twice. The '` (severity corrected: was major — the words appear only in duplicate and failure messages) — "idempotent", "The Gateway refused it". Fix: plain wording.
- G05-P25 error-state, S7, :995 `'written. The row id would have been $id.';` (severity corrected: was major; wait corrected) — when the Gateway is only slow the box reads "The Gateway refused it: Still running ... It has NOT failed ... Nothing was written." The wait is 90 seconds (lib/data/admin_api.dart:234), not 30; the six-minute timeout at 978 never applies. Fix: honest "no answer yet" message.
- G05-P45 error-state, S16, :3882 `title: 'This request is no longer on the desk',` (severity corrected: was major — reached only when the request vanishes while open) — not-found, loading and error are drawn outside the dialog frame with no close or back button. Fix: same frame, "Back to the queue".
- G05-P59 loading-state, S7 and S8, :606 `ref.watch(integrationSettingsProvider).value ?? const {};` (severity corrected: was major) — a connected register shows "Not set up yet" and offers "Create" while settings load or fail. Pressing it does not make a second sheet; it re-uses the registered one and switches a paused register back on (server/app.js:2316-2334). Fix: loading and error states.
- G05-P62 [added on verification] consistency, S20, :4180 `confirmLabel: 'Cancel request');` — the cancel confirmation has two buttons that both start with "Cancel". Fix: "Keep request" / "Cancel request".
- G05-P64 [added on verification] perceived-performance, S6, S2, S4, S15, S25, :2681 `onPressed: () => _internalCostingPdf(r),` — PDF, export and delete actions show nothing while they work (the costing PDF reads three documents first); a failed PDF says nothing. Fix: shared "Preparing…" state and visible error.
- G05-P12 status-clarity, S3, :2342 `_kpi('Quotes in', m.quotesReceived),` — terse labels, hover-only help on two tiles, tiles ignore the desk chip ("Air Tickets" selected, tiles still count everything).
- G05-P18 label-jargon, S5, :2724 `DetailRow('Service', r.service),` — service codes ("groupTicket") instead of names.
- G05-P19 consistency, S4, :2433 `icon: const Icon(Icons.table_view_outlined,` — unlabelled export icons; same icon as "Central Leads"; internal keys in the PDF note.
- G05-P23 responsive, S4, lib/features/admin/widgets/app_table.dart:200 `this.actionsWidth = 76,` — action slot too narrow when the inline send icon shows (worked out from code).
- G05-P26 status-clarity, S7, :947 `String _testStatus = '';` — old test result still shown when the dialog is reopened.
- G05-P31 status-clarity, S10, :1301 `'Suppliers needing attention',` — five checks appear late; no "Run again"; no links to the fix.
- G05-P35 consistency, S12, :1807 `child: Text(k == MarginKind.percent ? '%' : 'PKR',` — two wordings for the same choice; edits lost on outside click.
- G05-P44 other, S17, S16, S18, :3648 `icon: const Icon(Icons.close)),` — close icons without tooltip; image viewer without a close control.
- G05-P50 status-clarity, S16, :4114 `label: const Text('Need booking',` — disabled buttons give no reason.
- G05-P51 empty-state, S16, :4046 `'No quotations yet. Sync vendor sheets or '` — empty text describes the old manual process.
- G05-P52 feedback, S21, :4252 `tooltip: 'Copy booking reference',` — copy with no confirmation.
- G05-P56 destructive-confirm, S26, :4858 `title: const Text('Remove media?'),` — irreversible, default-coloured button, no feedback, unguarded write.
- G05-P58 hierarchy, S1, :2385 `Tab(text: 'REQUESTS'),` — capital-letter tabs; desk chips look page-wide but filter two of four tabs.

## Business-logic flags (not UX fixes)

1. :2238 — "Central Leads" / "Booking Data" are gated on `crm.edit`, but their Pause / Resume write `settings/integrations`, which firestore.rules:834 allows only for the super admin.
2. :4087 — "Set final rate" always moves the request to "Rate selected" and overwrites `sellingPkr`, whatever the current status, with or without an approved quote, with no UI permission check.
3. :4155 — "Move to:" allows any status after any other; only Cancelled confirms.
4. :5222 and :5228 — after approval, the `private/costing` and `sellingPkr` writes swallow errors, and the success message is shown anyway.
5. :5270 — `autoPost`'s result is ignored; when it posts nothing (voided voucher, `blockedByVoid`) staff are still told "vendor bill posted".
6. :5240 — services not listed (including ground handling) book the vendor bill to "hotels" cost of sales.
7. :5055 — WhatsApp link: leading 0 becomes 92; any other number is used as typed.
8. :373 — manual sheet sync: blank availability with a rate counts as available; every non-digit is stripped from the rate.
9. :400 — each manual sync adds to the vendor's `quotesCount` although the quotes are rewritten in place.
10. :2099 — blank currency = deleted; SAR 74, USD 278, AED 76 shown when nothing is stored.
11. :2087 — a removed supplier deal is written as a zero rule; zero means "no rule", so a real 0% deal cannot be stored.
12. :978 — six-minute timeout around a call that stops watching after 90 seconds and throws "Still running ... It has NOT failed" (lib/data/admin_api.dart:108, 234); the desk shows that as "The Gateway refused it ... Nothing was written." (corrected on verification: was "gives up at 30 seconds").
13. :3796 — delete does not remove `hotelRequests/{id}/private/costing` or the request's `vendorMessages`.
14. :561 — "Completed" = completed or cancelled; "Approved" = Rate selected up to Confirmed.
15. :2267, :2274, :2438, :2554, :4972 — five PDF actions; none calls the Urdu/English language gate, although print_language.dart:3-7 says every PDF action does. A search of lib/ finds no caller of `showPrintLanguageDialog` anywhere; the quotation builder keeps its own switch (lib/features/admin/quotation/admin_quotation_builder.dart:819).
16. :2575 — `_isSuperAdmin` reads once instead of watching.
17. :2586 — the inline one-click send is offered only for "NO VENDOR MATCHED" or held requests.
18. :5124 — approval refused when the rupee cost is unknown (intentional; keep).
19. :3827 — status pill colours: red for Cancelled, green for Completed and Confirmed, gold for the other ten.
20. :1746 [added on verification] — the Margins form is pre-filled from the combined policy, which already folds in each service's "Margin %" from `settings/serviceRegistry` (lib/data/models/margin.dart:205-216); Save writes it into `settings/margins` as an explicit rule, after which later edits of "Margin %" in the pipeline panel are ignored for that service (margin.dart:211).
21. :1726 [added on verification] — Margins & currency, the internal costing PDF (2530) and the request dialog (3915) all fall back to an empty margin policy when the rules are not loaded; in the Margins dialog that empty state can be saved (G05-P60). A loading fault, not a pricing decision.
22. :4078 [added on verification] — "Set final rate" strips every non-digit: "185000.50" or "185,000.00" is saved as 18500050.
23. :1032 [added on verification] — after a successful create or connect the server sets `centralLeadsEnabled` / `bookingMirrorEnabled` to true (server/app.js:2316-2334), so connecting a different sheet silently resumes a paused register.
24. :4455 [added on verification] — `needBooking`, `paymentReceived` and `emailQuote` are not in the server's one-at-a-time list (server/app.js:179-196) and their buttons are not disabled while a call runs: a double press messages the supplier or the customer twice.

## Must-keep behaviours found here

- KPI strip above the list (:2333). `test/admin_menu_drawer_test.dart` builds `AdminHotelDesk` and overrides `deskMetricsProvider`.
- Per-row actions and Open (:2583; app_table.dart:890); Quick view on single click (:2487).
- Exports follow filter and search from one column definition (:2890). Table state key `'desk-requests'` (:2472). 400-row notice (:2460).
- Queue loading and error state (:2121).
- Gates pinned by `tool/rules/apigates.test.mjs`: Diagnostics on `procurement.manage` (:2218); "Central Leads" and "Booking Data" on `crm.edit` (:2238, :2251) — the test matches `canReach(ref, 'crm.edit')` within 300 characters before the text `Booking Data`; "Need booking", "Payment received" and `emailQuote` on `_can('procurement.manage')` (:4110, :4132, :4985-5006).
- `tool/rules/centrallead.test.mjs` matches `_showCentralLeads`, `Send test row` (:734), `_showFullSubmission`, `Everything submitted` (:3671), `_documentTile`, `InteractiveViewer`, `base64Decode`.
- `tool/rules/sharing.test.mjs` matches `'Vendor sheet privacy'` (:1425), `PUBLIC LINK on` (:1431), `['public'] != false` (:1422). `tool/rules/vendorhealth.test.mjs` matches `SYNC FAILING` (:1309).
- `tool/rules/b2cspeed.test.mjs`: delete removes the `documents` subcollection (:3791). `tool/rules/costingprivacy.test.mjs`: `costPkr` and `marginPkr` go to `private/costing`, `sellingPkr` alone to the parent (:5212-5228). `tool/rules/voucherperm.test.mjs` reads `Widget _voucherRow(HotelRequest r)` (:4315). `tool/rules/driveattach.test.mjs`: `'floating-image'` and `FLOATING over` (:4791, :4798).
- `test/request_state_test.dart` and `test/request_summary_test.dart` pin the state labels and the summary line (:437).
- Send dialog: preview, re-send note, per-vendor result, 45-second honest timeout (:3031, :3172).
- Cancel confirmation (:4172). Approval confirmation and the unknown-cost refusal (:4485, :5124). Pricing through `compareQuotes`, `costOf`, `applyMargin` untouched.
- Voucher: "Issue voucher" / "Open voucher" via `issueAndOpenVoucher` (:4375).
- PDFs: `printQuotationPdf` (:4972), `printInternalCostingPdf` (:2554), guidebooks (:2267, :2274) — designs untouched.
- [added on verification] `tool/rules/quotedoc.test.mjs` matches `confirmedRatePkr: rate,` (:4090) and `'sellingPkr': confirmedRatePkr,` (:260) — the "Set final rate" write. `tool/rules/bookingvoucher.test.mjs` requires `issueAndOpenVoucher(` in this file and no local `on VoucherNotReady catch` (:4375).
- [added on verification] Create / Connect / Repair for both registers stay single gateway calls (:1003): the server already refuses a second press while one runs and the Gateway re-uses the registered sheet; the redesign adds a busy state, not retries.
- [added on verification] The row action "Refresh this row in the vendor sheets (no messages sent)" (:3481, writes `rowRepair: true`) is unreachable today, not dead: restore it, do not delete it.
- Not found in this range: autosave drafts, popup-guided quotation creation, validity indicator, Duplicate, voucher picker, PDF theme selection, the language gate (see flag 15).

## Backend contract touched

Gateway actions (POST /admin/gateway through `adminGateway`, lib/data/admin_api.dart:29):
`createCentralLeadsSheet` :691 · `createBookingSheet` :862 · `refreshBookingSheet` :885 · `setBookingSheet` :936 · `appendCentralLead` :964 · `setCentralLeadsSheet` :1032 · `testGateway` :1163 · `listVendorSheets` :1326 · `auditVendorSheets` :1358 · `needBooking` and `paymentReceived` :4455 · `emailQuote` :5006. Voucher: `issueVoucher(requestId)` :4375 (lib/data/admin_api.dart:127).

HTTP: GET `{kApiBase}/healthz` :1111 · GET `{kApiBase}/healthz/reads?limit=3` :1138 · Google Sheets CSV export through `SheetsSyncService.fetchRows` :309 · `https://wa.me/<number>?text=` :5064.

Firestore reads: `hotelRequests` (newest 400) :65 · `vendors` :78, :1258, :1290, :1329 · `hotelVendors` :96 · `settings/currencyRates` :136, :1859 · `settings/margins` :166 · `settings/serviceRegistry` :171 · `hotelQuotes` (newest 2000) :192, :3313, :3784, :5157 · `settings/integrations` :606, :786, :1180, :1602 · `settings/notifications` :1196 · `vendorWaTemplates` :1214 · `settings/payment` :1607, :4967 · `hotelRequests/{id}` + `private/costing` :2539 · `settings/docs` :2551 · `requestFanout/hotelRequests_{id}` :3041, :3307 · `vendorMessages` :3309 · `hotelRequests/{id}/documents` :3571.

Firestore writes:
- `hotelRequests/{id}`: status, selectedQuoteId, confirmedRatePkr, sellingPkr, timeline :251 · `notifyCustomerRetry` :2653 · `fanoutRetry` :3056, :3529 · `rowRepair` :3491 · `sellingPkr` :5223.
- `hotelRequestStatus/{number}` (public tracker mirror) :266.
- `hotelQuotes/{vendorId}_{number}` :386 · review fields :4634 · media removal :4877 · approval batch :5163.
- `vendors/{id}`: lastSyncAt, lastError, quotesCount :397, :422 · acceptedCount :5180.
- `settings/integrations` :750, :898 · `settings/margins` :2072 · `settings/currencyRates` :2090 (all through `AdminRepo.saveSettings`).
- `vendorMessages` add :4645 · `hotelRequests/{id}/private/costing` :5212.
- Delete batch: `hotelRequests/{id}/documents/*`, `hotelRequests/{id}`, `hotelRequestStatus/{number}`, `requestFanout/hotelRequests_{id}`, `hotelQuotes/*` :3796-3806.

Added on verification — reads the first draft missed: `marketingPages` through `marketingPagesProvider` (one-time read for the New request campaign list) :2293 · staff record through `staffSelfProvider` (every permission gate) :115 · `gatewayJobs/{jobId}` (polled by `adminGateway` for every gateway action, lib/data/admin_api.dart:81) · `bookingMirrorLog` (newest 5, shown inside Confirmed Booking Data by `_BookingSyncFailures`, :910; widget in part 2) · `settings/docs` through `docSettingsProvider` (quotation PDF) :4976.

How the gateway call behaves (checked on verification, lib/data/admin_api.dart:29-110): POST `/admin/gateway` must be accepted within 30 seconds and returns a job id; the result is read from `gatewayJobs/{jobId}` every 1.5 seconds for 90 seconds, or for the per-action time in `kGatewayWait` (three minutes for `createCentralLeadsSheet`); after that it throws "Still running — ... It has NOT failed". The server refuses a second run of the same register action while one is running (server/app.js:1488-1496); it does not do so for `needBooking`, `paymentReceived`, `emailQuote`.

Other: `AdminRepo.logChange` :276, :4654 · `AdminRepo.partyIdFor` :5248 · `AdminRepo.autoPost(VoucherType.bill)` :5270 · `FirebaseAuth.instance.currentUser.email` :3816 · PDF builders :2267, :2274, :2438, :2554, :4972 · CSV builder :2428.

## Design-system usage

Commands (run from the repo root; `F=lib/features/admin/admin_hotel_desk.dart`):

```
sed -n '1,4100p' $F | grep -oE '<pattern>' | wc -l       # assigned range
sed -n '4101,5312p' $F | grep -oE '<pattern>' | wc -l    # rest of the request dialog
```

| Pattern | 1-4100 | 4101-5312 |
|---|---|---|
| `Color\(0x` (raw colour literals) | 2 (lines 3827, 3829) | 1 (line 4679) |
| `Colors\.[a-zA-Z]+` | 0 | 2 (`Colors.white`) |
| `\bcc\.[a-zA-Z0-9]+` (older console palette) | 69 | 32 |
| `AdminColors\.` | 0 | 0 |
| `AdminSpacing\.\|AdminRadius\.\|AdminShadow\.` | 0 | 0 |
| `AppSpace\.` | 60 | 17 |
| `AppRadius\.` | 4 | 4 |
| `AppColors\.` | 0 | 1 (`goldGradient`) |
| `fontSize: *[0-9.]+` | 32 | 28 |
| `TextStyle\(` | 7 | 13 |
| `AppType\.[a-zA-Z]+` | 68 | 24 |
| `GoogleFonts\.` | 0 | 0 |
| `ElevatedButton` | 0 | 0 |
| `FilledButton` | 13 | 8 |
| `OutlinedButton` | 13 | 4 |
| `TextButton` | 16 | 16 |
| `IconButton\(` | 13 | 5 |
| `SnackBar\(` | 32 | 20 |
| `AlertDialog\(` | 10 | 6 |
| plain `Dialog(` | 3 (lines 3634, 3739, 3922) | 0 |
| `CircularProgressIndicator` | 5 | 1 |
| `LinearProgressIndicator` | 0 | 0 |
| `Skeleton\|Shimmer` | 0 (the skeleton comes from `AsyncSection`) | 0 |
| `ChoiceChip\|ActionChip` | 3 | 1 |
| `PopupMenuButton\|MenuAnchor` | 2 | 0 |

- IconButtons with no tooltip (awk over the eight lines after each `IconButton(`): 2 — lines 3646 and 3937 (both close icons).
- `fontSize` values in 1-4100: 12 (6), 11 (5), 13 (3), 12.5 (3), 11.5 (3), 16 (2), 15 (2), 10.5 (2), 9.5, 9, 8.5, 24, 22, 17 — fourteen sizes.
- `cc.*` most used in 1-4100: error 15, textTertiary 13, success 10, gold700 6, gold600 5, textSecondary 4, textPrimary 4.
- `AppType.*` in 1-4100: bodySmall 41, eyebrow 9, h2/h3 7, bodyDense 5, labelSmall 3, body 2, price 1.
- Shared components used: `AppTable` 1, `AsyncSection` 2, `EmptyState` 1, `DetailRow` 4, `runGuarded` 2, `confirmDialog` 1, `dialogWidth` 9 (admin_ui.dart, app_table.dart). Everything else is built in place.
- Fixed widths: 130 (:1537), 150 (:1664), 118 (:1793), 88 (:1799), 60 (:2014), 140 (:2030), 220 (:2409), 150 (:3610); dialog caps 680 x 640 (:3637) and 900 x 640 (:3925); fixed height 480 (:3304).

## Redesign recommendations

Behaviour and backend calls stay exactly as they are; every item below is layout, wording, states and feedback.

Desk page (S1, S2, S3, S4)
- Page header: title, one primary button "New request" (its campaign list loaded when the form opens, G05-P63). Secondary actions in one "More" menu: Settings, Diagnostics, Central Leads, Booking Data, Guides, "Check manual vendor sheets" (today's "Sync all vendor sheets").
- Filter bar under the header, wrapping: desk segmented control, status segmented control with counts, one search box, Columns, Export menu (CSV, PDF).
- KPI strip: shared KPI tile, five or six numbers, readable labels, follows the desk filter; horizontal scroller on phones.
- Tabs: shared tab component, sentence case, sticky; the whole page scrolls.
- Table: shared data table; skeleton cells for Quotes until quotes load; error banner if quotes or vendors fail; three designed empty states; card list at 390px (number, customer, summary, two state badges, status, overflow menu).
- State badges: shared status badge with plain labels ("Not sent", "Sent to 3 suppliers", "No supplier matched", "Waiting — details missing", "Sending failed") — labels come from request_state.dart, whose tests must be updated together with any wording change.

Row actions and Quick view (S5, S6)
- One shared row menu built from data: Send to vendors, Refresh vendor sheet row, Retry customer message, Internal costing PDF, Communications log, then a divider and Delete in red. Open stays visible. The Quick view footer carries Open and Send.

Integration panels (S7, S8, S9) — one pattern
- Side panel or settings page: status header (Connected / Paused / Not set up / Checking…), the sheet link with Open, one primary action for the state, secondary actions in a row, each with its own busy state and an in-panel result line. Connect is an inline field with live validation. Swapping the sheet and pausing confirm. Loading and error states for the settings read.

Diagnostics (S10)
- Full-height panel: all checks listed from the start; four states (checking, OK, problem, could not check); plain title and one-line verdict with "Details"; "Run again" and "Copy report" in the header; each problem links to its fix.

Settings dialogs (S11, S12)
- Sheet codes: shared key/value list with copy, loading and error states.
- Margins & currency: settings page with sections; the saved margins and stored rates are loaded before the form is shown and Save is disabled until then (G05-P60); numeric fields with % / Rs suffix and inline validation; example price beside each rule; explicit Remove for a deal or a currency; unsaved-changes guard; sticky Save bar; stacked rule cards at 390px.

Confirm-and-progress dialogs (S13, S15, S19, S20, S22, S23, S24, S26, S27) — one pattern
- Shared dialog: title that names the object, body that states the consequence, one primary button with a busy state, result and errors shown in the dialog, destructive variant in red. S13 keeps its preview list and per-vendor result; S23 keeps every line of its content; S19 gains validation and a "customer will see this price" line; S27 becomes a confirm before sending plus a toast.

Request view (S16, S17, S18, S21, S25)
- Full page or wide side panel: header (number, customer, status stepper with the current step marked, close/back); tabs or sections "Quotations", "Submission & documents", "Communications".
- Quotes: stacking cards; Approve the only filled button; PDF, Email, WhatsApp, Revise, Reject in a labelled secondary row; badges at readable size.
- Sticky footer: the one next step for the current status (Approve a quote → Set final rate → Need booking → Payment received → Issue voucher), other status moves in a "Change status" menu with confirmation for customer-visible moves.
- Booking card: reference with copy feedback, document link, extraction status as a badge, voucher button.
- Submission: human labels, system fields collapsed, every document opens or downloads; shared lightbox with close.
- Loading, error and not-found rendered inside the same frame with "Back to the queue".
- Prices wait for margin rules and exchange rates: a loading state on the price block, Approve and the costing PDF blocked until they are known (G05-P61).
- Re-quote note starts empty, is required, and shows "This will be sent to <vendor>" (G05-P65). Cancel confirmation uses "Keep request" / "Cancel request" (G05-P62).
- Buttons that message a supplier or a customer (Need booking, Payment received, Email) are disabled from the first press until the result is shown (G05-P53, P55).

Read-only log (S14)
- Timeline component with section headings, three line states, vendor names, timestamps, error state with retry; height from the viewport.

## Refuted on verification

- G05-P40 (was minor, responsive, S14, :3304 `height: 480,` — "fixed height in a non-scrolling dialog overflows on a short window"). Not true: AlertDialog lays its content out inside a Flexible (flutter/lib/src/material/dialog.dart:920), so the 480px box is clamped to the height that is left and the ListView inside it (3384) scrolls. On a short window the log gets shorter; nothing is cut off.
