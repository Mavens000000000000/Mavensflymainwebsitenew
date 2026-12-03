# Vendor pipeline, new-request dialog, procurement settings and messaging setup — audit

Verified 2026-12-03 by an independent re-read: 0 refuted, 22 corrected, 1 screens added, 7 problems added.

## Summary for synthesis

These are the owner's and the procurement manager's control panels for the supplier-request machine, plus the one form every desk agent uses. Staff-facing: the 'New procurement request' dialog (with its date picker) and the status labels in the desk's 'To suppliers' / 'To customer' columns. Owner-facing: the 'Procurement settings' hub and its three settings dialogs (Vendor pipeline, Services registry, Vendor notification pipelines), three sidebar sections (Vendor WA Templates, WhatsApp Templates, Twilio / WhatsApp Setup), the 'Notification events' matrix opened from Settings, and each person's 'My notifications'.

Counted after verification: 20 screens = 3 sidebar sections, 15 dialogs (6 of them confirmations or previews, 1 the stock date picker), 1 tab, 1 label widget. 97 problems: 1 blocker, 51 major, 45 minor. 34 business-logic flags. Nothing was refuted outright; 22 problems were corrected (7 blockers became major because they need a failed read or write to bite, 6 majors became minor, 9 had facts fixed) and 7 problems and 1 screen were added.

The five worst:
1. **G07-P19** Vendor pipeline (the one blocker): a failed load opens a blank editable form, and Save from it writes a blank token, Gateway URL and master sheet address over the real ones. The wipe-guard does not help, because its fallback values come from the same failed load. With **G07-P20** and **G07-P21**: the shared password is replaced the moment 'Generate new token' is pressed while the form still offers 'Cancel', and the follow-up supplier update can fail silently.
2. **G07-P91** and **G07-P92** New request: the form always announces 'fans out to the … suppliers now' and still offers services the owner has closed; it reads none of the switches that stop a request going out. With **G07-P1** / **G07-P2**: the 'did NOT reach Leads & CRM' warning is normally lost, and a half-saved request reads 'Could not save' and gets raised twice.
3. **G07-P12** and **G07-P16** Services registry: a 'Margin %' typed as '10%' is saved as 0 with no error and prices fall back to another rule; a second margin panel can silently override the figure anyway.
4. **G07-P93** Notification events: 'Reset all to defaults' followed by any other change saves 'Saved.' and resets nothing. With **G07-P63** / **G07-P64** on WhatsApp Templates: a failed load shows default wording as if it were saved, and a failed save shows nothing.
5. **G07-P28** Across every dialog here, validation and results are snackbars on the page behind the dialog; with **G07-P49** / **G07-P13** (saves and loads with no error handling at all) and **G07-P80** / **G07-P51** (two screens that cannot be used at 390px).

Running themes: every label in the settings dialogs is engineer vocabulary ('fan-out', 'Sheet Gateway URL (.../exec)', 'SHARED_TOKEN', 'Content SID', '{{3}}', 'pipeline'); the eight services are named four different ways; WhatsApp on/off for an event is decided in three places; supplier reminders in two; margins in two. Several on-screen promises are not kept by the console: 'hidden from the desk filter', 'fans out … now', 'Shown to staff and vendors', 'Reset all to defaults'. No dialog has a saving state, an unsaved-changes check or inline validation (two `errorText` uses in 4,082 lines).

Already good, keep: the hub's 'which questions does this panel answer' idea; the glossary content; fresh reload and wipe-guard on the credentials form (but see G07-P19 for its hole); masked token with reveal and copy; the rotate and sender-change confirmations that show old and new; the Twilio test verdict printed inside its card; the vendor-template coverage check and the reason line on the row; the live WhatsApp preview bubble; date picker plus ISO warning on the request form; AsyncSection skeleton and 'Try again' on the vendor templates page; the desk quick view that prints the status reasons in words.

Hard constraints touched: MF-REQ number allocation (lib/features/procurement/new_request_dialog.dart:145); pricing inputs ('Margin %' and the auto-send switch, lib/features/admin/vendor_pipeline_dialogs.dart:145 and :996); eight gateway actions and their payloads (see Backend contract); the stored shape of settings/notifications.events, which a real 'reset' must respect; glyph guard (U+203A chevrons in copy, one emoji, `fontFamily: 'monospace'` at lib/features/admin/admin_wa_vendor_templates.dart:209, which is neither bundled family, and the twenty staff message defaults, which the WhatsApp Templates page draws although check_glyphs.mjs skips their file); build checks check_glossary.mjs and check_intake.mjs read two of these files as text, and check_dialog_actions.mjs and check_density.mjs police every dialog and panel here. All design is the older console system; there is not one AdminColors/AdminSpacing reference in the eight files.

## Files covered

| File | Lines | Range read |
|---|---|---|
| `lib/features/admin/vendor_pipeline_dialogs.dart` | 1172 | 1-1172 (every line) |
| `lib/features/admin/procurement_settings.dart` | 365 | 1-365 (every line) |
| `lib/features/admin/request_state.dart` | 166 | 1-166 (every line) |
| `lib/features/procurement/new_request_dialog.dart` | 418 | 1-418 (every line) |
| `lib/features/admin/admin_wa_vendor_templates.dart` | 892 | 1-892 (every line) |
| `lib/features/admin/admin_whatsapp_templates.dart` | 239 | 1-239 (every line) |
| `lib/features/admin/admin_twilio.dart` | 378 | 1-378 (every line) |
| `lib/features/admin/admin_notify_matrix.dart` | 452 | 1-452 (every line) |
| `lib/features/procurement/request_intake.dart` | 430 | 1-430 (skim file, read in full: it supplies every field label and hint of the New request dialog) |
| `lib/features/procurement/quote_comparison.dart` | 303 | 1-60 and the string literals at 154-285 (skim: reason and warning sentences shown on the quote comparison, which G05/G06 audit as a screen) |
| `lib/features/procurement/desk_metrics.dart` | 223 | skim: no user-facing string literals; it only computes the KPI figures the desk strip shows |
| `lib/features/procurement/vendor_copy.dart` | 24 | 1-24 (skim: builds the tab-separated 'Copy for vendor sheets' text; no labels) |
| `lib/features/admin/widgets/admin_ui.dart` | 1030 | 251-392, 560-570, 693-777 (SectionToolbar, AsyncSection, dialogWidth, AdminPanel, confirmDialog, runGuarded: what the shared helpers put on screen) |
| `lib/features/admin/admin_providers.dart` | 1922 | 1887-1908 (saveSettings, saveSecret) |
| `lib/data/admin_api.dart` | 262 | 20-60, 245-262 (adminGateway, kServiceTabNames) |
| `lib/data/models/margin.dart` | 228 | 165-215 (how the registry 'Margin %' combines with the Margins panel) |

The eight assigned files were read line by line (5,062 lines with the four skim files). Callers were read where needed to say what opens each screen: `admin_hotel_desk.dart` 2185-2215, 2280-2318, 2574-2575, 2800-2830; `admin_dashboard.dart` 87, 226-250, 610-630; `admin_settings.dart` 555-590; `firestore.rules` 282-286, 595-605, 832-835; `server/app.js` 121-124, 186-188, 1364-1370 (to confirm what `rotateToken` does).

Read again on verification, beyond the above: `admin_hotel_desk.dart` 145-176, 522-539, 2700-2745 (the quick view that prints the status reasons); `lib/data/models/notify_events.dart` 53-70 and 257-301; `lib/data/models/notification_templates.dart` 20-70; `lib/data/models/procurement.dart` 24-38; `lib/data/repositories.dart` 126-131; `admin_settings.dart` 426-430, 504-512, 680-696; `server/app.js` 1646-1760, 1779-1812, 2262-2285; `functions/wa-validate.js` 46-150; `firestore.rules` 312-340, 1007-1075; `tool/build/check_glyphs.mjs`, `check_dialog_actions.mjs`, `check_density.mjs`.

## Screen inventory

### G07-S1 Procurement settings (tab 'Where things live')

- **Where:** `lib/features/admin/procurement_settings.dart:179` (dialog; sidebar section: Procurement Desk)
- **Reached from:** Procurement Desk toolbar button 'Settings' (lib/features/admin/admin_hotel_desk.dart:2202)
- **Who:** Department.superAdmin only: the button is wrapped in `if (_isSuperAdmin)` (lib/features/admin/admin_hotel_desk.dart:2200)
- **Purpose:** An index of the five procurement settings panels: each card says which questions that panel answers and has an 'Open' button.
- **Primary action:** none — unclear
- **Data shown:** Title 'Procurement settings'. Two tabs: 'Where things live' and 'What the words mean' (196-197). Intro: 'Every switch that governs this desk, and which panel holds it. Nothing has moved — this only says where to look.' Three bordered cards built from `_groups` (126-172), each with an icon, a title, one sentence and a bullet list of questions: 'Vendor pipeline' (8 bullets, e.g. 'Stop sending anything at all (master switch)', 'The Sheet Gateway URL and shared token'), 'Services registry' (5 bullets, e.g. 'Which fields a request MUST have before it fans out'), 'Notification pipelines' (4 bullets, e.g. 'Auto-send an approved quotation without a desk click'). Then two smaller cards: 'Margins' and 'Sheet codes' (220-242).
- **Actions available:**
  - Tab 'Where things live' / tab 'What the words mean' (195-198)
  - 'Open' (dark FilledButton, 295-304) on each of the three group cards: closes this dialog (`Navigator.pop`, 300) and opens Vendor pipeline (S3), Services registry (S5) or Vendor notification pipelines (S6) on the desk's context
  - 'Open' (OutlinedButton, 347-351) on 'Margins': closes the hub and calls the desk's `_editMargins` (the Margins dialog, audited in G05)
  - 'Open' (OutlinedButton) on 'Sheet codes': closes the hub and calls the desk's `_showSheetCodes` (G05)
  - 'Close' (TextButton, 271-273)
- **Loading state:** None needed: static content.
- **Empty state:** n/a
- **Error state:** n/a
- **Feedback after actions:** Pressing 'Open' closes the hub. If the target dialog has to load first (S3, S5, S6) nothing is on screen until it arrives.
- **Destructive actions:** None.
- **Forms:** None.
- **Narrow width (~390px):** `dialogWidth(context, 620)` and a fixed `height: 560` (190-191). On a phone the AlertDialog leaves about 260px of content width: two tab labels of ~135px each ('What the words mean') are at the limit. The cards use `Expanded` text plus one button, so they wrap.
- **Design system:** Older console system only: `cc.paper`, `cc.line`, `cc.ink800`, `cc.textSecondary`, AppSpace, AppRadius, AppType.bodySmall/h3 with `copyWith(fontSize: 13.5/11.5)`. Two different button styles for the same 'Open' action.
- **Ratings:** loading n/a · empty n/a · error n/a · feedback none · confirms destructive n/a · narrow risky · design system old

### G07-S2 Procurement settings (tab 'What the words mean')

- **Where:** `lib/features/admin/procurement_settings.dart:244` (tab; sidebar section: Procurement Desk)
- **Reached from:** Second tab of the Procurement settings dialog (S1)
- **Who:** Department.superAdmin only (same gate as S1)
- **Purpose:** A glossary: ten supplier-sheet statuses and seven customer-tracker statuses, each with a one- or two-sentence meaning.
- **Primary action:** none — unclear
- **Data shown:** Intro: 'One definition each, so the desk, the sheet and the supplier cannot mean different things by the same word.' Eyebrow 'WHAT THE SUPPLIER'S SHEET SAYS' then ten terms from `kVendorStatusGlossary` (65-106): 'AWAITING VENDOR RESPONSE', 'RECEIVED', 'QUOTATION SELECTED', 'QUOTATION LOST', 'QUOTATION WON — CONFIRMED', 'NEED BOOKING', 'BOOKING RECEIVED', 'PAYMENT RECEIVED — PLEASE ISSUE', 'ISSUED', 'REQUEST CANCELLED'. Eyebrow 'WHAT THE CUSTOMER SEES' then seven terms from `kCustomerStatusGlossary` (111-124): 'Inquiry Under Review', 'Processing Your Request', 'Quotation Ready', 'Quotation Sent', 'Awaiting Your Payment', 'Booking Confirmed', 'Completed'.
- **Actions available:**
  - None in the tab; 'Close' on the dialog
- **Loading state:** n/a (constant lists).
- **Empty state:** n/a
- **Error state:** n/a
- **Feedback after actions:** n/a
- **Destructive actions:** None.
- **Forms:** None.
- **Narrow width (~390px):** A single text column in a ListView; wraps.
- **Design system:** AppType.eyebrow with `copyWith(fontSize: 10)`, AppType.bodySmall with `fontWeight: w800, fontSize: 12` for terms and 11.5 for meanings (355-365).
- **Ratings:** loading n/a · empty n/a · error n/a · feedback n/a · confirms destructive n/a · narrow ok · design system old

### G07-S3 Vendor pipeline

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:282` (dialog; sidebar section: Procurement Desk)
- **Reached from:** 'Open' on the 'Vendor pipeline' card of Procurement settings (lib/features/admin/procurement_settings.dart:142)
- **Who:** Department.superAdmin (hub gate); the writes go to settings/*, which firestore.rules:832-835 reserve for the super admin
- **Purpose:** The connection to the supplier Google Sheets (address and shared password) and the company-wide switches for sending requests, reminders and customer messages.
- **Primary action:** 'Save'
- **Data shown:** Title 'Vendor pipeline'. Intro: 'Requests are pushed to each supplier's Google Sheet and their quotes are read back every 15 minutes. See docs/VENDOR-PIPELINE.md for the five-minute setup per sheet.' (359-364). Nineteen settings in one scroll, read from settings/integrations and settings/procurement on every open (291-303).
- **Actions available:**
  - Switch 'Vendor sheet pipeline' with 'Master switch. Off = nothing fans out, and every request says PIPELINE OFF on the desk rather than silently doing nothing.' (366-376) -> field pipelineEnabled
  - Switch 'Auto fan-out on new request' with 'Off = requests wait for a manual "Send to vendors" on the desk.' (377-386) -> autoFanout
  - Text field 'Sheet Gateway URL (.../exec)' with a three-line helper naming 'tool/sheets/mavensfly-gateway.gs' and an inline error 'Must be an Apps Script Web App /exec URL (https://script.google.com/macros/s/.../exec)' (387-403) -> gatewayUrl
  - Icon button inside that field, tooltip 'Test: is it reachable, and does the token match?' (404-444): gateway action `testGateway`; snackbar 'Gateway NOT reachable - check the URL.' / 'Gateway reachable, token VALID.' / 'Gateway reachable but the token is <x> - rotate or re-paste SHARED_TOKEN.' / 'Test failed: <exception>'
  - Dropdown 'Pull frequency' ('Every 2 min' ... 'Every 60 min'), helper 'How often quotes are read back' (450-466) -> pullMinutes
  - Text field 'Max vendors per request', helper 'Fan-out cap - protects goodwill' (470-476) -> maxVendorsPerRequest
  - Text field 'Quote expiry (hours after Valid until)', helper '0 = a quote goes stale the moment its Valid until passes' (479-486) -> quoteExpiryHours
  - Masked text field 'Sheet token', helper 'Must match SHARED_TOKEN in every sheet's Apps Script, exactly', with icon buttons 'Reveal'/'Hide' and 'Copy token' (snackbar 'Token copied.') (490-522) -> sheetToken
  - Text button 'Rotate token' (525-585): opens the confirm S4, then gateway action `rotateToken` with a freshly generated 'MF-' + 32 character token
  - Text field 'Your master sheet endpoint (…/exec)', helper 'Every request lands here, whatever the service. Customer emails send from this script too.' (588-596) -> masterSheetWebhook
  - Switch 'WhatsApp vendors on a new request' ('Off means their sheet fills silently.') (598-606) -> notifyVendors
  - Switch 'Allow vendors to reply in WhatsApp' (607-619) -> vendorReplyMode 'chat_allowed' / 'sheet_only'
  - Text field 'Internal WhatsApp number', helper 'Where "vendor has quoted" pings go' (620-630) -> internalWhatsApp
  - Switch 'Tell us when a vendor quotes' ('Global default — each vendor can override it') (631-639) -> notifyOnQuote
  - Text fields 'Quiet from (hour 0–23, PKT)' and 'Quiet until (hour 0–23, PKT)' (640-662) -> quietFrom / quietTo
  - Switch 'Email the customer when a rate is approved' (663-675) -> emailCustomers; turning it on for the first time shows a gold warning box at the very bottom of the dialog (719-740)
  - Switch 'WhatsApp the customer if the quotation email goes unread' (676-688) and, when on, text field 'Wait before the WhatsApp (minutes)' (689-699) -> quoteFallbackEnabled / quoteFallbackMinutes
  - Switch 'Chase suppliers who do not reply' (700-709) and, when on, text field 'Remind after (hours)' ('e.g. 24, 72 — one message at each. Blank uses 24 and 72.') (710-718) -> settings/procurement remindVendors / reminderHours
  - 'Cancel' (746-748): closes, nothing written (but see the rotate problem)
  - 'Save' (749-843): if a token was rotated, reads every document in `vendors` and batch-writes `tokenOk: false`; then `saveSettings('integrations', …)` and `saveSettings('procurement', …)`; snackbar 'Vendor pipeline settings saved.' and closes
- **Loading state:** None. The function awaits two Firestore reads (293-300) before `showDialog`; the hub has already closed, so the desk just sits there until the dialog appears.
- **Empty state:** n/a
- **Error state:** Load failure is swallowed: `catch (_) {/* offline: the snapshot (or empty) stands */}` (302) and the form opens with whatever the caller passed, possibly blank. Save failure: red snackbar with the raw exception, `Text('$e')` (830-832); the dialog stays open. A failure in the vendors batch (756-763) is outside the try and shows nothing.
- **Feedback after actions:** Snackbars only, shown on the page behind the dialog. No saving state on 'Save'.
- **Destructive actions:** 'Rotate token' confirms (S4). Turning the master switch off, turning customer email on, or changing the gateway address do not confirm (customer email shows a warning box, not a confirmation). Clicking outside the dialog discards all edits without asking.
- **Forms:** One live inline rule: the Gateway URL pattern (392-397), repeated on Save with the snackbar 'Gateway URL must be an Apps Script /exec URL - not saved.' (770-772). Everything else is coerced silently on Save: non-numeric 'Max vendors per request' becomes 5 (794), 'Quote expiry' becomes 0 (796), the fallback wait becomes 15 (803), a quiet hour is taken `% 24` (807, 811), a blank or non-numeric quiet hour deletes the field (809, 813), non-numeric reminder parts are dropped (821-823). No required markers. A blank token or blank Gateway URL keeps the stored value (785-789).
- **Narrow width (~390px):** `dialogWidth(context, 520)` (353). Two-up Rows that cannot wrap: 'Pull frequency' + 'Max vendors per request' (448-478) and the two quiet-hour fields (640-662). At ~260px of content each field gets ~120px, so the labels and single-line helpers ('Vendor and staff WhatsApps queue overnight') are cut off.
- **Design system:** Older system: AlertDialog, SwitchListTile, AppType.bodySmall with `copyWith(fontSize: 11.5)` on every subtitle, `cc.gold100/gold500/gold700` warning box, `cc.error` snackbar background.
- **Ratings:** loading blank · empty n/a · error raw · feedback snackbar · confirms destructive partial · narrow risky · design system old

### G07-S4 Rotate the sheet token?

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:529` (dialog; sidebar section: Procurement Desk)
- **Reached from:** Text button 'Rotate token' in the Vendor pipeline dialog (S3)
- **Who:** Department.superAdmin (hub gate)
- **Purpose:** Confirms replacing the shared password that every supplier sheet uses.
- **Primary action:** 'Generate new token'
- **Data shown:** Title 'Rotate the sheet token?'. Body (533-544): 'A new token is generated NOW, but every vendor sheet keeps rejecting the server until its SHARED_TOKEN is updated by hand.' then 'After saving:' and three numbered steps ('Open each vendor sheet › Extensions › Apps Script', 'Replace SHARED_TOKEN with the new value and save', 'The vendor list marks each supplier “token not updated” until their next successful sync proves the sheet was updated.').
- **Actions available:**
  - 'Cancel' (546-549): nothing happens
  - 'Generate new token' (550-553): if a Gateway URL is typed, gateway action `rotateToken` with `newToken` (567-570), which changes the Gateway and settings/integrations together on the server; then the token field shows the new value, revealed (581-583)
- **Loading state:** None: while `rotateToken` runs (a gateway job that can take many seconds) the confirm has closed and the pipeline dialog shows nothing.
- **Empty state:** n/a
- **Error state:** Snackbar 'Rotate failed - nothing changed: <exception>' (573-576).
- **Feedback after actions:** Success is shown only by the 'Sheet token' field switching to the revealed new value.
- **Destructive actions:** This is the confirmation.
- **Forms:** None.
- **Narrow width (~390px):** Text only; wraps.
- **Design system:** Plain AlertDialog with a default FilledButton (not red).
- **Ratings:** loading none · empty n/a · error raw · feedback mixed · confirms destructive yes · narrow ok · design system old

### G07-S5 Services registry

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:33` (dialog; sidebar section: Procurement Desk)
- **Reached from:** 'Open' on the 'Services registry' card of Procurement settings (lib/features/admin/procurement_settings.dart:157)
- **Who:** Department.superAdmin (hub gate; settings/* write)
- **Purpose:** One expandable row per service (eight): on/off, margin percentage, reply-by hours, currency, which request fields are compulsory, a note for suppliers and a display name.
- **Primary action:** 'Save'
- **Data shown:** Title 'Services registry'. Intro (105-110): 'One row per service. Disabled = no fan-out and hidden from the desk filter. A required field that is blank HOLDS the request and names the gap on the desk. Margin is applied to vendor rates to produce the customer-facing price.' Eight ExpansionTiles: 'Hotels', 'Air tickets', 'Transport & Ziyarat', 'Umrah packages', 'Hajj packages', 'Visas', 'Tours & holidays', 'Group tickets' (35-44). Collapsed subtitle: 'margin 0.0% - reply-by 24h - PKR' (125-129).
- **Actions available:**
  - Switch in each row title (117-121) -> enabled
  - Text field 'Margin %' (138-146) -> marginPct
  - Text field 'Reply-by SLA (h)' (150-157) -> slaHours
  - Dropdown 'Currency': PKR, SAR, USD, AED (161-178) -> currency
  - Caption 'Required before sending to vendors:' and one FilterChip per field key, labelled with the raw key: 'city', 'hotelName', 'checkIn', 'checkOut', 'rooms', 'adults', 'mealPlan', 'tripType', 'vehicleType', 'packageTier', 'makkahNights', 'madinahNights', 'travelMonth', 'visaType', 'seatsNeeded' … (51-62, 188-205) -> requiredFields
  - Text field 'Vendor-facing note for this tab' (206-212) -> blurb
  - Text field 'Display name (optional)', helper 'Shown to staff and vendors instead of the built-in name' (214-223) -> name
  - 'Cancel' (230-232)
  - 'Save' (233-275): `saveSettings('serviceRegistry', …)` for all eight services at once; snackbar 'Services registry saved.' and closes
- **Loading state:** None. One Firestore read is awaited (63-69) before the dialog is shown.
- **Empty state:** n/a (always eight rows).
- **Error state:** If that first read throws, nothing opens and nothing is said (no try/catch around 63-69). Save failure: red snackbar 'Nothing was saved: <exception>' (268-270), dialog stays open.
- **Feedback after actions:** Snackbar on save. No saving state on the button.
- **Destructive actions:** Switching a service off (stops sending for it) does not confirm.
- **Forms:** No inline validation and no required markers. 'Margin %' that does not parse as a number is stored as 0 (144-145); 'Reply-by SLA (h)' that does not parse falls back to the default (155-156).
- **Narrow width (~390px):** `dialogWidth(context, 640)`, fixed `height: 520` (102-103). The three small fields are in a Wrap (134) after a recorded phone overflow; chips wrap. Tight but workable.
- **Design system:** Older system: ExpansionTile, FilterChip, raw `TextStyle(fontSize: 11)` on chips, AppType.bodySmall `copyWith(fontSize: 11)`.
- **Ratings:** loading blank · empty n/a · error raw · feedback snackbar · confirms destructive n/a · narrow risky · design system old

### G07-S6 Vendor notification pipelines

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:869` (dialog; sidebar section: Procurement Desk)
- **Reached from:** 'Open' on the 'Notification pipelines' card of Procurement settings (lib/features/admin/procurement_settings.dart:170)
- **Who:** Department.superAdmin (hub gate; settings/* write)
- **Purpose:** Per service: whether the Google Sheet row and the supplier WhatsApp are sent, which notifications fire, the fast reminder and whether the first quotation is sent to the customer automatically.
- **Primary action:** 'Save'
- **Data shown:** Title 'Vendor notification pipelines'. Intro (948-953): 'Per-service switches, applied by the server on the very next request — no deploy. Sheet and WhatsApp are independent: either can run without the other. The fast reminder follows up once when no quote has arrived within the set minutes.' Eight ExpansionTiles (same service names as S5). Title row adds gold text 'sheet OFF · WhatsApp OFF' when either is off (961-975). Subtitle: 'templates: new + reminder' / 'template: new request only' / 'template: reminder only' / 'no template — free-form fallback', plus ' · updated 2026-11-30' (930-937, 977-980).
- **Actions available:**
  - Switch 'Google Sheet delivery' (983-985) -> sheetEnabled
  - Switch 'Vendor WhatsApp (master)' (986-988) -> waEnabled
  - Switch 'New-request notification' (989-990) -> notifyNewRequest
  - Switch 'Quotation-received ping' ('Internal WhatsApp + bell when a vendor quotes') (991-992) -> notifyQuote
  - Switch 'Fast reminder' (993-995) -> reminderEnabled
  - Switch 'AUTO-SEND first quotation to client' with a five-line explanation (996-1003) -> autoSendQuote
  - Dropdown 'Reminder delay': '5 minutes', '10 minutes', '15 minutes', '30 minutes', '1 hour' (1027-1047) -> reminderMinutes
  - Text field 'Custom (minutes)' (1048-1064) -> the same reminderMinutes
  - Text button 'Test' (only when the service has a live new-request template, 1065-1092): gateway action `testWaTemplate`; snackbar 'Test sent to the CEO WhatsApp.' or 'Test failed: <exception>'
  - Text button 'Preview' (1093-1123): opens the sample message dialog S7
  - 'Cancel' (1131-1133)
  - 'Save' (1134-1167): `saveSettings('serviceRegistry', …)` for all eight services, each stamped with the same `pipelineUpdatedAt`; snackbar 'Pipelines saved.' and closes
- **Loading state:** None. Two Firestore reads are awaited (882-893) before the dialog is shown.
- **Empty state:** n/a (always eight rows).
- **Error state:** If either read throws, nothing opens and nothing is said. Save failure: red snackbar 'Nothing was saved: <exception>' (1160-1162).
- **Feedback after actions:** Snackbars. No saving or sending state on any button.
- **Destructive actions:** None of the switches confirm, including 'AUTO-SEND first quotation to client', which makes the system approve and deliver a customer quotation without a person looking at it.
- **Forms:** 'Custom (minutes)' accepts only whole numbers of 1 or more; anything else is ignored without a message (1057-1062). The dropdown and the custom box edit the same value but do not update each other.
- **Narrow width (~390px):** `dialogWidth(context, 720)`, fixed `height: 540` (945-946). The delay controls are in a Wrap (1022) after a recorded overflow. The title Row holds `Expanded` text plus the OFF note, so it holds.
- **Design system:** Older system; raw `TextStyle(fontSize: 13)` and `TextStyle(fontSize: 12)`, `cc.gold700`, `cc.textTertiary`.
- **Ratings:** loading blank · empty n/a · error raw · feedback snackbar · confirms destructive no · narrow risky · design system old

### G07-S7 <Service> — sample message

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:1098` (dialog; sidebar section: Procurement Desk)
- **Reached from:** Text button 'Preview' inside a service row of S6
- **Who:** Department.superAdmin (hub gate)
- **Purpose:** Shows what a supplier's new-request WhatsApp looks like for that service.
- **Primary action:** 'Close'
- **Data shown:** Title e.g. 'Hotels — sample message'. A fixed block of text (1105-1112): '🧾 New request — MavensFly', 'Ref: MF-REQ-20260813-0001', 'Service: Hotels', '(requirement lines from the request — the same values the sheet row carries)', 'Please update the quotation against this Request Number in your assigned Google Sheet. — Vendor name'.
- **Actions available:**
  - 'Close' (1117-1119)
- **Loading state:** n/a (hardcoded text).
- **Empty state:** n/a
- **Error state:** n/a
- **Feedback after actions:** n/a
- **Destructive actions:** None.
- **Forms:** None.
- **Narrow width (~390px):** `dialogWidth(context, 380)`; text wraps.
- **Design system:** AlertDialog, AppType.bodySmall.
- **Ratings:** loading n/a · empty n/a · error n/a · feedback n/a · confirms destructive n/a · narrow ok · design system old

### G07-S8 New procurement request

- **Where:** `lib/features/procurement/new_request_dialog.dart:26` (dialog; sidebar section: Procurement Desk)
- **Reached from:** Procurement Desk toolbar button 'New request' (lib/features/admin/admin_hotel_desk.dart:2292-2313)
- **Who:** No gate on the button. The write is `hotelRequests` create, which firestore.rules:283 allows for anyone
- **Purpose:** Desk staff type up a supplier request for a walk-in, phone or WhatsApp customer; it gets an MF-REQ number, is sent to suppliers and is copied into Leads & CRM.
- **Primary action:** 'Raise request'
- **Data shown:** Title 'New procurement request'. Fixed fields, then the per-service fields from `intakeFields` (lib/features/procurement/request_intake.dart:32-198): Hotels 12 fields, Air tickets 13, Transport & Ziyarat 8, Umrah 14, Hajj 10, Visas 10, Tours & holidays 12, Group tickets 12. Footer note (397-401): 'Customer details stay INTERNAL: they reach the Central Leads register and this desk only. Vendor sheets carry the requirement, never the person.'
- **Actions available:**
  - Dropdown 'Service': 'Hotels', 'Air tickets', 'Transport & Ziyarat', 'Umrah', 'Hajj', 'Visas', 'Tours & holidays', 'Group tickets' (276-284); changing it swaps the field list below
  - Dropdown 'Campaign (optional)' with '— no campaign —' and the published marketing pages, helper 'A campaign lead rides the campaign's own vendor routing, not the plain service panel' (285-302); only shown when campaigns exist
  - Text fields 'Customer name', 'Phone / WhatsApp', 'Email' (304-325)
  - Dropdown 'Lead source': 'Desk', 'WhatsApp', 'Phone', 'Walk-in' (329-342)
  - Dropdown 'Lead destination': 'Register + vendors', 'Register only' (346-360) -> `routing.vendors` 'auto' / 'none'
  - One text field per intake field, e.g. for Air tickets: 'From', 'To', 'Trip type', 'Departure', 'Return (if any)', 'Cabin', 'Adults', 'Children', 'Infants', 'Airline preference', 'Baggage needs', 'Refundable?', 'Special requests' (364-394)
  - Calendar icon button 'Pick a date' on fields flagged as dates (384-390): Material date picker, writes YYYY-MM-DD
  - 'Cancel' (408-410)
  - 'Raise request' / 'Saving…' (411-414): allocates the number in a `counters` transaction, adds the `hotelRequests` document, sets `hotelRequestStatus/<number>`, starts the `inquiries` write without waiting, closes and shows a snackbar
- **Loading state:** Button label changes to 'Saving…' and is disabled (412-413). 'Cancel' stays enabled during the save.
- **Empty state:** n/a
- **Error state:** Snackbar 'Could not save: <exception>' (261-262), dialog stays open. The Leads & CRM copy failing is meant to show '<number> was raised, but did NOT reach Leads & CRM: <exception>' (243-244) but the dialog has normally closed by then, so the `mounted` check (241) drops it.
- **Feedback after actions:** Snackbar after closing: '<number> raised — it lands on the Central register and fans out to the Air tickets suppliers now.' or '<number> recorded on the Central Leads register — no vendor was contacted.' (250-256).
- **Destructive actions:** None. Clicking outside the dialog or pressing Escape throws away everything typed without asking.
- **Forms:** One rule on submit: 'Fill in at least one field first.' (129-132), which looks only at the service fields. No required markers; customer name, phone and email are optional and unchecked. One inline warning: a date field that is not YYYY-MM-DD shows 'Use the calendar, or type 2026-09-01 — this will not be saved as a date' (78-86, 383). Counts, yes/no answers and choices are free text with the options in the hint.
- **Narrow width (~390px):** `width: 460` fixed (273), the only dialog in this group that does not use `dialogWidth`; the AlertDialog squeezes it to ~260px on a phone. Two-up Rows that cannot wrap: 'Phone / WhatsApp' + 'Email' (309-325) and 'Lead source' + 'Lead destination' (327-362), where the dropdown text 'Register + vendors' has ~120px.
- **Design system:** No design tokens at all: default Material AlertDialog, `isDense` fields, one raw `TextStyle(fontSize: 11.5)` (401). Neither palette is imported.
- **Ratings:** loading n/a · empty n/a · error raw · feedback snackbar · confirms destructive n/a · narrow risky · design system old

### G07-S9 'To suppliers' and 'To customer' status labels

- **Where:** `lib/features/admin/request_state.dart:55` (widget; sidebar section: Procurement Desk)
- **Reached from:** Columns 'To suppliers' and 'To customer' of the REQUESTS table (lib/features/admin/admin_hotel_desk.dart:2800-2830), where the reason is a tooltip on the pill, and the row's quick view (lib/features/admin/admin_hotel_desk.dart:2716-2741), where the same reason is printed in words; G05 audits the table itself (corrected on verification: the quick view was missing)
- **Who:** procurement.view: whoever can open the Procurement Desk (lib/features/admin/admin_dashboard.dart:163-164)
- **Purpose:** Turns a request's delivery facts into a short status label, a colour tone, a sort rank and an explanation sentence.
- **Primary action:** none — unclear
- **Data shown:** 'To suppliers' (55-113): 'NO VENDOR MATCHED' (bad), 'PIPELINE OFF' (quiet), 'HELD' (warn), 'DELIVERY FAILED' (bad), 'DELIVERED 3' (good), 'DELIVERED 0' (warn), 'NOT SENT' (quiet). 'To customer' (121-158): '—' (nothing attempted), 'EMAIL FAILED', 'WHATSAPP FAILED', 'EMAIL + WHATSAPP FAILED' (bad), 'EMAILED', 'WHATSAPP', 'EMAILED + WHATSAPP' (good). Each has a `detail` sentence used as a tooltip, e.g. 'The fan-out ran and not one configured vendor matched this service. Add or tick a vendor, then send.' (61-62), 'Held — missing: check-in, rooms. Fill them, then send.' (79-80), 'The fan-out ran but no supplier sheet accepted the row. Fix the endpoint or token, then resend.' (92-93).
- **Actions available:**
  - None (display only; the column sorts by `rank`)
- **Loading state:** n/a
- **Empty state:** A dash '—' when no customer delivery has been attempted (125).
- **Error state:** Failure states carry the server's own error text in the tooltip and in the quick view: 'Email failed: <error>' (140-141).
- **Feedback after actions:** n/a
- **Destructive actions:** None.
- **Forms:** None.
- **Narrow width (~390px):** Pure text; the desk gives each column a fixed 150px (lib/features/admin/admin_hotel_desk.dart:2803, 2817). Not assessed here.
- **Design system:** No styling in this file; the desk colours the tone.
- **Ratings:** loading n/a · empty n/a · error n/a · feedback n/a · confirms destructive n/a · narrow unknown · design system old

### G07-S10 Vendor WhatsApp Templates

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:68` (section; sidebar section: Vendor WA Templates)
- **Reached from:** Sidebar item 'Vendor WA Templates' (lib/features/admin/admin_dashboard.dart:237-239)
- **Who:** procurement.manage
- **Purpose:** The list of approved WhatsApp message templates used for supplier messages, with a check of which service and event has one and whether Meta has approved it.
- **Primary action:** 'Register template'
- **Data shown:** Title 'Vendor WhatsApp Templates', subtitle 'Approved Meta/Twilio templates for supplier messages. Database-driven: register a Content SID here and the very next request uses it.' (547-552). Coverage panel (590-640): either 'Every service has a live template for every event — supplier notifications ride approved templates end to end.' or 'COVERAGE — 3 of 8 events have a gap. An uncovered event falls back to free-form text, which Meta delivers only inside a 24h chat session and silently drops otherwise.' with one line per gap ('· New request — missing for Hotels, Visas') and 'Registered but NOT confirmed Meta-approved: … Press "Validate all".' Test panel (642-671): 'Test messages are built from a real sample request for this service, through the same code a live send uses.' Panel 'TEMPLATE VARIABLES — the fixed contract' (673-699) explaining {{1}}, {{2}}, {{3}}. Then one bordered row per template: name, pill 'ACTIVE' or 'DISABLED — sends blocked', a second pill 'META-APPROVED' / 'AWAITING META APPROVAL' / 'REJECTED BY META' / 'SID NOT FOUND' / 'CHECK FAILED' / 'NOT VALIDATED' (751-763), a line 'All services · New request · HXabcd…1234', and in red 'Meta says: <reason>' (798).
- **Actions available:**
  - 'Create missing templates' / 'Creating…' (559-569): gateway action `createWaTemplates`; snackbar 'Created 3 templates, 2 already covered. Meta approval usually lands within minutes — press Validate to check.' / 'Nothing to create — every event already has an enabled template.' / 'Created 1, failed: reminder: <error>' / 'Create failed: <error>'
  - 'Validate all' / 'Checking…' (571-580): gateway action `validateWaTemplates`; snackbar 'All 8 templates are Meta-approved and will deliver.' or '5 of 8 approved. Not delivering: reminder: pending, …'
  - 'Register template' (582-586): opens S11
  - Dropdown 'Test as service' (655-669): which service's sample the row Test and Preview use
  - Row icon, tooltip 'Preview — what the variables resolve to' (807-812): opens S12
  - Row icon, tooltip 'Validate against Twilio — does the SID exist and is it Meta-approved?' (813-827): gateway action `validateWaTemplate`; snackbar 'Template is live: SID found and Meta-approved (en).' etc.
  - Row icon, tooltip 'Copy Content SID' (828-836): clipboard; snackbar 'SID copied.'
  - Row icon, tooltip 'Send a test to the CEO WhatsApp' (837-849): gateway action `testWaTemplate` with the chosen service; snackbar 'Sent as Air Tickets — Twilio accepted it (SID SM…). {{3}} = …' or 'Test failed: <error>'
  - Row icon, tooltip 'Edit' (850-854): opens S11 filled in
  - Row icon, tooltip 'Delete' (855-879): opens S13, then deletes the `vendorWaTemplates` document
- **Loading state:** Shared skeleton via AsyncSection until the first snapshot (494-501). The two page buttons show a small spinner and 'Creating…' / 'Checking…'; the row Validate and Test icons turn into a 16px spinner.
- **Empty state:** A panel with grey text: 'Nothing registered yet. Approve a template in Twilio Console › Content Template Builder, then press "Register template" and paste its HX… SID.' (701-710).
- **Error state:** Load: AsyncSection's 'Could not load the WhatsApp templates' with 'Try again'. Actions: snackbars that relay the server text, e.g. 'Validation failed: <error>' (133-134). Delete has no error handling (874-877).
- **Feedback after actions:** Snackbars for every action, some of them long multi-item reports. Delete shows nothing; the row just disappears.
- **Destructive actions:** Delete confirms (S13). 'Send a test' sends a real WhatsApp to the CEO number without asking, which is acceptable for a test but is one tap on an unlabelled icon.
- **Forms:** None on the page (see S11).
- **Narrow width (~390px):** Each template row is a Row of an `Expanded` column plus six IconButtons (807-879), about 288px of fixed controls; inside the column the name and two pills sit in a Row that cannot wrap (729-778). At 390px this overflows. The test panel pins the dropdown at `width: 200` (656) leaving ~90px for its sentence. The page is capped at `maxWidth: 860` (543).
- **Design system:** Older system: SectionToolbar, AdminPanel, StatusPill, AsyncSection, `cc.surface/line/gold700/success/error`, AppType with `copyWith(fontSize: 11.5/13.5)`.
- **Ratings:** loading skeleton · empty plain · error explained · feedback snackbar · confirms destructive yes · narrow breaks · design system old

### G07-S11 Register template / Edit template

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:338` (dialog; sidebar section: Vendor WA Templates)
- **Reached from:** Page button 'Register template' or the row icon 'Edit' on Vendor WhatsApp Templates (S10)
- **Who:** procurement.manage (firestore.rules:595-598)
- **Purpose:** Records an approved template's Twilio ID against a service and an event.
- **Primary action:** 'Save'
- **Data shown:** Title 'Register template' or 'Edit template' (352-354). Intro (361-367): 'The SID comes from Twilio Console › Content Template Builder, after Meta approves the template. Build the template body on the standard variables: {{1}} request number · {{2}} service · {{3}} requirement lines.'
- **Actions available:**
  - Text field 'Template name (for this list)' (369-373)
  - Text field 'Twilio Content SID (HX…)' (375-379)
  - Text field 'Language (as approved, e.g. en, ur)' (381-385)
  - Dropdown 'Service': 'All services', 'Hotels', 'Air Tickets', 'Transport', 'Umrah', 'Hajj', 'Visas', 'Tours', 'Group Tickets' (389-402)
  - Dropdown 'Event': 'New request', 'Vendor reminder', 'Quotation received', 'Quotation approved', 'Request updated', 'Request cancelled', 'Booking required', 'Payment received — issue now' (406-417; list at 37-50)
  - Switch 'Enabled' with 'Disabled = sends for this service/event are BLOCKED with a visible error, not sent free-form' (420-428)
  - 'Cancel' (433-435)
  - 'Save' (436-481): adds or merges the `vendorWaTemplates` document, closes, then asks the server to validate it without waiting (`validateWaTemplate`)
- **Loading state:** None; 'Save' has no busy state.
- **Empty state:** n/a
- **Error state:** The Firestore write (463, 466) has no try/catch: if it fails the dialog stays open and nothing is shown.
- **Feedback after actions:** Nothing at the moment of saving. Later, when the check returns: 'Saved — Meta-approved, this template will deliver.' / 'Saved. Meta has not approved it yet — it will be re-checked automatically every morning.' / 'Saved, but it will NOT deliver: <status>' (316-324). If the check itself fails, nothing (326-328).
- **Destructive actions:** Saving with 'Enabled' off blocks every supplier send for that service and event; no confirmation.
- **Forms:** One rule, on Save, as a snackbar behind the dialog: 'A Twilio Content SID starts with "HX" and is 34 characters.' (439-446; the code accepts 30 or more). Blank name becomes '<Event> template' (448-450). Language is free text. No check for a second template on the same service and event.
- **Narrow width (~390px):** `dialogWidth(context, 480)`; 'Service' and 'Event' are side by side in a Row (387-419), ~120px each on a phone, with labels as long as 'Payment received — issue now'.
- **Design system:** AlertDialog, AppType.bodySmall, AppSpace.
- **Ratings:** loading n/a · empty n/a · error silent · feedback snackbar · confirms destructive n/a · narrow risky · design system old

### G07-S12 Template preview

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:163` (dialog; sidebar section: Vendor WA Templates)
- **Reached from:** Row icon 'Preview — what the variables resolve to' on Vendor WhatsApp Templates (S10)
- **Who:** procurement.manage
- **Purpose:** Shows the three values the system would put into the template for a sample request of that service.
- **Primary action:** 'Close'
- **Data shown:** Title 'Template preview'. 'The message BODY lives in the approved Twilio template (SID HXabcd…1234). At send time the system fills its variables with:' then a grey box in a monospace font: '{{1}} = …', '{{2}} = …', '{{3}} = loading…' (204-209), then 'One line, separated by · — Meta rejects a variable containing a newline. No customer name, phone or email can appear: the variables are built from operational fields only.'
- **Actions available:**
  - 'Close' (223-225)
- **Loading state:** Text placeholders only: '…' and 'loading…' inside the box until the gateway answers.
- **Empty state:** n/a
- **Error state:** The exception is printed as the third value: '{{3}} = could not load: <exception>' (157-159); no retry.
- **Feedback after actions:** n/a
- **Destructive actions:** None.
- **Forms:** None.
- **Narrow width (~390px):** `dialogWidth(context, 440)`; text wraps.
- **Design system:** Raw `Color(0xFFF2F6FA)` (200) and `fontFamily: 'monospace'` (209), which is not one of the two bundled families.
- **Ratings:** loading none · empty n/a · error raw · feedback n/a · confirms destructive n/a · narrow ok · design system old

### G07-S13 Delete this template?

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:864` (dialog; sidebar section: Vendor WA Templates)
- **Reached from:** Row icon 'Delete' on Vendor WhatsApp Templates (S10)
- **Who:** procurement.manage
- **Purpose:** Confirms deleting one registered template.
- **Primary action:** 'Delete'
- **Data shown:** Title 'Delete this template?'. Message (866-872): '"flight · newRequest" loses its approved template — sends for that event fall back to free-form text, which WhatsApp drops outside the 24-hour window. Consider disabling it instead.' The quoted name is the raw service key and event id.
- **Actions available:**
  - 'Cancel'
  - 'Delete' (red, from `confirmDialog`, lib/features/admin/widgets/admin_ui.dart:715-741): deletes the `vendorWaTemplates` document (874-877)
- **Loading state:** n/a
- **Empty state:** n/a
- **Error state:** None: the delete is awaited with no try/catch.
- **Feedback after actions:** None; the row disappears when the stream updates.
- **Destructive actions:** This is the confirmation.
- **Forms:** None.
- **Narrow width (~390px):** Text only.
- **Design system:** Shared `confirmDialog` (older system, `cc.error` button).
- **Ratings:** loading n/a · empty n/a · error silent · feedback none · confirms destructive yes · narrow ok · design system old

### G07-S14 WhatsApp Templates

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:20` (section; sidebar section: WhatsApp Templates)
- **Reached from:** Sidebar item 'WhatsApp Templates' (lib/features/admin/admin_dashboard.dart:234-236)
- **Who:** Department.superAdmin (`_superOnly`)
- **Purpose:** The wording of the WhatsApp message staff receive for each of twenty kinds of event, each with an on/off switch and a live preview.
- **Primary action:** 'Save all templates'
- **Data shown:** Title 'WhatsApp Templates' with a count pill '20', subtitle 'The exact message Twilio sends for every event. Placeholders: {title} {body} {department} {by} {date}' (102-107). Twenty panels, one per entry of `kNotificationEvents`: 'New lead received', 'Google Sheet leads imported', 'Lead / customer assigned', … 'Everything else'. Each shows the label, a pill with the internal id ('lead', 'sheet', 'groupTicket', 'general' …), the text 'Send on WhatsApp' with a switch, a reset icon, a four-line editor labelled 'Template' and a green preview bubble filled with sample values ('New lead: Ahmed Raza', 'Sales Department', '10 Jul, 8:30 pm').
- **Actions available:**
  - 'Reset all to defaults' (109-132): confirm S15, then every editor returns to the default wording and every switch to on (not saved until Save)
  - 'Save all templates' / 'Saving…' (133-138): `saveSettings('waTemplates', {events: …})`; snackbar 'Templates saved — Twilio uses them from the next notification.'
  - Switch next to 'Send on WhatsApp' per event (169-174)
  - Icon button, tooltip 'Reset this template' (175-181): replaces that editor's text with the default at once
  - Text field 'Template' per event (189-199); the preview updates as you type
- **Loading state:** A centred CircularProgressIndicator while the settings document loads (92-94).
- **Empty state:** n/a (always twenty panels).
- **Error state:** None for loading: if the read fails, `saved.value` is null and the page fills with default wording as though that were what is stored (91-96). None for saving: `_saveAll` has try/finally and no catch (57-77), so a failed save returns the button to 'Save all templates' and says nothing.
- **Feedback after actions:** Snackbar on a successful save only. No marker for unsaved edits.
- **Destructive actions:** 'Reset all to defaults' confirms. 'Reset this template' does not. Leaving the section with unsaved edits is not checked.
- **Forms:** No validation. A template left blank is saved as the default wording (62-64). Unknown placeholders are not flagged; they appear literally in the preview.
- **Narrow width (~390px):** The editor and preview stack on phones through `AdaptiveRow` (186). The panel header is a Row of the label, the id pill, 'Send on WhatsApp', a Switch and an IconButton (150-182); at 390px the label is squeezed to an ellipsis.
- **Design system:** Older system: SectionToolbar, AdminPanel, StatusPill, `cc.gold600` switch thumb; three raw colours for the bubble: `Color(0xFFE7FFDB)`, `Color(0xFFB8E6A6)`, `Color(0xFF1F2C34)` (207-223).
- **Ratings:** loading spinner · empty n/a · error silent · feedback snackbar · confirms destructive partial · narrow risky · design system old

### G07-S15 Reset all templates?

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:114` (dialog; sidebar section: WhatsApp Templates)
- **Reached from:** 'Reset all to defaults' on WhatsApp Templates (S14)
- **Who:** Department.superAdmin
- **Purpose:** Confirms returning all twenty messages to default wording.
- **Primary action:** 'Reset all'
- **Data shown:** Title 'Reset all templates?'. Message (117-119): 'Every template below reverts to its default wording. Your edits are lost when you save afterwards. This cannot be undone.'
- **Actions available:**
  - 'Cancel'
  - 'Reset all' (red): resets the editors locally (123-128)
- **Loading state:** n/a
- **Empty state:** n/a
- **Error state:** n/a
- **Feedback after actions:** None beyond the editors changing behind the dialog.
- **Destructive actions:** This is the confirmation.
- **Forms:** None.
- **Narrow width (~390px):** Text only.
- **Design system:** Shared `confirmDialog`.
- **Ratings:** loading n/a · empty n/a · error n/a · feedback none · confirms destructive yes · narrow ok · design system old

### G07-S16 Twilio / WhatsApp Setup

- **Where:** `lib/features/admin/admin_twilio.dart:23` (section; sidebar section: Twilio / WhatsApp Setup)
- **Reached from:** Sidebar item 'Twilio / WhatsApp Setup' (lib/features/admin/admin_dashboard.dart:240-242)
- **Who:** Department.superAdmin (`_superOnly`)
- **Purpose:** Where the owner stores the WhatsApp provider's account details and the sending number, sends a test message and reads a setup guide.
- **Primary action:** 'Save to secure vault'
- **Data shown:** Title 'Twilio / WhatsApp Setup', subtitle 'Connect the company WhatsApp channel — everything is configured here, nothing on the command line.', and a status pill 'configured · SID …1a2b' (green) or 'not configured' (red) (190-202). When configured, a panel: 'WhatsApp is armed via whatsapp:+92…. Saving new values below replaces the stored credentials. For security, saved credentials are never shown again — the vault is write-only.' (215-221). Panel 'CREDENTIALS' with four fields. Panel 'SETUP GUIDE' with six numbered steps (321-341) and the note 'Message wording per event: MANAGE › WhatsApp Templates. Channel on/off switches: Settings › WhatsApp & Push Notifications.' (364-369).
- **Actions available:**
  - 'Send test message' / 'Sending…' (223-229, only when configured): gateway action `testWhatsApp`; result printed under the sentence in green or red: 'Sent — Twilio accepted it (SID SM…, HTTP 201). Check the CEO WhatsApp.' or 'Failed: <error>' (235-242)
  - Text field 'Account SID (starts with AC…)' (262-266)
  - Masked text field 'Auth Token' (268-273); no reveal button
  - Text field 'WhatsApp sender', hint 'whatsapp:+92…', helper either 'Currently <sender> — leave blank to KEEP it. Typing a different sender asks for confirmation before switching.' or the first-time guidance (275-290)
  - Text field 'CEO WhatsApp number (receives every event)', hint '+92 300 1234567' (292-299)
  - 'Save to secure vault' / 'Saving…' (301-307): `saveSecret('twilio', …)` then `saveSettings('notifications', …)`; clears the three credential fields; snackbar 'Twilio saved to the secure vault — WhatsApp is armed. Use "Send test message" to verify.'
- **Loading state:** None. While settings/notifications is loading the page already shows the red 'not configured' pill and hides the test panel (174-178).
- **Empty state:** n/a ('not configured' is the unconfigured state).
- **Error state:** Load errors are not shown (same as loading: 'not configured'). Save: snackbar 'Save failed: <exception>' (132). Test: inline 'Failed: <server text>' (157-158).
- **Feedback after actions:** Snackbar for validation and save; inline text for the test result.
- **Destructive actions:** Changing the sending number asks first (S17). Replacing the account SID and token does not.
- **Forms:** Checked on Save only, each as a snackbar: 'The Account SID should start with "AC" (from the Twilio Console dashboard).' (58-61), 'That Auth Token looks too short — copy it from the Twilio Console (click the eye icon to reveal).' (63-66), 'Enter the WhatsApp sender (e.g. whatsapp:+9230… for your approved business number).' (74-77). Both the SID and the token must be typed again for ANY save, including one that only changes the CEO number. The CEO number has no format check and is only written when not blank (120-121). No required markers.
- **Narrow width (~390px):** Page capped at `maxWidth: 760`. The status panel is a Row of an icon, `Expanded` text and the 'Send test message' button (210-230): on a phone the sentence gets ~80px. Fields are full width and fine.
- **Design system:** Older system: SectionToolbar (with a StatusPill passed as an 'action'), AdminPanel, AppType.eyebrow in `cc.gold600`, CircleAvatar step numbers in `cc.gold100/gold700`.
- **Ratings:** loading none · empty n/a · error raw · feedback mixed · confirms destructive yes · narrow risky · design system old

### G07-S17 Change the WhatsApp sender?

- **Where:** `lib/features/admin/admin_twilio.dart:83` (dialog; sidebar section: Twilio / WhatsApp Setup)
- **Reached from:** 'Save to secure vault' on Twilio / WhatsApp Setup (S16) when the typed sender differs from the stored one
- **Who:** Department.superAdmin
- **Purpose:** Shows the current and the new sending number before switching.
- **Primary action:** 'Change sender'
- **Data shown:** Title 'Change the WhatsApp sender?'. Body (87-90): 'Currently sending as: <old>', 'You are about to switch to: <new>', 'Every vendor and customer WhatsApp will come from the new number.'
- **Actions available:**
  - 'Keep current' (92-94): returns false; the whole save is abandoned (101)
  - 'Change sender' (95-97): the save continues
- **Loading state:** n/a
- **Empty state:** n/a
- **Error state:** n/a
- **Feedback after actions:** None after 'Keep current'.
- **Destructive actions:** This is the confirmation.
- **Forms:** None.
- **Narrow width (~390px):** Text only.
- **Design system:** Plain AlertDialog, default FilledButton.
- **Ratings:** loading n/a · empty n/a · error n/a · feedback none · confirms destructive yes · narrow ok · design system old

### G07-S18 Notification events

- **Where:** `lib/features/admin/admin_notify_matrix.dart:36` (dialog; sidebar section: Settings)
- **Reached from:** Button 'Event & channel matrix' in the 'WhatsApp & Push Notifications' card of Settings (lib/features/admin/admin_settings.dart:575-579)
- **Who:** Department.superAdmin (Settings is `_superOnly`; the write is settings/notifications)
- **Purpose:** The owner's table of every notification the business sends: how urgent it is, which channels it may use and whether it is on at all.
- **Primary action:** 'Save'
- **Data shown:** Heading 'Notification events' with 'What the business notifies about, and on which channel. Staff can switch a channel off for themselves — never back on.' (90-96). A gold note when a channel is off company-wide: 'WhatsApp and Push are switched off for everything in the settings card above. These ticks will take effect when it is switched back on.' (116-123). Groups in capitals ('LEADS', 'PROCUREMENT', …) and one bordered row per event: label ('New lead received'), a small grey line with the audience and reason ('The owning department · A lead nobody answers is the most expensive thing this business produces…'), a priority dropdown, four tick boxes labelled 'In-app', 'WhatsApp', 'Push', 'Email' above each box, and a switch labelled 'On'. Footer: '3 event(s) overridden. Anything not touched follows the built-in default, so a future change to that default still reaches you.' (150-155).
- **Actions available:**
  - Close icon, top right (100-103); no tooltip
  - Priority dropdown per row: 'urgent', 'high', 'normal', 'low' (213-231)
  - Tick boxes 'WhatsApp', 'Push', 'Email' per row (233-250); 'In-app' is shown ticked and can never be changed
  - Switch 'On' per row (251-262); off disables that row's other controls
  - Text button 'Reset all to defaults' (157-162): clears every override in the dialog at once; it only reaches the stored settings if Save is then pressed with nothing overridden (G07-P93)
  - 'Save' (164-168): `saveSettings('notifications', {events: …})` through `runGuarded`; snackbar 'Saved. It applies to the next notification sent, including any still queued.'; the dialog stays open
- **Loading state:** None. Until settings/notifications arrives the table shows the built-in defaults as if they were the saved policy (59-67).
- **Empty state:** n/a (the catalogue is constant).
- **Error state:** A load failure looks the same as loading. Save: red snackbar 'Changing notification policy needs settings permission.' for a permission refusal, otherwise 'Failed: <exception>' (lib/features/admin/widgets/admin_ui.dart:762-774).
- **Feedback after actions:** Snackbar on the page behind a dialog that is 86% of the screen height. 'Save' is disabled while saving but its label does not change.
- **Destructive actions:** 'Reset all to defaults' does not confirm. Closing with the X or by clicking outside discards changes without asking.
- **Forms:** No free-text inputs.
- **Narrow width (~390px):** Each row is a Row with fixed pieces: `width: 108` priority (212), four `width: 70` channels (235) and `width: 74` for the switch (252): 462px before the label gets anything, in a dialog that is about 342px wide on a phone. It overflows.
- **Design system:** Older system: plain Dialog, AdminPanel rows, AppType with `copyWith(fontSize: 9.5/10.5/13)`, raw `TextStyle(fontSize: 11.5)` in the dropdown, `cc.gold600/gold700/error/ink500/textTertiary`.
- **Ratings:** loading none · empty n/a · error raw · feedback snackbar · confirms destructive no · narrow breaks · design system old

### G07-S19 My notifications

- **Where:** `lib/features/admin/admin_notify_matrix.dart:294` (dialog; sidebar section: Shell)
- **Reached from:** Bell icon in the top bar, then the tune icon with tooltip 'What I get notified about' in the 'Notifications' dialog (lib/features/admin/admin_dashboard.dart:622-629)
- **Who:** Any signed-in staff member, for their own staff/<email> document
- **Purpose:** Each member of staff switches WhatsApp or push off for the events they do not want.
- **Primary action:** 'Save'
- **Data shown:** Title 'My notifications'. 'Switch off what you do not want. You cannot switch on a channel the admin has disabled — those are shown greyed.' (337-340). A status line: 'WhatsApp goes to +92… (verified).' or, in gold, 'Your mobile number is not verified, so you will receive no WhatsApp at all. Ask an admin to verify it under User Management.' (349-353). Then the same grouped event list as S18 with two tick boxes per row, each followed by its label 'WhatsApp' / 'Push'.
- **Actions available:**
  - Tick boxes 'WhatsApp' and 'Push' per event (396-419); disabled when the admin has that channel off
  - 'Close' (376-378)
  - 'Save' (379-382): merges `{notify: {events: …}}` into staff/<email> through `runGuarded`; snackbar 'Saved.'; then closes
- **Loading state:** None; ticks show the defaults until the preferences arrive.
- **Empty state:** n/a
- **Error state:** Red snackbar 'Your account could not save its own preferences.' for a permission refusal, otherwise 'Failed: <exception>'. The dialog closes either way (434-437). With no email on the account, Save does nothing and says nothing (425).
- **Feedback after actions:** Snackbar 'Saved.'
- **Destructive actions:** None.
- **Forms:** No free-text inputs.
- **Narrow width (~390px):** `dialogWidth(context, 620)`. Each row keeps two `width: 92` columns (398), leaving ~75px for the event name on a phone, so names wrap over several lines.
- **Design system:** Older system: AlertDialog, AppType.bodySmall with `copyWith(fontSize: 12.5/10.5)`, `cc.success/gold700`.
- **Ratings:** loading none · empty n/a · error explained · feedback snackbar · confirms destructive n/a · narrow risky · design system old

### G07-S20 Date picker (opened by 'Pick a date') [added on verification]

- **Where:** `lib/features/procurement/new_request_dialog.dart:91` (dialog; sidebar section: Procurement Desk)
- **Reached from:** Calendar icon with tooltip 'Pick a date' inside every date field of New procurement request (S8), lines 384-390
- **Who:** Same as S8: no gate
- **Purpose:** Flutter's stock Material calendar (`showDatePicker`). Picks one date and writes it into the field as YYYY-MM-DD (100-105).
- **Primary action:** 'OK' (the framework's own label; no text for this dialog exists in the repo)
- **Data shown:** A month calendar opening on the date already in the field, or today. Range allowed: 1 January of last year to 1 January three years ahead (96-97).
- **Actions available:**
  - Pick a day, change month or year, switch to typed entry (all framework behaviour)
  - Cancel: returns nothing and the field is left as it was (99)
  - OK: writes the date and re-runs the inline warning (100-105)
- **Loading state:** n/a
- **Empty state:** n/a
- **Error state:** n/a (a typed date outside the range is refused by the framework's own message)
- **Feedback after actions:** The field shows the chosen date at once.
- **Destructive actions:** None.
- **Forms:** One date. Check-in and check-out, or departure and return, are picked in two separate visits; nothing stops a return before the departure.
- **Narrow width (~390px):** The stock picker lays itself out for phones.
- **Design system:** Neither system: the default Material theme, with no DatePickerTheme from either token set.
- **Ratings:** loading n/a · empty n/a · error n/a · feedback inline · confirms destructive n/a · narrow ok · design system old

### Skim files: what they put on screen

- `lib/features/procurement/request_intake.dart` supplies every label and hint of the New request form (covered under G07-S8) and `requestSummaryLine`, the one-line request summary on desk cards ('Makkah · 5-star · 20 Sep › 25 Sep · 2 rooms · 6 guests', or 'No details yet', lines 261-307). Field labels double as the text suppliers read: `composeRequirements` joins 'Label: value' pairs with ' | ' (411-420), so renaming a label changes the supplier sheet.
- `lib/features/procurement/quote_comparison.dart` supplies the sentences on the quote comparison (audited as a screen in G05/G06): 'Supplier says not available', 'Partly quoted — a passenger fare is still blank', 'No rate given', 'Quoted in SAR — not ranked against the PKR quotes; convert before comparing', 'Well below the others — check the room type and meal plan', 'Well above the others — check what is included', 'This rate has expired', 'First quote from this supplier', 'The only quote received — there is nothing to compare it with', 'No margin — this would be sold at the supplier's own rate', 'Cheapest for the customer', 'PKR 4,000 more than the cheapest, but accepted 80% of the time' (154-285). These are plain and good; keep the wording.
- `lib/features/procurement/desk_metrics.dart` has no user-facing strings; it computes the desk KPI figures (the KPI strip itself is G05's).
- `lib/features/procurement/vendor_copy.dart` builds the tab-separated 'Copy for vendor sheets' line (number, hotel or city, dates, rooms, guests, meal plan, notes) and by design never includes customer name, phone or email; test/vendor_copy_test.dart enforces that.

## UX problems

97 problems after verification: 1 blocker, 51 major, 45 minor (the auditor wrote 90: 8 blocker, 47 major, 35 minor). G07-P91 to G07-P97 were added on verification and sit at the end of this section.

### G07-P1 · major · error-state · G07-S8 (severity corrected: was blocker)

- **Where:** `lib/features/procurement/new_request_dialog.dart:244`
- **Quote:** `'Leads & CRM: $e')));`
- **What staff experience:** The dialog closes itself (line 249) straight after starting the Leads & CRM copy without waiting for it. If that copy fails once the dialog has gone, the warning 'was raised, but did NOT reach Leads & CRM' is dropped: it is only shown `if (mounted)` (line 241), and a closed dialog is no longer mounted (it would appear only if the failure came back during the short closing animation). Nobody is told: the request is on the desk but the lead never appears in Leads & CRM.
- **Fix:** Report the outcome from the desk page, not from the closed dialog: a persistent notice 'Raised MF-REQ-… but it is missing from Leads & CRM — Retry'.
- **Verification:** severity corrected: was blocker. `inquiries` accepts a create from anyone (firestore.rules:849), so the copy can only fail on a connection fault in the second after the request itself saved. Rare, but silent when it happens. The remark about a missing global error handler was dropped: the error is caught by `onError` (line 240), it is the message that is lost.

### G07-P2 · major · error-state · G07-S8

- **Where:** `lib/features/procurement/new_request_dialog.dart:203`
- **Quote:** `await db.collection('hotelRequestStatus').doc(number).set({`
- **What staff experience:** The request is saved in two steps. If the second step fails after the first worked, staff see 'Could not save: …' with the form still open; pressing 'Raise request' again creates a second request with a new number while the first has already gone to suppliers.
- **Fix:** After the first write succeeds, treat the request as raised: close with its number and show any follow-up failure as a warning, never as 'Could not save'.

### G07-P3 · major · form-validation · G07-S8

- **Where:** `lib/features/procurement/request_intake.dart:76`
- **Quote:** `IntakeField('dates', 'Date(s)', hint: '2026-09-01'),`
- **What staff experience:** Transport's 'Date(s)' field shows a date hint but has no calendar button and no warning, because only fields flagged `date: true` get them. Typing '1 Sept' saves a request with no date (the typed-field writer at line 378 drops what it cannot parse), so it is missing from every date sort and reminder; this is the silent failure the dialog's own comments say was fixed for other services. 'Names deadline' (Group tickets, line 191) also shows a date hint with no calendar; it is never stored as a date at all, only passed to the supplier as typed.
- **Fix:** Give every date-like field a date or date-range picker and the same inline warning.
- **Verification:** corrected: 'Names deadline' is not 'the same' as 'Date(s)'. No typed date is ever written from it (lib/features/procurement/request_intake.dart:371-376); it only lacks the picker.

### G07-P4 · major · form-validation · G07-S8

- **Where:** `lib/features/procurement/new_request_dialog.dart:131`
- **Quote:** `content: Text('Fill in at least one field first.')));`
- **What staff experience:** The only check is that one service field is filled. Nothing is marked required, a request can be raised with no customer name, phone or email, and the fields the owner made compulsory in 'Services registry' are not shown, so the request is raised and then sits on the desk as 'HELD' for a reason the form could have caught.
- **Fix:** Mark required fields (customer name, a phone or an email, and the service's compulsory fields from the registry) and check them inline before the button enables.

### G07-P5 · major · responsive · G07-S8

- **Where:** `lib/features/procurement/new_request_dialog.dart:273`
- **Quote:** `width: 460,`
- **What staff experience:** This is the only dialog in the group with a hard-coded width. On a phone the two side-by-side pairs ('Phone / WhatsApp' + 'Email', 'Lead source' + 'Lead destination') get about 120px each, the dropdown text 'Register + vendors' does not fit, and a 14-field Umrah form scrolls inside a small box.
- **Fix:** Full-screen sheet on phones, single column, sticky action bar.

### G07-P6 · major · label-jargon · G07-S8

- **Where:** `lib/features/procurement/new_request_dialog.dart:353`
- **Quote:** `child: Text('Register + vendors')),`
- **What staff experience:** 'Lead destination' offers 'Register + vendors' or 'Register only', and success reads '… lands on the Central register and fans out to the Air tickets suppliers now.' A travel agent does not know what the register is or what fanning out means.
- **Fix:** Ask 'Send to suppliers now?' with 'Yes, ask suppliers for prices' / 'No, just record the enquiry', and confirm with 'Request MF-REQ-… created and sent to Air ticket suppliers.'

### G07-P7 · major · destructive-confirm · G07-S8

- **Where:** `lib/features/admin/admin_hotel_desk.dart:2298`
- **Quote:** `showDialog<void>(`
- **What staff experience:** The dialog opens with the default dismiss behaviour: one click outside it, or Escape, discards up to 17 typed fields (Umrah: 14 service fields plus name, phone and email) and four dropdown choices with no question. The same is true of every settings dialog in this group (there is no `barrierDismissible: false` anywhere in these files).
- **Fix:** Ask 'Discard this request?' when there are typed values; do the same for the settings forms.
- **Verification:** corrected: the field count was given as nineteen; the code builds 17 text fields at most.

### G07-P8 · minor · error-state · G07-S8

- **Where:** `lib/features/procurement/new_request_dialog.dart:262`
- **Quote:** `.showSnackBar(SnackBar(content: Text('Could not save: $e')));`
- **What staff experience:** A failed save shows the database's own exception text after 'Could not save:'.
- **Fix:** Say what happened and what to do ('Could not reach the server. Your entries are still here — try again.').

### G07-P9 · minor · form-validation · G07-S8

- **Where:** `lib/features/procurement/request_intake.dart:66`
- **Quote:** `IntakeField('refundable', 'Refundable?', hint: 'yes / no'),`
- **What staff experience:** Yes/no answers, trip type, cabin, urgency, entry type and all the head counts are free-text boxes with the choices written in the hint ('yes / no', 'one-way / return / multi'). Whatever is typed, including typos, goes to the supplier's sheet.
- **Fix:** Use choice chips, dropdowns and number steppers; keep the stored values and keys the same.

### G07-P10 · minor · consistency · G07-S8

- **Where:** `lib/features/procurement/new_request_dialog.dart:271`
- **Quote:** `title: const Text('New procurement request'),`
- **What staff experience:** The button that opens it says 'New request', the title says 'New procurement request' and the action says 'Raise request': three names for one thing.
- **Fix:** One name everywhere: 'New request' as button, title and 'Create request' as the action.

### G07-P11 · minor · feedback · G07-S8

- **Where:** `lib/features/procurement/new_request_dialog.dart:283`
- **Quote:** `onChanged: (v) => setState(() => _service = v ?? _service),`
- **What staff experience:** Changing 'Service' after typing replaces the field list. Values in fields the new service does not have vanish from view and are left out of the request, without a word.
- **Fix:** Keep 'Service' as the first step and, if it is changed later, say which entries will not carry over.

### G07-P12 · major · form-validation · G07-S5 (severity corrected: was blocker)

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:145`
- **Quote:** `double.tryParse(v) ?? 0,`
- **What staff experience:** 'Margin %' is a plain text box. Typing '10%' or '10,5' does not parse, and the margin for that service is saved as 0 with no error. A registry margin of 0 is ignored by the pricing rule (lib/data/models/margin.dart:206-210), so prices for that service quietly fall back to the 'Margins' panel rule or the house default instead of the figure the owner typed; only when neither exists does the quote comparison warn 'No margin — this would be sold at the supplier's own rate' (lib/features/procurement/quote_comparison.dart:261). 'Reply-by SLA (h)' fails the same quiet way (line 156): anything that does not parse becomes that service's default hours.
- **Fix:** A numeric field with a % suffix that refuses to save an invalid value and shows 'Enter a number, e.g. 10'.
- **Verification:** severity corrected: was blocker. The original text said the next quotation can go out at the supplier's own rate; the code falls back to the other margin rules first, and auto-send is 'Held visibly if no margin is configured' (line 1001). Still a pricing input changed without a word.

### G07-P13 · major · error-state · G07-S5 (severity corrected: was blocker)

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:65`
- **Quote:** `.doc('settings/serviceRegistry')`
- **What staff experience:** 'Services registry' and 'Vendor notification pipelines' read their settings before showing anything, with no error handling (lines 63-69 and 882-893). The hub has already closed, so if the read fails the owner presses 'Open' and nothing happens: no dialog, no message.
- **Fix:** Open the panel immediately with a loading state and show 'Could not load these settings — Try again' on failure.
- **Verification:** severity corrected: was blocker. It needs the settings read to fail; nothing is lost, and 'Settings' then 'Open' works again once the connection is back. The dead button with no message is real.

### G07-P14 · major · label-jargon · G07-S5

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:191`
- **Quote:** `label: Text(f, style: const TextStyle(fontSize: 11)),`
- **What staff experience:** The compulsory-field chips are labelled with internal field keys: 'hotelName', 'checkIn', 'mealPlan', 'tripType', 'makkahNights', 'seatsNeeded'. The same fields are called 'Area / Hotel name', 'Check-in', 'Meal plan' on the New request form.
- **Fix:** Label each chip with the field's on-screen name from the intake list.

### G07-P15 · major · consistency · G07-S5

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:38`
- **Quote:** `'transport': 'Transport & Ziyarat',`
- **What staff experience:** The eight services are named four different ways around this group: 'Air tickets', 'Transport & Ziyarat', 'Umrah packages', 'Tours & holidays' here; 'Umrah', 'Hajj' on the New request form (lib/features/procurement/new_request_dialog.dart:61-70); 'Air Tickets', 'Transport', 'Tours', 'Group Tickets' on the Vendor WhatsApp Templates page (lib/data/admin_api.dart:253-262); and 'Air Tickets', 'Tours & Holidays' on the desk's own filter chips (lib/data/models/procurement.dart:24-34). The 'Display name (optional)' field does not change any of them.
- **Fix:** One shared list of service names used by every screen.
- **Verification:** corrected: a fourth list (the desk filter chips) was missing from the count.

### G07-P16 · major · status-clarity · G07-S5

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:143`
- **Quote:** `labelText: 'Margin %', isDense: true),`
- **What staff experience:** There are two places to set a margin: this 'Margin %' and the separate 'Margins' panel. A rule in 'Margins' for the same service wins and this number is then ignored (lib/data/models/margin.dart:165-171, 206-215), but neither screen says so. An owner can change 'Margin %' here and see no change in prices.
- **Fix:** Show margins in one place; if both stay, show 'Overridden by the Margins rule for Hotels (12%)' next to the field.

### G07-P17 · minor · label-jargon · G07-S5

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:106`
- **Quote:** `'One row per service. Disabled = no fan-out and hidden '`
- **What staff experience:** The intro and labels are written in system terms: 'no fan-out', 'HOLDS the request', 'Reply-by SLA (h)', 'Vendor-facing note for this tab'.
- **Fix:** Plain wording: 'Off = requests for this service are not sent to suppliers', 'Suppliers should reply within (hours)', 'Note shown to suppliers'.

### G07-P18 · minor · status-clarity · G07-S5

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:144`
- **Quote:** `onChanged: (v) => state[e.key]!['marginPct'] =`
- **What staff experience:** The collapsed summary under each service ('margin 0.0% - reply-by 24h - PKR') does not refresh while typing, because the field updates the value without redrawing; it shows the old numbers until something else is touched.
- **Fix:** Summaries update as the fields change and read '10% margin · reply within 24 hours · PKR'.

### G07-P19 · blocker · error-state · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:302`
- **Quote:** `} catch (_) {/* offline: the snapshot (or empty) stands */}`
- **What staff experience:** If the settings cannot be read, the error is swallowed and the form opens with whatever snapshot the hub passed in, which is usually nothing (lib/features/admin/procurement_settings.dart:142-143): every field blank and every switch at its default, with no warning. 'Save' from there is not protected by the wipe-guard. The 'stored' token and Gateway URL the guard falls back to (lines 779-782) come from the same failed load, so they are blank too, and Save writes a blank token, a blank Gateway URL, a blank master sheet address, default switches and deleted quiet hours over the real settings.
- **Fix:** If the read fails, show an error with 'Try again' instead of an editable form.
- **Verification:** corrected: the original text said Save 'keeps the stored token and Gateway URL (lines 785-789)'. It keeps them only when the load worked; after a failed load the fallback values are empty strings. Severity stays blocker: this is the 13 August incident the file's own comment (lines 284-290) describes, still reachable through the swallowed error.

### G07-P20 · major · error-state · G07-S3 (severity corrected: was blocker)

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:761`
- **Quote:** `batch.update(d.reference, {'tokenOk': false});`
- **What staff experience:** After a rotation, 'Save' first marks every supplier as 'token not updated'. That step runs before the address check and outside the error handling (which starts at line 783). If it fails (connection, or more than 500 suppliers in the one batch), 'Save' does nothing and shows nothing. If the address then fails its check, staff read '… not saved.' although the supplier flags were already written.
- **Fix:** Validate first, then run all writes inside one guarded step with a visible saving state and a clear failure message.
- **Verification:** severity corrected: was blocker. It only bites after a rotation and only when that one write fails; pressing Save again recovers. The flags written before '… not saved.' are true in any case, because the token really has changed by then (G07-P21).

### G07-P21 · major · status-clarity · G07-S4

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:568`
- **Quote:** `'action': 'rotateToken',`
- **What staff experience:** Pressing 'Generate new token' changes the live password on the server at once (the server updates the Gateway and the stored setting in the same request). The confirmation says 'After saving:' and the pipeline form still offers 'Cancel', which suggests nothing is final yet. Pressing 'Cancel' leaves the new password live and skips the step that marks suppliers as needing an update.
- **Fix:** Make rotation its own finished action: confirm, show progress, then 'Password replaced' with the follow-up list; do not tie it to the form's Save.

### G07-P22 · major · status-clarity · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:417`
- **Quote:** `{'action': 'testGateway'});`
- **What staff experience:** The test button sits inside the address field and is enabled by what is typed there, but it sends no address: it tests the address and token already saved. An owner who pastes a new address and presses test reads 'Gateway reachable, token VALID.' about the old one.
- **Fix:** Label it 'Test saved connection', or disable it while the field differs from the saved value with 'Save first to test'.

### G07-P23 · major · label-jargon · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:391`
- **Quote:** `labelText: 'Sheet Gateway URL (.../exec)',`
- **What staff experience:** The dialog speaks to a developer: 'Sheet Gateway URL (.../exec)', 'Auto fan-out on new request', 'Must match SHARED_TOKEN in every sheet's Apps Script, exactly', 'The ONE company Apps Script Web App (tool/sheets/mavensfly-gateway.gs)', 'Fan-out cap - protects goodwill', 'pings'.
- **Fix:** Business wording with the technical name as secondary help: 'Supplier sheets connection address', 'Send new requests to suppliers automatically', 'Shared password'.

### G07-P24 · major · label-jargon · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:362`
- **Quote:** `'minutes. See docs/VENDOR-PIPELINE.md for the '`
- **What staff experience:** The intro sends the reader to 'docs/VENDOR-PIPELINE.md', a file in the code repository that staff cannot open, and says quotes are read back 'every 15 minutes' while the 'Pull frequency' control below defaults to 'Every 5 min'.
- **Fix:** Remove the file path (link a help page if one exists) and state the interval from the setting.

### G07-P25 · major · form-validation · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:794`
- **Quote:** `int.tryParse(maxVendors.text.trim()) ?? 5,`
- **What staff experience:** Number boxes accept anything and are corrected silently on Save: a mistyped 'Max vendors per request' becomes 5, 'Quote expiry' becomes 0, 'Wait before the WhatsApp (minutes)' becomes 15, a quiet hour of 25 becomes 1, one blank box of the quiet-hours pair deletes just that bound, and reminder hours that are not numbers are dropped. 'Internal WhatsApp number' is not checked at all. The owner is told 'Vendor pipeline settings saved.'
- **Fix:** Numeric inputs with ranges and inline errors; time pickers for quiet hours.
- **Verification:** corrected: a blank quiet-hours PAIR meaning 'no quiet hours' is the stated behaviour (helper at line 658), not a fault; the fault is the half-filled pair and the silent rewrites. The wait-minutes and phone fields were added.

### G07-P26 · minor · error-state · G07-S3 (severity corrected: was major)

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:832`
- **Quote:** `content: Text('$e')));`
- **What staff experience:** A failed save shows only the raw exception text in a red bar, with no sentence saying what failed or what to do.
- **Fix:** 'Could not save these settings. Nothing was changed. <reason in plain words>' with a Retry.
- **Verification:** severity corrected: was major. Same defect and same weight as G07-P8. The dialog stays open with everything typed, and a refused save already gets a full sentence from saveSettings (lib/features/admin/admin_providers.dart:1890-1894), shown with a 'Bad state:' prefix.

### G07-P27 · major · feedback · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:842`
- **Quote:** `child: const Text('Save'),`
- **What staff experience:** 'Save' in all three settings dialogs (also lines 274 and 1166) has no busy state: it stays enabled and unchanged while the writes run, so a second press writes again, and during the supplier batch nothing shows that work is happening.
- **Fix:** Disable the button and show 'Saving…' until the write finishes.

### G07-P28 · major · feedback · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:421`
- **Quote:** `ScaffoldMessenger.of(context)`
- **What staff experience:** Every message produced inside these dialogs is a snackbar on the page underneath the dialog: the connection test verdict, 'Token copied.', 'Gateway URL must be … - not saved.', 'Fill in at least one field first.', 'A Twilio Content SID starts with …', the notification 'Saved.' It appears dimmed at the bottom edge, behind tall dialogs, and is easy to miss (the Twilio page's own comment at lib/features/admin/admin_twilio.dart:231-234 records this). The eight files build 21 snackbars and call the `_snack` helper 17 times.
- **Fix:** Show validation next to the field and results inside the dialog or panel that caused them.

### G07-P29 · minor · perceived-performance · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:293`
- **Quote:** `final fresh = (await FirebaseFirestore.instance`
- **What staff experience:** After 'Open' the hub closes and the screen shows nothing while two documents are read; on a slow connection it looks as if the button did nothing.
- **Fix:** Show the panel at once with a skeleton.

### G07-P30 · minor · hierarchy · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:734`
- **Quote:** `'This starts sending real email on the next '`
- **What staff experience:** The warning for 'Email the customer when a rate is approved' is drawn at the very bottom of the scroll, below two more switches and their fields, so it is off screen when the switch is turned on.
- **Fix:** Put the warning directly under the switch it belongs to.

### G07-P31 · major · responsive · G07-S3

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:646`
- **Quote:** `labelText: 'Quiet from (hour 0–23, PKT)',`
- **What staff experience:** Two pairs of fields are fixed side by side. On a phone each gets about 120px: 'Quiet from (hour 0–23, PKT)', 'Max vendors per request' and their one-line helpers are cut off.
- **Fix:** Stack fields in one column below ~480px.

### G07-P32 · minor · consistency · G07-S4

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:534`
- **Quote:** `'A new token is generated NOW, but every '`
- **What staff experience:** The confirmation says every vendor sheet must have SHARED_TOKEN replaced by hand, while the address field's helper says everything goes through one company script, 'no per-vendor scripts' (line 402). The owner cannot tell whether rotating means one change or one per supplier.
- **Fix:** State the real consequence for the current setup in one sentence.

### G07-P33 · major · destructive-confirm · G07-S6

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:996`
- **Quote:** `('autoSendQuote', 'AUTO-SEND first quotation to '`
- **What staff experience:** The switch that lets the system approve the first usable supplier quote and deliver it to the customer with no human review is the sixth of six identical small switches inside an expandable row. It turns on with one tap and one 'Save', with no confirmation and no summary of which services now send automatically.
- **Fix:** Separate it visually, ask for confirmation naming the service and its margin, and show an 'Automatic' badge on that service.

### G07-P34 · minor · consistency · G07-S1 (severity corrected: was major)

- **Where:** `lib/features/admin/procurement_settings.dart:168`
- **Quote:** `'Auto-send an approved quotation without a desk click',`
- **What staff experience:** The hub describes the switch as sending 'an approved quotation', but the dialog says the quote 'is approved and delivered automatically' (lib/features/admin/vendor_pipeline_dialogs.dart:998-999). The hub wording hides that it also removes the approval step.
- **Fix:** Use the same accurate sentence in both places.
- **Verification:** severity corrected: was major. A one-line wording mismatch on an index card; the dialog it opens states the full effect before anything can be switched on. The missing confirmation is G07-P33.

### G07-P35 · major · form-validation · G07-S6

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:1055`
- **Quote:** `labelText: 'Custom (minutes)',`
- **What staff experience:** 'Reminder delay' (a dropdown) and 'Custom (minutes)' (a text box) both set the same number and do not update each other: choose '30 minutes' and the custom box still shows 5; type 45 and the dropdown still shows its old choice. Whichever was touched last is saved, and an invalid custom value is ignored without a message. Both stay editable while 'Fast reminder' is off.
- **Fix:** One control: a dropdown with an 'Other…' option that reveals a number field.
- **Verification:** corrected: added that the two delay controls ignore the 'Fast reminder' switch above them.

### G07-P36 · major · consistency · G07-S6

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:993`
- **Quote:** `('reminderEnabled', 'Fast reminder',`
- **What staff experience:** Supplier reminders are set in two dialogs with no link between them: 'Fast reminder' in minutes per service here, and 'Chase suppliers who do not reply' with 'Remind after (hours)' in Vendor pipeline (lines 700-718). The hub calls this one 'the fast fallback reminder'. An owner cannot see the whole reminder schedule in one place.
- **Fix:** One 'Supplier reminders' section showing both the first nudge and the later chases.

### G07-P37 · major · status-clarity · G07-S7

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:1106`
- **Quote:** `'Ref: MF-REQ-20260813-0001\n'`
- **What staff experience:** 'Preview' shows a fixed text that is the same for every service apart from its name, even when an approved template (with different wording) will be sent, and even when WhatsApp is switched off for that service. The Vendor WhatsApp Templates page asks the server for the real values; this one does not.
- **Fix:** Use the server preview and say whether a template or free text will be used.

### G07-P38 · minor · label-jargon · G07-S6

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:936`
- **Quote:** `return 'no template — free-form fallback';`
- **What staff experience:** Row summaries read 'templates: new + reminder', 'no template — free-form fallback', 'sheet OFF · WhatsApp OFF'; switches are named 'Vendor WhatsApp (master)' and 'Quotation-received ping'.
- **Fix:** Plain status text: 'Approved WhatsApp template: yes / no (plain text will be used)'.

### G07-P39 · minor · feedback · G07-S6

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:1068`
- **Quote:** `label: const Text('Test',`
- **What staff experience:** 'Test' sends a real WhatsApp to the owner's phone with no busy state, exists only for services that have a template, and reports 'Test sent to the CEO WhatsApp.' in a snackbar behind the dialog. It sends no service with the request (lines 1073-1076), so when the row's template is an 'All services' one the message carries the air-ticket sample whichever service row was pressed (server/app.js:1738).
- **Fix:** Busy state on the button and the result printed beside it.
- **Verification:** corrected: added the wrong-sample case, confirmed in the server handler.

### G07-P40 · minor · status-clarity · G07-S6

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:1149`
- **Quote:** `'pipelineUpdatedAt': stamp,`
- **What staff experience:** Every save stamps all eight services with the same time, so the 'updated 2026-11-30' note under each service changes even for services nobody touched.
- **Fix:** Only show 'updated' for services whose settings actually changed.

### G07-P41 · major · navigation-dead-end · G07-S1

- **Where:** `lib/features/admin/procurement_settings.dart:300`
- **Quote:** `Navigator.pop(context);`
- **What staff experience:** 'Open' closes the hub before opening the chosen panel, and 'Save' or 'Cancel' there drops the owner back on the desk. Checking two panels means: Settings, Open, Cancel, Settings, Open again.
- **Fix:** A settings page with the panels as sections, so moving between them is one click.

### G07-P42 · major · hierarchy · G07-S1

- **Where:** `lib/features/admin/procurement_settings.dart:303`
- **Quote:** `child: const Text('Open', style: TextStyle(fontSize: 12)),`
- **What staff experience:** The dialog titled 'Procurement settings' contains no settings: it is a list of five 'Open' buttons, three dark and two outlined, for panels of equal standing, under a tab called 'Where things live'.
- **Fix:** Replace the index with the settings themselves; no competing buttons.

### G07-P43 · major · status-clarity · G07-S2

- **Where:** `lib/features/admin/procurement_settings.dart:197`
- **Quote:** `Tab(text: 'What the words mean'),`
- **What staff experience:** The only explanation of the status words the desk uses every day is a tab inside a dialog that only the super admin can open (the 'Settings' button is hidden for everyone else, lib/features/admin/admin_hotel_desk.dart:2200). The agents who meet 'QUOTATION SELECTED' and 'NEED BOOKING' cannot see what they mean.
- **Fix:** A 'Status guide' any desk user can open, linked from each status chip.

### G07-P44 · minor · label-jargon · G07-S2

- **Where:** `lib/features/admin/procurement_settings.dart:120`
- **Quote:** `('Quotation Sent', 'It has left the building.'),`
- **What staff experience:** Several definitions are quips rather than instructions: 'It has left the building.', 'The ball is with them.', 'It exists. Ticket or voucher issued.' They do not say what staff should do next.
- **Fix:** One plain sentence each: what it means and what to do.

### G07-P45 · minor · label-jargon · G07-S1

- **Where:** `lib/features/admin/procurement_settings.dart:154`
- **Quote:** `'Which fields a request MUST have before it fans out',`
- **What staff experience:** The bullets use 'fans out', 'The reply-by SLA', 'The Sheet Gateway URL and shared token', 'Arm the fast fallback reminder'.
- **Fix:** Rewrite in the desk's own words.

### G07-P46 · minor · consistency · G07-S1

- **Where:** `lib/features/admin/procurement_settings.dart:152`
- **Quote:** `'Rename what a service is called on documents',`
- **What staff experience:** The hub says the display name changes what a service is called 'on documents'; the field's own help says 'Shown to staff and vendors instead of the built-in name' (lib/features/admin/vendor_pipeline_dialogs.dart:220-221). Staff cannot tell where the name will change.
- **Fix:** One accurate description of where the name appears.

### G07-P47 · major · label-jargon · G07-S9

- **Where:** `lib/features/admin/request_state.dart:61`
- **Quote:** `detail: 'The fan-out ran and not one configured vendor matched '`
- **What staff experience:** The reasons behind 'HELD', 'NO VENDOR MATCHED' and 'DELIVERY FAILED' are written in system terms ('The fan-out ran and not one configured vendor matched this service', 'no supplier sheet accepted the row', 'Fix the endpoint or token') and the labels are all capitals. In the table the reason sits behind a tooltip on the pill (lib/features/admin/admin_hotel_desk.dart:2808-2811), which on a touch screen needs a long press; the same sentences are printed in full in the row's quick view (lib/features/admin/admin_hotel_desk.dart:2731-2741).
- **Fix:** Plain-word reasons with the next step as a button; the badge opens the same explanation on tap.
- **Verification:** corrected: the original text said the reasons 'exist only as a hover tooltip, which a phone or tablet cannot show'. The desk's quick view prints them, with a code comment saying the tooltip was the old board's mistake. The jargon and the capitals stand.

### G07-P48 · minor · status-clarity · G07-S9

- **Where:** `lib/features/admin/request_state.dart:125`
- **Quote:** `return const RequestState('—', RequestTone.quiet, 3,`
- **What staff experience:** 'To customer' shows a bare dash when nothing has been sent, and 'WHATSAPP' on its own when a WhatsApp was sent, beside 'EMAILED'.
- **Fix:** 'Not sent yet' and 'WhatsApp sent' (display wording only; the pinned label values can stay as sort keys).

### G07-P49 · major · error-state · G07-S11 (severity corrected: was blocker)

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:463`
- **Quote:** `id = (await col.add(doc)).id;`
- **What staff experience:** 'Save' writes to the database with no error handling and no busy state. If the write fails, the dialog stays open and nothing is shown; the manager cannot tell whether the template was registered.
- **Fix:** Guard the write, show 'Saving…', and print the failure in the dialog.
- **Verification:** severity corrected: was blocker. The page and the write share one right, procurement.manage (lib/features/admin/admin_dashboard.dart:238, firestore.rules:597), so this only fails on a connection fault, and the dialog stays open with the entries intact.

### G07-P50 · minor · feedback · G07-S11 (severity corrected: was major)

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:327`
- **Quote:** `// The save succeeded; only the check did not.`
- **What staff experience:** A successful save closes the dialog and says nothing. The only message arrives seconds later when the approval check returns, and if that check fails the error is swallowed, so there is never a 'Saved'.
- **Fix:** Say 'Template saved' at once, then update the row's status when the check returns.
- **Verification:** severity corrected: was major. The new or changed row appears in the list behind the dialog at once, which is a visible result; what is missing is the word 'Saved'.

### G07-P51 · major · responsive · G07-S10

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:737`
- **Quote:** `: 'DISABLED — sends blocked',`
- **What staff experience:** Each row puts the name and two status pills in a line that cannot wrap, next to six icon buttons (about 288px). On a phone there are ~40px left for the name and pills, so the row overflows; on a desktop a long name with 'DISABLED — sends blocked' and 'AWAITING META APPROVAL' can also run out of room.
- **Fix:** A table on desktop with one status column and a row menu; cards on phones.

### G07-P52 · major · hierarchy · G07-S10

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:808`
- **Quote:** `tooltip: 'Preview — what the variables resolve to',`
- **What staff experience:** Six unlabelled 16px icons per row (preview, validate, copy, test, edit, delete) can only be told apart by hovering. One of them sends a real WhatsApp to the owner immediately; it sits between 'copy' and 'edit'.
- **Fix:** Keep one visible action ('Check') and move the rest into a labelled row menu.

### G07-P53 · major · label-jargon · G07-S10

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:678`
- **Quote:** `Text('TEMPLATE VARIABLES — the fixed contract',`
- **What staff experience:** The page is written for a developer although it is given to procurement managers: 'Database-driven: register a Content SID', 'TEMPLATE VARIABLES — the fixed contract', '{{1}} {{2}} {{3}}', 'free-form text … 24h chat session', and results such as 'Twilio accepted it (SID SM…). {{3}} = …'.
- **Fix:** Lead with what matters to the desk ('Suppliers will receive these messages' / 'These messages may not be delivered') and keep the technical reference in a collapsed 'For setup' section.

### G07-P54 · major · status-clarity · G07-S10

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:736`
- **Quote:** `? 'ACTIVE'`
- **What staff experience:** Two pills sit side by side and can disagree: a green 'ACTIVE' next to a red 'REJECTED BY META' or 'SID NOT FOUND', or a grey 'NOT VALIDATED'. Staff read 'ACTIVE' as 'working'.
- **Fix:** One combined status per row: 'Delivering', 'Waiting for approval', 'Rejected', 'Not found', 'Switched off', 'Not checked yet'.

### G07-P55 · major · form-validation · G07-S11

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:443`
- **Quote:** `'A Twilio Content SID starts with "HX" '`
- **What staff experience:** The single check appears as a snackbar behind the dialog and says the ID 'is 34 characters' while the code accepts 30 or more. Language is free text, and a second template for the same service and event is accepted without warning, so which one is used is anyone's guess.
- **Fix:** Inline error under the field with the true rule, a language dropdown, and a warning when the pair is already covered.

### G07-P56 · minor · error-state · G07-S13 (severity corrected: was major)

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:877`
- **Quote:** `.delete();`
- **What staff experience:** The delete has no error handling and no confirmation message: on success the row quietly disappears, on failure nothing happens at all.
- **Fix:** 'Template deleted' on success; an explained error on failure.
- **Verification:** severity corrected: was major. The row leaving the list is the success signal and a row that stays shows the failure; what is missing is the wording.

### G07-P57 · minor · label-jargon · G07-S13

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:868`
- **Quote:** `'loses its approved template — sends '`
- **What staff experience:** The confirmation names the template by internal keys, for example '"flight · newRequest"', or '" · newRequest"' for an all-services template, while the row calls it 'Air Tickets · New request'. It then advises 'Consider disabling it instead', although a disabled template blocks sending altogether (line 425).
- **Fix:** Name it as the row does and explain the difference between deleting and switching off.

### G07-P58 · minor · feedback · G07-S10

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:256`
- **Quote:** `: '$approved of $checked approved. Not delivering: '`
- **What staff experience:** 'Validate all' and 'Create missing templates' return a list (which events are not delivering, which failed and why) as one long snackbar that disappears after a few seconds.
- **Fix:** Show the result as a panel on the page that stays until dismissed.

### G07-P59 · minor · empty-state · G07-S10

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:705`
- **Quote:** `'Nothing registered yet. Approve a template in '`
- **What staff experience:** The empty list is a line of grey text that sends the manager to the Twilio Console first and does not mention 'Create missing templates', the button two panels above that does the job in one press; meanwhile the coverage panel reports a gap for every event.
- **Fix:** A designed empty state with 'Create the standard templates' as its main button.

### G07-P60 · minor · consistency · G07-S10

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:548`
- **Quote:** `title: 'Vendor WhatsApp Templates',`
- **What staff experience:** The sidebar calls this 'Vendor WA Templates' (lib/features/admin/admin_dashboard.dart:237) and the page 'Vendor WhatsApp Templates'; the sibling page is 'WhatsApp Templates' with nothing to say it is for staff messages.
- **Fix:** 'Supplier message templates' and 'Staff message templates' in both the menu and the page titles.

### G07-P61 · minor · responsive · G07-S10

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:656`
- **Quote:** `width: 200,`
- **What staff experience:** The 'Test as service' panel fixes its dropdown at 200px in a row, leaving about 90px for a 20-word sentence on a phone.
- **Fix:** Stack the sentence above the dropdown on narrow screens.

### G07-P62 · minor · error-state · G07-S12

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:158`
- **Quote:** `_previewVars = {'3': 'could not load: $e'};`
- **What staff experience:** If the preview cannot be fetched, the exception text is printed as the third value and the first two stay as '…' for good; there is no retry.
- **Fix:** A normal error state with 'Try again'.

### G07-P63 · major · error-state · G07-S14 (severity corrected: was blocker)

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:95`
- **Quote:** `_loadFrom(saved.value);`
- **What staff experience:** Only 'still loading' is handled. If the stored templates fail to load, the page fills every editor with the default wording and every switch on, exactly as if that were what is saved, with no error. A 'Save all templates' from that state would replace the real wording with the defaults.
- **Fix:** Show 'Could not load the templates — Try again' and keep the editors locked until the real values arrive.
- **Verification:** severity corrected: was blocker. The stream only errors when the read is refused or the connection is broken, and the save needs the same access and connection, so the overwrite needs a read that fails and a write that then succeeds. The everyday harm is the false 'this is what is saved' picture.

### G07-P64 · major · error-state · G07-S14 (severity corrected: was blocker)

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:75`
- **Quote:** `} finally {`
- **What staff experience:** `_saveAll` has a try with a finally and no catch. When the save fails, the button goes back from 'Saving…' to 'Save all templates' and nothing is shown; the owner believes twenty edited messages were saved.
- **Fix:** Catch the failure and show it in place; keep an 'unsaved changes' marker until a save succeeds.
- **Verification:** severity corrected: was blocker. Only the owner can open this page and the write fails only on a refused or broken connection; the edits stay in the editors, so a second Save recovers them. The harm is believing a failed save landed.

### G07-P65 · major · label-jargon · G07-S14

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:160`
- **Quote:** `StatusPill( e.id,`
- **What staff experience:** Next to each event name is a coloured pill showing the internal id: 'lead', 'sheet', 'groupTicket', 'general'. Green or grey is the only sign of on or off. It looks like a status and reads like a code.
- **Fix:** Drop the id; show 'On' / 'Off' beside the switch.

### G07-P66 · major · feedback · G07-S14

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:198`
- **Quote:** `onChanged: (_) => setState(() {}),`
- **What staff experience:** Twenty editors share one 'Save all templates' button at the top of a long page, nothing marks which messages were edited, and choosing another sidebar section discards every unsaved edit without asking (the console has no per-section address and the section is rebuilt). The Twilio form behaves the same.
- **Fix:** A sticky 'Unsaved changes' bar with Save and Discard, and a leave-page check.

### G07-P67 · major · consistency · G07-S14

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:167`
- **Quote:** `Text('Send on WhatsApp',`
- **What staff experience:** Whether an event sends a WhatsApp is decided in three places with different event lists: this switch (20 kinds, ids like 'lead'), the 'WhatsApp' tick in 'Notification events' (catalogue ids like 'lead.new'), and the master switch and mute chips in Settings. 'New lead received' appears in two of them. Nothing says which one wins.
- **Fix:** One notifications area where wording and on/off per channel live together; if the two lists must remain, each row links to the other and shows the effective result.

### G07-P68 · minor · destructive-confirm · G07-S14

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:176`
- **Quote:** `tooltip: 'Reset this template',`
- **What staff experience:** The per-message reset icon replaces the text immediately with no confirmation and no undo, while 'Reset all to defaults' asks first.
- **Fix:** An 'Undo' action after a single reset.

### G07-P69 · minor · form-validation · G07-S14

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:62`
- **Quote:** `'template': _controllers[e.id]!.text.trim().isEmpty`
- **What staff experience:** Clearing a message and saving does not save it blank: the default wording is stored instead, without notice. A mistyped placeholder such as '{name}' is not flagged and would be sent as typed.
- **Fix:** Say 'Empty messages use the standard wording' under the field and highlight unknown placeholders.

### G07-P70 · minor · responsive · G07-S14

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:171`
- **Quote:** `activeThumbColor: cc.gold600,`
- **What staff experience:** Each panel header is one row holding the name, the id pill, the text 'Send on WhatsApp', a switch and a reset icon. On a phone the name is squeezed to a few characters and an ellipsis.
- **Fix:** Name on its own line; the switch and menu below it on narrow screens.

### G07-P71 · minor · label-jargon · G07-S15

- **Where:** `lib/features/admin/admin_whatsapp_templates.dart:118`
- **Quote:** `'default wording. Your edits are lost when you '`
- **What staff experience:** The confirmation says 'Your edits are lost when you save afterwards. This cannot be undone.' Two sentences that contradict each other: nothing is lost until Save is pressed.
- **Fix:** 'All 20 messages go back to the standard wording. Nothing is saved until you press Save.'

### G07-P72 · major · form-validation · G07-S16

- **Where:** `lib/features/admin/admin_twilio.dart:58`
- **Quote:** `if (!sid.startsWith('AC') || sid.length < 30) {`
- **What staff experience:** Every save demands the Account SID and the Auth Token again, because saved credentials can never be shown. Changing only the 'CEO WhatsApp number' or the sender therefore needs both secrets to hand. The same CEO number is also editable in Settings under a different label, 'CEO WhatsApp number (always notified)' (lib/features/admin/admin_settings.dart:567).
- **Fix:** Separate cards with their own Save: 'Account details' (replace both), 'Sending number', 'Owner's WhatsApp number'; the last one in a single place.

### G07-P73 · major · status-clarity · G07-S16

- **Where:** `lib/features/admin/admin_twilio.dart:176`
- **Quote:** `final configured = settings['twilioConfigured'] == true;`
- **What staff experience:** While the settings are loading, and whenever they fail to load, the page shows the red pill 'not configured' and hides the test panel. A working setup looks broken until the data arrives, or for good if it does not.
- **Fix:** A 'Checking…' state and an explained error, separate from 'Not connected'.

### G07-P74 · major · status-clarity · G07-S16

- **Where:** `lib/features/admin/admin_twilio.dart:216`
- **Quote:** `'WhatsApp is armed via $fromDisplay. Saving '`
- **What staff experience:** 'WhatsApp is armed' and the green pill only mean that credentials were saved once. The company-wide WhatsApp switch in Settings is not consulted (and saving here deliberately does not turn it on, lines 122-124), so the page can say 'armed' while every WhatsApp is switched off.
- **Fix:** Status reads from both: 'Connected — WhatsApp is switched off in Settings' with a link.

### G07-P75 · minor · form-validation · G07-S16 (severity corrected: was major)

- **Where:** `lib/features/admin/admin_twilio.dart:64`
- **Quote:** `_snack('That Auth Token looks too short — copy it from the '`
- **What staff experience:** All checks run only on 'Save to secure vault' and each is a snackbar, one at a time. No field is marked required or shows its own error, and the CEO number is not checked at all.
- **Fix:** Inline validation per field, with the button disabled until the form is valid.
- **Verification:** severity corrected: was major. This is a page, not a dialog, so the snackbars are in plain view, and each one says exactly what is wrong; the gap is that they are not inline and come one at a time.

### G07-P76 · major · error-state · G07-S16

- **Where:** `lib/features/admin/admin_twilio.dart:132`
- **Quote:** `_snack('Save failed: $e');`
- **What staff experience:** Saving is two writes: the credentials, then the status markers. If the second fails, staff read 'Save failed: <raw exception>' although the credentials were already replaced, and the page keeps showing the old SID ending.
- **Fix:** Report each step ('Account details saved; status could not be updated — Retry') in plain words.

### G07-P77 · minor · status-clarity · G07-S17

- **Where:** `lib/features/admin/admin_twilio.dart:94`
- **Quote:** `child: const Text('Keep current')),`
- **What staff experience:** 'Keep current' reads as 'keep the old number and carry on', but it cancels the whole save, including a new SID, token or CEO number typed in the same form, and shows nothing afterwards.
- **Fix:** Label it 'Cancel', or save the rest and say 'Saved. Sending number unchanged.'

### G07-P78 · minor · label-jargon · G07-S16

- **Where:** `lib/features/admin/admin_twilio.dart:334`
- **Quote:** `'One-time prerequisite: the Firebase project must '`
- **What staff experience:** The setup guide addresses a developer ('the Firebase project must be on the Blaze plan', 'It deploys automatically with the next code push') and stays on the page permanently, below the form, even when everything is configured.
- **Fix:** Collapse it behind 'How to set this up' and keep only the steps the owner performs.

### G07-P79 · minor · responsive · G07-S16

- **Where:** `lib/features/admin/admin_twilio.dart:228`
- **Quote:** `: 'Send test message'),`
- **What staff experience:** The status sentence shares a row with the 'Send test message' button. On a phone the 27-word sentence is left about 80px and becomes a tall ribbon of text.
- **Fix:** Stack the button under the sentence on narrow screens.

### G07-P80 · major · responsive · G07-S18

- **Where:** `lib/features/admin/admin_notify_matrix.dart:212`
- **Quote:** `width: 108,`
- **What staff experience:** Every row carries 462px of fixed-width controls (priority 108, four channels at 70, switch 74) in a line that cannot wrap, inside a dialog that is about 342px wide on a phone. The matrix cannot be used at 390px.
- **Fix:** A table on desktop; one card per event with labelled toggles on phones.

### G07-P81 · major · accessibility-contrast · G07-S18

- **Where:** `lib/features/admin/admin_notify_matrix.dart:240`
- **Quote:** `.copyWith(fontSize: 9.5)),`
- **What staff experience:** The channel names are repeated above every tick box at 9.5px in the lightest grey, and the 'who is told' line is 10.5px, instead of one readable header row.
- **Fix:** A sticky header row at normal text size; nothing below 12px.

### G07-P82 · major · destructive-confirm · G07-S18

- **Where:** `lib/features/admin/admin_notify_matrix.dart:160`
- **Quote:** `: () => setState(_events.clear),`
- **What staff experience:** 'Reset all to defaults' sits beside 'Save' and clears every override at once with no confirmation. Closing with the X or a click outside throws away changes without asking, and after 'Save' the dialog stays open with its only feedback a snackbar hidden behind it.
- **Fix:** Confirm the reset, warn on closing with unsaved changes, and show 'Saved' inside the panel.

### G07-P83 · minor · status-clarity · G07-S18 (severity corrected: was major)

- **Where:** `lib/features/admin/admin_notify_matrix.dart:60`
- **Quote:** `if (!_loaded && settings != null) {`
- **What staff experience:** Until the saved policy arrives, or if it never does, the table shows the built-in defaults as though they were the owner's choices; anything ticked in that moment is replaced when the real data lands. In practice the Settings page underneath is already holding the same stream open (lib/features/admin/admin_settings.dart:504), so the dialog nearly always opens with the saved policy. 'My notifications' has the same gap (lines 314-322) on a stream nothing opened beforehand.
- **Fix:** Skeleton rows while loading and an explained error with 'Try again'.
- **Verification:** severity corrected: was major. The page that opens this dialog has already loaded the same document. The 'My notifications' case was added.

### G07-P84 · minor · label-jargon · G07-S18

- **Where:** `lib/features/admin/admin_notify_matrix.dart:222`
- **Quote:** `child: Text(p,`
- **What staff experience:** The priority dropdown shows lower-case internal values 'urgent', 'high', 'normal', 'low' with no column heading and no hint of what priority changes.
- **Fix:** A 'Priority' column with capitalised options and a one-line explanation.

### G07-P85 · minor · consistency · G07-S18

- **Where:** `lib/features/admin/admin_notify_matrix.dart:90`
- **Quote:** `Text('Notification events', style: AppType.h2Page()),`
- **What staff experience:** The button that opens it is 'Event & channel matrix' (lib/features/admin/admin_settings.dart:577) and the dialog is titled 'Notification events'. Its note about channels being off refers to 'the settings card above' (line 120), which is behind the dialog.
- **Fix:** Same name on button and page; link to the switch by name.

### G07-P86 · minor · status-clarity · G07-S18

- **Where:** `lib/features/admin/admin_notify_matrix.dart:245`
- **Quote:** `onChanged: ch == 'inApp' || !enabled`
- **What staff experience:** The 'In-app' box is ticked and greyed on every row with nothing on screen to say it is always on. A row switched 'Off' unticks WhatsApp, Push and Email but still shows In-app ticked, because in-app alerts are never dropped (lib/data/models/notify_events.dart:274): 'Off' does not mean off, and nothing says so.
- **Fix:** Show 'Always' for in-app and label the switch for what it does ('WhatsApp, push and email').
- **Verification:** corrected: the original text said rows switched off 'keep showing ticked channels'. Only In-app stays ticked; the other three read unticked (lib/data/models/notify_events.dart:277).

### G07-P87 · minor · other · G07-S18

- **Where:** `lib/features/admin/admin_notify_matrix.dart:101`
- **Quote:** `icon: const Icon(Icons.close),`
- **What staff experience:** The close button is an icon with no tooltip or label, the only icon button in this group without one.
- **Fix:** Add 'Close'.

### G07-P88 · major · error-state · G07-S19

- **Where:** `lib/features/admin/admin_notify_matrix.dart:436`
- **Quote:** `if (context.mounted) Navigator.pop(context);`
- **What staff experience:** 'Save' closes the dialog whether or not the save worked: on failure the red message appears and the person's choices are gone. If the account has no email, 'Save' does nothing and says nothing (line 425).
- **Fix:** Close only on success; keep the choices and show the error in the dialog otherwise.

### G07-P89 · minor · responsive · G07-S19

- **Where:** `lib/features/admin/admin_notify_matrix.dart:398`
- **Quote:** `width: 92,`
- **What staff experience:** Each row keeps two 92px tick columns, leaving about 75px for the event name on a phone, so the 36 event names wrap over three or four lines each; the channel name is repeated on every row.
- **Fix:** One header row and compact toggles; or cards on phones.

### G07-P90 · minor · hierarchy · G07-S19

- **Where:** `lib/features/admin/admin_dashboard.dart:624`
- **Quote:** `tooltip: 'What I get notified about',`
- **What staff experience:** A person's own notification choices are reachable only through the bell, then a small unlabelled icon in the corner of the 'Notifications' dialog, whose tooltip ('What I get notified about') differs from the dialog's title ('My notifications').
- **Fix:** A 'My notifications' entry in the profile menu, same name everywhere.

### G07-P91 · major · status-clarity · G07-S8 [added on verification]

- **Where:** `lib/features/procurement/new_request_dialog.dart:254`
- **Quote:** `: '$number raised — it lands on the Central register '`
- **What staff experience:** The success message always says the request 'fans out to the Air tickets suppliers now'. The form reads none of the switches that can stop that: the master 'Vendor sheet pipeline' switch, 'Auto fan-out on new request', the service's own on/off, or the compulsory fields (no screen outside the settings dialog reads `pipelineEnabled`, `autoFanout` or the registry's `enabled`). A request that will sit on the desk as 'PIPELINE OFF', 'HELD' or 'NOT SENT' is announced to the agent as already sent to suppliers.
- **Fix:** Say only what is known: 'Request MF-REQ-… created.' and let the desk row show whether it went to suppliers; or read the switches first and say 'Created — waiting for a manual send'.

### G07-P92 · major · status-clarity · G07-S5 [added on verification]

- **Where:** `lib/features/admin/vendor_pipeline_dialogs.dart:106`
- **Quote:** `'One row per service. Disabled = no fan-out and hidden '`
- **What staff experience:** The intro promises that a switched-off service is 'hidden from the desk filter'. Nothing in the console reads that switch: the desk's filter chips come from a fixed list (lib/features/admin/admin_hotel_desk.dart:522-539) and the New request form offers all eight services from its own list (lib/features/procurement/new_request_dialog.dart:61-70). The only console reader of settings/serviceRegistry is the margin calculation (lib/features/admin/admin_hotel_desk.dart:171). So after the owner closes a service, agents can still pick it and raise requests, which then sit unsent.
- **Fix:** Hide or mark closed services in the New request form and the desk filter ('Hajj — closed'), or change the sentence to what really happens.

### G07-P93 · major · feedback · G07-S18 [added on verification]

- **Where:** `lib/features/admin/admin_notify_matrix.dart:282`
- **Quote:** `'events': _events,`
- **What staff experience:** 'Reset all to defaults' followed by any other change does not reset. Save writes the remaining overrides as a merge (lib/features/admin/admin_providers.dart:1888), which only adds or changes the events still in the list; the overrides that 'Reset' removed stay in the stored settings. The owner sees '1 event(s) overridden' and 'Saved.', and the old overrides are back the next time the dialog opens. The reset only sticks when Save is pressed with nothing overridden at all. For the same reason there is no way to put one event back to its default.
- **Fix:** Make reset a real, confirmed action that reports what it cleared, and add 'Back to default' per row; the redesign must send the cleared events explicitly rather than rely on a merge.

### G07-P94 · minor · status-clarity · G07-S10 [added on verification]

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:130`
- **Quote:** `: 'Validation: $status'`
- **What staff experience:** The per-row 'Validate' result still looks for the old status words 'valid' and 'unapproved' (lines 123-129). The server now answers 'approved', 'pending', 'rejected', 'missing' or 'error' (functions/wa-validate.js:50-58), so a healthy template reports 'Validation: approved', a waiting one 'Validation: pending' and a refused one 'Validation: rejected' with Meta's reason left out (the message reads `error`, the reason is in `rejectionReason`). 'Validate all' and the check after Save use the new words. Separately, the red line under a row always starts 'Meta says:' (line 798) even when the text is the system's own, such as 'Twilio is not configured'.
- **Fix:** One shared wording for every check result: 'Approved — will deliver', 'Waiting for Meta', 'Rejected: <reason>', 'Template ID not found', 'Could not check'.

### G07-P95 · minor · status-clarity · G07-S19 [added on verification]

- **Where:** `lib/features/admin/admin_notify_matrix.dart:351`
- **Quote:** `: 'Your mobile number is not verified, so you will '`
- **What staff experience:** The owner always reads 'Your mobile number is not verified, so you will receive no WhatsApp at all. Ask an admin to verify it under User Management.' The owner's sign-in has no staff record with a phone (it is built in code, lib/features/admin/admin_providers.dart:55-61), while the Twilio page says the CEO number 'receives every event' (lib/features/admin/admin_twilio.dart:296). The warning is wrong for the one person who cannot act on it.
- **Fix:** For the owner show 'WhatsApp goes to the CEO number set in WhatsApp connection' with a link.

### G07-P96 · minor · status-clarity · G07-S18 [added on verification]

- **Where:** `lib/features/admin/admin_notify_matrix.dart:70`
- **Quote:** `'whatsappEnabled': settings?['whatsappEnabled'] ?? true,`
- **What staff experience:** Settings has a company-wide 'Email notifications' switch (lib/features/admin/admin_settings.dart:559-561, saved as `emailEnabled`), but this dialog passes only the WhatsApp and Push switches to its tick logic (lines 68-72). With email switched off for everything, every 'Email' box here still shows ticked and the gold notice (lines 106-126) mentions only WhatsApp and Push.
- **Fix:** Read all three company-wide switches; grey the column and say 'Email is switched off in Settings'.

### G07-P97 · minor · destructive-confirm · G07-S10 [added on verification]

- **Where:** `lib/features/admin/admin_wa_vendor_templates.dart:568`
- **Quote:** `_creating ? 'Creating…' : 'Create missing templates'),`
- **What staff experience:** 'Create missing templates' creates a message template on the company's Twilio account for every event that has none and registers it here, in one click with no preview of what will be created and no confirmation. It is an outlined button beside 'Validate all', which only checks.
- **Fix:** Ask first, listing the events that will get a template ('Create 6 templates and send them to Meta for approval?').

## Business-logic flags (not UX fixes)

1. `lib/features/admin/vendor_pipeline_dialogs.dart:568` — 'Generate new token' calls the gateway action rotateToken immediately; the server changes the Gateway and settings/integrations.sheetToken in one request. The `tokenOk: false` marking of vendors happens only on a later 'Save' (751-764). **Why it looks odd:** Pressing 'Cancel' after rotating leaves the new token live and no vendor flagged. It may be intentional that rotation is atomic and independent of the form; the flagging step then looks misplaced.
2. `lib/features/admin/vendor_pipeline_dialogs.dart:756` — On Save after a rotation, every document in `vendors` is read and updated in a single Firestore batch, before the Gateway URL check and outside the try/catch. **Why it looks odd:** A batch is limited to 500 writes and a failure here is silent; but marking suppliers before saving may be deliberate ordering.
3. `lib/features/admin/vendor_pipeline_dialogs.dart:785` — Credential wipe-guard: a blank 'Sheet token' or blank Gateway URL never overwrites the stored value; `masterSheetWebhook` has no such guard and is written as typed, blank included. **Why it looks odd:** It means the Gateway URL can never be removed from this screen, and the master sheet address can be wiped by a blank form. The asymmetry may be intended (the comment says clearing is done 'deliberately via rotate'). Verified: the fallback values come from the dialog's own load (lines 779-782), so after a failed load they are blank and the guard protects nothing (G07-P19).
4. `lib/features/admin/vendor_pipeline_dialogs.dart:807` — Quiet hours are stored as `value % 24`; if either box is blank or not a number that field is deleted. **Why it looks odd:** Typing 24 stores 0 and typing 25 stores 1 without a message; a half-filled pair leaves one bound. Could be an intentional tolerance.
5. `lib/features/admin/vendor_pipeline_dialogs.dart:820` — 'Remind after (hours)' is saved as a list of the parts that parse as numbers; a blank box saves an empty list. The helper says 'Blank uses 24 and 72.' **Why it looks odd:** The default is applied by the server (functions/reminders.js), not by this screen, so the on-screen promise depends on code this form does not control.
6. `lib/features/admin/vendor_pipeline_dialogs.dart:331` — 'Pull frequency' accepts only 2, 5, 15, 30 or 60 and defaults to 5 when the stored value is missing or anything else. **Why it looks odd:** The intro text says quotes are read back 'every 15 minutes'. Either the copy or the default is out of date.
7. `lib/features/admin/vendor_pipeline_dialogs.dart:145` — 'Margin %' that does not parse is stored as 0; the registry margin is only used when it is above 0 and the Margins panel has no rule for that service (lib/data/models/margin.dart:206-215). **Why it looks odd:** Pricing math is a hard constraint. The precedence (vendor rule, then Margins service rule, then registry 'Margin %', then default) is intentional and tested; the UI simply does not show it. Do not change the math, only surface it.
8. `lib/features/admin/vendor_pipeline_dialogs.dart:996` — autoSendQuote: the server approves and delivers the first usable vendor quote with the service margin applied; 'Held visibly if no margin is configured'. **Why it looks odd:** Sending a customer price with no human review looks risky but is a stated business option, default off.
9. `lib/features/admin/vendor_pipeline_dialogs.dart:1149` — Saving the notification pipelines stamps every service with the same `pipelineUpdatedAt`, changed or not. **Why it looks odd:** Looks like a bug in the 'updated' note; may be meant as 'last time this board was saved'.
10. `lib/features/admin/vendor_pipeline_dialogs.dart:919` — Template coverage in the pipelines dialog counts a template as live when it is enabled and matches the event and the service (or has no service); it ignores whether Meta approved it. **Why it looks odd:** The Vendor WhatsApp Templates page separately tracks approval (admin_wa_vendor_templates.dart:516-521), so the two screens can disagree about 'has a template'.
11. `lib/features/admin/vendor_pipeline_dialogs.dart:270` — The failure message is 'Nothing was saved: <error>'. `saveSettings` writes the settings document and then an activity log entry (lib/features/admin/admin_providers.dart:1889-1899); an error from the log write surfaces through the same path. **Why it looks odd:** If only the log write fails, the settings were saved and the message is untrue. The log-after-write order may be deliberate.
12. `lib/features/procurement/new_request_dialog.dart:129` — A request can be raised when any one service field is filled; customer name, phone and email are optional. **Why it looks odd:** Looks like missing validation, but a desk may legitimately record a price enquiry before it has the customer's details.
13. `lib/features/procurement/new_request_dialog.dart:145` — The MF-REQ number is allocated in a `counters` transaction before the request document is written. **Why it looks odd:** If the write then fails, that number is used up and the day's sequence has a gap. Numbering is a hard constraint: leave as is.
14. `lib/features/procurement/new_request_dialog.dart:176` — 'Lead destination' writes `routing: {vendors: 'auto' | 'none'}`; 'none' records the lead and contacts no supplier. **Why it looks odd:** A request no supplier ever sees could look like a lost request; it is a deliberate option pinned by tool/rules/centrallead.test.mjs.
15. `lib/features/procurement/new_request_dialog.dart:184` — For every service except hotels, `hotelName` is filled with the composed sub-type label ('Return · Economy'), and both `country` and `city` are set to the destination string. **Why it looks odd:** Field names that do not match their content look wrong but are the documented shared request shape the supplier sheet reads.
16. `lib/features/procurement/new_request_dialog.dart:224` — The Leads & CRM copy (`inquiries`) is started without waiting and never undoes the request if it fails. **Why it looks odd:** Intentional ('a failure here must not un-raise it'); the reporting of that failure is what does not work (see problems).
17. `lib/features/procurement/request_intake.dart:378` — Transport stores its date from the free-text 'Date(s)' field only when it parses as an ISO date. **Why it looks odd:** 'Date(s)' may be meant to hold several dates or a range for the supplier, which is why it is not a date field; the cost is that the request has no date on the desk.
18. `lib/features/admin/admin_wa_vendor_templates.dart:439` — The template ID check accepts any value starting 'HX' with 30 or more characters; the message says 34 characters. **Why it looks odd:** Either the tolerance or the message is wrong.
19. `lib/features/admin/admin_wa_vendor_templates.dart:425` — A registered template that is switched off BLOCKS sends for its service and event; deleting it makes sends fall back to plain text. **Why it looks odd:** Disabling is harsher than deleting, yet the delete confirmation advises 'Consider disabling it instead' (871-872). The blocking rule is stated as intentional in the file header (11-13).
20. `lib/features/admin/admin_wa_vendor_templates.dart:316` — After a save, both 'approved' and the older 'valid' count as approved; 'pending' is reported as waiting; anything else as 'will NOT deliver'. **Why it looks odd:** Two spellings of one status look like drift but are kept for templates checked before a rename (752-755).
21. `lib/features/admin/admin_whatsapp_templates.dart:62` — A template saved blank is stored as the default wording. **Why it looks odd:** Could be read as ignoring the owner's edit; it prevents an empty WhatsApp being sent.
22. `lib/features/admin/admin_twilio.dart:117` — Saving credentials writes `twilioConfigured: true` but deliberately does not set `whatsappEnabled`. **Why it looks odd:** The page then says 'WhatsApp is armed' regardless of the company-wide switch; the separation itself is an intentional safety rule.
23. `lib/features/admin/admin_twilio.dart:120` — The CEO number is only written when the box is not blank, and only together with a full credential save. **Why it looks odd:** It cannot be cleared here; probably intentional so that the owner's number is never wiped by accident.
24. `lib/features/admin/admin_twilio.dart:71` — A typed sender has spaces removed and 'whatsapp:' put in front; a blank sender keeps the stored one. **Why it looks odd:** Silent rewriting of input, but it matches the provider's required format.
25. `lib/features/admin/admin_notify_matrix.dart:160` — 'Reset all to defaults' empties the local override map; Save then writes `events: <what is left>` with merge (lib/features/admin/admin_providers.dart:1888). **Why it looks odd:** Verified against Firestore's merge rule: an EMPTY map replaces the stored `events`, so reset-then-save works; a NON-empty map only adds or changes the events it names, so reset, change one thing, save leaves every old override in place (G07-P93). The stored shape must not change; the redesign has to clear removed events explicitly. (corrected on verification: the auditor left this open)
26. `lib/features/admin/admin_notify_matrix.dart:245` — In-app can never be switched off; staff can only switch channels off, never on; staff have no say over the Email channel (396). **Why it looks odd:** Reads like missing options; it is the stated rule ('the notification centre is the record') and test/notify_events_test.dart pins it.
27. `lib/features/admin/procurement_settings.dart:142` — The hub passes `r.read(integrationSettingsProvider).value` (a snapshot that is often null) to the Vendor pipeline dialog. **Why it looks odd:** Looks like the bug the 13 Aug fix describes; the dialog now reloads the document itself and uses the snapshot only as a fallback.
28. `lib/features/admin/admin_dashboard.dart:238` — Vendor WA Templates is open to anyone with procurement.manage, while WhatsApp Templates, Twilio setup and the procurement settings hub are super-admin only. **Why it looks odd:** Uneven gates across sibling messaging screens; they match firestore.rules (vendorWaTemplates write = procurement.manage, settings write = super admin).
29. `lib/features/admin/admin_wa_vendor_templates.dart:95` — The page's Test always sends `service: _testService`. The server picks `params.service || t.service || 'flight'` (server/app.js:1738), so the 'Test as service' picker overrides a template's own service. **Why it looks odd:** The server comment just above that line says the template's own service wins. A Hotels-only template tested with the picker on Air Tickets is sent a flight sample and reported as 'Sent as Air Tickets'. The payload is pinned by tool/rules/wavariables.test.mjs:204-205; leave the contract, decide which is intended. [added on verification]
30. `lib/features/admin/vendor_pipeline_dialogs.dart:1074` — The pipelines dialog's Test sends `testWaTemplate {templateId}` with no service, so the server uses the template's own service or, for an all-services template, 'flight'. **Why it looks odd:** Pressed on the Hotels row it can deliver an air-ticket sample. Same action, different payload from the templates page. [added on verification]
31. `lib/features/admin/vendor_pipeline_dialogs.dart:75` — The registry's per-service `enabled` and `name` are written here and read by the server (functions/service-registry.js:80). No console screen reads them. **Why it looks odd:** The dialog says a disabled service is 'hidden from the desk filter' and that the name is 'Shown to staff and vendors'. Either the console was meant to honour them or the sentences are out of date (G07-P92). [added on verification]
32. `lib/features/admin/admin_notify_matrix.dart:68` — Both notification dialogs build the policy they evaluate from `events`, `whatsappEnabled` and `pushEnabled` only; `emailEnabled` is left out, although notifyChannelLive and the server both honour it (lib/data/models/notify_events.dart:282, functions/notify-events.js:292). **Why it looks odd:** The file header says the screen 'cannot promise something the server will not do'; for email it can (G07-P96). [added on verification]
33. `lib/features/procurement/new_request_dialog.dart:254` — The success sentence promises an immediate fan-out whenever 'Lead destination' is 'Register + vendors'. **Why it looks odd:** Whether it fans out is decided on the server from settings this form never reads. The sentence may predate the master switch, auto fan-out and per-service switches (G07-P91). [added on verification]
34. `lib/features/admin/admin_notify_matrix.dart:328` — 'My notifications' takes the WhatsApp status line from the signed-in staff record's `phoneVerified`. The owner's record is built in code with no phone (lib/features/admin/admin_providers.dart:55-61). **Why it looks odd:** The owner is told they will receive no WhatsApp, while the owner's messages go to the separate CEO number (G07-P95). Whether the owner's own ticks in this dialog affect the CEO number is decided on the server and was not checked. [added on verification]

## Must-keep behaviours found here

- `lib/features/admin/procurement_settings.dart:1` — None of the named must-keep features (autosave drafts with restore, popup-guided quotation creation, validity indicator, list KPI strip, per-row Open/Edit/Download/Print/WhatsApp/Duplicate, voucher picker, Urdu/English print gate, PDF theme selection) lives in these eight files; the entries below are the behaviours here that tests or build guards pin.
- `lib/features/admin/procurement_settings.dart:65` — The two glossary lists must keep every backend status as a quoted string: tool/build/check_glossary.mjs fails the build if a vendor or customer status is missing from this file.
- `lib/features/admin/procurement_settings.dart:111` — Customer-tracker glossary (seven plain steps, no vendor stage).
- `lib/features/admin/procurement_settings.dart:211` — The hub opens child panels on the DESK's context after closing itself (fix for 'the button does nothing').
- `lib/features/admin/vendor_pipeline_dialogs.dart:291` — Vendor pipeline reloads settings/integrations and settings/procurement on every open so a stale snapshot can never be saved over real values.
- `lib/features/admin/vendor_pipeline_dialogs.dart:490` — Sheet token is masked by default, revealed on purpose, copied without being shown.
- `lib/features/admin/vendor_pipeline_dialogs.dart:529` — Rotating the token asks first and rotates both ends in one gateway call.
- `lib/features/admin/vendor_pipeline_dialogs.dart:776` — Credential wipe-guard: a blank token or Gateway URL never overwrites the stored one. It holds only when the open-time load succeeded (G07-P19); the redesign must keep the guard and close that hole, not remove it.
- `lib/features/admin/vendor_pipeline_dialogs.dart:826` — A failed settings save keeps the dialog open with everything typed ('must not LOOK like a save that landed').
- `lib/features/admin/vendor_pipeline_dialogs.dart:719` — First-time warning before customer emails start.
- `lib/features/admin/vendor_pipeline_dialogs.dart:930` — Sheet and WhatsApp switches are independent per service; template coverage is shown where the switch lives.
- `lib/features/procurement/new_request_dialog.dart:176` — New request: 'Lead source', 'Campaign (optional)', 'Lead destination' with 'Register only', and the document field `'routing': {'vendors': _destination}` are asserted by tool/rules/centrallead.test.mjs:285-291.
- `lib/features/procurement/new_request_dialog.dart:145` — New request numbers come from nextRequestNumber (format MF-REQ-YYYYMMDD-NNNN); numbering must not change.
- `lib/features/procurement/new_request_dialog.dart:78` — Date fields: calendar picker writing YYYY-MM-DD plus the inline warning for unparseable dates.
- `lib/features/procurement/new_request_dialog.dart:171` — Customer email is lower-cased before saving (ownership rule in firestore.rules compares it to the sign-in email).
- `lib/features/procurement/new_request_dialog.dart:224` — Every desk request also writes the Leads & CRM copy.
- `lib/features/procurement/new_request_dialog.dart:398` — The note that customer details never reach supplier sheets.
- `lib/features/procurement/request_intake.dart:32` — Intake field keys per service are checked against the vendor sheet columns by tool/build/check_intake.mjs and test/request_intake_test.dart.
- `lib/features/admin/request_state.dart:55` — Status labels, tones, ranks and the order of checks are pinned by test/request_state_test.dart ('NO VENDOR MATCHED', 'HELD', 'PIPELINE OFF', 'DELIVERY FAILED', 'DELIVERED n', 'NOT SENT', 'EMAILED + WHATSAPP', 'EMAIL FAILED', '—').
- `lib/features/admin/request_state.dart:164` — `requestNeedsAttention` is the single rule for 'needs a human'.
- `lib/features/admin/admin_wa_vendor_templates.dart:95` — The vendor template Test sends the chosen service (`'service': _testService`), asserted by tool/rules/wavariables.test.mjs:204-205.
- `lib/features/admin/admin_wa_vendor_templates.dart:154` — The vendor template preview asks the server (previewWaVariables) and holds no hardcoded sample, asserted by tool/rules/wavariables.test.mjs:202-203.
- `lib/features/admin/admin_wa_vendor_templates.dart:478` — A just-saved template is validated straight away.
- `lib/features/admin/admin_wa_vendor_templates.dart:494` — Coverage is computed across every event and every service, and only after the list has loaded.
- `lib/features/admin/admin_wa_vendor_templates.dart:864` — Deleting a template asks first and explains the fallback.
- `lib/features/admin/admin_wa_vendor_templates.dart:891` — Content SIDs are masked in lists.
- `lib/features/admin/admin_whatsapp_templates.dart:114` — 'Reset all to defaults' asks first.
- `lib/features/admin/admin_whatsapp_templates.dart:186` — Live WhatsApp-style preview beside each editor, stacking on phones via AdaptiveRow.
- `lib/features/admin/admin_twilio.dart:34` — The Twilio credential fields are never pre-filled.
- `lib/features/admin/admin_twilio.dart:82` — Changing the sending number shows old and new and asks first; a blank sender keeps the stored one.
- `lib/features/admin/admin_twilio.dart:122` — Saving credentials never switches WhatsApp on company-wide.
- `lib/features/admin/admin_twilio.dart:235` — The test-message verdict is printed inside the card, not in a snackbar.
- `lib/features/admin/admin_notify_matrix.dart:242` — Both notification panels answer through notifyChannelLive (at least three uses), asserted by test/notify_events_test.dart:144-150.
- `lib/features/admin/admin_notify_matrix.dart:245` — In-app cannot be unticked (`ch == 'inApp' || !enabled`), asserted by test/notify_events_test.dart:161.
- `lib/features/admin/admin_notify_matrix.dart:396` — Staff are offered only WhatsApp and Push (`for (final ch in ['whatsapp', 'push'])`), asserted by test/notify_events_test.dart:162-163.
- `lib/features/admin/admin_notify_matrix.dart:406` — A staff tick is disabled, not just ignored, when the admin has the channel off (`onChanged: notifyChannelLive(e.id, ch, matrix: matrix)`), asserted by test/notify_events_test.dart:153-158.
- `lib/features/admin/admin_notify_matrix.dart:351` — The unverified-number warning contains 'not verified', asserted by test/notify_events_test.dart:166-169.
- `lib/features/admin/admin_notify_matrix.dart:36` — Reachability: Settings must call `showNotifyMatrix(context)` and the dashboard `showMyNotifications(context)`, asserted by test/notify_events_test.dart:171-178.
- `lib/features/admin/vendor_pipeline_dialogs.dart:1105` — Glyph guard: these files use the single right chevron U+203A in copy ('Extensions › Apps Script', 'Console › Messaging'); the one emoji (receipt, in the sample message) is exempt from check_glyphs but is not in Montserrat or Nunito.
- `lib/features/procurement/new_request_dialog.dart:413` — Build guard tool/build/check_dialog_actions.mjs (run in .github/workflows/deploy.yml:244): no `Spacer(` or `Expanded(` as a direct child of any dialog's `actions: [...]` list. Every dialog in these files passes today (the check was run on verification and reports no offending actions list); a redesigned footer with a left-aligned element must put it in the content. [added on verification]
- `lib/features/admin/admin_wa_vendor_templates.dart:541` — Build guard tool/build/check_density.mjs (deploy.yml:247) polices padding and type-size ceilings across lib/features/admin; a deliberately roomy surface must carry the comment `// density: generous` on its padding line. [added on verification]
- `lib/features/admin/admin_whatsapp_templates.dart:221` — Glyph guard blind spot. tool/build/check_glyphs.mjs:166 skips lib/data/models/notification_templates.dart as 'strings this app never draws', but this page draws all twenty default messages twice (editor and preview bubble). They contain emoji plus U+23F0 alarm clock, U+2708 airplane and U+200D, none of which are in Montserrat or Nunito and three of which are outside the guard's emoji exemption. Keep the editor and bubble able to show them (runtime fallback font); do not 'fix' the build by stripping the message wording, which is WhatsApp content. [added on verification]
- `lib/features/procurement/new_request_dialog.dart:250` — The success snackbar is shown from the dialog's context right after `Navigator.pop`, and names the new MF-REQ number. The number must stay in the confirmation whatever the new wording is. [added on verification]
- `lib/features/admin/admin_hotel_desk.dart:2731` — The row quick view prints the 'To suppliers' and 'To customer' reasons in words; it is the touch-screen route to them and must survive the redesign. [added on verification]

Tests and guards that read these files: test/notify_events_test.dart (139-178), test/request_state_test.dart, test/request_intake_test.dart, test/request_summary_test.dart, test/quote_comparison_test.dart, test/desk_metrics_test.dart, test/vendor_copy_test.dart, tool/build/check_glossary.mjs, tool/build/check_intake.mjs, tool/rules/centrallead.test.mjs (285-291), tool/rules/wavariables.test.mjs (200-205). Several of them assert on source text (label strings and code fragments), so a restyle that renames 'Lead destination', 'Register only', 'Campaign (optional)', 'Lead source' or the quoted glossary terms, or restructures the `onChanged:` expressions in admin_notify_matrix.dart, must update those assertions in the same change.

## Backend contract touched

| Kind | Name | Where |
|---|---|---|
| http | POST /admin/gateway (adminGateway: 202 + jobId, result read from gatewayJobs/{jobId}) | `lib/data/admin_api.dart:36` |
| firestore-read | settings/serviceRegistry (get) | `lib/features/admin/vendor_pipeline_dialogs.dart:65` |
| firestore-write | settings/serviceRegistry (merge: enabled, marginPct, slaHours, currency, requiredFields, blurb, name) via saveSettings | `lib/features/admin/vendor_pipeline_dialogs.dart:237` |
| firestore-read | settings/integrations (get) | `lib/features/admin/vendor_pipeline_dialogs.dart:294` |
| firestore-read | settings/procurement (get) | `lib/features/admin/vendor_pipeline_dialogs.dart:298` |
| gateway | testGateway | `lib/features/admin/vendor_pipeline_dialogs.dart:417` |
| gateway | rotateToken {newToken} | `lib/features/admin/vendor_pipeline_dialogs.dart:568` |
| firestore-read | vendors (collection get) | `lib/features/admin/vendor_pipeline_dialogs.dart:757` |
| firestore-write | vendors/* tokenOk=false (batch update) | `lib/features/admin/vendor_pipeline_dialogs.dart:761` |
| firestore-write | settings/integrations (merge: sheetToken, masterSheetWebhook, gatewayUrl, pipelineEnabled, autoFanout, pullMinutes, maxVendorsPerRequest, quoteExpiryHours, notifyVendors, vendorReplyMode, emailCustomers, quoteFallbackEnabled, quoteFallbackMinutes, notifyOnQuote, internalWhatsApp, quietFrom, quietTo) via saveSettings | `lib/features/admin/vendor_pipeline_dialogs.dart:784` |
| firestore-write | settings/procurement (merge: remindVendors, reminderHours) via saveSettings | `lib/features/admin/vendor_pipeline_dialogs.dart:818` |
| firestore-read | settings/serviceRegistry (get, pipelines dialog) | `lib/features/admin/vendor_pipeline_dialogs.dart:884` |
| firestore-read | vendorWaTemplates (collection get, pipelines dialog) | `lib/features/admin/vendor_pipeline_dialogs.dart:891` |
| gateway | testWaTemplate {templateId} (pipelines dialog) | `lib/features/admin/vendor_pipeline_dialogs.dart:1074` |
| firestore-write | settings/serviceRegistry (merge: sheetEnabled, waEnabled, notifyNewRequest, notifyQuote, reminderEnabled, autoSendQuote, reminderMinutes, pipelineUpdatedAt) via saveSettings | `lib/features/admin/vendor_pipeline_dialogs.dart:1139` |
| firestore-write | activity (one log entry per saveSettings / saveSecret) | `lib/features/admin/admin_providers.dart:1899` |
| firestore-read | settings/integrations (integrationSettingsProvider snapshot passed to the dialog) | `lib/features/admin/procurement_settings.dart:143` |
| firestore-write | counters/requests-<day> (transaction, nextRequestNumber) | `lib/features/procurement/new_request_dialog.dart:145` |
| firestore-write | hotelRequests (add) | `lib/features/procurement/new_request_dialog.dart:159` |
| firestore-write | hotelRequestStatus/<number> (set) | `lib/features/procurement/new_request_dialog.dart:203` |
| firestore-write | inquiries (CustomerActions.submitInquiry, not awaited) | `lib/features/procurement/new_request_dialog.dart:224` |
| firestore-read | vendorWaTemplates (snapshots stream) | `lib/features/admin/admin_wa_vendor_templates.dart:60` |
| gateway | testWaTemplate {templateId, service} | `lib/features/admin/admin_wa_vendor_templates.dart:93` |
| gateway | validateWaTemplate {templateId} | `lib/features/admin/admin_wa_vendor_templates.dart:120` |
| gateway | previewWaVariables {service} | `lib/features/admin/admin_wa_vendor_templates.dart:154` |
| gateway | validateWaTemplates | `lib/features/admin/admin_wa_vendor_templates.dart:245` |
| gateway | createWaTemplates | `lib/features/admin/admin_wa_vendor_templates.dart:279` |
| gateway | validateWaTemplate {templateId} (after save) | `lib/features/admin/admin_wa_vendor_templates.dart:314` |
| firestore-write | vendorWaTemplates (add) | `lib/features/admin/admin_wa_vendor_templates.dart:463` |
| firestore-write | vendorWaTemplates/<id> (set merge) | `lib/features/admin/admin_wa_vendor_templates.dart:466` |
| firestore-write | vendorWaTemplates/<id> (delete) | `lib/features/admin/admin_wa_vendor_templates.dart:877` |
| firestore-read | settings/waTemplates (waTemplatesProvider stream) | `lib/features/admin/admin_whatsapp_templates.dart:90` |
| firestore-write | settings/waTemplates (merge: events.<id>.template, enabled) via saveSettings | `lib/features/admin/admin_whatsapp_templates.dart:58` |
| firestore-read | settings/notifications (notificationSettingsProvider stream) | `lib/features/admin/admin_twilio.dart:175` |
| firestore-write | secrets/twilio (merge: accountSid, authToken, whatsappFrom, updatedAt) via saveSecret; write-only vault | `lib/features/admin/admin_twilio.dart:109` |
| firestore-write | settings/notifications (merge: twilioConfigured, twilioSidTail, twilioFromDisplay, ceoWhatsApp) via saveSettings | `lib/features/admin/admin_twilio.dart:116` |
| gateway | testWhatsApp | `lib/features/admin/admin_twilio.dart:148` |
| firestore-read | settings/notifications (matrix dialog) | `lib/features/admin/admin_notify_matrix.dart:59` |
| firestore-write | settings/notifications (merge: events) via saveSettings | `lib/features/admin/admin_notify_matrix.dart:281` |
| firestore-read | staff/<email> (notify map, snapshots stream) | `lib/features/admin/admin_notify_matrix.dart:446` |
| firestore-write | staff/<email> (merge: notify.events) | `lib/features/admin/admin_notify_matrix.dart:429` |
| firestore-read | gatewayJobs/<jobId> (adminGateway polls the job document for every gateway action) [added on verification] | `lib/data/admin_api.dart:81` |
| firestore-read | staff/<email> (staffSelfProvider: the signed-in record My notifications reads phone and phoneVerified from) [added on verification] | `lib/features/admin/admin_notify_matrix.dart:312` |
| firestore-read | settings/notifications (whatsappEnabled, pushEnabled, events: read by My notifications) [added on verification] | `lib/features/admin/admin_notify_matrix.dart:313` |
| firestore-read | settings/notifications (twilioFromDisplay read at save time to compare senders) [added on verification] | `lib/features/admin/admin_twilio.dart:69` |
| other | marketingPages (published campaigns handed to the New request dialog as its 'Campaign (optional)' list) [added on verification] | `lib/features/admin/admin_hotel_desk.dart:2293` |

Gateway actions used here (payloads must stay as they are): `testGateway`, `rotateToken {newToken}`, `testWaTemplate {templateId[, service]}`, `validateWaTemplate {templateId}`, `validateWaTemplates`, `createWaTemplates`, `previewWaVariables {service}`, `testWhatsApp`. Response fields the screens read: `reachable`, `auth` (testGateway); `sid`, `variables` (testWaTemplate); `status`, `approval`, `language`, `error`, `rejectionReason` (validateWaTemplate); `checked`, `approved`, `results[].event|name|status` (validateWaTemplates); `results[].ok|skipped|event|error` (createWaTemplates); `variables` (previewWaVariables); `sid`, `twilioStatus` (testWhatsApp).

## Design-system usage (numbers from grep over the eight assigned files only)

Commands (run from the repo root; `$F` is the eight assigned files):

```
F="lib/features/admin/vendor_pipeline_dialogs.dart lib/features/admin/procurement_settings.dart lib/features/admin/request_state.dart lib/features/procurement/new_request_dialog.dart lib/features/admin/admin_wa_vendor_templates.dart lib/features/admin/admin_whatsapp_templates.dart lib/features/admin/admin_twilio.dart lib/features/admin/admin_notify_matrix.dart"
for f in $F; do grep -oE '<pattern>' $f | wc -l; done
grep -ohE 'fontSize: [0-9.]+' $F | sort | uniq -c | sort -rn
grep -ohE '\bcc\.[a-zA-Z0-9]+' $F | sort | uniq -c | sort -rn
```

Columns: vpd = vendor_pipeline_dialogs, ps = procurement_settings, rs = request_state, nrd = new_request_dialog, wavt = admin_wa_vendor_templates, wat = admin_whatsapp_templates, tw = admin_twilio, nm = admin_notify_matrix.

| Pattern | vpd | ps | rs | nrd | wavt | wat | tw | nm | Total |
|---|---|---|---|---|---|---|---|---|---|
| `Color\(0x` raw colour literals | 0 | 0 | 0 | 0 | 1 | 3 | 0 | 0 | 4 |
| `\bColors\.[a-zA-Z]+` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `\bcc\.[a-zA-Z0-9]+` older console palette | 8 | 11 | 0 | 0 | 19 | 4 | 10 | 20 | 72 |
| `AdminColors\.` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `Admin(Spacing|Radius|Shadow)\.` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `AppSpace\.` | 17 | 9 | 0 | 0 | 26 | 6 | 19 | 18 | 95 |
| `AppRadius\.` | 1 | 2 | 0 | 0 | 2 | 3 | 0 | 0 | 8 |
| `fontSize:` literals | 17 | 9 | 0 | 1 | 6 | 3 | 1 | 7 | 44 |
| `copyWith\(fontSize` (AppType overridden in place) | 13 | 6 | 0 | 0 | 5 | 1 | 1 | 5 | 31 |
| `\bTextStyle\(` raw | 4 | 2 | 0 | 1 | 0 | 0 | 0 | 1 | 8 |
| `AppType\.` | 18 | 11 | 0 | 0 | 14 | 4 | 8 | 14 | 69 |
| of which `AppType\.bodySmall` | 18 | 7 | 0 | 0 | 12 | 3 | 5 | 10 | 55 |
| `GoogleFonts\.` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `fontFamily:` ('monospace') | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 1 |
| `ElevatedButton` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `FilledButton(\.icon)?\(` | 4 | 1 | 0 | 1 | 2 | 1 | 3 | 2 | 14 |
| `OutlinedButton(\.icon)?\(` | 0 | 1 | 0 | 0 | 2 | 1 | 0 | 0 | 4 |
| `TextButton(\.icon)?\(` | 8 | 1 | 0 | 1 | 2 | 0 | 1 | 2 | 15 |
| `\bIconButton\(` | 3 | 0 | 0 | 1 | 6 | 1 | 0 | 1 | 12 |
| `tooltip:` | 3 | 0 | 0 | 1 | 6 | 1 | 0 | 0 | 11 |
| `[^w]SnackBar\(` snackbars built | 13 | 0 | 0 | 4 | 2 | 1 | 1 | 0 | 21 |
| `_snack\(` helper (calls + 1 definition each) | 0 | 0 | 0 | 0 | 13 | 0 | 6 | 0 | 19 |
| `runGuarded\(` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 2 |
| `backgroundColor: cc\.error` on a snackbar | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 3 |
| `AlertDialog\(` | 5 | 1 | 0 | 1 | 2 | 0 | 1 | 1 | 11 |
| `[^a-zA-Z]Dialog\(` plain Dialog | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 |
| `showDialog<` | 5 | 1 | 0 | 0 | 2 | 0 | 1 | 2 | 11 |
| `confirmDialog\(` | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 0 | 2 |
| `barrierDismissible` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `CircularProgressIndicator` | 0 | 0 | 0 | 0 | 4 | 1 | 0 | 0 | 5 |
| `LinearProgressIndicator` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `Skeleton` (direct) | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `AsyncSection` (brings the shared skeleton) | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 1 |
| `SectionToolbar\(` | 0 | 0 | 0 | 0 | 1 | 1 | 1 | 0 | 3 |
| `AdminPanel\(` | 0 | 0 | 0 | 0 | 4 | 1 | 3 | 1 | 9 |
| `StatusPill\(` | 0 | 0 | 0 | 0 | 2 | 1 | 1 | 0 | 4 |
| `EmptyState\(` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `dialogWidth\(` | 4 | 1 | 0 | 0 | 2 | 0 | 0 | 2 | 9 |
| `AdaptiveRow\(` | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 1 |
| `SwitchListTile\(` | 9 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 10 |
| `[^a-zA-Z]Switch\(` | 1 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 3 |
| `Checkbox\(` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 2 |
| `ExpansionTile\(` | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 |
| `FilterChip\(` | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| `DropdownButtonFormField<` | 3 | 0 | 0 | 4 | 3 | 0 | 0 | 1 | 11 |
| `\bTextField\(` | 12 | 0 | 0 | 4 | 3 | 1 | 4 | 0 | 24 |
| `TextFormField\(` | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 3 |
| `InputDecoration\(` | 18 | 0 | 0 | 8 | 6 | 1 | 4 | 1 | 38 |
| `errorText:` inline errors | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 2 |
| `helperText:` | 12 | 0 | 0 | 1 | 0 | 0 | 1 | 0 | 14 |
| `validator:` / `Form\(` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| `catch \(_\)` swallowed errors | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 2 |

- **Raw colours (4):** `Color(0xFFF2F6FA)` (lib/features/admin/admin_wa_vendor_templates.dart:200); `Color(0xFFE7FFDB)`, `Color(0xFFB8E6A6)`, `Color(0xFF1F2C34)` (lib/features/admin/admin_whatsapp_templates.dart:207, 218, 223), the WhatsApp bubble.
- **Older palette names used (72):** gold700 13, textTertiary 12, textSecondary 9, success 8, error 8, gold600 6, line 4, ink800 3, textPrimary 2, paper 2, gold100 2, surface 1, ink500 1, gold500 1. Gold is the accent throughout; the brand navy/blue/ice blue appear nowhere in these files by name.
- **Font sizes (44 literals, 10 different values):** 11.5 ×16, 12 ×7, 11 ×7, 13.5 ×3, 9.5 ×2, 10 ×2, 10.5 ×2, 12.5 ×2, 13 ×2, 15 ×1. 31 of them are `AppType.x().copyWith(fontSize: …)`, i.e. the type scale is overridden at almost every use. Eight sizes are below 12px.
- **Icon buttons (12):** 11 have a tooltip; the one without is the close button of 'Notification events' (lib/features/admin/admin_notify_matrix.dart:100-103).
- **Dialogs:** 11 AlertDialogs and 1 plain Dialog built by hand, 2 through the shared `confirmDialog`; none sets `barrierDismissible`, none has a saving state. Plus 1 stock Material `showDatePicker` (lib/features/procurement/new_request_dialog.dart:91), themed by neither token set [added on verification].
- **Loading:** 5 CircularProgressIndicators (4 are 14-16px in-button spinners on the vendor templates page, 1 is the full-page spinner on WhatsApp Templates); 1 screen uses the shared skeleton through AsyncSection; the 5 settings dialogs have none.
- **Shared components used:** SectionToolbar (3), AdminPanel (9), StatusPill (4), AsyncSection (1), confirmDialog (2), runGuarded (2), dialogWidth (9), AdaptiveRow (1). EmptyState is never used. `new_request_dialog.dart` imports neither palette nor any shared widget; `request_state.dart` is pure logic.
- **Newer 'Mavens Live' tokens:** zero references (AdminColors/AdminSpacing/AdminRadius/AdminShadow) in all eight files.

## Redesign recommendations

Behaviour, storage documents and gateway calls stay exactly as they are in every item below.

### Pattern A — Settings page with sections (S1, S2, S3, S4, S5, S6, S7; also the desk's Margins and Sheet codes)

- **Layout:** one 'Procurement settings' page (or a wide side panel on the desk) with a left list of sections: Connection, Sending rules, Services, Notifications, Margins, Status guide. The hub's 'which questions does this answer' text becomes each section's description and feeds a 'Find a setting' search. On a phone the list becomes a top dropdown and each section is one column.
- **Primary action:** one 'Save changes' per section, in a sticky footer bar that appears only when something changed, with 'Discard'. Busy state 'Saving…'; result inline ('Saved 14:02').
- **Connection section (from S3/S4):** a connection card: status line (Connected / Not reachable / Password mismatch, from `testGateway`), address field with inline format check, 'Test saved connection' button with the verdict printed under it, masked password with Reveal/Copy, and 'Replace password…' as a separate confirmed action that completes on its own (`rotateToken`, then the supplier flags) and ends with a checklist of what to do next.
- **Services section (from S5):** a table, one row per service: On, Margin %, Reply within, Currency always visible; row opens a side panel for compulsory fields (real labels), supplier note, display name. Shows 'Overridden by Margins' where that applies.
- **Notifications section (from S6/S7):** a service × channel grid of switches; one 'Reminder after' control per service; 'Send first quotation automatically' in its own bordered block with a confirmation; 'Preview' uses the server preview in the shared message bubble.
- **States:** skeleton while each section loads; explained error with 'Try again' (never an editable blank form); inline field errors; leave-page check for unsaved changes.
- **Status guide (from S2):** readable by every desk user, opened from the desk header and from any status badge.
- **Shared components needed:** SettingsSection, SettingRow (label, help, control), NumberField with suffix and range, SecretField, ConnectionCard, UnsavedChangesBar, ConfirmDialog, MessagePreviewBubble.

### Pattern B — Rule matrices (S18 Notification events, S19 My notifications; the notifications grid of S6)

- **Layout:** a real table with a sticky header (Event, Who is told, Priority, In-app, WhatsApp, Push, Email, On), grouped rows with collapsible group headers, a search box and a 'Changed from default' filter; an 'edited' dot per row with a per-row 'Reset'. S19 is the same table with only WhatsApp and Push, locked cells shown with a lock and 'Switched off by the admin'.
- **Primary action:** 'Save changes' in the sticky unsaved bar. 'Reset all to defaults' moves to an overflow menu and confirms.
- **Narrow:** each event becomes a card: name, who is told, then labelled toggles in a wrap; nothing fixed-width.
- **States:** skeleton rows while the policy loads; explained error; S19 closes only after a successful save.
- **Placement:** S18 becomes a 'Notifications' page (it is too large for a dialog); S19 gets an entry in the profile menu as well as the bell.

### Pattern C — Template managers (S10-S13 Vendor WhatsApp Templates, S14-S15 WhatsApp Templates)

- **Naming:** 'Supplier message templates' and 'Staff message templates', the same in the sidebar and the page title; consider one 'Messages' area with two tabs plus the WhatsApp connection.
- **S10 layout:** header with one primary 'Add template' and an overflow ('Create the standard templates', 'Check all'); a coverage grid (events × services) with a legend (Delivering, Waiting for approval, Not covered); a table with columns Template, Service, Event, Status (one combined badge), Last checked, and a row menu with labelled items. Results of bulk actions appear as a dismissible panel above the table. The variables reference collapses under 'For setup'.
- **S11:** side panel form, inline validation, language dropdown, duplicate warning, 'Saving…', and an in-panel result.
- **S14 layout:** two panes: event list (name, On/Off, edited marker) and the selected message editor with placeholder chips and the phone-style preview; sticky unsaved bar. On a phone the list and the editor are separate steps.
- **States:** skeleton on load; explained error (never defaults shown as saved); designed empty state on S10 whose main button creates the standard templates.
- **Shared components:** DataTable with row menu, StatusBadge, CoverageGrid, MessagePreviewBubble, ResultPanel, ConfirmDialog.

### Pattern D — Connection cards (S16-S17 Twilio / WhatsApp Setup; the Connection section of Pattern A)

- **Layout:** status card first (Connected · sending as … · WhatsApp switched on/off company-wide, with a link to that switch), with 'Send test message' and its result underneath. Then three small cards, each with its own Save: 'Account details' (both secrets, replace only), 'Sending number' (shows current, confirms a change), 'Owner's WhatsApp number'. The setup guide collapses behind 'How to set this up'.
- **Primary action:** 'Send test message' when connected; 'Connect WhatsApp' when not.
- **States:** 'Checking…' while loading (not 'not configured'); inline field errors; step-by-step save result.

### Pattern E — Create form (S8 New procurement request)

- **Layout:** right-hand panel on desktop, full screen on phones. Step 1 'Service' as large choice tiles (keeps the desk's current service as the default); then three groups: 'Customer' (name, phone, email, lead source), 'What they need' (the service's fields, two columns on desktop, one on phones, with date pickers, steppers and choice chips), 'Where it goes' (campaign, and 'Ask suppliers for prices now' yes/no).
- **Primary action:** sticky footer 'Create request' with a busy state; 'Cancel' asks before discarding typed values.
- **States:** required markers and inline errors (including the registry's compulsory fields, so a request is not raised just to be held); after saving, a toast on the desk with the number and 'Open', and a persistent warning if the Leads & CRM copy failed, with 'Retry'.
- **Keep:** the field keys, labels that feed the supplier text, ISO dates, the internal-only note about customer details.

### Pattern F — Status badges (S9)

- One StatusBadge component: sentence-case text, tone colour plus an icon (not colour alone), tap or hover opens a small card with the reason in plain words and the next action ('Send now', 'Add missing details', 'Check connection'). The pinned label strings stay as the underlying values and sort keys. Keep the desk quick view's printed reasons (lib/features/admin/admin_hotel_desk.dart:2731-2741) as the touch-screen route [added on verification].

### Pattern G — Confirmations (S4, S13, S15, S17)

- One ConfirmDialog: title as a question in plain words, a short 'what happens' list, the object named as the list names it, danger styling only for destructive confirms, a busy state on the confirm button, and a visible result afterwards. Secondary button labels say exactly what they do ('Cancel', not 'Keep current').

### Added on verification — say only what the console really does

- **New request (G07-P91, G07-P92):** the confirmation names the number and what is known ('Request MF-REQ-… created'); whether it went to suppliers is shown by the desk row, or the form reads the master switch, automatic sending and the service's on/off before it promises anything. Closed services are hidden or marked in the 'Service' list and the desk filter. No setting key changes.
- **Notification events (G07-P93, G07-P96):** 'Reset' and a per-row 'Back to default' must clear the stored override explicitly (the save is a merge, so leaving an event out does not remove it); the table reads all three company-wide switches, email included. Same settings/notifications.events shape.
- **Vendor templates (G07-P94, G07-P97):** one wording for every check result wherever it appears (row button, 'Validate all', after Save, the row's reason line); 'Create missing templates' lists what it will create and asks first. Same gateway actions and payloads.
- **My notifications (G07-P95):** the owner sees where their WhatsApp really goes instead of the 'not verified' warning. The phrase 'not verified' must stay in the file for other staff (test/notify_events_test.dart:166-169).

## Refuted on verification

None removed. All 90 original problems were opened at their cited lines and the code says what was claimed, in whole or in part. Twenty-two were corrected instead of removed; each carries a **Verification** line in its entry:

- Severity lowered from blocker to major (they need a failed read or write, or a fallback already softens them): G07-P1, G07-P12, G07-P13, G07-P20, G07-P49, G07-P63, G07-P64.
- Severity lowered from major to minor: G07-P26, G07-P34, G07-P50, G07-P56, G07-P75, G07-P83.
- Facts fixed, severity unchanged: G07-P3, G07-P7, G07-P15, G07-P19, G07-P25, G07-P35, G07-P39, G07-P47, G07-P86.
- Two part-claims were false and are struck from their entries: G07-P47 said the status reasons exist only as a hover tooltip (the desk's quick view prints them, `lib/features/admin/admin_hotel_desk.dart:2731-2741`); G07-P86 said switched-off rows keep showing ticked channels (only In-app stays ticked, `lib/data/models/notify_events.dart:274-277`).
- G07-P19 was made worse, not softer: the original said Save keeps the stored token and Gateway URL; after a failed load it does not.

Also corrected outside the problem list: screen G07-S9 (who can see it, and the quick view as a second place the reasons appear); business flag 25 (the Firestore merge question the auditor left open is answered); business flag 3 and the wipe-guard must-keep entry (the guard's hole).
