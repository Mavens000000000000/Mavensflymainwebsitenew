# MavensFLY Console on phones: audit and repair (17 Dec 2026)

Scope: the staff Console (`/admin`) in a phone browser and as the installed
app. Desktop layout, data, permissions, APIs and workflows are unchanged:
every change is presentation only and is gated on the window size.

## How it was tested (and what that does and does not prove)

- The real Console, built in release mode, running against the Firebase
  emulators with the preview data, driven by Chromium with a phone profile:
  touch enabled, phone user agent, device pixel ratio 2.
- Drags are real touch gestures (`Input.synthesizeScrollGesture`, touch
  source) sent to the Flutter canvas, not mouse-wheel events. The first
  runs used the wheel and hid the defect: the wheel scrolled pages a
  finger could not.
- Every section is opened from the menu, photographed, dragged up three
  times, photographed, dragged back, photographed. "Moved" compares the
  photographs. Forms are opened, dragged, and re-photographed with the
  window cut to 55% of its height, which is what the keyboard leaves.
- Sizes: Android 360x640 and 412x915, iPhone 390x844 and 375x553 (Safari
  with its bars), both phones on their side (844x390, 915x412), iPad
  820x1180, desktop 1440x1100.
- **Not done: a physical Android phone or iPhone, real Safari (WebKit),
  or a really installed app.** No device is attached to this environment.
  The installed app runs the same code in a taller window (no browser
  bars); the only thing the Console changes when installed is hiding the
  Install button. The iPhone runs use the iPhone user agent, so Flutter
  applies its iOS scrolling (bounce), but the engine underneath is
  Chromium. Please confirm on one real iPhone and one real Android phone
  before treating iOS as signed off.
- Frame times come from a shared software-rendered container with no GPU.
  They are useful only against each other, not as phone numbers.

## Root causes found

1. **A pinned header over a list that takes "the rest".** Most sections
   are `Column[title, buttons, figures, filters, Expanded(list)]`. On a
   desktop the header is a strip. On a phone it is most of a screen or
   more, so the list got a strip or nothing and a finger anywhere moved
   nothing. Invoices (14 buttons and a notice), Visa Travel Tracking,
   General Ledger at 412x915, Service Catalogue, Booking CRM at 360x640.
2. **A list inside a page that scrolls.** Flutter gives the drag to the
   inner list and keeps it there. At the end of the list the finger moves
   and nothing does (Android), or the list bounces (iPhone), and the page
   never moves.
3. **Rows built for a desktop width.** Four or five icons beside a name
   left the name a few letters wide (Customers, Agents, Vendors, Chart of
   Accounts), drew icons over the department (User Management), drew the
   amount over the type (Vouchers), and showed two sets of the same
   buttons (Service Rate Management).
4. **Dialogs that do not scroll.** With the keyboard up a phone has about
   350px for a dialog. 49 form dialogs had a fixed column, so the buttons
   were drawn over the fields. The invoice editor gave the form a fixed
   56% of the screen and pushed the totals under Save.
5. **A phone on its side.** 390px of height: the same pinned headers, and
   a menu whose logo, buttons and account card left the list a strip.

## What was changed

| Change | Where |
|---|---|
| `TablePageColumn`: a desktop keeps the plain Column; under 600px wide or 520px tall the header and the list are one scroller (the header leaves first, then the rows; back the same way). A table is laid out whole, so the page has one scroller. | `lib/features/admin/widgets/admin_responsive.dart`, used by 29 pages: Invoices, Booking CRM, Quotations list, quotation bookings and masters, Statements, General Ledger, Vouchers, Bank & Cash, Customers/Agents/Vendors, Chart of Accounts, Posting Center, Unposted Entries, Service Costing, Tax & Charges, Document Branding, Group Tickets, Service Catalogue, CRM Insights, Visa Travel Tracking, Hotel desk, Packages, Services, Visas, Marketing, Sheets, WhatsApp Templates, System Logs |
| `ChainedScrollBehavior`: an inner list hands what it cannot scroll to the page around it, in the same drag; a flick carries on. Applies to every screen and dialog. | `lib/core/scroll/chained_scroll.dart`, `lib/main.dart` |
| `RowActions`: icons on a desktop, one menu with the actions named on a phone. | `widgets/admin_ui.dart`; User Management, Chart of Accounts, Customers/Agents/Vendors |
| Section toolbar: past five buttons, the main action keeps its own line and the rest slide sideways on one. | `widgets/admin_ui.dart` |
| Voucher card stacked on a phone; User Management row shows name, email, then pills; Service Rate cards show one set of actions; WhatsApp template header fits. | `admin_finance.dart`, `admin_staff.dart`, `service_rate_management.dart`, `admin_whatsapp_templates.dart` |
| General Ledger: a phone always gets the one-scroller layout. | `general_ledger.dart` |
| 49 form dialogs scroll above their pinned buttons; the invoice editor's form shrinks instead of pushing the totals under Save. | 49 `AlertDialog` contents (tool: `/root/tools/dialog_scroll.py`), `admin_invoices.dart` |
| Menu: under 520px of height the whole sidebar is one list. | `widgets/admin_sidebar.dart` |
| Service Catalogue: the search and chips join the page header. | `service_catalogue.dart` |

Not changed, on purpose: `web/index.html`. Flutter web does not read the
safe-area insets, so `viewport-fit=cover` would put the top bar under the
notch. Without it iOS keeps the app inside the safe area, which is correct.

## Evidence

Before and after are the same build, same data, same gestures: the
"before" build passes `--dart-define=MOBILE_BEFORE=true`, which switches
the layout changes off (`lib/core/debug/mobile_before.dart`; off in the
shipped bundle). The dialog pictures use an earlier build instead.

Images are in `docs/mobile-audit/` and on the preview at
`/shots/mobile/<file>`:

- `01-general-ledger-412x915.jpg`
- `02-visa-tracking-360x640.jpg`
- `03-invoices-390x844.jpg`
- `04-service-catalogue-360x640.jpg`
- `05-vouchers-390x844.jpg`
- `06-user-management-412x915.jpg`
- `07-customers-chart-390x844.jpg`
- `08-booking-crm-360x640.jpg`
- `09-service-rates-group-tickets.jpg`
- `10-keyboard-dialogs.jpg`
- `11-landscape-844x390.jpg`

### Measured

Twelve key sections, three touch drags each:

| Window | Did not move, before | Did not move, after |
|---|---|---|
| Android 360x640 | Invoices, Visa Travel Tracking, Service Catalogue, Vouchers, Group Tickets | none |
| Android 412x915 | Invoices, Visa Travel Tracking, General Ledger, Vouchers, Group Tickets (and three that simply fit) | Booking CRM only (its one row fits) |
| iPhone 390x844 | Invoices, Visa Travel Tracking, Vouchers, Group Tickets (and three that fit) | Booking CRM only (fits) |

Share of the screen pinned and unable to scroll, before to after: Booking
CRM at 360x640 60% to 11%; Service Catalogue at 412x915 62% to 7%.

All sections, after: 360x640 33 of 35 scroll (Bank Reconciliation fits;
Email & AI Setup was not reached by the script), 412x915 and 390x844 33
of 37 (the four that do not move are empty or one-row screens that fit),
375x553 28 of 29.

### Sections audited

Dashboard, Quotations, Website Leads, Service Catalogue, CRM Insights,
Invoices & Receipts, Group Tickets, Booking CRM, Transport dispatch, Hotel
check-ins, Finance Dashboard, Chart of Accounts, General Ledger, Journal
Entry, Bank Reconciliation, Customers, Travel Agents, Vendors, Statements,
Posting Center, Vouchers, Bank & Cash, Service Costing, Reports &
Statements, Tax & Charges, Document Branding, Reports, Visa Travel
Tracking, Documents, Service Rate Management, Google Sheets, User
Management, WhatsApp Templates, System Logs.

Forms opened and tested with the keyboard height: New quotation, New Lead,
Add service, New Invoice, New Group Ticket, Add booking, New Account, New
Customer, New Agent, New Vendor, Add rate, Create User, Receive money,
Manage drivers, Upload document.

## Tests

- New: `test/chained_scroll_test.dart` (Android and iOS physics, and the
  defect reproduced without the fix), `test/phone_page_test.dart` (320x568,
  360x640, 390x844, 844x390, desktop unchanged, row actions).
- Updated: `test/lists_phone_test.dart` (Booking CRM is one page scroller),
  `test/ops_source_guards_test.dart` (`app_table.dart` re-frozen for the
  tick boxes added for Service Rate Management).
- Whole suite: 3404 pass, 19 fail. All 19 are golden-image comparisons
  (desktop pictures of the sidebar, top bar, quotation list, vouchers,
  booking list, promo page). Some baselines are missing from the
  repository; others no longer match because shared widgets changed or
  fonts render differently here. They were not re-approved, so each one
  still needs a look before it is re-baselined.

## Not covered, or still open

- Real devices, real Safari and a really installed app (see the top).
- Not reached by the script: Twilio / WhatsApp Setup, Email & AI Setup,
  Settings; and in landscape only Invoices, Booking CRM, General Ledger and
  Vouchers. Department desks other than the CEO's (Hotel, Transport, Visa,
  Ticketing) share the same widgets but were not walked one by one.
- Inner screens beyond the first form (booking detail, quotation builder
  steps, statement dialogs, costing dialogs) were not each photographed.
  They get the chaining and the scrolling dialogs, which are global.
- Long data: tables are paged, so a long list costs one page of rows. No
  screen was tested with thousands of records on a phone.
- Tablets (600 to 1024px) keep the desktop layout. Nothing was found
  broken at 820x1180, but it was not redesigned.
- Load time and the service worker were not changed or measured.
