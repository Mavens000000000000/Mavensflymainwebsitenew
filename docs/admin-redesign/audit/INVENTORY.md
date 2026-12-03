# Console inventory: every screen, dialog and panel

Generated from the 15 group files (G01, G02, G03, G04, G05, G06, G07, G08, G09, G10, G11, G12, G13, G14, GX). 369 entries. Columns copied from the audit; 'design system' says whether the screen uses the older console kit, the newer one, or a mix.


## G01 · Console shell: sign-in, navigation, sidebar, top bar, notifications

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G01-S1 | Opening the MavensFly console… | page | Shell | lib/core/routing/app_router.dart:99 | none | spinner | n/a | n/a | ok | old |
| G01-S2 | The console failed to load | page | Shell | lib/core/routing/app_router.dart:634 | Try again | n/a | n/a | raw | ok | old |
| G01-S3 | The console failed to render | page | Shell | lib/core/routing/app_router.dart:695 | Try again | n/a | n/a | raw | risky | old |
| G01-S4 | Connecting to the backend… / Could not reach the backend | page | Shell | lib/features/admin/admin_screen.dart:63 | Try again | spinner | n/a | explained | ok | old |
| G01-S5 | Session check (bare spinner) / Auth error | page | Shell | lib/features/admin/admin_screen.dart:50 | none | spinner | n/a | raw | ok | old |
| G01-S6 | Sign in | page | Shell | lib/features/admin/admin_screen.dart:158 | Sign in | spinner | n/a | explained | ok | old |
| G01-S7 | STAFF PORTAL (left panel of Sign in) | panel | Shell | lib/features/admin/admin_screen.dart:512 | none | n/a | n/a | n/a | ok | old |
| G01-S8 | Set your own password | page | Shell | lib/features/admin/admin_screen.dart:623 | Save & Continue | none | n/a | generic | ok | old |
| G01-S9 | Checking your access… | page | Shell | lib/features/admin/admin_dashboard.dart:374 | none | spinner | n/a | n/a | ok | old |
| G01-S10 | Could not check your access | page | Shell | lib/features/admin/admin_dashboard.dart:394 | Try again | n/a | n/a | raw | ok | mixed |
| G01-S11 | Awaiting access | page | Shell | lib/features/admin/admin_dashboard.dart:432 | Sign out | n/a | n/a | n/a | ok | mixed |
| G01-S12 | Console frame (rail + top bar + the selected section) | page | Shell | lib/features/admin/admin_dashboard.dart:253 | none | n/a | n/a | n/a | risky | mixed |
| G01-S13 | CONSOLE (navigation rail, expanded) | panel | Shell | lib/features/admin/widgets/admin_sidebar.dart:34 | none | n/a | none | n/a | ok | mixed |
| G01-S14 | Collapsed icon rail and 'Collapse' toggle | widget | Shell | lib/features/admin/widgets/admin_sidebar.dart:385 | Collapse | n/a | n/a | n/a | ok | mixed |
| G01-S15 | Navigation drawer (phone and tablet) | panel | Shell | lib/features/admin/admin_dashboard.dart:530 | none | n/a | n/a | n/a | ok | mixed |
| G01-S16 | Signed-in person card (foot of the rail) | widget | Shell | lib/features/admin/widgets/admin_sidebar.dart:315 | none | n/a | n/a | n/a | ok | mixed |
| G01-S17 | Top bar (back / forward, group › section title, date, bell, dark mode… | widget | Shell | lib/features/admin/widgets/admin_topbar.dart:32 | none | n/a | n/a | n/a | breaks | mixed |
| G01-S18 | Account menu | menu | Shell | lib/features/admin/widgets/admin_topbar.dart:261 | Sign out | n/a | n/a | n/a | ok | old |
| G01-S19 | Notifications | dialog | Shell | lib/features/admin/admin_dashboard.dart:589 | Mark all read | none | plain | silent | risky | old |
| G01-S20 | My notifications | dialog | Shell | lib/features/admin/admin_notify_matrix.dart:299 | Save | none | n/a | generic | risky | old |
| G01-S21 | Cannot reach the database (red banner) | banner | Shell | lib/features/admin/firestore_health.dart:44 | Reload now | n/a | n/a | explained | risky | old |
| G01-S22 | Layout helpers (AdaptiveRow, DualPane, ResponsivePage, MoneyText) | widget | Shared | lib/features/admin/widgets/admin_responsive.dart:47 | none | n/a | n/a | n/a | ok | old |
| G01-S23 | Notification events | dialog | Settings | lib/features/admin/admin_notify_matrix.dart:41 | Save | none | n/a | generic | breaks | old |

## G02 · Dashboard home, CRM insights, system health, logs and delivery

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G02-S1 | Dashboard | section | Dashboard | lib/features/admin/admin_dashboard_home.dart:25 | none | skeleton | n/a | explained | risky | mixed |
| G02-S2 | Greeting banner ('Good morning, <first name>') | banner | Dashboard | lib/features/admin/admin_dashboard_home.dart:143 | none | n/a | n/a | silent | ok | old |
| G02-S3 | Leads Pulse | panel | Dashboard | lib/features/admin/admin_dashboard_home.dart:309 | none | skeleton | none | explained | risky | mixed |
| G02-S4 | Pipeline & Payments | panel | Dashboard | lib/features/admin/admin_dashboard_home.dart:359 | none | skeleton | none | explained | risky | mixed |
| G02-S5 | Procurement Pulse | panel | Dashboard | lib/features/admin/admin_dashboard_home.dart:705 | none | none | none | silent | risky | mixed |
| G02-S6 | Accounts Pulse | panel | Dashboard | lib/features/admin/admin_dashboard_home.dart:771 | none | blank | none | generic | risky | mixed |
| G02-S7 | Staff performance | panel | Dashboard | lib/features/admin/admin_dashboard_home.dart:411 | none | skeleton | designed | explained | ok | mixed |
| G02-S8 | Campaign & source performance | panel | Dashboard | lib/features/admin/admin_dashboard_home.dart:476 | none | skeleton | designed | explained | ok | mixed |
| G02-S9 | Follow-ups due | panel | Dashboard | lib/features/admin/admin_dashboard_home.dart:522 | none | skeleton | plain | explained | ok | mixed |
| G02-S10 | Daily work report | panel | Dashboard | lib/features/admin/admin_dashboard_home.dart:549 | none | spinner | plain | explained | ok | mixed |
| G02-S11 | KPI card (DashboardKpiCard) | widget | Shared | lib/features/admin/dashboard/dashboard_kpi_card.dart:13 | none | n/a | n/a | n/a | risky | mixed |
| G02-S12 | Dashboard panel (DashboardPanel) | widget | Shared | lib/features/admin/dashboard/dashboard_panel.dart:12 | none | n/a | n/a | n/a | ok | mixed |
| G02-S13 | Section header (DashboardSectionHeader) | widget | Shared | lib/features/admin/dashboard/dashboard_section_header.dart:11 | none | n/a | n/a | n/a | ok | mixed |
| G02-S14 | Progress bar (DashboardProgressBar) | widget | Shared | lib/features/admin/dashboard/dashboard_progress_bar.dart:11 | none | n/a | n/a | n/a | ok | mixed |
| G02-S15 | Dashboard empty state (_DashboardEmpty) | widget | Dashboard | lib/features/admin/admin_dashboard_home.dart:872 | none | n/a | designed | n/a | ok | old |
| G02-S16 | CRM Insights | section | CRM Insights | lib/features/admin/admin_crm_insights.dart:23 | none | skeleton | plain | explained | risky | old |
| G02-S17 | CRM Insights KPI cards | panel | CRM Insights | lib/features/admin/admin_crm_insights.dart:83 | none | skeleton | none | silent | risky | old |
| G02-S18 | Campaign performance / Source performance / Department performance / … | panel | CRM Insights | lib/features/admin/admin_crm_insights.dart:174 | none | skeleton | plain | explained | risky | old |
| G02-S19 | TEAM ACTIVITY — TODAY | panel | CRM Insights | lib/features/admin/admin_crm_insights.dart:137 | none | none | plain | silent | ok | old |
| G02-S20 | Connection warning banner ('Cannot reach the database…') | banner | Shell | lib/features/admin/firestore_health.dart:44 | Reload now | n/a | n/a | explained | risky | old |
| G02-S21 | System Logs | section | System Logs | lib/features/admin/admin_logs.dart:63 | none | skeleton | plain | explained | risky | old |
| G02-S22 | EMAIL (System Logs tab) | tab | System Logs | lib/features/admin/admin_logs.dart:188 | none | skeleton | plain | explained | risky | old |
| G02-S23 | GATEWAY JOBS (System Logs tab) | tab | System Logs | lib/features/admin/admin_logs.dart:230 | none | skeleton | plain | explained | risky | old |
| G02-S24 | NOTIFICATIONS (System Logs tab) | tab | System Logs | lib/features/admin/admin_logs.dart:277 | none | skeleton | plain | explained | risky | old |
| G02-S25 | INTERNAL QUEUE (System Logs tab) | tab | System Logs | lib/features/admin/admin_logs.dart:386 | none | skeleton | plain | explained | risky | old |
| G02-S26 | DELIVERY (Procurement Desk tab) | tab | Procurement Desk | lib/features/admin/admin_delivery.dart:171 | none | none | plain | silent | risky | old |
| G02-S27 | Supplier health | panel | Procurement Desk | lib/features/admin/admin_delivery.dart:184 | none | none | plain | silent | risky | old |
| G02-S28 | Recent distributions | panel | Procurement Desk | lib/features/admin/admin_delivery.dart:199 | none | none | plain | silent | ok | old |
| G02-S29 | Recent pulls | panel | Procurement Desk | lib/features/admin/admin_delivery.dart:215 | none | none | plain | silent | ok | old |
| G02-S30 | KPI row (_KpiWrap) | widget | Dashboard | lib/features/admin/admin_dashboard_home.dart:661 | none | n/a | n/a | n/a | risky | mixed |

## G03 · Quotations — creation flow and builder

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G03-S1 | Quotations (tabs: QUOTATIONS / BOOKINGS & VOUCHERS / MASTERS) | section | Quotations | lib/features/admin/widgets/admin_quotation_button.dart:30 | none | n/a | n/a | n/a | risky | old |
| G03-S2 | Quotation (navy shortcut button) | widget | Shell | lib/features/admin/widgets/admin_quotation_button.dart:79 | Quotation | n/a | n/a | n/a | ok | old |
| G03-S3 | New quotation — what are you quoting? | dialog | Quotations | lib/features/admin/quotation/quotation_new_flow.dart:32 | Continue | n/a | n/a | n/a | breaks | old |
| G03-S4 | Who is this quotation for? | dialog | Quotations | lib/features/admin/quotation/quotation_new_flow.dart:243 | Create draft & open builder | n/a | n/a | none | risky | old |
| G03-S5 | New quotation — <service> / <MFLY number> — <service> (the builder pa… | page | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:1144 | Next (every step but the last); Save quotation (last step) | spinner | n/a | explained | risky | old |
| G03-S6 | Quotation actions (three-dot menu in the builder's top bar) | menu | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:1261 | none | none | n/a | generic | ok | old |
| G03-S7 | Step rail (numbered steps with the validity indicator) | widget | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:3445 | none | n/a | n/a | n/a | risky | old |
| G03-S8 | You have an autosaved draft for <customer> … (restore banner) | banner | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:1090 | Restore draft | n/a | n/a | n/a | risky | old |
| G03-S9 | Saved-quotation load banner (loading bar / could not load / saved in … | banner | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:524 | none | spinner | n/a | explained | ok | old |
| G03-S10 | Type & customer (step 1) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:1349 | Next | n/a | n/a | none | risky | old |
| G03-S11 | Hotels (step: Hotel lines) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:1510 | Next | spinner | plain | explained | risky | old |
| G03-S12 | Visas (step: Visa lines) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:1687 | Next | spinner | plain | explained | risky | old |
| G03-S13 | Transport & Ziyarat (step) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:1804 | Next | spinner | plain | explained | risky | old |
| G03-S14 | Flights / Tours / Other (step) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:1979 | Next | spinner | plain | explained | risky | old |
| G03-S15 | Price summary (step) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:2171 | Next | n/a | n/a | none | breaks | old |
| G03-S16 | Payments & review (last step) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:2466 | Save quotation | spinner | plain | explained | risky | old |
| G03-S17 | Proforma theme and Document language (pickers on the last step) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:2598 | none | n/a | n/a | n/a | ok | old |
| G03-S18 | Readiness check (checklist card on the last step) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:3323 | none | n/a | n/a | n/a | ok | old |
| G03-S19 | Change status (on the last step) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:2809 | Update status | spinner | n/a | explained | ok | old |
| G03-S20 | Save PDF to Drive and stored-PDF actions (on the last step) | panel | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:2755 | Save PDF to Drive | spinner | n/a | explained | risky | old |
| G03-S21 | Sticky action bar (bottom of the builder) | widget | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:3608 | Next / Save quotation | spinner | n/a | n/a | ok | old |
| G03-S22 | Document (drop-down in the action bar, tooltip 'Document actions') | menu | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:3692 | none | none | n/a | generic | ok | old |
| G03-S23 | Date picker (Material calendar) | dialog | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:3093 | OK | n/a | n/a | none | ok | old |
| G03-S24 | Pick from masters (rate picker on every line card) | widget | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:3192 | none | spinner | plain | explained | ok | old |
| G03-S25 | Autosave chip ('Autosave on' / 'Autosaved 14:32') | widget | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:1054 | none | n/a | n/a | silent | ok | old |
| G03-S26 | Masters could not load (…). You can still type each line by hand. (no… | banner | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:3265 | none | n/a | n/a | explained | ok | old |
| G03-S27 | Save result box ('Not saved. …' with 'Retry save with the SAME number… | banner | Quotations | lib/features/admin/quotation/admin_quotation_builder.dart:2684 | Retry save with the SAME number (only after a failed save t… | spinner | n/a | explained | ok | old |

## G04 · Quotations list, quotation bookings, masters, PDF actions and vouchers

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G04-S1 | Quotations | tab | Quotations | lib/features/admin/quotation/admin_quotation_list.dart:78 | New quotation | skeleton | plain | explained | breaks | old |
| G04-S2 | KPI strip (Drafts / Sent to customer / Confirmed / Follow-up needed) | widget | Quotations | lib/features/admin/quotation/admin_quotation_list.dart:627 | none | n/a | n/a | n/a | risky | old |
| G04-S3 | Continue where you left off | banner | Quotations | lib/features/admin/quotation/admin_quotation_list.dart:683 | Continue building | n/a | n/a | n/a | risky | old |
| G04-S4 | Numbering notice ('Numbers are issued by the web app on save…') | banner | Quotations | lib/features/admin/quotation/admin_quotation_list.dart:452 | none | n/a | n/a | silent | ok | old |
| G04-S5 | Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on… | widget | Quotations | lib/features/admin/quotation/admin_quotation_list.dart:797 | Open / Edit | none | n/a | generic | breaks | old |
| G04-S6 | More actions (Preview PDF / Copy link / Email) | menu | Quotations | lib/features/admin/quotation/admin_quotation_list.dart:879 | none | n/a | n/a | silent | ok | old |
| G04-S7 | Bookings & vouchers | tab | Quotations | lib/features/admin/quotation/admin_quotation_bookings.dart:104 | none | n/a | n/a | n/a | risky | old |
| G04-S8 | CONFIRMED BOOKINGS | tab | Quotations | lib/features/admin/quotation/admin_quotation_bookings.dart:179 | Issue voucher | skeleton | plain | explained | breaks | old |
| G04-S9 | VOUCHERS | tab | Quotations | lib/features/admin/quotation/admin_quotation_bookings.dart:425 | Issue voucher | spinner | plain | explained | risky | old |
| G04-S10 | Pick a confirmed quotation (voucher picker) | panel | Quotations | lib/features/admin/quotation/admin_quotation_bookings.dart:723 | none | spinner | plain | generic | ok | old |
| G04-S11 | Issued this session | panel | Quotations | lib/features/admin/quotation/admin_quotation_bookings.dart:663 | none | n/a | none | n/a | risky | old |
| G04-S12 | Rate masters | tab | Quotations | lib/features/admin/quotation/admin_quotation_masters.dart:21 | none | spinner | plain | explained | ok | old |
| G04-S13 | HOTEL / VISA / TRANSPORT + ZIYARAT / SERVICE CATALOG (rate master tab… | tab | Quotations | lib/features/admin/quotation/admin_quotation_masters.dart:196 | none | spinner | plain | explained | ok | old |
| G04-S14 | QUOTATION TYPES | tab | Quotations | lib/features/admin/quotation/admin_quotation_masters.dart:293 | none | none | n/a | n/a | ok | old |
| G04-S15 | RATE CHANGE LOG | tab | Quotations | lib/features/admin/quotation/admin_quotation_masters.dart:338 | none | none | plain | n/a | ok | old |
| G04-S16 | Masters are admin-only | panel | Quotations | lib/features/admin/quotation/admin_quotation_masters.dart:91 | none | n/a | n/a | n/a | ok | old |
| G04-S17 | Stored-PDF actions (Preview PDF / Print PDF / Download PDF / WhatsApp… | widget | Shared | lib/features/admin/quotation/quotation_pdf_actions.dart:172 | none | n/a | plain | silent | ok | old |
| G04-S18 | PDF actions (compact menu) | menu | Shared | lib/features/admin/quotation/quotation_pdf_actions.dart:238 | none | n/a | n/a | silent | ok | old |
| G04-S19 | Issue-and-open voucher (snackbar 'Voucher <number> for <subject>') | widget | Shared | lib/features/admin/voucher_action.dart:30 | none | none | n/a | raw | ok | old |
| G04-S20 | <subject> is not ready for a voucher | dialog | Shared | lib/features/admin/voucher_action.dart:43 | Close | n/a | n/a | n/a | ok | old |
| G04-S21 | Download voucher PDF (finance row button) | widget | Vouchers | lib/features/admin/widgets/voucher_pdf_button.dart:19 | none | none | n/a | silent | ok | old |
| G04-S22 | Sample rows notice ('Sample rows for now — the live masters need the … | banner | Quotations | lib/features/admin/quotation/admin_quotation_masters.dart:127 | none | n/a | n/a | n/a | ok | old |

## G05 · Procurement Desk (part 1 of 2): desk shell, request queue, registers, diagnostics, margins and the request dialog

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G05-S1 | Procurement Desk | section | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:2114 | New request | skeleton | n/a | explained | breaks | old |
| G05-S2 | Guides (menu: Staff guide (PDF) / Supplier guide (PDF)) | menu | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:2261 | none | none | n/a | silent | ok | old |
| G05-S3 | KPI strip (TODAY, AWAITING VENDORS, QUOTES IN, AVAILABLE, NOT AVAILAB… | widget | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:2333 | none | none | n/a | silent | risky | old |
| G05-S4 | REQUESTS (tab) | tab | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:2395 | none | n/a | plain | n/a | breaks | old |
| G05-S5 | Quick view (request peek) | panel | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:2702 | Open | n/a | n/a | n/a | ok | old |
| G05-S6 | More actions (request row menu) | menu | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:2583 | none | none | n/a | raw | risky | old |
| G05-S7 | Central Leads register | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:599 | Create the sheet | none | plain | raw | risky | old |
| G05-S8 | Confirmed Booking Data | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:781 | Create the booking sheet | none | plain | raw | risky | old |
| G05-S9 | Connect existing sheet | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:1040 | Connect | none | n/a | generic | ok | old |
| G05-S10 | Diagnostics | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:1080 | none | spinner | n/a | raw | risky | old |
| G05-S11 | Sheet codes | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:1593 | none | blank | plain | silent | risky | old |
| G05-S12 | Margins & currency | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:1724 | Save | none | n/a | generic | breaks | old |
| G05-S13 | Send <request number> to vendors / Re-send <request number> to vendor… | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:3012 | Send | spinner | plain | explained | ok | old |
| G05-S14 | Communications — <request number> | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:3296 | none | spinner | plain | silent | ok | old |
| G05-S15 | Delete <request number>? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:3757 | Delete | none | n/a | raw | ok | old |
| G05-S16 | <request number> — <customer name> (request dialog) | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:3849 | Set final rate | skeleton | plain | explained | breaks | old |
| G05-S17 | <request number> — complete submission | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:3566 | none | blank | plain | silent | risky | old |
| G05-S18 | Document image viewer (no title) | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:3737 | none | none | n/a | none | ok | old |
| G05-S19 | Final confirmed rate (PKR) | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4060 | Confirm rate | none | n/a | silent | ok | old |
| G05-S20 | Cancel <request number>? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4173 | Cancel request | none | n/a | generic | ok | old |
| G05-S21 | Supplier booking card ('Booking filed by <vendor>' / 'ISSUED by <vend… | widget | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4214 | Issue voucher | spinner | blank | explained | risky | old |
| G05-S22 | Ask the vendor to book / Tell the vendor to issue | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4394 | Send booking request / Confirm payment & issue | none | n/a | explained | risky | old |
| G05-S23 | Approve this quotation? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4485 | Approve | none | n/a | raw | risky | old |
| G05-S24 | Ask <vendor> to re-quote / Reject this quote / Reopen this quote | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4568 | Send request / Reject / Reopen | none | n/a | silent | ok | old |
| G05-S25 | Quotation tile (vendor, BEST VALUE / CHEAPEST, price, PDF / email / W… | widget | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4670 | Approve | n/a | n/a | raw | breaks | old |
| G05-S26 | Remove media? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4855 | Remove | none | n/a | silent | ok | old |
| G05-S27 | Quotation emailed / Email not sent | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:5010 | none | none | n/a | raw | ok | old |

## G06 · Procurement Desk (part 2 of 2): request decision area, quotation tiles, VENDORS tab, vendor form, HOTELS tab

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G06-S1 | Request dialog footer: 'Set final rate', 'Need booking', 'Payment rec… | panel | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4108 | none | none | n/a | generic | breaks | old |
| G06-S2 | Cancel {request number}? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4173 | Cancel request | none | n/a | generic | ok | old |
| G06-S3 | Booking filed by {vendor} / ISSUED by {vendor} | widget | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4214 | none | n/a | none | n/a | ok | old |
| G06-S4 | No customer voucher issued yet / Voucher {number} | widget | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4315 | Issue voucher | spinner | plain | raw | ok | old |
| G06-S5 | Ask the vendor to book / Tell the vendor to issue | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4402 | Send booking request / Confirm payment & issue | none | n/a | raw | ok | old |
| G06-S6 | Approve this quotation? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4489 | Approve | none | n/a | raw | ok | old |
| G06-S7 | Ask {vendor} to re-quote / Reject this quote / Reopen this quote | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4572 | Send request / Reject / Reopen | none | n/a | silent | ok | old |
| G06-S8 | Quotation tile (one supplier's quote in the request dialog) | widget | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4670 | Approve | n/a | n/a | raw | breaks | old |
| G06-S9 | Remove media? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:4855 | Remove | none | n/a | silent | ok | old |
| G06-S10 | Quotation emailed / Email not sent | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:5010 | Close | none | n/a | raw | ok | old |
| G06-S11 | Ticket details — {request number} | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:5396 | Save (mark reviewed) | none | n/a | silent | risky | old |
| G06-S12 | {n} supplier(s) still in the old list | banner | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:5505 | Move them across | spinner | n/a | raw | risky | old |
| G06-S13 | VENDORS | tab | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:5596 | Add vendor | none | plain | silent | breaks | old |
| G06-S14 | Connection test — {vendor} | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:5893 | Close | none | n/a | raw | ok | old |
| G06-S15 | Delete {vendor}? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:5919 | Delete permanently | none | n/a | raw | ok | old |
| G06-S16 | {vendor name} (vendor details) | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:6063 | Edit | none | n/a | none | risky | old |
| G06-S17 | {vendor} — connection test | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:6182 | Close | none | n/a | raw | ok | old |
| G06-S18 | Add vendor / Edit vendor — {name} | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:6275 | Save | none | n/a | raw | breaks | old |
| G06-S19 | Sheet Gateway (sheet tools and status strip inside the vendor form) | panel | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:7596 | Create sheet | spinner | plain | raw | ok | old |
| G06-S20 | Vendor's code | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:6576 | Verify | none | n/a | raw | ok | old |
| G06-S21 | Revoke this vendor's access? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:7164 | Revoke | none | n/a | raw | ok | old |
| G06-S22 | Turn off "{setting}" for {vendor}? | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:7190 | Turn it off | n/a | n/a | n/a | ok | old |
| G06-S23 | HOTELS | tab | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:7875 | Add hotel | none | plain | silent | risky | old |
| G06-S24 | Add hotel / Edit {hotel name} | dialog | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:7941 | Save | none | n/a | raw | risky | old |
| G06-S25 | RECENT SYNC FAILURES / No sync failures recorded. | panel | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:8088 | none | none | designed | silent | ok | old |
| G06-S26 | Vendor row status line: '{n} quotes · {n}% accepted · pull … · tabs …… | widget | Procurement Desk | lib/features/admin/admin_hotel_desk.dart:7784 | none | n/a | n/a | raw | risky | old |

## G07 · Vendor pipeline, new-request dialog, procurement settings and messaging setup

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G07-S1 | Procurement settings (tab 'Where things live') | dialog | Procurement Desk | lib/features/admin/procurement_settings.dart:179 | none | n/a | n/a | n/a | risky | old |
| G07-S2 | Procurement settings (tab 'What the words mean') | tab | Procurement Desk | lib/features/admin/procurement_settings.dart:244 | none | n/a | n/a | n/a | ok | old |
| G07-S3 | Vendor pipeline | dialog | Procurement Desk | lib/features/admin/vendor_pipeline_dialogs.dart:282 | Save | blank | n/a | raw | risky | old |
| G07-S4 | Rotate the sheet token? | dialog | Procurement Desk | lib/features/admin/vendor_pipeline_dialogs.dart:529 | Generate new token | none | n/a | raw | ok | old |
| G07-S5 | Services registry | dialog | Procurement Desk | lib/features/admin/vendor_pipeline_dialogs.dart:33 | Save | blank | n/a | raw | risky | old |
| G07-S6 | Vendor notification pipelines | dialog | Procurement Desk | lib/features/admin/vendor_pipeline_dialogs.dart:869 | Save | blank | n/a | raw | risky | old |
| G07-S7 | <Service> — sample message | dialog | Procurement Desk | lib/features/admin/vendor_pipeline_dialogs.dart:1098 | Close | n/a | n/a | n/a | ok | old |
| G07-S8 | New procurement request | dialog | Procurement Desk | lib/features/procurement/new_request_dialog.dart:26 | Raise request | n/a | n/a | raw | risky | old |
| G07-S9 | 'To suppliers' and 'To customer' status labels | widget | Procurement Desk | lib/features/admin/request_state.dart:55 | none | n/a | n/a | n/a | unknown | old |
| G07-S10 | Vendor WhatsApp Templates | section | Vendor WA Templates | lib/features/admin/admin_wa_vendor_templates.dart:68 | Register template | skeleton | plain | explained | breaks | old |
| G07-S11 | Register template / Edit template | dialog | Vendor WA Templates | lib/features/admin/admin_wa_vendor_templates.dart:338 | Save | n/a | n/a | silent | risky | old |
| G07-S12 | Template preview | dialog | Vendor WA Templates | lib/features/admin/admin_wa_vendor_templates.dart:163 | Close | none | n/a | raw | ok | old |
| G07-S13 | Delete this template? | dialog | Vendor WA Templates | lib/features/admin/admin_wa_vendor_templates.dart:864 | Delete | n/a | n/a | silent | ok | old |
| G07-S14 | WhatsApp Templates | section | WhatsApp Templates | lib/features/admin/admin_whatsapp_templates.dart:20 | Save all templates | spinner | n/a | silent | risky | old |
| G07-S15 | Reset all templates? | dialog | WhatsApp Templates | lib/features/admin/admin_whatsapp_templates.dart:114 | Reset all | n/a | n/a | n/a | ok | old |
| G07-S16 | Twilio / WhatsApp Setup | section | Twilio / WhatsApp Setup | lib/features/admin/admin_twilio.dart:23 | Save to secure vault | none | n/a | raw | risky | old |
| G07-S17 | Change the WhatsApp sender? | dialog | Twilio / WhatsApp Setup | lib/features/admin/admin_twilio.dart:83 | Change sender | n/a | n/a | n/a | ok | old |
| G07-S18 | Notification events | dialog | Settings | lib/features/admin/admin_notify_matrix.dart:36 | Save | none | n/a | raw | breaks | old |
| G07-S19 | My notifications | dialog | Shell | lib/features/admin/admin_notify_matrix.dart:294 | Save | none | n/a | explained | risky | old |
| G07-S20 | Date picker (opened by 'Pick a date') | dialog | Procurement Desk | lib/features/procurement/new_request_dialog.dart:91 | OK | n/a | n/a | n/a | ok | old |

## G08 · Booking CRM — list, detail, quick add, services

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G08-S1 | Booking CRM | section | Booking CRM | lib/features/admin/admin_booking_crm.dart:216 | Add booking | skeleton | designed | raw | risky | old |
| G08-S2 | Morning board tiles (DEPARTING TODAY, TOMORROW, OVERDUE TASKS, AWAITI… | widget | Booking CRM | lib/features/admin/admin_booking_crm.dart:384 | none | n/a | n/a | n/a | risky | old |
| G08-S3 | Filter row (View, Service, Status, Payment, Travel) | widget | Booking CRM | lib/features/admin/admin_booking_crm.dart:455 | none | n/a | n/a | n/a | ok | old |
| G08-S4 | Bookings table (search 'Booking, customer, PNR, invoice…', Columns, E… | widget | Booking CRM | lib/features/admin/admin_booking_crm.dart:353 | none | n/a | designed | n/a | risky | old |
| G08-S5 | Quick view | panel | Booking CRM | lib/features/admin/admin_booking_crm.dart:702 | Open | n/a | n/a | n/a | ok | old |
| G08-S6 | Booking detail (title is the customer name, with booking number and s… | dialog | Booking CRM | lib/features/admin/booking_detail.dart:43 | none | spinner | n/a | raw | risky | old |
| G08-S7 | Booking detail — loading / 'That booking could not be loaded.' / 'is … | dialog | Booking CRM | lib/features/admin/booking_detail.dart:58 | Close | spinner | plain | raw | ok | old |
| G08-S8 | Alert lines at the top of a booking, with 'Mark refund paid' | banner | Booking CRM | lib/features/admin/booking_detail.dart:174 | Mark refund paid | n/a | none | raw | ok | old |
| G08-S9 | MONEY | panel | Booking CRM | lib/features/admin/booking_detail.dart:254 | Raise invoice | none | plain | silent | ok | old |
| G08-S10 | SERVICES | panel | Booking CRM | lib/features/admin/booking_detail.dart:343 | Add service | none | plain | silent | risky | old |
| G08-S11 | WORK | panel | Booking CRM | lib/features/admin/booking_detail.dart:391 | none | none | plain | silent | ok | old |
| G08-S12 | Task menu 'Change state' (Pending, Blocked, Completed, Not required) | menu | Booking CRM | lib/features/admin/booking_detail.dart:684 | none | n/a | n/a | silent | ok | old |
| G08-S13 | Why is this not required? | dialog | Booking CRM | lib/features/admin/booking_detail.dart:711 | Mark not required | n/a | n/a | silent | ok | old |
| G08-S14 | CUSTOMER & LINKS | panel | Booking CRM | lib/features/admin/booking_detail.dart:431 | none | n/a | none | n/a | risky | old |
| G08-S15 | HISTORY | panel | Booking CRM | lib/features/admin/booking_detail.dart:740 | none | blank | plain | silent | ok | old |
| G08-S16 | Refund handed back? | dialog | Booking CRM | lib/features/admin/booking_detail.dart:233 | Mark paid | n/a | n/a | raw | ok | old |
| G08-S17 | Cancel this booking? | dialog | Booking CRM | lib/features/admin/booking_detail.dart:490 | Cancel booking | n/a | n/a | silent | ok | old |
| G08-S18 | Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') | dialog | Booking CRM | lib/features/admin/booking_detail.dart:868 | Save | n/a | plain | silent | risky | old |
| G08-S19 | Add a deadline | dialog | Booking CRM | lib/features/admin/booking_detail.dart:1075 | Pick the moment | n/a | n/a | none | ok | old |
| G08-S20 | Add booking | dialog | Booking CRM | lib/features/admin/booking_quick_add.dart:211 | Save & Open | n/a | n/a | raw | breaks | old |
| G08-S21 | ADDED IN THIS SITTING | panel | Booking CRM | lib/features/admin/booking_quick_add.dart:477 | none | n/a | plain | n/a | ok | old |
| G08-S22 | Service detail fields and date field (shared inputs: one per field th… | widget | Booking CRM | lib/features/admin/booking_service_form.dart:24 | none | n/a | n/a | none | risky | old |
| G08-S23 | Date picker, then time picker (Material pop-ups behind every calendar… | dialog | Booking CRM | lib/features/admin/booking_service_form.dart:204 | OK | n/a | n/a | none | ok | old |

## G09 · Booking CRM — documents, calendar, costing and reports

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G09-S1 | DOCUMENTS | panel | Booking CRM | lib/features/admin/booking_documents_panel.dart:34 | Upload another document | none | plain | raw | ok | old |
| G09-S2 | Required document row (e.g. 'Passport copy' / 'Passport copy (optiona… | widget | Booking CRM | lib/features/admin/booking_documents_panel.dart:103 | Upload | n/a | n/a | n/a | risky | old |
| G09-S3 | ALSO ON FILE | widget | Booking CRM | lib/features/admin/booking_documents_panel.dart:175 | Open | n/a | n/a | n/a | ok | old |
| G09-S4 | Upload a document (system file chooser 'Images & PDF') | dialog | Booking CRM | lib/features/admin/booking_documents_panel.dart:207 | none | none | n/a | explained | ok | old |
| G09-S5 | Document viewer (dialog titled with the file name) | dialog | Booking CRM | lib/features/admin/booking_documents_panel.dart:296 | Close | none | none | raw | ok | old |
| G09-S6 | Booking CRM > Calendar | tab | Booking CRM | lib/features/admin/booking_calendar_view.dart:20 | none | none | blank | n/a | breaks | old |
| G09-S7 | Calendar toolbar ('Day' / 'Week' / 'Month', Previous, Next, 'Today') | widget | Booking CRM | lib/features/admin/booking_calendar_view.dart:56 | Today | n/a | n/a | n/a | ok | old |
| G09-S8 | Event-type chips ('Service starts', 'Service ends', 'Deadline', 'Task… | widget | Booking CRM | lib/features/admin/booking_calendar_view.dart:99 | none | n/a | n/a | n/a | ok | old |
| G09-S9 | Month / week grid with event chips | widget | Booking CRM | lib/features/admin/booking_calendar_view.dart:123 | none | none | blank | n/a | breaks | old |
| G09-S10 | Day list (e.g. 'Wed 3 December 2026') | widget | Booking CRM | lib/features/admin/booking_calendar_view.dart:244 | none | none | designed | n/a | ok | old |
| G09-S11 | COSTING & PROFIT | panel | Booking CRM | lib/features/admin/booking_costing.dart:49 | Add a cost | none | plain | raw | risky | old |
| G09-S12 | Add a cost | dialog | Booking CRM | lib/features/admin/booking_costing.dart:225 | Add | none | n/a | raw | ok | old |
| G09-S13 | Booking reports | dialog | Booking CRM | lib/features/admin/booking_reports_panel.dart:34 | PDF | none | designed | silent | risky | old |
| G09-S14 | Report picker ('OPERATIONS' / 'MONEY' / 'BY SERVICE') | widget | Booking CRM | lib/features/admin/booking_reports_panel.dart:128 | none | n/a | n/a | n/a | risky | old |
| G09-S15 | Report preview and export (report title, 'Booked: …' filter, 'N rows'… | widget | Booking CRM | lib/features/admin/booking_reports_panel.dart:185 | PDF | none | designed | raw | risky | old |

## G10 · Accounting — core finance screens

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G10-S1 | Finance Dashboard | section | Finance Dashboard | lib/features/admin/admin_finance.dart:41 | none | skeleton | plain | explained | breaks | old |
| G10-S2 | Bank & Cash Accounts | section | Bank & Cash | lib/features/admin/admin_finance.dart:108 | Transfer | skeleton | none | explained | breaks | old |
| G10-S3 | Vouchers | section | Vouchers | lib/features/admin/admin_finance.dart:418 | New Voucher | skeleton | plain | explained | breaks | old |
| G10-S4 | New Voucher (type menu) | menu | Vouchers | lib/features/admin/admin_finance.dart:484 | none | n/a | n/a | n/a | ok | old |
| G10-S5 | Voucher row | widget | Vouchers | lib/features/admin/admin_finance.dart:702 | none | n/a | n/a | silent | breaks | old |
| G10-S6 | Void this voucher? | dialog | Vouchers | lib/features/admin/admin_finance.dart:815 | Void | none | n/a | raw | ok | old |
| G10-S7 | Attached document viewer | dialog | Vouchers | lib/features/admin/admin_finance.dart:671 | none | none | plain | silent | ok | old |
| G10-S8 | New <voucher type> (e.g. 'New Sale Invoice') | dialog | Shared | lib/features/admin/admin_finance.dart:938 | Save Voucher | n/a | n/a | raw | ok | old |
| G10-S9 | Customers | section | Customers | lib/features/admin/admin_finance.dart:1492 | New Customer | skeleton | plain | explained | risky | old |
| G10-S10 | Vendors | section | Vendors | lib/features/admin/admin_finance.dart:1492 | New Vendor | skeleton | plain | explained | risky | old |
| G10-S11 | Import customers? / Import vendors? | dialog | Shared | lib/features/admin/admin_finance.dart:1752 | Import <n> | none | n/a | raw | ok | old |
| G10-S12 | New Customer / New Vendor / Edit <name> | dialog | Shared | lib/features/admin/admin_finance.dart:1844 | Save | none | n/a | raw | risky | old |
| G10-S13 | <party name> — Ledger | dialog | Shared | lib/features/admin/admin_finance.dart:2004 | none | none | plain | silent | risky | old |
| G10-S14 | File Costing | section | File Costing | lib/features/admin/admin_finance.dart:2345 | New File | none | plain | silent | risky | old |
| G10-S15 | Create file from booking | dialog | File Costing | lib/features/admin/admin_finance.dart:2129 | none | none | plain | silent | risky | old |
| G10-S16 | New Booking File / File <file no> | dialog | File Costing | lib/features/admin/admin_finance.dart:2533 | Save File | n/a | n/a | silent | breaks | old |
| G10-S17 | Delete file <file no>? | dialog | File Costing | lib/features/admin/admin_finance.dart:2703 | Delete | none | n/a | raw | ok | old |
| G10-S18 | Chart of Accounts | section | Chart of Accounts | lib/features/admin/admin_finance.dart:2780 | New Account | skeleton | blank | explained | ok | old |
| G10-S19 | New Account / Edit Account | dialog | Chart of Accounts | lib/features/admin/admin_finance.dart:2878 | Save | none | n/a | raw | ok | old |
| G10-S20 | <account name> — Ledger | dialog | Shared | lib/features/admin/admin_finance.dart:3023 | none | none | plain | silent | risky | old |
| G10-S21 | Reports & Statements | section | Reports & Statements | lib/features/admin/admin_finance.dart:3067 | none | n/a | n/a | n/a | ok | old |
| G10-S22 | Report date range picker | dialog | Reports & Statements | lib/features/admin/admin_finance.dart:3211 | Save (Material date range picker) | n/a | n/a | n/a | ok | old |
| G10-S23 | Report dialog (title per report, e.g. 'Trial Balance', 'Profit & Loss… | dialog | Reports & Statements | lib/features/admin/admin_finance.dart:3560 | none | none | blank | silent | risky | old |
| G10-S24 | Report table | widget | Shared | lib/features/admin/admin_finance.dart:3605 | none | n/a | n/a | n/a | risky | old |
| G10-S25 | KPI card | widget | Finance Dashboard | lib/features/admin/admin_finance.dart:330 | none | n/a | n/a | n/a | ok | old |
| G10-S26 | Voucher date picker | dialog | Shared | lib/features/admin/admin_finance.dart:952 | OK (Material date picker) | n/a | n/a | n/a | ok | old |
| G10-S27 | Filter by date range (voucher register) | dialog | Vouchers | lib/features/admin/admin_finance.dart:559 | Save (Material date range picker) | n/a | n/a | n/a | ok | old |
| G10-S28 | Party search suggestions | menu | Shared | lib/features/admin/admin_finance.dart:1036 | Tap a party to select it | n/a | blank | n/a | unknown | old |
| G10-S29 | Dashboard panel ('CASH & BANK BALANCES' / 'SALES BY DEPARTMENT · THIS… | widget | Finance Dashboard | lib/features/admin/admin_finance.dart:387 | none | n/a | plain | n/a | breaks | old |
| G10-S30 | Attach document (system file picker) | dialog | Shared | lib/features/admin/admin_finance.dart:1270 | Open (browser file dialog) | n/a | n/a | explained | ok | old |
| G10-S31 | Import file picker (system) | dialog | Shared | lib/features/admin/admin_finance.dart:1720 | Open (browser file dialog) | n/a | n/a | generic | ok | old |

## G11 · Accounting — invoices, statements, journal, reconciliation, finance admin

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G11-S1 | Invoices & Receipts | section | Invoices & Receipts | lib/features/admin/admin_invoices.dart:51 | New Invoice | skeleton | designed | explained | risky | old |
| G11-S2 | Delete invoice <number>? / Delete receipt <number>? | dialog | Invoices & Receipts | lib/features/admin/admin_invoices.dart:337 | Delete | n/a | n/a | raw | ok | old |
| G11-S3 | Invoice quick view (peek) | panel | Invoices & Receipts | lib/features/admin/admin_invoices.dart:402 | none | n/a | n/a | n/a | ok | old |
| G11-S4 | Invoice / Official Receipt | dialog | Invoices & Receipts | lib/features/admin/admin_invoices.dart:579 | Mark paid › receipt | blank | n/a | silent | risky | old |
| G11-S5 | Payment received via | dialog | Invoices & Receipts | lib/features/admin/admin_invoices.dart:831 | none | n/a | n/a | explained | ok | old |
| G11-S6 | Cancel <number>? | dialog | Invoices & Receipts | lib/features/admin/admin_invoices.dart:747 | Cancel invoice | none | n/a | explained | ok | old |
| G11-S7 | Delete <number>? | dialog | Invoices & Receipts | lib/features/admin/admin_invoices.dart:781 | Delete | none | n/a | silent | ok | old |
| G11-S8 | New B2C Invoice / Edit <number> | dialog | Shared | lib/features/admin/admin_invoices.dart:916 | Save invoice | n/a | n/a | raw | breaks | old |
| G11-S9 | Posting Center | section | Posting Center | lib/features/admin/admin_finance_saas.dart:59 | none | n/a | n/a | n/a | ok | old |
| G11-S10 | Accounts Admin only | widget | Shared | lib/features/admin/admin_finance_saas.dart:25 | none | n/a | n/a | n/a | ok | old |
| G11-S11 | Service Costing | section | Service Costing | lib/features/admin/admin_finance_saas.dart:264 | none | none | plain | silent | risky | old |
| G11-S12 | Costing — <item> | dialog | Service Costing | lib/features/admin/admin_finance_saas.dart:482 | Save Costing | n/a | n/a | explained | breaks | old |
| G11-S13 | Tax & Charges | section | Tax & Charges | lib/features/admin/admin_finance_saas.dart:631 | Save | none | plain | raw | ok | old |
| G11-S14 | New Charge / Edit Charge | dialog | Tax & Charges | lib/features/admin/admin_finance_saas.dart:820 | Save | n/a | n/a | explained | ok | old |
| G11-S15 | Remove charge? | dialog | Tax & Charges | lib/features/admin/admin_finance_saas.dart:747 | Remove | n/a | n/a | explained | ok | old |
| G11-S16 | Tax posting repair | panel | Tax & Charges | lib/features/admin/admin_finance_saas.dart:1102 | Check what would change | spinner | plain | raw | ok | old |
| G11-S17 | Move Rs <amount> out of Sales? | dialog | Tax & Charges | lib/features/admin/admin_finance_saas.dart:1135 | Re-post <n> | n/a | n/a | n/a | ok | old |
| G11-S18 | Document Branding | section | Document Branding | lib/features/admin/admin_finance_saas.dart:878 | Save | none | n/a | raw | ok | old |
| G11-S19 | Finance Users & Permissions | section | Finance Users | lib/features/admin/admin_finance_saas.dart:1275 | Add Finance User | none | plain | silent | breaks | old |
| G11-S20 | Add Finance User / <email> | dialog | Finance Users | lib/features/admin/admin_finance_saas.dart:1382 | Save | n/a | n/a | explained | ok | old |
| G11-S21 | Account Statements | section | Statements | lib/features/admin/finance_statement.dart:23 | Download statement | skeleton | plain | explained | breaks | old |
| G11-S22 | Statement — <party name> | dialog | Shared | lib/features/admin/finance_statement.dart:37 | Download statement | skeleton | plain | explained | breaks | old |
| G11-S23 | Import Visa Entries (bulk) | dialog | Statements | lib/features/admin/finance_statement.dart:481 | Choose CSV | none | n/a | explained | ok | old |
| G11-S24 | Import finished — <summary> | dialog | Statements | lib/features/admin/finance_statement.dart:639 | Done | n/a | n/a | explained | ok | old |
| G11-S25 | Compound Journal Entry | section | Journal Entry | lib/features/admin/admin_journal.dart:33 | Post journal | none | n/a | explained | ok | old |
| G11-S26 | Journal <ref> posted | panel | Journal Entry | lib/features/admin/admin_journal.dart:174 | New journal entry | n/a | n/a | n/a | ok | old |
| G11-S27 | Journal posting is restricted | widget | Journal Entry | lib/features/admin/admin_journal.dart:155 | none | n/a | n/a | n/a | ok | old |
| G11-S28 | Bank Reconciliation | section | Bank Reconciliation | lib/features/admin/admin_reconcile.dart:20 | none | none | plain | silent | ok | old |
| G11-S29 | Statement period (date range picker) | dialog | Statements | lib/features/admin/finance_statement.dart:323 | Save (Material picker default) | n/a | n/a | n/a | ok | old |
| G11-S30 | Journal date (date picker) | dialog | Journal Entry | lib/features/admin/admin_journal.dart:222 | OK (Material picker default) | n/a | n/a | n/a | ok | old |

## G12 · Leads, CRM and marketing pages

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G12-S1 | Leads & CRM | section | Leads & CRM | lib/features/admin/admin_leads.dart:258 | New Lead | skeleton | designed | explained | breaks | old |
| G12-S2 | Leads KPI strip (Today's leads, New / untouched, Follow-ups due, Conv… | widget | Leads & CRM | lib/features/admin/admin_leads.dart:634 | none | n/a | n/a | n/a | breaks | old |
| G12-S3 | Leads filter bar and 'Select all in view' row | widget | Leads & CRM | lib/features/admin/admin_leads.dart:683 | none | n/a | n/a | n/a | risky | old |
| G12-S4 | Leads table (with quick-view peek) | panel | Leads & CRM | lib/features/admin/admin_leads.dart:376 | none | n/a | designed | n/a | risky | old |
| G12-S5 | Bulk action bar (Assign department, Assign staff, Set status, Delete) | menu | Leads & CRM | lib/features/admin/admin_leads.dart:528 | none | none | n/a | raw | risky | old |
| G12-S6 | Assign selection to department | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:1687 | none | n/a | n/a | n/a | ok | old |
| G12-S7 | Assign selection to staff member | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:1705 | none | none | none | n/a | ok | old |
| G12-S8 | Set status for selection | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:561 | none | n/a | n/a | explained | ok | old |
| G12-S9 | Delete N leads? | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:437 | Delete N | none | n/a | raw | ok | old |
| G12-S10 | New Lead | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:833 | Add Lead | none | n/a | explained | risky | old |
| G12-S11 | Import Leads | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:797 | Choose file | none | plain | raw | risky | old |
| G12-S12 | Lead detail (customer name as title, 'booking'/'inquiry' pill) | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:1054 | none | spinner | none | silent | risky | old |
| G12-S13 | Receipt image viewer | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:1239 | none | none | n/a | none | ok | old |
| G12-S14 | Customer documents | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:1526 | none | spinner | plain | silent | ok | old |
| G12-S15 | Convert to booking (opens the New Booking form prefilled) | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:1614 | Convert to booking | none | n/a | silent | unknown | old |
| G12-S16 | CUSTOMER REQUIREMENTS / DEAL VALUE (PKR) / FINAL RESULT inline fields | widget | Leads & CRM | lib/features/admin/admin_leads.dart:1463 | Save | none | n/a | silent | risky | old |
| G12-S17 | Delete lead? | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:1438 | Delete | none | n/a | raw | ok | old |
| G12-S18 | Marketing Pages | section | Marketing Pages | lib/features/admin/admin_marketing.dart:93 | New campaign | skeleton | designed | explained | breaks | old |
| G12-S19 | Campaign card (name, status pill, routing pill, form pill, stats line… | widget | Marketing Pages | lib/features/admin/admin_marketing.dart:296 | none | none | n/a | raw | breaks | old |
| G12-S20 | No campaigns yet | banner | Marketing Pages | lib/features/admin/admin_marketing.dart:154 | Create Saudi Promo campaign | none | designed | silent | ok | old |
| G12-S21 | Publish /promo/<slug>? | dialog | Marketing Pages | lib/features/admin/admin_marketing.dart:349 | Publish | none | n/a | raw | ok | old |
| G12-S22 | Duplicate campaign | dialog | Marketing Pages | lib/features/admin/admin_marketing.dart:436 | Duplicate | none | n/a | silent | ok | old |
| G12-S23 | New campaign / Edit — <slug> | dialog | Marketing Pages | lib/features/admin/admin_marketing.dart:1093 | Save draft | none | n/a | raw | risky | old |
| G12-S24 | Campaign routing | panel | Marketing Pages | lib/features/admin/campaign_routing_panel.dart:33 | none | none | plain | n/a | risky | old |
| G12-S25 | Campaign Google Sheet | panel | Marketing Pages | lib/features/admin/campaign_routing_panel.dart:416 | Create campaign sheet | spinner | plain | raw | ok | old |
| G12-S26 | The questions this page asks | panel | Marketing Pages | lib/features/admin/campaign_form_panel.dart:54 | none | n/a | plain | n/a | breaks | old |
| G12-S27 | Question row (Question, Example answer, field key, Required, move up/… | widget | Marketing Pages | lib/features/admin/campaign_form_panel.dart:213 | none | n/a | n/a | n/a | breaks | old |
| G12-S28 | Add back: (question chips) | widget | Marketing Pages | lib/features/admin/campaign_form_panel.dart:364 | none | n/a | plain | n/a | ok | old |
| G12-S29 | Set follow-up date picker | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:1184 | OK (stock Material date picker) | n/a | n/a | explained | ok | old |
| G12-S30 | Document image zoom view | dialog | Leads & CRM | lib/features/admin/admin_leads.dart:1576 | none | none | n/a | none | ok | old |

## G13 · Packages, services, visas, group tickets, site content and CSV import

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G13-S1 | Packages & Services | section | Packages & Services | lib/features/admin/admin_packages.dart:40 | New Package / Service | skeleton | designed | explained | breaks | old |
| G13-S2 | Package row (title, type pill, price, Move up / Move down / Download … | widget | Packages & Services | lib/features/admin/admin_packages.dart:189 | Tap the row (opens the editor) | n/a | n/a | silent | breaks | old |
| G13-S3 | New Package / Service (edit: Edit "<title>") | dialog | Packages & Services | lib/features/admin/admin_packages.dart:417 | Save | n/a | n/a | silent | breaks | old |
| G13-S4 | Delete "<title>"? | dialog | Packages & Services | lib/features/admin/admin_packages.dart:287 | Delete | none | n/a | explained | ok | old |
| G13-S5 | Save with no price? | dialog | Packages & Services | lib/features/admin/admin_packages.dart:699 | Save at PKR 0 | n/a | n/a | n/a | ok | old |
| G13-S6 | Group Tickets | section | Group Tickets | lib/features/admin/admin_group_tickets.dart:36 | New Group Ticket | skeleton | designed | explained | risky | old |
| G13-S7 | Group ticket row (airline · route, status pill, trip-type pill, seats… | widget | Group Tickets | lib/features/admin/admin_group_tickets.dart:208 | Tap the row (opens the editor) | n/a | n/a | silent | risky | old |
| G13-S8 | New Group Ticket (edit: Edit Group Ticket) | dialog | Group Tickets | lib/features/admin/admin_group_tickets.dart:489 | Save group ticket | n/a | n/a | explained | breaks | old |
| G13-S9 | Delete group ticket? | dialog | Group Tickets | lib/features/admin/admin_group_tickets.dart:303 | Delete | none | n/a | explained | ok | old |
| G13-S10 | Services & Rates | section | Services & Rates | lib/features/admin/admin_services_cms.dart:18 | none — unclear | none | plain | silent | breaks | old |
| G13-S11 | Categories / Services / Rate options panel | panel | Services & Rates | lib/features/admin/admin_services_cms.dart:481 | Add (icon only, tooltip 'Add') | none | plain | silent | breaks | old |
| G13-S12 | New Category (edit: Edit Category) | dialog | Services & Rates | lib/features/admin/admin_services_cms.dart:290 | Save | n/a | n/a | explained | ok | old |
| G13-S13 | New Service (edit: Edit Service) | dialog | Services & Rates | lib/features/admin/admin_services_cms.dart:357 | Save | n/a | n/a | explained | ok | old |
| G13-S14 | New Rate (edit: Edit Rate) | dialog | Services & Rates | lib/features/admin/admin_services_cms.dart:418 | Save | n/a | n/a | explained | ok | old |
| G13-S15 | Delete "<label>"? (Services & Rates) | dialog | Services & Rates | lib/features/admin/admin_services_cms.dart:588 | Delete | none | n/a | silent | ok | old |
| G13-S16 | Visas | section | Visas | lib/features/admin/admin_visas.dart:17 | New Visa | skeleton | designed | explained | ok | old |
| G13-S17 | New Visa (edit: Edit <country>) | dialog | Visas | lib/features/admin/admin_visas.dart:129 | Save | n/a | n/a | raw | ok | old |
| G13-S18 | Reset <country> to defaults? | dialog | Visas | lib/features/admin/admin_visas.dart:231 | Reset | none | n/a | explained | ok | old |
| G13-S19 | Website Content | section | Website Content | lib/features/admin/admin_content_cms.dart:17 | none — unclear | n/a | n/a | n/a | ok | old |
| G13-S20 | Reviews (tab) | tab | Website Content | lib/features/admin/admin_content_cms.dart:438 | Add | skeleton | plain | explained | ok | old |
| G13-S21 | New Review (edit: Edit Review) | dialog | Website Content | lib/features/admin/admin_content_cms.dart:455 | Save | n/a | n/a | explained | ok | old |
| G13-S22 | FAQs (tab) and New FAQ / Edit FAQ dialog | tab | Website Content | lib/features/admin/admin_content_cms.dart:903 | Add | skeleton | plain | explained | ok | old |
| G13-S23 | Offers (tab) and New Offer / Edit Offer dialog | tab | Website Content | lib/features/admin/admin_content_cms.dart:943 | Add | skeleton | plain | explained | ok | old |
| G13-S24 | News/Blog (tab) and New Post / Announcement dialog | tab | Website Content | lib/features/admin/admin_content_cms.dart:987 | Add | skeleton | plain | explained | ok | old |
| G13-S25 | Airlines (tab) | tab | Website Content | lib/features/admin/admin_content_cms.dart:577 | Add | skeleton | plain | explained | ok | old |
| G13-S26 | New Airline (edit: Edit Airline) | dialog | Website Content | lib/features/admin/admin_content_cms.dart:593 | Save | n/a | n/a | explained | ok | old |
| G13-S27 | Booking Docs (tab) and New Required Document / Edit Required Document… | tab | Website Content | lib/features/admin/admin_content_cms.dart:704 | Add | skeleton | plain | explained | ok | old |
| G13-S28 | Pricing (tab) — Booking price calculator | tab | Website Content | lib/features/admin/admin_content_cms.dart:792 | Save | blank | n/a | raw | ok | old |
| G13-S29 | AI Bot (tab) — Assistant on the website / Automation rules | tab | Website Content | lib/features/admin/admin_content_cms.dart:88 | Save texts | blank | plain | silent | ok | old |
| G13-S30 | New Rule (edit: Edit Rule) | dialog | Website Content | lib/features/admin/admin_content_cms.dart:223 | Save | n/a | n/a | explained | ok | old |
| G13-S31 | Hero (tab) — Homepage hero text | tab | Website Content | lib/features/admin/admin_content_cms.dart:54 | Save | blank | n/a | raw | ok | old |
| G13-S32 | Contact & Footer (tab) — Contact, footer & socials | tab | Website Content | lib/features/admin/admin_content_cms.dart:64 | Save | blank | n/a | raw | ok | old |
| G13-S33 | Content list (generic: Add button, rows with Hide from site / edit / … | widget | Website Content | lib/features/admin/admin_content_cms.dart:257 | Add | skeleton | plain | explained | ok | old |
| G13-S34 | Delete this item? | dialog | Website Content | lib/features/admin/admin_content_cms.dart:355 | Delete | none | n/a | silent | ok | old |
| G13-S35 | Generic form dialog (New FAQ, New Offer, New Post / Announcement, New… | dialog | Website Content | lib/features/admin/admin_content_cms.dart:386 | Save | n/a | n/a | explained | ok | old |
| G13-S36 | Import <module> (step 1: Sample template / Choose file) | dialog | Shared | lib/core/utils/export/import_preview.dart:70 | Choose file | none | n/a | explained | ok | old |
| G13-S37 | Preview — <module title> | dialog | Shared | lib/core/utils/export/import_preview.dart:135 | Import N row(s) | spinner | plain | raw | risky | old |
| G13-S38 | Service type suggestions (autocomplete list under 'Service type (any … | menu | Packages & Services | lib/features/admin/admin_packages.dart:771 | Pick a suggestion | n/a | blank | n/a | risky | old |

## G14 · Staff, settings, email/AI setup and Google Sheets

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
| G14-S1 | User Management | section | User Management | lib/features/admin/admin_staff.dart:64 | Create User | skeleton | plain | raw | breaks | old |
| G14-S2 | User row (name, department, role, status pills, row icons) | widget | User Management | lib/features/admin/admin_staff.dart:200 | none | n/a | n/a | silent | breaks | old |
| G14-S3 | Apply department defaults | dialog | User Management | lib/features/admin/admin_staff.dart:361 | Apply to N | n/a | n/a | none | ok | old |
| G14-S4 | Delete <email>? | dialog | User Management | lib/features/admin/admin_staff.dart:309 | Delete | n/a | n/a | raw | ok | old |
| G14-S5 | Create development test users? | dialog | User Management | lib/features/admin/admin_staff.dart:441 | Create test users | none | n/a | raw | ok | old |
| G14-S6 | Create User / Edit <email> | dialog | User Management | lib/features/admin/admin_staff.dart:494 | Create user / Save changes | none | n/a | silent | risky | old |
| G14-S7 | User created | dialog | User Management | lib/features/admin/admin_staff.dart:915 | Done | n/a | n/a | n/a | ok | old |
| G14-S8 | Settings | section | Settings | lib/features/admin/admin_settings.dart:243 | none | none | n/a | silent | risky | old |
| G14-S9 | Brand Logo | panel | Settings | lib/features/admin/admin_settings.dart:324 | Upload new logo | none | n/a | raw | risky | old |
| G14-S10 | Bank Transfer Details | panel | Settings | lib/features/admin/admin_settings.dart:123 | Save payment details | none | n/a | raw | ok | old |
| G14-S11 | Currency Rates | panel | Settings | lib/features/admin/admin_settings.dart:24 | Save rates | none | n/a | silent | ok | old |
| G14-S12 | WhatsApp & Push Notifications | panel | Settings | lib/features/admin/admin_settings.dart:416 | Save notification settings | none | n/a | silent | ok | old |
| G14-S13 | Muted-events warning banner | banner | Settings | lib/features/admin/admin_settings.dart:448 | none | n/a | n/a | n/a | ok | old |
| G14-S14 | Marketing & Tracking | panel | Settings | lib/features/admin/admin_settings.dart:725 | Save tracking settings | none | n/a | silent | ok | old |
| G14-S15 | Coming next | panel | Settings | lib/features/admin/admin_settings.dart:390 | none | n/a | n/a | n/a | ok | old |
| G14-S16 | Email & AI Setup | section | Email & AI Setup | lib/features/admin/admin_email_ai.dart:28 | Save to secure vault (twice, one per panel) | none | n/a | raw | risky | old |
| G14-S17 | Live server status | panel | Email & AI Setup | lib/features/admin/admin_email_ai.dart:231 | Refresh | none | n/a | explained | ok | old |
| G14-S18 | COMPANY MAILBOX (SMTP) | panel | Email & AI Setup | lib/features/admin/admin_email_ai.dart:264 | Save to secure vault | n/a | n/a | raw | ok | old |
| G14-S19 | AI TICKET EXTRACTION | panel | Email & AI Setup | lib/features/admin/admin_email_ai.dart:353 | Save to secure vault | n/a | n/a | raw | risky | old |
| G14-S20 | HOW DELIVERY CHOOSES A CHANNEL | panel | Email & AI Setup | lib/features/admin/admin_email_ai.dart:407 | none | n/a | n/a | n/a | ok | old |
| G14-S21 | Google Sheets Integration | section | Google Sheets | lib/features/admin/admin_sheets.dart:26 | Connect Sheet | skeleton | designed | raw | breaks | old |
| G14-S22 | Sheet connection row | widget | Google Sheets | lib/features/admin/admin_sheets.dart:279 | none | n/a | n/a | raw | breaks | old |
| G14-S23 | Connection OK / Connection test failed — <name> | dialog | Google Sheets | lib/features/admin/admin_sheets.dart:133 | Close | none | n/a | raw | ok | old |
| G14-S24 | Google Sheets API key | dialog | Google Sheets | lib/features/admin/admin_sheets.dart:422 | Save | n/a | n/a | raw | ok | old |
| G14-S25 | Connect Google Sheet / Edit "<name>" | dialog | Google Sheets | lib/features/admin/admin_sheets.dart:485 | Save connection | n/a | n/a | raw | risky | old |
| G14-S26 | Column mapping — <name> | dialog | Google Sheets | lib/features/admin/admin_sheets.dart:623 | Save mapping | none | n/a | raw | risky | old |
| G14-S27 | Remove sheet connection? | dialog | Google Sheets | lib/features/admin/admin_sheets.dart:401 | Delete | n/a | n/a | raw | ok | old |

## GX · Completeness check: screens the group audits missed

| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |
|---|---|---|---|---|---|---|---|---|---|---|
