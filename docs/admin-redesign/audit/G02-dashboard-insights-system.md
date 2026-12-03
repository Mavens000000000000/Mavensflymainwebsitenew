# G02 Dashboard home, CRM insights, system health, logs and delivery — audit

Verified 2026-12-03 by an independent re-read: 0 refuted, 12 corrected, 1 screens added, 6 problems added.

## Summary for synthesis

- **What these screens are for.** The home screen every login lands on (Dashboard), the owner's lead-performance view (CRM Insights), the red "cannot save" banner that sits above every section, the owner-only record of emails / Google Sheets actions / staff alerts (System Logs), and the DELIVERY tab of the Procurement Desk ("did the request reach the supplier"). All five are **read-only views** apart from two buttons: 'Sync website content' (writes sample content) and 'Reload now' (reloads the page).
- **Count.** 30 inventory entries: 3 sidebar sections, 5 tabs, 14 panels, 2 banners, 6 shared widgets. **No dialogs, bottom sheets or popup menus exist in these files** (`showDialog|showModalBottomSheet|showGeneralDialog|Navigator.push|PopupMenuButton|SegmentedButton` = 0, grep repeated on verification; one `TabBar`, admin_logs.dart:102). No forms, no text inputs.
- **50 problems: 0 blocker, 21 major, 29 minor. 24 business-logic flags.**
- **What verification changed.** Every one of the auditor's 44 claims was found in the code; none was refuted. The three "blockers" were lowered to major: each is real, but each is a false zero or an unconfirmed write in a view that otherwise works, not something that stops a member of staff doing their job (reasons in the table). Two majors were lowered to minor (P3, P22). Seven entries had a fact or line corrected (P7, P11, P19, P26, P28, P31, P41). Six problems and one widget were added.
- **The 5 worst**
  1. **Accounts Pulse cannot be trusted as built. G02-P1 (major)**: it prints 'Outstanding Rs 0' and 'Bank & cash Rs 0' while the customer list / bank accounts are still loading or have failed (`.value ?? const []`). **G02-P45 (major, added)**: it is shown to the System Admin role, whom the database refuses, so that role's home screen carries a permanent 'Could not load the books — open the Finance Dashboard for details.' pointing at a section they do not have.
  2. **G02-P39 (major)** The DELIVERY tab turns loading and failed reads into 'No suppliers yet…', 'Nothing distributed yet…', 'No pulls recorded yet…'. The screen whose only job is to say "is it working" says "nothing happened" before it has read.
  3. **G02-P2 (major)** 'Sync website content' on the home banner writes sample packages, services, rates, group tickets and document lists into any empty list — one click, no confirmation, no busy state, no error handling.
  4. **G02-P4 (major)** Dark mode: the dashboard's KPI cards and panels stay white while their text switches to the dark palette, so numbers become near-white on white. **G02-P6 (major)**: in light mode a money value such as 'Rs 250,000' does not fit the tile — at four tiles per row on a 1280px laptop the text column is about 146px for a 32px figure — and is cut with "…" (arithmetic from the code, not seen in a browser).
  5. **G02-P7 / G02-P23 (major)** Lead totals on the Dashboard and on CRM Insights ('Converted (all)', 'Total leads') are counted from only the newest 250 enquiries + 250 bookings loaded, and nothing says so; a department user gets only their slice of that window. **G02-P32 / G02-P33 (major)**: System Logs puts a green tick on anything that has not failed — 'running', 'queued', 'HELD', 'not processed yet' — and 'Failures only' hides some rows it draws in red.
- **Navigation dead ends.** Nothing on the Dashboard is clickable: 18 tiles, the follow-up list, the activity list (G02-P8, P9). DELIVERY tells staff to "press resend" where there is no resend (G02-P41). Two error messages name a section or setting without linking to it (G02-P18, P36).
- **Already good.** System Logs separates loading / denied / empty properly (`AsyncSection`, skeleton, plain-words error, 'Try again'). The KPI grid breaks 5/4/3/2 columns by the real pane width. Supplier health has six honest states, including a neutral "Unknown — connection blip" that never blames the supplier. Staff phone numbers are masked in the logs. Supplier sheet URLs (credentials) are never shown. The CRM table and its two exports are built from one list, so they cannot disagree. The connection banner no longer cries wolf (three strikes). A login with only half of the lead access (enquiries or bookings) still gets a dashboard (admin_providers.dart:333-345).
- **Hard constraints touched.**
  - No POST /admin/gateway action is called from any of these files (no import of `admin_api.dart`; grep repeated on verification). `gatewayJobs` is only *read*.
  - `exportPdf` (admin_crm_insights.dart:229) uses the shared branded report PDF layout and reads `settings/docs` for it (lib/core/utils/export/pdf_branding.dart:291) — a document design; restyle the button, not the PDF.
  - Money rules: 'Sales today' / 'Received today' (`isLiveTxn`, date bounds) are pinned by test/dashboard_and_aging_test.dart; `rs()` formatting 'Rs 45,000' / '(Rs 45,000)'.
  - Server error codes rendered here: `pii_in_payload`, `empty_requirement_payload` (admin_delivery.dart:73, :80) — keep the codes, only the wording is UI.
  - Goldens/tests that pin this UI: test/admin_redesign_golden_test.dart ('redesign: dashboard components'), test/console_states_test.dart (AsyncSection), test/marketing_perf_test.dart, test/delivery_test.dart.
  - Glyph guard: these files render '—', '·', '…', '›', '•' and one emoji ('🎉', admin_logs.dart:211; emoji are exempt in check_glyphs.mjs). U+2192 appears once, in a code comment only (dashboard/dashboard_progress_bar.dart:1), never in a rendered string.
  - A build guard the brief does not list also covers these files: tool/build/check_density.mjs:62 fails on `EdgeInsets.all(AppSpace.lg|xl|xxl)` without `// density: generous` and on a bare `AppType.h2()` anywhere under lib/features/admin. The nine files pass it today.
  - The connection probe writes to `_canary/probe`, a write the rules always refuse — rules and probe are a pair; do not touch.
  - G02-P45 is fixed in the UI gate only (admin_dashboard_home.dart:391-395); firestore.rules stays as it is.
- **Design system.** Zero `AdminColors` / `AdminSpacing` / `AdminRadius` / `AdminShadow` references in this group. The "Mavens Live" dashboard widgets (dashboard/*.dart) are painted from fixed `AppColors.*` constants (20 uses in the group) — a third dialect that ignores dark mode. Everything else is the older `cc` + `AppType` + `AppSpace` system (87 `cc.` uses), with 37 `fontSize:` literals from 9 to 34.

## Files covered

| File | Lines | Range read |
|---|---|---|
| lib/features/admin/admin_dashboard_home.dart | 909 | 1-909 |
| lib/features/admin/dashboard/dashboard_kpi_card.dart | 110 | 1-110 |
| lib/features/admin/dashboard/dashboard_panel.dart | 61 | 1-61 |
| lib/features/admin/dashboard/dashboard_progress_bar.dart | 39 | 1-39 |
| lib/features/admin/dashboard/dashboard_section_header.dart | 51 | 1-51 |
| lib/features/admin/admin_crm_insights.dart | 278 | 1-278 |
| lib/features/admin/firestore_health.dart | 145 | 1-145 |
| lib/features/admin/admin_logs.dart | 430 | 1-430 |
| lib/features/admin/admin_delivery.dart | 429 | 1-429 |

Also read to follow calls (not audited as screens): widgets/admin_ui.dart (StatCard :18, SectionToolbar :251, AsyncSection :339, EmptyState :644, AdminPanel :693, rs/rsBare :994-1000), admin_providers.dart (staffSelfProvider :44, staffListProvider :127, leads window :205-231, leadsProvider :333, activityProvider :429), admin_hotel_desk.dart (providers :62-206, tab bar :2380-2499), lib/data/finance_providers.dart :25-44, lib/data/seed_frontend_data.dart 1-176, marketing_perf.dart 1-150, lib/core/utils/export/exporter.dart 1-120, lib/core/design/console_palette.dart, tokens.dart, typography.dart, admin_dashboard.dart (section table :76-250, shell :359-545), firestore.rules (log collections).

## Screen inventory

### G02-S1 Dashboard
- **Where:** lib/features/admin/admin_dashboard_home.dart:25 (`AdminDashboardHome`). **Reached from:** sidebar 'Dashboard' (group OPERATIONS), admin_dashboard.dart:116-118; the landing section. **Who:** every signed-in staff member (`_any`). Lead figures are narrowed to the user's department unless Super Admin or Accounts (:49-55).
- **Purpose:** home screen — greeting, lead counts, optional procurement and money tiles, staff and campaign summaries, follow-ups due, today's activity.
- **Primary action:** none — unclear. The only buttons are 'Sync website content' (Super Admin) and 'Refresh', both outlined, both in the banner.
- **Data shown:** see S2–S10. Order on screen: banner; 'Leads Pulse' (5 tiles); 'Pipeline & Payments' (4 tiles); 'Procurement Pulse' (5 tiles, if allowed); 'Accounts Pulse' (4 tiles, if allowed); 'Staff performance' + 'Campaign & source performance'; 'Follow-ups due' + 'Daily work report'.
- **Loading:** the whole page is one `AsyncSection` on leads (:43) — a pulsing skeleton until leads arrive. Nothing, not even the greeting, shows before that.
- **Empty:** n/a for the page; tiles show 0.
- **Error:** 'Could not load your dashboard' + either 'Your account does not have access to this data. Ask an admin to grant it under User Management.' or 'A connection problem, not lost data. <raw error text>' + 'Try again' (admin_ui.dart:368-380). This replaces the entire page (G02-P10). 'Try again' invalidates only the derived provider (G02-P11).
- **Feedback / destructive:** see S2.
- **Forms:** none.
- **Narrow (~390px):** `Flex` rows turn vertical under 760 / 1000 px (:168, :403, :514); tiles go 2 per row (:322). Risk is the tile itself (G02-P6).
- **Design system:** mixed — older `cc`/`AppType`/`AppSpace` in this file, "Mavens Live" widgets from dashboard/*.dart.

### G02-S2 Greeting banner ('Good morning, <first name>')
- **Where:** admin_dashboard_home.dart:143-307. **Who:** all; 'Sync website content' only when `isSuper` (:265).
- **Data shown:** badge 'CEO · SUPER ADMIN' or the department label in capitals (:199-202, 9px); '<Good morning|Good afternoon|Good evening|Good night>, <first name>' at 34px with the name in italic light blue (:212-225); a paragraph — for Super Admin 'You have full authority across the entire portal — real-time visibility into bookings, leads, payments, agents, vendors, accounting & operations.', otherwise 'Your <department> workspace — leads, follow-ups and documents in real time.' (:228-236); today's date 'EEEE, d MMMM yyyy' (:250).
- **Actions:**
  - 'Sync website content' (OutlinedButton.icon, cloud-download icon, :266-288) → `seedFrontendData()` (lib/data/seed_frontend_data.dart:16): for each of `packages`, `categories` (+`services`, `rates`), `groupTickets`, `docRequirements` that is **empty**, batch-writes built-in sample content. Snackbar: 'Website content is already in the backend.' when 0 written, otherwise '<n> records imported from the website content.'
  - 'Refresh' (OutlinedButton.icon, :292-304) → `ref.invalidate(leadsProvider)` and `ref.invalidate(activityProvider)`.
- **Loading:** none for either button (no busy state). **Error:** `seedFrontendData()` is awaited with no try/catch (:273-284) — a failed write shows nothing (silent). **Feedback:** snackbar on success only; 'Refresh' gives none.
- **Destructive:** 'Sync website content' writes to live lists with **no confirmation** (G02-P2).
- **Narrow:** stacks vertically under 760px; ok.
- **Design system:** old. Fixed gradient `AppColors.ink950 → ink800 → gold500` (deliberately not `cc`, comment :148-153), three raw `Color(0x…)` literals (:238, :247, :254).

### G02-S3 Leads Pulse
- **Where:** admin_dashboard_home.dart:309-357. Header 'Leads Pulse' (bolt icon).
- **Data:** five tiles, labels rendered in capitals by the card: 'Leads today' (created since midnight), 'New leads' (status new), 'Contacted', 'Quoted', 'Won this month' (wonAt, else createdAt, after the 1st, :64-69).
- **Actions:** none. Tiles are not clickable (G02-P9).
- **Loading/Empty/Error:** inherits S1. **Narrow:** 2 per row; value truncation risk (G02-P6).
- **Design system:** mixed (`DashboardKpiCard` with colours passed from `cc`).

### G02-S4 Pipeline & Payments
- **Where:** admin_dashboard_home.dart:359-377. Header 'Pipeline & Payments' (timeline icon).
- **Data:** four tiles: 'Converted (all)' (status won), 'Lost', 'Payment pending' (won and not received), 'Follow-ups due' (open leads with follow-up before now + 24 h, :113-120). Three of the four wear the red icon whatever the number (G02-P20).
- **Actions:** none. **States:** inherits S1.
- **Design system:** mixed.

### G02-S5 Procurement Pulse
- **Where:** admin_dashboard_home.dart:705-766 (`_ProcurementPulse`). **Who:** `staffCan(me, 'procurement.view')` (:387).
- **Data:** 'New requests', 'Awaiting vendors', 'Need booking' (rateSelected + awaitingCustomer), 'Awaiting payment', 'Availability rate' ('—' or 'NN%').
- **Actions:** none.
- **Loading / Error:** none — `deskMetricsProvider` flattens loading and failure to empty lists (admin_hotel_desk.dart:205-206), so the tiles show 0 and '—' (G02-P13). **Empty:** zeros.
- **Design system:** mixed.

### G02-S6 Accounts Pulse
- **Where:** admin_dashboard_home.dart:771-867 (`_AccountsPulse`). **Who:** Super Admin, or role systemAdmin, or Accounts department with `accounts.view` (:391-395). The systemAdmin branch is wider than the sidebar's finance gate (`_accountsDept`, admin_dashboard.dart:112-114) and than the database rule (firestore.rules:641-653), so a System Admin outside Accounts only ever sees the error line below (G02-P45).
- **Data:** 'Sales today', 'Received today', 'Outstanding', 'Bank & cash', all through `rs()` ('Rs 45,000', negatives in brackets).
- **Actions:** none.
- **Loading:** one grey line 'Loading the books…' under the header (:789) — only while the voucher stream loads. **Error:** 'Could not load the books — open the Finance Dashboard for details.' (:787-788), no link, no retry (G02-P18). Parties and bank accounts have **no** loading or error state: `.value ?? const []` (:795-796) → 'Rs 0' (G02-P1).
- **Design system:** mixed.

### G02-S7 Staff performance (Dashboard panel)
- **Where:** admin_dashboard_home.dart:410-469. Title rendered 'STAFF PERFORMANCE'.
- **Data:** top 8 assignees by lead count. Row: assignee as stored (an email, or '(unassigned)', :81), '<n> leads · <n> won · <n> open', a 6px win-rate bar with no number.
- **Actions:** none. **Empty (designed):** 'Assign leads to staff to see performance here.' with a round icon. In practice unreachable when any lead exists, because unassigned leads make an '(unassigned)' row.
- **Narrow:** ok (name ellipsised).
- **Design system:** mixed (`DashboardPanel` + `AppColors.textPrimary` + `AppType`).

### G02-S8 Campaign & source performance (Dashboard panel)
- **Where:** admin_dashboard_home.dart:475-508.
- **Data:** top 8 by lead count; key is campaign, else source, else 'organic' (:99-103). Row: '<n> leads · <n> converted'.
- **Actions:** none. **Empty (designed):** 'No leads yet — campaigns that bring leads will rank here.'
- **Design system:** mixed.

### G02-S9 Follow-ups due (Dashboard panel)
- **Where:** admin_dashboard_home.dart:521-542.
- **Data:** first 8 due follow-ups (unsorted): red alarm icon, customer name, '<phone> · due <d MMM, h:mm a>'.
- **Actions:** none — `ListTile` without `onTap` (G02-P8). **Empty (plain):** 'Nothing due — clear desk!'
- **Design system:** mixed.

### G02-S10 Daily work report (Dashboard panel)
- **Where:** admin_dashboard_home.dart:548-623.
- **Data:** '<n> actions by the team today' (only when there are some), then up to 10 entries: summary (one line), '<staff email> · <d MMM, h:mm a>'. When today has none, the 10 latest older entries are shown with no heading (G02-P16).
- **Actions:** none.
- **Loading:** `LinearProgressIndicator` (:551). **Empty (plain):** 'No activity yet.' **Error (explained, no retry):** 'Your account cannot read the activity feed.' or 'Could not load the activity feed — a connection problem, not lost data.' (:553-558).
- **Design system:** mixed.

### G02-S11 KPI card (DashboardKpiCard)
- **Where:** lib/features/admin/dashboard/dashboard_kpi_card.dart:13. Used by S3–S6. Pinned by the golden 'redesign: dashboard components'.
- **What staff see:** white rounded card, 4px navy-to-colour bar on top, 10px uppercase pale label, 32px bold value on one line, 44px tinted round icon on the right.
- **No states, no tap, no tooltip, no semantics label.**
- **Narrow:** risky — value and label are `maxLines: 1` with ellipsis (:66-67, :76-77) (G02-P6).
- **Design system:** "Mavens Live" look, but built from fixed `AppColors.*` (5) + `AppType` — not `AdminColors`, not `cc` (G02-P4).

### G02-S12 Dashboard panel (DashboardPanel)
- **Where:** dashboard/dashboard_panel.dart:12. White card, blue 11px uppercase title, hairline, body. Has an unused `trailing` slot (:17).
- **Design system:** fixed `AppColors.surface/line/gold700` — same dark-mode fault as S11.

### G02-S13 Section header (DashboardSectionHeader)
- **Where:** dashboard/dashboard_section_header.dart:11. 32px gradient circle with a white icon, 17px title, unused `trailing` slot (:16).
- **Narrow:** ok (title is `Expanded`).

### G02-S14 Progress bar (DashboardProgressBar)
- **Where:** dashboard/dashboard_progress_bar.dart:11. 6px bar, navy-to-blue fill, value clamped 0–1. No label, no percentage, no semantics.

### G02-S15 Dashboard empty state (_DashboardEmpty)
- **Where:** admin_dashboard_home.dart:872-909. 52px circle icon + one centred sentence (max 280px). Used only by S7 and S8; S9 and S10 use bare text (G02-P17). A separate `EmptyState` already exists in admin_ui.dart:644.

### G02-S16 CRM Insights
- **Where:** lib/features/admin/admin_crm_insights.dart:23 (`AdminCrmInsights`). **Reached from:** sidebar 'CRM Insights' (OPERATIONS), admin_dashboard.dart:122-124. **Who:** `crm.insights`.
- **Purpose:** all-lead performance for management (not department-scoped).
- **Primary action:** none — unclear.
- **Header:** `SectionToolbar` title 'CRM Insights', subtitle 'Live performance across campaigns, departments and staff — every lead accounted for.' (:76-81). The top bar already says 'CRM Insights' (G02-P28). No toolbar actions, no filter.
- **Loading:** skeleton (AsyncSection on leads, :31). **Error:** 'Could not load the CRM insights' + explanation + 'Try again'. Activity and staff list are read with `.value ?? const []` (:29-30) — silent (G02-P22); staff names fall back to emails.
- **Forms:** none. **Narrow:** risky (S17, S18). **Design system:** old.

### G02-S17 CRM Insights KPI cards
- **Where:** admin_crm_insights.dart:83-123. Seven `StatCard`s (fixed 190px each): 'Total leads', 'Today', 'Pending' (new + working), 'Converted', 'Lost', 'Conversion' ('12.5%'), 'Actions today' with caption 'status changes, notes, assignments'.
- **Actions:** none (`StatCard.onTap` exists but is not used).
- **Narrow:** one card per row at 390px (G02-P27).

### G02-S18 Campaign performance / Source performance / Department performance / Staff performance
- **Where:** admin_crm_insights.dart:174-277 (`_perfTable`), called four times (:125-135).
- **Data:** heading in capitals; a Material `DataTable` with 13 columns: '<Campaign|Source|Department|Staff member>', 'Total', 'Today', 'New', 'Working', 'Won', 'Lost', 'Payment pending', 'Payment received', 'Conversion %', 'Won (PKR)', 'Avg won (PKR)', 'Pipeline (PKR)' (:185-192). Ranked by money won. Untagged buckets read '(no campaign)' / '(unknown)'. Department uses `Department.byId(k).label` (G02-P26). Staff table omits unassigned leads (:48).
- **Actions (per table):** icon button tooltip 'Export Excel' → `exportSheet('mavensfly-<title>.csv', headers, rows)` which downloads an .xlsx; icon button tooltip 'Export PDF' → `exportPdf(title, headers, rows)` (branded landscape report PDF, opens the browser print/save dialog).
- **Empty (plain):** 'No data yet.' **Feedback after export:** none; failures unhandled (G02-P25).
- **Narrow:** sideways scroll of 13 columns, no sticky first column (G02-P24).
- **Design system:** old (`AdminPanel`, `DataTable`, 9.5px headings) — not the console's `AppTable`.

### G02-S19 TEAM ACTIVITY — TODAY
- **Where:** admin_crm_insights.dart:137-166.
- **Data:** up to 30 of today's entries with action in {status, note, assign, update, followup}: summary, '<staff name> · <department label> · <d MMM, h:mm a>'.
- **Empty (plain):** 'No CRM activity yet today.' — also shown while the feed is loading or after it failed (G02-P22).
- **Design system:** old.

### G02-S20 Connection warning banner
- **Where:** lib/features/admin/firestore_health.dart:44 (`FirestoreHealthBanner`), mounted above the top bar in admin_dashboard.dart:541. **Who:** everyone.
- **When it shows:** after three consecutive write checks time out at 8 s (first check 6 s after load, then every 120 s). Clears on the next good check.
- **What staff see:** full-width red strip, cloud-off icon, bold white text 'Cannot reach the database — this tab has failed to write for several minutes, so anything you save may not be stored. Check your connection, then retry.' and an outlined button 'Reload now'.
- **Actions:** 'Reload now' → `reloadPage()` (browser reload) — immediate, no confirmation (G02-P30). No dismiss, no "check again".
- **Narrow:** text and button share one row (G02-P31).
- **Design system:** old (`cc.error`, `cc.onAccent`, raw paddings 16/10).

### G02-S21 System Logs
- **Where:** lib/features/admin/admin_logs.dart:63 (`AdminSystemLogs`). **Reached from:** sidebar 'System Logs' (MANAGE), admin_dashboard.dart:246-248. **Who:** Super Admin only.
- **Header:** title 'System Logs', subtitle 'Every email attempt, Gateway action, and staff notification delivery — with the exact failure reason when something did not go out.' Toolbar action: FilterChip 'Failures only' (applies to all four tabs, :94-98).
- **Tabs:** 'EMAIL', 'GATEWAY JOBS', 'NOTIFICATIONS', 'INTERNAL QUEUE' (scrollable TabBar, :108-113).
- **Row design (`_logTile`, :145-186):** bordered card; red-tinted with red border and error icon when bad, otherwise white with a **green tick** (G02-P32); bold 13px title; right-aligned 11px meta; 11.5px detail text (red when bad).
- **Loading:** skeleton per tab. **Error:** 'Could not load <the email log | the Gateway job log | the notification ledger | the internal queue>' + explanation + 'Try again'. **Empty:** a bordered note per tab (quoted below).
- **Primary action:** none (read-only by design, :14-15). **Forms:** none.
- **Narrow:** risky (G02-P37). **Design system:** old.

### G02-S22 EMAIL tab
- **Where:** admin_logs.dart:188-228. Collection `emailLog`, newest 120.
- **Row:** '<to> · <subject>' / '<via> · <d MMM, HH:mm:ss>' / error text or 'send failed'.
- **Empty:** 'No emails attempted yet. Quotation emails land here the moment the desk approves a quote (Settings › integrations must have "Email customers" on).' With the filter on: 'No failed emails on record. 🎉'

### G02-S23 GATEWAY JOBS tab
- **Where:** admin_logs.dart:230-275. Collection `gatewayJobs`, newest 120.
- **Row:** '<action id> · <who>' / '<status> · <time>' / error text or 'failed'; for running jobs 'Still running — the result lands here when the Gateway answers.'
- **Empty:** 'No Gateway actions run yet. Every admin button that talks to Google Sheets (create sheet, sync tabs, rotate token, test, email quotation) is recorded here with who ran it and what happened.' With the filter: 'No failed Gateway jobs on record.'

### G02-S24 NOTIFICATIONS tab
- **Where:** admin_logs.dart:277-379. Collection `notificationOutbox`, newest 120.
- **Row:** '<title or type> · <dept id>' / delivered-or-created time / a multi-line detail built from: '<event> · <priority>', 'To: <n> person|people — <first four>…', 'skipped: <reason>', 'WhatsApp: <n> ok · <n> failed', one line per failed recipient '<who> <masked phone>: <error or HTTP status>', 'Push: <n> sent · <n> failed', 'attempt <n>', 'HELD (<reason>) until <time>', 'retrying after <time>', 'GAVE UP after <n> attempts', 'not processed yet'.
- **Empty:** 'No staff notifications delivered yet. Each event's WhatsApp and push delivery results land here — including the exact Twilio error when a number did not receive its message.' With the filter: 'No failed staff notification deliveries on record.'
- **Filter mismatch:** G02-P33.

### G02-S25 INTERNAL QUEUE tab
- **Where:** admin_logs.dart:386-430. Collection `internalMessages`, newest 120.
- **Row:** the whole message body as title / '<sent|queued> · <time>' / error text.
- **Empty:** 'The internal WhatsApp queue is empty. Quote-arrival pings to the office number queue here (quiet hours hold them) and drain hourly.' With the filter: 'No failed internal messages on record.'

### G02-S26 DELIVERY (Procurement Desk tab)
- **Where:** lib/features/admin/admin_delivery.dart:171 (`AdminDeliveryTab`), hosted at admin_hotel_desk.dart:2499 under the tab 'DELIVERY' (tab bar :2385-2388: REQUESTS, VENDORS, DELIVERY, HOTELS). **Who:** `procurement.view`.
- **Purpose:** show whether requests reach suppliers and whether replies come back.
- **Primary action:** none. Nothing on the tab can be clicked.
- **Layout:** one `ListView` with three headed blocks (S27–S29), each with a 12px explanatory sentence.
- **Loading / Error:** none — all three reads use `.value ?? const []` (:176-180), so loading and failure look like empty (G02-P39).
- **Narrow:** risky (G02-P43). **Design system:** old; 18 `fontSize:` literals, one raw tint colour used twice.

### G02-S27 Supplier health
- **Where:** admin_delivery.dart:184-197, rows by `_vendorHealth` (:245-326).
- **Intro:** 'Every supplier, whether their sheet is reachable, and the exact reason if it is not. A supplier with no endpoint looks the same as one who has not replied — until you look here.'
- **Row:** state icon, supplier name (or id), service keys joined by ' · ' on the right, and one state line: 'Disabled — receives nothing' / 'No sheet endpoint set — requests reach them by WhatsApp only, and no quote can come back' / 'Unknown — the last read was cut off mid-flight (connection blip, not the supplier). Retries automatically on the next pull.' / the raw last error text (red) / 'Configured, not yet contacted' / 'Reachable — last read <d MMM, HH:mm>'.
- **Empty:** 'No suppliers yet. Add them under Vendors.'

### G02-S28 Recent distributions
- **Where:** admin_delivery.dart:199-213, rows by `_fanoutTile` (:366-428). First 50 of the 200 loaded.
- **Intro:** 'One row per request that went out. "Delivered" means that supplier's sheet accepted the row.'
- **Row:** '<reference> · <service>' and time; then one of: 'HELD — nothing sent: <server reason>' (amber card), 'FAILED: <explained error>' (red), or '<n> delivered · <n> failed · <n> unconfigured · master sheet <result>'; then one red line per failing supplier '<name>: failed <status>: <body>'.
- **Empty:** 'Nothing distributed yet. This fills in once the Cloud Functions are deployed and a request comes in.'

### G02-S29 Recent pulls
- **Where:** admin_delivery.dart:215-228, rows by `_pullTile` (:328-364). 40 loaded.
- **Intro:** 'Every scheduled read of the supplier sheets. A quiet supplier and a broken sheet look identical on the desk — this is where they differ.'
- **Row:** '<n> supplier(s) checked · <n> new quote(s)' and time; red lines for failing suppliers '<name>: failed: <reason>'.
- **Empty:** 'No pulls recorded yet. The server pulls on the schedule set in Vendor pipeline › Pull every.'

### G02-S30 KPI row (_KpiWrap) [added on verification]
- **Where:** admin_dashboard_home.dart:661-700. A shared layout widget, not a screen: wraps a list of KPI tiles into 5, 4, 3 or 2 equal columns by the width of the content pane (:679). Used by S5 and S6.
- The same rule is written a second time, inline, for S3 and S4 (:312-326) — two copies to keep in step.
- **No states, no actions.** **Narrow:** two tiles per row under 640px; the risk is the tile's own content (G02-P6).
- **Design system:** mixed (old `AppSpace` spacing around the "Mavens Live" card).

## UX problems

Severity: blocker 0, major 21, minor 29. Full `experience` and `fix` text for each is in the JSON; the table gives the essentials. Rows marked "[added on verification]" were not in the auditor's draft.

| ID | Sev | Category | Screen | Where | Quoted code / label | What staff experience | Fix |
|---|---|---|---|---|---|---|---|
| G02-P1 | major | error-state | S6 | admin_dashboard_home.dart:795 | `final parties = ref.watch(partiesProvider).value ?? const [];` | 'Outstanding' and 'Bank & cash' print 'Rs 0' while their lists load or after a failed read. (severity corrected: was blocker — the three lists share one access rule and the tile already waits for the largest, so in normal use it is a flash during loading) | Per-tile skeleton and 'Could not load' with retry |
| G02-P2 | major | destructive-confirm | S2 | admin_dashboard_home.dart:274 | `final n = await seedFrontendData();` | One click writes sample content into empty live lists; no confirm, no busy state (a second click duplicates services, rates and group tickets), failure is silent. (severity corrected: was blocker — owner logins only, writes only into a completely empty list, overwrites and deletes nothing; the group-ticket list is public, firestore.rules:209) | Move off the home screen; confirm, disable while running, explain errors |
| G02-P3 | minor | label-jargon | S2 | admin_dashboard_home.dart:287 | `label: const Text('Sync website content'),` | "Sync" misdescribes an import of sample content; reply says 'already in the backend'. (severity corrected: was major — owner-only wording; the risk itself is G02-P2) | Rename 'Load starter content'; plain reply |
| G02-P4 | major | accessibility-contrast | S11 | dashboard/dashboard_kpi_card.dart:33 | `color: AppColors.surface,` | In dark mode cards stay white, text turns near-white | Theme-aware tokens, dark golden |
| G02-P5 | minor | accessibility-contrast | S11 | dashboard/dashboard_kpi_card.dart:69 | `color: AppColors.ink300` | 10px pale label at about 3:1 | 12px+, 4.5:1 |
| G02-P6 | major | responsive | S11 | dashboard/dashboard_kpi_card.dart:78 | `style: AppType.price().copyWith(fontSize: 32),` | 'Rs 250,000' cut to 'Rs 250,…' (text column ≈146px on a 1280 laptop, ≈79px on a phone) | Value scales to fit, never ellipsised |
| G02-P7 | major | status-clarity | S4 | admin_dashboard_home.dart:367 | `kpi('Converted (all)',` | "All" is the newest 250 + 250 loaded; a department user gets only their slice of it, and the numbers jump after Leads & CRM (which reaches further back, admin_leads.dart:297-303, :416) has been opened | Label the window or add a period selector |
| G02-P8 | major | navigation-dead-end | S9 | admin_dashboard_home.dart:537 | `'${l.phone} · due ${_fmt.format(l.followUpAt!)}',` | Follow-up rows do nothing; only 8, unsorted, overdue not marked | Rows open the lead; sort; 'View all N' |
| G02-P9 | major | navigation-dead-end | S3 | admin_dashboard_home.dart:331 | `child: DashboardKpiCard(` | No tile is clickable | Tiles open the filtered list |
| G02-P10 | major | error-state | S1 | admin_dashboard_home.dart:45 | `what: 'your dashboard',` | A login without lead access lands on an error page | Independent blocks |
| G02-P11 | minor | error-state | S1 | admin_dashboard_home.dart:46 | `onRetry: () => ref.invalidate(leadsProvider),` | 'Try again' only recalculates the combined value; it never re-opens the two streams under it (admin_providers.dart:213, :226), so the same message returns | Re-subscribe the streams; busy state |
| G02-P12 | minor | feedback | S2 | admin_dashboard_home.dart:303 | `label: const Text('Refresh'),` | Nothing visibly happens | 'Updated just now' or a real busy state |
| G02-P13 | major | error-state | S5 | admin_dashboard_home.dart:710 | `final m = ref.watch(deskMetricsProvider);` | Procurement tiles read 0 while loading or failed | Skeleton and inline error |
| G02-P14 | minor | consistency | S8 | admin_dashboard_home.dart:103 | `: 'organic';` | Dashboard and Insights name and rank the same leads differently | Dashboard shows a top-5 of the Insights tables |
| G02-P15 | minor | consistency | S3 | admin_dashboard_home.dart:353 | `kpi('Won this month', '$wonThisMonth',` | 'Won' and 'Converted' used for one thing | One word |
| G02-P16 | minor | status-clarity | S10 | admin_dashboard_home.dart:581 | `today.isNotEmpty ? today : allItems;` | Older entries appear under 'Daily work report' with no heading | Real empty state + 'Earlier' group |
| G02-P17 | minor | empty-state | S9 | admin_dashboard_home.dart:524 | `Text('Nothing due — clear desk!',` | Two styles of empty state side by side | One component |
| G02-P18 | minor | navigation-dead-end | S6 | admin_dashboard_home.dart:787 | `'Could not load the books — open the Finance '` | Told to go elsewhere, no link, no retry | Retry + link |
| G02-P19 | minor | label-jargon | S2 | admin_dashboard_home.dart:200 | `? 'CEO · SUPER ADMIN'` | Every super admin is "CEO"; greetings 'Good morning, CEO' / 'Good morning, Super' (admin_providers.dart:58-60); slogan fills the top | Compact header, real name and role |
| G02-P20 | minor | status-clarity | S4 | admin_dashboard_home.dart:370 | `kpi('Lost', '${count(LeadStatus.lost)}',` | Red icons at zero | Neutral at zero |
| G02-P21 | minor | accessibility-contrast | S2 | admin_dashboard_home.dart:207 | `fontSize: 9,` | 9–11px text across the group | 12px minimum |
| G02-P22 | minor | error-state | S19 | admin_crm_insights.dart:29 | `final activity = ref.watch(activityProvider).value ?? const [];` | 'Actions today 0' and 'No CRM activity yet today.' when the feed has not loaded. (severity corrected: was major — the Dashboard, where every login lands, has already opened this feed, admin_dashboard_home.dart:32) | Loading and error states |
| G02-P23 | major | status-clarity | S17 | admin_crm_insights.dart:88 | `label: 'Total leads',` | Totals are caps (500 leads, 80 activity entries, 30 shown) | State the window; period filter |
| G02-P24 | major | responsive | S18 | admin_crm_insights.dart:242 | `child: DataTable(` | 13 columns scroll sideways, row label scrolls away | Shared table, sticky first column, tabs |
| G02-P25 | minor | feedback | S18 | admin_crm_insights.dart:221 | `onPressed: () => exportSheet(` | Export gives no feedback; failures unseen | One Export menu with busy/done |
| G02-P26 | major | status-clarity | S18 | admin_crm_insights.dart:132 | `byDept, (k) => Department.byId(k).label),` | Blank or unknown department shown as 'Umrah Packages' — mostly on activity lines (:159), which are stored with a blank department by default (cms_models.dart:1136); leads without one are sent to Sales when read (admin_providers.dart:287-290) | 'No department' |
| G02-P27 | minor | responsive | S17 | admin_crm_insights.dart:87 | `StatCard(` | One 190px card per row on a phone | Responsive strip |
| G02-P28 | minor | consistency | S16 | admin_crm_insights.dart:77 | `title: 'CRM Insights',` | Title twice (top bar, admin_dashboard.dart:543, and page; System Logs too, admin_logs.dart:89); second KPI design; 'Pending' vs 'Payment pending'; PKR vs Rs | One of each |
| G02-P29 | minor | hierarchy | S16 | admin_crm_insights.dart:76 | `const SectionToolbar(` | No period filter; four stacked tables | Filter + tabs |
| G02-P30 | major | destructive-confirm | S20 | firestore_health.dart:140 | `child: const Text('Reload now'),` | "Retry" has no button; reload discards typed work without warning | 'Check again'; confirm before reload |
| G02-P31 | minor | responsive | S20 | firestore_health.dart:122 | `child: Row(children: [` | A 152-character bold sentence beside the button: six or seven lines on a phone | Short headline; stacked |
| G02-P32 | major | status-clarity | S21 | admin_logs.dart:163 | `Icon(bad ? Icons.error_outline : Icons.check_circle_outline,` | Green tick on running / queued / held / not processed | Status pill with tones |
| G02-P33 | major | status-clarity | S24 | admin_logs.dart:301 | `return wa.any((x) => x is Map && x['ok'] != true);` | 'Failures only' drops red 'GAVE UP' rows; push failures never red | Filter = row rule |
| G02-P34 | major | status-clarity | S21 | admin_logs.dart:47 | `.limit(120)` | Only the newest 120, unsaid; 'No failed emails on record' may be untrue | Say it; load older; search; dates |
| G02-P35 | major | label-jargon | S23 | admin_logs.dart:110 | `Tab(text: 'GATEWAY JOBS'),` | System vocabulary in tabs and rows | Plain names; raw text behind 'Technical detail' |
| G02-P36 | minor | navigation-dead-end | S22 | admin_logs.dart:212 | `'No emails attempted yet. Quotation emails land here the '` | Names a setting, gives no link | Empty state with a button |
| G02-P37 | minor | responsive | S21 | admin_logs.dart:171 | `Text(meta,` | Title squeezed; ten-line detail blocks | Stacked row; collapsed detail |
| G02-P38 | minor | consistency | S21 | admin_logs.dart:31 | `DateFormat('d MMM, HH:mm:ss')` | Three time formats in one group | One helper |
| G02-P39 | major | error-state | S26 | admin_delivery.dart:176 | `final vendors = ref.watch(vendorsProvider).value ?? const <Vendor>[];` | Loading and failure read as 'No suppliers yet…' / 'Nothing distributed yet…'. (severity corrected: was blocker — whoever can open the tab is allowed all three reads, firestore.rules:365, :485, :517, so this is the first moments of a visit or a dropped read, not the normal state) | Skeleton, error, retry per block |
| G02-P40 | major | label-jargon | S28 | admin_delivery.dart:210 | `'Nothing distributed yet. This fills in once the Cloud '` | 'Cloud Functions', 'endpoint', 'master sheet', 'unconfigured', raw failure bodies | Plain wording + what to do |
| G02-P41 | major | navigation-dead-end | S28 | admin_delivery.dart:77 | `'phone, email or name, and a supplier must never receive it. '` | "press resend" — no resend here, rows not clickable; the real button is 'Re-send to vendors' on the REQUESTS tab (admin_hotel_desk.dart:2666) | Rows open the request / the vendor |
| G02-P42 | minor | consistency | S27 | admin_delivery.dart:195 | `_empty('No suppliers yet. Add them under Vendors.')` | 'suppliers' vs 'Vendors'; 'Pull every' vs the real label 'Pull frequency' | One word; real control names |
| G02-P43 | minor | responsive | S27 | admin_delivery.dart:310 | `Text(v.serviceKeys.join(' · '),` | Name squeezed or row overflows on a phone | Chips under the name |
| G02-P44 | minor | hierarchy | S26 | admin_delivery.dart:213 | `for (final f in fanouts.take(50)) _fanoutTile(f),` | Three long lists, no summary, no filter, 50 of 200 unsaid | Summary strip; 'Problems only'; load more |
| G02-P45 [added on verification] | major | error-state | S6 | admin_dashboard_home.dart:393 | `me.role == StaffRole.systemAdmin.id \|\|` | A System Admin outside Accounts is shown 'Accounts Pulse', the database refuses the read (firestore.rules:641-653), and the home screen says 'Could not load the books — open the Finance Dashboard for details.' for good; that section is not in their sidebar (admin_dashboard.dart:112-114, :167) | Show the block on the sidebar's finance rule only |
| G02-P46 [added on verification] | minor | label-jargon | S2 | admin_dashboard_home.dart:124 | `? 'Good night'` | 'Good night, <name>' as the greeting from 9 pm to 5 am — a goodbye on arrival | 'Good evening', or no time-of-day greeting |
| G02-P47 [added on verification] | minor | status-clarity | S7 | admin_dashboard_home.dart:462 | `DashboardProgressBar(` | A bar with no number or heading under each staff row; nothing says it is the win rate | Print the figure with a heading |
| G02-P48 [added on verification] | minor | error-state | S1 | widgets/admin_ui.dart:374 | `'A connection problem, not lost data. $e'` | The plain sentence is followed by raw exception text on the Dashboard, CRM Insights and all four log tabs (shared component) | Raw text behind 'Technical detail' |
| G02-P49 [added on verification] | minor | hierarchy | S25 | admin_logs.dart:423 | `title: '${r['body'] ?? '—'}',` | The whole WhatsApp message is the bold row title; 'sent' / 'queued' is small grey text | First line as title, status pill, expand for the rest |
| G02-P50 [added on verification] | minor | hierarchy | S21 | admin_logs.dart:109 | `Tab(text: 'EMAIL'),` | No failure count anywhere; four tabs must be opened one by one | Count on each tab; summary line |

Notes on confidence:
- G02-P4 and G02-P6 are read from the code and arithmetic (card width from the column rule at :322, paddings in dashboard_kpi_card.dart:54-55, 44px icon, 32px Montserrat ExtraBold). I did not run the app. The only image available (docs/admin-redesign/screenshots/before/redesign-dashboard.png) shows the card with a '—' value in light mode, so neither is confirmed visually.
- G02-P11: checked on verification. `leadsProvider` is a plain derived `Provider` (admin_providers.dart:333); `ref.invalidate` on it recomputes from `_rawInquiriesProvider` / `_rawBookingsProvider` and does not restart them. Riverpod 3 (pubspec: flutter_riverpod ^3.0.3, no `retry:` override at lib/main.dart:96) retries a failed provider by itself a limited number of times; the button adds nothing to that.
- G02-P6 re-done on verification: 1280 window − 248 rail − 32 page padding = 1000 → 4 columns → tile 238 − 40 padding − 44 icon − 8 gap = 146px for the value. Still not run in a browser.
- Severity rule used on verification, since the three blockers had no peer in the other groups: "blocker" is kept for something that stops staff doing the job or loses their work in normal use. A false zero that shows while a list loads, and an unconfirmed owner-only import into empty lists, are major.

## Business-logic flags (not UX fixes)

| Where | What the code does | Why it looks odd / may be intended |
|---|---|---|
| admin_dashboard_home.dart:49 | Lead figures narrowed to own department unless Super Admin or Accounts | Accounts sees the whole company's pipeline; probably intended |
| admin_dashboard_home.dart:571 | Department users also see activity entries with a blank department | Comment above says other departments' day must not be read; blank ones pass |
| admin_dashboard_home.dart:117 | 'Follow-ups due' = overdue + due within the next 24 hours | Reads as "today"; may be a deliberate look-ahead |
| admin_dashboard_home.dart:66 | 'Won this month' uses wonAt, else createdAt | Documented legacy fallback |
| admin_dashboard_home.dart:74 | 'Payment pending' = won and not received | Quoted-awaiting-payment not counted; documented as deliberate |
| admin_dashboard_home.dart:711 | 'Need booking' = rateSelected + awaitingCustomer | Awaiting-customer counted as needing a booking |
| admin_dashboard_home.dart:755 | 'Availability rate' shows `responseRate` | Label differs from the field; same label on the Procurement Desk |
| admin_dashboard_home.dart:822 | 'Outstanding' / 'Bank & cash' skip disabled parties and accounts | A disabled customer who owes money drops out. Money rule — confirm, do not change |
| admin_dashboard_home.dart:814 | 'Sales today' counts only live vouchers dated today | Test-pinned; unapproved entries invisible by design |
| admin_providers.dart:205 | Leads stream = newest 250 + 250; Leads & CRM widens it — by 'Load older leads' (admin_leads.dart:416) and by itself up to 1,000 for a department user with a thin share (admin_leads.dart:297-303) | Makes Dashboard / Insights totals partial, and dependent on another screen |
| admin_crm_insights.dart:60 | 'Actions today' counts only status, note, assign, update, followup | Other logged actions excluded |
| admin_crm_insights.dart:48 | Staff table omits unassigned leads; the dashboard shows '(unassigned)' | Two screens disagree |
| admin_crm_insights.dart:184 | Tables ranked by money won, then pipeline, then count | Deliberate and test-pinned; dashboard ranks by count |
| lib/data/models/cms_models.dart:28 | `Department.byId` falls back to Umrah Packages | May be a routing rule relied on elsewhere |
| firestore_health.dart:62 | Banner only after three failed checks, two minutes apart | About four minutes unable to save before being told; deliberate |
| firestore_health.dart:88 | Probe is a write the rules always refuse | Deliberate; rules and probe are a pair |
| admin_logs.dart:208 | Email row is "failed" whenever `ok` is not exactly true | A record with no `ok` shows red |
| admin_delivery.dart:367 | A send-out with suppliers and zero deliveries is red even if all are only 'not configured' | May be the intended alarm |
| lib/data/seed_frontend_data.dart:120 | Seeds sample group tickets (40 seats, 'available') whenever that list is empty | After a season is cleared, one click recreates sample inventory in a list anyone can read (firestore.rules:209) |
| admin_dashboard_home.dart:393 [added on verification] | 'Accounts Pulse' is offered to the System Admin role as well as Super Admins and Accounts staff | Sidebar (admin_dashboard.dart:112-114) and database rule (firestore.rules:641-647) both require the Accounts department, so the role only gets an error. Meant to see company money, or a leftover? (G02-P45) |
| admin_dashboard_home.dart:53 [added on verification] | A department user's figures are their slice of the newest 250 + 250 company-wide leads, with no reach-back | Leads & CRM treats the same thing as a fault and loads further back (admin_leads.dart:280-303). A proper fix is a query by department — a backend / index decision |
| admin_dashboard_home.dart:410 [added on verification] | 'Staff performance' (colleagues' lead counts, wins, win-rate bar) is shown to every staff login in the department | The comment calls it "the Main Admin's view" (:400-401). Should ordinary staff see colleagues' win rates? |
| admin_crm_insights.dart:46 [added on verification] | CRM Insights is never narrowed by department; any holder of crm.insights sees every department's counts and money columns | The Dashboard narrows the same leads for everyone but Super Admin and Accounts. Probably intended — confirm who is given crm.insights |
| admin_delivery.dart:344 [added on verification] | '<n> suppliers checked' counts every supplier in the pull record, including 'not configured' ones | The number reads higher than the sheets actually read |

## Must-keep behaviours found here

None of the named quotation behaviours live in these files: no autosave drafts, no popup-guided quotation creation, no validity indicator, no per-row Open/Edit/Download/Print/WhatsApp/Duplicate actions, no voucher picker, no Urdu/English print-language gate, no PDF theme selection. What is here and must survive a restyle:

- **KPI strip** on the Dashboard with the 5/4/3/2 column rule (admin_dashboard_home.dart:322, :679) and on CRM Insights (admin_crm_insights.dart:83).
- **Money rule for 'Sales today' / 'Received today'** (admin_dashboard_home.dart:814-820) — test/dashboard_and_aging_test.dart, group 'Sales today counts what the rest of the screen counts' (7 tests). The test keeps its own copy of the sum (test line 51) built on `isLiveTxn`, so it pins the rule, not the widget.
- **`rs()` money format** 'Rs 45,000' / '(Rs 45,000)' (widgets/admin_ui.dart:994).
- **Golden** test/admin_redesign_golden_test.dart:165-203 'redesign: dashboard components' renders `DashboardSectionHeader`, `DashboardKpiCard`, `DashboardPanel` → goldens/redesign-dashboard.png. A restyle must regenerate it on purpose.
- **AsyncSection states** (widgets/admin_ui.dart:339) — test/console_states_test.dart pins the skeleton key 'console-skeleton', the denied wording, the connection wording and 'Try again'.
- **Pulses gated outside the widget** so no stream is opened that the login cannot read (admin_dashboard_home.dart:381-398). The systemAdmin branch at :393 currently breaks that promise (G02-P45).
- **CRM arithmetic and ranking** (`LeadPerf`, `groupLeads`, `campaignOf`, `sourceOf`, `rankedByValue`) — test/marketing_perf_test.dart (16 tests). Campaign and Source stay separate tables.
- **One rows() list feeds the table, the Excel export and the PDF export** (admin_crm_insights.dart:193-210).
- **Export Excel (.xlsx) and Export PDF** (admin_crm_insights.dart:221, :229). The PDF is the shared branded report layout — do not change the document.
- **Connection banner logic**: probe every 120 s, three strikes, clears on first success, 'Reload now' (firestore_health.dart:62-113).
- **System Logs**: read-only; newest-first ordering at the query; loading / denied / empty rendered differently; 'Failures only' filter; **masked phone numbers** (`_maskPhone`, admin_logs.dart:383).
- **Delivery**: `FanoutRecord` parsing and counts — test/delivery_test.dart (7 tests); supplier URL never rendered (admin_delivery.dart:315-317); six supplier states including the neutral transient one (:249-288); held = amber, failed = red; only failures expanded (:416-424); server error codes `pii_in_payload`, `empty_requirement_payload` unchanged.

Added on verification:
- **Department narrowing** of the Dashboard lead figures (admin_dashboard_home.dart:49-55) and of the activity feed (:565-574) — a privacy rule, not a layout choice.
- **Breakpoints measured on the content pane, not the window** (`_paneWidth`, admin_dashboard_home.dart:651; 760 for the banner, 1000 for the two-panel rows), so the tile grid and the panels agree.
- **'Awaiting payment' is not 'Payment pending'** (admin_dashboard_home.dart:739-749): the procurement tile and the lead tile count different things and must not share a label on one page.
- **A log tab keeps its rows while the stream refreshes**; the loading / error view is used only when there is no value yet (admin_logs.dart:199, :241, :291, :398).
- **check_density.mjs** (tool/build/check_density.mjs:62) — see "Hard constraints touched".

Test grep used: `grep -rln "Leads Pulse\|Failures only\|Reload now\|Sync website content\|Supplier health\|...\|DashboardKpiCard\|FanoutRecord\|groupLeads\|console-skeleton" test tool` → test/console_states_test.dart, test/delivery_test.dart, test/marketing_perf_test.dart, test/dashboard_and_aging_test.dart, test/admin_redesign_golden_test.dart. **No test pins any visible label of these five screens** ('Leads Pulse', 'Failures only', 'Reload now', 'Supplier health' etc. appear in no test).

## Backend contract touched

**Gateway (POST /admin/gateway): none.** No file in this group imports `admin_api.dart` or calls a gateway action. System Logs only reads the `gatewayJobs` records the server writes.

**HTTP endpoints: none.**

| Kind | Name | Where |
|---|---|---|
| firestore-read | `inquiries` (newest 250, shared window) via leadsProvider | admin_providers.dart:218 |
| firestore-read | `bookings` (newest 250) via leadsProvider | admin_providers.dart:231 |
| firestore-read | `activity` (orderBy at desc, limit 80) | admin_providers.dart:432 |
| firestore-read | `staff` (all) for names on CRM Insights | admin_providers.dart:129 |
| firestore-read | `staff/<own email>` (staffSelfProvider; the two owner emails are answered in code without a read) | admin_providers.dart:44 |
| firestore-read | `hotelRequests` (limit 400) via deskMetricsProvider | admin_hotel_desk.dart:65 |
| firestore-read | `hotelQuotes` (limit 2000) via deskMetricsProvider | admin_hotel_desk.dart:192 |
| firestore-read | exchange rates (procurementFxProvider) | admin_hotel_desk.dart:131 |
| firestore-read | `finTxns` (unbounded) | lib/data/finance_providers.dart:42 |
| firestore-read | `parties` | lib/data/finance_providers.dart:31 |
| firestore-read | `finAccounts` | lib/data/finance_providers.dart:25 |
| firestore-write | `seedFrontendData()` from 'Sync website content' | admin_dashboard_home.dart:274 |
| firestore-write | `packages`, `categories`, `services`, `rates`, `groupTickets`, `docRequirements` (seed, only when empty) | lib/data/seed_frontend_data.dart:28, :45, :58, :73, :125, :164 |
| firestore-write | `_canary/probe` (always-denied probe write) | firestore_health.dart:89 |
| other | `reloadPage()` browser reload | firestore_health.dart:139 |
| other | `exportSheet` (.xlsx download) | admin_crm_insights.dart:221 |
| other | `exportPdf` (branded report PDF) | admin_crm_insights.dart:229 |
| firestore-read | `emailLog` (orderBy at desc, limit 120) | admin_logs.dart:55 |
| firestore-read | `gatewayJobs` (same) | admin_logs.dart:57 |
| firestore-read | `notificationOutbox` (same) | admin_logs.dart:59 |
| firestore-read | `internalMessages` (same) | admin_logs.dart:61 |
| firestore-read | `requestFanout` (orderBy at desc, limit 200) | admin_delivery.dart:118 |
| firestore-read | `vendorPulls` (orderBy at desc, limit 40) | admin_delivery.dart:158 |
| firestore-read | `vendors` | admin_hotel_desk.dart:78 |
| firestore-read | `settings/docs` — document settings read by `exportPdf` [added on verification] | lib/core/utils/export/pdf_branding.dart:291 |

## Design-system usage (numbers from grep over these nine files only)

Commands, with `F` = the nine files listed under "Files covered":

```
grep -ohE '<pattern>' $F | wc -l      # total occurrences
grep -cE  '<pattern>' $F              # per-file line counts
```

| What | Pattern | Total | Where |
|---|---|---|---|
| Raw `Color(0x…)` literals | `Color\(0x[0-9A-Fa-f]+\)` | 6 | dashboard_home 3 (:238, :247, :254), logs 1 (:155), delivery 2 (:334, :377) |
| `Colors.<name>` | `\bColors\.[a-zA-Z]+` | 7 | dashboard_home 6, section_header 1 |
| `cc.<name>` (older console palette) | `\bcc\.[a-zA-Z0-9]+` | 87 | dashboard_home 26, delivery 27, logs 12, crm_insights 11, firestore_health 5, dashboard/* 0 |
| `AppColors.*` (fixed, not dark-aware) | `\bAppColors\.[a-zA-Z0-9]+` | 17 on one line + 3 split over two lines = **20** (corrected on verification) | kpi_card 5, panel 4, dashboard_home 6 (:158-160, and `AppColors` / `.textPrimary` split at :445, :495, :612), progress_bar 2, section_header 1 |
| `AdminColors.*` | `\bAdminColors\.` | **0** | — |
| `AdminSpacing/Radius/Shadow.*` | `\bAdmin(Spacing\|Radius\|Shadow)\.` | **0** | — |
| `AppSpace.*` | `\bAppSpace\.` | 75 | dashboard_home 30, crm_insights 14, delivery 10, logs 6, kpi_card 3, panel 3, section_header 1 |
| `fontSize:` literals | `fontSize: *[0-9.]+` | 37 | delivery 18, dashboard_home 10, logs 3, crm_insights 2, kpi_card 2, panel 1, section_header 1 |
| `TextStyle(` | `\bTextStyle\(` | 1 | dashboard_home :220 |
| `AppType.*` | `\bAppType\.[a-zA-Z0-9]+` | 55 | delivery 19, dashboard_home 18, crm_insights 9, logs 4, kpi_card 2, others 1 each |
| `GoogleFonts.*` | `\bGoogleFonts\.` | 0 | — |
| ElevatedButton | | 0 | — |
| FilledButton | | 0 | (one inside the shared AsyncSection, 'Try again') |
| OutlinedButton | `\bOutlinedButton(\.icon)?\(` | 3 | 'Sync website content', 'Refresh', 'Reload now' |
| TextButton | | 0 | — |
| IconButton | `\bIconButton\(` | 2 | crm_insights :218, :226 — both have tooltips ('Export Excel', 'Export PDF'); **0 without tooltip** |
| SnackBar | `\bSnackBar\(` | 1 | dashboard_home :277 |
| AlertDialog / showDialog / bottom sheet / popup menu | | 0 | — |
| CircularProgressIndicator | | 0 | — |
| LinearProgressIndicator | | 1 | dashboard_home :551 |
| Skeleton widgets used directly | `Skeleton` | 0 | (skeleton arrives through AsyncSection) |

`fontSize:` values used: 11 (×8), 11.5 (×7), 12 (×3), 12.5 (×3), 13 (×3), 15 (×3), 10.5 (×2), 13.5 (×2), 9, 9.5, 10, 17, 32, 34 — fourteen sizes.

Shared components used: `AsyncSection` 6 (dashboard 1, crm 1, logs 4), `SectionToolbar` 2, `StatCard` 7 (crm), `AdminPanel` 2 (crm), `DataTable` 1 (crm), `AppTable` 0, `EmptyState` 0, `ListTile` 3, `FilterChip` 1, `TabBar` 1, `DashboardKpiCard` 2 call sites, `DashboardPanel` 4, `DashboardSectionHeader` 4, `DashboardProgressBar` 1. Local one-off helpers that duplicate shared ones: `_DashboardEmpty` (dashboard), `_emptyNote` and `_logTile` (logs), `_empty`, `_vendorHealth`, `_pullTile`, `_fanoutTile` (delivery) — three private copies of "bordered note" and "log row".

Failure tint `Color(0x0BB3442E)` is a hard-coded red at 4% used three times instead of a token derived from `cc.error`.

## Redesign recommendations

Behaviour and backend calls stay identical in every item below.

**Pattern A — "Overview page" (Dashboard, CRM Insights).**
- Layout: page header (title once, short context line, period/window note, at most one primary button), then KPI strip, then cards in a two-column grid that becomes one column under ~760px.
- One **KPI tile** component for the whole console (replaces `DashboardKpiCard` and `StatCard`): theme-aware, label ≥12px, value that scales to fit, optional tap target, built-in skeleton and error state. Two per row at 390px.
- One **content card** (replaces `DashboardPanel` and `AdminPanel`): title, optional 'View all' link, body, built-in empty / loading / error slots.
- **Dashboard:** greeting becomes a compact header (name, role, date). First block is "Needs you today": follow-ups (sorted, overdue badge, rows open the lead) and payments to chase. Then role-based KPI strips (leads; procurement if `procurement.view`; accounts if allowed), each loading and failing independently so a login without lead access still gets a home page; the accounts strip is shown on the sidebar's finance rule and no wider (G02-P45). Staff / campaign cards become top-5 summaries of the Insights tables with the same names and ranking. Primary action: none on the page itself; if the shell offers a global "New" button, that is the primary. 'Sync website content' leaves the page (Website Content or Settings, with a confirmation and busy state).
- **CRM Insights:** header with the window note ("latest 500 leads") and a single 'Export' menu (Excel / PDF for the current tab) as the primary action. The four tables become tabs: Campaign | Source | Department | Staff, on the shared table with a sticky first column and sortable headers; on a phone each row is a card (name, Won, Won Rs, Pipeline Rs, "more"). Team activity as a side card with "Showing 30 of N".

**Pattern B — "Log / health page" (System Logs four tabs, DELIVERY three blocks).**
- One **log row** component: title, status pill (Sent / Delivered / Waiting / Held / Failed — never a green tick for "not failed"), time in the console's single format, one plain sentence, and a collapsed 'Technical detail' for raw server text.
- Header: title, 'Problems only' filter chip (same rule as the row colour), search, date range, a line "Showing latest 120 · Load older", and a failure count on each tab (G02-P50).
- States: skeleton rows; designed empty state that says what will appear here and links to the relevant setting; explained error with retry — per tab / per block.
- **System Logs:** tabs renamed 'Emails', 'Google Sheets actions', 'Staff alerts', 'Office WhatsApp queue'. No primary action (read-only). Keep phone masking.
- **DELIVERY:** summary strip on top (suppliers reachable / failing / not set up; last send-out; last check). 'Supplier health' rows open the vendor's setup; 'Recent distributions' rows open the request (where resend already exists); 'Recent pulls' renamed in plain words. Still no write actions on this tab.
- Phone: rows stack (title, pill, time on separate lines); filter chips scroll horizontally; tabs stay scrollable.

**Pattern C — "System banner" (connection warning).**
- One slim banner component for the shell: icon, short headline ("Not saving — connection lost"), one line of detail, 'Check again' (runs the existing probe) and 'Reload' (confirm first: "Anything not yet saved on this page will be lost"). On a phone the buttons go under the text. Show "Back online" briefly when the probe recovers. Timing and probe unchanged.

**Cross-cutting.**
- One empty-state component; retire `_DashboardEmpty`, `_emptyNote`, `_empty`.
- One date-time helper (the group currently uses 'd MMM, h:mm a', 'd MMM, HH:mm' and 'd MMM, HH:mm:ss').
- One vocabulary: "Won" (not also "Converted"), "Open leads" (not "Pending"), "Vendors" or "Suppliers" (pick one), "Rs" (not also "PKR").
- Dashboard tiles and rows need a way to open another section with a preset filter; today the shell has no per-section URL, so this depends on the navigation work.

## Refuted on verification

None. All 44 of the auditor's problems were opened at the cited line and found in the code, and none is already handled by a shared wrapper, a parent or a confirm step. What changed instead:

- **Severity corrected (5):** G02-P1, G02-P2, G02-P39 (blocker → major); G02-P3, G02-P22 (major → minor).
- **Facts or lines corrected (7):** G02-P7 (Leads & CRM also widens the window by itself; department users get a slice), G02-P11 (what the button does, stated without the hedge), G02-P19 ('Super Admin' is admin_providers.dart:60, and the other owner is greeted 'CEO'), G02-P26 (which records are affected), G02-P28 (System Logs repeats its title too), G02-P31 (152 characters, not 190), G02-P41 (the real button label and where it is).
- **Also corrected outside the problem list:** `AppColors.*` count 17 → 20; the 'Load older' business flag; the "pulses gated outside the widget" must-keep; S6's access line.
- **Added:** widget G02-S30; problems G02-P45 to G02-P50; five business flags; five must-keep items; one backend read (`settings/docs`).
