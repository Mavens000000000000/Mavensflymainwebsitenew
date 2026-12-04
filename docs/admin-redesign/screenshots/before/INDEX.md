# Console screenshots: before

Built by `node tool/shots/build_index.mjs --set before` from `manifest-route-a.json` and `manifest-route-c.json`. Generated; do not edit by hand.

- Commit: 15a33fa (route C: 8e50c4b). Flutter 3.50.1, Dart 3.14.0; route A run 2026-12-04T02:56:19.830694Z; route C run 2026-12-04T04:58:42.084Z, Chromium 158.0.8127.36, firebase-tools 15.38.1.
- Pictures: 711 (route A: 603, route A-composed: 13, route C: 95); legacy: 17; SAMPLE data: 210; captioned: 95.
- **222 rule** (each section's 3 counted states at 1440 and 390, light): 37 of 37 sections, 222 counted pictures, of which 152 are distinct images (see "Identical across sections"). Missing: none. Counted states: empty, loading, error-connection; for 37-settings: empty, populated, connection-lost.
- Dark: 37 of 37 complete. Reduced motion: 37 of 37 sections. Populated (SAMPLE): 27 of 37 show SAMPLE data at both widths in light; 35 photographed, 8 of them show none on the first view (05-booking-crm, 12-visas, 16-journal-entry, 17-bank-reconciliation, 20-statements, 21-posting-center, 26-reports-and-statements, 35-email-and-ai-setup).
- Route C: yes; live-host attempts: 0. Threw: 0.
- Checks: a ok, b ok, c ok, d ok, integrity ok. **PASS**.

Cells: route (A, A-composed, C), "SAMPLE" for invented data, † for a captioned caveat. Overflow stripes are debug-only markers staff never see.

## Not photographed

- 390x844-light/09-packages-and-services--populated.png: not drawable offline: At 390 every package tile has a trailing row (price and five icon buttons for a super admin) wider than the tile, so ListTile's layout assertion stops the layout and the debug picture is blank. App defect (admin_packages.dart _tile); a release build lays it out without the assertion. Needs the browser camera (Route C) to be drawn as staff see it.
- 390x844-dark/09-packages-and-services--populated.png: not drawable offline: At 390 every package tile has a trailing row (price and five icon buttons for a super admin) wider than the tile, so ListTile's layout assertion stops the layout and the debug picture is blank. App defect (admin_packages.dart _tile); a release build lays it out without the assertion. Needs the browser camera (Route C) to be drawn as staff see it.
- 390x844-light/11-services-and-rates--populated.png: not drawable offline: At 390 the item tiles have a trailing row of icon buttons wider than the tile, so ListTile's layout assertion stops the layout and the camera cannot draw the screen. App defect (admin_services_cms.dart, the item ListTile); a release build lays it out without the assertion. Needs the browser camera (Route C) to be drawn as staff see it.
- 390x844-dark/11-services-and-rates--populated.png: not drawable offline: At 390 the item tiles have a trailing row of icon buttons wider than the tile, so ListTile's layout assertion stops the layout and the camera cannot draw the screen. App defect (admin_services_cms.dart, the item ListTile); a release build lays it out without the assertion. Needs the browser camera (Route C) to be drawn as staff see it.

## Overflows at 390 (today's state, not failures)

Stripes summed over every picture at this width: 189.

- 02-quotations: 4
- 03-leads-and-crm: 4
- 06-marketing-pages: 4
- 08-invoices-and-receipts: 80
- 11-services-and-rates: 14
- 13-procurement-desk: 4
- 14-finance-dashboard: 4
- 22-vouchers: 4
- 23-bank-and-cash: 4
- 29-finance-users: 9
- 31-user-management: 14
- 32-whatsapp-templates: 30
- 33-vendor-wa-templates: 6
- 10-group-tickets: 8

## Overflows at 1440 (today's state, not failures)

Stripes summed over every picture at this width: 95.

- 02-quotations: 2
- 08-invoices-and-receipts: 80
- 13-procurement-desk: 13

## Populated pictures without SAMPLE data on the first view

Measured against the empty twin with the band cut off (differs_from_empty_px); they do not count as populated coverage.

- 1440x900-dark/05-booking-crm--populated.png: 339 px differ; no SAMPLE data on the first view: opens on "Needs attention" with no rows; only the count badge (40) shows the SAMPLE bookings
- 1440x900-dark/12-visas--populated.png: 0 px differ; no SAMPLE data on the first view: the app's built-in country list (Visas has no fixture)
- 1440x900-dark/16-journal-entry--populated.png: 92 px differ; no SAMPLE data on the first view: a blank journal form
- 1440x900-dark/17-bank-reconciliation--populated.png: 40 px differ; no SAMPLE data on the first view: "Pick a cash or bank account to begin."
- 1440x900-dark/20-statements--populated.png: 46 px differ; no SAMPLE data on the first view: "Select a party to build their visa statement."
- 1440x900-dark/21-posting-center--populated.png: 0 px differ; no SAMPLE data on the first view: the posting menu
- 1440x900-dark/26-reports-and-statements--populated.png: 0 px differ; no SAMPLE data on the first view: the report menu
- 1440x900-dark/35-email-and-ai-setup--populated.png: 0 px differ; no SAMPLE data on the first view: the app's built-in mailbox defaults and a "Server unreachable" notice
- 1440x900-light/05-booking-crm--populated.png: 334 px differ; no SAMPLE data on the first view: opens on "Needs attention" with no rows; only the count badge (40) shows the SAMPLE bookings
- 1440x900-light/12-visas--populated.png: 0 px differ; no SAMPLE data on the first view: the app's built-in country list (Visas has no fixture)
- 1440x900-light/16-journal-entry--populated.png: 70 px differ; no SAMPLE data on the first view: a blank journal form
- 1440x900-light/17-bank-reconciliation--populated.png: 30 px differ; no SAMPLE data on the first view: "Pick a cash or bank account to begin."
- 1440x900-light/20-statements--populated.png: 30 px differ; no SAMPLE data on the first view: "Select a party to build their visa statement."
- 1440x900-light/21-posting-center--populated.png: 0 px differ; no SAMPLE data on the first view: the posting menu
- 1440x900-light/26-reports-and-statements--populated.png: 0 px differ; no SAMPLE data on the first view: the report menu
- 1440x900-light/35-email-and-ai-setup--populated.png: 0 px differ; no SAMPLE data on the first view: the app's built-in mailbox defaults and a "Server unreachable" notice
- 390x844-dark/05-booking-crm--populated.png: 1163 px differ; no SAMPLE data on the first view: opens on "Needs attention" with no rows; only the count badge (40) shows the SAMPLE bookings
- 390x844-dark/12-visas--populated.png: 0 px differ; no SAMPLE data on the first view: the app's built-in country list (Visas has no fixture)
- 390x844-dark/16-journal-entry--populated.png: 260 px differ; no SAMPLE data on the first view: a blank journal form
- 390x844-dark/17-bank-reconciliation--populated.png: 130 px differ; no SAMPLE data on the first view: "Pick a cash or bank account to begin."
- 390x844-dark/20-statements--populated.png: 130 px differ; no SAMPLE data on the first view: "Select a party to build their visa statement."
- 390x844-dark/21-posting-center--populated.png: 0 px differ; no SAMPLE data on the first view: the posting menu
- 390x844-dark/26-reports-and-statements--populated.png: 0 px differ; no SAMPLE data on the first view: the report menu
- 390x844-dark/35-email-and-ai-setup--populated.png: 0 px differ; no SAMPLE data on the first view: the app's built-in mailbox defaults and a "Server unreachable" notice
- 390x844-light/05-booking-crm--populated.png: 1154 px differ; no SAMPLE data on the first view: opens on "Needs attention" with no rows; only the count badge (40) shows the SAMPLE bookings
- 390x844-light/12-visas--populated.png: 0 px differ; no SAMPLE data on the first view: the app's built-in country list (Visas has no fixture)
- 390x844-light/16-journal-entry--populated.png: 220 px differ; no SAMPLE data on the first view: a blank journal form
- 390x844-light/17-bank-reconciliation--populated.png: 110 px differ; no SAMPLE data on the first view: "Pick a cash or bank account to begin."
- 390x844-light/20-statements--populated.png: 110 px differ; no SAMPLE data on the first view: "Select a party to build their visa statement."
- 390x844-light/21-posting-center--populated.png: 0 px differ; no SAMPLE data on the first view: the posting menu
- 390x844-light/26-reports-and-statements--populated.png: 0 px differ; no SAMPLE data on the first view: the report menu
- 390x844-light/35-email-and-ai-setup--populated.png: 0 px differ; no SAMPLE data on the first view: the app's built-in mailbox defaults and a "Server unreachable" notice

## Loading or error pictures identical to empty

- 1440x900-dark/11-services-and-rates--error-connection.png
- 1440x900-dark/11-services-and-rates--loading.png
- 1440x900-dark/16-journal-entry--error-connection.png
- 1440x900-dark/16-journal-entry--loading.png
- 1440x900-dark/17-bank-reconciliation--error-connection.png
- 1440x900-dark/17-bank-reconciliation--loading.png
- 1440x900-dark/21-posting-center--error-connection.png
- 1440x900-dark/21-posting-center--loading.png
- 1440x900-dark/24-file-costing--error-connection.png
- 1440x900-dark/24-file-costing--loading.png
- 1440x900-dark/25-service-costing--error-connection.png
- 1440x900-dark/25-service-costing--loading.png
- 1440x900-dark/26-reports-and-statements--error-connection.png
- 1440x900-dark/26-reports-and-statements--loading.png
- 1440x900-dark/27-tax-and-charges--error-connection.png
- 1440x900-dark/27-tax-and-charges--loading.png
- 1440x900-dark/28-document-branding--error-connection.png
- 1440x900-dark/28-document-branding--loading.png
- 1440x900-dark/29-finance-users--error-connection.png
- 1440x900-dark/29-finance-users--loading.png
- 1440x900-dark/32-whatsapp-templates--error-connection.png
- 1440x900-dark/34-twilio-whatsapp-setup--error-connection.png
- 1440x900-dark/34-twilio-whatsapp-setup--loading.png
- 1440x900-dark/35-email-and-ai-setup--error-connection.png
- 1440x900-dark/35-email-and-ai-setup--loading.png
- 1440x900-light/11-services-and-rates--error-connection.png
- 1440x900-light/11-services-and-rates--loading.png
- 1440x900-light/16-journal-entry--error-connection.png
- 1440x900-light/16-journal-entry--loading.png
- 1440x900-light/17-bank-reconciliation--error-connection.png
- 1440x900-light/17-bank-reconciliation--loading.png
- 1440x900-light/21-posting-center--error-connection.png
- 1440x900-light/21-posting-center--loading.png
- 1440x900-light/24-file-costing--error-connection.png
- 1440x900-light/24-file-costing--loading.png
- 1440x900-light/25-service-costing--error-connection.png
- 1440x900-light/25-service-costing--loading.png
- 1440x900-light/26-reports-and-statements--error-connection.png
- 1440x900-light/26-reports-and-statements--loading.png
- 1440x900-light/27-tax-and-charges--error-connection.png
- 1440x900-light/27-tax-and-charges--loading.png
- 1440x900-light/28-document-branding--error-connection.png
- 1440x900-light/28-document-branding--loading.png
- 1440x900-light/29-finance-users--error-connection.png
- 1440x900-light/29-finance-users--loading.png
- 1440x900-light/32-whatsapp-templates--error-connection.png
- 1440x900-light/34-twilio-whatsapp-setup--error-connection.png
- 1440x900-light/34-twilio-whatsapp-setup--loading.png
- 1440x900-light/35-email-and-ai-setup--error-connection.png
- 1440x900-light/35-email-and-ai-setup--loading.png
- 390x844-dark/11-services-and-rates--error-connection.png
- 390x844-dark/11-services-and-rates--loading.png
- 390x844-dark/16-journal-entry--error-connection.png
- 390x844-dark/16-journal-entry--loading.png
- 390x844-dark/17-bank-reconciliation--error-connection.png
- 390x844-dark/17-bank-reconciliation--loading.png
- 390x844-dark/21-posting-center--error-connection.png
- 390x844-dark/21-posting-center--loading.png
- 390x844-dark/24-file-costing--error-connection.png
- 390x844-dark/24-file-costing--loading.png
- 390x844-dark/25-service-costing--error-connection.png
- 390x844-dark/25-service-costing--loading.png
- 390x844-dark/26-reports-and-statements--error-connection.png
- 390x844-dark/26-reports-and-statements--loading.png
- 390x844-dark/27-tax-and-charges--error-connection.png
- 390x844-dark/27-tax-and-charges--loading.png
- 390x844-dark/28-document-branding--error-connection.png
- 390x844-dark/28-document-branding--loading.png
- 390x844-dark/29-finance-users--error-connection.png
- 390x844-dark/29-finance-users--loading.png
- 390x844-dark/32-whatsapp-templates--error-connection.png
- 390x844-dark/34-twilio-whatsapp-setup--error-connection.png
- 390x844-dark/34-twilio-whatsapp-setup--loading.png
- 390x844-dark/35-email-and-ai-setup--error-connection.png
- 390x844-dark/35-email-and-ai-setup--loading.png
- 390x844-light/11-services-and-rates--error-connection.png
- 390x844-light/11-services-and-rates--loading.png
- 390x844-light/16-journal-entry--error-connection.png
- 390x844-light/16-journal-entry--loading.png
- 390x844-light/17-bank-reconciliation--error-connection.png
- 390x844-light/17-bank-reconciliation--loading.png
- 390x844-light/21-posting-center--error-connection.png
- 390x844-light/21-posting-center--loading.png
- 390x844-light/24-file-costing--error-connection.png
- 390x844-light/24-file-costing--loading.png
- 390x844-light/25-service-costing--error-connection.png
- 390x844-light/25-service-costing--loading.png
- 390x844-light/26-reports-and-statements--error-connection.png
- 390x844-light/26-reports-and-statements--loading.png
- 390x844-light/27-tax-and-charges--error-connection.png
- 390x844-light/27-tax-and-charges--loading.png
- 390x844-light/28-document-branding--error-connection.png
- 390x844-light/28-document-branding--loading.png
- 390x844-light/29-finance-users--error-connection.png
- 390x844-light/29-finance-users--loading.png
- 390x844-light/32-whatsapp-templates--error-connection.png
- 390x844-light/34-twilio-whatsapp-setup--error-connection.png
- 390x844-light/34-twilio-whatsapp-setup--loading.png
- 390x844-light/35-email-and-ai-setup--error-connection.png
- 390x844-light/35-email-and-ai-setup--loading.png

## Identical across sections

Byte-identical pictures of different sections (a picture that cannot show which section it is). 152 of the 222 pictures counted for the 222 rule are distinct images. The 390 loading frame has no title or breadcrumb, so it is the same image for every section whose loading state is the plain skeleton.

- 390x844-light-reduced-motion · loading · 18 pictures: 01-dashboard, 03-leads-and-crm, 04-crm-insights, 05-booking-crm, 06-marketing-pages, 08-invoices-and-receipts, 09-packages-and-services, 10-group-tickets, 12-visas, 13-procurement-desk, 14-finance-dashboard, 15-chart-of-accounts, 18-customers, 19-vendors, 22-vouchers, 23-bank-and-cash, 31-user-management, 33-vendor-wa-templates
- 390x844-dark · loading · 17 pictures: 03-leads-and-crm, 04-crm-insights, 05-booking-crm, 06-marketing-pages, 08-invoices-and-receipts, 09-packages-and-services, 10-group-tickets, 12-visas, 13-procurement-desk, 14-finance-dashboard, 15-chart-of-accounts, 18-customers, 19-vendors, 22-vouchers, 23-bank-and-cash, 31-user-management, 33-vendor-wa-templates
- 390x844-light · loading · 17 pictures: 03-leads-and-crm, 04-crm-insights, 05-booking-crm, 06-marketing-pages, 08-invoices-and-receipts, 09-packages-and-services, 10-group-tickets, 12-visas, 13-procurement-desk, 14-finance-dashboard, 15-chart-of-accounts, 18-customers, 19-vendors, 22-vouchers, 23-bank-and-cash, 31-user-management, 33-vendor-wa-templates
- 390x844-dark · loading · 2 pictures: 07-google-sheets, 20-statements
- 390x844-dark · error-connection · 2 pictures: 18-customers, 19-vendors
- 390x844-light-reduced-motion · loading · 2 pictures: 07-google-sheets, 20-statements
- 390x844-light · loading · 2 pictures: 07-google-sheets, 20-statements
- 390x844-light · error-connection · 2 pictures: 18-customers, 19-vendors

## 00-shell · Shell

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| sign-in · form | [C](1440x900-light/00-shell.sign-in--form.png) | [C](1440x900-dark/00-shell.sign-in--form.png) | [C](390x844-light/00-shell.sign-in--form.png) | [C](390x844-dark/00-shell.sign-in--form.png) | [C](390x844-light-reduced-motion/00-shell.sign-in--form.png) |
| lockout · checking | [C](1440x900-light/00-shell.lockout--checking.png) | [C](1440x900-dark/00-shell.lockout--checking.png) | [C](390x844-light/00-shell.lockout--checking.png) | [C](390x844-dark/00-shell.lockout--checking.png) | [C](390x844-light-reduced-motion/00-shell.lockout--checking.png) |
| lockout · could-not-check | [C †](1440x900-light/00-shell.lockout--could-not-check.png) | [C †](1440x900-dark/00-shell.lockout--could-not-check.png) | [C †](390x844-light/00-shell.lockout--could-not-check.png) | [C †](390x844-dark/00-shell.lockout--could-not-check.png) | [C †](390x844-light-reduced-motion/00-shell.lockout--could-not-check.png) |
| lockout · awaiting-access | [C · SAMPLE †](1440x900-light/00-shell.lockout--awaiting-access.png) | [C · SAMPLE †](1440x900-dark/00-shell.lockout--awaiting-access.png) | [C · SAMPLE †](390x844-light/00-shell.lockout--awaiting-access.png) | [C · SAMPLE †](390x844-dark/00-shell.lockout--awaiting-access.png) | [C · SAMPLE †](390x844-light-reduced-motion/00-shell.lockout--awaiting-access.png) |
| drawer · empty |  |  | [A](390x844-light/00-shell.drawer--empty.png) | [A](390x844-dark/00-shell.drawer--empty.png) |  |
| rail-collapsed · empty | [A](1440x900-light/00-shell.rail-collapsed--empty.png) | [A](1440x900-dark/00-shell.rail-collapsed--empty.png) |  |  |  |
| notifications · empty | [A](1440x900-light/00-shell.notifications--empty.png) | [A](1440x900-dark/00-shell.notifications--empty.png) | [A](390x844-light/00-shell.notifications--empty.png) | [A](390x844-dark/00-shell.notifications--empty.png) |  |

† A signed-in user with no staff record, under the real rules: the app reports a permission denial as a connection problem (app finding for the lockout batch)
† Reachable only with a rules change: emulator-only rules variant (G01-S11)

## 01-dashboard · Dashboard

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/01-dashboard--empty.png) | [A](1440x900-dark/01-dashboard--empty.png) | [A](390x844-light/01-dashboard--empty.png) | [A](390x844-dark/01-dashboard--empty.png) |  |
| loading (222) | [A](1440x900-light/01-dashboard--loading.png) | [A](1440x900-dark/01-dashboard--loading.png) | [A](390x844-light/01-dashboard--loading.png) | [A](390x844-dark/01-dashboard--loading.png) | [A](390x844-light-reduced-motion/01-dashboard--loading.png) |
| error-connection (222) | [A](1440x900-light/01-dashboard--error-connection.png) | [A](1440x900-dark/01-dashboard--error-connection.png) | [A](390x844-light/01-dashboard--error-connection.png) | [A](390x844-dark/01-dashboard--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/01-dashboard--populated.png) | [A · SAMPLE](1440x900-dark/01-dashboard--populated.png) | [A · SAMPLE](390x844-light/01-dashboard--populated.png) | [A · SAMPLE](390x844-dark/01-dashboard--populated.png) |  |

## 02-quotations · Quotations

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A-composed †](1440x900-light/02-quotations--empty.png) | [A-composed †](1440x900-dark/02-quotations--empty.png) | [A-composed †](390x844-light/02-quotations--empty.png) | [A-composed †](390x844-dark/02-quotations--empty.png) |  |
| loading (222) | [A-composed †](1440x900-light/02-quotations--loading.png) | [A-composed †](1440x900-dark/02-quotations--loading.png) | [A-composed †](390x844-light/02-quotations--loading.png) | [A-composed †](390x844-dark/02-quotations--loading.png) | [A-composed †](390x844-light-reduced-motion/02-quotations--loading.png) |
| error-connection (222) | [A](1440x900-light/02-quotations--error-connection.png) | [A](1440x900-dark/02-quotations--error-connection.png) | [A](390x844-light/02-quotations--error-connection.png) | [A](390x844-dark/02-quotations--error-connection.png) |  |
| populated | [A-composed · SAMPLE †](1440x900-light/02-quotations--populated.png) | [A-composed · SAMPLE †](1440x900-dark/02-quotations--populated.png) | [A-composed · SAMPLE †](390x844-light/02-quotations--populated.png) | [A-composed · SAMPLE †](390x844-dark/02-quotations--populated.png) |  |

† Composed frame: the real rail, top bar and Quotations module, fed by a test adapter (in the live shell Quotations always uses the live adapter)

## 03-leads-and-crm · Leads & CRM

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/03-leads-and-crm--empty.png) | [A](1440x900-dark/03-leads-and-crm--empty.png) | [A](390x844-light/03-leads-and-crm--empty.png) | [A](390x844-dark/03-leads-and-crm--empty.png) |  |
| loading (222) | [A](1440x900-light/03-leads-and-crm--loading.png) | [A](1440x900-dark/03-leads-and-crm--loading.png) | [A](390x844-light/03-leads-and-crm--loading.png) | [A](390x844-dark/03-leads-and-crm--loading.png) | [A](390x844-light-reduced-motion/03-leads-and-crm--loading.png) |
| error-connection (222) | [A](1440x900-light/03-leads-and-crm--error-connection.png) | [A](1440x900-dark/03-leads-and-crm--error-connection.png) | [A](390x844-light/03-leads-and-crm--error-connection.png) | [A](390x844-dark/03-leads-and-crm--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/03-leads-and-crm--populated.png) | [A · SAMPLE](1440x900-dark/03-leads-and-crm--populated.png) | [A · SAMPLE](390x844-light/03-leads-and-crm--populated.png) | [A · SAMPLE](390x844-dark/03-leads-and-crm--populated.png) |  |
| detail · populated | [C · SAMPLE](1440x900-light/03-leads-and-crm.detail--populated.png) | [C · SAMPLE](1440x900-dark/03-leads-and-crm.detail--populated.png) | [C · SAMPLE †](390x844-light/03-leads-and-crm.detail--populated.png) | [C · SAMPLE †](390x844-dark/03-leads-and-crm.detail--populated.png) | [C · SAMPLE †](390x844-light-reduced-motion/03-leads-and-crm.detail--populated.png) |
| documents · empty | [C · SAMPLE](1440x900-light/03-leads-and-crm.documents--empty.png) | [C · SAMPLE](1440x900-dark/03-leads-and-crm.documents--empty.png) | [C · SAMPLE †](390x844-light/03-leads-and-crm.documents--empty.png) | [C · SAMPLE †](390x844-dark/03-leads-and-crm.documents--empty.png) | [C · SAMPLE †](390x844-light-reduced-motion/03-leads-and-crm.documents--empty.png) |
| documents · populated | [C · SAMPLE](1440x900-light/03-leads-and-crm.documents--populated.png) | [C · SAMPLE](1440x900-dark/03-leads-and-crm.documents--populated.png) | [C · SAMPLE †](390x844-light/03-leads-and-crm.documents--populated.png) | [C · SAMPLE †](390x844-dark/03-leads-and-crm.documents--populated.png) | [C · SAMPLE †](390x844-light-reduced-motion/03-leads-and-crm.documents--populated.png) |

† Opened at 1440 and resized: the camera could not scroll the 390 lead list to this row

## 04-crm-insights · CRM Insights

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/04-crm-insights--empty.png) | [A](1440x900-dark/04-crm-insights--empty.png) | [A](390x844-light/04-crm-insights--empty.png) | [A](390x844-dark/04-crm-insights--empty.png) |  |
| loading (222) | [A](1440x900-light/04-crm-insights--loading.png) | [A](1440x900-dark/04-crm-insights--loading.png) | [A](390x844-light/04-crm-insights--loading.png) | [A](390x844-dark/04-crm-insights--loading.png) | [A](390x844-light-reduced-motion/04-crm-insights--loading.png) |
| error-connection (222) | [A](1440x900-light/04-crm-insights--error-connection.png) | [A](1440x900-dark/04-crm-insights--error-connection.png) | [A](390x844-light/04-crm-insights--error-connection.png) | [A](390x844-dark/04-crm-insights--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/04-crm-insights--populated.png) | [A · SAMPLE](1440x900-dark/04-crm-insights--populated.png) | [A · SAMPLE](390x844-light/04-crm-insights--populated.png) | [A · SAMPLE](390x844-dark/04-crm-insights--populated.png) |  |

## 05-booking-crm · Booking CRM

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/05-booking-crm--empty.png) | [A](1440x900-dark/05-booking-crm--empty.png) | [A](390x844-light/05-booking-crm--empty.png) | [A](390x844-dark/05-booking-crm--empty.png) |  |
| loading (222) | [A](1440x900-light/05-booking-crm--loading.png) | [A](1440x900-dark/05-booking-crm--loading.png) | [A](390x844-light/05-booking-crm--loading.png) | [A](390x844-dark/05-booking-crm--loading.png) | [A](390x844-light-reduced-motion/05-booking-crm--loading.png) |
| error-connection (222) | [A](1440x900-light/05-booking-crm--error-connection.png) | [A](1440x900-dark/05-booking-crm--error-connection.png) | [A](390x844-light/05-booking-crm--error-connection.png) | [A](390x844-dark/05-booking-crm--error-connection.png) |  |
| populated | [A · SAMPLE †](1440x900-light/05-booking-crm--populated.png) | [A · SAMPLE †](1440x900-dark/05-booking-crm--populated.png) | [A · SAMPLE †](390x844-light/05-booking-crm--populated.png) | [A · SAMPLE †](390x844-dark/05-booking-crm--populated.png) |  |
| detail · empty | [C · SAMPLE](1440x900-light/05-booking-crm.detail--empty.png) | [C · SAMPLE](1440x900-dark/05-booking-crm.detail--empty.png) | [C · SAMPLE](390x844-light/05-booking-crm.detail--empty.png) | [C · SAMPLE](390x844-dark/05-booking-crm.detail--empty.png) | [C · SAMPLE](390x844-light-reduced-motion/05-booking-crm.detail--empty.png) |
| detail · populated | [C · SAMPLE](1440x900-light/05-booking-crm.detail--populated.png) | [C · SAMPLE](1440x900-dark/05-booking-crm.detail--populated.png) | [C · SAMPLE](390x844-light/05-booking-crm.detail--populated.png) | [C · SAMPLE](390x844-dark/05-booking-crm.detail--populated.png) | [C · SAMPLE](390x844-light-reduced-motion/05-booking-crm.detail--populated.png) |

† No SAMPLE data on this screen's first view: measured against the empty picture with the band cut off (differs_from_empty_px in index.json)

## 06-marketing-pages · Marketing Pages

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/06-marketing-pages--empty.png) | [A](1440x900-dark/06-marketing-pages--empty.png) | [A](390x844-light/06-marketing-pages--empty.png) | [A](390x844-dark/06-marketing-pages--empty.png) |  |
| loading (222) | [A](1440x900-light/06-marketing-pages--loading.png) | [A](1440x900-dark/06-marketing-pages--loading.png) | [A](390x844-light/06-marketing-pages--loading.png) | [A](390x844-dark/06-marketing-pages--loading.png) | [A](390x844-light-reduced-motion/06-marketing-pages--loading.png) |
| error-connection (222) | [A](1440x900-light/06-marketing-pages--error-connection.png) | [A](1440x900-dark/06-marketing-pages--error-connection.png) | [A](390x844-light/06-marketing-pages--error-connection.png) | [A](390x844-dark/06-marketing-pages--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/06-marketing-pages--populated.png) | [A · SAMPLE](1440x900-dark/06-marketing-pages--populated.png) | [A · SAMPLE](390x844-light/06-marketing-pages--populated.png) | [A · SAMPLE](390x844-dark/06-marketing-pages--populated.png) |  |
| routing · routed | [C · SAMPLE](1440x900-light/06-marketing-pages.routing--routed.png) | [C · SAMPLE](1440x900-dark/06-marketing-pages.routing--routed.png) | [C · SAMPLE](390x844-light/06-marketing-pages.routing--routed.png) | [C · SAMPLE](390x844-dark/06-marketing-pages.routing--routed.png) | [C · SAMPLE](390x844-light-reduced-motion/06-marketing-pages.routing--routed.png) |
| routing · none | [C · SAMPLE](1440x900-light/06-marketing-pages.routing--none.png) | [C · SAMPLE](1440x900-dark/06-marketing-pages.routing--none.png) | [C · SAMPLE](390x844-light/06-marketing-pages.routing--none.png) | [C · SAMPLE](390x844-dark/06-marketing-pages.routing--none.png) | [C · SAMPLE](390x844-light-reduced-motion/06-marketing-pages.routing--none.png) |

## 07-google-sheets · Google Sheets

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/07-google-sheets--empty.png) | [A](1440x900-dark/07-google-sheets--empty.png) | [A](390x844-light/07-google-sheets--empty.png) | [A](390x844-dark/07-google-sheets--empty.png) |  |
| loading (222) | [A](1440x900-light/07-google-sheets--loading.png) | [A](1440x900-dark/07-google-sheets--loading.png) | [A](390x844-light/07-google-sheets--loading.png) | [A](390x844-dark/07-google-sheets--loading.png) | [A](390x844-light-reduced-motion/07-google-sheets--loading.png) |
| error-connection (222) | [A](1440x900-light/07-google-sheets--error-connection.png) | [A](1440x900-dark/07-google-sheets--error-connection.png) | [A](390x844-light/07-google-sheets--error-connection.png) | [A](390x844-dark/07-google-sheets--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/07-google-sheets--populated.png) | [A · SAMPLE](1440x900-dark/07-google-sheets--populated.png) | [A · SAMPLE](390x844-light/07-google-sheets--populated.png) | [A · SAMPLE](390x844-dark/07-google-sheets--populated.png) |  |

## 08-invoices-and-receipts · Invoices & Receipts

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/08-invoices-and-receipts--empty.png) | [A](1440x900-dark/08-invoices-and-receipts--empty.png) | [A](390x844-light/08-invoices-and-receipts--empty.png) | [A](390x844-dark/08-invoices-and-receipts--empty.png) |  |
| loading (222) | [A](1440x900-light/08-invoices-and-receipts--loading.png) | [A](1440x900-dark/08-invoices-and-receipts--loading.png) | [A](390x844-light/08-invoices-and-receipts--loading.png) | [A](390x844-dark/08-invoices-and-receipts--loading.png) | [A](390x844-light-reduced-motion/08-invoices-and-receipts--loading.png) |
| error-connection (222) | [A](1440x900-light/08-invoices-and-receipts--error-connection.png) | [A](1440x900-dark/08-invoices-and-receipts--error-connection.png) | [A](390x844-light/08-invoices-and-receipts--error-connection.png) | [A](390x844-dark/08-invoices-and-receipts--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/08-invoices-and-receipts--populated.png) | [A · SAMPLE](1440x900-dark/08-invoices-and-receipts--populated.png) | [A · SAMPLE](390x844-light/08-invoices-and-receipts--populated.png) | [A · SAMPLE](390x844-dark/08-invoices-and-receipts--populated.png) |  |

## 09-packages-and-services · Packages & Services

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/09-packages-and-services--empty.png) | [A](1440x900-dark/09-packages-and-services--empty.png) | [A](390x844-light/09-packages-and-services--empty.png) | [A](390x844-dark/09-packages-and-services--empty.png) |  |
| loading (222) | [A](1440x900-light/09-packages-and-services--loading.png) | [A](1440x900-dark/09-packages-and-services--loading.png) | [A](390x844-light/09-packages-and-services--loading.png) | [A](390x844-dark/09-packages-and-services--loading.png) | [A](390x844-light-reduced-motion/09-packages-and-services--loading.png) |
| error-connection (222) | [A](1440x900-light/09-packages-and-services--error-connection.png) | [A](1440x900-dark/09-packages-and-services--error-connection.png) | [A](390x844-light/09-packages-and-services--error-connection.png) | [A](390x844-dark/09-packages-and-services--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/09-packages-and-services--populated.png) | [A · SAMPLE](1440x900-dark/09-packages-and-services--populated.png) |  |  |  |

## 10-group-tickets · Group Tickets

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/10-group-tickets--empty.png) | [A](1440x900-dark/10-group-tickets--empty.png) | [A](390x844-light/10-group-tickets--empty.png) | [A](390x844-dark/10-group-tickets--empty.png) |  |
| loading (222) | [A](1440x900-light/10-group-tickets--loading.png) | [A](1440x900-dark/10-group-tickets--loading.png) | [A](390x844-light/10-group-tickets--loading.png) | [A](390x844-dark/10-group-tickets--loading.png) | [A](390x844-light-reduced-motion/10-group-tickets--loading.png) |
| error-connection (222) | [A](1440x900-light/10-group-tickets--error-connection.png) | [A](1440x900-dark/10-group-tickets--error-connection.png) | [A](390x844-light/10-group-tickets--error-connection.png) | [A](390x844-dark/10-group-tickets--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/10-group-tickets--populated.png) | [A · SAMPLE](1440x900-dark/10-group-tickets--populated.png) | [A · SAMPLE](390x844-light/10-group-tickets--populated.png) | [A · SAMPLE](390x844-dark/10-group-tickets--populated.png) |  |

## 11-services-and-rates · Services & Rates

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/11-services-and-rates--empty.png) | [A](1440x900-dark/11-services-and-rates--empty.png) | [A](390x844-light/11-services-and-rates--empty.png) | [A](390x844-dark/11-services-and-rates--empty.png) |  |
| loading (222) | [A](1440x900-light/11-services-and-rates--loading.png) | [A](1440x900-dark/11-services-and-rates--loading.png) | [A](390x844-light/11-services-and-rates--loading.png) | [A](390x844-dark/11-services-and-rates--loading.png) | [A](390x844-light-reduced-motion/11-services-and-rates--loading.png) |
| error-connection (222) | [A](1440x900-light/11-services-and-rates--error-connection.png) | [A](1440x900-dark/11-services-and-rates--error-connection.png) | [A](390x844-light/11-services-and-rates--error-connection.png) | [A](390x844-dark/11-services-and-rates--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/11-services-and-rates--populated.png) | [A · SAMPLE](1440x900-dark/11-services-and-rates--populated.png) |  |  |  |

## 12-visas · Visas

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A †](1440x900-light/12-visas--empty.png) | [A †](1440x900-dark/12-visas--empty.png) | [A †](390x844-light/12-visas--empty.png) | [A †](390x844-dark/12-visas--empty.png) |  |
| loading (222) | [A](1440x900-light/12-visas--loading.png) | [A](1440x900-dark/12-visas--loading.png) | [A](390x844-light/12-visas--loading.png) | [A](390x844-dark/12-visas--loading.png) | [A](390x844-light-reduced-motion/12-visas--loading.png) |
| error-connection (222) | [A](1440x900-light/12-visas--error-connection.png) | [A](1440x900-dark/12-visas--error-connection.png) | [A](390x844-light/12-visas--error-connection.png) | [A](390x844-dark/12-visas--error-connection.png) |  |
| populated | [A · SAMPLE †](1440x900-light/12-visas--populated.png) | [A · SAMPLE †](1440x900-dark/12-visas--populated.png) | [A · SAMPLE †](390x844-light/12-visas--populated.png) | [A · SAMPLE †](390x844-dark/12-visas--populated.png) |  |

† Built-in country list and prices from the app, not SAMPLE data (Visas has no fixture)
† No SAMPLE data on this screen's first view: measured against the empty picture with the band cut off (differs_from_empty_px in index.json) · Built-in country list and prices from the app, not SAMPLE data (Visas has no fixture)

## 13-procurement-desk · Procurement Desk

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/13-procurement-desk--empty.png) | [A](1440x900-dark/13-procurement-desk--empty.png) | [A](390x844-light/13-procurement-desk--empty.png) | [A](390x844-dark/13-procurement-desk--empty.png) |  |
| loading (222) | [A](1440x900-light/13-procurement-desk--loading.png) | [A](1440x900-dark/13-procurement-desk--loading.png) | [A](390x844-light/13-procurement-desk--loading.png) | [A](390x844-dark/13-procurement-desk--loading.png) | [A](390x844-light-reduced-motion/13-procurement-desk--loading.png) |
| error-connection (222) | [A](1440x900-light/13-procurement-desk--error-connection.png) | [A](1440x900-dark/13-procurement-desk--error-connection.png) | [A](390x844-light/13-procurement-desk--error-connection.png) | [A](390x844-dark/13-procurement-desk--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/13-procurement-desk--populated.png) | [A · SAMPLE](1440x900-dark/13-procurement-desk--populated.png) | [A · SAMPLE](390x844-light/13-procurement-desk--populated.png) | [A · SAMPLE](390x844-dark/13-procurement-desk--populated.png) |  |
| diagnostics · stub-ok | [C · SAMPLE †](1440x900-light/13-procurement-desk.diagnostics--stub-ok.png) | [C · SAMPLE †](1440x900-dark/13-procurement-desk.diagnostics--stub-ok.png) | [C · SAMPLE †](390x844-light/13-procurement-desk.diagnostics--stub-ok.png) | [C · SAMPLE †](390x844-dark/13-procurement-desk.diagnostics--stub-ok.png) | [C · SAMPLE †](390x844-light-reduced-motion/13-procurement-desk.diagnostics--stub-ok.png) |
| diagnostics · stub-down | [C · SAMPLE †](1440x900-light/13-procurement-desk.diagnostics--stub-down.png) | [C · SAMPLE †](1440x900-dark/13-procurement-desk.diagnostics--stub-down.png) | [C · SAMPLE †](390x844-light/13-procurement-desk.diagnostics--stub-down.png) | [C · SAMPLE †](390x844-dark/13-procurement-desk.diagnostics--stub-down.png) | [C · SAMPLE †](390x844-light-reduced-motion/13-procurement-desk.diagnostics--stub-down.png) |
| send · populated | [C · SAMPLE](1440x900-light/13-procurement-desk.send--populated.png) | [C · SAMPLE](1440x900-dark/13-procurement-desk.send--populated.png) | [C · SAMPLE †](390x844-light/13-procurement-desk.send--populated.png) | [C · SAMPLE †](390x844-dark/13-procurement-desk.send--populated.png) | [C · SAMPLE †](390x844-light-reduced-motion/13-procurement-desk.send--populated.png) |
| approve · populated | [C · SAMPLE](1440x900-light/13-procurement-desk.approve--populated.png) | [C · SAMPLE](1440x900-dark/13-procurement-desk.approve--populated.png) | [C · SAMPLE †](390x844-light/13-procurement-desk.approve--populated.png) | [C · SAMPLE †](390x844-dark/13-procurement-desk.approve--populated.png) | [C · SAMPLE †](390x844-light-reduced-motion/13-procurement-desk.approve--populated.png) |
| vendor-sheet · populated | [C · SAMPLE](1440x900-light/13-procurement-desk.vendor-sheet--populated.png) | [C · SAMPLE](1440x900-dark/13-procurement-desk.vendor-sheet--populated.png) | [C · SAMPLE †](390x844-light/13-procurement-desk.vendor-sheet--populated.png) | [C · SAMPLE †](390x844-dark/13-procurement-desk.vendor-sheet--populated.png) | [C · SAMPLE †](390x844-light-reduced-motion/13-procurement-desk.vendor-sheet--populated.png) |

† Health answers come from a local SAMPLE stub, not the real API
† Reached by resizing from 1440; a phone cannot reach it today (G05-P9)

## 14-finance-dashboard · Finance Dashboard

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/14-finance-dashboard--empty.png) | [A](1440x900-dark/14-finance-dashboard--empty.png) | [A](390x844-light/14-finance-dashboard--empty.png) | [A](390x844-dark/14-finance-dashboard--empty.png) |  |
| loading (222) | [A](1440x900-light/14-finance-dashboard--loading.png) | [A](1440x900-dark/14-finance-dashboard--loading.png) | [A](390x844-light/14-finance-dashboard--loading.png) | [A](390x844-dark/14-finance-dashboard--loading.png) | [A](390x844-light-reduced-motion/14-finance-dashboard--loading.png) |
| error-connection (222) | [A](1440x900-light/14-finance-dashboard--error-connection.png) | [A](1440x900-dark/14-finance-dashboard--error-connection.png) | [A](390x844-light/14-finance-dashboard--error-connection.png) | [A](390x844-dark/14-finance-dashboard--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/14-finance-dashboard--populated.png) | [A · SAMPLE](1440x900-dark/14-finance-dashboard--populated.png) | [A · SAMPLE](390x844-light/14-finance-dashboard--populated.png) | [A · SAMPLE](390x844-dark/14-finance-dashboard--populated.png) |  |

## 15-chart-of-accounts · Chart of Accounts

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/15-chart-of-accounts--empty.png) | [A](1440x900-dark/15-chart-of-accounts--empty.png) | [A](390x844-light/15-chart-of-accounts--empty.png) | [A](390x844-dark/15-chart-of-accounts--empty.png) |  |
| loading (222) | [A](1440x900-light/15-chart-of-accounts--loading.png) | [A](1440x900-dark/15-chart-of-accounts--loading.png) | [A](390x844-light/15-chart-of-accounts--loading.png) | [A](390x844-dark/15-chart-of-accounts--loading.png) | [A](390x844-light-reduced-motion/15-chart-of-accounts--loading.png) |
| error-connection (222) | [A](1440x900-light/15-chart-of-accounts--error-connection.png) | [A](1440x900-dark/15-chart-of-accounts--error-connection.png) | [A](390x844-light/15-chart-of-accounts--error-connection.png) | [A](390x844-dark/15-chart-of-accounts--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/15-chart-of-accounts--populated.png) | [A · SAMPLE](1440x900-dark/15-chart-of-accounts--populated.png) | [A · SAMPLE](390x844-light/15-chart-of-accounts--populated.png) | [A · SAMPLE](390x844-dark/15-chart-of-accounts--populated.png) |  |

## 16-journal-entry · Journal Entry

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/16-journal-entry--empty.png) | [A](1440x900-dark/16-journal-entry--empty.png) | [A](390x844-light/16-journal-entry--empty.png) | [A](390x844-dark/16-journal-entry--empty.png) |  |
| loading (222) | [A](1440x900-light/16-journal-entry--loading.png) | [A](1440x900-dark/16-journal-entry--loading.png) | [A](390x844-light/16-journal-entry--loading.png) | [A](390x844-dark/16-journal-entry--loading.png) | [A](390x844-light-reduced-motion/16-journal-entry--loading.png) |
| error-connection (222) | [A](1440x900-light/16-journal-entry--error-connection.png) | [A](1440x900-dark/16-journal-entry--error-connection.png) | [A](390x844-light/16-journal-entry--error-connection.png) | [A](390x844-dark/16-journal-entry--error-connection.png) |  |
| populated | [A · SAMPLE †](1440x900-light/16-journal-entry--populated.png) | [A · SAMPLE †](1440x900-dark/16-journal-entry--populated.png) | [A · SAMPLE †](390x844-light/16-journal-entry--populated.png) | [A · SAMPLE †](390x844-dark/16-journal-entry--populated.png) |  |

† No SAMPLE data on this screen's first view: measured against the empty picture with the band cut off (differs_from_empty_px in index.json)

## 17-bank-reconciliation · Bank Reconciliation

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/17-bank-reconciliation--empty.png) | [A](1440x900-dark/17-bank-reconciliation--empty.png) | [A](390x844-light/17-bank-reconciliation--empty.png) | [A](390x844-dark/17-bank-reconciliation--empty.png) |  |
| loading (222) | [A](1440x900-light/17-bank-reconciliation--loading.png) | [A](1440x900-dark/17-bank-reconciliation--loading.png) | [A](390x844-light/17-bank-reconciliation--loading.png) | [A](390x844-dark/17-bank-reconciliation--loading.png) | [A](390x844-light-reduced-motion/17-bank-reconciliation--loading.png) |
| error-connection (222) | [A](1440x900-light/17-bank-reconciliation--error-connection.png) | [A](1440x900-dark/17-bank-reconciliation--error-connection.png) | [A](390x844-light/17-bank-reconciliation--error-connection.png) | [A](390x844-dark/17-bank-reconciliation--error-connection.png) |  |
| populated | [A · SAMPLE †](1440x900-light/17-bank-reconciliation--populated.png) | [A · SAMPLE †](1440x900-dark/17-bank-reconciliation--populated.png) | [A · SAMPLE †](390x844-light/17-bank-reconciliation--populated.png) | [A · SAMPLE †](390x844-dark/17-bank-reconciliation--populated.png) |  |

† No SAMPLE data on this screen's first view: measured against the empty picture with the band cut off (differs_from_empty_px in index.json)

## 18-customers · Customers

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/18-customers--empty.png) | [A](1440x900-dark/18-customers--empty.png) | [A](390x844-light/18-customers--empty.png) | [A](390x844-dark/18-customers--empty.png) |  |
| loading (222) | [A](1440x900-light/18-customers--loading.png) | [A](1440x900-dark/18-customers--loading.png) | [A](390x844-light/18-customers--loading.png) | [A](390x844-dark/18-customers--loading.png) | [A](390x844-light-reduced-motion/18-customers--loading.png) |
| error-connection (222) | [A](1440x900-light/18-customers--error-connection.png) | [A](1440x900-dark/18-customers--error-connection.png) | [A](390x844-light/18-customers--error-connection.png) | [A](390x844-dark/18-customers--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/18-customers--populated.png) | [A · SAMPLE](1440x900-dark/18-customers--populated.png) | [A · SAMPLE](390x844-light/18-customers--populated.png) | [A · SAMPLE](390x844-dark/18-customers--populated.png) |  |

## 19-vendors · Vendors

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/19-vendors--empty.png) | [A](1440x900-dark/19-vendors--empty.png) | [A](390x844-light/19-vendors--empty.png) | [A](390x844-dark/19-vendors--empty.png) |  |
| loading (222) | [A](1440x900-light/19-vendors--loading.png) | [A](1440x900-dark/19-vendors--loading.png) | [A](390x844-light/19-vendors--loading.png) | [A](390x844-dark/19-vendors--loading.png) | [A](390x844-light-reduced-motion/19-vendors--loading.png) |
| error-connection (222) | [A](1440x900-light/19-vendors--error-connection.png) | [A](1440x900-dark/19-vendors--error-connection.png) | [A](390x844-light/19-vendors--error-connection.png) | [A](390x844-dark/19-vendors--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/19-vendors--populated.png) | [A · SAMPLE](1440x900-dark/19-vendors--populated.png) | [A · SAMPLE](390x844-light/19-vendors--populated.png) | [A · SAMPLE](390x844-dark/19-vendors--populated.png) |  |

## 20-statements · Statements

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/20-statements--empty.png) | [A](1440x900-dark/20-statements--empty.png) | [A](390x844-light/20-statements--empty.png) | [A](390x844-dark/20-statements--empty.png) |  |
| loading (222) | [A](1440x900-light/20-statements--loading.png) | [A](1440x900-dark/20-statements--loading.png) | [A](390x844-light/20-statements--loading.png) | [A](390x844-dark/20-statements--loading.png) | [A](390x844-light-reduced-motion/20-statements--loading.png) |
| error-connection (222) | [A](1440x900-light/20-statements--error-connection.png) | [A](1440x900-dark/20-statements--error-connection.png) | [A](390x844-light/20-statements--error-connection.png) | [A](390x844-dark/20-statements--error-connection.png) |  |
| populated | [A · SAMPLE †](1440x900-light/20-statements--populated.png) | [A · SAMPLE †](1440x900-dark/20-statements--populated.png) | [A · SAMPLE †](390x844-light/20-statements--populated.png) | [A · SAMPLE †](390x844-dark/20-statements--populated.png) |  |

† No SAMPLE data on this screen's first view: measured against the empty picture with the band cut off (differs_from_empty_px in index.json)

## 21-posting-center · Posting Center

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/21-posting-center--empty.png) | [A](1440x900-dark/21-posting-center--empty.png) | [A](390x844-light/21-posting-center--empty.png) | [A](390x844-dark/21-posting-center--empty.png) |  |
| loading (222) | [A](1440x900-light/21-posting-center--loading.png) | [A](1440x900-dark/21-posting-center--loading.png) | [A](390x844-light/21-posting-center--loading.png) | [A](390x844-dark/21-posting-center--loading.png) | [A](390x844-light-reduced-motion/21-posting-center--loading.png) |
| error-connection (222) | [A](1440x900-light/21-posting-center--error-connection.png) | [A](1440x900-dark/21-posting-center--error-connection.png) | [A](390x844-light/21-posting-center--error-connection.png) | [A](390x844-dark/21-posting-center--error-connection.png) |  |
| populated | [A · SAMPLE †](1440x900-light/21-posting-center--populated.png) | [A · SAMPLE †](1440x900-dark/21-posting-center--populated.png) | [A · SAMPLE †](390x844-light/21-posting-center--populated.png) | [A · SAMPLE †](390x844-dark/21-posting-center--populated.png) |  |

† No SAMPLE data on this screen's first view: measured against the empty picture with the band cut off (differs_from_empty_px in index.json)

## 22-vouchers · Vouchers

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/22-vouchers--empty.png) | [A](1440x900-dark/22-vouchers--empty.png) | [A](390x844-light/22-vouchers--empty.png) | [A](390x844-dark/22-vouchers--empty.png) |  |
| loading (222) | [A](1440x900-light/22-vouchers--loading.png) | [A](1440x900-dark/22-vouchers--loading.png) | [A](390x844-light/22-vouchers--loading.png) | [A](390x844-dark/22-vouchers--loading.png) | [A](390x844-light-reduced-motion/22-vouchers--loading.png) |
| error-connection (222) | [A](1440x900-light/22-vouchers--error-connection.png) | [A](1440x900-dark/22-vouchers--error-connection.png) | [A](390x844-light/22-vouchers--error-connection.png) | [A](390x844-dark/22-vouchers--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/22-vouchers--populated.png) | [A · SAMPLE](1440x900-dark/22-vouchers--populated.png) | [A · SAMPLE](390x844-light/22-vouchers--populated.png) | [A · SAMPLE](390x844-dark/22-vouchers--populated.png) |  |

## 23-bank-and-cash · Bank & Cash

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/23-bank-and-cash--empty.png) | [A](1440x900-dark/23-bank-and-cash--empty.png) | [A](390x844-light/23-bank-and-cash--empty.png) | [A](390x844-dark/23-bank-and-cash--empty.png) |  |
| loading (222) | [A](1440x900-light/23-bank-and-cash--loading.png) | [A](1440x900-dark/23-bank-and-cash--loading.png) | [A](390x844-light/23-bank-and-cash--loading.png) | [A](390x844-dark/23-bank-and-cash--loading.png) | [A](390x844-light-reduced-motion/23-bank-and-cash--loading.png) |
| error-connection (222) | [A](1440x900-light/23-bank-and-cash--error-connection.png) | [A](1440x900-dark/23-bank-and-cash--error-connection.png) | [A](390x844-light/23-bank-and-cash--error-connection.png) | [A](390x844-dark/23-bank-and-cash--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/23-bank-and-cash--populated.png) | [A · SAMPLE](1440x900-dark/23-bank-and-cash--populated.png) | [A · SAMPLE](390x844-light/23-bank-and-cash--populated.png) | [A · SAMPLE](390x844-dark/23-bank-and-cash--populated.png) |  |

## 24-file-costing · File Costing

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/24-file-costing--empty.png) | [A](1440x900-dark/24-file-costing--empty.png) | [A](390x844-light/24-file-costing--empty.png) | [A](390x844-dark/24-file-costing--empty.png) |  |
| loading (222) | [A](1440x900-light/24-file-costing--loading.png) | [A](1440x900-dark/24-file-costing--loading.png) | [A](390x844-light/24-file-costing--loading.png) | [A](390x844-dark/24-file-costing--loading.png) | [A](390x844-light-reduced-motion/24-file-costing--loading.png) |
| error-connection (222) | [A](1440x900-light/24-file-costing--error-connection.png) | [A](1440x900-dark/24-file-costing--error-connection.png) | [A](390x844-light/24-file-costing--error-connection.png) | [A](390x844-dark/24-file-costing--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/24-file-costing--populated.png) | [A · SAMPLE](1440x900-dark/24-file-costing--populated.png) | [A · SAMPLE](390x844-light/24-file-costing--populated.png) | [A · SAMPLE](390x844-dark/24-file-costing--populated.png) |  |

## 25-service-costing · Service Costing

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/25-service-costing--empty.png) | [A](1440x900-dark/25-service-costing--empty.png) | [A](390x844-light/25-service-costing--empty.png) | [A](390x844-dark/25-service-costing--empty.png) |  |
| loading (222) | [A](1440x900-light/25-service-costing--loading.png) | [A](1440x900-dark/25-service-costing--loading.png) | [A](390x844-light/25-service-costing--loading.png) | [A](390x844-dark/25-service-costing--loading.png) | [A](390x844-light-reduced-motion/25-service-costing--loading.png) |
| error-connection (222) | [A](1440x900-light/25-service-costing--error-connection.png) | [A](1440x900-dark/25-service-costing--error-connection.png) | [A](390x844-light/25-service-costing--error-connection.png) | [A](390x844-dark/25-service-costing--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/25-service-costing--populated.png) | [A · SAMPLE](1440x900-dark/25-service-costing--populated.png) | [A · SAMPLE](390x844-light/25-service-costing--populated.png) | [A · SAMPLE](390x844-dark/25-service-costing--populated.png) |  |

## 26-reports-and-statements · Reports & Statements

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/26-reports-and-statements--empty.png) | [A](1440x900-dark/26-reports-and-statements--empty.png) | [A](390x844-light/26-reports-and-statements--empty.png) | [A](390x844-dark/26-reports-and-statements--empty.png) |  |
| loading (222) | [A](1440x900-light/26-reports-and-statements--loading.png) | [A](1440x900-dark/26-reports-and-statements--loading.png) | [A](390x844-light/26-reports-and-statements--loading.png) | [A](390x844-dark/26-reports-and-statements--loading.png) | [A](390x844-light-reduced-motion/26-reports-and-statements--loading.png) |
| error-connection (222) | [A](1440x900-light/26-reports-and-statements--error-connection.png) | [A](1440x900-dark/26-reports-and-statements--error-connection.png) | [A](390x844-light/26-reports-and-statements--error-connection.png) | [A](390x844-dark/26-reports-and-statements--error-connection.png) |  |
| populated | [A · SAMPLE †](1440x900-light/26-reports-and-statements--populated.png) | [A · SAMPLE †](1440x900-dark/26-reports-and-statements--populated.png) | [A · SAMPLE †](390x844-light/26-reports-and-statements--populated.png) | [A · SAMPLE †](390x844-dark/26-reports-and-statements--populated.png) |  |

† No SAMPLE data on this screen's first view: measured against the empty picture with the band cut off (differs_from_empty_px in index.json)

## 27-tax-and-charges · Tax & Charges

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/27-tax-and-charges--empty.png) | [A](1440x900-dark/27-tax-and-charges--empty.png) | [A](390x844-light/27-tax-and-charges--empty.png) | [A](390x844-dark/27-tax-and-charges--empty.png) |  |
| loading (222) | [A](1440x900-light/27-tax-and-charges--loading.png) | [A](1440x900-dark/27-tax-and-charges--loading.png) | [A](390x844-light/27-tax-and-charges--loading.png) | [A](390x844-dark/27-tax-and-charges--loading.png) | [A](390x844-light-reduced-motion/27-tax-and-charges--loading.png) |
| error-connection (222) | [A](1440x900-light/27-tax-and-charges--error-connection.png) | [A](1440x900-dark/27-tax-and-charges--error-connection.png) | [A](390x844-light/27-tax-and-charges--error-connection.png) | [A](390x844-dark/27-tax-and-charges--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/27-tax-and-charges--populated.png) | [A · SAMPLE](1440x900-dark/27-tax-and-charges--populated.png) | [A · SAMPLE](390x844-light/27-tax-and-charges--populated.png) | [A · SAMPLE](390x844-dark/27-tax-and-charges--populated.png) |  |

## 28-document-branding · Document Branding

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/28-document-branding--empty.png) | [A](1440x900-dark/28-document-branding--empty.png) | [A](390x844-light/28-document-branding--empty.png) | [A](390x844-dark/28-document-branding--empty.png) |  |
| loading (222) | [A](1440x900-light/28-document-branding--loading.png) | [A](1440x900-dark/28-document-branding--loading.png) | [A](390x844-light/28-document-branding--loading.png) | [A](390x844-dark/28-document-branding--loading.png) | [A](390x844-light-reduced-motion/28-document-branding--loading.png) |
| error-connection (222) | [A](1440x900-light/28-document-branding--error-connection.png) | [A](1440x900-dark/28-document-branding--error-connection.png) | [A](390x844-light/28-document-branding--error-connection.png) | [A](390x844-dark/28-document-branding--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/28-document-branding--populated.png) | [A · SAMPLE](1440x900-dark/28-document-branding--populated.png) | [A · SAMPLE](390x844-light/28-document-branding--populated.png) | [A · SAMPLE](390x844-dark/28-document-branding--populated.png) |  |

## 29-finance-users · Finance Users

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/29-finance-users--empty.png) | [A](1440x900-dark/29-finance-users--empty.png) | [A](390x844-light/29-finance-users--empty.png) | [A](390x844-dark/29-finance-users--empty.png) |  |
| loading (222) | [A](1440x900-light/29-finance-users--loading.png) | [A](1440x900-dark/29-finance-users--loading.png) | [A](390x844-light/29-finance-users--loading.png) | [A](390x844-dark/29-finance-users--loading.png) | [A](390x844-light-reduced-motion/29-finance-users--loading.png) |
| error-connection (222) | [A](1440x900-light/29-finance-users--error-connection.png) | [A](1440x900-dark/29-finance-users--error-connection.png) | [A](390x844-light/29-finance-users--error-connection.png) | [A](390x844-dark/29-finance-users--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/29-finance-users--populated.png) | [A · SAMPLE](1440x900-dark/29-finance-users--populated.png) | [A · SAMPLE](390x844-light/29-finance-users--populated.png) | [A · SAMPLE](390x844-dark/29-finance-users--populated.png) |  |

## 30-website-content · Website Content

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/30-website-content--empty.png) | [A](1440x900-dark/30-website-content--empty.png) | [A](390x844-light/30-website-content--empty.png) | [A](390x844-dark/30-website-content--empty.png) |  |
| loading (222) | [A](1440x900-light/30-website-content--loading.png) | [A](1440x900-dark/30-website-content--loading.png) | [A](390x844-light/30-website-content--loading.png) | [A](390x844-dark/30-website-content--loading.png) | [A](390x844-light-reduced-motion/30-website-content--loading.png) |
| error-connection (222) | [A](1440x900-light/30-website-content--error-connection.png) | [A](1440x900-dark/30-website-content--error-connection.png) | [A](390x844-light/30-website-content--error-connection.png) | [A](390x844-dark/30-website-content--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/30-website-content--populated.png) | [A · SAMPLE](1440x900-dark/30-website-content--populated.png) | [A · SAMPLE](390x844-light/30-website-content--populated.png) | [A · SAMPLE](390x844-dark/30-website-content--populated.png) |  |

## 31-user-management · User Management

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/31-user-management--empty.png) | [A](1440x900-dark/31-user-management--empty.png) | [A](390x844-light/31-user-management--empty.png) | [A](390x844-dark/31-user-management--empty.png) |  |
| loading (222) | [A](1440x900-light/31-user-management--loading.png) | [A](1440x900-dark/31-user-management--loading.png) | [A](390x844-light/31-user-management--loading.png) | [A](390x844-dark/31-user-management--loading.png) | [A](390x844-light-reduced-motion/31-user-management--loading.png) |
| error-connection (222) | [A](1440x900-light/31-user-management--error-connection.png) | [A](1440x900-dark/31-user-management--error-connection.png) | [A](390x844-light/31-user-management--error-connection.png) | [A](390x844-dark/31-user-management--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/31-user-management--populated.png) | [A · SAMPLE](1440x900-dark/31-user-management--populated.png) | [A · SAMPLE](390x844-light/31-user-management--populated.png) | [A · SAMPLE](390x844-dark/31-user-management--populated.png) |  |

## 32-whatsapp-templates · WhatsApp Templates

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A †](1440x900-light/32-whatsapp-templates--empty.png) | [A †](1440x900-dark/32-whatsapp-templates--empty.png) | [A †](390x844-light/32-whatsapp-templates--empty.png) | [A †](390x844-dark/32-whatsapp-templates--empty.png) |  |
| loading (222) | [A](1440x900-light/32-whatsapp-templates--loading.png) | [A](1440x900-dark/32-whatsapp-templates--loading.png) | [A](390x844-light/32-whatsapp-templates--loading.png) | [A](390x844-dark/32-whatsapp-templates--loading.png) | [A](390x844-light-reduced-motion/32-whatsapp-templates--loading.png) |
| error-connection (222) | [A](1440x900-light/32-whatsapp-templates--error-connection.png) | [A](1440x900-dark/32-whatsapp-templates--error-connection.png) | [A](390x844-light/32-whatsapp-templates--error-connection.png) | [A](390x844-dark/32-whatsapp-templates--error-connection.png) |  |
| populated | [A · SAMPLE †](1440x900-light/32-whatsapp-templates--populated.png) | [A · SAMPLE †](1440x900-dark/32-whatsapp-templates--populated.png) | [A · SAMPLE †](390x844-light/32-whatsapp-templates--populated.png) | [A · SAMPLE †](390x844-dark/32-whatsapp-templates--populated.png) |  |

† Preview text is the app's built-in example (lib/data/models/notification_templates.dart), not SAMPLE data; emoji are not drawn (no emoji font in the offline camera)

## 33-vendor-wa-templates · Vendor WA Templates

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/33-vendor-wa-templates--empty.png) | [A](1440x900-dark/33-vendor-wa-templates--empty.png) | [A](390x844-light/33-vendor-wa-templates--empty.png) | [A](390x844-dark/33-vendor-wa-templates--empty.png) |  |
| loading (222) | [A](1440x900-light/33-vendor-wa-templates--loading.png) | [A](1440x900-dark/33-vendor-wa-templates--loading.png) | [A](390x844-light/33-vendor-wa-templates--loading.png) | [A](390x844-dark/33-vendor-wa-templates--loading.png) | [A](390x844-light-reduced-motion/33-vendor-wa-templates--loading.png) |
| error-connection (222) | [A](1440x900-light/33-vendor-wa-templates--error-connection.png) | [A](1440x900-dark/33-vendor-wa-templates--error-connection.png) | [A](390x844-light/33-vendor-wa-templates--error-connection.png) | [A](390x844-dark/33-vendor-wa-templates--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/33-vendor-wa-templates--populated.png) | [A · SAMPLE](1440x900-dark/33-vendor-wa-templates--populated.png) | [A · SAMPLE](390x844-light/33-vendor-wa-templates--populated.png) | [A · SAMPLE](390x844-dark/33-vendor-wa-templates--populated.png) |  |

## 34-twilio-whatsapp-setup · Twilio / WhatsApp Setup

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/34-twilio-whatsapp-setup--empty.png) | [A](1440x900-dark/34-twilio-whatsapp-setup--empty.png) | [A](390x844-light/34-twilio-whatsapp-setup--empty.png) | [A](390x844-dark/34-twilio-whatsapp-setup--empty.png) |  |
| loading (222) | [A](1440x900-light/34-twilio-whatsapp-setup--loading.png) | [A](1440x900-dark/34-twilio-whatsapp-setup--loading.png) | [A](390x844-light/34-twilio-whatsapp-setup--loading.png) | [A](390x844-dark/34-twilio-whatsapp-setup--loading.png) | [A](390x844-light-reduced-motion/34-twilio-whatsapp-setup--loading.png) |
| error-connection (222) | [A](1440x900-light/34-twilio-whatsapp-setup--error-connection.png) | [A](1440x900-dark/34-twilio-whatsapp-setup--error-connection.png) | [A](390x844-light/34-twilio-whatsapp-setup--error-connection.png) | [A](390x844-dark/34-twilio-whatsapp-setup--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/34-twilio-whatsapp-setup--populated.png) | [A · SAMPLE](1440x900-dark/34-twilio-whatsapp-setup--populated.png) | [A · SAMPLE](390x844-light/34-twilio-whatsapp-setup--populated.png) | [A · SAMPLE](390x844-dark/34-twilio-whatsapp-setup--populated.png) |  |

## 35-email-and-ai-setup · Email & AI Setup

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/35-email-and-ai-setup--empty.png) | [A](1440x900-dark/35-email-and-ai-setup--empty.png) | [A](390x844-light/35-email-and-ai-setup--empty.png) | [A](390x844-dark/35-email-and-ai-setup--empty.png) |  |
| loading (222) | [A](1440x900-light/35-email-and-ai-setup--loading.png) | [A](1440x900-dark/35-email-and-ai-setup--loading.png) | [A](390x844-light/35-email-and-ai-setup--loading.png) | [A](390x844-dark/35-email-and-ai-setup--loading.png) | [A](390x844-light-reduced-motion/35-email-and-ai-setup--loading.png) |
| error-connection (222) | [A](1440x900-light/35-email-and-ai-setup--error-connection.png) | [A](1440x900-dark/35-email-and-ai-setup--error-connection.png) | [A](390x844-light/35-email-and-ai-setup--error-connection.png) | [A](390x844-dark/35-email-and-ai-setup--error-connection.png) |  |
| populated | [A · SAMPLE †](1440x900-light/35-email-and-ai-setup--populated.png) | [A · SAMPLE †](1440x900-dark/35-email-and-ai-setup--populated.png) | [A · SAMPLE †](390x844-light/35-email-and-ai-setup--populated.png) | [A · SAMPLE †](390x844-dark/35-email-and-ai-setup--populated.png) |  |

† No SAMPLE data on this screen's first view: measured against the empty picture with the band cut off (differs_from_empty_px in index.json)

## 36-system-logs · System Logs

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [A](1440x900-light/36-system-logs--empty.png) | [A](1440x900-dark/36-system-logs--empty.png) | [A](390x844-light/36-system-logs--empty.png) | [A](390x844-dark/36-system-logs--empty.png) |  |
| loading (222) | [A](1440x900-light/36-system-logs--loading.png) | [A](1440x900-dark/36-system-logs--loading.png) | [A](390x844-light/36-system-logs--loading.png) | [A](390x844-dark/36-system-logs--loading.png) | [A](390x844-light-reduced-motion/36-system-logs--loading.png) |
| error-connection (222) | [A](1440x900-light/36-system-logs--error-connection.png) | [A](1440x900-dark/36-system-logs--error-connection.png) | [A](390x844-light/36-system-logs--error-connection.png) | [A](390x844-dark/36-system-logs--error-connection.png) |  |
| populated | [A · SAMPLE](1440x900-light/36-system-logs--populated.png) | [A · SAMPLE](1440x900-dark/36-system-logs--populated.png) | [A · SAMPLE](390x844-light/36-system-logs--populated.png) | [A · SAMPLE](390x844-dark/36-system-logs--populated.png) |  |

## 37-settings · Settings

| Screen and state | 1440 light | 1440 dark | 390 light | 390 dark | RM |
|---|---|---|---|---|---|
| empty (222) | [C](1440x900-light/37-settings--empty.png) | [C](1440x900-dark/37-settings--empty.png) | [C](390x844-light/37-settings--empty.png) | [C](390x844-dark/37-settings--empty.png) | [C](390x844-light-reduced-motion/37-settings--empty.png) |
| populated (222) | [C · SAMPLE](1440x900-light/37-settings--populated.png) | [C · SAMPLE](1440x900-dark/37-settings--populated.png) | [C · SAMPLE](390x844-light/37-settings--populated.png) | [C · SAMPLE](390x844-dark/37-settings--populated.png) | [C · SAMPLE](390x844-light-reduced-motion/37-settings--populated.png) |
| connection-lost (222) | [C](1440x900-light/37-settings--connection-lost.png) | [C](1440x900-dark/37-settings--connection-lost.png) | [C](390x844-light/37-settings--connection-lost.png) | [C](390x844-dark/37-settings--connection-lost.png) | [C](390x844-light-reduced-motion/37-settings--connection-lost.png) |

## Legacy pictures (not taken by the console camera)

| File | Pixels | Caution |
|---|---|---|
| [console-booking-dark.png](console-booking-dark.png) | 4320x2700 | GR 4.2: a mock screen built from the kit with invented rows, not the real Booking CRM. |
| [console-booking-list.png](console-booking-list.png) | 4320x2700 | GR 4.2: a mock screen built from the kit with invented rows, not the real Booking CRM. |
| [console-booking-peek.png](console-booking-peek.png) | 4320x2700 | GR 4.2: a mock screen built from the kit with invented rows, not the real Booking CRM. |
| [phase1-builder-step7.png](phase1-builder-step7.png) | 1440x900 | GR 4.2: a true 1440x900 render of a real screen with a fake adapter (test golden copy). |
| [phase1-list-rows.png](phase1-list-rows.png) | 1440x900 | GR 4.2: a true 1440x900 render of a real screen with a fake adapter (test golden copy). |
| [phase1-list-skeleton.png](phase1-list-skeleton.png) | 1440x900 | GR 4.2: a true 1440x900 render of a real screen with a fake adapter (test golden copy). |
| [phase1-pdf-actions-panel.png](phase1-pdf-actions-panel.png) | 1440x900 | GR 4.2: a true 1440x900 render of a real screen with a fake adapter (test golden copy). |
| [phase1-vouchers-tab.png](phase1-vouchers-tab.png) | 1440x900 | GR 4.2: a true 1440x900 render of a real screen with a fake adapter (test golden copy). |
| [redesign-dashboard.png](redesign-dashboard.png) | 3840x2100 | GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today. |
| [redesign-quotation-builder.png](redesign-quotation-builder.png) | 3840x2700 | GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today. |
| [redesign-quotation-button.png](redesign-quotation-button.png) | 1260x480 | GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today. |
| [redesign-quotation-list.png](redesign-quotation-list.png) | 3840x2400 | GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today. |
| [redesign-quotation-review.png](redesign-quotation-review.png) | 3840x3000 | GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today. |
| [redesign-sidebar-collapsed.png](redesign-sidebar-collapsed.png) | 360x2700 | GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today. |
| [redesign-sidebar-expanded.png](redesign-sidebar-expanded.png) | 900x2700 | GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today. |
| [redesign-topbar.png](redesign-topbar.png) | 3840x192 | GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today. |
| [redesign-vouchers-scope.png](redesign-vouchers-scope.png) | 3840x2400 | GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today. |

