# Procurement flow, end to end (FB) — audit

Flow audit of the Procurement Desk as operations staff live it: request in, suppliers asked, quotes back, one approved, customer quoted, hold, payment, issue, voucher, register. All line numbers are in `lib/features/admin/admin_hotel_desk.dart` unless another path is given. Server files were read only to learn what a button really sets off; nothing was changed.

## Summary for synthesis

- One request passes through 14 hand-offs and 4 different screens (REQUESTS table, request dialog, Communications log, DELIVERY tab), plus 5 settings dialogs and the campaign page in Marketing Pages. The request dialog is the whole working surface after step 2: 3 footer buttons, 7 "Move to:" chips, and per quote up to 3 icons and 3 buttons.
- Biggest gap: the server sends messages the screen does not announce. "Approve" (5094-5308) also emails and WhatsApps the customer and writes won/lost into every asked supplier's sheet (server/triggers.js:500-605); "Move to: Confirmed" also changes the winning supplier's sheet row to "QUOTATION WON — CONFIRMED" (server/triggers.js:535-549; functions/vendor-status.js:146-157 calls `pushVendorStatus`, a Gateway `setRequestStatus` sheet write, 80-99) (corrected on verification: was "also messages the winning supplier"; this code path writes the supplier's sheet row and sends no WhatsApp). Neither confirmation says so.
- Twelve facts the server writes onto a request are never shown anywhere in the console: what each supplier was told on approval (`vendorOutcome`), the "won" message (`vendorWon`), the Need booking and Payment received asks (`needBooking`, `paymentReceived`), row-repair results, auto-send sent/held stamps, fast reminder, backup escalation, the campaign hold reason, the "register only" reason, and the Central Leads row result. "Was the supplier told, and when?" is answered by data the console already has but does not read. [added on verification] A thirteenth: the server's verdict on the customer email, `customerEmail: {at, verdict}` (server/triggers.js:561, 568), is read by no console code (a search of lib/ for `customerEmail` finds only the New request form's own text box).
- [added on verification] Approve by a member of staff who holds procurement.manage but is not in the Accounts department breaks halfway and then says nothing happened: the ledger (`finTxns`) accepts reads and writes only from the owner or Accounts (firestore.rules:641-647, 736-744), so `autoPost` is refused after the quotes, the status, the tracker price and the selling price have already been written; the catch then shows "Approving needs the procurement.manage permission — nothing was changed." (5291-5297), while the server goes on to email and WhatsApp the customer. Read from code and rules, not run live.
- After approval the board goes blind: no status, column, pill or KPI for "asked to hold", "held", "told to issue", "issued", "voucher issued". The 12 request statuses (lib/data/models/procurement.dart:89-102) skip all of them; suppliers see 10 statuses and customers 7 (procurement_settings.dart:65-124). Three vocabularies for one request.
- Double-send risk on every message button: "Approve" (no busy state; each run repeats the whole chain and raises the supplier's acceptance count again; the bill is matched on voucher type and request number, so a second run normally re-syncs the one bill rather than posting a second, lib/features/admin/admin_providers.dart:1117-1118, 1153-1199) (corrected on verification: was "each run posts a vendor bill, 5270-5281"), "Need booking" and "Payment received" (20-second snackbar for a wait of up to 2 minutes, button stays live, 4448-4452 and lib/data/admin_api.dart:44, 75-76), "Email the quotation" (no busy state, 4981-5045), "Send" in the send dialog (live during a 10-second read, 3049-3056). A sheet failure with a successful WhatsApp is reported as "failed" (server/app.js:1958-1964), which invites a second "issue now" message to a supplier.
- The send preview "This will deliver to N vendors" is computed in the browser from Active, "Include in auto fan-out" and service only (2969-2977) (corrected on verification: was "by service only"). The server caps at 5 (request-fanout.js:1722-1725), holds Backup-tier suppliers back, and uses campaign routing (1733-1744). The preview can name the wrong suppliers.
- Working Gateway suppliers are reported as broken in 4 places (row "Test connection" 5853-5856, "View details" 6138-6144, its connection test 5989-5994, DELIVERY "Supplier health" admin_delivery.dart:255-259). "Sync all vendor sheets", a filled primary button, does nothing for them and says "Synced 0 quotations" (565-590); the empty quote list tells staff to press it (4045-4047).
- Customer contact has 4 paths, 2 unrecorded: automatic on approval, "Email the quotation", "WhatsApp this quote to the customer" (wa.me, no record, 5046-5067), "Quotation PDF" (offered on unapproved quotes too, 4960-4980).
- Customer confirmation, payment and cancellation are hand-set chips with no link to Finance or to suppliers: "Set final rate" publishes a price with no validation or feedback (4056-4100); "Payment received" records no receipt; "Cancelled" tells no supplier and reverses no bill (4172-4181).
- [added on verification, summary of the step 1b correction] Leads from the live website (mavensflytravel.com) never reach this board: its forms write `inquiries` and `bookings`, which the server sends to suppliers directly (functions/request-fanout.js:82), while the desk lists only `hotelRequests`.
- There is no hand-off from procurement to the Booking CRM: nothing on this desk creates a booking, so "Booking Data" (the register) never hears about a procurement sale through this flow (777-780).
- Waits operators sit through with no clock: send result up to 45 s then "do not click again" (3088-3100); Need booking / Payment received / Email up to 2 min; Create sheet up to 3 min; Sync tabs up to 6.5 min, after which a still-running job is reported as "Sync failed" and the supplier is stamped "SYNC FAILING" (6743 vs admin_api.dart:222, 6785-6797). The vendor form's pinned seconds counter (7219-7300) is the one good pattern.
- Three supplier timers (24/72 h chase, per-service fast reminder, reply-by SLA escalating to Backup suppliers) are set in three dialogs and none is visible on a request.
- What is good and must survive: the send dialog's per-vendor result and honest 45-second stop; "Approve this quotation?" stating price, cost, margin and difference from cheapest; caution lines from `compareQuotes`; the booking/issued card with AI-read status; the idempotent voucher button with its "not ready" list; the vendor form's pinned status strip with elapsed seconds; Diagnostics with "Copy report".
- Eight hand-offs should become one click (detail at the end): Approve-and-send with a preview of every message; Customer-confirmed-ask-to-hold; Payment-received-with-receipt; Issued-to-voucher-and-booking; No-vendor-matched with the real reason and a fix link; Cancel-and-release; New-request ending on the delivery result; Create-sheet-saves-the-vendor.
- Mobile: none of the request dialog footer (4056-4197), the quote tile Row (4691-5309), the ticket editor (5420-5443) or the New request form (460px, new_request_dialog.dart:272-273) fits 390px.
- Constraints touched: 24 gateway actions plus POST /admin/voucher; flags `fanoutRetry`, `rowRepair`, `notifyCustomerRetry`, `selectedQuoteId`, `status: CONFIRMED` drive server messages and must keep their shapes; margin/FX and the approve chain and bill must not be recomputed in UI; tool/build/check_glossary.mjs and tool/rules/*.test.mjs pin text in these files.

## Step 1. A request arrives

### 1a. Desk intake: "New request"
- Button: FilledButton "New request" (2287-2311) on the Procurement Desk toolbar. Opens `NewRequestDialog` (lib/features/procurement/new_request_dialog.dart). Starts on the service chip that is selected, or "Air Tickets" when the chip is "All desks" or "Campaigns" (2303-2306; label lib/data/models/procurement.dart:27) (corrected on verification: was "Air tickets").
- Dialog title "New procurement request" (new_request_dialog.dart:271). Fields: "Service" (276-284), "Campaign (optional)" with helper "A campaign lead rides the campaign's own vendor routing, not the plain service panel" (287-301, only when a published campaign exists), "Customer name", "Phone / WhatsApp", "Email" (304-325), "Lead source" Desk / WhatsApp / Phone / Walk-in (327-343), "Lead destination" "Register + vendors" / "Register only" (345-361), then the per-service fields from `intakeFields` (364-394). Footer text: "Customer details stay INTERNAL ..." (397-402). Buttons "Cancel" / "Raise request" ("Saving…" while busy) (407-414).
- What "Raise request" does (127-265): allocates a number with a Firestore transaction `nextRequestNumber` (144-146); adds a `hotelRequests` document with `routing: {'vendors': 'auto'|'none'}`, `status: newRequest`, timeline (159-202); sets `hotelRequestStatus/{number}` (the public tracker mirror) (203-208); then, not awaited, writes the CRM twin through `CustomerActions().submitInquiry` (224-246). The vendor fan-out is not called from the client: the server reacts to the new document (server/triggers.js:365-386).
- Feedback: dialog closes and a snackbar says "<number> raised — it lands on the Central register and fans out to the <service> suppliers now." or, for Register only, "<number> recorded on the Central Leads register — no vendor was contacted." (248-256). A later CRM failure shows "<number> was raised, but did NOT reach Leads & CRM: <error>" (242-244).
- [added on verification] Failure: any error while numbering or saving shows "Could not save: <error>" and re-enables the button (259-264; G07-P8).
- Validation: only "Fill in at least one field first." when every service field is blank (129-132), as a snackbar. Customer name, phone and email are not required and not checked. A date typed in the wrong form gets the inline error "Use the calendar, or type 2026-09-01 — this will not be saved as a date" (78-86) but Save is still allowed.
- Where staff trip:
  - The success line promises "fans out to the ... suppliers now" before anything has been sent. The server may then hold it (pipeline off, service closed, auto fan-out off, missing required fields; functions/request-fanout.js:1622-1637) or match no vendor; the operator learns that only from the "To suppliers" column later. The snackbar never says how many suppliers.
  - "Register + vendors" / "Register only" is the decision that controls whether suppliers are contacted, and it is the sixth control in the form, worded as "Lead destination".
  - The send-preview dialog that exists for re-sends ("This will deliver to N vendors", 3137-3153) is not offered at creation.
  - 460px fixed width (272-273) and two side-by-side Rows (309-325, 327-362) at 390px.

### 1b. Website form
- The comment in the desk's own form says public forms write the same `hotelRequests` shape (new_request_dialog.dart:149-152, 211-217). That describes the old Flutter storefront in this repository. The live website, mavensflytravel.com, is the separate static site (BF-123), and none of its forms writes `hotelRequests`: enquiries, trip plans and attribution leads go to `inquiries` (mavensflyhtml assets/js/mf-enquiry.js:76, mf-plan.js:102, mf-attribution.js:156) and package and visa bookings to `bookings` (mf-booking.js:154, mf-visa.js:128). The server sends all three collections to suppliers (functions/request-fanout.js:82; server/triggers.js:274), but this board lists only `hotelRequests` (hotelRequestsProvider, 62-67). So a lead from the live website reaches suppliers without ever appearing on the Procurement Desk; only desk-typed requests and old-storefront or campaign forms do. (corrected on verification: was "the request simply appears on the board (step 2)". Where suppliers' replies to such a lead end up was not followed here.) The live site's tracker does read this desk's public mirror, `hotelRequestStatus`, through the API (mavensflyhtml assets/js/mf-track.js:7-21), so the tracker claims in steps 5 to 7 hold for desk requests. Public routes are otherwise out of scope.

## Step 2. It appears on the Procurement Desk

- Section "Procurement Desk" (title 2170-2173). Toolbar Wrap (2175-2325): service chips "All desks", each service, "Campaigns" (522-539); "Settings" (super admin only, 2200-2210); "Diagnostics" (procurement.manage, 2218-2223); "Central Leads" (crm.edit, 2238-2243); "Booking Data" (crm.edit, 2251-2256); "Guides" menu "Staff guide (PDF)" / "Supplier guide (PDF)" (2261-2286); FilledButton "New request" (2287-2311); FilledButton "Sync all vendor sheets" (2312-2324). Two filled primary buttons side by side.
- KPI strip (2333-2378): "Today", "Awaiting vendors", "Quotes in", "Available", "Not available", "Under review", "Awaiting customer", "Confirmed", "Cancelled", "Vendors", then "Availability rate", "Typical reply", "Quote range". Thirteen tiles, labels upper-cased at 9px (2759-2761). No tile for anything after approval except "Confirmed".
- Tabs "REQUESTS", "VENDORS", "DELIVERY", "HOTELS" (2380-2390).
- REQUESTS filter chips "Open", "Quoted", "Approved", "Completed", "All" (541-547), a 220px search "Search number, name, hotel…" (2408-2418), and CSV/PDF export icons (2424-2450), all in one Row with a Spacer (2396-2451). The table below has its own search "Request no, customer, phone, city…" (2476-2477): two search boxes.
- Loading: skeleton then "Could not load the desk queue" with retry via `AsyncSection` (2121-2127). Empty: "No requests here yet." (2469, 2490-2492). Cap: "Showing the latest 400 requests — older ones are not on this board or in its search." (2456-2464; stream limit 67).
- Columns (2777-2879): "Request", "Customer", "What was asked for", "To suppliers", "To customer", "Quotes", "Status"; hidden: "Service", "Phone", "City / route", "Check-in".
- "To suppliers" values (lib/features/admin/request_state.dart:55-113): "NO VENDOR MATCHED", "PIPELINE OFF", "HELD", "DELIVERY FAILED", "DELIVERED <n>", "DELIVERED 0", "NOT SENT". Tooltips use "fan-out" ("The fan-out ran and not one configured vendor matched this service." 61-62; "The fan-out has not run for this request yet." 112).
- "To customer" values (request_state.dart:121-158): "—", "EMAIL FAILED" / "WHATSAPP FAILED" / "EMAIL + WHATSAPP FAILED", "EMAILED", "WHATSAPP", "EMAILED + WHATSAPP".
- Row actions (2583-2699): one visible icon "Send to vendors now" only when NO VENDOR MATCHED or HELD (2586-2588, 3514-3556), then a "More actions" menu built from the IconButtons in `_legacyRequestRowActions` (2618-2626): "Retry customer email + WhatsApp" (only when "To customer" is bad, 2639-2663), "Send to vendors" / "Re-send to vendors" (2664-2675), "Internal costing sheet (PDF) — supplier costs & margins. Never send to a customer" (2676-2682), "Communications log — every sheet, WhatsApp and email touch for this request" (2683-2689), "Delete request" (super admin, 2690-2697).
  - The menu keeps only `w is IconButton` (2622). `_repairRowButton` (3481-3509) is a `Builder`, so "Refresh this row in the vendor sheets (no messages sent)" never appears: the only way to correct a wrong cell without re-messaging suppliers is unreachable.
- A click on a row opens the Quick view (2702-2745), which shows "To suppliers" and "To customer" with their explanations; the request dialog opens only from the row's "Open" icon or the Quick view's "Open" button (onOpen 2483-2486; lib/features/admin/widgets/app_table.dart:822-824, 890-901, 1031-1040) (corrected on verification: was "Clicking a row opens the request dialog"). Reaching the working surface therefore takes two clicks.

## Step 3. Sent to vendors (sheets and WhatsApp)

The server sends automatically on creation. After that there are three manual ways to "send", and they behave differently.

### 3a. "Send to vendors" / "Re-send to vendors" (row menu and request dialog) — dialog
- `showResendDialog` (2959-2983) works out who will receive it in the browser (2969-2977). Also reached from the request dialog's "Send to vendors" (4019-4023).
- Title "Send <number> to vendors" or "Re-send <number> to vendors?" (3121-3123). Body "This will deliver to N vendors:" and the list (3137-3153); if none: "No enabled vendor covers "<service>". Add one under Vendor pipeline, or tick the service on an existing vendor, then send." (3131-3135). Re-send explains the in-place refresh (3156-3161).
- "Send" / "Re-send" (3280-3284) runs `_send` (3043-3065): reads the ledger `requestFanout/hotelRequests_<id>` once (up to 10 s), then writes `hotelRequests/<id>.fanoutRetry = true`. The server re-runs the fan-out with the manual flag (server/triggers.js:338-366).
- Feedback inline, streamed from the ledger: "Delivering…" spinner (3102-3115), per-vendor "<name>: delivered" or the sheet error (3239-3260), "HELD — not sent: <reason> (<missing>). Nothing reached any vendor." (3206-3221), "FAILED: the request has no requirement details to send — fill the request fields first." (3232-3236). After 45 s: "No result after 45s. The send WAS queued — do not click again, a second click is a second fan-out. Check Recent distributions, or Diagnostics ..." (3088-3100).
- Where staff trip:
  - The result lists the SHEET result per vendor only (`v['sheet']`, 3244-3255). Whether each supplier got the WhatsApp is not shown here; it is only in the Communications log (3399-3421).
  - The "Send" button is not disabled during the up-to-10-second ledger read before the write (3049-3056): a second press in that window writes a second `fanoutRetry`. The write itself has no try/catch (3055-3056): a refused write leaves the dialog unchanged with no message.
  - After 45 s the text points to "Recent distributions": a heading inside the DELIVERY tab (lib/features/admin/admin_delivery.dart:199), behind this modal dialog, with no link. Its rows are not clickable and not filtered to this request (admin_delivery.dart:208-213, latest 50 of 200).
  - The preview checks only Active, "Include in auto fan-out" and service (2969-2977) (corrected on verification: was "by service only"). The server's real choice (functions/request-fanout.js:1051-1075, 1733-1744) also caps at "Max vendors per request" (default 5, or the campaign's own cap, 1722-1725), holds Backup-tier suppliers in reserve, orders by tier and priority, and for a campaign request uses the campaign's own vendors, the service panel when the campaign is set to "existing service vendors", or nobody (corrected on verification: was "the campaign's own vendors or nobody"; 1736-1741). "This will deliver to N vendors" can name suppliers who get nothing, and for a campaign the wrong panel.
  - [added on verification] When the browser preview finds nobody, "Send" is disabled with the tooltip "No eligible vendor for <service> — configure one in Vendor pipeline first" (3271-3284). That includes a campaign request whose campaign names its own suppliers (the server would use them, request-fanout.js:1736-1737) but whose suppliers do not carry the request's service. The only other way to send is the row icon, which appears only for NO VENDOR MATCHED or HELD (2586-2588).
  - The re-send text (3156-3161) speaks only of sheet rows. A re-send also WhatsApps every chosen supplier again (the code's own comment, 3476-3480).
  - On a "Register only" request the server records the outcome without touching the ledger (`writeOutcome(..., { ledger: false })`, request-fanout.js:1614-1620). The dialog, which waits for the ledger to change, can only reach the 45-second "No result" message.

### 3b. "Send to vendors now" (visible row icon, only when NO VENDOR MATCHED or HELD)
- Same write `fanoutRetry: true` (3526-3530) but no preview and no result. Snackbar "Sending — the server fans this out now. Sheets already holding the row are updated in place, never duplicated." (3532-3535) or "NOT sent — the database did not respond within 10 seconds. Nothing was queued. Check Diagnostics, then try again." (3539-3544).
- The operator then has to watch the "To suppliers" column. No busy state on the icon; it can be pressed repeatedly.

### 3c. "Copy for vendor sheets" (request dialog)
- Copies a tab-separated row (`vendorCopyText`, lib/features/procurement/vendor_copy.dart) and says "Request row copied — paste into vendor sheets." (4024-4038). A manual "send" recorded nowhere: no ledger, no column change.

### 3d. "Sync all vendor sheets" (toolbar)
- `_syncAll` (565-590) reads only suppliers that still use the old public-CSV link (enabled, sheetId and a legacy endpoint, 570-573). Gateway sheets are skipped; the server pull brings their quotes (294-307). Writes `hotelQuotes/<vendor>_<number>` and moves the request to "Quotations received" (385-395).
- Feedback: "Synced N quotations from all vendor sheets." or "Synced N. Issues: ..." (585-589). With suppliers on the Gateway it says "Synced 0 quotations" while quotes arrive anyway: a filled primary button that does nothing for them.

### 3e. Communications log (row menu)
- "Communications — <number>" (3296-3469). Sections "GOOGLE SHEET DELIVERY", "VENDOR WHATSAPP", "QUOTATIONS RECEIVED", "CUSTOMER DELIVERY". Loaded once (FutureBuilder 3305-3316): it does not update while open; no error branch (only `!snap.hasData`, 3318-3320), so a failed read spins forever.
- Vendor WhatsApp lines: "Queued (quiet hours) until <time>", "Sent (approved template)", "Skipped: <reason>", "Failed" (3403-3414), and per message "<kind> › vendor <vendorId> — delivered / queued / failed" (3415-3421): the supplier is named by database id, not name. Revisions and reminders appear only here.
- [added on verification] A message counts as "queued" only when it carries `sendAfter`; anything else not yet sent reads "— failed" (3419). A re-quote written by "Revise" has `sent: false` and no `sendAfter` (4645-4652), so until the server sends it the log says "revision › vendor <id> — failed".
- Empty WhatsApp: "No vendor WhatsApp recorded" / "Quiet hours queueing or notifications off." (3400-3402): two different causes, one line.

## Step 4. Vendor quotes come back

- Suppliers type into their own Google Sheet; the server pull imports every `pullMinutes` ("pull every 5 min" in Diagnostics, 1190-1191) into `hotelQuotes` and moves the request to "Quotations received" (functions/vendor-pull.js `advanceRequest`, 1385-1389).
- What the operator sees: the "Quotes" count column (2832-2839), KPI tiles "Quotes in", "Available", "Not available" (2342-2344), and the status changing. No "new quote" marker, no unread state, no sort by "last quote arrived".
- Inside the request: header "<number> — <customer>" plus status pill (3931-3940), summary line (3969-3977), "Complete submission & documents" (3983-3988), "Quotations (N)" with sort "Lowest price" / "Vendor" / "Response time" (4002-4018), "Send to vendors" (4019-4023), "Copy for vendor sheets" (4024-4038).
- Empty: "No quotations yet. Sync vendor sheets or copy the request into them." (4045-4047). Both suggestions are wrong for a Gateway supplier (3c, 3d). When it was sent, to whom, and whether WhatsApp went are in another dialog.
- Quote tile (4670-5311): supplier name, "BEST VALUE" (4714) or "CHEAPEST" (4736) badge, a tick when approved; "Available / NOT available · room · meal · valid <date> · notes · synced <time>" (4751-4757); the reason and red cautions from `compareQuotes` (4762-4780; wording lib/features/procurement/quote_comparison.dart:219-262); attachment "Attachment (filed in Drive)" / "Supplier attachment" + "not filed yet" (4806-4845) with "Remove this media from the quote" › "Remove media?" "Keep" / "Remove" (4850-4890); "Supplier pasted the screenshot FLOATING over the sheet — unreadable. ... then sync again." (4797-4801; "sync again" does nothing for Gateway suppliers); extraction badge "AI EXTRACTED" / "REVIEWED" / "NEEDS REVIEW" / "EXTRACT FAILED" / "AI OFF" / "MEDIA REMOVED" / "PROCESSING" (5340-5348) with "Ticket details" (4911-4918).
- Right side: customer price in large type, "cost Rs X · margin Rs Y" small, "+Rs N for the customer" when dearer than the cheapest (4934-4951).
- "Ticket details — <number>" (5367-5495): 19 fields in two-column Rows (5420-5443), "Re-run extraction", "Cancel", "Save (mark reviewed)". Save writes `ticket` and `extractStatus: reviewed` (5484-5487) with no try/catch, no message, and no check of the formats its labels ask for ("Depart date (YYYY-MM-DD)", "Depart time (HH:MM)").

## Step 5. The desk compares and approves one (margin, FX)

### 5a. Compare
- Sort defaults to "Lowest price" with available first (3893-3906). `compareQuotes` prices each quote with the margin policy (`marginPolicyProvider`, 141-183, folding `settings/margins` and `settings/serviceRegistry`) and FX (`procurementFxProvider`, 131-139, `settings/currencyRates`).
- Per pending quote: "Revise", "Reject" (red), "Approve" (filled, disabled when "NOT available") (5074-5308); otherwise "Reopen".

### 5b. "Revise" (re-quote) and "Reject"
- Titles "Ask <vendor> to re-quote" / "Reject this quote" / "Reopen this quote" (4575-4579). Note "What should they change?" with helper "The supplier will read this, word for word, on WhatsApp." or "Why (internal)" / "Kept on the record. Not sent anywhere." (4587-4599). The field is pre-filled with the quote's previous note `q.reviewNote` (4571): after a Reject with an internal reason, a later "Revise" opens with that reason typed in, and it goes to the supplier word for word.
- Buttons "Send request" / "Reject" / "Reopen" (4622-4626). Writes the quote status and note (4634-4639); Revise also adds a `vendorMessages` document `kind: revision, sent: false` (4645-4652) that the server sends on WhatsApp.
- Feedback: "Revision requested — <vendor> will be messaged." or "<vendor>: rejected." (4663-4666). "Will be messaged" is a promise; delivery shows only in the Communications log by vendor id. No try/catch around the writes (4634-4661).
- After Revise the tile shows the red caution "Waiting on a revised quote — <note> (asked by <staff>)" (quote_comparison.dart:223-226) and only "Reopen" (5086-5093). There is no time on it, and no reminder chases a revision.
- A rejected quote shows "Rejected — <note> (by <staff>)" (quote_comparison.dart:220-222). "This rate has expired" (252) is a caution only: an expired quote can still be approved.

### 5c. "Approve"
- Guard: a quote whose rupee cost is unknown is refused: "Cannot approve — <reason>" (5121-5129).
- Confirmation "Approve this quotation?" (4485-4560): "<vendor> — Rs X to the customer", "Supplier cost Rs C · your margin Rs M (<rule source>)", "This is Rs N more than the cheapest quote on this request." in red or "This is the cheapest quote on this request.", cautions, "Every other supplier on this request will be marked rejected, and a bill will be posted to the ledger." and "Rs X will show on the customer's tracker. The supplier's cost and your margin stay internal." Buttons "Cancel" / "Approve".
- What Approve does (5138-5300): snackbar "Approving…" (30 s); one batch sets this quote `approved` and the others `rejected` (5157-5172); `vendors/<id>.acceptedCount` +1 (5180-5185); `advanceHotelRequest` to "Rate selected" with `selectedQuoteId` and `tentativeRatePkr` on the tracker (5189-5198; function 241-284); cost and margin to `hotelRequests/<id>/private/costing` (5212-5222); `sellingPkr` (5223-5228); a vendor bill via `autoPost` (bill, debit cost-of-sales for the department, credit Accounts Payable, party = vendor) (5240-5281).
- What the server then does on its own because `selectedQuoteId` changed (server/triggers.js:500-605): writes selected/lost into every asked supplier's sheet row (`announceQuoteSelection`, functions/quote-outcome.js:107-192; the guard comment at server/triggers.js:508-516 describes it re-WhatsApping suppliers on restarts), emails the customer, and WhatsApps the customer (server/triggers.js:575-596). With "WhatsApp the customer if the quotation email goes unread" on (default on), the WhatsApp waits "Wait before the WhatsApp (minutes)" (default 15) and is cancelled if the customer opens the email or its PDF link (vendor_pipeline_dialogs.dart:676-698; functions/quote-view.js:45); a customer with no email gets it at once (corrected on verification: was "possibly 15 minutes later if email tracking is armed", which left out that the WhatsApp may never go).
- Feedback: "<vendor> approved — selling Rs X published to the customer tracker, vendor bill posted." (5283-5288). Errors: "Approving needs the procurement.manage permission — nothing was changed." or "Approve failed midway: <error> — check the quote status before retrying." (5291-5299).
- Where staff trip:
  - The confirmation and the success line do not say the customer is emailed and WhatsApped or that every other supplier is told they lost. This is the biggest "I did not know that went out" moment in the flow.
  - No busy state. Until the batch lands the quote reads pending and "Approve" is live (5094-5095): a second press runs the chain again, adds a second timeline entry and raises the supplier's acceptance count a second time (5180-5185). The bill is looked up by voucher type and request number and normally re-synced, not doubled (lib/features/admin/admin_providers.dart:1117-1118, 1153-1199); because that lookup is a read followed by a separate add, two presses close together could still both add one. (corrected on verification: was "posts a second vendor bill (5270)")
  - [added on verification] The success line always ends "vendor bill posted." The result `autoPost` returns (posted, re-synced, unchanged, nothing to post, blocked by a voided voucher; admin_providers.dart:469-488) is not read, and three writes after the batch end in `.catchError((_) {})` (acceptance count 5180-5185, private costing 5212-5222, selling price 5223-5228), so they can fail behind a success message (BF-10, BF-12).
  - [added on verification] See the summary: for staff outside Accounts the ledger refuses the bill and the message says "nothing was changed" after most of the chain has landed (firestore.rules:641-647, 736-744; 5291-5297).
  - [added on verification] With no comparison result for the quote, the selling price is the supplier's cost with no margin (`applyMargin(costPkr, const MarginRule())`, 5148; BF-13).
  - "Approve failed midway ... check the quote status before retrying" leaves a half-done chain (approved but no bill, or the reverse) to the operator with no tool to see which part landed.
  - What each supplier was told (`vendorOutcome`, quote-outcome.js:153-161) is written to the request; no console screen reads it.
  - "Reopen" a rejected quote, then "Approve" it: the one existing bill for the request number is rewritten to the new supplier's amount, party and description, and re-dated to now (admin_providers.dart:1153-1199), even if Accounts has already paid it; a bill Accounts voided is left alone and the new approval posts nothing, still under "vendor bill posted". The first supplier's acceptance count stays raised (BF-11) (corrected on verification: was "a second bill is posted and the first is not reversed in this code").

### 5d. Automatic approval ("auto-send")
- Per service: "AUTO-SEND first quotation to client" in Vendor notification pipelines (lib/features/admin/vendor_pipeline_dialogs.dart:996-1003). The server approves the first usable quote, writes cost/margin, `selectedQuoteId`, `RATE_SELECTED`, `sellingPkr`, `autoQuoteSentAt` and the tracker's tentative rate (functions/vendor-pull.js:1338-1380); the same listener emails and WhatsApps the customer.
- With no margin it stamps `autoQuoteSkipped: "auto-send held — no margin configured for this service. ..."` "where the desk can see and fix it" (vendor-pull.js:1344-1349); the toggle's help says "Held visibly if no margin is configured." No console code reads `autoQuoteSkipped` or `autoQuoteSentAt`: an auto-sent quote looks like a manual approval and a held one shows nothing.
- The auto-send block posts no ledger entry; only the desk's Approve does (5270-5281). (Business flag BF-15.)
- [added on verification] Auto-send marks only the chosen quote approved (`quoteRef.set({ status: "approved" })`, vendor-pull.js:1354-1355); unlike the desk's Approve (5157-5172) it rejects no other quote and writes no timeline entry, so every other quote stays pending with "Approve" live, and approving one of them moves the selection and re-announces won/lost to the suppliers.

### 5e. Margins and currency (owner only)
- "Settings" (super admin, 2200-2210) › "Procurement settings" › "Margins" › "Margins & currency" (1724-2111): "HOUSE DEFAULT", "Percent added to the supplier cost" / "Rupees added to the supplier cost", "Round up to the nearest (optional)", "PER SERVICE (overrides the default)", "PER SUPPLIER (negotiated deals — beat everything)", "Add a supplier deal…", "CURRENCY › PKR (foreign supplier quotes)" with "1 SAR", "1 USD", "1 AED", "Add currency" / "Add". "Save" writes `settings/margins` and `settings/currencyRates` (2068-2101): "Margins and rates saved."
- Confirmed on this read (already G05-P60, P4, P5): the form seeds from `ref.read(marginPolicyProvider).value ?? const MarginPolicy()` (1725-1726), which can be empty, and Save then writes zeros; unreadable numbers save as 0 (1846, 2069); a blank currency box is deleted (2091-2100). Each silently changes every later customer price.
- A second margin lives in Services registry "Margin %" (vendor_pipeline_dialogs.dart:136-146). It is used only for a service that has no rule of its own in Margins & currency; an explicit rule there wins (lib/data/models/margin.dart:205-216; BF-21). Two dialogs, one price. (corrected on verification: was "the two combine (comment 148-152)"; lines 148-152 are the "Reply-by SLA (h)" field, and the two margins do not add up.)

## Step 6. The customer is quoted (email / WhatsApp / tracker)

- Automatic on approval (5c/5d): email + WhatsApp; result in "To customer".
- "Email the quotation to <customer address>" icon on the approved quote (4981-5045): disabled with tooltip "No customer email on this request" or "Sending mail from the company account needs the Procurement · Manage permission" (4983-4988). Action `emailQuote` (5005-5008). Result dialog "Quotation emailed" / "Sent to <customer address> from the company Google account." or "Email not sent" (5010-5042). No busy state during a wait of up to 2 minutes (admin_api.dart:35-44, 75-76): a second press emails the customer again. Nothing says approval already emailed them.
- "WhatsApp this quote to the customer" icon (5046-5067): opens wa.me with `quotationWhatsAppMessage`; offered on every priced quote, approved or not. Leaves no record: "To customer" and the Communications log never show it.
- "Quotation PDF (customer price only)" icon (4960-4980): offered on every priced quote, so a customer document can be made for a supplier not chosen.
- Tracker: approval writes `tentativeRatePkr` (5195-5197); "Set final rate" writes `confirmedRatePkr` (step 7).
- Retry: "Retry customer email + WhatsApp" in the row menu when "To customer" is bad (2639-2663): writes `notifyCustomerRetry: true`, "Queued — the server retries both channels now." Result only as the column changing.
- The customer-email switch itself ("Email the customer when a rate is approved", vendor_pipeline_dialogs.dart:663-675) is in Vendor pipeline; when it is off, Approve still says nothing, and "To customer" shows "—".

## Step 7. The customer confirms

- There is no event for "the customer said yes". The operator records it by hand in the request dialog footer.
- "Set final rate" (4056-4100): "Final confirmed rate (PKR)", hint "e.g. 185000", "Cancel" / "Confirm rate" (4060-4083). Strips every non-digit (4078-4079), so "185000.50" becomes 18,500,050. `advanceHotelRequest(..., rateSelected, confirmedRatePkr: rate)` (4084-4092) also writes `sellingPkr` (256-261) and the tracker's `confirmedRatePkr`; the comment says this "unlocks Book Now on the customer's tracker" (4085-4086). No success or error message (already G05-P6).
- [added on verification] "Set final rate" always moves the request to "Rate selected", whatever its status, so pressing it on a "Confirmed" or "Payment pending" request moves it back (4087-4088; BF-83).
- "Move to:" chips (4142-4196): "Under review", "Rate selected", "Awaiting your confirmation", "Payment pending", "Confirmed", "Completed", "Cancelled" (lib/data/models/procurement.dart:89-102). "Awaiting your confirmation" is customer wording shown to staff. Each writes the status with feedback "<number> › <label>" (4184-4192).
- "Confirmed": the server then tells the winning supplier the customer confirmed, by setting their sheet row to "QUOTATION WON — CONFIRMED" (server/triggers.js:535-549; functions/quote-outcome.js:195-230; functions/vendor-status.js:146-157). It does so only when the server recorded a winner at approval (`vendorOutcome.selectedVendor`, server/triggers.js:543-545). The chip does not say it changes a supplier's sheet; `vendorWon` is shown nowhere. (corrected on verification: was "The chip does not say it messages a supplier"; no WhatsApp is sent on this path.)
- "Cancelled" confirms: "Cancel <number>?" / "The customer's tracker will immediately show CANCELLED. This does not notify vendors — release any held space separately." / "Cancel request" (4172-4181). No "tell the vendor to release" action exists.
- Every chip is always offered, so a request can be moved backwards (e.g. "Completed" to "Under review").

## Step 8. "Need booking" (ask the selected vendor to hold)

- OutlinedButton "Need booking" (4108-4118), disabled until a quote is approved and for staff without procurement.manage; no tooltip says why.
- Dialog "Ask the vendor to book" (4402-4446): "The selected supplier for <number> will be asked to create the reservation and send back the booking reference. Their sheet row moves to NEED BOOKING and they get a WhatsApp. Nothing is issued or charged." "Extra instruction (optional)", hint "e.g. hold until Friday 6pm, twin sharing". "Cancel" / "Send booking request". The supplier is not named.
- Action `needBooking` (4454-4458). Server (server/app.js:1924-1975 › functions/quote-outcome.js:237-358) updates the supplier's sheet row, sends the WhatsApp, and stamps `needBooking` on the request (quote-outcome.js:355-356).
- Feedback: "Asking the vendor to book…" for 20 s (4448-4452); then "<vendor> asked to book — sheet updated and WhatsApp sent." or "<vendor>: sheet updated, but WhatsApp did NOT go out (<why>) — call them." (4463-4471) or "Booking request failed: <error>" (4474-4477).
- Where staff trip:
  - Up to 2 minutes of waiting (admin_api.dart:44, 75-76); the snackbar vanishes at 20 s and the button stays live. A second press sends a second WhatsApp.
  - Sheet failed but WhatsApp sent is reported as a failed job ("sheet not updated: ...", server/app.js:1958-1964), shown as "Booking request failed". The supplier was messaged; pressing again messages them twice.
  - Afterwards nothing on the request changes: no status move (neither side sets one), and the `needBooking` stamp is read by no console code. A colleague cannot tell the supplier was asked, when, or with what note.
  - [added on verification] The button is enabled by the desk's `selectedQuoteId` (4109-4112), but the server picks the supplier from `vendorOutcome.selectedVendor`, which only the server's won/lost announcement writes (functions/quote-outcome.js:244-252, 158-172). That announcement records nothing when no supplier was asked through the fan-out ("no vendors were asked", 112-113), for example a request quoted through "Copy for vendor sheets". There the job fails with "Booking request failed: no selected vendor recorded — approve a quotation first" (server/app.js:1954-1957) on a request whose approved quote is on screen. The same applies to "Payment received".
  - [added on verification] A guard worth keeping: an extra instruction that contains the customer's contact details is refused, "the extra instruction carries … — suppliers must never receive those. Reword it and send again." (quote-outcome.js:261-266), shown as "Booking request failed: …".

## Step 9. The vendor holds

- The supplier fills a booking reference and document in their sheet; the pull files `vendorBooking` on the request (lib/data/models/hotel_procurement.dart:208-212).
- The request dialog shows a card above the quotes (`_bookingCard`, 4214-4308): "Booking filed by <vendor> · Ref <ref>", "Copy booking reference" (no confirmation, 4251-4256), "Open document" (4257-4263), the AI summary, and when not fully read "Read partially — check the document before issuing (missing: ...)", "Not read — no AI key configured (Admin › Email & AI Setup)", "Could not be read automatically — open it above" (4287-4305).
- The board shows nothing: no column, pill or KPI says "held". Each request must be opened.

## Step 10. "Payment received" (tell the vendor to issue)

- OutlinedButton "Payment received" (4124-4140), same enablement as Need booking.
- Dialog "Tell the vendor to issue" (4405-4423): "The selected supplier for <number> will be told payment has been received and asked to ISSUE now. ... Only do this once the money is in." Hint "e.g. issue on the 15th sector only". "Cancel" / "Confirm payment & issue". The supplier is not named, although the code comment says it is "confirmed with the vendor named" (4121-4123).
- Action `paymentReceived` (4455). The server does not check that a booking was filed (quote-outcome.js:378-382).
- Same feedback and traps as step 8 ("Telling the vendor to issue…", "<vendor> told to issue — sheet updated and WhatsApp sent.", "Issue request failed: ..."): two-minute window, double send, "failed" when only the sheet failed. Here the duplicate message is the one that tells a supplier to spend money.
- Nothing is recorded in Finance: no receipt, no customer payment, no status move to "Payment pending" or "Confirmed". "Only do this once the money is in" is the only link between the money and the instruction.

## Step 11. The vendor issues

- The pull files `issuedDocument` (hotel_procurement.dart:214-219). The card switches to "ISSUED by <vendor> · Ref <ref>" with a verified icon (4239-4248) and shows the voucher row (4279-4283).
- The board shows nothing.

## Step 12. The issued document is read

- Server AI extraction writes `extracted`, `extractStatus`, `extractMissing` (read at 4225-4227); summary via `summariseBookingDocument` (lib/data/booking_document.dart). Status lines as in step 9. There is no re-run and no edit for a booking document (the ticket editor is for quotes), so "Read partially" can only be checked by eye.

## Step 13. Voucher

- Voucher row (4315-4353): "No customer voucher issued yet" / "Voucher <number>", "Issue voucher" / "Open voucher", spinner while busy (4331-4334). Only on an ISSUED document (4279), and only for vouchers.issue or procurement.manage unless already issued (4341-4343).
- `issueVoucher(r.id)` › POST /admin/voucher/<requestId> (lib/data/admin_api.dart:127-128), idempotent. `issueAndOpenVoucher` (lib/features/admin/voucher_action.dart:30-73) opens the link and shows "Voucher <number> for <request>"; a 409 opens "<request> is not ready for a voucher" with the blockers (43-69); anything else is a raw snackbar `'$e'` (70-72).

## Step 14. Booking register

- "Booking Data" (crm.edit, 2251-2256) opens "Confirmed Booking Data" (781-931): "Create the booking sheet", "Connect existing sheet" / "Connect a different sheet", "Open sheet", "Repair & repaint", "Pause" / "Resume" (855-904), and the failures list (910; widget 8088-8129).
- The register is fed from the Booking CRM's `confirmedBookings` records: "Bookings reach the sheet from the server the moment they change" (777-780; the server listens on `confirmedBookings`, server/triggers.js:145). (corrected on verification: was "fed from `bookings`"; lib/data/models/booking_crm.dart:8-17 describes `bookings` as a public intake form, a lead, and `confirmedBookings` as the booking record.) No code on this desk turns a confirmed request into a booking (outside the desk and the campaign panel, no console file reads `hotelRequests`). The procurement-to-booking hand-off does not exist here.
- [added on verification] The Booking CRM is ready for that hand-off: a confirmed booking carries `requestRef` and the booking store refuses a second booking for the same request (lib/features/admin/booking_repo.dart:72-79, 91), but no desk button fills it.
- Feedback for create/connect/repair is a snackbar from `_centralAction` (1000-1027), shown behind the dialog's barrier (the same defect described at 709-723); "Pause"/"Resume" write settings with no message (897-901).
- The failures list reads once (8136-8145); if that read fails it shows "No sync failures recorded." (8098-8107): a failed check looks like a clean one.

## Side paths

### Reminders (suppliers who do not reply)
- Three timers in three places, none visible on a request:
  - "Chase suppliers who do not reply" and "Remind after (hours)" "e.g. 24, 72" in Vendor pipeline (vendor_pipeline_dialogs.dart:700-718), saved to `settings/procurement` (818-825); the server queues them in `vendorMessages` (functions/reminders.js:8, 165-168).
  - Per-service "Fast reminder" with "Reminder delay" 5/10/15/30/60 minutes or "Custom (minutes)" in Vendor notification pipelines (vendor_pipeline_dialogs.dart:993-995, 1022-1064); the server stamps `fastRemindedAt` (functions/fast-reminder.js:130, 190).
  - Per-service "Reply-by SLA (h)" in Services registry (vendor_pipeline_dialogs.dart:148-157); when it passes with no quote the server sends to Backup-tier suppliers once and stamps `fanout.escalated` (functions/request-fanout.js:2106-2178). The vendor form explains Tier as "Backup is only reached when the reply-by time passes with no quote" (7529-7533).
- The desk reads neither `fastRemindedAt` nor `fanout.escalated`. A sent reminder appears only as "<kind> › vendor <vendorId> — delivered" in the Communications log (3415-3421). On a quiet request nobody can tell whether a reminder went, when the next goes, or whether backups were asked.
- The Vendor pipeline intro says quotes "are read back every 15 minutes" (vendor_pipeline_dialogs.dart:359-363) while "Pull frequency" defaults to "Every 5 min" (331-334, 456).

### Re-quote
- "Revise" on one quote (5b), or "Re-send to vendors" for all (3a), which re-messages every chosen supplier without saying so.

### Cancel
- "Move to:" › "Cancelled" (4172-4181). Tells the customer's tracker, no supplier. The supplier-sheet status "REQUEST CANCELLED" exists (procurement_settings.dart:105), but nothing in the console sends it. Cancel does not reverse the bill Approve posted (no ledger call on this path). (Business flag BF-16.)
- [added on verification] A ready-made supplier WhatsApp template "Request cancelled" exists (lib/features/admin/admin_wa_vendor_templates.dart:43; functions/wa-content-api.js:146), but a search of functions/ and server/ finds nothing that sends it.

### No vendor matched
- "NO VENDOR MATCHED", tooltip "The fan-out ran and not one configured vendor matched this service. Add or tick a vendor, then send." (request_state.dart:56-63), plus the visible "Send to vendors now" icon (2586-2588).
- For a campaign request the server records the real reason ("campaign <id>: vendor routing not configured", "... no active vendor selected") in `fanout.campaignRouting` (functions/request-fanout.js:1750-1767). The desk does not read it, so it points the operator at vendors when the fix is on the campaign page in Marketing Pages. Pressing "Send to vendors now" re-runs the same choice and lands in the same state, after "Sending — the server fans this out now." (3532-3535).

### "Register only" requests and imports
- "Register only" requests are recorded as done with 0 delivered (request-fanout.js:1614-1620). (corrected on verification: was "'Register only' requests and Excel imports"; the Excel import's `skipped: 'excel import'` stamp is written on CRM leads in `inquiries`, lib/features/admin/admin_providers.dart:840-849, which this board does not list.) The column reads "DELIVERED 0" with "The fan-out ran and delivered to nobody." (request_state.dart:105-110): a warning for something chosen on purpose. The `skipped` reason is not read.

### Campaign routing
- Set on the campaign editor in Marketing Pages (`CampaignRoutingPanel`, used at lib/features/admin/admin_marketing.dart:1149), not on the desk. Banner "Vendor routing is not configured. Requests will be stored in the system but will NOT be sent to vendors." or "Routing configured — <mode>, N vendor(s)." (lib/features/admin/campaign_routing_panel.dart:379-408). Fields: "Campaign type" ("It does NOT choose vendors."), "Department that works these leads", "Assign to", "Notify the team when a lead arrives", "Vendor routing" with four modes (365-377), vendor checklist, "Max vendors per request", "Reply deadline (hours)", "Deliver rows to the Google Sheet", "Notify vendors on WhatsApp" (113-316). "Create campaign sheet" uses `createVendorSheet` (79-83) and ends "Remember to press Save draft." (90-91): the sheet exists in Drive before the campaign records it.
- On the desk: the "Campaigns" chip (2142-2143) and the optional campaign in "New request". The send preview ignores campaign routing (3a). `campaignRequestsStream` (campaign_routing_panel.dart:507-516) has no caller.

## Vendor management

### Where it lives
- VENDORS tab (5596-5812): "Each vendor works in their own Google Sheet — one shared layout for every service; suppliers fill the tinted answer columns for the services they quote." (5636-5638), "Excel" / "PDF", "Add vendor" (procurement.vendors, 5672-5681). Empty: "No vendors yet — add your first supplier." (5687). Banner "<n> supplier(s) still in the old list" / "Move them across" when old records exist (5505-5593).
- Row: initial, name, "SYNC FAILING" pill (5712-5721), "<n> quotes · <p>% accepted · pull <time> · tabs <time>" with " · started <action> HH:mm, no result recorded" and " · token not updated in sheet" (5723-5738), expandable "error: ..." (7784-7840). Icons "Test connection", "Sync this sheet now", "View details", "Edit", "Delete vendor" (5748-5805).

### Gateway suppliers are reported as broken in four places
A Gateway supplier has a `sheetId` and no legacy `/exec` endpoint (that is how `syncVendorSheet` recognises one, 305). Four screens still judge by the legacy endpoint:
1. Row "Test connection" (5850-5906): "No endpoint URL saved for this vendor." (5853-5856).
2. Row "Sync this sheet now" (5760-5777): "Synced 0 quotations from <name>." (Gateway sheets skipped, 305-307).
3. "View details" (6063-6273): "Sheet endpoint" "NOT CONFIGURED — new requests will not reach them" in red (6138-6144); its "Test connection" (`_diagnoseVendor`): "Outbound: no sheet endpoint. New requests will NOT reach this vendor. Deploy tool/sheets/mavensfly-sheet-endpoint.gs on their sheet and paste the /exec URL into Edit." (5989-5994).
4. DELIVERY "Supplier health": "No sheet endpoint set — requests reach them by WhatsApp only, and no quote can come back" (admin_delivery.dart:255-259).
Diagnostics "Vendor mapping" counts the same suppliers correctly (sheetId or endpoint, 1257-1274), so two screens disagree about one supplier. The truthful checks ("Test now", "Verify layout") are inside the Edit form.

### Add / Edit vendor form (6275-7768)
- Title "Add vendor" / "Edit vendor — <name>" (7307-7309). Pinned status strip (7219-7300). In order: "Supplies which services?" chips with "Leave all unticked and this vendor hears about every request. ..." (7327-7364), "Vendor name", "Contact person / email", "WhatsApp / phone", "Email (contracts, rate cards)", "Owned by", "Priority", "Their Drive folder (optional)", "Google Sheet URL (their quote sheet)", "Sheet endpoint URL (…/exec)" with a helper naming a code file "Setup: tool/sheets/mavensfly-sheet-endpoint.gs" (7440-7443), "WhatsApp on every new request", verification "Send code" / "Enter code" / "Mark verified" / "Clear" (7456-7506), "Tell us when this vendor quotes", "Tier", boxed "Include in auto fan-out" and "Active vendor" (confirmed when turned off, 7552-7592), then "Sheet Gateway": "Vendor Sheet ID" and the action buttons (7599-7717), then "Last verified by the server: ..." (7722-7754). "Cancel" / "Save".
- [added on verification] Two helper lines on this form say the opposite of what the server does. "Leave all unticked and this vendor hears about every request" (7356-7359): Save writes an empty `services` list (6479), and both the server and the send preview treat an empty list as "matches nothing" (request-fanout.js:1060; 2971 here), so that supplier receives no request at all (BF-133; G06-P79). "Priority", helper "Higher first. Blank = unranked" (7404-7405): the server sorts the lowest number first and saves blank as 0 (request-fanout.js:1070-1071; 6486) (BF-134; G06-P80).
- About 20 inputs and up to 10 action buttons in one 460px dialog (7311). The Gateway section, which a new supplier actually needs, is last, below the legacy endpoint field.
- Save hard-stops bad URLs or a token pasted as Sheet ID with a snackbar (6461-6468) and ignores a double press (6512-6513); the button itself never shows busy (7764).

### Create sheet
- "Create sheet" (7646-7651), shown only while there is no Sheet ID. Needs name, a vendor email and a ticked service: "Name, a vendor email, and at least one ticked service are needed first — the invite goes to that email." (7025-7032).
- `createVendorSheet` (7036-7041, up to 3 min, admin_api.dart:224), then saves `sheetId` on the vendor (existing vendors only, 7069-7088), then `reshareVendorSheet` sends the Editor invite (7093-7102).
- Strip while running: "Creating the sheet on this vendor — running, <n>s elapsed. Apps Script can take up to two minutes. Do not press again ..." (7261-7266). Result: "Sheet created." / "Adopted the existing sheet ...", "ID <id> — saved on the vendor record.", "Shared with <supplier address> as Editor." or "NOT shared: ... press "Re-share" ...", and an orphan warning (7104-7125).
- Trap: on a new vendor the id only goes into the form (7061-7062) until "Save", yet the strip says "saved on the vendor record" (7114) and the invite has gone. "Cancel" then leaves a shared sheet no record points at, which Diagnostics later lists as an orphan (1444-1455).

### Sync tabs / Repair formatting / Plan migration (dry run)
- "Sync tabs" (7653-7657) and "Repair formatting" (7673-7677) call `syncVendorTabs` (6732-6800); "Plan migration (dry run)" calls `planMigration` (6625-6683) and prints "DRY RUN — nothing was changed." with each tab's operations. Results "Synced <n> tabs." / "Synced <n>, FAILED <m>: ..." / "Layout matches the registry on every tab." / "Layout problems remain: ..." (6752-6765), stamped on the vendor (`lastLayoutCheck`, `syncHealthy`, `lastTabSyncAt`, 6824-6842).
- Trap: the screen waits 7 minutes (6743) but `adminGateway` gives up first, after 30 s + 6 min (admin_api.dart:44, 222), with "Still running — the Gateway is taking longer than usual. It has NOT failed ..." as an ordinary error. That falls into the generic catch (6785-6797): the strip reads "Sync failed: Still running ... It has NOT failed" and the vendor is stamped `syncHealthy: false`, so the list shows "SYNC FAILING". The written-for-this message "STILL RUNNING after seven minutes ... Do NOT press Sync tabs again yet." (6774-6779) cannot be reached that way.
- [added on verification] While "Sync tabs" runs, the strip says "Apps Script can take up to two minutes. Do not press again" (7261-7266), the same words for every action, although this job is allowed six minutes (admin_api.dart:222).
- "Plan migration (dry run)" sits beside "Sync tabs" in the same style; the code records a mis-click that migrated a live sheet (7222-7227). The reserved strip height (7232-7234) is the only protection.

### Verify layout
- "Verify layout" (7662-7666) calls `verifyLayout` (6850-6892): "Layout matches the registry on all <n> tabs — every column present, in order, and reachable." or "Layout problems: ... Press "Sync tabs" to repair." It does not record its verdict on the vendor, so a problem it finds never reaches the list row.

### Other Gateway buttons
- "Re-share" › "Invite re-sent to <supplier address>." (7146-7158); "Make private" (6695-6721); "Revoke access" › "Revoke this vendor's access?" / "<supplier address> loses the sheet immediately. ..." / "Revoke" (7160-7183); "Migrate to Gateway" (only with a legacy endpoint, 7705-7710), whose result alone is a snackbar behind the dialog (6978-6994); "Test now" (6925-6955). Generic failures read "<action> failed: ..." with the raw action name, e.g. "reshareVendorSheet failed: ..." (6911-6912).

### Diagnostics
- "Diagnostics" (2218-2223) with "Copy report" (1480-1495). Rows "API server", "Email channel", "AI extraction", "Sheet Gateway", "Gateway config", "WhatsApp (Twilio)", "Vendor templates", "Vendor mapping", "Firestore reads" (1082-1096), then as they arrive "Suppliers needing attention", "Gateway can reach the vendor sheets", "Vendors can open their sheet", "Vendor sheet privacy", "Vendor sheets in Drive" (1300-1455). Each spins until its probe lands; the body scrolls (1502-1505).
- Engineering wording throughout: "Firestore reads", "~<n>/day projected", "Gateway config", "CONFIGURED — URL + token stored", "allow-listed by ID", "ORPHAN".

### Settings hub (owner only)
- "Settings" › "Procurement settings", tabs "Where things live" / "What the words mean" (procurement_settings.dart:179-277). Groups "Vendor pipeline", "Services registry", "Notification pipelines", plus "Margins" and "Sheet codes", each with "Open" (126-172, 220-242). The glossary lists 10 supplier-sheet statuses and 7 customer statuses (65-124); the desk uses 12 request statuses of its own. The desk never shows which supplier-sheet status each supplier's row holds now.
- The "Preview" sample message starts with an emoji character (vendor_pipeline_dialogs.dart:1105). Check it against tool/build/check_glyphs.mjs before restyling (not verified here).

## Flow diagram

Characters used: letters, digits, `-`, `|`, `+`, `>`, `v`, `[`, `]`, `(`, `)`, `.`, `:`, `,`, `/`. No arrow glyphs.

```
 CUSTOMER / DESK                PROCUREMENT DESK                                SERVER (automatic)
 ---------------                ----------------                                ------------------
 web form ----------------+
                          +--> hotelRequests doc -----------------------------> fan-out on create
 [New request]            |    (Register + vendors | Register only)             | Central Leads row
  "Raise request" --------+                                                     | choose vendors
                                                                                |  (cap 5, tier, campaign)
                               "To suppliers": NOT SENT | HELD | PIPELINE OFF   | sheet row + WhatsApp
                               NO VENDOR MATCHED | DELIVERED n | DELIVERY FAILED| ledger
                                      |                                         |
                                      | (fix, then)                             | reminders 24h/72h,
                                      v                                         | fast reminder,
                [Send to vendors now] or [Send to vendors] (45 s)               | SLA > backup panel
                                      |  fanoutRetry -------------------------->|   (none shown on desk)
                                      v
                supplier types quote in own sheet ------ pull every 5 min ----> hotelQuotes
                                      |                                         | "Quotations received"
                                      v                                         | AUTO-SEND if armed
                request dialog: Quotations (n)                                  |   (not shown on desk)
                  [Revise] [Reject] [Approve]
                                      |
                       "Approve this quotation?"
                                      |  quotes approved/rejected, Rate selected,
                                      |  costing, sellingPkr, vendor BILL posted
                                      v
                selectedQuoteId set ------------------------------------------> sheets: SELECTED / LOST
                                                                                | customer EMAIL
                                                                                | customer WhatsApp
                "To customer": EMAILED | WHATSAPP | ... FAILED <----------------+
                + by hand: [mail icon] emailQuote, [chat icon] wa.me, [PDF icon]
                                      |
                customer says yes (no event: operator acts by hand)
                                      |
                [Set final rate] - tracker "Book Now"     [Move to: Confirmed] -> winning supplier told
                                      |
                [Need booking] --- needBooking, up to 2 min -------------------> sheet NEED BOOKING + WhatsApp
                                      |   (no status change, nothing shown)
                supplier files reference --------------- pull ----------------> vendorBooking + AI read
                card "Booking filed by <vendor> . Ref <ref>"
                                      |
                [Payment received] --- paymentReceived, up to 2 min -----------> sheet PAYMENT RECEIVED
                                      |   (no Finance entry, no status change)    - PLEASE ISSUE + WhatsApp
                supplier files issued document --------- pull ----------------> issuedDocument + AI read
                card "ISSUED by <vendor>"
                                      |
                [Issue voucher] --- POST /admin/voucher/<id> ------------------> voucher number (same each press)
                                      |
                Booking register ("Booking Data") is fed from CONFIRMED BOOKINGS (Booking CRM).
                Nothing on this desk creates a booking.   [ GAP ]
```

(corrected on verification: the diagram's last box was "fed from BOOKINGS"; the register follows `confirmedBookings`, server/triggers.js:145.) (corrected on verification: the first box, "web form ... hotelRequests doc", holds only for the old storefront and campaign forms; the live website writes `inquiries` and `bookings`, which the server sends to suppliers but this board does not list; see step 1b.)

## Friction points, ranked

Ranked by likelihood of tripping times cost (money, a wrong message to a customer or supplier, a lost request).

1. Approve sends messages nobody is told about: customer email and WhatsApp, won/lost to every supplier (4485-4560, 5283-5288 vs server/triggers.js:500-605).
2. Approve can run twice (5094-5095): the chain repeats and the acceptance count rises twice, though the bill is normally re-synced rather than doubled (admin_providers.dart:1153-1199); "failed midway" leaves a half-done chain to the operator (5298-5299), and for staff outside Accounts the refused bill is reported as "nothing was changed" after the quote, tracker and price were written (5291-5297; firestore.rules:736-744). (corrected on verification: was "Approve can run twice and post two vendor bills (5094-5095, 5270-5281)")
3. "Need booking" / "Payment received" leave no trace and can be sent twice; sheet-failed-but-WhatsApp-sent reads as "failed" (4448-4477; server/app.js:1958-1964). The duplicate of "Payment received" tells a supplier to issue.
4. Working Gateway suppliers shown as unconfigured in four places (5853-5856, 6138-6144, 5989-5994, admin_delivery.dart:255-259).
5. No board visibility after approval: no column, pill, KPI or status for held / told to issue / issued / voucher (procurement.dart:89-102; 2333-2378).
6. Twelve server facts never shown (`vendorOutcome`, `vendorWon`, `needBooking`, `paymentReceived`, `rowRepairResult`, `autoQuoteSentAt`, `autoQuoteSkipped`, `fastRemindedAt`, `fanout.escalated`, `fanout.campaignRouting`, `fanout.skipped`; `centralLead` hidden on purpose at 3580). [added on verification] A thirteenth: `customerEmail` (server/triggers.js:561, 568).
7. Send preview names the wrong suppliers: no cap, Backup tier included, campaign routing ignored (2969-2977 vs request-fanout.js:1051-1075, 1722-1744).
8. "Set final rate" publishes a customer price with no validation and no feedback; decimals become digits (4078-4079, 4084-4092).
9. Four customer-contact paths, two unrecorded; the email icon has no busy state and no "already emailed" hint (4960-5067).
10. "Sync all vendor sheets" is a primary button that does nothing for Gateway suppliers; the empty quote list sends staff to it (565-590, 2312-2324, 4045-4047).
11. Sync tabs reports a still-running job as "Sync failed" and marks the supplier "SYNC FAILING" (6743, 6785-6797; admin_api.dart:222).
12. Create sheet on a new vendor claims "saved on the vendor record" after the invite has gone (7069-7088, 7114).
13. Confirm, pay and cancel are bare chips: "Cancelled" tells no supplier and reverses no bill; "Payment received" records no money; "Confirmed" silently changes the winning supplier's sheet row (4142-4196) (corrected on verification: was "silently messages the supplier").
14. Wrong advice on NO VENDOR MATCHED for campaigns; "DELIVERED 0" warning on Register-only requests (request_state.dart:56-63, 105-110; request-fanout.js:1614-1620, 1754-1767).
15. Three supplier timers set in three dialogs, none visible on a request.
16. "Refresh this row in the vendor sheets (no messages sent)" is unreachable (2622); "Re-send" is the only fix and it re-messages everyone.
17. Communications log: suppliers by id, loads once, spins forever on error (3305-3320, 3418-3420); it is the only place revisions and reminders show.
18. Phone width: request dialog footer (4056-4197), quote tile Row (4691-5309), ticket editor (5420-5443), New request form (new_request_dialog.dart:272-273, 309-362), vendor form (7311) do not fit 390px.

## Hand-offs that should become one click

1. Approve and send. One "Approve and send to customer" that previews every message (customer email, customer WhatsApp, tracker price, won/lost to N suppliers), runs once with a busy state, and ends on one result panel per message. Replaces Approve + mail icon + wa.me icon + checking "To customer".
2. Customer confirmed, ask to hold. One action that takes a validated final rate, moves the status, and runs `needBooking` for the named supplier, recording who asked and when on the request.
3. Payment received with receipt. "Payment received" opens the receipt entry; saving it runs `paymentReceived`. Money and the "issue now" instruction cannot drift apart.
4. Issued to voucher and booking. When `issuedDocument` lands, one action issues the voucher and creates the Booking CRM record that feeds the register.
5. No vendor matched, fixed. Show the server's real reason (campaign routing, no supplier ticked, service closed), link to the screen that fixes it, then "Send now" with the server's real recipient list.
6. Cancel and release. "Cancel request" offers "and tell <vendor> to release" and states what happens to the posted bill.
7. New request ends on delivery. "Raise request" ends on the same delivery result panel as Send to vendors (who got the row, who got the WhatsApp, or why it was held), not a promise in a snackbar.
8. Create sheet saves the vendor. Creating a sheet saves the vendor record first (or is refused until it is saved), so the invite and the record cannot separate.

## Hard constraints this flow touches

- Gateway actions (contract unchanged): `needBooking`, `paymentReceived`, `emailQuote`, `testGateway`, `listVendorSheets`, `auditVendorSheets`, `createVendorSheet`, `reshareVendorSheet`, `revokeVendorAccess`, `makeSheetPrivate`, `syncVendorTabs`, `planMigration`, `verifyLayout`, `allowSheet`, `vendorOtpSend`, `vendorOtpCheck`, `rotateToken`, `testWaTemplate`, `appendCentralLead`, `createCentralLeadsSheet`, `setCentralLeadsSheet`, `createBookingSheet`, `setBookingSheet`, `refreshBookingSheet`; plus POST /admin/voucher/<requestId> (admin_api.dart:127-128).
- Firestore writes that set off server work and must keep their shape: the `hotelRequests` create (new_request_dialog.dart:159-202); flags `fanoutRetry` (3055-3056, 3526-3530), `rowRepair` (3488-3491), `notifyCustomerRetry` (2650-2654); `selectedQuoteId` (253-255), which triggers customer email/WhatsApp and supplier won/lost; `status: CONFIRMED`, which triggers the supplier "won" message; `vendorMessages` revision documents (4645-4652); `extractRequestedAt` (5456-5463).
- Pricing and money: `compareQuotes`, `applyMargin`, `costOf`, the approve chain and its bill (`autoPost`, 5270-5281), and the confirmed-rate write that also sets `sellingPkr` (256-261). The UI must not recompute any of them; a redesigned Approve must call the same chain once.
- Numbering: request numbers from `nextRequestNumber` (new_request_dialog.dart:144-146); voucher numbers from the server. Display only.
- Documents: `printQuotationPdf`, `printInternalCostingPdf`, `printAdminGuidebook`, `printVendorGuidebook` keep their designs. None of these desk PDF actions calls the print-language gate today (already flagged in G05).
- KEEP list items here: per-row actions (Send, Costing PDF, Communications log, Retry customer delivery), the KPI strip, the voucher row and shared `issueAndOpenVoucher`. [added on verification] These are KP-065, KP-064 and KP-062; the other keep items this flow touches are listed in "Register cross-references" below.
- Guards: tool/build/check_glossary.mjs ties `kVendorStatusGlossary` to the backend statuses (procurement_settings.dart:61-64); tool/build/check_sharing.mjs pins the sheet-sharing helper wording (comment 7422-7428); tool/rules/*.test.mjs pin exact text in admin_hotel_desk.dart (G05). check_toolbars: the REQUESTS filter Row with a Spacer (2396-2451) and the verification Row with a Spacer (7456-7506) should become Wrap/Expanded when touched.

## Register cross-references [added on verification]

The study as written cited only G05-P4, G05-P5, G05-P6 and G05-P60; all four exist and say what the study says (P4 1846 unreadable margin saved as 0, P5 2099 blank currency deleted, P6 4063 "Set final rate" with no feedback and digits stripped, P60 1726 form seeded from a one-time read). The ids below were checked against audit/INDEX.json, BF-business-flags.md and KP-keep-list.md and are the ones that match steps in this flow.

| Step in this study | Screens | Problems | Owner questions (BF) | Keep (KP) |
|---|---|---|---|---|
| 1a New request | G07-S8 | G07-P1, G07-P4, G07-P5, G07-P6, G07-P8 | BF-09, BF-136 | KP-077 |
| 1b Website forms | | | BF-123 | |
| 2 Board, KPI strip, row menu, Quick view | G05-S1, G05-S3, G05-S4, G05-S5, G05-S6, G07-S9 | G05-P7, G05-P8, G05-P11, G05-P13, G05-P14, G05-P15, G05-P20, G05-P22 | BF-79 | KP-064, KP-065, KP-066, KP-078, KP-081 |
| 3a Send dialog, 3b send now | G05-S13 | G05-P36, G05-P37 | BF-129 | KP-070 |
| 3e Communications log | G05-S14 | G05-P38, G05-P39 | | |
| 4 Quote tile, ticket editor | G05-S25, G06-S8, G06-S11 | G05-P51, G06-P26, G06-P37, G06-P39 | BF-131 | KP-075, KP-084 |
| 5b Revise / Reject | G05-S24, G06-S7 | G05-P54, G05-P65, G06-P3, G06-P23, G06-P24 | BF-132 | |
| 5c Approve | G05-S23, G06-S6 | G06-P1, G06-P2 | BF-10, BF-11, BF-12, BF-13, BF-14, BF-130 | KP-073, KP-074 |
| 5d Auto-send | G07-S6 | G07-P33 | BF-15 | |
| 5e Margins and currency | G05-S12, G07-S5 | G05-P4, G05-P5, G05-P60, G07-P12, G07-P16 | BF-19, BF-20, BF-21 | |
| 6 Customer contact | G05-S27, G06-S10 | G05-P55, G06-P31, G06-P32, G06-P36 | BF-95, BF-97, BF-101, BF-131 | KP-076 |
| 7 Final rate, Move to, Cancel | G05-S19, G05-S20, G06-S1, G06-S2 | G05-P6, G05-P46, G05-P47, G05-P48, G05-P49, G05-P62, G06-P6, G06-P8, G06-P11 | BF-16, BF-18, BF-83 | KP-072, KP-079, KP-082 |
| 8 and 10 Need booking / Payment received | G05-S22, G06-S5 | G05-P50, G05-P53, G06-P5, G06-P9, G06-P10, G06-P20, G06-P21, G06-P22, G06-P82 | BF-17 | KP-083 |
| 9, 11, 12 Booking card | G05-S21, G06-S3 | G05-P52, G06-P15, G06-P16 | | |
| 13 Voucher | G06-S4 | G06-P17, G06-P18, G06-P19, G06-P81 | BF-54 (BF-08 is the contrast: the quotation module's voucher is not idempotent) | KP-062 |
| 14 Booking Data | G05-S8, G06-S25 | G05-P2, G06-P77 | BF-54, BF-128 | KP-080, KP-092 |
| Vendors tab, details, form, Gateway tools | G06-S13, G06-S16, G06-S17, G06-S18, G06-S19, G06-S26 | G06-P44, G06-P46, G06-P47, G06-P52, G06-P57, G06-P66, G06-P67, G06-P79, G06-P80, G06-P84 | BF-65, BF-66, BF-133, BF-134, BF-142 | KP-085, KP-086, KP-088, KP-089, KP-090, KP-091 |
| Diagnostics | G05-S10 | G05-P29, G05-P30, G05-P31, G05-P32 | | KP-069 |
| Settings hub, pipeline, reminders | G07-S1, G07-S2, G07-S3, G07-S5, G07-S6 | G07-P24, G07-P34, G07-P36, G07-P43, G07-P44 | BF-139 | |
| Campaign routing, held requests | | | BF-119, BF-156, BF-158 | |

Three keep items sit uneasily with what this study found, and the redesign should settle them rather than copy them: KP-090 keeps the "STILL RUNNING after seven minutes" message, which this study shows cannot be reached (see "Sync tabs" above); KP-091 says "Create sheet" writes the id into the vendor record before sharing, which holds only for a vendor that is already saved (7069-7088); KP-092 keeps "No sync failures recorded.", which is also what a failed read shows (8094-8107). Supplier WhatsApp wording itself lives on a screen this study does not walk, "Vendor WA Templates" (G07-S10, lib/features/admin/admin_wa_vendor_templates.dart:37-50); a template switched to "DISABLED — sends blocked" (737) stops the matching supplier message (BF-92).

## Files read for this flow

| File | Lines read |
|---|---|
| lib/features/admin/admin_hotel_desk.dart | 1-7880 in full except the HOTELS tab body (7863-8087, hotel directory content, not procurement); 8088-8145 |
| lib/features/admin/request_state.dart | 1-166 |
| lib/features/admin/procurement_settings.dart | 1-365 |
| lib/features/admin/vendor_pipeline_dialogs.dart | 1-1172 |
| lib/features/admin/campaign_routing_panel.dart | 1-516 |
| lib/features/admin/admin_delivery.dart | 1-429 |
| lib/features/admin/voucher_action.dart | 1-73 |
| lib/features/procurement/new_request_dialog.dart | 1-418 |
| lib/features/procurement/quote_comparison.dart | 200-262 (caution wording) |
| lib/data/admin_api.dart | 1-140, 221-233 |
| lib/data/models/procurement.dart | 85-140 |
| lib/data/models/hotel_procurement.dart | 180-219, 259-318 (field names) |
| server/triggers.js (read only) | 1-80, 240-605 |
| server/app.js (read only) | 1920-1976 |
| functions/quote-outcome.js (read only) | 1-60, 100-240, 355-405 |
| functions/request-fanout.js (read only) | 1028-1075, 1525-1560, 1600-1640, 1720-1775; grep 2106-2210 |
| functions/vendor-pull.js (read only) | 1300-1400 |
| functions/reminders.js, fast-reminder.js, customer-email.js (grep only) | where results are recorded |

Not covered here: lib/features/procurement/request_intake.dart, service_request.dart and desk_metrics.dart were not read line by line (the intake field list and KPI arithmetic are cited only by name); the server side of reminders was read by grep only.

## How this study was verified

Re-read against the code on 3 December by a second reviewer, read-only: every path:line above was opened in the current tree (all cited files still have the line counts the study used, so no line drift was found), and the server side was followed wherever a button hands work to it.

- Cited claims checked: 163 bullet-level statements that carry a line citation. 147 were confirmed as written. 16 bullets carried an error and were corrected in place, which comes to 12 distinct corrections (some facts appeared in two or three places): marked "(corrected on verification: was ...)".
- Added: 16 items marked "[added on verification]": 1 failure path on New request, 1 blocked Send in the send dialog, 1 misleading line in the Communications log, 4 on Approve and auto-send (the Accounts-only ledger refusal reported as "nothing was changed", the unread `autoPost` result and swallowed writes, no-margin pricing without a comparison, auto-send leaving other quotes pending), 1 on "Set final rate" moving a confirmed request back, 2 on Need booking / Payment received (the server's own record of the winner, and the contact-details guard), 1 unsent "Request cancelled" template, 1 Booking CRM field ready for the missing hand-off, 1 thirteenth unread server stamp (`customerEmail`), 2 on the vendor form (two wrong helper lines, the "two minutes" wording during a six-minute sync), and the "Register cross-references" section.
- Ids: the four problem ids the study cited (G05-P4, G05-P5, G05-P6, G05-P60) exist and mean what the study says. Every screen, problem, BF and KP id now in this file was checked by script against audit/INDEX.json, BF-business-flags.md (BF-01 to BF-159) and KP-keep-list.md: none is missing. BF-08, BF-102 and BF-159 were considered and left out of the table because they concern the quotation module or campaign duplication, not this flow. BF-123 (widened on 3 December: console edits never reach mavensflytravel.com) was read. Its catalogue and content point does not touch this flow, but its premise does: the live website is a separate static site, and checking that site showed its forms never write `hotelRequests`, which led to the step 1b correction.
- Not opened line by line: the Diagnostics probe bodies (1300-1455, checked by label search), the old-list banner (5505-5593, label search), the bodies of "Make private" and "Test now" (first lines only), lib/features/procurement/request_intake.dart, and the pull code that files `vendorBooking` and `issuedDocument` (trusted from the field comments in lib/data/models/hotel_procurement.dart:207-218). The Gateway's Apps Script was not read, so whether a sheet status change (won, lost, confirmed) itself sends anything to a supplier is not established here; the server code paths cited send no WhatsApp for those three.
- Read in addition to the table above: lib/features/admin/admin_providers.dart 455-492, 840-855, 1100-1220; lib/features/admin/widgets/app_table.dart 805-905, 1028-1045; lib/data/models/margin.dart 195-220; lib/data/models/booking_crm.dart 1-40; lib/features/admin/booking_repo.dart 60-95; lib/features/admin/admin_wa_vendor_templates.dart 36-52, 735-738; lib/features/admin/admin_dashboard_home.dart 700-740; firestore.rules 636-650, 736-746; functions/vendor-status.js 75-175; functions/quote-outcome.js 237-275; functions/quote-fallback.js 1-56; functions/quote-view.js:45; functions/wa-content-api.js 140-150; functions/request-fanout.js 82, 1025-1075, 1595-1660, 1700-1780, 2100-2215; server/triggers.js 320-400, 490-610; server/app.js 175-200, 1915-1980; the static site mavensflyhtml assets/js/mf-track.js 1-60, mf-config.js 60-80 and a search of its assets/js for Firestore writes.
- Nothing was run: no build, no test, no live check. The finding that depends on security rules (Approve by staff outside Accounts) is read from firestore.rules and should be confirmed once with a real account.
