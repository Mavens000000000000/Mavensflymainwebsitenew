# D1. Navigation and flows of the redesigned console (draft)

Phase 0d, plan only. Written 3 December 2026 from the Phase 0 audit ([AUDIT.md](../AUDIT.md) and [audit/](../audit/)) and a read-only look at the shell code. **Nothing in the console has been changed.** Every recommendation names the screens (for example G01-S17) and the problems (for example G01-P8) it deals with; owner questions are linked by their BF number in [BF-business-flags.md](../audit/BF-business-flags.md). New questions that have no BF number yet are numbered **N1 to N12** and collected in section 5.3.

**Contents.** 0 The plan on one page · 1 Today's navigation and what confuses staff · 2 The proposed navigation · 3 Phone width (about 390 px) · 4 The four flows, before and after, with every dead end closed · 5 What must stay exactly, and the owner decisions this depends on · 6 Suggested build order for the navigation · 7 What each design skill changed in this draft · Appendix A: today's 37 sections and their gates

---

## 0. The plan on one page

**Today.** The console is one long navy list of up to 37 sections under three shouted headings (OPERATIONS, ACCOUNTING, MANAGE). The whole console has one web address, so a refresh drops you on Dashboard, nothing can be bookmarked or sent to a colleague, and the browser's Back button leaves the console. Each section opens blank and knows nothing about the customer you were just looking at, so the sales flow is five islands joined by the agent's memory (FA counts at least 43 clicks and 16 separate surfaces for one Umrah package from lead to paid). On a phone the page title in the top bar is about 5 pixels wide.

**Proposed.**
1. **The same sections, the same permissions, in five groups named in business words:** Sales, Operations, Website, Accounts, Setup. Each group folds. No section is added or removed, and no permission gate changes. Labels are proposals for the owner (N1).
2. **One page shape everywhere:** a top bar that says where you are; a page header with the page name and **one** main button in the same top-right place (bottom of the screen on a phone); then filters, the list, and the record.
3. **Every section and record gets its own address** inside `/admin` (for example `/admin?s=bookings&id=<booking number>`). Refresh, Back, bookmarks and "send this link to a colleague" all work. No server change, and the public site's routes are not touched.
4. **Find, from anywhere** (Ctrl+K or the search icon): customers, phone numbers, quotation, booking, invoice and voucher numbers, PNRs and section names, plus your pinned and recent records.
5. **Records link to each other.** A quotation shows its booking and voucher; a booking shows its quotation and invoice; an invoice shows its receipt. Where a link exists in the data it is one click; where it would need a new stored field, the owner decides first.
6. **Each flow becomes a guided path** where the next step is the main button: enquiry › quotation › send › customer accepted › voucher › invoice › payment, and the same for supplier requests, accounts work and staff set-up.
7. **On a phone:** the same menu as a drawer, lists as cards, every form and record as a full-screen sheet, and the main button within thumb reach. No bottom tab bar (section 3 says why).
8. **Every one of the 38 dead ends the audit found has a way out** (section 4.6): 30 by the navigation alone, 8 once the owner answers the business rule behind them.

**What it does not do.** It changes no numbering format, no price or money rule, no voucher rule, no error code, no gateway action or payload, no PDF and no language gate. It changes screens only.

---

## 1. Today's navigation and what confuses staff

### 1.1 What staff see

**In plain words.** After signing in, everyone lands on Dashboard. The navy rail on the left lists every section the person may open, in a fixed order, under three headings. An accountant sees 16 look-alike rows under ACCOUNTING; the owner sees all 37. Below 980 px wide the rail becomes a drawer opened from a menu icon. The top bar shows two arrow buttons, the group word, the section name, the date, the bell, the dark-mode switch, a "View website" icon and the account chip.

| Group (today) | Sections, in order | Who sees them by default |
|---|---|---|
| OPERATIONS (13) | Dashboard, Quotations, Leads & CRM, CRM Insights, Booking CRM, Marketing Pages, Google Sheets, Invoices & Receipts, Packages & Services, Group Tickets, Services & Rates, Visas, Procurement Desk | Dashboard and Quotations: everyone. The rest by permission or department (Appendix A) |
| ACCOUNTING (16) | Finance Dashboard, Chart of Accounts, Journal Entry, Bank Reconciliation, Customers, Vendors, Statements, Posting Center, Vouchers, Bank & Cash, File Costing, Service Costing, Reports & Statements, Tax & Charges, Document Branding, Finance Users | Department Accounts with `accounts.view`, and the owner. All 16 share one gate |
| MANAGE (8) | Website Content, User Management, WhatsApp Templates, Vendor WA Templates, Twilio / WhatsApp Setup, Email & AI Setup, System Logs, Settings | Five are for the two owner accounts only; the others by permission |

The full table with each gate is in Appendix A (copied from G01-S13, `admin_dashboard.dart:115-251` and `:479`). An HR login by default sees three rows: Dashboard, Quotations, User Management.

### 1.2 How it works underneath

**In plain words.** The console remembers which section is open as a single number in memory, not in the web address. Opening a section builds it from nothing and hands it nothing. The two arrow buttons in the top bar keep their own history, which is lost on refresh.

<details><summary>Technical</summary>

- `/admin` is one `GoRoute` (`lib/core/routing/app_router.dart:84`), loaded as a deferred library (`admin.loadLibrary`, KP-164) with its own theme and error boundary. `main.dart:46` uses the path URL strategy.
- The open section is `int _index` (`admin_dashboard.dart:297`); the frame renders `Expanded(child: visible[index].builder())` (`:569`), a fresh build on every switch (G01-P7). `_go`, `_goBack`, `_goForward` and the `_back` / `_forward` lists (`:267-295`) are the only navigation.
- `visible` is `allSections.where((s) => s.allowed(me))` (`:484-486`): the rail only ever receives the filtered list (KP-155).
- `widgets/admin_nav_config.dart` holds a second, drifted copy of the list (`kAdminNavItems`) read only by the golden test (KP-168).
- Records open as dialogs (`showBookingDetail(context, number)`, `booking_detail.dart:33`; lead, invoice, request dialogs) or as pushed full-screen routes (the quotation builder, `admin_quotation_list.dart:260-261`). None has an address.
- The server hands the app only the exact path `/admin` (`docker/nginx.conf:168-171`, map `$mf_spa_fallback`, guarded by `check_spa_fallback.mjs`, KP-167). `/admin/vouchers` is a server 404 today; `/admin?s=vouchers` reaches the app, because the map matches `$uri`, which excludes the query string.

</details>

### 1.3 What confuses staff

| What a staff member experiences | Problems | Screens |
|---|---|---|
| Refresh, a crash or reopening the tab drops them on Dashboard; nothing can be bookmarked or sent; browser Back leaves the console; the tab title never changes | G01-P6 | G01-S12 |
| Switching section throws away filters, scroll position, an open record or a half-typed form, with no warning | G01-P7, G04-P61, G08-P23 | G01-S12, G04-S1, G08-S1 |
| Two sets of Back and Forward (the browser's and the console's) that do different things | G01-P33 | G01-S17 |
| On a phone the page name is about 5 px wide; on tablets and small laptops it gets at most about 120 px | G01-P8, G01-P39 | G01-S17 |
| 37 rows, no search, no folding, no favourites, no recent list (a rail search existed until 30 Oct 2026) | G01-P11 | G01-S13 |
| System words for section names ("Booking CRM", "Procurement Desk", "Posting Center", "Twilio / WhatsApp Setup", "System Logs") and headings in capitals | G01-P12 | G01-S13 |
| Near-twin names: Statements / Reports & Statements; Packages & Services / Services & Rates; File Costing / Service Costing; WhatsApp Templates / Vendor WA Templates; User Management / Finance Users; Customers beside Leads & CRM | G01-P13 | G01-S13 |
| Shared icons (Invoices & Receipts and System Logs; Vendors and View website) | G01-P14 | G01-S14 |
| The narrow rail is forgotten on every page load | G01-P15 | G01-S14 |
| The group word in the top bar is a hidden link that jumps somewhere the person did not ask for | G01-P32 | G01-S17 |
| The highlighted row can be scrolled out of sight; the phone drawer always opens at the top | G01-P43 | G01-S13, G01-S15 |
| "View website" replaces the console with the old storefront in the same tab | G01-P9 | G01-S17, G01-S18 |
| The account menu has only "View website" and "Sign out": no change password, no alert settings | G01-P30, G01-P25 | G01-S18, G01-S19 |
| Name and role shown twice, spelled two ways | G01-P31 | G01-S16, G01-S17 |
| Alerts: a frozen copy of the list; only booking alerts open anything; loading and failure look like "no alerts" | G01-P3, G01-P4, G01-P37 | G01-S19 |
| Sections shown to people who then get a lock (Tax & Charges and Document Branding for every Accounts user; Rates for every staff member) | G11-P8, G04-P48 | G11-S10, G04-S16 |
| Sections inside sections: Quotations has a tab bar, then a heading, then a second tab bar; the tabs are in capitals and "MASTERS" does not say "rates" | G04-P23, G03-P41 | G03-S1, G04-S7 |
| The same click does different things: a quotation row opens the full builder, a booking row only peeks | RS §3.4 (no problem number) | G04-S1, G08-S4 |
| Nothing on Dashboard can be clicked | G02-P8, G02-P9 | G02-S3, G02-S9 |
| One section cannot open another with the customer filled in: every hand-off is a pop-up over the current section or "go to the sidebar and search again" | FA summary, `admin_dashboard.dart:569` | G01-S12 |
| Dark mode swaps in a different set of button, field and dialog shapes | G01-P40 | G01-S17 |
| Text in the shell as small as 8 px | G01-P34 | G01-S16, G01-S17 |

**The underlying fault (design-everyday-things):** the console's model is "a list of 37 screens", while staff think in customers and trips ("this customer's Umrah: quoted, accepted, voucher out, half paid"). Every confusion above is the gap between those two models.

---

## 2. The proposed navigation

### 2.1 Rules the whole console follows

These are the navigation rules every screen plan must meet. Each comes from the RS principles (RS §16), checked against the skills listed in section 7.

1. **Where am I?** Every page answers the six orientation questions at a glance (the Trunk test): which product (navy rail and logo), which page (page title in the header and in the browser tab), the major sections (rail), my options (one main button, then the rest), where I am in the hierarchy (breadcrumb: list › record), and where search is (Find, always in the top bar).
2. **One main button per page, in one fixed place.** Top right of the page header on desktop and tablet; a sticky button at the bottom of the screen on a phone. Every other action is outlined, an icon with a tooltip, or under "More".
3. **Every section, tab, saved view and record has an address.** Refresh and Back return to it.
4. **Never lose someone's work.** Any form with unsaved changes asks before it is left, by any route: another section, Back, Sign out, View website, Reload now, closing a sheet.
5. **Show only what the person may use; explain the rest in business words.** Gates are unchanged; a hidden section stays hidden; a visible action the person may not use is greyed with the reason ("Only Accounts can post to the books"), never a permission key.
6. **One click from a record to its relatives** (lead, quotation, booking, voucher, invoice, payment), when the link exists in the data.
7. **The number on a tile is the number of rows it opens**, and the tile opens them.

### 2.2 The rail: five groups in business words

**In plain words.** The same sections, grouped by the work people do rather than by department of the company, named the way a travel agent would say them. Each group folds, and remembers whether it was folded. The group holding the open page is always open. Search sits at the top of the rail (it opens Find), followed by up to five pinned records.

Gates do not change: each row below keeps exactly today's gate from Appendix A. Labels are **proposals**; the owner approves the final words (N1). Renaming means updating the owner's two instruction documents in the same change, because `check_owner_docs.mjs` checks 63 navigation labels in them (GR item 9).

| Proposed group | Proposed label | Today's section | Gate (unchanged) | Problems resolved |
|---|---|---|---|---|
| (top, no heading) | Home | Dashboard | everyone | G02-P8, G02-P9 (tiles and rows open their lists, section 2.3) |
| **Sales** | Quotations | Quotations | everyone; stays directly after Home (owner order of 30 Oct 2026, KP-155) | G03-P41, G04-P23 (sub-pages renamed, section 2.5) |
| | Enquiries | Leads & CRM | `crm.view` | G01-P12, G01-P13 |
| | Invoices and receipts | Invoices & Receipts | `invoices.view` | G01-P14 (own icon) |
| | Sales reports | CRM Insights | `crm.insights` | G01-P12 |
| **Operations** | Bookings | Booking CRM | `bookings.view` | G01-P12, F12 ("booking" means one thing in the rail) |
| | Supplier requests | Procurement Desk | `procurement.view` | G01-P12 (and the hotel icon replaced) |
| **Website** | Packages | Packages & Services | `packages.view` | G01-P13 |
| | Group fares | Group Tickets | `groupTickets.view` | |
| | Price list | Services & Rates | department Visa, Hotels, Ticketing, Transport, or owner | G01-P13 |
| | Visas | Visas | department Visa, or owner | |
| | Website content | Website Content | `content.edit` | |
| | Campaign pages | Marketing Pages | `marketing.view` | G01-P12 |
| **Accounts** (folds; four quiet sub-labels) | *Bill and collect:* Customer accounts | Customers | Accounts department with `accounts.view`, or owner | G01-P13 (no longer beside "Enquiries") |
| | Customer statements | Statements | same | G01-P13 |
| | *Pay and record:* Record a transaction | Posting Center | same | G01-P12 |
| | Accounting entries | Vouchers | same | F12 ("voucher" keeps its travel meaning, section 2.8) |
| | Journal entry | Journal Entry | same | |
| | Bank and cash | Bank & Cash | same | |
| | Supplier accounts | Vendors | same | G01-P14 (own icon), FC D12 (no clash with the suppliers tab) |
| | *Close the month:* Money overview | Finance Dashboard | same | |
| | Match bank statement | Bank Reconciliation | same | |
| | Reports | Reports & Statements | same | G01-P13 |
| | Booking file profit | File Costing | same | G01-P13 |
| | Package costs | Service Costing | same | G01-P13 |
| **Setup** (folded by default) | Staff and access | User Management | owner or `users.view` | G01-P13 |
| | Finance permissions | Finance Users | Accounts gate (as today) | G01-P13 |
| | Chart of accounts | Chart of Accounts | Accounts gate (as today) | |
| | Tax and charges | Tax & Charges | Accounts gate (as today); inside, owner only (BF-54) | G11-P8 |
| | Document wording | Document Branding | Accounts gate (as today); inside, owner only (BF-54) | G11-P8 |
| | Lead sheets | Google Sheets | `sheets.view` | |
| | Staff WhatsApp messages | WhatsApp Templates | owner only | G01-P13 |
| | Supplier WhatsApp messages | Vendor WA Templates | `procurement.manage` | G01-P12, G01-P13 |
| | WhatsApp connection | Twilio / WhatsApp Setup | owner only | G01-P12 |
| | Email and AI connection | Email & AI Setup | owner only | G01-P12 |
| | Activity log | System Logs | owner only | G01-P12, G01-P14 |
| | Settings | Settings | owner only | |

**What each person sees, by default.** An accountant: Home, Quotations, Enquiries, Invoices and receipts, the Accounts group (12 rows in four folding sub-labels) and the four accounts rows in Setup. A sales agent: Home, Quotations, Enquiries, Invoices and receipts, Bookings, and some of the Website group (Appendix A). An HR login: Home, Quotations, Staff and access. Empty groups are skipped, as today (KP-156).

**Why Setup holds four accounts screens.** Chart of accounts, Tax and charges, Document wording and Finance permissions are set once and changed rarely; two of them open only for the owner (G11-P8). Moving them out of the daily list leaves the Accounts group as the four jobs FC found accountants think in (FC summary 1). Their gate does not change, so an accountant still finds them, folded under Setup.

**What the rail does not do** (RS §1.1): no personal reordering, so that "click the third item" works over the phone; no counts that the section cannot match (principle 7).

<details><summary>Technical</summary>

- The `_Section(Icons.<x>, '<Label>'` table in `admin_dashboard.dart` stays the single source, with the same predicates; add a `group` value per row and an optional sub-label. `check_owner_docs.mjs:122-136` parses that exact pattern and `group: '<NAME>'`; keep both shapes, or update the guard in the same commit (GR §2.4). The owner documents `docs/OWNER-TODO.md` and `docs/COWORK-OWNER-TASKS.md` are rewritten in the same commit.
- Pins to keep or re-point together, in one "re-point the pins" commit (GR item 9, KP-155, KP-156, KP-168): `test/console_states_test.dart:191-231` (seven strings in `admin_sidebar.dart`), `test/booking_lens_test.dart:248-251` (`AdminBookingCrmSection`, `_perm('bookings.view')`), `test/notify_events_test.dart:175-241`, `tool/rules/b2cspeed.test.mjs:261-267` (no "Agents" ledger entry, comment kept), `test/admin_redesign_golden_test.dart` (constructors and `kAdminNavItems`). Delete the drifted `kAdminNavItems` copy or make it the source, in that commit.
- Folded state per group and the collapsed rail are kept in browser storage beside `mf.console.dark` (G01-P15), each read in try/catch.
- Scroll the active row into view on every section change and when the drawer opens (G01-P43).
- One distinct Material icon per destination (G01-P14). Rail contrast stays measured against the gradient's lightest stop (KP-166).

</details>

### 2.3 What each role lands on

**In plain words.** Everyone still lands on **Home** after signing in (it is the one section every person may open), and after that a refresh returns them to wherever they were. Home is no longer the same page for everyone: its first block is "Needs you today", built for the person's role, and every tile and row in it opens the matching list. The blocks use only figures the console already reads today; nothing new is counted.

| Role (by today's departments and gates) | "Needs you today" (first block on Home) | Main button on Home | Pinned by default (person can change) |
|---|---|---|---|
| **Sales** (Sales, Umrah, Tours, Visa, Ticketing, Group Tickets) | Follow-ups due, each row opening the enquiry (G02-S9, G02-P8; what "due" means is BF-110); "Continue where you left off" for an unfinished quotation draft (KP-001, G04-S3); quotations marked follow-up needed (KPI strip, KP-017; counts per BF-89) | New quotation | Quotations, Enquiries |
| **Operations** (Hotels, Transport, Ticketing with `procurement.view`; booking departments with `bookings.view`) | Bookings: departing today and tomorrow, overdue tasks, awaiting (the morning board tiles, G08-S2); supplier requests by next step (G02-S5, "Awaiting payment" kept as is, KP-171) | New request (procurement) or Add booking (bookings), whichever the person may use | Supplier requests, Bookings |
| **Accounts** (department Accounts with `accounts.view`) | Invoices not yet in the books (needs BF-22 a); accounting entries awaiting approval (the existing pending flag; FC D3); the existing Accounts Pulse tiles (G02-S6) | Record a transaction | Invoices and receipts, Accounting entries |
| **Admin and owner** (the two owner accounts; the System Admin role) | Everything above that the person may open, plus delivery failures from the Activity log, with its window stated ("of the newest 120", G02-P34) | none: Home is a reading page for the owner | Activity log, Staff and access |

**Rules.** Each block loads, empties and fails on its own, with a skeleton, never "Rs 0" while loading (G02-P1). A block the person cannot read is not shown at all (G02-P45, BF-54). Who sees company-wide money and colleagues' performance is BF-57; until it is answered, Home shows exactly the blocks it shows today.

<details><summary>Technical</summary>

- Same providers as `admin_dashboard_home.dart`; department pulses stay gated before they subscribe (KP-171). The Dashboard KPI strip's 5/4/3/2 columns by pane width (KP-171) becomes the KPI strip of the design system.
- "Not yet in the books" reads the existing `ledgerPending: true` stamp (`admin_providers.dart:1300-1303`), which today nothing reads; showing it is a read, but the "Post to ledger" action behind it is BF-22.
- Landing on Home is today's behaviour (`_index = 0`). Per-role landing on a different section was considered and rejected: it would make "where do I start" differ between colleagues, and the address already restores the last place.

</details>

### 2.4 The top bar

**In plain words.** The top bar says where you are and holds the four things that belong to the whole console: the page name, Find, alerts and your account. Everything page-specific moves into the page header below it.

**Desktop and tablet (600 px and wider), left to right:** breadcrumb and page title (the title always gets its width first) · Find box with "Ctrl+K" hint · bell with unread count (capped at "99+", G01-P24) · account chip (initials; name and role at 1200 px and wider).

**Removed from the top bar:** the console's own Back and Forward arrows (the browser's work once pages have addresses, G01-P33); the group word (G01-P32); the date pill (moves to Home's greeting); the dark-mode switch and "View website" (into the account menu, G01-P9).

**Breadcrumb:** list › record, never the group. Examples: "Bookings › MF-BKG-… <customer name>", "Quotations › New quotation". On a list page the breadcrumb is just the page title. The "›" is U+203A, as `check_glyphs` requires (KP-165).

**Account menu** (one home for personal things, G01-P30, G01-P25, G01-P31): name, email, department and role spelled one way · My notifications · Change password · Dark mode (only if the owner keeps it, see DS decisions; G01-P40) · View the live website (opens mavensflytravel.com in a new tab, G01-P9) · Sign out (asks first only if something is unsaved, G01-P29).

**System banner** (G01-S21): one slot above the top bar for console-wide messages; on a phone one short line and "Details" (G01-P42). Its timing rules stay (KP-163, BF-108).

### 2.5 The same page anatomy everywhere

**In plain words.** Every page is built from the same five layers, always in the same order and the same places, so that once a person has learned one page they have learned them all. A page uses only the layers it needs.

```
+---------------------------------------------------------------------------+
| TOP BAR   Bookings › MF-BKG-… <customer>             [Find  Ctrl+K] (bell) (AK) |
+---------------------------------------------------------------------------+
| PAGE HEADER   Title                                   [More v] [ MAIN BUTTON ] |
|               one line: what this page is for / whose records you see      |
| SUB-PAGES     Quotations | Bookings and vouchers | Rates       (if any)    |
| KPI STRIP     [tile: count = rows it opens] [tile] [tile] [tile]          |
| FILTER BAR    [Search........] [Status: Sent x] [Dept: Umrah x] Clear filters |
+---------------------------------------------------------------------------+
| LIST (table on desktop, cards on phone)            | PEEK (1200 px +)       |
|  row  row  row ...                                  |  key facts, main action, |
|  "Showing the newest 300 · Load older"              |  Open                  |
+---------------------------------------------------------------------------+
```

1. **Page header.** Page title (24 px, the console scale in the design-system draft), one line saying what the page is for or whose records are shown ("Showing your quotations" / "Showing all staff's quotations", RS §11), the **main button** top right, and a "More" menu for import, export, settings and guides (G05-P7, G11-P9, G12-P12). A read-only page has no main button rather than an invented one.
2. **Sub-pages** (only where a section has areas): one row of tabs in sentence case, which scrolls sideways on a phone, each with its own address. Quotations: Quotations / Bookings and vouchers / Rates (G03-P41, G04-P23; Rates hidden from people who cannot use it, G04-P48). Supplier requests: Requests / Suppliers / Delivery / Hotels (G05-P58). Bookings: List / Calendar. Settings: Branding / Payment details / Currency / Notifications / Website tracking (G14 direction). No second tab bar inside a tab: Bookings and vouchers becomes one list with a "Vouchers issued" filter, not two tabs (G04-P23).
3. **KPI strip** (KP-017, kept on every list that has one today): tiles are saved views; tapping one filters the list and shows as selected; the count equals the rows it opens (RS principle 3; BF-89 for the quotation counts). Where a total covers a partial window it says so (BF-79).
4. **Filter bar:** one search box per page (G11-P9), filter chips that show their value, and "Clear filters". A list emptied by filters says "No quotations match these filters" with "Clear filters", never "No quotations yet" (G04-P13, G13-P12).
5. **List and record.** The list uses AppTable everywhere (search, sort, columns, export of what is on screen, 50 per page, per-session memory, KP-025). **A row click always does the same thing:** at 1200 px and wider it opens the peek beside the list (key facts, the record's main action, "Open"); narrower, it opens the record page. Rows that today open the builder directly (G04-S1) get the same peek (RS §3.4). Per-row actions keep their one-click rule (KP-018, section 3.3).

**The record page** (replaces the large pop-ups: lead G12-S12, booking G08-S6 at 760 px, invoice G11-S4, request G05-S16, statement G11-S22):

```
| ‹ Bookings                                                                  |
| MF-BKG-… · <customer name>         [Confirmed]      [More v] [ MAIN BUTTON ] |
| Related:  Enquiry · Quotation MFLY-… · Voucher MFLY-VCH-… · Invoice MF-INV-… |
+-------------------------------+------------------------------+-------------+
| Overview (customer, money,    | The work (services, tasks,   | Activity    |
| alerts)                       | documents)                   | (timeline)  |
```

- **Header:** number exactly as issued, customer name, status as a word, the validity indicator where one exists (KP-003), **one main button that changes with the stage** (section 4 gives it for every record), and "More" for the rest. Destructive actions ("Cancel booking", "Delete") live at the bottom of "More", in red, separated, never beside Close (G08-P31, RS §3.1).
- **Related strip:** the record's relatives as links (section 2.8).
- **Body:** desktop has three columns (overview, the work, activity); a phone has one column of folding sections in the same order, activity near the top (RS §3.2, §3.3).
- **Leaving:** Back returns to the list exactly as it was (filters, scroll, page), because the list's state is in its address and its table memory.

**Forms:** creating or editing a record opens a side sheet on desktop (a full-screen sheet on a phone) with the title, the fields, and a sticky footer holding Cancel and the one save button; the result is shown inside the sheet, never behind it (G06-P5, G10-P12). Three or fewer fields, or a yes/no confirmation, stay a small dialog (ux-designer decision tree). The quotation builder keeps its own full page (KP-001, KP-002, KP-003), with an address.

**Section by section, the one main button** (the screen plan restyles each; this fixes the place and the word):

| Page | Main button | Problems resolved |
|---|---|---|
| Home | by role (section 2.3) | G02-P8, G02-P9 |
| Quotations | New quotation | G04-P17 (rows lose their filled "Open / Edit"; the label stays, KP-018) |
| Quotations › Bookings and vouchers | Issue voucher (with confirmation, G04-P30) | G04-P23 |
| Enquiries | New enquiry | G12-P12 |
| Invoices and receipts | New invoice | G11-P9 |
| Sales reports | none (Export under More) | G02-P24 |
| Bookings | Add booking | G08-P16 (greyed with a reason instead of a permission key) |
| Supplier requests | New request | G05-P7 ("Sync all vendor sheets" demoted to More, G05-P8) |
| Supplier requests › Suppliers | Add supplier | |
| Packages / Group fares / Visas / Campaign pages | New package / New group fare / New visa / New campaign | G13 direction, G12 direction |
| Price list | Add (for the level being viewed) | G13-S11 |
| Website content | Add (for the list being viewed) | G13 direction |
| Customer accounts / Supplier accounts | New customer / New supplier | |
| Customer statements | Download statement | |
| Record a transaction | none (each tile opens its form) | |
| Accounting entries | New entry | G10-P17 |
| Journal entry | Post journal | |
| Bank and cash | Transfer | G10-P19 |
| Match bank statement | Finish matching (needs N9) | G11-P3 |
| Money overview / Reports / Package costs / Activity log | none | |
| Booking file profit | New file | |
| Staff and access | Add staff member | |
| Finance permissions | Add finance user | |
| Settings pages, Tax and charges, Document wording, Staff WhatsApp messages | Save (sticky, appears with "N unsaved changes") | G14-P20, G07-P64 |
| Supplier WhatsApp messages | Add template | G07-P49 |
| Lead sheets | Connect a sheet | G14-P41 |
| WhatsApp connection / Email and AI connection | Save (one per card) and "Send test" beside it | G07-P72 |

### 2.6 Find (Ctrl+K) and pinned or recent records

**In plain words.** A customer calls with a phone number or a PNR. Today the agent must guess which section holds the record. Find is one box, always in the top bar (a full-screen search page on a phone), that also opens with Ctrl+K or "/". It finds records the person is already allowed to see, and section names. When the box is empty it shows the person's pinned and recent records.

**What it searches, and how:**

| Typed | Result | Where it looks |
|---|---|---|
| A section name or old name ("costing", "vendors", "logs") | the section | the visible section list (so it never reveals a gated section) |
| A number in an issued format (MFLY-…, MF-BKG-…, MF-INV-…, RCP…, MF-VCH-…, JV…, request numbers) | "Open <number>" | the same lists the person can open, then the record page, which checks access itself |
| A name, phone number or PNR | up to five results per kind (Enquiries, Quotations, Bookings, Invoices), each labelled with its kind and status | the lists already loaded for that person, inside the same windows those lists use (the newest 250 leads, the newest 300 bookings, and so on), and it says so: "Searched the newest 300 bookings" (BF-79) |

**What it is not:** not a "run any command" palette (RS §1.4: commands suit engineers; every action already has a button), and not a new server search: it adds no gateway action and no new database query.

**Pinned and recent:** the last five records opened and up to five pins, per person and per browser. Stored: the record's kind, number and customer name only, never money or phone numbers (RS §1.5). Shown in Find when empty and as a short "Pinned" block at the top of the rail.

<details><summary>Technical</summary>

- Built from Flutter's own `Shortcuts`, `Actions` and overlay widgets inside the deferred admin library: no package, nothing added to `main.dart.js` (bundle 1,007,011 of 1,050,000 bytes, BL; "trim, never raise").
- Sources per kind follow the person's gates: leads only with `crm.view`, bookings only with `bookings.view`, and so on; quotations with the list's own role scope (KP-022, BF-58). The Booking CRM's hidden deep-search column (PNRs, supplier references, `admin_booking_crm.dart:646-672`) is reused, not rebuilt.
- A provider that is not yet subscribed is not opened just for Find on every keystroke: Find searches what is loaded and offers "Search in Bookings" to open the section with the text in its search box. Whether Find may warm the other lists in the background is a cost question to measure in the build spike.
- Write "Ctrl+K" in plain text, never "⌘" (check_glyphs).
- Pins and recent items in browser storage, every read in try/catch (as `admin_quotation_list.dart:122-124` does).

</details>

### 2.7 Addresses (deep links) for every section, tab, view and record

**In plain words.** Every page and record gets its own address. A link pasted in the staff WhatsApp group opens the same booking for a colleague (if they are allowed to see it). Refresh keeps you where you were. The browser's Back and Forward work inside the console. The browser tab shows the page name. This works with today's server: the address stays `/admin`, with the page after a "?".

**The scheme:**

| Address | Opens |
|---|---|
| `/admin` | Home |
| `/admin?s=bookings` | Bookings list |
| `/admin?s=bookings&view=departing-today` | Bookings with the "Departing today" tile selected (how Home tiles open lists, G02-P9) |
| `/admin?s=bookings&id=<booking number>` | that booking's record page |
| `/admin?s=quotations&tab=bookings` | Quotations › Bookings and vouchers |
| `/admin?s=quotations&id=<quotation number>&step=review` | the builder at the review step (how "Create PDF" on a row lands on the right step, G04-P20) |
| `/admin?s=requests&id=<request number>` | that supplier request |
| `/admin?s=settings&tab=notifications` | Settings › Notifications |

**Rules.**
- **Section keys are fixed English words**, not the visible labels, so renaming a label never breaks a saved link.
- **Record numbers appear exactly as issued**, only made safe for an address. No format changes.
- **No customer data in the address:** no names, phone numbers, search text or amounts. Server logs record addresses; record numbers are business references and acceptable, a phone number is not.
- **Access is checked on arrival.** A section the person may not open, or a record they may not see, shows the same "You do not have access to this page. Ask the CEO office." with a "Go to Home" button, never the record (RS §1.6).
- **History:** opening a section or a record adds a Back step; changing a filter, a tile or the peek replaces the address without adding one, so Back does not walk through every filter.
- **Unsaved work:** leaving a page with unsaved changes by address change (Back, a link, Find) asks first (rule 4).

<details><summary>Technical</summary>

- **Recommended: query parameters on `/admin`, read inside the console** (RS §1.6 option B). `AdminDashboard` reads `GoRouterState.of(context).uri.queryParameters` and writes with `context.go('/admin?…')` / replace. The route table in `app_router.dart` is not edited, so the public routes, `check_routes_parity.mjs` (53 router paths) and `check_spa_fallback.mjs` are untouched; nginx already serves `/admin` with any query string because `$mf_spa_fallback` maps `$uri`.
- **Not recommended now:** `/admin/<section>` sub-paths. They need a server-configuration change (`docker/nginx.conf:168-171`) and new routes in the shared router; both are outside the UI layer and need the owner's approval (N2).
- **To verify in the first shell batch, before anything else is built on it:** (1) that `_page` keyed on `state.pageKey` keeps the same page (and the loaded deferred library) when only the query changes, so sections switch without a page transition or a reload; (2) that `_PixelPageViewObserver` (`app_router.dart:72-77`) does not fire a Meta Pixel "PageView" for console address changes; if it does, console navigation must use replacement or the observer must skip `/admin` (a router change, so N2 again); (3) that browser Back inside the console leaves the deferred library loaded.
- The tab title is set from the page title (G01-P6).
- The section's in-memory index (`_index`) becomes derived from the address; the `_back` and `_forward` lists and the top-bar arrows are removed (G01-P33). This changes `AdminTopBar`'s constructor, which the golden test pins (KP-168): re-point in the same commit.
- Keep sections alive? Keeping every visited section alive would keep its database subscriptions open. Plan: list state is restored from the address plus AppTable's existing per-session memory (KP-025); only a section with unsaved form input is kept alive until it is saved or discarded. Measure reads in the spike.

</details>

### 2.8 Cross-links between quotation, booking, voucher, invoice and payment

**In plain words.** Each record shows a "Related" strip under its title with its relatives. A relative that exists is a link. A relative that does not exist yet, where the console already has a way to create it, shows that next step as a button ("Raise invoice"). Two links need a stored field that is not written today; the owner decides those first.

**One meaning per word on screen** (FA F12): **Booking** means the operations record in Bookings; the quotation system's confirmed booking is shown as "Quotation booking MFLY-BKG-…". **Voucher** means the customer's travel voucher (MFLY-VCH-… and the per-service voucher in Bookings); the accounting register becomes **Accounting entries** and its "New Voucher" becomes "New entry" (the MF-VCH reference keeps its format). The stored labels and wire values do not change; only words on screen do (GR "wire values").

| From › to | Today | Proposed | What it needs |
|---|---|---|---|
| Enquiry › new quotation | none (FA F5) | "Create quotation" on the enquiry: the popup opens with name, WhatsApp, email and notes filled | UI only: prefill of the header the popup already builds |
| Quotation › its enquiry | none | not stored. After save, the result panel offers "Mark enquiry as Quoted" when the quotation was started from an enquiry in this session | storing a lead id on the quotation would change the `quotationSave` payload: out of scope (FA constraints) |
| Quotation › quotation booking | number shown as plain text after a status change (F8) | link to the booking's row in Bookings and vouchers | UI only |
| Quotation booking › quotation | yes ("Open quotation", G04-S8) | kept, as a Related link | who may open priced quotations: BF-58 |
| Quotation booking › voucher | "Issue voucher" (KP-057, the voucher picker) | kept; the issued voucher stays listed for the session and on the booking row (G04-P29) | UI only; repeat issue is BF-08 |
| Voucher › PDF | none (G04-P31) | honest "PDF not available yet" | BF-100 |
| Quotation booking › Bookings record | none (FA F2, G04-P40) | "Add to Bookings" opens Add booking prefilled from the quotation | prefill is UI only; writing the quotation number into the booking's existing `quotationNumber` field, so the two link both ways, is **N3** |
| Bookings record › invoice | "Raise invoice" opens a prefilled editor, never linked back (G08-P2, F9) | kept as the booking's main button when no invoice exists; the invoice number shown when linked | linking back is **BF-31** |
| Quotation or quotation booking › invoice | none (F10) | "Raise invoice" prefilled with customer and one line per quotation block with that block's total as already computed | UI only; no price is recalculated. Invoice money rules unchanged |
| Invoice › its booking or quotation | none | shown only if BF-31 (a) is chosen | BF-31 |
| Invoice › receipt and payment | "Mark paid › receipt", full balance only | "Record payment" as the invoice's main button | **BF-24**; until answered, "Mark paid › receipt" stays, labelled "Receive the full balance" |
| Invoice › the books | "SAVED, but NOT posted" for non-Accounts staff, and nothing lists it (F11) | "Not yet in the books" status and list; "Post to ledger" for Accounts | **BF-22** |
| Enquiry › Bookings record | yes ("Convert to booking", KP) | kept | lead marked Won on every save: BF-86 |
| Enquiry › invoice | yes ("Create invoice") | kept | |
| Supplier request › voucher | yes ("Issue voucher", idempotent) | kept as the main button once issued | |
| Supplier request › Bookings record | none (FB step 14) | "Add to Bookings" prefilled from the request | **N4** |
| Any record › customer's other records | none | "Other records for this customer" under the Related strip: the same phone number found by Find in the loaded lists | UI only; matches on phone number in loaded windows, says so |

### 2.9 Leaving without losing work

**In plain words.** The console never throws away typing without asking. One shared check asks "Leave without saving? Your changes to <record> will be lost." with "Keep editing" (default) and "Leave without saving", whenever a form with changes would be left: another section, the browser's Back, a link, Find, Sign out, View website, Reload now, Esc, or a tap outside a sheet.

Resolves G01-P7, G01-P29, G03-P4, G12-P6, G10-P58, G13-P49, G01-P28 (the alert-settings sheet), G01-P45. The quotation builder's autosave and restore stay exactly as they are (KP-001); the guard is in addition. Where a draft can be restored, the guard says so ("Your draft is kept; you can continue later") instead of warning; whether drafts also cover edits of saved quotations is BF-68.

### 2.10 Alerts as navigation

**In plain words.** The bell opens a panel on the right (full screen on a phone) that updates live. Every alert about a record has "Open", which goes to that record's address and marks the alert read. Loading, failure and "no alerts" look different.

Resolves G01-P3 (live list), G01-P4 (every alert with a record opens it: lead, booking, invoice, payment, supplier request), G01-P5, G01-P26 (day headings, time on the right, "Show older"), G01-P36, G01-P37, G01-P41. "My notifications" opens from the panel and from the account menu with one name (G01-P25). Kept (KP-162): the unread count, the Unread and group filters, "Mark all read", the loud pill only on unread urgent or high alerts, booking alerts opening the booking. `test/notify_events_test.dart:175-241` pins source strings in `admin_dashboard.dart`; moving the panel to its own file updates that test on purpose, in the shell batch.

### 2.11 What people may not do

**In plain words.** A section a person can never open stays out of their rail, as today. Inside a page, a button they may not use is greyed with one line saying why and whom to ask, instead of failing after the click. Permission keys such as "bookings.update" never appear (G08-P16, G12-P9).

Which buttons to hide or grey depends on **BF-54**; which sections a permission tick can open depends on **BF-53**; which finance ticks really work depends on **BF-55**. Until answered, the console keeps today's visibility and only rewrites the words of the messages.

---

## 3. Phone width (about 390 px)

**In plain words.** Agents answer WhatsApp enquiries on their phones, so 390 px is a working width, not an overflow case (RS §12). On a phone the console keeps the same menu, the same pages and the same main buttons; only their arrangement changes. Nothing scrolls sideways except inside a data table that the person chose to open wide.

**Widths.** One set of breakpoints for the whole console (replacing about 11 values today, RS §12): under 600 px phone; 600 to 839 tablet; 840 to 1199 desktop; 1200 and wider desktop with the peek beside lists. The rail follows the same widths: under 840 px the menu icon opens the full rail as a drawer; from 840 to 1199 px a 72 px icon rail stays inline and the menu icon still opens the full drawer; from 1200 px the full rail is inline and can be collapsed. Today the switch is at 980 px. The drawer test pins "the menu icon opens the drawer at 960 px" (KP-157), which this keeps.

### 3.1 Navigation on a phone

- **Top bar** (G01-P8): menu icon · page title (or "‹ Bookings" back link on a record page, with the record title as the page title) · Find icon · bell. Nothing else. The title gets all the remaining width.
- **Drawer** (G01-S15): the same rail as desktop (groups, folding, pinned block, search at the top), the active row scrolled into view (G01-P43), and at its foot the person's name with the account items: My notifications, Change password, View the live website, Sign out. The drawer's opening test stays as it is (KP-157, `test/admin_menu_drawer_test.dart`).
- **No bottom tab bar.** G01 suggested one; RS §12 advises against it, and this draft agrees: a bottom bar holds three to five places, while roles need between 3 and 37, so it would either hide most of the console or differ between colleagues. Find and the pinned block give the same one-tap reach.

### 3.2 Lists as cards

Under 600 px every AppTable list renders as cards, from the same data (RS §12). Each card has three lines and at most two visible actions:

```
+--------------------------------------------+
| <customer name>                  [Sent]    |
| <quotation number> · <date>               |
| Rs <total>                 (WhatsApp) (More)|
+--------------------------------------------+
```

- Tap the card: the record page (the quotation builder for a quotation, as today's "Open / Edit").
- The KPI strip becomes one row of tiles that scrolls sideways (G12-P12, G08-P26); the filter bar becomes a search box plus a "Filters" button that opens a full-screen sheet ending in "Show N results".
- Page header and filters scroll away with the list, so the list always has the screen (G05-P9, G12-P12, G08-P26, G04-P1, G04-P2).
- "Showing the newest 300 · Load older" stays visible under the last card (G08-P9, G09-P39).

**Per-row actions on a phone (KP-018).** Desktop keeps every row action one click away: Open / Edit (the row), Download PDF, Print PDF, WhatsApp and Duplicate as icons with tooltips, the rest under "More" (G04-S5, G04-S6). On a phone card the tap opens, WhatsApp and Download sit on the card, and Print and Duplicate move into the card's "More" sheet, two taps away. The owner confirms this reading of the keep rule (**N5**). The labels pinned by tests ("Open / Edit", "Download PDF", "Print PDF") do not change.

### 3.3 Actions and the main button

- The page's main button becomes a full-width button fixed at the bottom of the screen, above the system's gesture area, within thumb reach. It is the same button with the same word as on desktop.
- "More" opens a bottom sheet with one action per row, 48 px tall, destructive actions last and in red.
- Every tap target is at least 44 px (G01-P24's badge, G07-P52's 16 px icons, G14-P41's six unlabelled icons).

### 3.4 Dialogs as full-screen sheets

- Every create or edit form, every record page, the peek, the filter sheet, Find, the alerts panel, "My notifications" and the owner's notification rules open full screen on a phone, with a title bar holding "Close" (or "‹ Back" inside a sequence) and a sticky footer with the save button (G01-P41, G01-P44, G03-P27, G06-P6, G08-P31, G11-P34, G12-P13, G12-P14, G13-P29).
- Small confirmations (one sentence, two buttons) stay as small centred dialogs; their buttons stack when the words do not fit (`check_dialog_actions`: no Spacer or Expanded in the actions list).
- The quotation popup (KP-002) keeps its two pages and becomes a full-screen sheet with "‹ Back" between them (G03-P27, F23: closing on page 2 asks first).
- The request record replaces the request dialog whose footer cannot fit (G06-P6): on a phone its stage actions are the sticky main button plus a "More" sheet; the seven "Move to:" chips become a "Change status" sheet (BF-83 decides which moves are allowed).

<details><summary>Technical</summary>

- `dialogWidth` keeps its viewport clamp (KP-169); under 600 px the shared sheet component returns a full-screen route instead.
- Toolbars and footers use `Wrap` or `Expanded`, never a `Spacer` beside two intrinsic-width controls (`check_toolbars`, KP-165); `check_toolbars` cannot see custom components, so every batch is also checked by eye at 390 px (GR §1).
- The screenshot rig of GR §4.6 captures every page at 1440 and 390 px before and after each batch (AUDIT §3: no 390 px screenshot exists today).

</details>

---

## 4. The four flows, before and after

Each flow is written as the staff member lives it. "Before" cites the audit; "After" says what changes on screen, which address each step lives at, and which owner answer it waits for. Where a step depends on an unanswered BF, the "After" column says what the console does **until** the answer, which is always today's behaviour with honest words.

### 4.1 Sales: enquiry › quotation › send › accepted › voucher › invoice › payment

**Before (FA, AUDIT §5.1).** Five islands joined by memory: at least 43 clicks before any service line is typed, 4 sidebar sections, 16 surfaces; the customer's name and phone typed up to 3 times, the price up to 3 times; payment state in 5 unconnected places.

| # | Step | Before | After | Waits for |
|---|---|---|---|---|
| 1 | An enquiry arrives | Lead pop-up (G12-S12) closes after every small change (FA F14); department, assignee, payment and document changes can fail silently (G12-P2, G12-P20); status closes before it saves (G12-P3); no call or WhatsApp link | **Enquiry record page** at `?s=enquiries&id=…`. Each field saves in place with its own "Saved" or reason (screen plan). Phone and WhatsApp are tap-to-call and tap-to-chat. **Main button: Create quotation** | BF-101 (how numbers become WhatsApp links); BF-118 |
| 2 | Start the quotation | No hand-off; 6 facts retyped (F5); popup breaks on a phone (G03-P27) | "Create quotation" opens the popup (KP-002) with name, WhatsApp, email and notes filled. Starting from Quotations › New quotation still works as today | none (UI prefill) |
| 3 | Build | Step 1 re-asks the popup (F18); hidden-step lines still count (G03-P12) | Builder at `?s=quotations&id=new`, with its step rail, validity indicator and autosave untouched (KP-001, KP-003); Esc and Back guarded (G03-P4, section 2.9) | BF-03, BF-68, BF-69 |
| 4 | Save | Result only at the bottom of the last step (G03-P2, F6); re-saving a saved quotation issues a new number (G03-P1) | **One result panel at the top of the builder** from any step: number as issued, PDF state, and the next step as the main button. On a saved quotation the Save button says plainly what it will do | **BF-01** (until answered: "Saving these changes gives the quotation a new number"), BF-99 |
| 5 | PDF | Preview, Print and Download are three names for one action (G04-P14, F24); language and theme chosen after the payments form (F16) | The panel shows the chosen theme and language with "Change", which goes to the step where they are chosen. **The pickers and the pre-print language gate are not moved or changed** (KP-008, KP-009) | BF-95, BF-96 |
| 6 | Send | Row WhatsApp and Email have no recipient (G04-P58, F15); sending does not mark Sent (F7) | **Main button after save: Send on WhatsApp** (to the quotation's own number); then, in the same panel, "Mark as Sent" (the existing status call), so the "Sent to customer" tile can be trusted; and, when the quotation was started from an enquiry in this session, "Mark enquiry as Quoted" (the lead status staff set by hand today) | BF-102 (messages stay price-free), BF-89 |
| 7 | Follow up | "Valid until" is a fixed sentence (G03-P36, F13) | The list's KPI tile "Follow-up needed" opens exactly its rows (KP-017); the validity indicator shows the date the existing rule gives | BF-07, BF-89, BF-110 |
| 8 | Customer accepts | Choosing Confirmed / Partially Paid / Fully Paid makes a booking number at once, no confirmation (G03-P8, F8) | **Main button: Customer accepted.** A confirmation names the status, says "This creates a booking number", runs the existing status call once, then shows the new MFLY-BKG number as a link to Quotations › Bookings and vouchers › that booking | **BF-82** (until answered, the dialog explains which statuses create a booking; no status is removed); BF-81 |
| 9 | Hand to operations | The booking lives in a register Bookings never sees (F2, G04-P40) | On the quotation booking: "Add to Bookings" opens Add booking prefilled; afterwards the Related strip shows both | **N3** (two-way link), BF-33, BF-116 |
| 10 | Voucher | One click takes a numbered voucher (G04-P30); issued list vanishes on leaving the tab (G04-P29); no PDF (G04-P31); slow request shown as connection error (G04-P59) | **Main button on the quotation booking: Issue voucher**, with a confirmation naming the booking and saying a voucher number will be taken; progress with seconds on the button; the result names the number; issued vouchers stay listed for the session and on the booking row. The voucher picker stays (KP-057), price-free rule kept | **BF-08**, **BF-100**, BF-87 |
| 11 | Invoice | Retyped from scratch (F10); "Raise invoice" not linked back (G08-P2); 85,000 saved as 0 (G11-P61); sales staff get a red "NOT posted" as the normal result (F11) | "Raise invoice" on the quotation booking or Bookings record opens the invoice form prefilled (customer, one line per quotation block with its existing total). Sales staff see a plain "Saved. Accounts will post it to the books" and the invoice shows "Not yet in the books" | **BF-31**, **BF-22**, BF-18 (money input rule), BF-23 |
| 12 | Payment | Builder payments go nowhere (G03-P37, F4); "Mark paid › receipt" takes the full balance (G11-P16) and is shown to staff it always fails for | **Main button on an unpaid invoice: Record payment** (or, until BF-24 is answered, "Receive the full balance" with today's posting). Greyed with the reason for people who cannot post. The builder's payments list is labelled for what it is | **BF-24**, **BF-02**, BF-25, BF-26, BF-54 |
| 13 | Close the enquiry | Lead marked Won only on "Save & Open" (G08-P60) | The enquiry's Related strip shows the booking; status follows the existing Won write | **BF-86** |

**Order of operations kept exactly** (FA constraints): `quotationSave` returns the number › the PDF is rendered in the browser and stored with `quotationPdfStore` › `quotationStatus` with a confirmed status makes the MFLY-BKG booking on the server › `quotationBookings` lists it › `quotationVoucher {quotationNo, scope}` issues the voucher, refused if it carries amounts. Status, scope, client type and theme go to the server as their display words, so on-screen renames use a display map, never the sent value. Only the invoice path posts to the books; Bookings never posts (`booking_detail.dart:264-267`).

**Dead ends closed in this flow:** FA hand-offs 1 to 9 (FA "Hand-offs that DO NOT exist"): 1 and 5 by steps 2 and 6; 2 by step 6's "Mark enquiry as Quoted" offer (a stored link is out of scope); 3 by step 9 (N3); 4 by steps 11-12 (BF-02, BF-22, BF-24); 6 by BF-31; 7 by BF-100; 8 needs N11; 9 by Find (section 2.6). Problems: G04-P20, G04-P29, G04-P31 (section 4.6).

### 4.2 Procurement: request › suppliers › quotes › approval › hold › issue › voucher

**Before (FB, AUDIT §5.2).** One request passes 14 hand-offs and 4 screens; after it appears, the request dialog is the whole working surface: 3 footer buttons, 7 "Move to:" chips, up to 6 controls per quote. After approval the board goes blind: no status, column or tile for "asked to hold", "held", "told to issue", "issued" or "voucher issued", and twelve facts the server writes are never shown.

**After, in one sentence.** The request becomes a record page whose main button always names the next step, with a "Next step" column on the list and a stage strip on the record built from facts the server already writes.

| # | Step | Before | After | Waits for |
|---|---|---|---|---|
| 1 | New request | Form promises "fans out to suppliers now" whatever the switches (G07-P91, G07-P92); a half-save reads "Could not save" (G07-P2); the Leads warning is lost (G07-P1); campaign list may be empty (G05-P63) | "New request" (main button on Supplier requests) opens a side sheet; it ends on the **same delivery result panel** as Send to suppliers: who got the sheet row, who got WhatsApp, or why it was held (FB hand-off 7) | BF-136, BF-137 |
| 2 | On the desk | Page cannot scroll on a phone (G05-P9); zeros while loading (G05-P10); two search boxes (G05-P13) | Supplier requests list: page header, the KPI strip kept, desk chips as one filter, a **"Next step" column** (Send · Waiting for quotes · Compare · Ask to hold · Tell to issue · Issue voucher · Done) derived from fields already on the request, peek at 1200 px | none (display only; no status is written) |
| 3 | Send to suppliers | Preview can name the wrong suppliers (FB); "Send to vendors now" skips preview (FB 3b); "Refresh this row" unreachable (G05-P20); Gateway suppliers shown as not configured (G06-P52) | Record main button **Send to suppliers** while not sent, held or unmatched. NO VENDOR MATCHED shows the server's reason with a link to the screen that fixes it (FB hand-off 5). "Refresh supplier sheet row (no messages sent)" back under More | BF-129, BF-133, BF-134, BF-94 |
| 4 | Quotes come back | "Synced 0 quotations" (G06-P46); empty list tells staff to press a button that does nothing for them (G05-P8) | Quotes appear on the record as they arrive; "Sync all" demoted to More with an honest count | none |
| 5 | Compare and approve | Approve sends customer email and WhatsApp and tells every supplier won or lost, unannounced (FB 1); can run twice (FB 2); stops at the vendor bill for non-Accounts staff with a false message (G06-P1, G06-P2); no undo (G06-P87) | Main button **Approve and send to customer**: one confirmation listing every message it will send (customer email, customer WhatsApp, price on the tracker, won or lost to N suppliers) and what it records (price, cost, margin, difference from cheapest, kept as today); runs the **existing approve chain once**, with a busy state; ends on one result line per step | **BF-10**, BF-11, BF-12, BF-13, BF-15, BF-19, BF-130 |
| 6 | Customer quoted | Email icon sends at once, no busy state (G06-P31); four contact paths, two unrecorded | Under More: "Email the quotation again", "WhatsApp the customer", "Quotation PDF", each with a busy state and "last sent <time>" | BF-97, BF-131 |
| 7 | Customer confirms | Status chips publish on one tap (G06-P8); "Set final rate" unchecked, "185000.50" becomes Rs 18,500,050 (G05-P6) | "Change status" sheet with a confirmation that says who will be told; "Set final rate" uses the shared money input | BF-83, BF-18 |
| 8 | Ask to hold | "Need booking": no busy sign up to 2 minutes, can be sent twice (G05-P53) | Main button **Ask <supplier> to hold** with seconds counter; afterwards the stage strip shows "Asked <time>" from the stored `needBooking` fact | **BF-17** |
| 9 | Payment received | Same; records no money (FB 13); "failed" when still running (G06-P82) | Main button **Payment received: tell <supplier> to issue**; honest "still running" | **BF-17**; FB hand-off 3 (open the receipt entry first) needs BF-24 |
| 10 | Issued, voucher | "Open voucher" offered to staff the server refuses (G06-P81); voucher tab opens after a wait browsers block (G04-P53) | Main button **Issue voucher** (`POST /admin/voucher/<id>`, same number each press); the voucher opens from a link in the result, not a delayed new tab | BF-54 |
| 11 | Into Bookings | Nothing creates a Bookings record (FB step 14) | "Add to Bookings" prefilled from the request | **N4** |
| 12 | Cancel | Tells no supplier, leaves the bill (FB 13) | "Cancel request" at the bottom of More; the confirmation says what happens to suppliers and the bill as it is today | **BF-16** |

**Supplier set-up** (Suppliers tab): "Save" on Edit supplier must not wipe sync history (G06-P4); the form's words match what the server does (G06-P79, G06-P80, BF-133, BF-134); creating a sheet saves the supplier first (FB hand-off 8); the procurement settings become one page with sections at `?s=requests&tab=settings`, so checking two panels is one click (G07-P41).

**Order of operations kept exactly** (FB constraints): the `hotelRequests` create sets off the server fan-out; the flags `fanoutRetry`, `rowRepair`, `notifyCustomerRetry` keep their shapes; `selectedQuoteId` triggers the customer messages and won/lost; `status: CONFIRMED` triggers the supplier's "won"; the approve chain (`compareQuotes`, `applyMargin`, `costOf`, the bill through `autoPost`, the confirmed rate writing `sellingPkr`) is called once and never recomputed on screen; 24 gateway actions and `POST /admin/voucher/<requestId>` unchanged; the request number from `nextRequestNumber`. `check_glossary.mjs` and the `tool/rules/*.test.mjs` pins on `admin_hotel_desk.dart` must have their strings extracted before that file is touched (GR).

**Dead ends closed:** G02-P41, G05-P20, G05-P43, G06-P76 (N10), G06-P87 (BF-11), G07-P41 (section 4.6); FB hand-offs 1 to 8.

### 4.3 Accounts: bill › collect › pay › close the month

**Before (FC, AUDIT §5.3).** 16 ACCOUNTING entries plus Invoices & Receipts. A sale can enter the books six ways and a receipt three, with no cross-check; invoices raised outside Accounts are never posted and nothing lists them; posting a voucher shows nothing, not even its reference; approving is one silent tap; reconciliation has no finish.

**After, in one sentence.** The Accounts group is ordered by the four jobs, Home shows the waiting work, every tile opens its list, and every posting ends with its reference.

| Job | Before | After | Waits for |
|---|---|---|---|
| **Bill** | Invoices outside Accounts saved, never posted, never listed (FC A1); 85,000 saved as 0 (G11-P61); empty name or line does nothing (G11-P13); Delete shown to all (G11-P10) | Invoices and receipts: "Not yet in the books" tile and status; invoice record with **Post to ledger** for Accounts; inline field messages; Delete hidden or greyed for those who cannot | **BF-22**, BF-18, BF-54, BF-78 |
| **Collect** | Full-balance only (G11-P16); statements open on "Visas only" (G11-P31); two statements per customer (G10-P22) | Invoice main button **Record payment**; one "Statement" per customer and supplier, from the customer's record and from Customer statements | **BF-24**, **BF-45**, BF-26, BF-27 |
| **Pay and record** | "Save Voucher" shows nothing (G10-P11); "Approve" one silent tap (G10-P7); results behind the dialog (G10-P12); raw errors (G10-P15); a pending journal called "posted" (G11-P64); toolbar unusable on a phone (G10-P17, G10-P18) | Record a transaction › the existing voucher form › result inside the form: "Saved as MF-VCH-…" with "Open entry". Accounting entries: an **"Awaiting approval (N)"** tile (FC D3) with Approve and Return per entry, each confirmed and reported | **BF-35**, BF-23, BF-38, BF-39 |
| **Close the month** | Reconciliation: no sign, decimals lost, refused ticks revert silently, no finish (G11-P2 to P4, FC A6); reports a one-time snapshot that treats "not loaded" as empty books (G10-P1); four profit figures (FC A10-A13) | Match bank statement: signed difference ("Bank is Rs … above the books"), save result per tick, **Finish matching** (N9); Reports: each opens as a page with its own dates and a "Refresh", skeleton until loaded; every profit figure labelled with where it comes from | **N9**, BF-29, BF-39, BF-41, BF-42 |
| **Costing** | File Costing can lose a sale or a cost line (G10-P2, G10-P6); "From Booking" can do nothing (G10-P8); no search (G10-P32) | Booking file profit: search; "From booking" with progress and a result; the file links to the booking's invoice instead of posting a second sale (FC D11) | BF-23, BF-37, BF-46 |
| **Overview** | Finance Dashboard tiles static (FC D13); System Admin outside Accounts sees a permanent error (G02-P45) | Money overview: each tile opens its filtered list or report (for example Receivable › receivables ageing); blocks a person cannot read are not shown | BF-34, BF-54, BF-57 |
| **Setup** | Tax & Charges and Document Branding lock the Accounts Admin out (G11-P8); a mistyped Tax % saved live as 0 (G11-P1); 7 of 14 finance ticks do nothing (G11-P62) | Under Setup; shown read-only with "Only the owner account can change live pricing" for others, or hidden; inline number checks | **BF-54**, BF-43, BF-44, **BF-55**, BF-56 |

**Order of operations kept exactly** (FC E): numbering MF-INV, MF-INV-B2B, RCP (invoice number with INV replaced), -ADV, -TAX, -REFUND, MF-VCH, MF-VCH-BK, MF-FILE, JV, MF-IMP; delete, cancel and de-duplicate find vouchers by these prefixes. Receipt = full remaining balance until BF-24; refunds debit receivables and credit the account the money came into; vouchers carry `approved` from the poster's own right; the currency check (`fxAgreesPkr`); tax posted as a separate journal to Taxes Payable. "Record payment" and "Post to ledger" call the existing repo paths, never new arithmetic. Invoice, statement and voucher PDFs and the nine Document Branding keys unchanged.

**Dead ends closed:** G02-P18, G10-P32, G10-P48, G10-P50 (N8), G11-P8 (BF-54), G11-P34 (section 4.6); FC hand-offs D1 to D15 (D1 BF-22, D2 BF-24, D3 BF-35 for self-approval, D4 BF-31, D5 BF-45, D6 and D7 section 4.4, D8 section 4.4, D9 N9, D10 and D12 section 4.4, D11 BF-23, D13 this table, D14 and D15 section 4.4).

### 4.4 Admin: sign-in, staff, settings, alerts, "did it go out?"

**Before (FC B, G01, AUDIT §5.4).** New staff, and suspended staff, are told "This is a connection problem" with no way to sign out; adding a person takes two screens and two permission systems (58 chips, then 14 boxes); three settings cards can save blanks over real data; one WhatsApp event can be switched off in three places; "did it go out?" is answered in five places.

| # | Step | Before | After | Waits for |
|---|---|---|---|---|
| 1 | Open the console | Up to four different waiting screens (G01-P23); raw errors (G01-P22, G01-S5) | One "front door" page for every pre-console state; one launch screen, then the console skeleton; plain sentence first, technical text under "Details" | none |
| 2 | Sign in | Firebase words and codes for some failures (G01-P16, G01-P17) | Same page, inline checks before sending, one plain fallback; no account enumeration (KP-158) | BF-108 |
| 3 | First login | Unverified email refused and called a connection problem; no Sign out (G01-P1, G01-P38); a failed second step shows nothing (G01-P2) | "Confirm your email" step when the refusal is the verification rule; **Sign out on every front-door and crash screen**; the forced password change kept (KP-159) with every failure reported | **BF-51**, BF-63 |
| 4 | No access / suspended | Same card for new and suspended people, pointing to a section called "Staff" that does not exist (G01-P10, as corrected: suspended people in fact see "Could not check your access") | "No access yet" and "Your access is switched off" told apart where the console can tell (a refusal versus no connection); "Ask the CEO office"; names "Staff and access" exactly | none (G01-P10 is now corrected in its group file: by `firestore.rules:1007-1008` a switched-off account cannot read its own record, so what the console can tell apart is "refused" from "no connection") |
| 5 | Add a staff member | Two screens, two permission systems (FC B2); preset wipes ticks (G14-P5); failed save silent, half-created login (G14-P2); re-creating shows a password that does not work (G14-P1) | Staff and access › **Add staff member**: one sequence (details, department, role preset with the ticks shown, and for Accounts the finance role in the same sequence, written to the same two records as today, FC D6), then a result page that says exactly what was created | **BF-52**, **BF-53**, **BF-55**, BF-56, BF-62, BF-67; "Send invite" (FC D7) waits for BF-51 |
| 6 | Suspend or delete | "Suspend" on one click (G14-P3); delete sends staff to the Firebase console (G14-P7) | Confirmation naming the person and the consequence in plain words | BF-52 |
| 7 | Settings | One long page of six unrelated cards; blanks saved over real data (G14-P22, G14-P23, G14-P55); two save models (G14-P20); logo reset on one click (G14-P25) | Settings with sub-pages and addresses (Branding, Payment details, Currency, Notifications, Website tracking); each page waits for its stored values before Save is possible, one sticky Save, leave guard | BF-48, BF-124, BF-141 |
| 8 | Alerts and messages | One event silenced in three places (FC B3-B5); CEO number in two places (FC D15); "Reset all" does not reset (G07-P93); matrix unusable on a phone (G01-P44) | **One place per event**: Settings › Notifications holds the owner's rules (one row per event, cards on a phone); each staff member's own choices under "My notifications"; message wording under Staff WhatsApp messages, linked from each event row | BF-76, BF-109, BF-125, BF-138, BF-60 |
| 9 | Did it go out? | Five places (FC item 14); green tick on queued (G02-P32); DELIVERY says "nothing yet" while loading and sends staff to a resend that does not exist (G02-P39, G02-P41) | **Activity log** is the one place for "did it go out?": a word status per row (Sent / Waiting / Held / Failed), search and date filter, and every row opens its source record or supplier (FC D10, D12). Supplier requests › Delivery keeps its per-supplier view and links in | BF-94, BF-107 |
| 10 | Lead sheets | Connect, map, test are three unconnected actions (FC B9); editing a paused connection switches it on (G14-P40) | "Connect a sheet" is one guided sequence: link › map columns › test › switch on, each step showing its result | BF-128, BF-127, BF-65 |

**Order of operations kept exactly** (G01, FC E): sign-in › staff record read with retries › forced password change › console; the gate reads only the person's own staff record; the two owner accounts keep their made-up record (BF-62); a person may change only `mustChangePassword` and `notify` on their own record; only overrides are stored in the owner's notification rules, in-app always on (G01 must-keep); health banner three strikes (KP-163); gateway actions `testWhatsApp`, `testEmail`, the template actions and `syncLeadSheet` unchanged.

**Dead ends closed:** G01-P30, G01-P38, G02-P36, G14-P7 (section 4.6).

### 4.5 Not yet studied end to end: website catalogue and campaign pages

AUDIT §5 records that two flows have no end-to-end study: keeping the website catalogue up to date (Packages, Group fares, Price list, Visas, Website content, CSV import) and a campaign page's life (create, edit, publish, pause). This draft gives them only their place in the rail (Website group), the page anatomy (section 2.5) and the one dead end the screen audit found there (G12-P4, a live campaign cannot be re-published, BF-91). Two flow studies for them (FD, catalogue and content; FE, campaign pages) were started after this draft began and were not yet in `audit/` when it was written. **This section must be completed from FD and FE before their batches start**, as AUDIT §5 asks; nothing here should be read as a design for them.

### 4.6 Every dead end in the audit, and how it is closed

The audit records 38 problems of type "navigation-dead-end" (INDEX.json `counts.by_category`). Each is closed below. "N" and "BF" rows are closed only once the owner answers; until then the screen says honestly what happens today.

| Problem | Sev. | Screen | Dead end | Closed by | Waits for |
|---|---|---|---|---|---|
| G01-P4 | major | G01-S19 | Only booking alerts open anything | Every alert with a record has "Open" to its address (2.10) | none |
| G01-P6 | major | G01-S12 | One address for everything | Addresses (2.7) | none (N2 only for sub-paths) |
| G01-P9 | major | G01-S17 | "View website" replaces the console | Account menu item, live site, new tab (2.4) | none |
| G01-P30 | major | G01-S18 | No change password, no alert settings | Account menu items (2.4) | none |
| G01-P32 | minor | G01-S17 | Group word is a hidden jump | Breadcrumb list › record; group word removed (2.4) | none |
| G01-P38 | major | G01-S10 | No Sign out when access cannot be checked | Sign out on every front-door and crash screen (4.4) | none |
| G02-P8 | major | G02-S9 | Follow-up rows do nothing | Rows open the enquiry; "View all N" opens Enquiries filtered (2.3) | none (wording: BF-110, what "due" means) |
| G02-P9 | major | G02-S3 | 18 tiles, none clickable | Every tile opens its list at an address with that view (2.3, 2.7) | none (wording: BF-111) |
| G02-P18 | minor | G02-S6 | "Open the Finance Dashboard", no link | Retry in place and a link to Money overview | none (who sees the block: BF-54) |
| G02-P36 | minor | G02-S22 | "Turn this setting on", no link | Empty state button opens Settings › that page (2.7) | none |
| G02-P41 | major | G02-S28 | "Press resend" where no resend exists | Delivery rows open the request (where Send lives); supplier rows open the supplier (4.2, 4.4) | none |
| G04-P20 | minor | G04-S5 | Greyed PDF buttons point to an action on another screen | "Create PDF" opens the quotation at the PDF step (`&step=review`, 2.7) | none |
| G04-P29 | blocker | G04-S11 | Issued vouchers vanish on leaving the tab | Session-wide list, last voucher on the booking row (4.1 step 10) | none |
| G04-P31 | major | G04-S9 | Six grey buttons, "save to Drive first" | Honest "PDF not available yet", share buttons hidden (4.1 step 10) | none (whether a PDF must exist: BF-100) |
| G04-P48 | major | G04-S16 | Every staff member opens Rates to a lock | Rates tab hidden from people who cannot use it, and its data not loaded for them (2.5) | none |
| G05-P20 | major | G05-S6 | "Refresh this row" unreachable | Back under the request's More (4.2 step 3) | none |
| G05-P43 | major | G05-S17 | PDF attachments cannot be opened | Open or Download for every file type | none |
| G06-P76 | minor | G06-S23 | Hotels cannot be deleted or found | Search and row menu; Delete only if approved | N10 |
| G06-P87 | major | G06-S8 | An approval cannot be taken back | "Change approved supplier" with stated consequences | BF-11 |
| G07-P41 | major | G07-S1 | Settings hub closes before each panel | One settings page with sections (4.2) | none |
| G08-P1 | blocker | G08-S6 | Booking status cannot move | Status control in the booking header calling the existing stage write | BF-84 |
| G08-P9 | major | G08-S1 | Older bookings unreachable for department staff | "Showing the newest 300 · Load older" always visible (3.2) | none (wording of totals: BF-79) |
| G08-P32 | major | G08-S14 | Customer details and assignee cannot be corrected | "Edit customer" and "Reassign" through the existing save | N6 |
| G08-P33 | major | G08-S10 | A service added by mistake cannot be removed | "Remove service" for services with no voucher, or a clear cancel path | N7 (with BF-85, BF-116) |
| G08-P53 | minor | G08-S21 | "Added in this sitting" rows do nothing | Rows open the booking; labelled "Use as template" | none |
| G08-P62 | minor | G08-S15 | History stops at 40 lines, silently | "Showing the latest 40 · Show earlier" | none |
| G09-P1 | blocker | G09-S5 | Uploaded PDF cannot be opened | Open in new tab and Download | none |
| G09-P4 | major | G09-S2 | "1 earlier version" cannot be opened | Earlier versions listed with date, uploader and Open | none |
| G09-P39 | major | G09-S15 | Reports hint names a button that rarely appears | One shared "Load older" for list, calendar and reports | none (wording of totals: BF-79) |
| G09-P42 | minor | G09-S3 | A wrong loose file stays for good | "Replace" (the existing supersede); never delete | none |
| G10-P32 | major | G10-S14 | No search on File Costing | Search in the filter bar (2.5) | none |
| G10-P48 | minor | G10-S2 | "Go to another section and tick a switch" | "Add a bank or cash account" opens the existing account form | none |
| G10-P50 | minor | G10-S19 | Accounts and parties cannot be retired | "Archive" setting the existing enabled flag, confirmed | N8 |
| G11-P8 | major | G11-S10 | Accounts Admin locked out of two screens | Hidden, or read-only with the real requirement (4.3) | BF-54 |
| G11-P34 | major | G11-S22 | Statement has no Close | Statement opens as a page with Back, or a sheet with Close (3.4) | none |
| G12-P4 | major | G12-S19 | A live campaign cannot be re-published | "Publish changes" on a live campaign | BF-91 |
| G12-P41 | major | G12-S14 | PDF documents cannot be opened | Open or Download for every file type | none |
| G14-P7 | major | G14-S4 | Delete sends staff to the Firebase console | Plain words about what remains (4.4 step 6) | none (re-creating a login: BF-52) |

**Tally:** 38 dead ends. **30** are closed by the navigation and page anatomy alone; for 7 of those an owner answer may still change the words shown (BF-52, BF-54, BF-79, BF-100, BF-110, BF-111), not the route. **8** have their route designed but open only once the owner answers the business rule behind them: G06-P87 (BF-11), G08-P1 (BF-84), G11-P8 (BF-54), G12-P4 (BF-91), G08-P32 (N6), G08-P33 (N7), G10-P50 (N8), G06-P76 (N10). The flow studies' missing hand-offs (FA 9, FB 8, FC 15) are covered in sections 4.1 to 4.4.

---

## 5. What must stay exactly, and the owner decisions this depends on

### 5.1 What must stay exactly

**In plain words.** The redesign moves and renames things on screen. It does not change who may open what, what the server is asked to do, in what order, or what numbers and money come out.

**Permission gates.**
- All 37 gates exactly as in Appendix A, including the department-only gates (Accounts, Price list, Visas) and the owner-only gates (five Setup sections) (KP-155; BF-53 asks whether they should stay department-only).
- The rail and Find receive only the already-filtered list; a gated section is never shown, searched or reachable by address (KP-155, KP-156; section 2.7 "access is checked on arrival").
- Quotations stays open to everyone and directly after Home (owner order of 30 Oct 2026).
- Inside sections: cost and margin hidden in Bookings and shown in Supplier requests (GR §5; BF-59); the quotation list's role scope (KP-022, BF-58); the finance rights resolved as today (BF-56).

**The order of operations the backend expects** (detailed in sections 4.1 to 4.4):
- Quotations: save › store PDF › status › bookings list › voucher. A confirmed status creates the booking on the server; the voucher is refused if it carries amounts; a retry keeps the same number ("Retry save with the SAME number", G03-S27).
- Supplier requests: create › server fan-out › quotes pulled › the approve chain called once › customer messages on `selectedQuoteId` › supplier "won" on `CONFIRMED` › `needBooking` › `paymentReceived` › `POST /admin/voucher/<id>`. A quote cannot be approved without a currency rate (BF-130).
- Accounts: only the invoice path posts a sale from the sales side; Bookings never posts; "Record payment" and "Post to ledger", if approved, call the existing posting code.
- Sign-in: staff record read › forced password change › console.

**Fixed values.** Numbering formats (MFLY-…, MF-BKG, MF-INV, RCP, MF-VCH and the rest, FA and FC constraints); status, scope, client type, discount type and theme sent as their display words, so on-screen renames go through a display map; server error codes kept and only the words around them change; the Urdu/English pre-print gate (`print_language.dart`) and the Premium and Simple PDF themes untouched; brand colours and the two fonts.

**Behaviours to keep, restyled** (KP): autosave with restore (KP-001), popup-guided creation (KP-002), the validity indicator (KP-003), PDF themes and language gate (KP-008, KP-009), the list KPI strip (KP-017), per-row Open / Edit, Download, Print, WhatsApp, Duplicate (KP-018; N5 for phones), the voucher picker (KP-057), remembered table state (KP-025), and the shell items KP-155 to KP-172 (sign-in wording, forced password change, three access states, dark-mode storage, bell and filters, health banner, deferred console library, guards, rail contrast, `/admin`-only serving, dialog width clamp, skeleton and "Try again", Dashboard KPI strip, money and date shapes).

**Guards and pins this navigation work touches** (GR): `check_owner_docs.mjs` (section table pattern and 63 labels in the owner's two documents), `test/console_states_test.dart`, `test/booking_lens_test.dart`, `test/notify_events_test.dart`, `tool/rules/b2cspeed.test.mjs`, `test/admin_redesign_golden_test.dart`, `test/admin_menu_drawer_test.dart`, `check_spa_fallback.mjs`, `check_routes_parity.mjs`, `check_glyphs` ("›" U+203A, never U+2192; "Ctrl+K" in letters), `check_toolbars`, `check_dialog_actions`, `check_density`, `check_contrast`, the bundle budget (1,050,000 bytes brotli for `main.dart.js.br`; nothing for navigation goes outside the deferred console library). They are re-pointed in one commit per batch, never loosened.

**Deliberately not done.** No new package; no change to the route table in `app_router.dart`; no server-configuration change; no new gateway action; no server-side search; no new stored field without an owner answer; no personal reordering of the rail; no bottom tab bar.

### 5.2 Owner decisions this draft depends on (BF)

Bold: answer before the navigation batch that needs it.

| Area | Questions | What they decide here |
|---|---|---|
| Shell and permissions | **BF-53**, **BF-54**, BF-55, BF-57, BF-58, BF-60, BF-79, BF-89, BF-106, BF-108, BF-110, BF-111 | Which sections and buttons each person sees; what Home shows; whether totals say "of the newest N"; whether opening the console keeps sending follow-up reminders (kept until answered, KP "once per session") |
| Sales | **BF-01**, **BF-02**, BF-03, BF-07, BF-08, **BF-22**, **BF-24**, **BF-31**, BF-33, BF-68, BF-69, BF-81, **BF-82**, BF-85, **BF-86**, BF-95, BF-96, BF-99, **BF-100**, BF-101, BF-102, BF-116 | The main button at each stage of a quotation, booking and invoice, and which Related links exist |
| Procurement | **BF-10**, BF-11, BF-12, BF-13, BF-15, BF-16, **BF-17**, BF-19, BF-83, BF-94, BF-97, BF-129, BF-130, BF-131, BF-133, BF-134, BF-136, BF-137 | Who may approve; the order of "Ask to hold" and "Payment received"; what Cancel and Undo approval do |
| Accounts | **BF-22**, **BF-23**, **BF-24**, BF-26, BF-27, BF-29, BF-34, **BF-35**, BF-37, BF-38, BF-39, BF-41, BF-42, BF-43, BF-44, **BF-45**, BF-46, BF-56, BF-78 | The "Not yet in the books" list, "Record payment", the approval queue, statement defaults, which profit figure is the books' |
| Admin | **BF-51**, **BF-52**, BF-62, BF-63, BF-65, BF-67, BF-76, BF-107, BF-109, BF-124, BF-125, BF-127, BF-128, BF-138, BF-141 | First login, adding staff, one place per alert, the guided sheet connection |
| Statuses | **BF-84**, BF-87, BF-88, BF-91 | Whether booking stages move; campaign re-publishing |

### 5.3 New questions raised by this draft (no BF number yet)

| # | Question | Choices | Why it matters |
|---|---|---|---|
| **N1** | May the sidebar be regrouped into Sales, Operations, Website, Accounts and Setup, and renamed in business words (section 2.2)? KP-155 keeps today's "order, labels and gates"; gates are not touched. | (a) Yes, with the words in 2.2 · (b) Yes, with my changes to the words · (c) Keep today's order and names; only fold the groups | Every other navigation change can go ahead under (c); (a) or (b) also rewrites `docs/OWNER-TODO.md` and `docs/COWORK-OWNER-TASKS.md` in the same change |
| N2 | Addresses: query on `/admin` (no server change), or `/admin/<section>` sub-paths (needs a server-configuration change and new routes in the shared router)? | (a) Query on `/admin` (recommended) · (b) Sub-paths, as a separate approved server change | (a) is inside the UI layer |
| **N3** | When a quotation booking is added to Bookings, may the console write the quotation number into the booking's existing "quotation number" field, so the two records link both ways? | (a) Yes · (b) Prefill only, no link | Closes FA F2 (two registers) |
| N4 | May a supplier request with an issued voucher be added to Bookings, prefilled, so operations see it? | (a) Yes, by a button · (b) No | Closes FB step 14 |
| N5 | On a phone, may Print and Duplicate sit under the card's "More" (two taps) while Open, WhatsApp and Download stay on the card? | (a) Yes · (b) All five on the card | KP-018 reading at 390 px |
| N6 | May staff correct a booking's customer details and hand it to a colleague ("Edit customer", "Reassign"), through the existing booking save? | (a) Yes · (b) Owner and managers only · (c) No | G08-P32 |
| N7 | May a service added by mistake be removed from a booking when no voucher was issued for it? (Related: BF-85, BF-116.) | (a) Yes · (b) Only marked Cancelled, with clearer words | G08-P33 |
| N8 | May accounts, customers and suppliers be archived (hidden from pickers, history kept)? | (a) Yes · (b) No | G10-P50 |
| N9 | May "Finish matching" on a bank statement save a record (statement date, closing balance, the ticked entries)? | (a) Yes · (b) No: matching stays tick-by-tick | FC D9, G11-P3 |
| N10 | May hotels on the Supplier requests › Hotels tab be deleted (confirmed), or only hidden? | (a) Delete · (b) Hide only, with search | G06-P76 |
| N11 | May invoices and receipts be sent to the customer on WhatsApp or email from the console, and should the message carry the amount? | (a) Yes, with the amount · (b) Yes, without · (c) No | FA F21 and hand-off 8 |
| N12 | Dark mode: finish it with a full dark set, or remove the switch? (Shared with the design-system draft; RS §14.) | (a) Finish · (b) Remove | G01-P40; decides whether "Dark mode" is in the account menu |

---

## 6. Suggested build order for the navigation

The design system's tokens and core components come first, as the request requires; the navigation batches start only after the shared button, input, sheet, table-to-card, badge, toast, empty-state and page-header components exist. Each batch is one verifiable step: build, analyser, tests and every guard green; before and after screenshots at 1440 and 390 px; a plain-language changelog.

| Batch | Content | Needs |
|---|---|---|
| Nav-0 | Screenshot rig for the shell (GR §4.6). Spike that proves the address scheme: same page on query change, no Meta Pixel page view, deferred library stays loaded (2.7). No visible change | none |
| Nav-1 | Addresses for every section and sub-page, tab title, browser Back, the leave guard, the new top bar and account menu; console arrows removed; pins re-pointed in one commit | N2 (a) |
| Nav-2 | Rail: groups, folding, remembered state, active row in view, distinct icons; labels as approved; owner documents rewritten in the same commit | N1, BF-53 |
| Nav-3 | Find and pinned / recent | Nav-1 |
| Nav-4 | Record pages and the Related strip, sales first (enquiry, quotation booking, booking, invoice), then supplier requests | BF-22, BF-24, BF-31, N3 for their links |
| Nav-5 | Alerts panel with "Open" for every record | Nav-1 |
| Nav-6 | Home "Needs you today" per role, every tile opening its list | BF-54, BF-57, BF-110, BF-111 |

The screen-by-screen plan sequences these with the screen batches; this table only fixes their order relative to each other.

---

## 7. What each design skill changed in this draft

- **interface-design.** Pushed the draft from "a tidier sidebar" to "navigation is the product". Domain first: the console's world is a trip file (enquiry, quotation, booking, voucher, invoice, payment), so the signature element is the **Related strip** that threads one customer's trip across sections, and the record page is built around it. "One focal point per view" became the fixed place of the single main button. "Use what exists" kept AppTable, its peek, the builder's step rail and the Booking CRM's deep search instead of new pieces, and ruled out any new package. Named defaults were rejected: a 37-row flat rail, a bottom tab bar, a "run any command" palette.
- **ux-heuristics.** The Trunk test became rule 1 and decided the top bar (page title gets width first, breadcrumb list › record, Find always visible). "Consistency and standards" produced one meaning each for "booking" and "voucher" and one row-click behaviour. "Recognition rather than recall" produced Find with pinned and recent items. "User control and freedom" produced working browser Back and the leave guard. The severity scale ordered the dead-end register and the "first to answer" marks.
- **design-everyday-things.** Framed today's confusion as a mismatch of conceptual models (37 screens against one customer's trip) and the fix as making the system image match the trip. The gulf of evaluation produced the result panel after every hand-off ("Saved as … · next: Send on WhatsApp") and the stage strip on supplier requests. Signifiers: tiles and alert rows that look clickable are clickable. Constraints: greyed actions with a reason instead of failures after the click; order enforced only where the owner says so (BF-17, BF-82).
- **ux-designer.** The modal / side panel / full-page decision tree set the rule for small dialogs, side sheets and record pages. The notification tree set toasts for results, banners for system state and the badge on the bell. The mobile checklist set the 44 px targets, the thumb-reach main button and full-screen sheets. "7±2" capped group sizes and led to the Accounts sub-labels and the folded Setup group.

---

## Appendix A. Today's 37 sections and their gates

Copied from G01-S13 (`admin_dashboard.dart:76-113` for the predicates, `:115-251` and `:479` for the entries). Gates do not change in this plan.

| # | Label today | Group today | Gate | Proposed (section 2.2) |
|---|---|---|---|---|
| 1 | Dashboard | OPERATIONS | everyone | Home |
| 2 | Quotations | OPERATIONS | everyone (owner order 30 Oct 2026) | Sales › Quotations |
| 3 | Leads & CRM | OPERATIONS | `crm.view` | Sales › Enquiries |
| 4 | CRM Insights | OPERATIONS | `crm.insights` | Sales › Sales reports |
| 5 | Booking CRM | OPERATIONS | `bookings.view` | Operations › Bookings |
| 6 | Marketing Pages | OPERATIONS | `marketing.view` | Website › Campaign pages |
| 7 | Google Sheets | OPERATIONS | `sheets.view` | Setup › Lead sheets |
| 8 | Invoices & Receipts | OPERATIONS | `invoices.view` | Sales › Invoices and receipts |
| 9 | Packages & Services | OPERATIONS | `packages.view` | Website › Packages |
| 10 | Group Tickets | OPERATIONS | `groupTickets.view` | Website › Group fares |
| 11 | Services & Rates | OPERATIONS | department Visa, Hotels, Ticketing or Transport, or owner | Website › Price list |
| 12 | Visas | OPERATIONS | department Visa, or owner | Website › Visas |
| 13 | Procurement Desk | OPERATIONS | `procurement.view` | Operations › Supplier requests |
| 14 | Finance Dashboard | ACCOUNTING | owner, or department Accounts and `accounts.view` | Accounts › Money overview |
| 15 | Chart of Accounts | ACCOUNTING | same | Setup › Chart of accounts |
| 16 | Journal Entry | ACCOUNTING | same | Accounts › Journal entry |
| 17 | Bank Reconciliation | ACCOUNTING | same | Accounts › Match bank statement |
| 18 | Customers | ACCOUNTING | same | Accounts › Customer accounts |
| 19 | Vendors | ACCOUNTING | same | Accounts › Supplier accounts |
| 20 | Statements | ACCOUNTING | same | Accounts › Customer statements |
| 21 | Posting Center | ACCOUNTING | same | Accounts › Record a transaction |
| 22 | Vouchers | ACCOUNTING | same | Accounts › Accounting entries |
| 23 | Bank & Cash | ACCOUNTING | same | Accounts › Bank and cash |
| 24 | File Costing | ACCOUNTING | same | Accounts › Booking file profit |
| 25 | Service Costing | ACCOUNTING | same | Accounts › Package costs |
| 26 | Reports & Statements | ACCOUNTING | same | Accounts › Reports |
| 27 | Tax & Charges | ACCOUNTING | same (inside: owner only) | Setup › Tax and charges |
| 28 | Document Branding | ACCOUNTING | same (inside: owner only) | Setup › Document wording |
| 29 | Finance Users | ACCOUNTING | same | Setup › Finance permissions |
| 30 | Website Content | MANAGE | `content.edit` | Website › Website content |
| 31 | User Management | MANAGE | owner, or `users.view` | Setup › Staff and access |
| 32 | WhatsApp Templates | MANAGE | the two owner accounts | Setup › Staff WhatsApp messages |
| 33 | Vendor WA Templates | MANAGE | `procurement.manage` | Setup › Supplier WhatsApp messages |
| 34 | Twilio / WhatsApp Setup | MANAGE | the two owner accounts | Setup › WhatsApp connection |
| 35 | Email & AI Setup | MANAGE | the two owner accounts | Setup › Email and AI connection |
| 36 | System Logs | MANAGE | the two owner accounts | Setup › Activity log |
| 37 | Settings | MANAGE | the two owner accounts | Setup › Settings |

How `_perm` resolves (`permissions.dart:458`): the owner and the System Admin role hold every key; an account with a saved permission map is checked against it; otherwise the department defaults apply. The ACCOUNTING gate needs department Accounts as well as `accounts.view`, so a System Admin outside Accounts does not see it (BF-53).
