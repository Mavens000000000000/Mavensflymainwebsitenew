# The staff console redesign: the plan for approval

Phase 0d, written 3 December 2026. This is the one plan the owner approves. **Nothing in the console has been changed**; nothing under `lib/`, `test/`, `tool/`, `server/` or any configuration was edited to write it. It merges three drafts and the audit: [D1 navigation and flows](plan/D1-navigation-and-flows.md), [D2 design system v2](plan/D2-design-system-v2.md) (which stays the full design reference), [D3 screens and batches](plan/D3-screens-and-batches.md) with its data file [D3-screens.json](plan/D3-screens.json), and [AUDIT.md](AUDIT.md) with its evidence in [audit/](audit/). The short version for a phone is [PLAN-owner-summary.md](PLAN-owner-summary.md).

**How ids work.** Screen ids (G04-S1), problem ids (G04-P1, written out in [PROBLEMS.md](audit/PROBLEMS.md)), keep items (KP-001, in [KP](audit/KP-keep-list.md)) and owner questions (BF-01, in [BF](audit/BF-business-flags.md)) are the audit's own. Questions raised by the drafts keep their draft ids: N1 to N12 (D1), D2-Q1 to D2-Q4 (D2), D3-Q1 to D3-Q7 (D3). Four questions are new here: PQ-1 to PQ-4 (section 9); PQ-2 to PQ-4 came out of the skeptics' check (section 10). Problems found by the two late flow studies have their own ids: FD F1 to F15 ([FD](audit/FD-flow-catalogue-content.md)) and FE-1 to FE-14 ([FE](audit/FE-flow-campaign-pages.md)). The first three flow studies, [FA](audit/FA-flow-sales.md), [FB](audit/FB-flow-procurement.md) and [FC](audit/FC-flow-accounts-admin.md), were verified later; their corrections that this plan rested on, and their added major or blocking breaks, are placed in section 4.10, by the study's own reference (for example "FA F31", "FB step 1b", "FC A11").

**Contents.** 1 On one phone screen · 2 Navigation and page anatomy · 3 Design system v2 · 4 What each screen becomes · 5 The flows after the redesign · 6 Delivery: the 65 batches · 7 What stays exactly as it is · 8 Risks and how each is contained · 9 Decisions for the owner · 10 How this plan was checked

---

## 1. On one phone screen

**What changes for staff.** The same 37 sections and the same permissions, grouped into five folding groups named for the work (Sales, Operations, Website, Accounts, Setup). Every page has the same shape: its name, one line saying what it is for, and **one** main button in the same place (top right on a computer, bottom of the screen on a phone). Every page and record gets its own web address, so refresh, Back and links sent to colleagues work. One search box finds any customer, phone number, PNR or document number. Records link to each other (quotation, booking, voucher, invoice, payment). Every save says "Saved" or why not; nothing is thrown away without asking; if you say yes to D3-Q6, a money box that would save "85,000" as 0 stops and says how to type it (what the boxes accept for good is BF-18). Lists become cards on a phone. One calm look: navy for action, white working surfaces, ice blue only where the eye must land, statuses as plain words.

**What it never touches.** Quotation, booking, invoice and voucher number formats; prices and how they are worked out; voucher money rules; error codes; every request the console sends to the server; the PDF designs and the Premium and Simple themes; the Urdu or English question before printing; the brand colours and the two fonts; who may open which section. Kept and restyled, never removed: autosave with restore, the guided new-quotation popup, the validity indicator, the counts above the quotation list, the per-row Open / Edit, Download, Print, WhatsApp and Duplicate, the voucher picker, and all 172 keep items.

**How it is delivered and checked.** 65 small batches, in this order: the camera (photographs every screen at computer and phone width), **5 safety-repair batches** that stop money and work being lost today, 3 design-system batches, then 55 screen batches in order of daily use, and a final trim. Each batch is built, passes every build check and the size limit, is photographed before and after at 1440 px and 390 px, gets one plain sentence of changelog, and can be undone with one revert. Nothing is called done until all of that is green; nothing goes live without your approval.

**What you must decide first** (section 9 gives the options):
1. **D3-Q1** How finished batches reach the live console: today's deploy would also publish two months of unpublished database rules.
2. **D3-Q6** Until you answer **BF-18**, may a money box that would save a different number from the one typed stop and say how to type it?
3. **D3-Q2** May the "after" pictures use obviously invented sample data marked SAMPLE?
4. **D2-Q1** Dark mode: finish it (recommended) or remove the switch.
5. **D3-Q4** A button someone may not use: hidden, or greyed with the reason (which buttons: **BF-54**).
6. Safety items held for one answer each: **BF-19** (margins form), **BF-116** (booking dropdowns), **BF-142** (supplier counters), **BF-01** (the "new number" line), **D3-Q5**, **D3-Q7**.
7. Also before work starts: **D3-Q3** (how the seven screens that cannot be drawn offline are photographed) and **D2-Q3** (a size limit for the console's own part). Before the design system: **D2-Q2** (where the ten new colours are declared) and **D2-Q4** (two small check extensions).

Then **N2** (addresses) before batch 9, **N1** (sidebar names) before batches 10 and 14, **BF-10**, **BF-17** and **BF-19** before batches 26, 27 and 34, **D3-Q7** before batch 47, and **PQ-4** (taking the console theme out of the shared files) before batch 56. Every other question, including 154 of the 160 BF questions, can wait: its batch ships with today's behaviour, described honestly, and changes once you answer.

**The numbers.** 369 screens become 25 patterns; all 855 audit problems are assigned to a batch (48 blockers: 46 repaired in the safety batches, 30 at once and 16 after one answer; 2 need a business answer first, BF-84 and BF-31). 65 batches: 23 high risk, 30 medium, 12 low.

---

## 2. Navigation and page anatomy

From [D1](plan/D1-navigation-and-flows.md), which keeps the full reasoning and the code references.

**In plain words.** Today the console is one long navy list of up to 37 sections under three shouted headings, with one web address for everything: a refresh drops you on Dashboard, nothing can be bookmarked, and every section opens blank, knowing nothing about the customer you were just looking at (for one Umrah package from lead to paid, FA counts 4 sidebar sections and 16 separate surfaces, and at least 43 clicks before the first service line is even typed). Staff think in customers and trips; the console thinks in screens. The redesign makes the console match the trip.

### 2.1 Seven rules every page follows

1. **Where am I?** Product, page (in the header and the browser tab), sections, my options, where I am (list › record), and search are visible at a glance.
2. **One main button per page, in one fixed place**: top right of the page header on a computer, a full-width bar at the bottom on a phone. Everything else is outlined, a named icon, or under "More".
3. **Every section, tab, saved view and record has an address**; refresh and Back return to it.
4. **Never lose someone's work**: any route out of a changed form asks first (section 2.8).
5. **Show only what the person may use; explain the rest in business words**, never a permission key. Gates do not change. Hidden or greyed: D3-Q4.
6. **One click from a record to its relatives**, where the link exists in the data.
7. **The number on a tile is the number of rows it opens**, and the tile opens them.

### 2.2 The rail: five groups in business words

The same 37 sections and exactly today's gates (D1 Appendix A, KP-155), grouped by the work. Each group folds and remembers it; the group holding the open page is always open; the active row stays in view (G01-P43). Labels are proposals: **N1** decides them. Renaming rewrites the owner's two instruction documents in the same change, because `check_owner_docs` checks 63 labels in them.

| Group | Proposed labels (today's name in brackets) | Problems resolved |
|---|---|---|
| (top) | Home (Dashboard) | G02-P8, G02-P9 |
| **Sales** | Quotations (stays directly after Home, owner order of 30 Oct 2026) · Enquiries (Leads & CRM) · Invoices and receipts (Invoices & Receipts) · Sales reports (CRM Insights) | G01-P12, G01-P13, G01-P14, G03-P41, G04-P23 |
| **Operations** | Bookings (Booking CRM) · Supplier requests (Procurement Desk) | G01-P12, FA F12 |
| **Website** | Packages (Packages & Services) · Group fares (Group Tickets) · Price list (Services & Rates) · Visas · Website content · Campaign pages (Marketing Pages) | G01-P12, G01-P13 |
| **Accounts** | *Bill and collect:* Customer accounts (Customers), Customer statements (Statements) · *Pay and record:* Record a transaction (Posting Center), Accounting entries (Vouchers), Journal entry, Bank and cash, Supplier accounts (Vendors) · *Close the month:* Money overview (Finance Dashboard), Match bank statement (Bank Reconciliation), Reports (Reports & Statements), Booking file profit (File Costing), Package costs (Service Costing) | G01-P12, G01-P13, G01-P14, FA F12 |
| **Setup** (folded) | Staff and access (User Management) · Finance permissions (Finance Users) · Chart of accounts · Tax and charges · Document wording (Document Branding) · Lead sheets (Google Sheets) · Staff WhatsApp messages (WhatsApp Templates) · Supplier WhatsApp messages (Vendor WA Templates) · WhatsApp connection (Twilio / WhatsApp Setup) · Email and AI connection (Email & AI Setup) · Activity log (System Logs) · Settings | G01-P12, G01-P13, G01-P14, G11-P8 |

One meaning per word (FA F12): **Booking** is the operations record in Bookings; the quotation system's booking is shown as "Quotation booking MFLY-BKG-…". **Voucher** is the customer's travel voucher; the accounting register becomes "Accounting entries" and its "New Voucher" becomes "New entry". Only screen words change; stored labels and values sent to the server do not.

Not done: no personal reordering of the rail, no counts a section cannot match, no bottom tab bar on phones (a bar holds 3 to 5 places; roles need 3 to 37).

### 2.3 What each role lands on

Everyone still lands on **Home**; after that a refresh returns to where they were. Home opens with "Needs you today" for the person's role, built only from figures the console already reads; every tile and row opens its list (G02-P8, G02-P9). Each block loads, empties and fails on its own, never "Rs 0" while loading (G02-P1).

| Role | "Needs you today" | Main button on Home | Waits for |
|---|---|---|---|
| Sales | Follow-ups due (each opens the enquiry); "Continue where you left off" (KP-001); quotations marked follow-up | New quotation | BF-110, BF-89 |
| Operations | Bookings departing today and tomorrow, overdue tasks (G08-S2 tiles); supplier requests by next step (G02-S5, KP-171) | Add booking or New request, whichever the person may use | none |
| Accounts | Invoices not yet in the books; entries awaiting approval; the Accounts Pulse tiles (G02-S6) | Record a transaction | BF-22 (the "not yet in the books" list), BF-35 |
| Owner and admin | Everything above they may open, plus delivery failures from the Activity log, saying "of the newest 120" (G02-P34) | none (a reading page) | BF-57 (who sees company-wide money and colleagues' performance; until answered Home shows exactly today's blocks) |

### 2.4 The top bar and the account menu

**Computer and tablet:** breadcrumb and page title (the title gets its width first) · Find box with "Ctrl+K" · a quiet "New quotation" (today's navy Quotation shortcut G03-S2, kept) · bell with unread count capped at "99+" (G01-P24) · account chip. **Phone:** menu icon · page title (or "‹ Bookings" on a record) · Find icon · bell (G01-P8, about 5 px of title today).

Removed: the console's own Back and Forward arrows (the browser's work once pages have addresses, G01-P33), the hidden jump on the group word (G01-P32), the date pill (moves to Home). The account menu gathers personal things (G01-P25, G01-P30, G01-P31): name, department and role spelled one way · My notifications · Change password · Dark mode (D2-Q1) · View the live website in a new tab (G01-P9) · Sign out, which asks only if work is unsaved (G01-P29). The connection banner keeps its slot and timing (G01-S21, KP-163, BF-108); on a phone it is one line plus "Details" (G01-P42). Breadcrumbs use "›" U+203A, never the arrow U+2192 (`check_glyphs`, KP-165).

### 2.5 The same page anatomy everywhere

```
TOP BAR       Bookings › MF-BKG-… <customer>            [Find  Ctrl+K] (bell) (AK)
PAGE HEADER   Title · one line: what this page is for     [More v] [ MAIN BUTTON ]
SUB-PAGES     Quotations | Bookings and vouchers | Rates            (only if any)
KPI STRIP     [count = rows it opens] [..] [..] [..]
FILTER BAR    [Search number, customer, phone or PNR] [Status: Sent x] Clear filters
LIST          table on a computer, cards on a phone   | PEEK beside it from 1200 px
```

1. **Page header**: title, one line ("Showing your quotations" / "Showing all staff's quotations"), the main button, and "More" for import, export, settings and guides (G05-P7, G11-P9, G12-P12). A read-only page has no main button rather than an invented one.
2. **Sub-pages**: one row of tabs in sentence case, each with its own address; never tabs inside tabs (G04-P23). Quotations: Quotations / Bookings and vouchers / Rates (until D3-Q4 is answered, Rates stays visible to everyone, as today, and opens a plain no-access page; once D3-Q4 says 'hide', it is hidden from people who cannot use it and its data is not loaded for them, G04-P48, KP-027). Supplier requests: Requests / Suppliers / Delivery / Hotels / Settings (G05-P58, G07-P41). Bookings: List / Calendar. Settings: Branding / Payment details / Currency / Notifications / Website tracking.
3. **KPI strip** (KP-017, kept everywhere one exists): segments are saved views; the count equals the rows it opens (BF-89 for quotations); a total over a partial window says so (BF-79).
4. **Filter bar**: one search box per page (G05-P13, G11-P9), chips that show their value, "Clear filters". A list emptied by filters says "No quotations match these filters", never "No quotations yet" (G04-P13, G13-P12).
5. **List and record**: the shared table everywhere (search, sort, columns, export of what is on screen, 50 per page, remembered per session, KP-025). **A row click always peeks** (beside the list from 1200 px, a sheet below that, full height on a phone) with "Open" as the peek's main button; per-row actions keep their one-click rule (KP-018).

**The record page** replaces the large pop-ups (lead G12-S12, booking G08-S6, invoice G11-S4, request G05-S16, statement G11-S22): number as issued in a reference chip, customer, status as a word, the validity indicator where one exists (KP-003), **one main button that changes with the stage**, "More" with destructive items last, in red, never beside Close (G08-P31). Under the title, the **Related strip** links the record's relatives (section 2.7). Body: overview, the work, activity; one column of folding sections on a phone. Back returns to the list exactly as it was.

**Forms** open as a side sheet on a computer and full screen on a phone, with a sticky footer holding Cancel and the one save button; the result shows inside the sheet, never behind it (G06-P5, G10-P12). A yes/no or up to three fields stays a small dialog. The quotation builder keeps its own full page (KP-001 to KP-003), with an address.

**The main button, page by page** (D1 §2.5): Home by role · Quotations: New quotation (G04-P17) · Bookings and vouchers: Issue voucher, with confirmation (G04-P30) · Enquiries: New enquiry (G12-P12) · Invoices and receipts: New invoice (G11-P9) · Sales reports: none · Bookings: Add booking (G08-P16) · Supplier requests: New request (G05-P7, G05-P8) · Suppliers: Add supplier · Packages, Group fares, Visas, Campaign pages: New package / New group fare / New visa / New campaign · Price list, Website content: Add · Customer and Supplier accounts: New customer / New supplier · Customer statements: Download statement · Record a transaction: none (each tile opens its form) · Accounting entries: New entry (G10-P17) · Journal entry: Post journal · Bank and cash: Transfer (G10-P19) · Match bank statement: Finish matching (N9, G11-P3) · Money overview, Reports, Package costs, Activity log: none · Booking file profit: New file · Staff and access: Add staff member · Finance permissions: Add finance user · Settings pages, Tax and charges, Document wording, Staff WhatsApp messages: a sticky Save with "N unsaved changes" (G14-P20, G07-P64) · Supplier WhatsApp messages: Add template (G07-P49) · Lead sheets: Connect a sheet (G14-P41) · WhatsApp and Email connections: Save per card with "Send test" beside it (G07-P72).

### 2.6 Addresses and Find

**Addresses.** Every page and record gets its own address on today's server, by adding the page after a "?": `/admin?s=bookings`, `/admin?s=bookings&view=departing-today`, `/admin?s=bookings&id=<booking number>`, `/admin?s=quotations&id=<number>&step=review` (how "Create PDF" lands on the right step, G04-P20), `/admin?s=settings&tab=notifications`. Rules: section keys are fixed English words, so renaming a label never breaks a link; record numbers appear exactly as issued; **no customer data in the address** (no names, phones, search text or amounts); access is checked on arrival ("You do not have access to this page. Ask the CEO office." with "Go to Home"); opening a section or record adds a Back step, a filter change does not. Resolves G01-P6, G01-P7. **N2** asks whether to keep this (recommended, no server change) or move to `/admin/<section>` paths (a server change, outside this plan). The first frame batch proves three things before anything is built on it: the page and the loaded console stay when only the address query changes; no advertising "page view" fires on console navigation; browser Back keeps the console loaded.

**Find** (Ctrl+K, "/" or the search icon; a full-screen page on a phone): section names (including old names, so "costing" finds Booking file profit), any number in an issued format, and names, phone numbers or PNRs, up to five results per kind, only from lists the person may already open and inside the same windows those lists load, saying so ("Searched the newest 300 bookings", BF-79). Empty, it shows up to five pins and the last five records opened (kind, number and customer name only, kept in the browser). It is not a command palette and adds no server search, no gateway action and no package.

### 2.7 Records linked to each other

Each record shows a **Related strip**: a relative that exists is a link; a missing relative the console can already create shows that next step as a button.

| From › to | After the redesign | Needs |
|---|---|---|
| Enquiry › new quotation | "Create quotation" opens the popup (KP-002) with name, WhatsApp, email and notes filled (FA F5) | nothing (screen prefill) |
| Quotation › its enquiry | after save, "Mark enquiry as Quoted" when started from an enquiry in this session | storing a lead id would change the save payload: not done |
| Quotation › quotation booking | link to its row in Bookings and vouchers (FA F8) | nothing |
| Quotation booking › voucher | "Issue voucher" (KP-057); issued vouchers stay listed for the session and on the row (G04-P29) | BF-08 for a repeat issue |
| Voucher › PDF | the PDF actions work when the server sends a PDF link with the number, which only the Google Sheets quotation engine can do; otherwise the honest "PDF not available yet" (G04-P31; which engine is live is not known from the code, section 4.10) | BF-100 |
| Quotation booking › Bookings record | "Add to Bookings" opens Add booking prefilled (FA F2, G04-P40) | N3 for writing the quotation number into the booking |
| Bookings record › invoice | "Raise invoice" as the booking's main button; the invoice number shown when linked (G08-P2) | BF-31 for the link |
| Quotation booking › invoice | "Raise invoice" opens the invoice form prefilled with the customer and the quotation number only, the way the Bookings record already prefills it (name, phone, department, and the number as the first item's description; no amounts); prefilling lines from the quotation waits for **PQ-2** (which figure goes on the invoice: the quotation's net total as one line, or one line per block, and how the quotation discount and the invoice's own discount and "Tax / fees" boxes apply) (FA F10) | PQ-2 for the lines (section 9.5) |
| Invoice › payment | "Record payment" as the main button; until answered, "Receive the full balance" with today's posting (G11-P16); for staff outside Accounts the posting is refused today by the rules in the repository, so a refusal says in plain words that only Accounts can record the payment and that nothing was recorded (FA F31) | BF-24, BF-22 |
| Invoice › the books | "Not yet in the books" status and list; "Post to ledger" for Accounts (FA F11) | BF-22 |
| Enquiry › booking, Enquiry › invoice | kept ("Convert to booking", "Create invoice") | BF-86 (when a lead is marked Won) |
| Supplier request › voucher | "Issue voucher" (same number each press), kept | nothing |
| Supplier request › Bookings record | "Add to Bookings" prefilled (FB step 14) | N4 |
| Any record › the customer's other records | "Other records for this customer", matched by phone in loaded lists, saying so | nothing |

### 2.8 Leaving without losing work, alerts, and what people may not do

**Leave check.** One shared question, "Leave without saving? Your changes to <record> will be lost." with "Keep editing" (default) and "Leave without saving", on every way out of a changed form: another section, browser Back, a link, Find, Sign out, View website, Reload now, Esc, a tap outside a sheet. Where a draft can be restored it says "Your draft is kept". Resolves G01-P7, G01-P28, G01-P29, G01-P45, G03-P4, G10-P58, G12-P6, G13-P49. Autosave stays exactly as it is (KP-001); whether drafts also cover edits of saved quotations is BF-68.

**Alerts.** The bell opens a live panel (full screen on a phone); every alert about a record has "Open", which goes to its address and marks it read; loading, failure and "no alerts" look different. Resolves G01-P3, G01-P4, G01-P5, G01-P26, G01-P36, G01-P37, G01-P41; keeps KP-162 (unread count, filters, "Mark all read", the loud pill only for unread urgent alerts).

**What people may not do.** A section a person can never open stays out of their rail, as today. Inside a page, permission keys such as "bookings.update" never appear (G08-P16, G12-P9). Hidden or greyed with a reason is **D3-Q4**; which buttons is **BF-54**; department-only sections **BF-53**; finance ticks that do nothing **BF-55**. Until answered, today's visibility stays and only the words change.

### 2.9 On a phone (about 390 px)

Agents answer WhatsApp enquiries on their phones, so 390 px is a working width. The same menu (as a drawer, active row in view, account items at its foot; the drawer test at 960 px still holds, KP-157), the same pages, the same main buttons. Lists become cards of three lines with every quotation row action one tap away (KP-018, section 3.6); the KPI strip becomes a two-column grid; filters open as a full-screen sheet ending in "Show N results"; the page header scrolls away so the list has the screen (G04-P1, G04-P2, G05-P9, G08-P26, G12-P12); "Showing the newest 300 · Load older" stays under the last card (G08-P9, G09-P39). Every form, record, peek, Find, the alerts panel and the notification rules open full screen with Close (or "‹ Back" in a sequence) and a sticky save bar (G01-P41, G01-P44, G03-P27, G06-P6, G08-P31, G11-P34, G12-P13, G12-P14, G13-P29). Small confirmations stay small, with stacked buttons. Every tap target is at least 44 px (G01-P24, G07-P52, G14-P41). Nothing scrolls sideways except inside a table.

### 2.10 Every dead end has a way out

The audit records 38 dead ends (problem type "navigation-dead-end"). **30 are closed by the navigation and page anatomy alone** (for 7 of them an owner answer may still change the words: BF-52, BF-54, BF-79, BF-100, BF-110, BF-111). **8 have their route designed but open only after an owner answer**: G06-P87 (BF-11), G08-P1 (BF-84), G11-P8 (BF-54), G12-P4 (BF-91), G08-P32 (N6), G08-P33 (N7), G10-P50 (N8), G06-P76 (N10). The full table, one row per dead end, is D1 §4.6.

---

## 3. Design system v2

Condensed from [D2](plan/D2-design-system-v2.md), which stays the full reference: every colour pair computed, every part with every state, the code layout and the size estimate.

**In plain words.** The console already paints from one set of colours and sizes; the newer "Mavens Live" token file is used by nothing (DS1 §0.1). What makes it look like two systems is 1,241 hand-typed values and many home-made copies of cards, pills, tiles and dialogs (DS2 §11). v2 keeps what works (the brand colours, the two fonts, the spacing steps, the shared table), gives every colour and size a job name, and replaces the copies with **22 shared parts**. The feel: an airline operations desk, calm and exact; dense where people scan, roomy where they decide. The signature element is the **reference chip**: every record number shown as a small ticket stub you can copy with one click.

### 3.1 Colour

Every colour has a job; every colour that carries text was measured against every ground it sits on with the same formula as `check_contrast` (4.5:1 for text, 3:1 for borders, icons and the focus ring).

| Job | Light | Dark | Rule |
|---|---|---|---|
| Page ground / working surface | #F2F6FC / #FFFFFF | #0A1420 / #121F30 | white surfaces on a pale blue page |
| Main text / supporting / quiet | #102748 / #2E425C / #3F5875 | #E8EFF7 / #B4C6DA / #8FA6BF | 14.94 / 10.24 / 7.33 on white |
| The one main button | navy #102748, white text | #6FB4F2, dark text | navy is the colour of action |
| Links, small interactive text, tab underline | #0063BE | #6FB4F2 | the only brand-family blue that passes as small text (5.95:1) |
| Focus ring, selected-row edge, chart series | ice blue #0E7BDA | #5FA6E8 | **ice blue is never text below 24 px and never under white text** (4.32:1) |
| "Figure that matters", "in progress" | blue #004577 | #B1D0EE | |
| Field and button edges / decorative edges | #6991B8 (3.31:1 on white, 3.05 on the page; on the selected-row ground #E8F2FC it is 2.92 and fails, so controls on a selected row take the existing `textMuted` #3F5875 as their edge, 6.47:1) / #C9D7E9 | #6D8FBB / #24374D | a field's edge must be findable; the selected-row pair is added to `check_contrast` |
| Destructive confirm button | #B3442E | #FF9483 | red only inside "are you sure?" |
| Navigation rail | navy gradient in both modes | unchanged | KP-161, KP-166 |

**Status tones**: six fixed meanings, each a word on an opaque ground so a pill reads the same on any row: *Waiting* (raised, untouched), *In progress*, *Needs you* (stopped, waiting on a person), *Done*, *Problem*, *Closed* (cancelled, switched off). Light ratios 4.72 to 8.19; dark 5.19 to 7.47. Colour never stands alone: a status always has a word, an error always an icon and a sentence. The Material colour scheme is pinned in full in both modes, so no switch, chip or date picker shows an unnamed or purple-grey colour (DS1 item 22). Ten values are new; where they are declared so the contrast check measures them is **D2-Q2**. Resolves G01-P34, G01-P40, G02-P4, G02-P5, G05-P11, G06-P29, G10-P60.

### 3.2 Type, spacing, corners, depth

- **Two fonts by job** (bundled, no new weight): Montserrat for things you act on or look up (titles, buttons, column headings, big figures, record numbers); Nunito for things you read (body, cells, labels, messages). **Nine sizes from 11 to 24 px** replace 28 hand-typed sizes; body 14 px; nothing below 11 px (one use, the bell count); statuses and table headings rise from 8.5 and 9 px to 12 px; typed text 16 px on phones. **Sentence case everywhere**, except text a test, a rule rig or `check_glossary` pins in capitals (KP-069, KP-085, KP-090, KP-093, KP-094, KP-116, KP-127, KP-149): those strings keep their exact case and words, and get their weight from the type scale. The four test-pinned KPI labels (KP-017) change case only together with their test in the same commit (D2 §2.2). Hierarchy by weight and colour, not capitals (138 labels typed in capitals today, DS2 item 15). Money in tables is Nunito (its digits are already fixed-width, measured from the bundled files); KPI figures and the reference chip are Montserrat with tabular figures. Resolves G01-P34, G02-P6, G02-P21, G05-P11, G06-P29, G07-P81, G10-P60, G14-P14.
- **One spacing ruler**: today's `AppSpace` steps 2 to 48 px, not renamed (the density check reads the names). Page margin 24 px (16 on a phone). Controls 36 px on a computer, 44 px on a phone; table rows 40 px.
- **Three corners**: 8 for things you press or type in, 12 for things that float, 16 for containers.
- **One depth rule**: things on the page have a fine border and no shadow; things above it (menus, sheets, dialogs, toasts) have a soft shadow; in dark mode floating layers step one shade lighter. Borders are 1 px, 2 px for focus, 3 px for a selection edge.

### 3.3 Motion

Motion only says "your click landed" or "this came from there": 110 to 200 ms, strong ease-out, exits faster than entrances, nothing grows from zero, buttons shrink to 97% when pressed. **Never animated:** keyboard actions, page changes, re-sorts, numbers. Under reduced motion (`ConsoleMotion.reduced`): no sliding, growing or press scale, a 110 ms fade only, a still skeleton. Because `check_motion` skips the console today, every batch that adds motion also has a widget test that pumps its parts with `MediaQuery(disableAnimations: true)` and finds no scale or slide transition. Check 8 adds one 390 px picture per screen with reduced motion emulated. Both remain until D2-Q4 (b) is approved. The console's own reduced-motion helper does not use the public site's switch, which reports "reduced" for everyone today (DS1 item 20). The skeleton keeps today's pulse (KP-170).

### 3.4 Widths

**Four widths for the whole console** (replacing about ten numbers today): phone below 600 px (cards, full-screen sheets, bottom main button, 44 px controls) · tablet 600 to 979 (menu as a drawer, tables, side sheets) · laptop 980 to 1199 (rail inline) · desktop 1200 and up (peek beside the list). The drawer test at 960 px holds (KP-157); `dialogWidth` keeps its clamp (KP-169). Resolves G01-P39, G04-P21, G05-P9.

### 3.5 Icons and characters

Material icons only (outlined; filled for the active state), sizes 16, 20 and 24, every icon-only button named in a tooltip and for screen readers. Allowed in copy: `› ‹ – — · • … × ≈ ≤ ≥ ±` and curly quotes; **never** an arrow character (U+2192 and friends), ticks, crosses, stars, warning signs, the rupee sign ("Rs" or "PKR") or emoji (`check_glyphs`). The Urdu option label stays exactly as it is.

### 3.6 The 22 shared parts

Every part has the same states (default, hover, keyboard focus, pressed, disabled **always with its reason**, loading that holds its size and shows elapsed seconds after 2 s, error) and **renders inside itself the Material widget the tests look for**, so the ~60 pinned labels and widget types keep working and tests change only where words change on purpose (GR §3.4).

| Part | What it does | Main problems it resolves |
|---|---|---|
| Button | navy for the one main action; outlined; quiet; red only in a destructive confirm; labels are a verb and a thing; waits for the server on money, numbers and statuses so nothing is double-saved | G04-P17, G05-P1, G05-P2, G05-P47, G05-P55, G06-P11, G07-P42 |
| Icon button | a name is required, so an unnamed icon cannot be written; more than four on a row become "More actions" | G06-P75, G07-P52, G08-P39, G08-P43, G09-P28, G10-P35, G11-P25, G11-P55, G13-P39 |
| Text field | label above, stays visible; checked on leaving the box, all at once on Save with a banner counting what to fix; only rules the save code already has (new required fields are BF-136) | G01-P16, G05-P28, G06-P58, G10-P12 |
| Select, searchable select, choice cards | never pre-selects; "Choose…" until chosen; searchable over 7 options | G04-P30, G06-P74, G08-P20, G10-P4 |
| Date field | type or pick; one format, "21 Aug 2026"; a date never set says "Not set" (BF-104) | G08-P55, G12-P16 |
| **Money, percent and count box** | shows under the box the number that will be saved ("Will be saved as Rs 85,000"); if that is not what was typed, Save stops and says why; blank is never 0. What it *accepts* is BF-18; until then it only stops misreads (D3-Q6) | the 27 misread-number problems, 10 of them blockers (AUDIT §6), with BF-18, BF-19, BF-20 |
| Table | scrolls down with its headings fixed; no sideways scroll on a laptop (low-priority columns hide); row actions sized to content; built-in loading, empty and error; everything the tests pin kept | G04-P1, G04-P2, G04-P3, G04-P28, G05-P23, G02-P24, G10-P49, G11-P22 |
| List as cards | the same table, below 600 px, three lines per card | G04-P21, G12-P12 |
| Card and detail list | one card instead of three recipes and 136 hand-drawn boxes; takes no colour arguments, so dark mode cannot break it | G02-P4 |
| Status pill | a word in a soft pill from the six tones; display only; the stored or sent value never changes | G02-P32, G05-P11, G06-P29, G07-P54, G09-P6 |
| KPI strip | one strip of segments, each a saved view; a grey bar while loading, never "0"; "of the newest 300" where true | G02-P1, G02-P5, G02-P6, G04-P7, G04-P21 |
| Filter bar | one search box per page, chips that show their value, "Clear filters"; filters survive tab switches | G04-P61, G05-P13, G05-P14, G11-P9 |
| Tabs | sentence case, never nested, each with an address | G02-P35, G04-P23 |
| Page header | title, one-line description, one main button, "More" | G05-P7, G11-P9, G12-P12 |
| Dialog, side sheet, full-screen sheet | three sizes instead of 19 widths; a click outside never discards typing; results shown inside | G03-P4, G03-P27, G05-P32, G05-P46, G06-P5, G06-P6, G10-P12, G10-P58, G12-P6 |
| Confirm before damage | names the record and the consequence; the safe button has focus; the red button is named for the action; "Undo" instead of a question where undo is real; a navy confirm before a number is issued | G03-P6, G03-P7, G03-P8, G04-P6, G04-P30, G09-P2, G14-P3, G14-P44 |
| Toast and the guarded action | every action answers: progress, then a short result or a failure; the failure shows plain words from a code-to-words map **above** the code and the message exactly as received, and the gateway job id where there is one (KP-060, KP-100), all visible without opening anything; shown above any open window; a bare `Failed: $e` is replaced by these words plus the received text, never dropped | G02-P48, G04-P52, G05-P53, G06-P38, G07-P50, G08-P5, G08-P47, G10-P15, G12-P2, G13-P27, G14-P2 |
| Inline banner | stays at the top until the situation changes (draft to restore, sample data, a job still running with seconds) | G02-P30, G04-P44, G06-P15 |
| Empty, error and no-access states | "No quotations yet" and "Your filters hide every quotation" differ; "Couldn't load" with Try again never pretends to be empty | G04-P13, G05-P15, G06-P42, G06-P71, G06-P85, G08-P21, G10-P16, G12-P1, G12-P9, G13-P11, G13-P12, G14-P4 |
| Skeleton | four shapes (table, cards, detail, KPI); a form opened from a saved record stays locked until its data is there | G02-P1, G03-P22, G05-P60, G10-P8 |
| Pager | "1–50 of 312"; "Showing the newest 300 · Load older" where only a window loads | G02-P7 |
| Reference chip | every number as issued, one-click Copy; never reformatted | G04-P30 |

How the kept quotation features sit on these parts is D2 §3.23 (and section 7.2 below).

### 3.7 One kit, the guards and the size budget

- **One kit**: the unused "Mavens Live" classes are deleted; the older kit's working parts are upgraded in place; screens move family by family, each home-made copy deleted as its replacement lands (D2 §4). Not touched: `tokens.dart` and `typography.dart` (owner-locked; the only exception is D2-Q2 route (a), which adds a block and changes no existing line), the seven PDF files, the lines that make document numbers, `admin_providers.dart` (voucher money rules).
- **Guards**: every check green today stays green. `check_toolbars` and `check_dialog_actions` read text and cannot see the new parts, so no part lays out buttons in a Row with a Spacer and every batch is checked by eye at 390 px; **D2-Q4** asks for two small check extensions: `check_toolbars` learns the new button names, and `check_motion`, which skips the console today, starts covering it and accepts `ConsoleMotion.reduced` (an extension, never a loosening). The ten new colours are added to `check_contrast` in the same commit (D2-Q2). Density markers live inside the parts that need generous padding. Status words written to suppliers' sheets stay literal (`check_glossary`); no field stops being shown without asking (`check_deadfields`).
- **Size**: the first file every visitor downloads, `main.dart.js.br`, is 1,007,011 of 1,050,000 bytes (BL). **All v2 code goes into the console's own part, which loads only at `/admin`; the first file must not grow by a byte.** If D2-Q2 (a) puts the ten new colours in `tokens.dart`, batch 0.2 measures `main.dart.js.br` before and after that block alone. If it grows at all, the block is withdrawn and route (b) (the console's own token file, added to the check) is used instead. The first file shrinks a little in batch 56 (if PQ-4 allows it). The console part is 394,518 bytes with no budget; **D2-Q3** proposes a budget at today's size, lowered after each trim and never raised, with a written allowance of at most 20 KB during batches 0.3 and 0.4, which only shrinks after that and is paid back (the console part back at or below 394,518 B) by the end of the last screen batch (D2 §5.8, "by the end of step 5"); if a batch cannot keep within the remaining allowance, the batches are reordered so each upgrade deletes before it adds. Target end state: at or below 394,518 B. D2 estimates −8 KB to +10 KB; the upper half of that range would miss the target, so batch 56 is not done until it is met, and any batch that ends above its budget is not done. Measured after every batch. No new package, font, weight or illustration.

### 3.8 Where the drafts disagreed, and what this plan decides

| Topic | D1 | D2 | D3 | Decided here, and why |
|---|---|---|---|---|
| Widths | 600 / 840 / 1200, a 72 px icon rail from 840 | 600 / 980 / 1200, drawer below 980 | followed D1 on G01-S14 | **D2's 600 / 980 / 1200**: one width set lives in the design system, and staff keep today's 980 switch; the collapsed icon rail stays the person's own toggle (G01-S14), now remembered (G01-P15). |
| KPI strip on a phone | one row that scrolls sideways | two-column grid | grid | **Grid**: a sideways strip hides tiles and pushes the list off screen (G04-P21). |
| Quotation row actions on a phone card | Print and Duplicate under "More" if the owner agrees (N5) | all five one tap away | D2 | **D2**: KP-018 is kept without a question; N5 is withdrawn unless batch 1's 390 px pictures show the icons do not fit. |
| A row click below 1200 px | opens the record page | peeks (a pinned bottom sheet) | peek | **Peek everywhere**, with "Open" as its main button: it is pinned by a test and an earlier owner decision (GR §5). |
| Actions a person may not use | greyed with the reason | disabled always with a reason | asked | **D3-Q4**, asked once, because the console's standing rule is "hidden" (GR §5.1). |
| Dark mode | N12, open | D2-Q1, finish | finish | **One question (D2-Q1 = N12)**, recommendation finish: the switch is on the keep list (KP-161). |
| Order of work | navigation batches on their own | shell after the sales screens | shell right after quotations | **D3**: Home's tiles and every Related link need addresses first. |
| Safety repairs | not covered | money box "interim mode" | S1 to S5; listed after 0.4 in its table but run before 0.2 in its text | **Run S1 to S5 straight after batch 0.1**, in today's look: they need only the before pictures and they stop money being lost every day; their logic is reused by batch 0.4. |
| What holds the sidebar batch | N1 and BF-53 | — | N1 only | **N1 only**: gates do not change whatever BF-53 says; BF-53 shapes only the permission editor (batch 50). |
| Where new colours are declared | — | (a) a new block in `tokens.dart` | (a) | **(a), as a question (D2-Q2)**: one file stays the contrast check's only source with no tool change; GR's default (a console-only file) remains option (b). |
| Number of owner questions | — | — | 144, and BF-145 to BF-159 "not yet placed" | **160**: the 15 from the catalogue and campaign studies are placed in batches 14, 18 and 42 to 49 (section 4.9, section 9.6), and BF-160, from the procurement study, in batch 24 (section 4.10, section 9.6). |
| Website catalogue and campaigns | left open until FD and FE | — | completed from FD and FE | **D3, extended**: every FD and FE problem is placed (section 4.9). |

---

## 4. What each screen becomes

**In plain words.** All 369 screens, dialogs and panels, section by section in the new sidebar order. Each becomes one of 25 patterns, so the same job looks and answers the same way everywhere. Every table below is generated from [D3-screens.json](plan/D3-screens.json) (the same data as D3 §1): *Becomes* is the pattern, *Main button* the one primary action ("label kept" marks words the tests pin), *Problems resolved* every audit problem filed against that screen (blockers in bold; all 855 problems appear exactly once), *Waits for* an owner answer that shapes it, *Batch* the screen batch with the earlier safety batch in brackets. Each screen's loading, empty, error and success states and its phone layout are in D3 §1 and the JSON; where a row says nothing, the pattern's defaults below apply.

**Rules every screen follows** (section 2.1 and D2 §3.0): one main button; every number, status and button explains itself in business words; anything that cannot be undone asks first and names the record; every action answers with progress, then a result or a reason; loading is a skeleton, never a blank or a confident 0; a list emptied by filters says so; nothing scrolls sideways on a phone except inside a table; the words the tests pin are kept word for word.

### 4.0 The 25 patterns

| Code | Pattern | In plain words | Screens |
|---|---|---|---|
| P1 | Front door page | one calm page before the console opens: one launch screen for every wait, one sentence for every failure, Sign out on all of them | 11 |
| P2 | Console frame | rail, top bar, drawer, account menu; every page an address | 7 |
| P3 | List page | page header, KPI strip where one exists, one search with chips, the shared table; cards and a bottom main button on a phone | 39 |
| P4 | Record page | number chip, status word, one main button by stage, Related strip, "More" with destructive items last | 7 |
| P5 | Section card | a titled card of facts inside a record, a peek or Home; loads and fails on its own | 43 |
| P6 | Form sheet | side panel on a computer, full screen on a phone; mistakes under the box; result inside; leave check | 37 |
| P7 | Small dialog | a question or up to three fields; failure stays inside | 28 |
| P8 | Confirm before damage, or before a number is issued | names the record and the consequence; safe button focused; red button named for the action; navy when a number will be created | 38 |
| P9 | Menu | one action per line, dangerous ones last and red, each answering with a toast | 10 |
| P10 | KPI strip | segments that filter the list; grey bar while loading | 7 |
| P11 | Inline banner or result | stays until the situation changes | 16 |
| P12 | Settings page | named sections with addresses; nothing saveable until stored values load; one sticky "N unsaved changes" bar | 24 |
| P13 | Report view | dates on top, Refresh, table, one export; every figure says where it comes from | 12 |
| P14 | Guided sequence | numbered steps, each showing its result before the next | 10 |
| P15 | Quotation builder | its own page, step rail and autosave kept; new result panel at the top, leave check, address | 4 |
| P16 | Builder step | line cards, money and count boxes that read back, the rate picker | 10 |
| P17 | Picker | the Material calendar behind a date box you can type in; the browser's file window with its file type named | 12 |
| P18 | Document viewer | any stored file opens in a new tab and downloads, PDFs included | 5 |
| P19 | Calendar | bookings by date; chip colours are the status tones and match the legend | 5 |
| P20 | Activity timeline | date with year, what, who; "Showing the latest 40 · Show earlier" | 4 |
| P21 | Design-system part | becomes or is drawn by a shared part | 23 |
| P22 | Sub-pages | one row of tabs, each with an address | 9 |
| P23 | Status words | the pill from the fixed table | 2 |
| P24 | Empty or no-access state | says why and what to do; never a permission key | 5 |
| P25 | Home | "Needs you today" by role; every tile and row opens its list | 1 |

Default states per pattern (loading, empty, error, done, phone) are in D3 §1.0.

### 4.1 Console frame


#### Console frame (sign-in, rail, top bar, alerts) · 24 screens

Front door (G01-S1 to S11) becomes one family of pages (P1). The frame (G01-S12 to S18) follows D1 §2.2 to §2.4: addresses on /admin with no server change, the console's own Back and Forward arrows removed in favour of the browser's, Find in the top bar, personal items in the account menu. The navy "Quotation" shortcut (G03-S2) is kept; D1 did not place it, so this plan puts it beside Find.

*24 screens; resolves 49 problems (1 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G01-S1 | Opening the MavensFly console… | P1 Front door page | none (waits, then opens the console) | none | none | 8 |
| G01-S2 | The console failed to load | P1 Front door page | Try again | none | none | 8 |
| G01-S3 | The console failed to render | P1 Front door page | Try again | G01-P22 | none | 8 |
| G01-S4 | Connecting to the backend… / Could not reach the backend | P1 Front door page | Try again | G01-P21 | none | 8 |
| G01-S5 | Session check (bare spinner) / Auth error | P1 Front door page | Sign in again | none | none | 8 |
| G01-S6 | Sign in | P1 Front door page | Sign in | G01-P16, G01-P17, G01-P18, G01-P35 | none | 8 |
| G01-S7 | STAFF PORTAL (left panel of Sign in) | P1 Front door page | none (brand panel beside the sign-in form) | none | none | 8 |
| G01-S8 | Set your own password | P1 Front door page | Save & Continue (label kept) | G01-P2, G01-P19, G01-P20 | none | 8 |
| G01-S9 | Checking your access… | P1 Front door page | none (waits) | G01-P23 | none | 8 |
| G01-S10 | Could not check your access | P1 Front door page | Try again · Sign out | **G01-P1**, G01-P38 | BF-51 | 8 (S5) |
| G01-S11 | Awaiting access | P1 Front door page | Sign out | G01-P10 | none | 8 |
| G01-S12 | Console frame (rail + top bar + the selected section) | P2 Console frame | none (the frame around every page) | G01-P6, G01-P7 | none | 9 |
| G01-S13 | CONSOLE (navigation rail, expanded) | P2 Console frame | none (navigation) | G01-P11, G01-P12, G01-P13, G01-P43 | none | 10 |
| G01-S14 | Collapsed icon rail and 'Collapse' toggle | P2 Console frame | Collapse / Expand menu | G01-P14, G01-P15 | none | 10 |
| G01-S15 | Navigation drawer (phone and tablet) | P2 Console frame | none (drawer) | none | none | 10 |
| G01-S16 | Signed-in person card (foot of the rail) | P2 Console frame | none (moves into the account chip and drawer foot) | G01-P31 | none | 10 |
| G01-S17 | Top bar (back / forward, group › section title, date, bell,… | P2 Console frame | none (holds Find, alerts and the account chip) | G01-P8, G01-P9, G01-P24, G01-P32, G01-P33, G01-P34, G01-P39, G01-P40 | none | 9 |
| G01-S18 | Account menu | P9 Menu | Sign out | G01-P29, G01-P30 | none | 9 |
| G01-S19 | Notifications | P6 Form sheet | Mark all read | G01-P3, G01-P4, G01-P5, G01-P25, G01-P26, G01-P36, G01-P37, G01-P41 | none | 12 |
| G01-S20 | My notifications | P6 Form sheet | Save | G01-P27, G01-P28 | none | 12 |
| G01-S21 | Cannot reach the database (red banner) | P11 Inline banner or result | Reload now | G01-P42 | none | 9 |
| G02-S20 | Connection warning banner ('Cannot reach the database…') | P11 Inline banner or result | Reload now | G02-P30, G02-P31 | none | 9 |
| G03-S2 | Quotation (navy shortcut button) | P2 Console frame | New quotation (the navy shortcut, kept) | none | none | 9 |
| G07-S19 | My notifications | P6 Form sheet | Save | G07-P88, G07-P89, G07-P90, G07-P95 | BF-109 | 12 |

### 4.2 Home


#### Home (today: Dashboard) · 12 screens

One Home page (P25) with role blocks. The dashboard widgets that other screens reuse (G02-S11 to S15) are listed under Shared parts and become design-system parts in batch 0.3.

*12 screens; resolves 22 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G02-S1 | Dashboard | P25 Home | by role: New quotation · Add booking · New request · Record a transac… | G02-P10, G02-P11, G02-P48 | none | 13 |
| G02-S2 | Greeting banner ('Good morning, <first name>') | P11 Inline banner or result | none (greeting and date; owner-only 'Sync website content' moves unde… | G02-P2, G02-P3, G02-P12, G02-P19, G02-P21, G02-P46 | none | 13 |
| G02-S3 | Leads Pulse | P5 Section card | none (tiles open Enquiries with that view) | G02-P9, G02-P15 | BF-111 | 13 |
| G02-S4 | Pipeline & Payments | P5 Section card | none (tiles open their lists) | G02-P7, G02-P20 | none | 13 |
| G02-S5 | Procurement Pulse | P5 Section card | none (tiles open Supplier requests with that view) | G02-P13 | none | 13 |
| G02-S6 | Accounts Pulse | P5 Section card | none (tiles open Money overview) | G02-P1, G02-P18, G02-P45 | BF-54 | 13 |
| G02-S7 | Staff performance | P5 Section card | none | G02-P47 | none | 13 |
| G02-S8 | Campaign & source performance | P5 Section card | none | G02-P14 | none | 13 |
| G02-S9 | Follow-ups due | P5 Section card | View all follow-ups | G02-P8, G02-P17 | BF-110 | 13 |
| G02-S10 | Daily work report | P5 Section card | none | G02-P16 | BF-61 | 13 |
| G02-S15 | Dashboard empty state (_DashboardEmpty) | P24 Empty or no-access state | n/a (becomes the shared empty state, D2 3.19) | none | none | 0.3 |
| G02-S30 | KPI row (_KpiWrap) | P10 KPI strip | none | none | none | 13 |

### 4.3 Sales


#### Quotations · 43 screens

Three sub-pages: Quotations, Bookings and vouchers, Rates (no second tab bar). The builder keeps its own page, step rail and autosave; its changes are split into three batches (frame, line steps, last steps) so each can be checked on its own. Every label the tests pin stays word for word. Which quotation server answers, the new engine or the old Google Sheets one, is set on the live server and cannot be read from the code (AUDIT §5.1). No screen here depends on it: each shows what the server returns and claims nothing the server did not send (the voucher PDF in batch 2, the SAMPLE rate rows in batches 3 and 6, the booking number in batch 7; section 4.10).

*43 screens; resolves 106 problems (8 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G03-S1 | Quotations (tabs: QUOTATIONS / BOOKINGS & VOUCHERS / MASTER… | P22 Sub-pages | none (sub-pages: Quotations · Bookings and vouchers · Rates) | G03-P41 | none | 1 |
| G03-S3 | New quotation — what are you quoting? | P7 Small dialog | Continue | G03-P27, G03-P34 | none | 4 |
| G03-S4 | Who is this quotation for? | P7 Small dialog | Create draft & open builder (label kept) | G03-P18, G03-P33, G03-P42, G03-P45 | none | 4 |
| G03-S5 | New quotation — <service>  /  <MFLY number> — <service> (th… | P15 Quotation builder | Next on every step; Save quotation on the last (labels kept) | **G03-P4**, G03-P40 | none | 5 (S1) |
| G03-S6 | Quotation actions (three-dot menu in the builder's top bar) | P9 Menu | none (Quotation actions menu) | G03-P5 | none | 5 |
| G03-S7 | Step rail (numbered steps with the validity indicator) | P15 Quotation builder | none (the step rail, kept as the validity indicator) | G03-P30, G03-P31 | none | 5 |
| G03-S8 | You have an autosaved draft for <customer> … (restore banne… | P11 Inline banner or result | Restore draft (label kept) | **G03-P3**, G03-P7, G03-P28, G03-P48 | BF-68 | 5 (S1) |
| G03-S9 | Saved-quotation load banner (loading bar / could not load /… | P11 Inline banner or result | none | G03-P22, G03-P23 | none | 5 |
| G03-S10 | Type & customer (step 1) | P16 Builder step | Next | G03-P12, G03-P15, G03-P35, G03-P36, G03-P44, G03-P50 | BF-07 | 6 |
| G03-S11 | Hotels (step: Hotel lines) | P16 Builder step | Next | G03-P6, G03-P10, G03-P29 | none | 6 |
| G03-S12 | Visas (step: Visa lines) | P16 Builder step | Next | G03-P39 | none | 6 |
| G03-S13 | Transport & Ziyarat (step) | P16 Builder step | Next | none | none | 6 |
| G03-S14 | Flights / Tours / Other (step) | P16 Builder step | Next | G03-P49 | none | 6 |
| G03-S15 | Price summary (step) | P16 Builder step | Next | G03-P11, G03-P16, G03-P26, G03-P47 | none | 7 |
| G03-S16 | Payments & review (last step) | P16 Builder step | Save quotation (label kept) | **G03-P2**, G03-P13, G03-P19, G03-P37, G03-P46 | none | 7 (S1) |
| G03-S17 | Proforma theme and Document language (pickers on the last s… | P16 Builder step | none (theme and language as choice cards) | G03-P43 | none | 7 |
| G03-S18 | Readiness check (checklist card on the last step) | P16 Builder step | none (readiness checklist) | G03-P17, G03-P32 | none | 7 |
| G03-S19 | Change status (on the last step) | P8 Confirm before damage or before a number is issued | Update status (label kept) | G03-P8 | BF-82 | 7 |
| G03-S20 | Save PDF to Drive and stored-PDF actions (on the last step) | P16 Builder step | Save PDF to Drive (label kept) | G03-P38 | none | 7 |
| G03-S21 | Sticky action bar (bottom of the builder) | P15 Quotation builder | Next / Save quotation | **G03-P1** | BF-01 | 5 (S1) |
| G03-S22 | Document (drop-down in the action bar, tooltip 'Document ac… | P9 Menu | none (Document menu) | G03-P20, G03-P21 | none | 7 |
| G03-S23 | Date picker (Material calendar) | P17 Picker | OK | none | none | 0.2 |
| G03-S24 | Pick from masters (rate picker on every line card) | P21 Design-system part | none (rate picker becomes a searchable select) | G03-P9, G03-P14, G03-P24 | none | 6 |
| G03-S25 | Autosave chip ('Autosave on' / 'Autosaved 14:32') | P15 Quotation builder | none (autosave line 'Autosave on' / 'Autosaved 14:32', kept) | G03-P25 | none | 5 |
| G03-S26 | Masters could not load (…). You can still type each line by… | P11 Inline banner or result | none | none | none | 5 |
| G03-S27 | Save result box ('Not saved. …' with 'Retry save with the S… | P11 Inline banner or result | Retry save with the SAME number (label kept) | none | none | 5 |
| G04-S1 | Quotations | P3 List page | New quotation | **G04-P1**, G04-P4, G04-P10, G04-P11, G04-P13, G04-P16, G04-P21, G04-P22, G04-P57, G04-P61, G04-P63 | BF-58 | 1 (S1) |
| G04-S2 | KPI strip (Drafts / Sent to customer / Confirmed / Follow-u… | P10 KPI strip | none (four saved views, KP-017) | G04-P7, G04-P8, G04-P9 | BF-89 | 1 |
| G04-S3 | Continue where you left off | P5 Section card | Continue building (label kept) | G04-P6 | none | 1 |
| G04-S4 | Numbering notice ('Numbers are issued by the web app on sav… | P11 Inline banner or result | none | G04-P15 | none | 1 |
| G04-S5 | Quotation row actions (Open / Edit, Download PDF, Print PDF… | P21 Design-system part | Open / Edit (label kept, secondary style) | G04-P3, **G04-P5**, G04-P14, G04-P17, G04-P18, G04-P19, G04-P20, G04-P58 | BF-49, BF-68 | 1 (S1) |
| G04-S6 | More actions (Preview PDF / Copy link / Email) | P9 Menu | none (More actions: Preview PDF, Copy link, Email) | none | none | 1 |
| G04-S7 | Bookings & vouchers | P3 List page | Issue voucher | G04-P23, G04-P40 | none | 2 |
| G04-S8 | CONFIRMED BOOKINGS | P3 List page | Issue voucher | **G04-P2**, G04-P12, G04-P24, G04-P25, G04-P26, G04-P27, G04-P28 | none | 2 (S1) |
| G04-S9 | VOUCHERS | P6 Form sheet | Issue voucher (label kept) | G04-P30, G04-P31, G04-P34, G04-P35, G04-P36, G04-P37, G04-P59, G04-P60 | BF-08, BF-87, BF-100 | 2 |
| G04-S10 | Pick a confirmed quotation (voucher picker) | P21 Design-system part | none (voucher picker as a free searchable select) | G04-P32, G04-P33, G04-P62 | none | 2 |
| G04-S11 | Issued this session | P5 Section card | none | **G04-P29**, G04-P38, G04-P39 | BF-100 | 2 (S1) |
| G04-S12 | Rate masters | P22 Sub-pages | none (read-only; rates are changed in the Google Sheets workbook, BF-… | G04-P43 | none | 3 |
| G04-S13 | HOTEL / VISA / TRANSPORT + ZIYARAT / SERVICE CATALOG (rate… | P3 List page | none | G04-P41, G04-P44, G04-P45, G04-P46 | none | 3 |
| G04-S14 | QUOTATION TYPES | P3 List page | none | G04-P47 | none | 3 |
| G04-S15 | RATE CHANGE LOG | P20 Activity timeline | none | G04-P42 | none | 3 |
| G04-S16 | Masters are admin-only | P24 Empty or no-access state | none | G04-P48 | D3-Q4 | 3 |
| G04-S22 | Sample rows notice ('Sample rows for now — the live masters… | P11 Inline banner or result | none | G04-P64 | none | 3 |

#### Enquiries (today: Leads & CRM) · 19 screens

A list page and, new, an enquiry record page in place of the large pop-up. Each field on the record saves in place and answers, which ends the silent saves (G12-P2, G12-P20). "Create quotation" is its main button (D1 §4.1 step 1). Renaming "Lead" to "Enquiry" waits for N1; pinned labels such as "Add Lead" stay until then.

*19 screens; resolves 28 problems (2 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G12-S1 | Leads & CRM | P3 List page | New lead (word 'enquiry' per N1) | G12-P12, G12-P35, G12-P52 | none | 14 |
| G12-S2 | Leads KPI strip (Today's leads, New / untouched, Follow-ups… | P10 KPI strip | none (six saved views, KP-124) | G12-P26 | none | 14 |
| G12-S3 | Leads filter bar and 'Select all in view' row | P21 Design-system part | none (filter bar) | G12-P7, G12-P8 | none | 14 |
| G12-S4 | Leads table (with quick-view peek) | P3 List page | none | G12-P24, G12-P51, G12-P53 | none | 14 |
| G12-S5 | Bulk action bar (Assign department, Assign staff, Set statu… | P9 Menu | none (bulk actions bar) | G12-P21 | none | 14 |
| G12-S6 | Assign selection to department | P7 Small dialog | Assign | G12-P48 | none | 14 |
| G12-S7 | Assign selection to staff member | P7 Small dialog | Assign | G12-P47 | none | 14 |
| G12-S8 | Set status for selection | P7 Small dialog | Set status | G12-P9 | none | 14 |
| G12-S9 | Delete N leads? | P8 Confirm before damage or before a number is issued | Delete N (label kept) | none | none | 14 |
| G12-S10 | New Lead | P6 Form sheet | Add Lead (label kept until N1) | G12-P32, G12-P33, G12-P49 | none | 14 |
| G12-S11 | Import Leads | P14 Guided sequence | Choose file | G12-P34 | none | 14 |
| G12-S12 | Lead detail (customer name as title, 'booking'/'inquiry' pi… | P4 Record page | Create quotation | **G12-P2**, G12-P3, G12-P27, G12-P28, G12-P45, G12-P50 | BF-118 | 15 (S2) |
| G12-S13 | Receipt image viewer | P18 Document viewer | Download | none | none | 15 |
| G12-S14 | Customer documents | P5 Section card | none | G12-P40, G12-P41 | none | 15 |
| G12-S15 | Convert to booking (opens the New Booking form prefilled) | P6 Form sheet | Convert to booking (label kept) | G12-P42 | BF-86 | 15 |
| G12-S16 | CUSTOMER REQUIREMENTS / DEAL VALUE (PKR) / FINAL RESULT inl… | P5 Section card | Save (per field) | **G12-P20** | none | 15 (S2) |
| G12-S17 | Delete lead? | P8 Confirm before damage or before a number is issued | Delete | G12-P46 | none | 15 |
| G12-S29 | Set follow-up date picker | P17 Picker | OK | none | none | 0.2 |
| G12-S30 | Document image zoom view | P18 Document viewer | none | none | none | 15 |

#### Invoices and receipts · 7 screens

List page, invoice record page and the invoice form (the form is listed under Shared parts, G11-S8). "Mark paid › receipt" keeps today's full-balance rule and says so until BF-24. For staff outside Accounts it always fails today, by the rules in the repository (FA F31): until D3-Q4 and BF-54 decide whether they see it hidden or greyed, a refusal says in plain words that only Accounts can record a payment in the books and that nothing was recorded, instead of the raw error; Accounts then records it from the "Not yet in the books" list if BF-22 allows that list.

*7 screens; resolves 14 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G11-S1 | Invoices & Receipts | P3 List page | New invoice | G11-P9, G11-P10, G11-P11, G11-P12, G11-P20, G11-P21, G11-P22, G11-P63 | BF-57 | 16 |
| G11-S2 | Delete invoice <number>? / Delete receipt <number>? | P8 Confirm before damage or before a number is issued | Delete | G11-P27 | none | 16 |
| G11-S3 | Invoice quick view (peek) | P5 Section card | Open | none | none | 16 |
| G11-S4 | Invoice / Official Receipt | P4 Record page | Mark paid › receipt (label kept; reads 'Receive the full balance' unt… | G11-P16, G11-P19 | BF-24 | 16 |
| G11-S5 | Payment received via | P7 Small dialog | none | G11-P26 | BF-24 | 16 |
| G11-S6 | Cancel <number>? | P8 Confirm before damage or before a number is issued | Cancel invoice | G11-P17 | BF-27 | 16 |
| G11-S7 | Delete <number>? | P8 Confirm before damage or before a number is issued | Delete | G11-P18 | none | 16 |

#### Sales reports (today: CRM Insights) · 4 screens

A read-only report page: the four 13-column tables become the shared table with readable headings; every figure says what it counts (BF-112).

*4 screens; resolves 8 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G02-S16 | CRM Insights | P13 Report view | none (Export under More) | G02-P28, G02-P29 | none | 18 |
| G02-S17 | CRM Insights KPI cards | P10 KPI strip | none | G02-P23, G02-P27 | none | 18 |
| G02-S18 | Campaign performance / Source performance / Department perf… | P13 Report view | none | G02-P24, G02-P25, G02-P26 | none | 18 |
| G02-S19 | TEAM ACTIVITY — TODAY | P20 Activity timeline | none | G02-P22 | none | 18 |

### 4.4 Operations


#### Bookings (today: Booking CRM) · 38 screens

List page with its nine tiles and deep search kept, a calendar view, and a booking record page in place of the 760 px pop-up. Cost and margin stay hidden from people without accounts.costing, and a hidden cost is still carried through an edit (KP-047).

*38 screens; resolves 105 problems (10 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G08-S1 | Booking CRM | P3 List page | Add booking | G08-P9, G08-P16, G08-P23, G08-P24, G08-P26 | BF-54 | 19 |
| G08-S2 | Morning board tiles (DEPARTING TODAY, TOMORROW, OVERDUE TAS… | P10 KPI strip | none (nine saved views, KP-033) | G08-P10, G08-P12, G08-P25, G08-P30 | none | 19 |
| G08-S3 | Filter row (View, Service, Status, Payment, Travel) | P21 Design-system part | none (filter bar) | G08-P11, G08-P17, G08-P22 | none | 19 |
| G08-S4 | Bookings table (search 'Booking, customer, PNR, invoice…',… | P3 List page | none | G08-P13, G08-P14, G08-P15, G08-P21, G08-P27, G08-P29 | none | 19 |
| G08-S5 | Quick view | P5 Section card | Open | G08-P28 | none | 19 |
| G08-S6 | Booking detail (title is the customer name, with booking nu… | P4 Record page | by stage: Raise invoice when none exists · status control once BF-84… | **G08-P1**, G08-P31 | BF-84 | 20 |
| G08-S7 | Booking detail — loading / 'That booking could not be loade… | P4 Record page | Back to Bookings | G08-P47 | none | 20 |
| G08-S8 | Alert lines at the top of a booking, with 'Mark refund paid' | P11 Inline banner or result | Mark refund paid (label kept) | none | none | 20 |
| G08-S9 | MONEY | P5 Section card | Raise invoice | **G08-P2**, G08-P35 | BF-31 | 20 |
| G08-S10 | SERVICES | P5 Section card | Add service | G08-P33, G08-P38, G08-P39, G08-P57 | BF-85 | 20 |
| G08-S11 | WORK | P5 Section card | none (checklist) | G08-P7, G08-P34 | none | 20 |
| G08-S12 | Task menu 'Change state' (Pending, Blocked, Completed, Not… | P9 Menu | none | G08-P45 | none | 20 |
| G08-S13 | Why is this not required? | P7 Small dialog | Mark not required (label kept) | G08-P44 | none | 20 |
| G08-S14 | CUSTOMER & LINKS | P5 Section card | none ('Edit customer' and 'Reassign' wait for N6) | G08-P32, G08-P46 | none | 20 |
| G08-S15 | HISTORY | P20 Activity timeline | none | G08-P36, G08-P37, G08-P62 | none | 20 |
| G08-S16 | Refund handed back? | P8 Confirm before damage or before a number is issued | Mark paid | none | none | 20 |
| G08-S17 | Cancel this booking? | P8 Confirm before damage or before a number is issued | Cancel booking | **G08-P3**, **G08-P6**, G08-P40 | BF-18, BF-32, BF-54 | 22 (S2) |
| G08-S18 | Add a service / Edit <service, in lower case> (e.g. 'Edit a… | P6 Form sheet | Save | **G08-P4**, **G08-P5**, G08-P18, G08-P19, **G08-P20**, G08-P41, G08-P43, G08-P56 | BF-18, BF-33, BF-116 | 22 (S2) |
| G08-S19 | Add a deadline | P7 Small dialog | Pick the moment (label kept) | G08-P42 | BF-115 | 22 |
| G08-S20 | Add booking | P6 Form sheet | Save & Open (main) · Save & New · Save & Duplicate (labels kept) | **G08-P8**, G08-P48, G08-P49, G08-P50, G08-P51, G08-P52, G08-P54, G08-P58, G08-P59, G08-P60, G08-P63 | BF-33, BF-86 | 22 (S2) |
| G08-S21 | ADDED IN THIS SITTING | P5 Section card | none | G08-P53 | none | 22 |
| G08-S22 | Service detail fields and date field (shared inputs: one pe… | P21 Design-system part | none (service fields drawn from the service spec, KP-046) | G08-P55, G08-P61 | none | 22 |
| G08-S23 | Date picker, then time picker (Material pop-ups behind ever… | P17 Picker | OK | none | none | 0.2 |
| G09-S1 | DOCUMENTS | P5 Section card | Upload another document (label kept) | G09-P3, G09-P17 | none | 21 |
| G09-S2 | Required document row (e.g. 'Passport copy' / 'Passport cop… | P5 Section card | Upload | G09-P4, G09-P18 | none | 21 |
| G09-S3 | ALSO ON FILE | P5 Section card | Open | G09-P42 | none | 21 |
| G09-S4 | Upload a document (system file chooser 'Images & PDF') | P17 Picker | none (browser file dialog; the button says 'Images or PDF, up to 600… | G09-P5, G09-P19, G09-P20 | none | 21 |
| G09-S5 | Document viewer (dialog titled with the file name) | P18 Document viewer | Open in new tab · Download | **G09-P1**, G09-P16, G09-P41 | none | 21 (S2) |
| G09-S6 | Booking CRM > Calendar | P19 Calendar | none | G09-P10 | none | 19 |
| G09-S7 | Calendar toolbar ('Day' / 'Week' / 'Month', Previous, Next,… | P19 Calendar | Today | G09-P22 | none | 19 |
| G09-S8 | Event-type chips ('Service starts', 'Service ends', 'Deadli… | P19 Calendar | none | G09-P21 | none | 19 |
| G09-S9 | Month / week grid with event chips | P19 Calendar | none | G09-P6, G09-P8, G09-P9, G09-P23 | none | 19 |
| G09-S10 | Day list (e.g. 'Wed 3 December 2026') | P19 Calendar | none | G09-P7 | BF-115 | 19 |
| G09-S11 | COSTING & PROFIT | P5 Section card | Add a cost (label kept) | **G09-P2**, G09-P11, G09-P26, G09-P27, G09-P36, G09-P37 | BF-37 | 21 (S2) |
| G09-S12 | Add a cost | P7 Small dialog | Add | G09-P24, G09-P25 | none | 21 |
| G09-S13 | Booking reports | P13 Report view | PDF (label kept) · Excel | G09-P28, G09-P34 | none | 23 |
| G09-S14 | Report picker ('OPERATIONS' / 'MONEY' / 'BY SERVICE') | P22 Sub-pages | none | G09-P12, G09-P14 | BF-29 | 23 |
| G09-S15 | Report preview and export (report title, 'Booked: …' filter… | P13 Report view | PDF | G09-P13, G09-P15, G09-P29, G09-P30, G09-P31, G09-P32, G09-P33, G09-P35, G09-P38, G09-P39, G09-P40 | BF-29, BF-79 | 23 |

#### Supplier requests (today: Procurement Desk) · 67 screens

List page, request record page, quote cards, the confirmation dialogs, the suppliers and hotels tabs, the delivery tab and one settings page. The approve chain, the fan-out and all 24 gateway actions are called exactly as today (D1 §4.2); only what staff see and how results are reported changes. Status words written to suppliers' sheets keep their exact text (check_glossary). Enquiries and bookings sent through the enquiry, trip-plan, package and visa booking forms of mavensflytravel.com never reach this desk (the server sends them to suppliers itself and they are listed in Enquiries); campaign-page requests still arrive here. The list says so in one line and claims nothing about them (FB step 1b, section 4.10).

*67 screens; resolves 210 problems (10 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G02-S26 | DELIVERY (Procurement Desk tab) | P22 Sub-pages | none (rows open the request) | G02-P39, G02-P44 | none | 32 |
| G02-S27 | Supplier health | P5 Section card | none (rows open the supplier) | G02-P42, G02-P43 | none | 32 |
| G02-S28 | Recent distributions | P5 Section card | none (rows open the request) | G02-P40, G02-P41 | none | 32 |
| G02-S29 | Recent pulls | P5 Section card | none | none | none | 32 |
| G05-S1 | Procurement Desk | P3 List page | New request | G05-P7, G05-P8, G05-P9, G05-P10, G05-P57, G05-P58, G05-P63 | BF-128 | 24 |
| G05-S2 | Guides (menu: Staff guide (PDF) / Supplier guide (PDF)) | P9 Menu | none (More › Guides) | none | none | 24 |
| G05-S3 | KPI strip (TODAY, AWAITING VENDORS, QUOTES IN, AVAILABLE, N… | P10 KPI strip | none (13 tiles, KP-064) | G05-P11, G05-P12 | none | 24 |
| G05-S4 | REQUESTS (tab) | P3 List page | none | G05-P13, G05-P14, G05-P15, G05-P16, G05-P17, G05-P19, G05-P23 | BF-88 | 24 |
| G05-S5 | Quick view (request peek) | P5 Section card | Open | G05-P18 | none | 24 |
| G05-S6 | More actions (request row menu) | P9 Menu | none (request row menu, every action kept, KP-065) | G05-P20, G05-P21, G05-P22, G05-P61, G05-P64 | none | 24 |
| G05-S7 | Central Leads register | P14 Guided sequence | Create the sheet (label kept) | G05-P1, G05-P3, G05-P24, G05-P25, G05-P26, G05-P27, G05-P59 | BF-128 | 34 |
| G05-S8 | Confirmed Booking Data | P14 Guided sequence | Create the booking sheet (label kept) | G05-P2 | none | 34 |
| G05-S9 | Connect existing sheet | P7 Small dialog | Connect | G05-P28 | none | 34 |
| G05-S10 | Diagnostics | P6 Form sheet | Copy report | G05-P29, G05-P30, G05-P31, G05-P32 | none | 34 |
| G05-S11 | Sheet codes | P7 Small dialog | Close | G05-P33 | none | 34 |
| G05-S12 | Margins & currency | P6 Form sheet | Save | **G05-P4**, **G05-P5**, G05-P34, G05-P35, **G05-P60** | BF-18, BF-19, BF-20 | 34 (S4) |
| G05-S13 | Send <request number> to vendors / Re-send <request number>… | P6 Form sheet | Send | G05-P36, G05-P37 | none | 28 |
| G05-S14 | Communications — <request number> | P20 Activity timeline | none | G05-P38, G05-P39 | none | 28 |
| G05-S15 | Delete <request number>? | P8 Confirm before damage or before a number is issued | Delete | none | none | 28 |
| G05-S16 | <request number> — <customer name> (request dialog) | P4 Record page | the next step, by stage: Send to suppliers · Approve and send to cust… | G05-P45, G05-P46, G05-P47, G05-P48, G05-P49, G05-P50, G05-P51 | none | 25 |
| G05-S17 | <request number> — complete submission | P5 Section card | none | G05-P41, G05-P42, G05-P43, G05-P44 | none | 25 |
| G05-S18 | Document image viewer (no title) | P18 Document viewer | Download | none | none | 25 |
| G05-S19 | Final confirmed rate (PKR) | P7 Small dialog | Confirm rate (label kept) | **G05-P6** | BF-18, BF-83 | 27 (S4) |
| G05-S20 | Cancel <request number>? | P8 Confirm before damage or before a number is issued | Cancel request | G05-P62 | none | 27 |
| G05-S21 | Supplier booking card ('Booking filed by <vendor>' / 'ISSUE… | P5 Section card | Issue voucher | G05-P52 | none | 25 |
| G05-S22 | Ask the vendor to book / Tell the vendor to issue | P7 Small dialog | Send booking request · Confirm payment & issue (labels kept) | G05-P53 | BF-17 | 27 |
| G05-S23 | Approve this quotation? | P8 Confirm before damage or before a number is issued | Approve | none | none | 26 |
| G05-S24 | Ask <vendor> to re-quote / Reject this quote / Reopen this… | P7 Small dialog | Send request · Reject · Reopen | G05-P54, G05-P65 | none | 26 |
| G05-S25 | Quotation tile (vendor, BEST VALUE / CHEAPEST, price, PDF /… | P5 Section card | Approve | G05-P55 | BF-17 | 26 |
| G05-S26 | Remove media? | P8 Confirm before damage or before a number is issued | Remove | G05-P56 | none | 26 |
| G05-S27 | Quotation emailed / Email not sent | P7 Small dialog | Close | none | none | 26 |
| G06-S1 | Request dialog footer: 'Set final rate', 'Need booking', 'P… | P4 Record page | the next step (see G05-S16) | G06-P6, G06-P7, G06-P8, G06-P9, G06-P10, G06-P11, G06-P12, G06-P13 | BF-16, BF-17 | 25 |
| G06-S2 | Cancel {request number}? | P8 Confirm before damage or before a number is issued | Cancel request | G06-P14 | none | 27 |
| G06-S3 | Booking filed by {vendor} / ISSUED by {vendor} | P5 Section card | none | G06-P15, G06-P16 | none | 25 |
| G06-S4 | No customer voucher issued yet / Voucher {number} | P5 Section card | Issue voucher | G06-P17, G06-P18, G06-P19, G06-P81 | BF-54 | 25 |
| G06-S5 | Ask the vendor to book / Tell the vendor to issue | P7 Small dialog | Send booking request · Confirm payment & issue (labels kept) | G06-P5, G06-P20, G06-P21, G06-P22, G06-P82, G06-P88 | none | 27 |
| G06-S6 | Approve this quotation? | P8 Confirm before damage or before a number is issued | Approve | **G06-P1**, **G06-P2** | BF-10, BF-12 | 26 (S4) |
| G06-S7 | Ask {vendor} to re-quote / Reject this quote / Reopen this… | P7 Small dialog | Send request · Reject · Reopen | **G06-P3**, G06-P23, G06-P24, G06-P25 | BF-54, BF-132 | 26 (S4) |
| G06-S8 | Quotation tile (one supplier's quote in the request dialog) | P5 Section card | Approve | G06-P26, G06-P27, G06-P28, G06-P29, G06-P30, G06-P31, G06-P32, G06-P33, G06-P87, G06-P89 | none | 26 |
| G06-S9 | Remove media? | P8 Confirm before damage or before a number is issued | Remove | G06-P34, G06-P35 | none | 26 |
| G06-S10 | Quotation emailed / Email not sent | P7 Small dialog | Close | G06-P36 | none | 26 |
| G06-S11 | Ticket details — {request number} | P6 Form sheet | Save (mark reviewed) | G06-P37, G06-P38, G06-P39 | none | 26 |
| G06-S12 | {n} supplier(s) still in the old list | P11 Inline banner or result | Move them across | G06-P40, G06-P41 | none | 30 |
| G06-S13 | VENDORS | P3 List page | Add supplier | G06-P42, G06-P43, G06-P44, G06-P45, G06-P46, G06-P47, G06-P49, G06-P50, G06-P51, G06-P85 | BF-72, BF-142 | 30 |
| G06-S14 | Connection test — {vendor} | P7 Small dialog | Close | G06-P48, G06-P83 | BF-65 | 30 |
| G06-S15 | Delete {vendor}? | P8 Confirm before damage or before a number is issued | Delete permanently (label kept) | none | none | 30 |
| G06-S16 | {vendor name} (vendor details) | P4 Record page | Edit | G06-P52, G06-P53, G06-P54, G06-P55, G06-P56, G06-P86 | none | 30 |
| G06-S17 | {vendor} — connection test | P7 Small dialog | Close | G06-P57 | none | 30 |
| G06-S18 | Add vendor / Edit vendor — {name} | P6 Form sheet | Save | **G06-P4**, G06-P58, G06-P59, G06-P60, G06-P61, G06-P62, G06-P63, G06-P64, **G06-P79**, G06-P80 | BF-133, BF-134, BF-142 | 30 (S4) |
| G06-S19 | Sheet Gateway (sheet tools and status strip inside the vend… | P5 Section card | Create sheet | G06-P65, G06-P66, G06-P67, G06-P84 | none | 30 |
| G06-S20 | Vendor's code | P7 Small dialog | Verify | G06-P69 | none | 30 |
| G06-S21 | Revoke this vendor's access? | P8 Confirm before damage or before a number is issued | Revoke | G06-P68 | none | 30 |
| G06-S22 | Turn off "{setting}" for {vendor}? | P8 Confirm before damage or before a number is issued | Turn it off | none | none | 30 |
| G06-S23 | HOTELS | P3 List page | Add hotel | G06-P70, G06-P71, G06-P75, G06-P76 | none | 31 |
| G06-S24 | Add hotel / Edit {hotel name} | P6 Form sheet | Save | G06-P72, G06-P73, G06-P74 | none | 31 |
| G06-S25 | RECENT SYNC FAILURES / No sync failures recorded. | P5 Section card | none | G06-P77, G06-P78 | none | 30 |
| G06-S26 | Vendor row status line: '{n} quotes · {n}% accepted · pull… | P23 Status words | none | G06-P90 | none | 30 |
| G07-S1 | Procurement settings (tab 'Where things live') | P12 Settings page | none (each section saves on its own) | G07-P34, G07-P41, G07-P42, G07-P45, G07-P46 | none | 33 |
| G07-S2 | Procurement settings (tab 'What the words mean') | P12 Settings page | none (read-only glossary) | G07-P43, G07-P44 | none | 33 |
| G07-S3 | Vendor pipeline | P12 Settings page | Save | **G07-P19**, G07-P20, G07-P22, G07-P23, G07-P24, G07-P25, G07-P26, G07-P27, G07-P28, G07-P29, G07-P30, G07-P31 | BF-77 | 33 (S4) |
| G07-S4 | Rotate the sheet token? | P8 Confirm before damage or before a number is issued | Generate new token (label kept) | G07-P21, G07-P32 | BF-77 | 33 |
| G07-S5 | Services registry | P12 Settings page | Save | G07-P12, G07-P13, G07-P14, G07-P15, G07-P16, G07-P17, G07-P18, G07-P92 | BF-21, BF-93 | 33 |
| G07-S6 | Vendor notification pipelines | P12 Settings page | Save | G07-P33, G07-P35, G07-P36, G07-P38, G07-P39, G07-P40 | BF-15, BF-93, BF-140 | 33 |
| G07-S7 | <Service> — sample message | P7 Small dialog | Close | G07-P37 | none | 33 |
| G07-S8 | New procurement request | P6 Form sheet | Raise request (label kept) | G07-P1, G07-P2, G07-P3, G07-P4, G07-P5, G07-P6, G07-P7, G07-P8, G07-P9, G07-P10, G07-P11, G07-P91 | BF-136 | 29 |
| G07-S9 | 'To suppliers' and 'To customer' status labels | P23 Status words | none | G07-P47, G07-P48 | none | 24 |
| G07-S20 | Date picker (opened by 'Pick a date') | P17 Picker | OK | none | none | 0.2 |

### 4.5 Website


#### Packages (today: Packages & Services) · 6 screens

List page with cards on a phone and a form sheet. The "Save with no price?" guard stays.

*6 screens; resolves 13 problems (1 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G13-S1 | Packages & Services | P3 List page | New package | G13-P12, G13-P14, G13-P15, G13-P17, G13-P42, G13-P43 | none | 42 |
| G13-S2 | Package row (title, type pill, price, Move up / Move down /… | P21 Design-system part | Open (row) | G13-P6, G13-P7, G13-P31 | none | 42 |
| G13-S3 | New Package / Service  (edit: Edit "<title>") | P6 Form sheet | Save | **G13-P4**, G13-P5, G13-P28, G13-P29 | BF-64 | 42 (S3) |
| G13-S4 | Delete "<title>"? | P8 Confirm before damage or before a number is issued | Delete | none | none | 42 |
| G13-S5 | Save with no price? | P8 Confirm before damage or before a number is issued | Save at PKR 0 (label kept) | none | none | 42 |
| G13-S38 | Service type suggestions (autocomplete list under 'Service… | P21 Design-system part | none (searchable select) | none | none | 42 |

#### Group fares (today: Group Tickets) · 4 screens

List page and form sheet; the KPI strip and cost hidden from non-cost users stay.

*4 screens; resolves 10 problems (2 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G13-S6 | Group Tickets | P3 List page | New group fare | G13-P13, G13-P16, G13-P18 | none | 43 |
| G13-S7 | Group ticket row (airline · route, status pill, trip-type p… | P21 Design-system part | Open (row) | **G13-P8** | BF-54 | 43 (S3) |
| G13-S8 | New Group Ticket  (edit: Edit Group Ticket) | P6 Form sheet | Save group ticket (label kept) | **G13-P3**, G13-P32, G13-P33, G13-P34, G13-P49, G13-P50 | BF-18, BF-90 | 43 (S3) |
| G13-S9 | Delete group ticket? | P8 Confirm before damage or before a number is issued | Delete | none | none | 43 |

#### Price list (today: Services & Rates) · 6 screens

One three-level list (category › service › rate) instead of three unexplained panels, with named "Add" buttons.

*6 screens; resolves 6 problems (1 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G13-S10 | Services & Rates | P3 List page | Add (for the level being viewed) | G13-P11, G13-P30 | none | 44 |
| G13-S11 | Categories / Services / Rate options panel | P3 List page | Add (named, not icon-only) | G13-P10, G13-P40 | BF-71 | 44 |
| G13-S12 | New Category  (edit: Edit Category) | P6 Form sheet | Save | none | none | 44 |
| G13-S13 | New Service  (edit: Edit Service) | P6 Form sheet | Save | none | none | 44 |
| G13-S14 | New Rate  (edit: Edit Rate) | P6 Form sheet | Save | **G13-P2** | BF-18 | 44 (S3) |
| G13-S15 | Delete "<label>"?  (Services & Rates) | P8 Confirm before damage or before a number is issued | Delete | G13-P35 | BF-71 | 44 |

#### Visas · 3 screens

List page and form sheet; the address (slug) stays fixed after creation.

*3 screens; resolves 5 problems (1 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G13-S16 | Visas | P3 List page | New visa | G13-P47 | none | 45 |
| G13-S17 | New Visa  (edit: Edit <country>) | P6 Form sheet | Save | G13-P24, **G13-P25**, G13-P27 | none | 45 (S3) |
| G13-S18 | Reset <country> to defaults? | P8 Confirm before damage or before a number is issued | Reset | G13-P26 | BF-73 | 45 |

#### Website content · 17 screens

Ten tabs grouped into a few sub-pages; every content list is the same list (G13-S33) and every content form the same sheet (G13-S35).

*17 screens; resolves 13 problems (1 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G13-S19 | Website Content | P22 Sub-pages | Add (for the list being viewed) | none | none | 46 |
| G13-S20 | Reviews (tab) | P3 List page | Add | G13-P19 | none | 46 |
| G13-S21 | New Review  (edit: Edit Review) | P6 Form sheet | Save | G13-P37 | none | 46 |
| G13-S22 | FAQs (tab) and New FAQ / Edit FAQ dialog | P3 List page | Add | none | none | 46 |
| G13-S23 | Offers (tab) and New Offer / Edit Offer dialog | P3 List page | Add | none | none | 46 |
| G13-S24 | News/Blog (tab) and New Post / Announcement dialog | P3 List page | Add | none | none | 46 |
| G13-S25 | Airlines (tab) | P3 List page | Add | none | none | 46 |
| G13-S26 | New Airline  (edit: Edit Airline) | P6 Form sheet | Save | none | none | 46 |
| G13-S27 | Booking Docs (tab) and New Required Document / Edit Require… | P3 List page | Add | none | none | 46 |
| G13-S28 | Pricing (tab) — Booking price calculator | P12 Settings page | Save | G13-P20, G13-P22 | none | 46 |
| G13-S29 | AI Bot (tab) — Assistant on the website / Automation rules | P12 Settings page | Save texts (label kept) | **G13-P21**, G13-P44 | BF-54 | 46 (S3) |
| G13-S30 | New Rule  (edit: Edit Rule) | P6 Form sheet | Save | none | none | 46 |
| G13-S31 | Hero (tab) — Homepage hero text | P12 Settings page | Save | G13-P23, G13-P38 | none | 46 |
| G13-S32 | Contact & Footer (tab) — Contact, footer & socials | P12 Settings page | Save | none | none | 46 |
| G13-S33 | Content list (generic: Add button, rows with Hide from site… | P21 Design-system part | Add | G13-P39, G13-P45, G13-P48 | none | 46 |
| G13-S34 | Delete this item? | P8 Confirm before damage or before a number is issued | Delete | G13-P9 | none | 46 |
| G13-S35 | Generic form dialog (New FAQ, New Offer, New Post / Announc… | P6 Form sheet | Save | G13-P36 | none | 46 |

#### Campaign pages (today: Marketing Pages) · 11 screens

Campaign list with cards, and the editor as a wide form sheet with folding sections. Draft and live stay apart for the page-content lines, and Publish keeps its confirmation (KP-130).

*11 screens; resolves 32 problems (1 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G12-S18 | Marketing Pages | P3 List page | New campaign | G12-P10, G12-P25 | none | 48 |
| G12-S19 | Campaign card (name, status pill, routing pill, form pill,… | P5 Section card | none (card actions named, not icon-only; Publish changes on a live ca… | G12-P4, G12-P5, G12-P13, G12-P29, G12-P30, G12-P31, G12-P44 | BF-91 | 48 |
| G12-S20 | No campaigns yet | P24 Empty or no-access state | Create Saudi Promo campaign (only on a truly empty list; asks… | **G12-P1**, G12-P19 | BF-75 | 48 (S2) |
| G12-S21 | Publish /promo/<slug>? | P8 Confirm before damage or before a number is issued | Publish (label kept) | none | none | 48 |
| G12-S22 | Duplicate campaign | P7 Small dialog | Duplicate | G12-P18 | none | 48 |
| G12-S23 | New campaign / Edit — <slug> | P6 Form sheet | Save draft (wording per BF-91; FE-1) | G12-P6, G12-P15, G12-P16, G12-P17, G12-P22, G12-P43, G12-P54, G12-P55 | none | 49 |
| G12-S24 | Campaign routing | P5 Section card | none | G12-P11, G12-P38, G12-P39, G12-P60 | none | 49 |
| G12-S25 | Campaign Google Sheet | P5 Section card | Create campaign sheet (label kept) | G12-P23, G12-P56 | none | 49 |
| G12-S26 | The questions this page asks | P5 Section card | none | G12-P36, G12-P57, G12-P58 | none | 49 |
| G12-S27 | Question row (Question, Example answer, field key, Required… | P21 Design-system part | none | G12-P14, G12-P37, G12-P59 | none | 49 |
| G12-S28 | Add back: (question chips) | P21 Design-system part | none | none | none | 49 |

### 4.6 Accounts


#### Customer accounts (today: Customers) · 1 screen

List page; each customer opens its ledger and statement.

*1 screens; resolves 7 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G10-S9 | Customers | P3 List page | New customer | G10-P22, G10-P28, G10-P35, G10-P37, G10-P53, G10-P55, G10-P59 | none | 35 |

#### Supplier accounts (today: Vendors) · 1 screen

Same list page as Customers. A supplier's "Account statement (PDF)" opens with "Visas only" on, like the customer statement, so the statement says which departments it shows (FC A8, BF-45).

*1 screens; resolves 0 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G10-S10 | Vendors | P3 List page | New supplier | none | none | 35 |

#### Customer statements (today: Statements) · 4 screens

Statement page with dates, Download and a Close or Back.

*4 screens; resolves 9 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G11-S21 | Account Statements | P13 Report view | Download statement | G11-P28, G11-P29, G11-P30, G11-P31, G11-P35, G11-P36 | BF-45 | 37 |
| G11-S23 | Import Visa Entries (bulk) | P14 Guided sequence | Choose CSV | G11-P32, G11-P33 | none | 37 |
| G11-S24 | Import finished — <summary> | P7 Small dialog | Done | G11-P66 | none | 37 |
| G11-S29 | Statement period (date range picker) | P17 Picker | Save | none | none | 0.2 |

#### Record a transaction (today: Posting Center) · 1 screen

Task launcher: each tile opens the existing voucher form; the result is shown inside the form. Its one line no longer says that every posting updates ledgers, statements and reports "instantly": for staff without "Approve postings" entries wait for approval (FC A3).

*1 screens; resolves 2 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G11-S9 | Posting Center | P5 Section card | none (each tile opens its form) | G11-P51, G11-P52 | none | 36 |

#### Accounting entries (today: Vouchers) · 7 screens

The accounting register, renamed on screen "Accounting entries" so "voucher" keeps its travel meaning (D1 §2.8). The MF-VCH number and stored labels do not change. Once an entry is saved, the form names its reference, and a later step that fails (the attachment or the log) is reported as a warning under that reference, so Save is not pressed again for a second entry under a new number (G10-P3, FC A2).

*7 screens; resolves 12 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G04-S21 | Download voucher PDF (finance row button) | P21 Design-system part | none (named icon button 'Download voucher PDF') | G04-P55 | BF-95 | 36 |
| G10-S3 | Vouchers | P3 List page | New entry (today 'New Voucher'; the MF-VCH number format is unchanged) | G10-P16, G10-P17, G10-P33, G10-P38, G10-P47, G10-P49, G10-P56 | none | 36 |
| G10-S4 | New Voucher (type menu) | P9 Menu | none | none | none | 36 |
| G10-S5 | Voucher row | P21 Design-system part | none (row of the entries table) | G10-P7, G10-P18, G10-P36, G10-P39 | BF-35 | 36 |
| G10-S6 | Void this voucher? | P8 Confirm before damage or before a number is issued | Void | none | none | 36 |
| G10-S7 | Attached document viewer | P18 Document viewer | Download | none | none | 36 |
| G10-S27 | Filter by date range (voucher register) | P17 Picker | Save | none | none | 0.2 |

#### Journal entry · 4 screens

A form page whose result names the journal reference, as today, and its true state: "sent for approval" when it was saved as pending, never "posted" (G11-P64, FC A4).

*4 screens; resolves 5 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G11-S25 | Compound Journal Entry | P6 Form sheet | Post journal (label kept) | G11-P37, G11-P38, G11-P39, G11-P40 | none | 37 |
| G11-S26 | Journal <ref> posted | P11 Inline banner or result | New journal entry (label kept) | G11-P64 | BF-35 | 37 |
| G11-S27 | Journal posting is restricted | P24 Empty or no-access state | none | none | none | 37 |
| G11-S30 | Journal date (date picker) | P17 Picker | OK | none | none | 0.2 |

#### Bank and cash · 1 screen

List page of bank and cash accounts with Transfer as its main button.

*1 screens; resolves 3 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G10-S2 | Bank & Cash Accounts | P3 List page | Transfer | G10-P19, G10-P29, G10-P48 | none | 38 |

#### Money overview (today: Finance Dashboard) · 3 screens

Read-only overview whose tiles open their lists or reports.

*3 screens; resolves 5 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G10-S1 | Finance Dashboard | P13 Report view | none | G10-P30, G10-P41, G10-P42 | none | 39 |
| G10-S25 | KPI card | P10 KPI strip | none | G10-P60 | none | 39 |
| G10-S29 | Dashboard panel ('CASH & BANK BALANCES' / 'SALES BY DEPARTM… | P5 Section card | none | G10-P52 | none | 39 |

#### Match bank statement (today: Bank Reconciliation) · 1 screen

Matching page with a signed difference; "Finish matching" waits for N9.

*1 screens; resolves 6 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G11-S28 | Bank Reconciliation | P3 List page | Finish matching (needs N9; until then none) | G11-P2, G11-P3, G11-P4, G11-P5, G11-P56, G11-P57 | BF-18, BF-42 | 38 |

#### Reports (today: Reports & Statements) · 3 screens

Report index; each report opens as a report view with its own dates.

*3 screens; resolves 2 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G10-S21 | Reports & Statements | P13 Report view | none | none | none | 39 |
| G10-S22 | Report date range picker | P17 Picker | Save | G10-P31 | BF-39 | 39 |
| G10-S23 | Report dialog (title per report, e.g. 'Trial Balance', 'Pro… | P13 Report view | none (Export under More) | G10-P1 | none | 39 |

#### Booking file profit (today: File Costing) · 4 screens

List page with search, a form sheet, and "From booking" with progress. "From booking" shows each booking's status, so a pending or cancelled booking is not picked by mistake (FC A11).

*4 screens; resolves 11 problems (3 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G10-S14 | File Costing | P3 List page | New file | G10-P27, G10-P32 | none | 40 |
| G10-S15 | Create file from booking | P6 Form sheet | none (pick a booking) | **G10-P2**, **G10-P8**, G10-P9, G10-P10 | BF-23 | 40 (S3) |
| G10-S16 | New Booking File / File <file no> | P6 Form sheet | Save file | G10-P5, **G10-P6**, G10-P20, G10-P34, G10-P46 | BF-18 | 40 (S3) |
| G10-S17 | Delete file <file no>? | P8 Confirm before damage or before a number is issued | Delete | none | none | 40 |

#### Package costs (today: Service Costing) · 2 screens

List page and form sheet.

*2 screens; resolves 5 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G11-S11 | Service Costing | P3 List page | none | G11-P6, G11-P7, G11-P53 | BF-29 | 40 |
| G11-S12 | Costing — <item> | P6 Form sheet | Save costing | G11-P54, G11-P65 | BF-18 | 40 |

### 4.7 Setup


#### Staff and access (today: User Management) · 7 screens

List page and, for adding a person, one guided sequence that writes the same two records as today.

*7 screens; resolves 15 problems (2 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G14-S1 | User Management | P3 List page | Add staff member (today 'Create User') | G14-P4, G14-P6 | none | 50 |
| G14-S2 | User row (name, department, role, status pills, row icons) | P21 Design-system part | none (row) | G14-P3, G14-P8 | none | 50 |
| G14-S3 | Apply department defaults | P8 Confirm before damage or before a number is issued | Apply to N (label kept) | none | none | 50 |
| G14-S4 | Delete <email>? | P8 Confirm before damage or before a number is issued | Delete | G14-P7 | none | 50 |
| G14-S5 | Create development test users? | P8 Confirm before damage or before a number is issued | Create test users (label kept) | none | none | 50 |
| G14-S6 | Create User / Edit <email> | P14 Guided sequence | Create user · Save changes (labels kept) | **G14-P2**, G14-P5, G14-P9, G14-P10, G14-P11, G14-P13, G14-P14 | BF-52 | 50 (S5) |
| G14-S7 | User created | P11 Inline banner or result | Done | **G14-P1**, G14-P12, G14-P56 | BF-52 | 50 (S5) |

#### Finance permissions (today: Finance Users) · 2 screens

List page and form sheet, under Setup. The "Account enabled" switch changes nothing today (G11-P42, FC A16); until BF-55 it is shown as such, never as access control.

*2 screens; resolves 7 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G11-S19 | Finance Users & Permissions | P3 List page | Add finance user | G11-P41, G11-P43, G11-P44 | BF-56 | 41 |
| G11-S20 | Add Finance User / <email> | P6 Form sheet | Save | G11-P42, G11-P45, G11-P46, G11-P62 | BF-55 | 41 |

#### Chart of accounts · 2 screens

List page and form sheet, under Setup.

*2 screens; resolves 3 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G10-S18 | Chart of Accounts | P3 List page | New account | G10-P25 | BF-55 | 41 |
| G10-S19 | New Account / Edit Account | P6 Form sheet | Save | G10-P26, G10-P50 | none | 41 |

#### Tax and charges · 5 screens

Settings page; read-only for everyone but the owner, with the reason (BF-54).

*5 screens; resolves 7 problems (1 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G11-S13 | Tax & Charges | P12 Settings page | Save | **G11-P1**, G11-P47, G11-P48, G11-P55, G11-P60 | BF-18, BF-43, BF-44 | 41 (S3) |
| G11-S14 | New Charge / Edit Charge | P6 Form sheet | Save | G11-P49 | none | 41 |
| G11-S15 | Remove charge? | P8 Confirm before damage or before a number is issued | Remove | none | none | 41 |
| G11-S16 | Tax posting repair | P14 Guided sequence | Check what would change (label kept) | G11-P50 | none | 41 |
| G11-S17 | Move Rs <amount> out of Sales? | P8 Confirm before damage or before a number is issued | Re-post <n> (label kept) | none | none | 41 |

#### Document wording (today: Document Branding) · 1 screen

Settings page; the nine keys feeding every PDF are not changed.

*1 screens; resolves 1 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G11-S18 | Document Branding | P12 Settings page | Save | G11-P59 | none | 41 |

#### Lead sheets (today: Google Sheets) · 7 screens

List page plus one guided "Connect a sheet" sequence.

*7 screens; resolves 14 problems (1 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G14-S21 | Google Sheets Integration | P3 List page | Connect a sheet | G14-P45, G14-P46 | none | 54 |
| G14-S22 | Sheet connection row | P21 Design-system part | none (row; six icons get names) | G14-P41, G14-P44, G14-P47, G14-P48, G14-P52 | none | 54 |
| G14-S23 | Connection OK / Connection test failed — <name> | P7 Small dialog | Close | G14-P43, G14-P49 | none | 54 |
| G14-S24 | Google Sheets API key | P7 Small dialog | Save | G14-P54 | none | 54 |
| G14-S25 | Connect Google Sheet / Edit "<name>" | P14 Guided sequence | Save connection (label kept) | **G14-P40**, G14-P50 | none | 54 (S5) |
| G14-S26 | Column mapping — <name> | P14 Guided sequence | Save mapping (label kept) | G14-P42, G14-P51 | none | 54 |
| G14-S27 | Remove sheet connection? | P8 Confirm before damage or before a number is issued | Delete | none | none | 54 |

#### Staff WhatsApp messages (today: WhatsApp Templates) · 2 screens

Settings page with one sticky Save and a preview beside each message.

*2 screens; resolves 9 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G07-S14 | WhatsApp Templates | P12 Settings page | Save (sticky, with 'N unsaved changes') | G07-P63, G07-P64, G07-P65, G07-P66, G07-P67, G07-P68, G07-P69, G07-P70 | BF-138 | 53 |
| G07-S15 | Reset all templates? | P8 Confirm before damage or before a number is issued | Reset all | G07-P71 | none | 53 |

#### Supplier WhatsApp messages (today: Vendor WA Templates) · 4 screens

List page with a form sheet; every icon named.

*4 screens; resolves 16 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G07-S10 | Vendor WhatsApp Templates | P3 List page | Add template | G07-P51, G07-P52, G07-P53, G07-P54, G07-P58, G07-P59, G07-P60, G07-P61, G07-P94, G07-P97 | none | 53 |
| G07-S11 | Register template / Edit template | P6 Form sheet | Save | G07-P49, G07-P50, G07-P55 | BF-92 | 53 |
| G07-S12 | Template preview | P7 Small dialog | Close | G07-P62 | none | 53 |
| G07-S13 | Delete this template? | P8 Confirm before damage or before a number is issued | Delete | G07-P56, G07-P57 | none | 53 |

#### WhatsApp connection (today: Twilio / WhatsApp Setup) · 2 screens

Settings page; credential boxes never pre-filled.

*2 screens; resolves 8 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G07-S16 | Twilio / WhatsApp Setup | P12 Settings page | Save to secure vault (label kept) · Send test beside it | G07-P72, G07-P73, G07-P74, G07-P75, G07-P76, G07-P78, G07-P79 | BF-138 | 52 |
| G07-S17 | Change the WhatsApp sender? | P8 Confirm before damage or before a number is issued | Change sender (label kept) | G07-P77 | none | 52 |

#### Email and AI connection (today: Email & AI Setup) · 5 screens

Settings page with one Save and one "Send test" per card.

*5 screens; resolves 9 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G14-S16 | Email & AI Setup | P12 Settings page | Save (one per card) · Send test beside it | G14-P39 | none | 52 |
| G14-S17 | Live server status | P5 Section card | Refresh | G14-P32, G14-P35 | BF-94 | 52 |
| G14-S18 | COMPANY MAILBOX (SMTP) | P12 Settings page | Save to secure vault (label kept) · Send test | G14-P33, G14-P34, G14-P37, G14-P58 | none | 52 |
| G14-S19 | AI TICKET EXTRACTION | P12 Settings page | Save to secure vault (label kept) | G14-P36, G14-P38 | none | 52 |
| G14-S20 | HOW DELIVERY CHOOSES A CHANNEL | P5 Section card | none | none | none | 52 |

#### Activity log (today: System Logs) · 5 screens

Read-only list page with sub-pages; the one place for "did it go out?".

*5 screens; resolves 9 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G02-S21 | System Logs | P3 List page | none (read-only) | G02-P32, G02-P34, G02-P37, G02-P38, G02-P50 | none | 55 |
| G02-S22 | EMAIL (System Logs tab) | P22 Sub-pages | none | G02-P36 | BF-94 | 55 |
| G02-S23 | GATEWAY JOBS (System Logs tab) | P22 Sub-pages | none | G02-P35 | none | 55 |
| G02-S24 | NOTIFICATIONS (System Logs tab) | P22 Sub-pages | none | G02-P33 | none | 55 |
| G02-S25 | INTERNAL QUEUE (System Logs tab) | P22 Sub-pages | none | G02-P49 | none | 55 |

#### Settings · 10 screens

Settings page with sub-pages; the owner's notification rules (G01-S23, G07-S18) live here as one row per event. Currency rates, "Card payments" and the Meta Pixel and GTM IDs reach only the old storefront, not mavensflytravel.com, so those three cards say so, as the catalogue screens do (FC B3, BF-123).

*10 screens; resolves 31 problems (0 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G01-S23 | Notification events | P12 Settings page | Save | G01-P44, G01-P45 | none | 51 |
| G07-S18 | Notification events | P12 Settings page | Save | G07-P80, G07-P81, G07-P82, G07-P83, G07-P84, G07-P85, G07-P86, G07-P87, G07-P93, G07-P96 | BF-76, BF-109 | 51 |
| G14-S8 | Settings | P12 Settings page | none (sub-pages: Branding, Payment details, Currency, Notifications,… | G14-P20 | none | 51 |
| G14-S9 | Brand Logo | P12 Settings page | Upload new logo (label kept) | G14-P25, G14-P26 | none | 51 |
| G14-S10 | Bank Transfer Details | P12 Settings page | Save payment details (label kept) | G14-P21, G14-P22 | none | 51 |
| G14-S11 | Currency Rates | P12 Settings page | Save rates (label kept) | G14-P15, G14-P16, G14-P17 | BF-123 | 51 |
| G14-S12 | WhatsApp & Push Notifications | P12 Settings page | Save notification settings (label kept) | G14-P18, G14-P27, G14-P28, G14-P29, G14-P55, G14-P57 | none | 51 |
| G14-S13 | Muted-events warning banner | P11 Inline banner or result | none | G14-P19, G14-P30 | none | 51 |
| G14-S14 | Marketing & Tracking | P12 Settings page | Save tracking settings (label kept) | G14-P23, G14-P24 | none | 51 |
| G14-S15 | Coming next | P11 Inline banner or result | none | G14-P31 | none | 51 |

### 4.8 Shared parts (used by several sections)


#### Shared parts · 24 screens

See the group introduction above.

*24 screens; resolves 38 problems (3 blockers, in bold).*

| Screen | Today | Becomes | Main button | Problems resolved | Waits for | Batch |
|---|---|---|---|---|---|---|
| G01-S22 | Layout helpers (AdaptiveRow, DualPane, ResponsivePage, Mone… | P21 Design-system part | n/a (layout helpers) | none | none | 0.3 |
| G02-S11 | KPI card (DashboardKpiCard) | P21 Design-system part | n/a (becomes the KPI strip, D2 3.11) | G02-P4, G02-P5, G02-P6 | none | 0.3 |
| G02-S12 | Dashboard panel (DashboardPanel) | P21 Design-system part | n/a (becomes the card, D2 3.9) | none | none | 0.3 |
| G02-S13 | Section header (DashboardSectionHeader) | P21 Design-system part | n/a (becomes the page and card header, D2 3.9 and 3.14) | none | none | 0.3 |
| G02-S14 | Progress bar (DashboardProgressBar) | P21 Design-system part | n/a (meter inside a card) | none | none | 0.3 |
| G04-S17 | Stored-PDF actions (Preview PDF / Print PDF / Download PDF… | P21 Design-system part | none (stored-PDF actions group) | G04-P49, G04-P50, G04-P51 | none | 1 |
| G04-S18 | PDF actions (compact menu) | P9 Menu | none | none | none | 1 |
| G04-S19 | Issue-and-open voucher (snackbar 'Voucher <number> for <sub… | P11 Inline banner or result | none (issue-and-open voucher result) | G04-P52, G04-P53 | none | 2 |
| G04-S20 | <subject> is not ready for a voucher | P7 Small dialog | Close | none | none | 2 |
| G10-S8 | New <voucher type> (e.g. 'New Sale Invoice') | P6 Form sheet | Save entry (today 'Save Voucher') | G10-P3, **G10-P4**, G10-P11, G10-P12, G10-P13, G10-P14, G10-P15, G10-P40, G10-P57, G10-P58 | PQ-3 | 36 (S3) |
| G10-S11 | Import customers? / Import vendors? | P8 Confirm before damage or before a number is issued | Import <n> (label kept) | G10-P51 | none | 35 |
| G10-S12 | New Customer / New Vendor / Edit <name> | P6 Form sheet | Save | G10-P23, G10-P24 | none | 35 |
| G10-S13 | <party name> — Ledger | P13 Report view | Download statement | G10-P21, G10-P43 | none | 35 |
| G10-S20 | <account name> — Ledger | P13 Report view | none | none | none | 41 |
| G10-S24 | Report table | P13 Report view | none (report table moves onto the shared table, money right-aligned) | G10-P44, G10-P45 | none | 39 |
| G10-S26 | Voucher date picker | P17 Picker | OK | none | none | 0.2 |
| G10-S28 | Party search suggestions | P21 Design-system part | none (party search becomes the searchable select) | G10-P61 | BF-55 | 35 |
| G10-S30 | Attach document (system file picker) | P17 Picker | none (browser file dialog) | none | none | 36 |
| G10-S31 | Import file picker (system) | P17 Picker | none (browser file dialog) | G10-P54 | none | 35 |
| G11-S8 | New B2C Invoice / Edit <number> | P6 Form sheet | Save invoice (label kept) | G11-P13, G11-P14, G11-P15, G11-P23, G11-P24, G11-P25, **G11-P61** | BF-18 | 17 (S3) |
| G11-S10 | Accounts Admin only | P24 Empty or no-access state | none | G11-P8 | BF-54 | 41 |
| G11-S22 | Statement — <party name> | P13 Report view | Download statement | G11-P34 | none | 37 |
| G13-S36 | Import <module> (step 1: Sample template / Choose file) | P14 Guided sequence | Choose file | **G13-P1** | none | 47 (S3) |
| G13-S37 | Preview — <module title> | P14 Guided sequence | Import N row(s) (label kept) | G13-P41 | none | 47 |

### 4.9 Problems from the catalogue and campaign studies that have no screen problem number

FD and FE found 29 problems after the screen audit (4 blockers: FD F1, FE-1, FE-2, FE-7) and 15 owner questions, BF-145 to BF-159, now in the [BF register](audit/BF-business-flags.md) (AUDIT §5.5, §5.6). Each is placed here. "Outside" means the fault is in server or public-site code, which this plan does not change: the console only describes it honestly.

| Problem | What goes wrong | In this plan | Waits for |
|---|---|---|---|
| **FD F1** (blocker) | nothing saved in Packages, Group fares, Price list, Visas or Website content reaches mavensflytravel.com, while the screens say "Saved — live now." | batches 42 to 46: every "live now" claim is dropped; editors say "Saved"; no "Publish" button is drawn until the owner decides | **BF-123** |
| FD F2 | "Office address" is saved and shown nowhere | batch 46: the field says it is not shown on any website today | BF-145 |
| FD F3 | the WhatsApp number has no check and re-points every WhatsApp button on the old storefront | batch 46: the helper says what the number changes; a format check is a new rule, asked with BF-101 in that batch | BF-101 |
| FD F4 | a visa tier keeps only digits ("32000.50" › PKR 3,200,050; "TBC" › 0) | batch 45: the money box stops the misread (interim mode) | BF-146, D3-Q6 |
| FD F5 | one zero price becomes the whole category's homepage "from" price on the old storefront | batch 42: the "Save at PKR 0" guard (KP-139, kept) names the homepage effect | BF-147 |
| FD F6 | re-importing a rate list adds duplicates instead of updating | batches 44, 47: the import preview says it adds rows and does not update prices; an "Update prices" import is a new feature, not added without its own approval | none |
| FD F7 | reorder works inside the current filter; new items all get position 0 | batches 42, 43: move up / down offered only on the unfiltered list, saying why | none |
| FD F8 | no undo and no old value | batches 42 to 46: show / hide answers with "Undo" (it is reversible); delete keeps its confirmation; recording old values is not added without an answer (same family as BF-37) | BF-37 |
| FD F9 | four labels for "hide" | batches 42 to 46: one label, "Hide from website" | none |
| FD F10 | Package costs reads catalogue prices, so a misread 0 shows there | batch 40: the selling price says where it comes from | none |
| FD F11 | package currency is free text while every price is treated as PKR | batch 42 | BF-47 |
| FD F12 | the old prerender carries a third copy of prices | outside (`tool/seo` is out of scope) | — |
| FD F13 | a hidden visa or news post still opens by its link | batches 45, 46: the hide control says what it does | BF-148 |
| FD F14 | publishing the first review, FAQ or airline replaces every built-in one | batch 46: a line says which set the storefront shows | BF-149 |
| FD F15 | no floor under a price (minus prices, imports at 0) | batches 42 to 44 and 47: the money box reads back; refusing a minus price is a rule | BF-150 |
| **FE-1** (blocker) | on a live campaign "Save draft" changes the public page at once | batch 49: the editor marks which fields go live at once and the button says so | **BF-151**, BF-91 |
| **FE-2** (blocker) | Pause and Archive do not take the page off while "Booking opens" is in the future | batch 48: the Pause confirmation says what really happens; the fix is in the public page's code (outside) | BF-152 |
| FE-3 | "Back to the default" does not reset saved questions | batch 49: the button says what it does | **PQ-1** |
| FE-4 | on air-ticket campaigns the question editor changes nothing | batch 49: the panel says that its edits do not change the air-ticket form today | BF-155 |
| FE-5 | a new campaign starts on the Saudi promo's words and fares | batch 49: a banner says so until answered | BF-157 |
| FE-6 | leads are filed under the page headline, not the campaign | batches 14, 18, 48: labelled "grouped by page headline" | BF-153 |
| **FE-7** (blocker) | a visitor is told "received" before the lead is written, and a failed write is ignored | outside (public form code): reported to the owner, not changed by this plan | separate approval |
| FE-8 | an editor opened before routing loads can save blank routing | batch 49: the routing panel is locked until loaded | none |
| FE-9 | "Notify the team" off plus no routing: nobody is told | batch 49: the switch says what "off" means | BF-156 |
| FE-10 | two "leads" and two "conversion" figures | batches 18, 48: each figure labelled with what it counts | BF-154, BF-112 |
| FE-11 | no link between a campaign, its leads and its results | batch 48: card links "Leads" and "Results" (screen only) | none |
| FE-12 | a campaign enquiry held on the desk notifies nobody | outside (server) | BF-158 |
| FE-13 | a Save after a colleague's Pause or Publish restores the old status | batch 49: the editor warns when the status changed since it was opened | **PQ-1** |
| FE-14 | Duplicate drops edited questions, and routing on a failed read, silently | batch 48: Duplicate reports what it did not copy | BF-159 |

### 4.10 What the second reviews of the sales, procurement and accounts studies changed

FA (sales), FB (procurement) and FC (accounts and admin) were read again against the code on 3 December, after this plan was first written; each reviewer corrected the study in place and added what it had missed (AUDIT §11). Every added break that is major or blocking, every correction that a statement in this plan rested on, and two minor points the new wording touches (FA step 9 on the Sheets engine, the Posting Center's "instantly") are placed here. Many already have a screen problem number or an owner question, and a batch; for those the row says what the batch now does differently. "Outside" means the fault is in server, database-rule or public-site code, which this plan does not change: the console only describes it honestly. Findings that depend on the database rules were read from the rules in the repository; the live rules have not been published since 2 October and may differ (risk 17, section 8).

**One unknown, not a fault.** A setting on the live server chooses which quotation server answers: the new quotation engine or the old Google Sheets one (the Sheets one when the setting is not made). The setting is not in the repository, so the code cannot tell which is live (AUDIT §5.1). Every FA blocker holds on both, except the missing voucher PDF, which is certain only on the new engine. No batch depends on knowing it: each quotation screen shows what the server returns and claims nothing the server did not send.

| Problem | What goes wrong | In this plan | Waits for |
|---|---|---|---|
| FA F1, second press (G03-P1, blocker) | "Save quotation" stays on after a save, so pressing it again in the same sitting takes another number, on both quotation engines | batch S1: the line "Saving these changes gives this quotation a new number" shows from the moment a save succeeds, so it covers this press too; the button is not switched off, because whether a second number is ever wanted is BF-01's question | **BF-01** |
| FA step 9 (corrected; G03-P8) | "Paid Closed" creates no booking, while the builder's note says any confirmed status does and the "Confirmed — bookings created" tile counts it | batch 7: the status confirmation says "This creates a booking number" only for Confirmed, Partially Paid and Fully Paid, and says plainly that "Paid Closed" creates none; batch 1: the tile's count follows BF-89 | BF-82, BF-89 |
| FA step 9 (Sheets engine) | when the workbook made the booking but its number is not found yet, staff read "the booking could not be created" | batch 7: the result reads "Status saved. The server says:" followed by the server's own sentence, which is true both for a real failure and for a number not found yet | none |
| FA F3 (corrected; G04-P31) | no voucher PDF on the new engine; on the Sheets engine only if the Sheets system sends a link back | batch 2: the PDF actions work when a link comes back; otherwise "Voucher issued. The PDF is not available yet" | BF-100 |
| FA F31 (in FA's blocker list) | "Mark paid › receipt" always fails for a sales agent outside Accounts, by the rules in the repository, so the agent who ran the sale cannot record its payment | batch 16: the refusal says in plain words that only Accounts can record a payment in the books and that nothing was recorded; hidden or greyed for them follows D3-Q4 and BF-54; Accounts records it from the "Not yet in the books" list once BF-22 allows that list (batches 13, 16) | **BF-22**, BF-54, D3-Q4 |
| FB step 1b | enquiries and bookings sent through the enquiry, trip-plan, package and visa booking forms of mavensflytravel.com never appear on the Procurement Desk (campaign-page requests do): the server sends them to suppliers itself, and they are listed only in Leads & CRM, so none of the desk's compare, approve and issue steps applies to them | outside (public website and server). Batch 24: one line on the list says that requests from the website's own forms are not listed here and are found in Enquiries, while campaign-page requests are; until BF-160 is answered the desk only says so | BF-160 (follows from BF-123) |
| FB step 3a | the send preview checks only "Active", "Include in auto fan-out" and the service, so it can name suppliers who get nothing; when it finds nobody, Send is switched off, even for a campaign whose own suppliers the server would use | batch 28: the preview is titled as the suppliers the console expects to reach and names what it does not check (the cap, 5 unless changed or the campaign's own limit; Backup suppliers held in reserve; campaign routing); the per-supplier result after sending (KP-070, kept) says who was really asked; for a campaign request an empty preview no longer switches Send off, and the server's answer is reported | none |
| FB step 5c (G06-P1, G06-P2, blockers) | for staff outside Accounts the bill is refused after the price is already on the customer's tracker, and the server still emails the customer and sends a WhatsApp, while the screen says "nothing was changed" (read from the code and the rules in the repository) | batch S4: "Approved. The vendor bill could not be posted from your account." also says the customer is being sent the quotation as usual; batch 26: the confirmation says so before the press | **BF-10** |
| FB step 5c (BF-10, BF-12) | the success line always ends "vendor bill posted", whatever the books did; three saves after it can fail unseen | batch S4: the bill line reads the result the posting step already returns (posted, re-synced, unchanged, nothing to post, stopped by a voided bill); whether the three hidden failures are shown with "Try again" is BF-12 (batch 26) | BF-10, BF-12 |
| FB step 5c (BF-13) | with no price comparison, the customer is quoted the supplier's cost with no margin | batch 26: the confirmation says "No margin applied: the customer will be quoted the supplier's cost" (today's rule, said out loud) | BF-13 |
| FB step 5c (corrected; BF-11) | approving a different supplier later rewrites the one bill already in the books to the new supplier, amount and today's date, even after payment; a voided bill silently stops the new one (a second press of Approve normally re-syncs the one bill rather than adding a second) | batch 26: the confirmation says what happens to the bill already in the books; the result line says when a voided bill stopped the posting | BF-11 |
| FB step 5d (BF-15) | with auto-send on, the other quotes stay pending with "Approve" live, and nothing shows that a quote was sent or held automatically | batch 26: a quote the server sent or held automatically is marked so on its tile, from the stamps the server already writes; "Approve" on another quote then warns that the customer was already quoted | BF-15 |
| FB step 7 (corrected; G06-P8) | "Confirmed" changes the winning supplier's sheet row to "QUOTATION WON — CONFIRMED"; the code sends the supplier no WhatsApp on this path (the Gateway's own script was not read) | batch 25: the status confirmation names the customer's tracker and, for "Confirmed", the supplier's sheet row | BF-83 |
| FB step 7 (BF-83) | "Set final rate" always moves the request to "Rate selected", so on a confirmed or payment-pending request it moves it back | batch 27: the final-rate dialog says it will move the request to "Rate selected" when it will | BF-83 |
| FB step 8 | "Need booking" and "Payment received" fail with "no selected vendor recorded — approve a quotation first" on a request whose suppliers were not asked through the automatic send, although the approved quote is on screen | batch 27: when the server has recorded no chosen supplier, the button says so before the press instead of failing after it; the fix itself is on the server (outside) | BF-17 (no question of its own) |
| FC A2 (G10-P3) | a later step fails after a voucher is saved: "Voucher failed", and Save again posts it twice under a new MF-VCH number | batch 36: once the entry is saved, the form names its reference and reports a later failure as a warning | none |
| FC A4 (G11-P64) | the journal success page says "posted" for an entry saved as pending | batch 37: the page says "sent for approval" when it was | BF-35 |
| FC A11 | "From Booking" offers the newest 100 website bookings of any status and never shows it, so a pending or cancelled booking can be picked and its sale posted | batch 40: each booking shows its status; whether such bookings may be offered at all is a rule, not changed here | BF-23 |
| FC A16 (G11-P42) | "Account enabled" switched off leaves a finance user every right | batch 41: the switch is shown as changing nothing today, never as access control | BF-55 |
| FC A8 (corrected; G11-P31) | a supplier's "Account statement (PDF)" also opens with "Visas only" on, hiding its bills outside Visas | batches 35 and 37: every statement says which departments it shows | BF-45 |
| FC A3 (corrected) | the six routes for a sale and three for a receipt recognise each other only by accident, when a visa import row's "Ref" is typed as the invoice number | wording only (section 5.3); no posting route is changed | BF-23 |
| FC A3 (minor) | Posting Center says every posting updates ledgers, statements and reports "instantly", untrue for pending entries | batch 36: the claim is dropped | none |
| FC A10 (corrected) | the Bank Book also picks accounts by their group, so with the default chart it lists Cash in Hand and repeats the Cash Book; BF-41 now says so too | batch 39: the Bank Book says which accounts it includes; BF-41's question stands | BF-41 |
| FC B3 | currency rates, "Card payments" and the Meta Pixel and GTM IDs reach only the old storefront, not mavensflytravel.com | batch 51: the three cards say so, as the catalogue screens do (FD F1) | BF-123 |

---

## 5. The flows after the redesign

From D1 §4 (sales, procurement, accounts, admin) and D3 §5 with AUDIT §5.5 and §5.6 (catalogue, campaigns). Each step says what the screen does after the redesign and which answer it waits for; **until an answer arrives, the step shows today's behaviour in honest words**.

### 5.1 Sales: enquiry › quotation › send › accepted › voucher › invoice › payment

**Before:** five islands joined by memory: at least 43 clicks before a service line is typed, the customer's name and phone typed up to 3 times, payment state in 5 unconnected places (FA). A sales agent outside Accounts cannot record the payment on the invoice at all, by the rules in the repository (FA F31).

| # | Step | After | Waits for |
|---|---|---|---|
| 1 | An enquiry arrives | the enquiry record page; each field saves in place with "Saved" or the reason (G12-P2, G12-P3, G12-P20); tap-to-call and tap-to-chat; **main button: Create quotation** | BF-101, BF-118 |
| 2 | Start the quotation | the popup (KP-002) opens with name, WhatsApp, email and notes filled (FA F5) | none |
| 3 | Build | the builder at its own address; step rail, validity indicator and autosave untouched (KP-001, KP-003); Esc and Back ask first (G03-P4) | BF-03, BF-68, BF-69 |
| 4 | Save | one result panel at the top on every step: number as issued, PDF state, next step (G03-P2, FA F6); on a saved quotation the line "Saving these changes gives this quotation a new number" (G03-P1), shown from the moment a save succeeds, because a second press of "Save quotation" in the same sitting also takes a new number, on both quotation engines (FA step 5) | **BF-01**, BF-99 |
| 5 | PDF | the panel shows theme and language with "Change"; **the pickers and the pre-print language question are not moved or changed** (KP-008, KP-009) | BF-95, BF-96 |
| 6 | Send | **main button: Send on WhatsApp** to the quotation's own number (G04-P58, FA F15); then "Mark as Sent" (the existing status call, FA F7) and "Mark enquiry as Quoted" | BF-102, BF-89 |
| 7 | Follow up | the "Follow-up needed" segment opens exactly its rows (KP-017); validity in the rule's own words, with no date drawn that the server has not sent: the period is a server setting on the new engine; on the Sheets engine it is decided in the workbook, which was not read (FA step 8) | BF-07, BF-89, BF-110 |
| 8 | Customer accepts | **main button: Customer accepted**; a confirmation names the status and says what it does: "This creates a booking number" for Confirmed, Partially Paid or Fully Paid, and plainly that "Paid Closed" creates none (today's server rule); runs the existing status call once, then links the new MFLY-BKG number (G03-P8, FA F8); a booking number not found yet is reported in the server's own words, not as a failed booking (FA step 9) | **BF-82**, BF-81 |
| 9 | Hand to operations | "Add to Bookings" opens Add booking prefilled (FA F2, G04-P40) | N3, BF-33, BF-116 |
| 10 | Voucher | **main button: Issue voucher**, confirmed, progress in seconds, the result names the number; issued vouchers stay listed (G04-P29, G04-P30, G04-P59); voucher picker kept (KP-057); vouchers stay price-free; the PDF opens when the server sends a link with the number (only the Sheets engine can), otherwise "The PDF is not available yet" (G04-P31, FA F3) | BF-08, BF-100, BF-87 |
| 11 | Invoice | "Raise invoice" from the Bookings record prefilled as today; from the quotation booking prefilled with the customer and the quotation number only, lines waiting for PQ-2 (FA F10); sales staff see "Saved. Accounts will post it to the books" and "Not yet in the books" (FA F11); amounts read back (G11-P61) | **BF-31**, **BF-22**, BF-18, BF-23, PQ-2 |
| 12 | Payment | **main button on an unpaid invoice: Record payment**; until answered, "Receive the full balance" with today's posting (G11-P16); the builder's payments list labelled for what it is (G03-P37); for staff outside Accounts the posting is refused today by the rules in the repository, so a refusal says in plain words that only Accounts can record the payment and that nothing was recorded, and Accounts records it from the "Not yet in the books" list once BF-22 allows that list (FA F31) | **BF-24**, **BF-22**, BF-02, BF-25, BF-26, BF-54 |
| 13 | Close the enquiry | the enquiry's Related strip shows the booking (G08-P60) | BF-86 |

**Order kept exactly** (FA): save returns the number › the PDF is rendered and stored › Confirmed, Partially Paid or Fully Paid makes the booking on the server ("Paid Closed" does not) › the bookings list shows it › the voucher is issued, refused if it carries amounts. Status, scope, client type and theme go to the server as their display words, so renames on screen go through a display map. Only the invoice path posts to the books; Bookings never posts. Which quotation server answers is set on the live server; the steps above hold on both engines and show only what the server returns (section 4.10).

### 5.2 Procurement: request › suppliers › quotes › approval › hold › issue › voucher

**Before:** after approval the board goes blind: no status, column or tile for "asked to hold", "held", "told to issue", "issued" or "voucher issued", and twelve facts the server writes are never shown (FB; the verified study adds a thirteenth, the server's verdict on the customer email). Enquiries and bookings from the forms on mavensflytravel.com (enquiry, trip plan, package and visa booking) never reach the desk at all; campaign-page requests do (FB step 1b; BF-160). **After:** the request becomes a record page whose main button always names the next step, with a "Next step" column on the list and a stage strip on the record, built from facts the server already writes.

| # | Step | After | Waits for |
|---|---|---|---|
| 1 | New request | side sheet ending on the same delivery result as "Send to suppliers" (G07-P1, G07-P2, G07-P91, G07-P92); requests from the website's own enquiry and booking forms are not on the desk (they are in Enquiries; campaign-page requests are) and the list says so in one line; bringing them here is server work outside this plan (FB step 1b) | BF-136, BF-137, BF-123, BF-160 |
| 2 | On the desk | list with the KPI strip kept, one search (G05-P13), a "Next step" column (display only, nothing written), scrolls on a phone (G05-P9) | none |
| 3 | Send to suppliers | main button while not sent; the send preview is titled as the suppliers the console expects to reach and names what it does not check (the cap, Backup suppliers held in reserve, campaign routing), an empty preview no longer switches Send off for a campaign request, and the per-supplier result says who was really asked (FB step 3a, KP-070); "No supplier matched" shows the server's reason with a link to the screen that fixes it; "Refresh supplier sheet row (no messages sent)" under More (G05-P20, G06-P52) | BF-129, BF-133, BF-134, BF-94 |
| 4 | Quotes come back | quotes appear on the record; "Sync all" under More with an honest count (G05-P8, G06-P46) | none |
| 5 | Compare and approve | **main button: Approve and send to customer**: one confirmation listing what it records and what the server then sends: the price on the customer's tracker at once; an email to the customer; a WhatsApp to the customer that by default waits 15 minutes and is dropped if the email is opened first (at once when there is no email address); each supplier asked marked won or lost in their sheet; it also says when no margin applies (BF-13) and what happens to a bill already in the books (BF-11); runs the existing approve chain once; one result line per step, read from what each step returned, so the bill line says posted, re-synced, unchanged or stopped by a voided bill (G06-P1, G06-P2, G06-P87); for staff outside Accounts: "Approved. The vendor bill could not be posted from your account", and that the customer is still sent the quotation (by the rules in the repository); a quote sent or held automatically is marked so, and "Approve" on another quote warns that the customer was already quoted (FB steps 5c and 5d) | **BF-10**, BF-11, BF-12, BF-13, BF-15, BF-19, BF-130 |
| 6 | Customer quoted | "Email the quotation again", "WhatsApp the customer", "Quotation PDF" under More, each with progress and "last sent" (G06-P31) | BF-97, BF-131 |
| 7 | Customer confirms | "Change status" sheet with a confirmation that says who will be told: the customer's tracker, and for "Confirmed" the winning supplier's sheet row; the console's server sends the supplier no WhatsApp on this path, and the screen claims nothing about the sheet's own script, which was not read (G06-P8); "Set final rate" uses the money box (G05-P6) and says when it will move the request back to "Rate selected" (FB step 7) | BF-83, BF-18 |
| 8 | Ask to hold | **main button: Ask <supplier> to hold**, seconds counter, cannot be pressed twice; the stage strip shows "Asked <time>" (G05-P53); when the server has recorded no chosen supplier (the suppliers were not asked through the automatic send), the button says so before the press instead of failing with "no selected vendor recorded", and the same holds for step 9; the fix is on the server (FB step 8) | **BF-17** |
| 9 | Payment received | **main button: Payment received: tell <supplier> to issue**; honest "still running" (G06-P82) | **BF-17**, BF-24 |
| 10 | Issued, voucher | **main button: Issue voucher** (same number each press); the voucher opens from a link, not a delayed tab (G04-P53, G06-P81) | BF-54 |
| 11 | Into Bookings | "Add to Bookings" prefilled | N4 |
| 12 | Cancel | "Cancel request" at the bottom of More; the confirmation says what happens to suppliers and the bill today | BF-16 |

**Order kept exactly** (FB): the request create sets off the server fan-out; the retry flags keep their shapes; selecting a quote triggers the customer messages and the won / lost marks in the suppliers' sheets; the approve chain is called once and never recomputed on screen; 24 gateway actions and the voucher call unchanged; the request number unchanged. The 13 rule rigs that read the desk's source have their strings extracted before it is touched.

### 5.3 Accounts: bill › collect › pay › close the month

**Before:** a sale can enter the books six ways and a receipt three, and in practice no route checks the others (they meet only by accident, through a visa import row's "Ref"); invoices raised outside Accounts are never posted and nothing lists them; posting shows nothing, not even its reference; reconciliation has no finish (FC). **After:** the Accounts group is ordered by these four jobs, Home shows the waiting work, every tile opens its list, every posting ends with its reference.

| Job | After | Waits for |
|---|---|---|
| Bill | "Not yet in the books" status and list; "Post to ledger" for Accounts; amounts read back; Delete hidden or greyed for those who cannot (G11-P10, G11-P13, G11-P61) | **BF-22**, BF-18, BF-54, BF-78 |
| Collect | "Record payment" (today "Mark paid › receipt" works only for Accounts, by the rules in the repository, FA F31); one "Statement" per customer and supplier, each saying which departments it shows: a supplier's opens with "Visas only" today, like a customer's (G10-P22, G11-P16, G11-P31, FC A8) | **BF-24**, **BF-45**, BF-26, BF-27 |
| Pay and record | the result inside the form: "Saved as MF-VCH-…" with "Open entry" (G10-P11, G10-P12); a failure after the entry is saved is a warning under that reference, so Save is not pressed again for a second entry (G10-P3); Record a transaction no longer promises that postings update everything "instantly" (FC A3); an "Awaiting approval (N)" segment with Approve and Return, each confirmed and reported (G10-P7); a pending journal never called "posted" (G11-P64) | **BF-35**, BF-23, BF-38, BF-39 |
| Close the month | Match bank statement shows the difference with its sign, a result per tick, and "Finish matching" (G11-P2 to G11-P4); reports open as pages with dates and Refresh, never empty books while loading (G10-P1); every profit figure says where it comes from; the Bank Book says which accounts it includes (with the default chart it also lists Cash in Hand, FC A10) | N9, BF-29, BF-39, BF-41, BF-42 |
| Costing | Booking file profit gets search (G10-P32); "From booking" shows progress and a result (G10-P8) and each booking's status (FC A11); a cost line is never dropped silently (G10-P2, G10-P6) | BF-23, BF-37, BF-46 |
| Overview | every Money overview tile opens its list; blocks a person cannot read are not shown (G02-P45) | BF-34, BF-54, BF-57 |
| Setup | under Setup; read-only with "Only the owner account can change live pricing" or hidden (G11-P8); number boxes read back (G11-P1); finance ticks that do nothing, and an "Account enabled" switch that changes nothing, shown as such (G11-P62, G11-P42) | **BF-54**, **BF-55**, BF-43, BF-44, BF-56 |

**Order kept exactly** (FC): numbering MF-INV, MF-INV-B2B, RCP, -ADV, -TAX, -REFUND, MF-VCH, MF-VCH-BK, MF-FILE, JV, MF-IMP; receipt = full balance until BF-24; refunds and the currency check unchanged; tax as a separate journal. "Record payment" and "Post to ledger", if approved, call the existing posting code, never new arithmetic.

### 5.4 Admin: sign-in, staff, settings, alerts, "did it go out?"

| # | Step | After | Waits for |
|---|---|---|---|
| 1 | Open the console | one launch screen for every wait; plain sentence first, technical text under "Details" (G01-P21, G01-P22, G01-P23) | none |
| 2 | Sign in | inline checks; one plain message that never reveals which emails exist (G01-P16, G01-P17, KP-158) | BF-108 |
| 3 | First login | Sign out on every front-door screen (G01-P38); refusal and lost connection told apart (G01-P1); forced password change kept (KP-159), every failure reported (G01-P2) | **BF-51**, BF-63 |
| 4 | No access | "No access yet" with "Ask the CEO office", naming "Staff and access" (G01-P10) | none |
| 5 | Add a staff member | one guided sequence (details, department, role with its ticks, finance role for Accounts), written to the same two records as today, ending on a page that says what was created (G14-P1, G14-P2, G14-P5) | **BF-52**, **BF-53**, **BF-55**, BF-56, BF-62, BF-67 |
| 6 | Suspend or delete | a confirmation naming the person and the consequence (G14-P3, G14-P7) | BF-52 |
| 7 | Settings | sub-pages with addresses; nothing saveable until stored values load; one sticky Save; leave check (G14-P20, G14-P22, G14-P23, G14-P25, G14-P55); the currency-rate, "Card payments" and tracking cards say they reach only the old storefront, not mavensflytravel.com (FC B3) | BF-48, BF-124, BF-141, BF-123 |
| 8 | Alerts and messages | one place per event: the owner's rules in Settings › Notifications, each person's own choices under My notifications, wording under Staff WhatsApp messages (G01-P44, G07-P93) | BF-60, BF-76, BF-109, BF-125, BF-138 |
| 9 | Did it go out? | the Activity log is the one place: a word per row (Sent, Waiting, Held, Failed), search, dates, each row opening its record (G02-P32, G02-P39, G02-P41) | BF-94, BF-107 |
| 10 | Lead sheets | "Connect a sheet" as one guided sequence: link › map columns › test › switch on (G14-P40) | BF-65, BF-127, BF-128 |

**Order kept exactly**: sign-in › staff record read with retries › forced password change › console; a person may change only their own password flag and alert choices; only overrides are stored in the owner's rules; the health banner's three strikes (KP-163).

### 5.5 Website catalogue: package, fare, rate, visa or wording › save › the website

**The decisive fact**: nothing saved here reaches mavensflytravel.com, while the screens say it does (FD F1). **Until BF-123 is answered, the editors say "Saved" and make no claim about the website, and no "Publish" button is drawn.** After the redesign: one main button per list; the money box reads back every price (G13-P2, G13-P3, FD F4, FD F15); show, hide, reorder and delete each answer with a result, with "Undo" where it is real (G13-P6 to G13-P10, FD F8); "New visa" asks before replacing a visa at the same address (G13-P25); the import says which file type it takes and its sample matches (G13-P1); the seed buttons sit under More with a confirmation (G13-P14, BF-74); the settings tabs say who may change them (G13-P20). Kept: KP-135 to KP-144. Batches 42 to 47; problem placement in section 4.9.

### 5.6 Campaign pages: create › route › save › publish › leads › results › pause

After the redesign: the editor is a full-height panel with sections, plain labels instead of "Slug", "H1" and "ISO date-time" (G12-P15), one date format (G12-P16), a leave check (G12-P6), the routing panel locked until loaded (FE-8), and a clear mark on every field that changes a live page at once (FE-1, BF-151); "Publish changes" on a live campaign waits for BF-91 (G12-P4); Pause and Archive are confirmed (G12-P5); the seed button appears only on a list that is truly empty, not merely filtered, and asks first, naming what it resets (G12-P1); whether it refuses when the Saudi page already exists is held for BF-75; cards link to their leads and results (FE-11). Kept: KP-130 to KP-132, KP-124 to KP-127, KP-129. Batches 48 and 49; problem placement in section 4.9.

---

## 6. Delivery: the 65 batches

### 6.1 How every batch is delivered

**In plain words.** A batch is one screen or one flow, small enough to be photographed, checked and undone on its own. It is called done only when every check below is green and its before and after pictures and its one-sentence changelog are ready to look at on a phone. Each batch is one branch, merged as one commit into a redesign integration branch, never into `main`, until D3-Q1 is settled: a green run on `main` deploys the console and publishes the database rules unpublished since 2 October, and batch 0.1 carries the density repair that would make that run green (AUDIT §3). **Merged is not live**: nothing reaches the live console until D3-Q1 is settled and you approve the release.

**The standard nine checks** (every batch, from D3 §2.0):
1. `flutter analyze`: no issues.
2. `flutter test --exclude-tags golden`: every test passes (today 1,318 pass; the 13 golden failures are excluded by the pipeline, BL).
3. The five source guards: `check_glyphs`, `check_toolbars`, `check_contrast`, `check_motion`, `check_package_consistency`.
4. The other pipeline checks, because a batch must be green both in the server image and in the GitHub pipeline (the server image's public-site checks `check_links`, `check_meta` and `check_schema` are not run, as in BL and AUDIT §3, because no batch touches the public site): `check_density`, `check_dialog_actions`, `check_glossary`, `check_vouchers`, `check_deadfields`, `check_owner_docs`, `check_campaign_fields`, `check_sharing`, `check_intake`, `check_indexes`, and every rig under `tool/rules/` (all 76 `*.test.mjs` files, run against the Firestore emulator exactly as the GitHub pipeline runs them; 16 of them read console source as text, and their required strings are listed before a file is touched). BL did not run the rigs, so batch 0.1 runs all 76 once to record their starting state; because batches do not merge into `main`, the pipeline will not run them for us.
5. `check_routes_parity` and `check_spa_fallback` (no route added; the console stays at `/admin`).
6. The release build: `flutter build web --release --no-web-resources-cdn`.
7. Size: `precompress.mjs` then `check_bundle_size.mjs`: `main.dart.js.br` not above today's 1,007,011 bytes (budget 1,050,000, "trim, never raise"); the console part measured and written in the changelog, and held to its budget once D2-Q3 is approved.
8. Before and after pictures at 1440×900 and 390×844, light and dark, for every screen in scope, plus one 390 px picture per screen with reduced motion emulated (section 3.3).
9. A look by eye at 390 px: no overflow, no sideways page scroll, the main button within reach (the toolbar and dialog guards cannot see custom parts).

**Tests first, then pixels.** Before a file is touched, the strings the rule rigs and tests read from it are listed (GR item 13). Every part renders the Material widget the tests look for, so tests change only where words change on purpose, in the same commit.

**Rollback.** No batch changes a gateway action or payload, a number format or a price, and no batch changes a stored value unless an owner answer allowed it (D3-Q5, BF-142, N3, N8, BF-31, PQ-1, PQ-3 (b)). Reverting a batch's merge commit restores today's screens exactly; values already written under such an answer stay as written, and that batch's changelog says so. Batches that rewrite the owner's documents or re-point test pins revert those in the same commit. Reverting a safety batch brings its silent fault back, and its changelog says so.

**Risk.** *Low*: a small read-only or rarely used screen. *Medium*: a daily screen or many pinned labels, but no write path changes. *High*: money, numbers or a chain of server calls, or many tests and rigs read the file: these get the closest reading and a second reviewer.

**Order, and why.** The camera first; then the safety repairs, which stop money and work being lost every day; then the design system; then highest use first (quotations carry most of the keep list and two blockers), the frame (Home's tiles and every Related link need addresses), Home and the rest of Sales, Bookings, the two largest bespoke areas once the parts are proven (Supplier requests, Accounts), the Website group, and Setup, which is set once and used rarely.

### 6.2 The safety-repair batches (S1 to S5)

**In plain words.** These are faults in the screens themselves, not in the business rules: a box that saves 0 when you type 85,000, a save that fails without telling anyone, rows you cannot reach, a form that throws away your typing. Each repair changes only what the screen shows or asks; no price, number format, gateway call or stored field shape changes. They run straight after batch 0.1, in today's look. **46 of the 48 blockers are here: 30 go ahead at once, 16 are held until one answer each**; the rest of each batch ships without them. The other two blockers need a business answer before any screen can change: G08-P1 (booking stages never move, BF-84, batch 20) and G08-P2 ("Raise invoice" never links back, BF-31, batch 20).

**The money box before BF-18 is answered** ("interim mode", D2 §3.6): the box is given the screen's own way of reading a number and compares it with what was typed. If they agree, it shows "Will be saved as Rs 85,000" and Save goes ahead exactly as today. If they disagree, Save stops: "This box would save Rs 0 for '85,000'. Type it as 85000." Nothing that saves correctly today changes; a save that would have stored the wrong number is stopped. This needs one yes (**D3-Q6**) because a save that used to "work" will now stop.

| Batch | Problem | Screen | Today | Repair (screen layer only) | Owner |
|---|---|---|---|---|---|
| S1 | G04-P1, G04-P2 | G04-S1, G04-S8 | quotation and booking lists cannot scroll past the first screen | one vertical scroller, header fixed | go ahead |
| S1 | G03-P4 | G03-S5 | edits to a saved quotation lost on Back or Esc | leave check; shortcuts unchanged (KP-014) | go ahead |
| S1 | G03-P3, G04-P5 | G03-S8, G04-S5 | autosave or Duplicate overwrites the unfinished draft | when a draft is already stored, the new or duplicated quotation is not autosaved until the person chooses "Continue the draft for <customer>" or "Start new (replaces that draft)"; otherwise autosave is unchanged (4 s, on close, slot cleared on save, KP-001) | go ahead (BF-68 later) |
| S1 | G03-P2 | G03-S16 | the save result only at the bottom of the last step | the same result box (KP-006 words) at the top on every step, plus a toast | go ahead |
| S1 | G03-P1 | G03-S21 | a corrected quotation, or a second press of Save in the same sitting, gets a new number without a word | words only: "Saving these changes gives this quotation a new number.", shown from the moment a save succeeds (FA step 5) | **held: BF-01** (the line is BF-01's own option b) |
| S1 | G04-P29 | G04-S11 | issued vouchers vanish when the tab is left | the session list survives tab switches; last voucher on its row | go ahead (BF-08 untouched) |
| S2 | G08-P5, G08-P6 | G08-S18, G08-S17 | the service and cancel dialogs close before saving and fail silently | stay open with a busy Save; close only on success; reason inside | go ahead |
| S2 | G08-P3, G08-P4 | G08-S17, G08-S18 | refund, price or travellers typed with a comma saved as 0 | money and count boxes in interim mode | **held: D3-Q6** (BF-32, BF-33 kept) |
| S2 | G08-P20 | G08-S18 | empty dropdowns silently set to their first option | leave them empty with "Choose…" | **held: BF-116** |
| S2 | G08-P8 | G08-S20 | a second save from the same lead silently returns the first booking | "This lead already has booking <number>. Nothing new was saved." | go ahead (BF-86 untouched) |
| S2 | G09-P1 | G09-S5 | an uploaded PDF cannot be opened | Open in new tab and Download | go ahead |
| S2 | G09-P2 | G09-S11 | one click deletes a cost line | a confirmation naming the line and amount | go ahead (BF-37 untouched) |
| S2 | G12-P2, G12-P20 | G12-S12, G12-S16 | lead changes fail silently | each write awaited; "Saved" or the reason beside the field | go ahead |
| S2 | G12-P1 | G12-S20 | on a filtered empty list the seed button overwrites the live Saudi page | filtered-empty message ('No campaigns match this filter' + Clear filter), so the seed button no longer appears when campaigns exist; pressing the seed now asks first and names what it resets (status, counters, routing, dates) | go ahead; **whether the seed refuses when the campaign already exists is held for BF-75** |
| S3 | G11-P61, G11-P1, G10-P6, G13-P2, G13-P3 | G11-S8, G11-S13, G10-S16, G13-S14, G13-S8 | invoice price, tax %, cost line, website rate, group fare and seats misread as 0 | money, percent and count boxes in interim mode; a line is never dropped without a message | **held: D3-Q6** |
| S3 | G10-P4 | G10-S8 | the cash or bank box shows one account and posts to another | the box shows the account the entry will really post to ("Cash, switched off", or "Cash, not marked as cash or bank") and a line under it saying so; whether entries may post to such an account or must choose another is a new owner question, **PQ-3** | go ahead (display only); posting rule held for PQ-3 |
| S3 | G10-P8, G10-P2 | G10-S15 | "From Booking" looks dead; a half import says "Import failed" | skeleton and Try again; "File created, sale NOT posted" | go ahead ("Post sale now" needs BF-23) |
| S3 | G13-P4, G13-P8, G13-P21 | G13-S3, G13-S7, G13-S29 | package save and two switches fail silently | awaited, with a toast or the reason | go ahead (BF-54, BF-64 untouched) |
| S3 | G13-P25 | G13-S17 | a new visa at an existing address silently replaces it | "A visa at /<address> already exists. Replace it?" (KP-142 kept) | go ahead |
| S3 | G13-P1 | G13-S36 | the sample template is Excel; the picker takes only CSV | sample as CSV, "CSV file" beside the button | **held: D3-Q7** (the file is outside the console folder) |
| S4 | G05-P4, G05-P6 | G05-S12, G05-S19 | margins "12%" saved as 0; "185000.50" becomes Rs 18,500,050 | percent and money boxes in interim mode; final rate guarded with progress | **held: D3-Q6** (BF-20, BF-83 untouched) |
| S4 | G05-P60, G05-P5 | G05-S12 | the margins form saves 0 over stored margins before they load; a blank currency box deletes the rate | locked until loaded; removing a rate is an explicit, confirmed "Remove" | **held: BF-19** |
| S4 | G06-P1, G06-P2 | G06-S6 | a half-failed approval shows a raw error; non-Accounts staff are told nothing changed, while the customer is still sent the price (by the rules in the repository) | one result line per step, read from what each step returned: "Approved. The vendor bill could not be posted from your account. The customer is being sent the quotation as usual."; the bill line says "posted" only when it was (FB step 5c) | go ahead (BF-10, BF-12 later) |
| S4 | G06-P3 | G06-S7 | Revise, Reject and Reopen fail silently | guarded, every failure reported | go ahead |
| S4 | G06-P4 | G06-S18 | saving a supplier wipes its sync history | stored sync fields carried through unchanged | **held: BF-142** |
| S4 | G06-P79 | G06-S18 | "no service ticked = hears about every request"; the server sends nothing | the true sentence: "With no service ticked, this supplier receives no requests." | go ahead (BF-133 later) |
| S4 | G07-P19 | G07-S3 | unreadable pipeline settings open as a blank saveable form | "Couldn't load" with Try again | go ahead |
| S5 | G01-P1 | G01-S10 | new staff told "connection problem", no Sign out | Sign out (also G01-P38); refusal and lost connection told apart | go ahead ("Confirm your email" needs BF-51) |
| S5 | G14-P2 | G14-S6 | a failed staff save shows nothing, may leave a half-created login | banner naming what failed and what was done | go ahead |
| S5 | G14-P1 | G14-S7 | re-creating a login shows a password that does not work | "This email already had a login; the password shown was not set." | go ahead (reset email: BF-52) |
| S5 | G14-P40 | G14-S25 | editing a paused sheet connection switches it on | the stored on/off state carried through and shown | **held: D3-Q5** (it changes a stored value) |

### 6.3 The batches in order

The 65 batches in delivery order, generated from the batch records in [D3-screens.json](plan/D3-screens.json) (detail per batch in D3 §2.2). For each: what staff will notice, scope (screen ids), what it resolves, what must be answered first (bold in section 9) and what only shapes it later, the keep items and the tests that pin them, the checks beyond the standard nine, and the rollback. The standard nine (section 6.1: analyze, tests without goldens, the five guards, the other pipeline checks, routes parity and SPA fallback, the release build, the size check, before and after pictures at 1440 and 390 px, the look by eye at 390 px) run on every batch; a batch with no "Checks beyond" line runs exactly those nine, and says so. "Standard" rollback is section 6.1's.

**1. Batch 0.1 · Screenshot harness, before pictures and housekeeping** · risk low · 0 screens
- *Staff notice:* Nothing you can see changes. We set up the camera that photographs every console screen at computer and phone width, take the "before" pictures, and tidy unused code.
- *Scope:* no screen redesigned.
- *Answer first:* D3-Q2, D3-Q3. *Shapes it later:* D2-Q3.
- *Checks beyond the standard nine:* harness runs and writes docs/admin-redesign/screenshots/before/ (at least 222 images: 37 sections x 2 widths x 3 states) without a screen throwing; check_density passes after the one-line marker on quotation_new_flow.dart:139 (BL, commit f99db3c); tool/rules/ required strings extracted for every file the plan will touch (admin_hotel_desk.dart is read by 13 rigs); unused AdminColors/AdminSpacing/AdminRadius/AdminShadow/AdminType, MoneyText and ResponsivePage deleted with no analyzer issue; AppMeter is kept until the batch that re-points test/golden_console_test.dart:124 (a golden test the analyzer still compiles), and is deleted in that same commit; all 76 tool/rules rigs run once under the Firestore emulator to record their starting state (section 6.1, check 4).
- *Rollback:* Revert the commit. The harness lives in tool/shots/ (outside test/ and outside the app), so removing it changes nothing staff see.

**2. Batch S1 · Safety repairs: quotations** · risk medium · 8 screens
- *Staff notice:* Quotation and booking lists scroll to every row; the builder asks before you leave unsaved work; a new or duplicated quotation can no longer silently replace your unfinished draft; the save result shows on every step; vouchers you issued stay listed.
- *Scope:* G03-S5, G03-S8, G03-S16, G03-S21, G04-S1, G04-S5, G04-S8, G04-S11.
- *Resolves:* 8 problems, blockers G04-P1, G04-P2, G03-P4, G03-P3, G04-P5, G03-P2, G03-P1, G04-P29.
- *Held inside the batch until answered:* G03-P1 (for BF-01).
- *Answer first:* nothing. *Shapes it later:* BF-01, BF-68.
- *Added after FA, FB and FC were verified (section 4.10):* the "new number" line (held for BF-01) shows from the moment a save succeeds, because a second press of "Save quotation" in the same sitting also takes a new number, on both quotation engines (FA step 5).
- *Keeps:* KP-001, KP-002, KP-004, KP-005, KP-014, KP-015, KP-018, KP-019, KP-020, KP-021, KP-022, KP-023, KP-024, KP-025, KP-029, KP-030, KP-031, KP-058; tests kept green: quotation_phase2_test.dart, phase1_wizard_test.dart, quotation_adapter_test.dart, quotationadapter.test.mjs, quotation_pdf_actions_test.dart, console_states_test.dart, check_contrast.mjs, quotation_console_phase1_test.dart, quotationnative5.test.mjs, admin_redesign_golden_test.dart, phase1_goldens_test.dart.
- *Checks beyond the standard nine:* quotation_phase2_test, quotation_console_phase1_test, quotation_pdf_actions_test pass with "Restore draft", "Continue where you left off", "Discard draft", "Retry save with the SAME number" unchanged.
- *Rollback:* Revert the commit. Note: reverting brings the silent faults back.

**3. Batch S2 · Safety repairs: bookings and enquiries** · risk medium · 8 screens
- *Staff notice:* Booking and enquiry changes no longer vanish without a word: each save waits, then says "Saved" or why not. With your yes to D3-Q6, a refund or price typed with a comma is no longer stored as 0. Uploaded PDFs open. Removing a cost line asks first.
- *Scope:* G08-S17, G08-S18, G08-S20, G09-S5, G09-S11, G12-S12, G12-S16, G12-S20.
- *Resolves:* 11 problems, blockers G08-P5, G08-P6, G08-P3, G08-P4, G08-P20, G08-P8, G09-P1, G09-P2, G12-P2, G12-P20, G12-P1.
- *Held inside the batch until answered:* G08-P3, G08-P4, G08-P20 (for D3-Q6, BF-116).
- *Answer first:* BF-116, D3-Q6. *Shapes it later:* BF-18, BF-32, BF-33, BF-86, BF-118, BF-75, BF-37.
- *Keeps:* KP-044, KP-046, KP-047, KP-048, KP-049, KP-050, KP-051, KP-053, KP-054, KP-127, KP-129, KP-131; tests kept green: booking_lens_test.dart, booking_quick_add_widget_test.dart, booking_costs_test.dart, gateway.test.mjs, doc_number_test.dart, attribution_labels_test.dart, rules.test.mjs.
- *Checks beyond the standard nine:* booking_quick_add_widget_test (Save & Open, Save & New, Save & Duplicate), booking_lens_test, booking_costs_test, booking_document_test pass.
- *Rollback:* Revert the commit. Note: reverting brings the silent faults back.

**4. Batch S3 · Safety repairs: money boxes and silent switches in accounts and the website catalogue** · risk medium · 12 screens
- *Staff notice:* With your yes to D3-Q6, invoices, tax, cost lines, website rates and group fares can no longer save "85,000" as 0. The cash or bank box shows the account the entry will really post to. Show/hide switches and package saves say whether they worked.
- *Scope:* G10-S8, G10-S15, G10-S16, G11-S8, G11-S13, G13-S3, G13-S7, G13-S8, G13-S14, G13-S17, G13-S29, G13-S36.
- *Resolves:* 13 problems, blockers G11-P61, G11-P1, G10-P6, G10-P4, G10-P8, G10-P2, G13-P2, G13-P3, G13-P4, G13-P8, G13-P21, G13-P25, G13-P1.
- *Held inside the batch until answered:* G11-P61, G11-P1, G10-P6, G13-P2, G13-P3, G13-P1 (for D3-Q6, D3-Q7).
- *Answer first:* D3-Q6, D3-Q7. *Shapes it later:* BF-18, BF-44, BF-90, BF-23, BF-64, BF-54, PQ-3.
- *Keeps:* KP-104, KP-105, KP-106, KP-107, KP-111, KP-118, KP-119, KP-135, KP-137, KP-138, KP-139, KP-141, KP-142, KP-143; tests kept green: import_refund_test.dart, doc_number_test.dart, booking_tax_split_test.dart, dashboard_and_aging_test.dart, finance_math_test.dart, fintxn_currency_test.dart, partymatch.test.mjs, parse_pkr_test.dart, docextract.test.mjs, b2cspeed.test.mjs, rules.test.mjs.
- *Checks beyond the standard nine:* invoice_ledger_test, invoice_advance_test, finance_math_test pass; check_package_consistency unchanged (no sample data touched).
- *Rollback:* Revert the commit. Note: reverting brings the silent faults back.

**5. Batch S4 · Safety repairs: supplier requests** · risk high · 6 screens
- *Staff notice:* Margins and currency rates can no longer be saved as 0 or deleted by a typo or a slow connection; the final rate is read back before saving; an approval that half-failed now says which step failed; editing a supplier stops claiming a rule the server does not follow.
- *Scope:* G05-S12, G05-S19, G06-S6, G06-S7, G06-S18, G07-S3.
- *Resolves:* 10 problems, blockers G05-P4, G05-P60, G05-P5, G05-P6, G06-P1, G06-P2, G06-P3, G06-P4, G06-P79, G07-P19.
- *Held inside the batch until answered:* G05-P4, G05-P60, G05-P5, G05-P6, G06-P4 (for D3-Q6, BF-19, BF-142).
- *Answer first:* BF-19, BF-142, D3-Q6. *Shapes it later:* BF-18, BF-20, BF-83, BF-10, BF-12, BF-54, BF-133, BF-77.
- *Added after FA, FB and FC were verified (section 4.10):* the approval result line is read from what each step returned (the bill line says posted, re-synced, unchanged, nothing to post, or stopped by a voided bill), and for staff outside Accounts it also says the customer is still being sent the quotation (FB step 5c; read from the rules in the repository, which may differ from the live ones).
- *Keeps:* KP-073, KP-074, KP-079, KP-088, KP-093, KP-095, KP-096; tests kept green: fx_quote_cost_test.dart, pdf_gallery_test.dart, costingprivacy.test.mjs, vendorpull.test.mjs, quotedoc.test.mjs, gateway.test.mjs, apigates.test.mjs.
- *Checks beyond the standard nine:* strings for admin_hotel_desk.dart extracted from the 13 tool/rules rigs before the edit; request_state_test, procurement_test, vendor_copy_test, desk_metrics_test pass; check_glossary passes.
- *Rollback:* Revert the commit. Note: reverting brings the silent faults back. Once BF-142 is answered yes, values this batch has written under that answer stay as written after a revert, and the changelog says so.

**6. Batch S5 · Safety repairs: sign-in and staff** · risk low · 4 screens
- *Staff notice:* A new staff member stuck on "Could not check your access" can sign out; a failed staff save says what failed and what was already done; re-creating a login no longer shows a password that does not work; editing a paused sheet connection no longer switches it on.
- *Scope:* G01-S10, G14-S6, G14-S7, G14-S25.
- *Resolves:* 4 problems, blockers G01-P1, G14-P2, G14-P1, G14-P40.
- *Held inside the batch until answered:* G14-P40 (for D3-Q5).
- *Answer first:* D3-Q5. *Shapes it later:* BF-51, BF-52, BF-128.
- *Keeps:* KP-145, KP-146, KP-160; tests kept green: permission_prereq_test.dart, booking_costs_test.dart, permissions_test.dart, phone_test.dart, staff_gate_test.dart.
- *Checks beyond the standard nine:* staff_gate_test, console_states_test (pinned permission sentence) pass.
- *Rollback:* Revert the commit. Note: reverting brings the silent faults back. Once D3-Q5 is answered yes, values this batch has written under that answer stay as written after a revert, and the changelog says so.

**7. Batch 0.2 · Colours, type and the console theme (light and dark)** · risk medium · 8 screens
- *Staff notice:* Every button, box, tab, menu and message in the console takes the new calm navy-and-white look at once. Dark mode keeps its shapes instead of switching to a different kit.
- *Scope:* G03-S23, G07-S20, G08-S23, G10-S26, G10-S27, G11-S29, G11-S30, G12-S29.
- *Answer first:* D2-Q1, D2-Q2.
- *Checks beyond the standard nine:* console_theme_test re-pointed in the same commit, values changed only where intended; check_contrast measures every new colour pair (D2-Q2 route); no change to lib/core/design/tokens.dart or typography.dart unless D2-Q2 (a) is approved.
- *Rollback:* Revert the commit: the theme is one file wired at the console root (admin_dashboard.dart), and the router's AppTheme.console is untouched until batch 56.

**8. Batch 0.3 · Shared parts upgraded in place** · risk medium · 6 screens
- *Staff notice:* Lists scroll to their last row with the headings fixed on top, statuses become plain words in soft colours, every list has a designed loading, empty and error state, and the figures above lists become one strip you can tap.
- *Scope:* G01-S22, G02-S11, G02-S12, G02-S13, G02-S14, G02-S15; also touches G04-S1, G04-S8, G08-S4, G11-S1, G12-S4, G05-S4.
- *Resolves:* 3 problems.
- *Answer first:* nothing. *Shapes it later:* D2-Q4.
- *Keeps:* KP-002, KP-021, KP-022, KP-023, KP-024, KP-025, KP-031, KP-034, KP-035, KP-036, KP-037, KP-058, KP-066, KP-077, KP-078, KP-115, KP-116, KP-125, KP-168, KP-169, KP-170, KP-172; tests kept green: quotation_phase2_test.dart, console_states_test.dart, check_contrast.mjs, quotation_console_phase1_test.dart, phase1_wizard_test.dart, admin_redesign_golden_test.dart, phase1_goldens_test.dart, booking_crm_table_test.dart, booking_lens_test.dart, request_state_test.dart, gateway.test.mjs, b2cspeed.test.mjs, invoice_table_test.dart.
- *Checks beyond the standard nine:* app_table_widget_test, booking_crm_table_test, invoice_table_test, console_states_test pass unchanged except deliberate word changes; golden constructors (DashboardPanel, DashboardKpiCard, DashboardSectionHeader, SectionToolbar) still compile (KP-168).
- *Rollback:* Revert the commit: each part keeps its old constructor as a thin wrapper, so screens did not change; the revert restores the old parts.

**9. Batch 0.4 · New shared parts** · risk low · 0 screens
- *Staff notice:* Nothing changes on screen yet. The new buttons, boxes, money box, date box, side panels, messages, tabs and the reference chip are built and tested on their own, ready for each screen.
- *Scope:* no screen redesigned.
- *Answer first:* nothing. *Shapes it later:* BF-18, BF-19, BF-20, BF-104, BF-136.
- *Checks beyond the standard nine:* widget tests per part at 1440 and 390 px; unit tests for the money box reading table (what each typed form saves) and the status word maps.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**10. Batch 1 · Quotations list** · risk medium · 9 screens
- *Staff notice:* The quotations list gets one clear "New quotation" button, a tappable strip of four counts, one search box, quieter row buttons and cards on a phone. Every row action you use today is still one click away.
- *Scope:* G03-S1, G04-S1, G04-S2, G04-S3, G04-S4, G04-S5, G04-S6, G04-S17, G04-S18.
- *Resolves:* 28 problems, blockers G04-P1, G04-P5.
- *Answer first:* D3-Q4. *Shapes it later:* BF-89, BF-58, BF-80, BF-50, BF-49.
- *Keeps:* KP-001, KP-002, KP-005, KP-009, KP-010, KP-016, KP-017, KP-018, KP-019, KP-020, KP-021, KP-022, KP-023, KP-024, KP-025, KP-027, KP-029, KP-031; tests kept green: quotation_phase2_test.dart, phase1_wizard_test.dart, quotation_adapter_test.dart, quotation_console_phase1_test.dart, d09_local_pdf_test.dart, phase1_goldens_test.dart, quotation_pdf_actions_test.dart, console_states_test.dart, check_contrast.mjs, admin_redesign_golden_test.dart, quotationnative5.test.mjs.
- *Checks beyond the standard nine:* quotation_phase2_test and quotation_pdf_actions_test pins: "Open / Edit", "Download PDF", "Print PDF", "Share on WhatsApp", "Continue where you left off"; KP-031 goldens re-approved on purpose (they do not gate the pipeline).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**11. Batch 2 · Quotations › Bookings and vouchers** · risk high · 7 screens
- *Staff notice:* Confirmed bookings and vouchers become one list with a "Vouchers issued" filter. Issuing a voucher asks first, shows its progress, and names the number it took. The voucher picker keeps working as today.
- *Scope:* G04-S7, G04-S8, G04-S9, G04-S10, G04-S11, G04-S19, G04-S20.
- *Resolves:* 25 problems, blockers G04-P2, G04-P29.
- *Answer first:* nothing. *Shapes it later:* BF-08, BF-100, BF-87, PQ-2 (lines on an invoice raised from a quotation booking).
- *Added after FA, FB and FC were verified (section 4.10):* the voucher's PDF actions work when the server sends a link with the number, which only the Google Sheets quotation engine can do; otherwise "Voucher issued. The PDF is not available yet" (FA F3, corrected).
- *Keeps:* KP-021, KP-024, KP-025, KP-026, KP-057, KP-058, KP-059, KP-060, KP-061, KP-062, KP-100; tests kept green: quotation_console_phase1_test.dart, phase1_wizard_test.dart, d09_local_pdf_test.dart, phase1_goldens_test.dart, quotation_phase2_test.dart, quotation_adapter_test.dart, document_theme_test.dart, quotationadapter.test.mjs, quotationnative2.test.mjs, quotationnative5.test.mjs, bookingvoucher.test.mjs, gateway.test.mjs, rules.test.mjs.
- *Checks beyond the standard nine:* voucher_pdf_test, voucher_pdf_button_test, check_vouchers pass; voucher requests still carry no amounts (KP-059).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**12. Batch 3 · Quotations › Rates** · risk low · 6 screens
- *Staff notice:* The rate lists become plain read-only tables that say the workbook is where rates change; people who cannot use them see a plain no-access page, and stop seeing the tab only once you answer D3-Q4.
- *Scope:* G04-S12, G04-S13, G04-S14, G04-S15, G04-S16, G04-S22.
- *Resolves:* 9 problems.
- *Answer first:* nothing. *Shapes it later:* BF-103, D3-Q4 (whether the Rates tab is hidden, KP-027).
- *Keeps:* KP-012, KP-027; tests kept green: phase1_goldens_test.dart, phase1_wizard_test.dart, quotation_adapter_test.dart, quotationnative.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**13. Batch 4 · New quotation: the guided popup** · risk low · 2 screens
- *Staff notice:* The "what are you quoting?" popup keeps its two questions, shows its choices as clear cards, and fills the whole screen on a phone.
- *Scope:* G03-S3, G03-S4.
- *Resolves:* 6 problems.
- *Answer first:* nothing.
- *Keeps:* KP-002; tests kept green: quotation_phase2_test.dart.
- *Checks beyond the standard nine:* quotation_phase2_test pins "Create draft & open builder"; check_density marker kept.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**14. Batch 5 · Quotation builder: frame, autosave and save result** · risk high · 9 screens
- *Staff notice:* The builder keeps its steps, its autosave and its checklist. New: it has its own address, it shows the save result at the top on every step, and it never closes on unsaved work without asking.
- *Scope:* G03-S5, G03-S6, G03-S7, G03-S8, G03-S9, G03-S21, G03-S25, G03-S26, G03-S27.
- *Resolves:* 13 problems, blockers G03-P1, G03-P3, G03-P4.
- *Answer first:* nothing. *Shapes it later:* BF-01, BF-68, BF-69, BF-99.
- *Keeps:* KP-001, KP-003, KP-004, KP-005, KP-006, KP-011, KP-012, KP-014, KP-030, KP-031; tests kept green: quotation_phase2_test.dart, phase1_wizard_test.dart, quotation_adapter_test.dart, quotation_console_phase1_test.dart, phase1_goldens_test.dart, quotationnative.test.mjs, admin_redesign_golden_test.dart.
- *Checks beyond the standard nine:* KP-013 field keys and KP-014 shortcuts pass (Ctrl+S, Ctrl+Enter, Ctrl+P, Esc); autosave cadence (4 s) and the single draft slot unchanged.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**15. Batch 6 · Quotation builder: line steps** · risk high · 6 screens
- *Staff notice:* Hotel, visa, transport, flight and tour lines get labelled boxes that read back the amount they will save, and a searchable rate picker. Prices are worked out exactly as today.
- *Scope:* G03-S10, G03-S11, G03-S12, G03-S13, G03-S14, G03-S24.
- *Resolves:* 14 problems.
- *Answer first:* nothing. *Shapes it later:* BF-03, BF-04, BF-05, BF-06, BF-18.
- *Added after FA, FB and FC were verified (section 4.10):* on the Google Sheets quotation engine the rate pickers show sample rows marked SAMPLE; the mark stays visible in the new searchable picker (FA step 3, BF-103, KP-012).
- *Keeps:* KP-012, KP-013, KP-026, KP-030; tests kept green: phase1_goldens_test.dart, phase1_wizard_test.dart, quotation_adapter_test.dart, quotationnative.test.mjs, admin_redesign_golden_test.dart, d09_local_pdf_test.dart.
- *Checks beyond the standard nine:* KP-015 pricing tests pass unchanged (liveQuotationPricing); visa-<n>-type/-pax/-rate keys found by tests.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**16. Batch 7 · Quotation builder: price, payments, PDF and status** · risk high · 7 screens
- *Staff notice:* The last steps get a clear price summary, a payments list labelled for what it is, theme and language as clear choices (the PDF designs and the language question do not change), and a status change that says when it creates a booking number.
- *Scope:* G03-S15, G03-S16, G03-S17, G03-S18, G03-S19, G03-S20, G03-S22.
- *Resolves:* 16 problems, blockers G03-P2.
- *Answer first:* nothing. *Shapes it later:* BF-02, BF-82, BF-81, BF-95, BF-96, BF-98, BF-99, BF-07.
- *Added after FA, FB and FC were verified (section 4.10):* the status confirmation says "This creates a booking number" only for Confirmed, Partially Paid and Fully Paid, and says plainly that "Paid Closed" creates none; when the server saved the status but has not found the booking number yet, its own sentence is shown under "Status saved. The server says:" (FA step 9, corrected).
- *Keeps:* KP-004, KP-006, KP-007, KP-008, KP-009, KP-010, KP-015, KP-016, KP-023, KP-026, KP-032; tests kept green: phase1_wizard_test.dart, quotation_phase2_test.dart, quotation_console_phase1_test.dart, d09_local_pdf_test.dart, document_theme_test.dart, quotation_adapter_test.dart, phase1_goldens_test.dart, quotationadapter.test.mjs, quotation_pdf_actions_test.dart, console_states_test.dart, check_contrast.mjs.
- *Checks beyond the standard nine:* quotation PDF goldens and the eight sample PDFs (KP-032) unchanged byte for byte in content; print_language.dart not modified.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**17. Batch 8 · Front door: opening, sign-in, first login, access** · risk medium · 11 screens
- *Staff notice:* Opening the console shows one calm launch screen. Every problem before the console opens is one plain sentence with Sign out beside it. New staff are told what to do instead of "connection problem".
- *Scope:* G01-S1, G01-S2, G01-S3, G01-S4, G01-S5, G01-S6, G01-S7, G01-S8, G01-S9, G01-S10, G01-S11.
- *Resolves:* 13 problems, blockers G01-P1.
- *Answer first:* nothing. *Shapes it later:* BF-51, BF-63, BF-108.
- *Keeps:* KP-158, KP-159, KP-160, KP-164; tests kept green: staff_gate_test.dart, check_bundle_size.mjs.
- *Checks beyond the standard nine:* staff_gate_test, console_states_test pass; sign-in never reveals whether an email exists (KP-158).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**18. Batch 9 · Console frame: addresses, top bar, account menu, leave check** · risk high · 6 screens
- *Staff notice:* Every page now has its own web address: refresh, the browser's Back button and links sent to colleagues work. The top bar shows the page name in full on a phone. Your account menu gains Change password and My notifications. The console asks before it throws away unsaved typing.
- *Scope:* G01-S12, G01-S17, G01-S18, G01-S21, G02-S20, G03-S2.
- *Resolves:* 15 problems.
- *Answer first:* N2. *Shapes it later:* BF-108.
- *Keeps:* KP-134, KP-161, KP-162, KP-163, KP-165, KP-167, KP-168; tests kept green: notify_events_test.dart, check_glyphs.mjs, check_toolbars.mjs, check_contrast.mjs, check_motion.mjs, check_package_consistency.mjs, check_density.mjs, check_dialog_actions.mjs, check_sharing.mjs, check_spa_fallback.mjs, admin_redesign_golden_test.dart.
- *Checks beyond the standard nine:* spike first: same page on a query change, deferred library stays loaded, no Meta Pixel page view for console addresses (D1 §2.7); notify_events_test and admin_redesign_golden_test re-pointed in one commit (AdminTopBar constructor); check_routes_parity and check_spa_fallback untouched and passing (no route table change).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**19. Batch 10 · Sidebar: five groups** · risk medium · 4 screens
- *Staff notice:* The long sidebar becomes five folding groups named for the work (Sales, Operations, Website, Accounts, Setup). Nobody gains or loses a section.
- *Scope:* G01-S13, G01-S14, G01-S15, G01-S16.
- *Resolves:* 7 problems.
- *Answer first:* N1. *Shapes it later:* BF-53.
- *Keeps:* KP-155, KP-156, KP-157, KP-166, KP-168; tests kept green: booking_lens_test.dart, check_owner_docs.mjs, b2cspeed.test.mjs, console_states_test.dart, admin_menu_drawer_test.dart, check_contrast.mjs, admin_redesign_golden_test.dart.
- *Checks beyond the standard nine:* the "re-point the pins" commit: console_states_test, booking_lens_test, notify_events_test, tool/rules/b2cspeed.test.mjs, admin_redesign_golden_test; check_owner_docs passes with docs/OWNER-TODO.md and docs/COWORK-OWNER-TASKS.md rewritten in the same commit; admin_menu_drawer_test: menu icon at 960 px opens the drawer.
- *Rollback:* Revert the commit, including the owner documents rewritten with it.

**20. Batch 11 · Find, pinned and recent** · risk medium · 0 screens
- *Staff notice:* One search box in the top bar (or Ctrl+K) finds a customer, phone number, PNR or any quotation, booking, invoice or voucher number you are allowed to see, and remembers your recent records.
- *Scope:* no screen redesigned; also touches G01-S17.
- *Answer first:* nothing. *Shapes it later:* BF-79, BF-58.
- *Keeps:* KP-161, KP-162, KP-168; tests kept green: notify_events_test.dart, admin_redesign_golden_test.dart.
- *Checks beyond the standard nine:* no new package; nothing added to main.dart.js; Find only searches lists already loaded and says which window it searched.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**21. Batch 12 · Alerts and My notifications** · risk medium · 3 screens
- *Staff notice:* The bell opens a live panel; every alert about a record has "Open". Loading, failure and "no alerts" look different.
- *Scope:* G01-S19, G01-S20, G07-S19.
- *Resolves:* 14 problems.
- *Answer first:* nothing. *Shapes it later:* BF-109, BF-60, BF-125, BF-107.
- *Keeps:* KP-148, KP-162; tests kept green: notify_events_test.dart, apigates.test.mjs.
- *Checks beyond the standard nine:* notify_events_test re-pointed if the panel moves file.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**22. Batch 13 · Home** · risk medium · 11 screens
- *Staff notice:* Home opens with "Needs you today" for your role. Every tile and row opens the list it counts. Nothing shows "Rs 0" while it is still loading.
- *Scope:* G02-S1, G02-S2, G02-S3, G02-S4, G02-S5, G02-S6, G02-S7, G02-S8, G02-S9, G02-S10, G02-S30.
- *Resolves:* 22 problems.
- *Answer first:* nothing. *Shapes it later:* BF-57, BF-54, BF-110, BF-111, BF-61, BF-74, BF-106, BF-34.
- *Keeps:* KP-102, KP-132, KP-133, KP-171; tests kept green: dashboard_and_aging_test.dart, marketing_perf_test.dart.
- *Checks beyond the standard nine:* KP-171 5/4/3/2 columns by pane width; KP-133 department narrowing unchanged.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**23. Batch 14 · Enquiries list** · risk medium · 11 screens
- *Staff notice:* The enquiries list gets one main button, a tappable strip of counts, one search, and cards on a phone. Bulk actions and the delete warning about passport scans stay.
- *Scope:* G12-S1, G12-S2, G12-S3, G12-S4, G12-S5, G12-S6, G12-S7, G12-S8, G12-S9, G12-S10, G12-S11.
- *Resolves:* 17 problems.
- *Answer first:* N1. *Shapes it later:* BF-118, BF-105.
- *Keeps:* KP-124, KP-125, KP-128, KP-129; tests kept green: b2cspeed.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**24. Batch 15 · Enquiry record** · risk high · 7 screens
- *Staff notice:* An enquiry opens as its own page. Each change saves in place and says "Saved" or why not. "Create quotation" starts a quotation with the customer already filled in.
- *Scope:* G12-S12, G12-S13, G12-S14, G12-S15, G12-S16, G12-S17, G12-S30.
- *Resolves:* 11 problems, blockers G12-P2, G12-P20.
- *Answer first:* nothing. *Shapes it later:* BF-86, BF-101, BF-118, BF-102.
- *Keeps:* KP-049, KP-126, KP-127, KP-129; tests kept green: booking_lens_test.dart, attribution_labels_test.dart.
- *Checks beyond the standard nine:* attribution_labels_test reads DetailRow('Source', …) from source.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**25. Batch 16 · Invoices and receipts** · risk high · 7 screens
- *Staff notice:* The invoice list and invoice page get one search, one export, amounts right-aligned, and the dangerous actions moved to the bottom of "More". "Mark paid › receipt" says it takes the full balance.
- *Scope:* G11-S1, G11-S2, G11-S3, G11-S4, G11-S5, G11-S6, G11-S7.
- *Resolves:* 14 problems.
- *Answer first:* nothing. *Shapes it later:* BF-22, BF-24, BF-25, BF-26, BF-27, BF-54, BF-78.
- *Added after FA, FB and FC were verified (section 4.10):* for staff outside Accounts "Mark paid › receipt" always fails today, by the rules in the repository: the refusal says in plain words that only Accounts can record a payment in the books and that nothing was recorded, instead of the raw error; hidden or greyed follows D3-Q4 and BF-54 (FA F31).
- *Keeps:* KP-115, KP-116, KP-117; tests kept green: b2cspeed.test.mjs, invoice_table_test.dart, pdf_gallery_test.dart, invoice_ledger_test.dart.
- *Checks beyond the standard nine:* invoice_table_test, invoice_ledger_test, invoice_cancel_test pass; invoice PDF unchanged.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**26. Batch 17 · Invoice form** · risk high · 1 screens
- *Staff notice:* The invoice form reads back every amount before saving and says plainly whether the invoice was posted to the books.
- *Scope:* G11-S8.
- *Resolves:* 7 problems, blockers G11-P61.
- *Answer first:* nothing. *Shapes it later:* BF-18, BF-22, BF-43.
- *Keeps:* KP-118, KP-119; tests kept green: b2cspeed.test.mjs.
- *Checks beyond the standard nine:* invoice_advance_test passes; numbering MF-INV unchanged.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**27. Batch 18 · Sales reports** · risk low · 4 screens
- *Staff notice:* Sales reports become readable tables with the period on top, and every figure says what it counts.
- *Scope:* G02-S16, G02-S17, G02-S18, G02-S19.
- *Resolves:* 8 problems.
- *Answer first:* nothing. *Shapes it later:* BF-112, BF-57.
- *Keeps:* KP-132; tests kept green: marketing_perf_test.dart.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**28. Batch 19 · Bookings list and calendar** · risk medium · 10 screens
- *Staff notice:* The bookings list keeps its nine tappable tiles and deep search; older bookings are always reachable with "Load older"; on a phone the list is cards and the calendar opens on a day list.
- *Scope:* G08-S1, G08-S2, G08-S3, G08-S4, G08-S5, G09-S6, G09-S7, G09-S8, G09-S9, G09-S10.
- *Resolves:* 27 problems.
- *Answer first:* nothing. *Shapes it later:* BF-79, BF-54, BF-115.
- *Keeps:* KP-033, KP-034, KP-035, KP-036, KP-037, KP-038, KP-052; tests kept green: booking_lens_test.dart, booking_lifecycle_test.dart, booking_crm_table_test.dart, booking_calendar_test.dart.
- *Checks beyond the standard nine:* booking_crm_table_test, booking_lens_test, booking_calendar_test pass; label: Text('Calendar') kept.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**29. Batch 20 · Booking record** · risk high · 11 screens
- *Staff notice:* A booking opens as its own page with its quotation, invoice and voucher linked at the top, and one main button for the next step. Dangerous actions move away from Close.
- *Scope:* G08-S6, G08-S7, G08-S8, G08-S9, G08-S10, G08-S11, G08-S12, G08-S13, G08-S14, G08-S15, G08-S16.
- *Resolves:* 18 problems, blockers G08-P1, G08-P2.
- *Answer first:* nothing. *Shapes it later:* BF-84, BF-31, BF-85, BF-70, BF-32, BF-30, N3, N6, N7.
- *Keeps:* KP-038, KP-041, KP-042, KP-044, KP-045, KP-051, KP-062; tests kept green: booking_lens_test.dart, booking_costs_test.dart, bookingvoucher.test.mjs.
- *Checks beyond the standard nine:* booking_crm_test, booking_lifecycle_test pass; cost and margin still hidden from people without accounts.costing (KP-047).
- *Rollback:* standard (revert the merge commit; nothing stored changed until N3 or BF-31 is answered). Once N3 or BF-31 is answered yes, values this batch has written under that answer stay as written after a revert, and the changelog says so.

**30. Batch 21 · Booking documents and costs** · risk medium · 7 screens
- *Staff notice:* Documents show every earlier version and open in a new tab; costs say what removing a line will do and ask first.
- *Scope:* G09-S1, G09-S2, G09-S3, G09-S4, G09-S5, G09-S11, G09-S12.
- *Resolves:* 19 problems, blockers G09-P1, G09-P2.
- *Answer first:* nothing. *Shapes it later:* BF-37, BF-117, BF-29.
- *Keeps:* KP-047, KP-055, KP-056; tests kept green: booking_quick_add_widget_test.dart, booking_costs_test.dart, booking_documents_test.dart.
- *Checks beyond the standard nine:* booking_document_test, booking_documents_test, booking_costs_test pass; documents are never deleted (KP-055).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**31. Batch 22 · Booking forms: add booking, service, cancel, deadline** · risk high · 6 screens
- *Staff notice:* Adding a booking or a service, and cancelling one, use clear forms whose amount boxes read back what they will save and that stay open until the save has really happened.
- *Scope:* G08-S17, G08-S18, G08-S19, G08-S20, G08-S21, G08-S22.
- *Resolves:* 26 problems, blockers G08-P3, G08-P4, G08-P5, G08-P6, G08-P8, G08-P20.
- *Answer first:* nothing. *Shapes it later:* BF-18, BF-33, BF-116, BF-86, BF-115.
- *Keeps:* KP-043, KP-044, KP-046, KP-047, KP-048, KP-049, KP-050, KP-051, KP-053, KP-054; tests kept green: booking_lens_test.dart, booking_quick_add_widget_test.dart, booking_costs_test.dart, gateway.test.mjs, doc_number_test.dart.
- *Checks beyond the standard nine:* booking_quick_add_widget_test: no "Cost", "Margin", "Profit" text for desk users; Save & Open / Save & New / Save & Duplicate kept.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**32. Batch 23 · Booking reports** · risk low · 3 screens
- *Staff notice:* Booking reports open as pages with their dates and one export, and say when they count only the newest bookings.
- *Scope:* G09-S13, G09-S14, G09-S15.
- *Resolves:* 15 problems.
- *Answer first:* nothing. *Shapes it later:* BF-79, BF-113, BF-114, BF-29.
- *Keeps:* KP-039, KP-040; tests kept green: booking_lens_test.dart, booking_costs_test.dart, booking_lifecycle_test.dart, booking_reports_test.dart, booking_reports_outstanding_test.dart, invoice_ledger_test.dart, invoice_table_test.dart.
- *Checks beyond the standard nine:* booking_reports_test, booking_reports_outstanding_test pass ("Load more", "The export contains all of them.").
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**33. Batch 24 · Supplier requests list** · risk high · 7 screens
- *Staff notice:* The supplier requests page can scroll again on a phone, has one search box, keeps its 13 counts, and gains a "Next step" column so you can see what each request is waiting for.
- *Scope:* G05-S1, G05-S2, G05-S3, G05-S4, G05-S5, G05-S6, G07-S9.
- *Resolves:* 24 problems.
- *Answer first:* nothing. *Shapes it later:* BF-88, BF-79, BF-143, BF-123, BF-160.
- *Added after FA, FB and FC were verified (section 4.10):* one line on the list says that enquiries and bookings from the forms on mavensflytravel.com (enquiry, trip plan, package and visa booking) are not listed here and are found in Enquiries, while campaign-page requests are; bringing the others onto the desk is server work outside this plan, and whether they should come is your answer to BF-160; until then the list only says where they are (FB step 1b).
- *Keeps:* KP-064, KP-065, KP-066, KP-067, KP-076, KP-077, KP-078, KP-081; tests kept green: admin_menu_drawer_test.dart, apigates.test.mjs, gatewaycontract.test.mjs, pdf_gallery_test.dart, request_state_test.dart, gateway.test.mjs.
- *Checks beyond the standard nine:* strings for admin_hotel_desk.dart re-checked against the 13 tool/rules rigs; request_state_test, desk_metrics_test, request_summary_test pass.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**34. Batch 25 · Supplier request record** · risk high · 7 screens
- *Staff notice:* A request opens as its own page with a stage strip and one main button that always names the next step. Attachments, PDFs included, open.
- *Scope:* G05-S16, G05-S17, G05-S18, G05-S21, G06-S1, G06-S3, G06-S4.
- *Resolves:* 26 problems.
- *Answer first:* nothing. *Shapes it later:* BF-83, BF-17, BF-54, BF-88, N4.
- *Added after FA, FB and FC were verified (section 4.10):* the status confirmation names who is told: the customer's tracker, and for "Confirmed" the winning supplier's sheet row; it does not say the supplier is messaged, because the console's server sends no WhatsApp on this path and the sheet's own script was not read (FB step 7, corrected).
- *Keeps:* KP-062, KP-077, KP-082; tests kept green: bookingvoucher.test.mjs.
- *Checks beyond the standard nine:* request_state_test pins the derived words; procurement_test passes.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**35. Batch 26 · Supplier quotes and approval** · risk high · 11 screens
- *Staff notice:* Approving a quote lists every message it will send before it sends them, runs once, and then reports each step's result.
- *Scope:* G05-S23, G05-S24, G05-S25, G05-S26, G05-S27, G06-S6, G06-S7, G06-S8, G06-S9, G06-S10, G06-S11.
- *Resolves:* 26 problems, blockers G06-P1, G06-P2, G06-P3.
- *Answer first:* BF-10. *Shapes it later:* BF-11, BF-12, BF-13, BF-15, BF-19, BF-130, BF-131, BF-132, BF-97.
- *Added after FA, FB and FC were verified (section 4.10):* the confirmation says what the server then sends: the price on the customer's tracker at once, an email, and a WhatsApp that by default waits 15 minutes and is dropped if the email is opened first (at once with no email address), and won or lost in each asked supplier's sheet; it says when no margin applies (BF-13) and what happens to a bill already in the books (BF-11); a quote sent or held automatically is marked so, and "Approve" on another quote warns that the customer was already quoted (BF-15) (FB steps 5c, 5d).
- *Keeps:* KP-073, KP-074, KP-075, KP-076, KP-084; tests kept green: fx_quote_cost_test.dart, pdf_gallery_test.dart, costingprivacy.test.mjs, vendorpull.test.mjs, driveattach.test.mjs, gateway.test.mjs, server.test.mjs.
- *Checks beyond the standard nine:* the approve chain (compareQuotes, applyMargin, costOf, autoPost) called once and never recomputed on screen; costingprivacy rig passes.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**36. Batch 27 · Hold, issue, final rate, cancel** · risk high · 5 screens
- *Staff notice:* "Ask to hold", "Payment received" and "Set final rate" show their progress in seconds, cannot be pressed twice, and report each leg; cancelling says what happens to suppliers and the bill.
- *Scope:* G05-S19, G05-S20, G05-S22, G06-S2, G06-S5.
- *Resolves:* 10 problems, blockers G05-P6.
- *Answer first:* BF-17. *Shapes it later:* BF-16, BF-18, BF-83.
- *Added after FA, FB and FC were verified (section 4.10):* "Set final rate" says when it will move the request back to "Rate selected" (BF-83); when the server has recorded no chosen supplier, "Need booking" and "Payment received" say so before the press instead of failing after it; that fix is on the server (FB steps 7 and 8).
- *Keeps:* KP-072, KP-079, KP-083, KP-100; tests kept green: quotedoc.test.mjs, quotation_console_phase1_test.dart, gateway.test.mjs, rules.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**37. Batch 28 · Sending to suppliers, messages log, delete** · risk medium · 3 screens
- *Staff notice:* Sending to suppliers shows who received it and why anyone was held; the messages log reads as a timeline.
- *Scope:* G05-S13, G05-S14, G05-S15.
- *Resolves:* 4 problems.
- *Answer first:* nothing. *Shapes it later:* BF-129, BF-134, BF-94.
- *Added after FA, FB and FC were verified (section 4.10):* the send preview is titled as the suppliers the console expects to reach and names what it does not check (the cap, 5 unless changed or the campaign's own limit; Backup suppliers; campaign routing); an empty preview no longer switches Send off for a campaign request; KP-070's per-supplier result stays the record of who was asked (FB step 3a).
- *Keeps:* KP-070, KP-071, KP-100; tests kept green: quotation_console_phase1_test.dart, gateway.test.mjs, rules.test.mjs.
- *Checks beyond the standard nine:* fanout and gateway rigs pass; KP-070 honest 45-second wait kept.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**38. Batch 29 · New request** · risk medium · 1 screens
- *Staff notice:* The new request form promises only what its switches will do and ends on the same delivery result as sending to suppliers.
- *Scope:* G07-S8.
- *Resolves:* 12 problems.
- *Answer first:* nothing. *Shapes it later:* BF-136, BF-137.
- *Keeps:* KP-098; tests kept green: centrallead.test.mjs, fanout.test.mjs, check_intake.mjs.
- *Checks beyond the standard nine:* request_intake_test, check_intake pass.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**39. Batch 30 · Suppliers** · risk high · 13 screens
- *Staff notice:* The suppliers tab becomes a clear list with health shown as a word; editing a supplier keeps its sync history and says truthfully who will hear about which requests.
- *Scope:* G06-S12, G06-S13, G06-S14, G06-S15, G06-S16, G06-S17, G06-S18, G06-S19, G06-S20, G06-S21, G06-S22, G06-S25, G06-S26.
- *Resolves:* 40 problems, blockers G06-P4, G06-P79.
- *Answer first:* nothing. *Shapes it later:* BF-133, BF-134, BF-142, BF-66, BF-72, BF-65, BF-135.
- *Keeps:* KP-085, KP-086, KP-087, KP-088, KP-089, KP-090, KP-091, KP-092, KP-093; tests kept green: vendorhealth.test.mjs, staff_list_timestamp_sweep_test.dart, apigates.test.mjs, leadsheet.test.mjs, sharing.test.mjs, migratetab.test.mjs, headerplan.test.mjs, migrateexec.test.mjs, gateway.test.mjs.
- *Checks beyond the standard nine:* vendor_copy_test, vendor_urls_test pass; sheet addresses still shown only as configured / not configured (KP-086).
- *Rollback:* standard (revert the merge commit; nothing stored changed until BF-142 is answered). Once BF-142 is answered yes, values this batch has written under that answer stay as written after a revert, and the changelog says so.

**40. Batch 31 · Hotels** · risk low · 2 screens
- *Staff notice:* Hotels get search and a row menu; loading no longer looks like "no hotels".
- *Scope:* G06-S23, G06-S24.
- *Resolves:* 7 problems.
- *Answer first:* nothing. *Shapes it later:* BF-122, N10.
- *Keeps:* KP-088; tests kept green: none pin these items; the before and after pictures and a reviewer reading the diff hold them (section 7.2).
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**41. Batch 32 · Delivery** · risk medium · 4 screens
- *Staff notice:* "Did it go out?" per supplier is shown in words; every row opens the request or the supplier it is about.
- *Scope:* G02-S26, G02-S27, G02-S28, G02-S29.
- *Resolves:* 6 problems.
- *Answer first:* nothing. *Shapes it later:* BF-94, BF-107.
- *Keeps:* KP-086, KP-101; tests kept green: apigates.test.mjs, leadsheet.test.mjs, sharing.test.mjs, delivery_test.dart, fanout.test.mjs, gateway.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**42. Batch 33 · Procurement settings** · risk high · 7 screens
- *Staff notice:* The procurement settings become one page with sections and an address, and never open as a blank form when they could not be read.
- *Scope:* G07-S1, G07-S2, G07-S3, G07-S4, G07-S5, G07-S6, G07-S7.
- *Resolves:* 36 problems, blockers G07-P19.
- *Answer first:* nothing. *Shapes it later:* BF-21, BF-77, BF-93, BF-138, BF-139, BF-140, BF-143.
- *Keeps:* KP-094, KP-095, KP-096, KP-097; tests kept green: check_glossary.mjs, apigates.test.mjs, gateway.test.mjs.
- *Checks beyond the standard nine:* check_glossary passes (status words as single-quoted literals in procurement_settings.dart).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**43. Batch 34 · Registers, diagnostics, margins and currency** · risk high · 6 screens
- *Staff notice:* Margins and currency rates wait for their stored values before they can be saved, and every box reads back what it will save.
- *Scope:* G05-S7, G05-S8, G05-S9, G05-S10, G05-S11, G05-S12.
- *Resolves:* 19 problems, blockers G05-P4, G05-P5, G05-P60.
- *Answer first:* BF-19. *Shapes it later:* BF-20, BF-128, BF-21.
- *Keeps:* KP-067, KP-068, KP-069, KP-080; tests kept green: apigates.test.mjs, gatewaycontract.test.mjs, centrallead.test.mjs, sharing.test.mjs, vendorhealth.test.mjs, bookingmirror.test.mjs.
- *Checks beyond the standard nine:* centrallead rig passes; Create / Connect / Repair stay single gateway calls (KP-080).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**44. Batch 35 · Customer and supplier accounts** · risk medium · 7 screens
- *Staff notice:* Customer and supplier accounts become searchable lists with one "New" button; each party opens its ledger and statement.
- *Scope:* G10-S9, G10-S10, G10-S11, G10-S12, G10-S13, G10-S28, G10-S31.
- *Resolves:* 14 problems.
- *Answer first:* nothing. *Shapes it later:* BF-36, N8, BF-45.
- *Added after FA, FB and FC were verified (section 4.10):* a supplier's "Account statement (PDF)" opens with "Visas only" on today, like a customer's; the statement says which departments it shows (FC A8, corrected; BF-45).
- *Keeps:* KP-111, KP-112, KP-113; tests kept green: partymatch.test.mjs, parse_pkr_test.dart, docextract.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed until N8 is answered). Once N8 is answered yes, values this batch has written under that answer stay as written after a revert, and the changelog says so.

**45. Batch 36 · Record a transaction and accounting entries** · risk high · 9 screens
- *Staff notice:* Saving an accounting entry now shows its reference ("Saved as MF-VCH-…") inside the form; approving is a confirmed, reported action; the register is called "Accounting entries" so "voucher" keeps its travel meaning.
- *Scope:* G04-S21, G10-S3, G10-S4, G10-S5, G10-S6, G10-S7, G10-S8, G10-S30, G11-S9.
- *Resolves:* 24 problems, blockers G10-P4.
- *Answer first:* nothing. *Shapes it later:* BF-35, BF-38, BF-39, BF-40, BF-23, PQ-3 (posting to a switched-off cash account).
- *Added after FA, FB and FC were verified (section 4.10):* once an entry is saved, a later failure (attachment or log) is a warning under its reference, so Save is not pressed again for a second MF-VCH entry (G10-P3, FC A2); Record a transaction drops the claim that postings update everything "instantly" (FC A3).
- *Keeps:* KP-063, KP-104, KP-106, KP-107, KP-108, KP-109, KP-110, KP-111; tests kept green: voucher_pdf_button_test.dart, import_refund_test.dart, doc_number_test.dart, dashboard_and_aging_test.dart, finance_math_test.dart, fintxn_currency_test.dart, rules.test.mjs, partymatch.test.mjs, parse_pkr_test.dart, docextract.test.mjs.
- *Checks beyond the standard nine:* finance_math_test passes; MF-VCH numbering and the debit/credit map unchanged (KP-104, KP-106).
- *Rollback:* standard (revert the merge commit; nothing stored changed unless PQ-3 is answered (b)). Once PQ-3 is answered (b), values this batch has written under that answer stay as written after a revert, and the changelog says so.

**46. Batch 37 · Statements and journal** · risk medium · 7 screens
- *Staff notice:* Statements open as pages with a Close or Back, and say which departments they include; a journal waiting for approval is never called "posted".
- *Scope:* G11-S21, G11-S22, G11-S23, G11-S24, G11-S25, G11-S26, G11-S27.
- *Resolves:* 15 problems.
- *Answer first:* nothing. *Shapes it later:* BF-45, BF-39.
- *Keeps:* KP-109, KP-113, KP-122; tests kept green: rules.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**47. Batch 38 · Bank and cash, matching the bank statement** · risk medium · 2 screens
- *Staff notice:* Bank and cash shows its accounts clearly; matching a bank statement shows the difference with its sign and says when a tick was refused.
- *Scope:* G10-S2, G11-S28.
- *Resolves:* 9 problems.
- *Answer first:* nothing. *Shapes it later:* BF-41, BF-42, N9.
- *Keeps:* KP-123; tests kept green: none pin these items; the before and after pictures and a reviewer reading the diff hold them (section 7.2).
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**48. Batch 39 · Money overview and reports** · risk medium · 7 screens
- *Staff notice:* Every figure on the money overview opens the list behind it, and every report opens as a page with its dates and a Refresh; nothing shows empty books while it is still loading.
- *Scope:* G10-S1, G10-S21, G10-S22, G10-S23, G10-S24, G10-S25, G10-S29.
- *Resolves:* 9 problems.
- *Answer first:* nothing. *Shapes it later:* BF-29, BF-34, BF-41, BF-57, BF-144.
- *Added after FA, FB and FC were verified (section 4.10):* the Bank Book says which accounts it includes: it picks accounts by name or group, so with the default chart it also lists Cash in Hand (FC A10, corrected; BF-41 now says so too).
- *Keeps:* KP-102, KP-113; tests kept green: dashboard_and_aging_test.dart.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**49. Batch 40 · Booking file profit and package costs** · risk medium · 6 screens
- *Staff notice:* Booking files get search; "From booking" shows its progress; a cost line typed with a comma is never dropped.
- *Scope:* G10-S14, G10-S15, G10-S16, G10-S17, G11-S11, G11-S12.
- *Resolves:* 16 problems, blockers G10-P2, G10-P6, G10-P8.
- *Answer first:* nothing. *Shapes it later:* BF-23, BF-37, BF-46, BF-28, BF-29.
- *Added after FA, FB and FC were verified (section 4.10):* "From booking" shows each booking's status, so a pending or cancelled booking is not picked and its sale posted by mistake (FC A11).
- *Keeps:* KP-103, KP-104, KP-105, KP-114; tests kept green: import_refund_test.dart, doc_number_test.dart, booking_tax_split_test.dart.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**50. Batch 41 · Accounts setup: chart of accounts, tax and charges, document wording, finance permissions** · risk high · 12 screens
- *Staff notice:* The four set-once accounts screens move under Setup, say who may change them, and their number boxes read back what they will save.
- *Scope:* G10-S18, G10-S19, G10-S20, G11-S10, G11-S13, G11-S14, G11-S15, G11-S16, G11-S17, G11-S18, G11-S19, G11-S20.
- *Resolves:* 19 problems, blockers G11-P1.
- *Answer first:* nothing. *Shapes it later:* BF-54, BF-43, BF-44, BF-55, BF-56, BF-36.
- *Added after FA, FB and FC were verified (section 4.10):* the Finance permissions "Account enabled" switch is shown as changing nothing today, never as access control (G11-P42, FC A16; BF-55).
- *Keeps:* KP-028, KP-114, KP-120, KP-121; tests kept green: none pin these items; the before and after pictures and a reviewer reading the diff hold them (section 7.2).
- *Checks beyond the standard nine:* document PDFs unchanged (KP-121): the nine Document Branding keys untouched.
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**51. Batch 42 · Packages** · risk medium · 6 screens
- *Staff notice:* Packages get one main button, cards on a phone, and saves that say whether they worked. Until BF-123 is answered the editors say "Saved" and drop every "live now" claim, because nothing saved here reaches mavensflytravel.com today (FD F1).
- *Scope:* G13-S1, G13-S2, G13-S3, G13-S4, G13-S5, G13-S38.
- *Resolves:* 13 problems, blockers G13-P4.
- *Answer first:* nothing. *Shapes it later:* BF-123, BF-64, BF-47, BF-74, BF-71.
- *Keeps:* KP-135, KP-139, KP-140, KP-143, KP-144; tests kept green: rules.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**52. Batch 43 · Group fares** · risk medium · 4 screens
- *Staff notice:* Group fares get clear price and seat boxes and a show/hide switch that reports its result.
- *Scope:* G13-S6, G13-S7, G13-S8, G13-S9.
- *Resolves:* 10 problems, blockers G13-P3, G13-P8.
- *Answer first:* nothing. *Shapes it later:* BF-90, BF-121, BF-18, BF-123, BF-59.
- *Keeps:* KP-135, KP-136, KP-137, KP-138, KP-140, KP-143; tests kept green: rules.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**53. Batch 44 · Price list** · risk medium · 6 screens
- *Staff notice:* The price list becomes a clear three-level list (category › service › rate) with named buttons.
- *Scope:* G13-S10, G13-S11, G13-S12, G13-S13, G13-S14, G13-S15.
- *Resolves:* 6 problems, blockers G13-P2.
- *Answer first:* nothing. *Shapes it later:* BF-18, BF-123, BF-103.
- *Keeps:* KP-140; tests kept green: none pin these items; the before and after pictures and a reviewer reading the diff hold them (section 7.2).
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**54. Batch 45 · Visas** · risk low · 3 screens
- *Staff notice:* Visas get a confirmation before one visa replaces another, and Reset says when it deletes.
- *Scope:* G13-S16, G13-S17, G13-S18.
- *Resolves:* 5 problems, blockers G13-P25.
- *Answer first:* nothing. *Shapes it later:* BF-73, BF-123.
- *Keeps:* KP-140, KP-142; tests kept green: none pin these items; the before and after pictures and a reviewer reading the diff hold them (section 7.2).
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**55. Batch 46 · Website content** · risk medium · 17 screens
- *Staff notice:* Website content's ten tabs are grouped into a few clear sub-pages, each list with one "Add" button and switches that report their result.
- *Scope:* G13-S19, G13-S20, G13-S21, G13-S22, G13-S23, G13-S24, G13-S25, G13-S26, G13-S27, G13-S28, G13-S29, G13-S30, G13-S31, G13-S32, G13-S33, G13-S34, G13-S35.
- *Resolves:* 13 problems, blockers G13-P21.
- *Answer first:* nothing. *Shapes it later:* BF-123, BF-126, BF-54.
- *Keeps:* KP-140; tests kept green: none pin these items; the before and after pictures and a reviewer reading the diff hold them (section 7.2).
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**56. Batch 47 · Import from a file** · risk low · 2 screens
- *Staff notice:* Importing from a file says which file type it accepts, and the sample template matches it.
- *Scope:* G13-S36, G13-S37.
- *Resolves:* 2 problems, blockers G13-P1.
- *Answer first:* D3-Q7. *Shapes it later:* BF-121.
- *Keeps:* KP-141; tests kept green: none pin these items; the before and after pictures and a reviewer reading the diff hold them (section 7.2).
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**57. Batch 48 · Campaign pages: list and cards** · risk medium · 5 screens
- *Staff notice:* Campaign cards name their buttons in words; the "Create Saudi Promo campaign" button no longer appears on a merely filtered list.
- *Scope:* G12-S18, G12-S19, G12-S20, G12-S21, G12-S22.
- *Resolves:* 12 problems, blockers G12-P1.
- *Answer first:* nothing. *Shapes it later:* BF-91, BF-75, BF-112.
- *Keeps:* KP-130, KP-131; tests kept green: campaign_service_key_test.dart, campaign_content_keys_test.dart, rules.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**58. Batch 49 · Campaign page editor** · risk high · 6 screens
- *Staff notice:* The campaign editor becomes a full-height panel with sections, asks before throwing away typing, and says which changes go live at once.
- *Scope:* G12-S23, G12-S24, G12-S25, G12-S26, G12-S27, G12-S28.
- *Resolves:* 20 problems.
- *Answer first:* nothing. *Shapes it later:* BF-91, BF-119, BF-120, PQ-1.
- *Keeps:* KP-130; tests kept green: campaign_service_key_test.dart, campaign_content_keys_test.dart.
- *Checks beyond the standard nine:* campaign_form_data_test, campaign_content_keys_test, campaign_form_spec_test, check_campaign_fields pass; campaignlead and campaignseo rigs pass.
- *Rollback:* standard (revert the merge commit; nothing stored changed until PQ-1 is answered). Once PQ-1 is answered yes, values this batch has written under that answer stay as written after a revert, and the changelog says so.

**59. Batch 50 · Staff and access** · risk high · 7 screens
- *Staff notice:* Adding a staff member becomes one guided sequence that shows exactly what was created; suspending and deleting ask first and say what happens.
- *Scope:* G14-S1, G14-S2, G14-S3, G14-S4, G14-S5, G14-S6, G14-S7.
- *Resolves:* 15 problems, blockers G14-P1, G14-P2.
- *Answer first:* nothing. *Shapes it later:* BF-52, BF-53, BF-55, BF-56, BF-62, BF-67, BF-63.
- *Keeps:* KP-145, KP-146; tests kept green: permission_prereq_test.dart, booking_costs_test.dart, permissions_test.dart, phone_test.dart.
- *Checks beyond the standard nine:* staff_gate_test, staff_list_timestamp_test pass; prerequisites still ticked and enforced (KP-145).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**60. Batch 51 · Settings and notification rules** · risk high · 10 screens
- *Staff notice:* Settings split into clear sub-pages that cannot save blanks over real settings; each WhatsApp event is switched in one place.
- *Scope:* G01-S23, G07-S18, G14-S8, G14-S9, G14-S10, G14-S11, G14-S12, G14-S13, G14-S14, G14-S15.
- *Resolves:* 31 problems.
- *Answer first:* nothing. *Shapes it later:* BF-48, BF-76, BF-109, BF-124, BF-125, BF-141, BF-60, BF-123.
- *Added after FA, FB and FC were verified (section 4.10):* the currency-rate, "Card payments" and tracking cards say they reach only the old storefront, not mavensflytravel.com (FC B3; BF-123).
- *Keeps:* KP-147, KP-149; tests kept green: notify_events_test.dart.
- *Checks beyond the standard nine:* notify_events_test passes; only overrides stored in the owner's rules (KP-147).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**61. Batch 52 · WhatsApp, email and AI connections** · risk medium · 7 screens
- *Staff notice:* Each connection card has one Save and a "Send test" beside it; credential boxes are never pre-filled.
- *Scope:* G07-S16, G07-S17, G14-S16, G14-S17, G14-S18, G14-S19, G14-S20.
- *Resolves:* 17 problems.
- *Answer first:* nothing. *Shapes it later:* BF-126, BF-138, BF-77.
- *Keeps:* KP-150, KP-153; tests kept green: configreport.test.mjs, rules.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**62. Batch 53 · Message templates (staff and supplier)** · risk medium · 6 screens
- *Staff notice:* Staff and supplier message templates get one sticky Save, named buttons (including the one that sends a real WhatsApp) and a preview beside each.
- *Scope:* G07-S10, G07-S11, G07-S12, G07-S13, G07-S14, G07-S15.
- *Resolves:* 25 problems.
- *Answer first:* nothing. *Shapes it later:* BF-92, BF-140.
- *Keeps:* KP-099, KP-152; tests kept green: wavariables.test.mjs, server.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**63. Batch 54 · Lead sheets** · risk medium · 7 screens
- *Staff notice:* Connecting a lead sheet becomes one guided sequence: link › map columns › test › switch on, each step showing its result.
- *Scope:* G14-S21, G14-S22, G14-S23, G14-S24, G14-S25, G14-S26, G14-S27.
- *Resolves:* 14 problems, blockers G14-P40.
- *Answer first:* nothing. *Shapes it later:* BF-127, BF-128, BF-65.
- *Keeps:* KP-151; tests kept green: apigates.test.mjs, leadsync.test.mjs.
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**64. Batch 55 · Activity log** · risk low · 5 screens
- *Staff notice:* The activity log becomes the one place to check whether a message went out, with a status word per row and a link to its record.
- *Scope:* G02-S21, G02-S22, G02-S23, G02-S24, G02-S25.
- *Resolves:* 9 problems.
- *Answer first:* nothing. *Shapes it later:* BF-94, BF-107.
- *Keeps:* KP-154; tests kept green: none pin these items; the before and after pictures and a reviewer reading the diff hold them (section 7.2).
- *Checks:* the standard nine only (section 6.1).
- *Rollback:* standard (revert the merge commit; nothing stored changed)

**65. Batch 56 · Trim and lower the budgets** · risk low · 0 screens
- *Staff notice:* Nothing changes on screen. Old code is deleted and the size limits are lowered to the new measurements.
- *Scope:* no screen redesigned.
- *Answer first:* PQ-4 (taking AppTheme.console out of lib/core/theme/app_theme.dart and lib/core/routing/app_router.dart; if refused, this batch trims only inside the console).
- *Checks beyond the standard nine:* with PQ-4 (a): main.dart.js.br below 1,007,011 B after AppTheme.console's console block leaves the first-loaded file, test/console_theme_test.dart re-pointed in the same commit, check_routes_parity and check_spa_fallback re-run because the public router changes; console part budget lowered to the measured size (D2-Q3).
- *Rollback:* Revert the commit; the old pieces return unused.

---

## 7. What stays exactly as it is

### 7.1 Hard constraints

**Never changed, by any batch:**
- **Numbering formats**: MFLY-<TYPE>-<YEAR>-<NNNN>, MFLY-BKG, MFLY-VCH, MF-BKG, MF-INV, MF-INV-B2B, RCP, -ADV, -TAX, -REFUND, MF-VCH, MF-VCH-BK, MF-FILE, JV, MF-IMP and the request numbers. The reference chip displays numbers exactly as issued. The lines that make document numbers are excluded from every sweep (DS2 §12). BF-09 (numbers made in the browser) is not touched by any screen batch.
- **Pricing maths and voucher money rules**: no screen recomputes a price; vouchers stay price-free (refused if they carry amounts); `admin_providers.dart` is not touched. The money box only stops a save that would have stored a different number from the one typed.
- **Error codes**: kept and shown as received, with the received message and the gateway job id where there is one (KP-060, KP-100); plain words are added above them, never in their place.
- **Backend contract**: every `POST /admin/gateway` action and payload, `POST /admin/voucher/<id>`, and the order of calls in sections 5.1 to 5.4. Status, client type, discount type, rate basis and voucher scope are sent as their display labels, so on-screen renames go through a display map, never the sent value.
- **PDFs**: the Premium and Simple designs and themes, the seven PDF files, the invoice, statement and voucher PDFs and the nine Document wording keys. **The Urdu / English pre-print language question** (`print_language.dart`) and where it asks (KP-009).
- **Brand**: navy #102748, blue #004577, ice blue #0E7BDA; Montserrat and Nunito from `assets/google_fonts`; English only.
- **Permission gates**: all 37 exactly as today (D1 Appendix A); cost and margin hidden in Bookings and shown in Supplier requests; the quotation list's role scope.
- **Scope**: `lib/features/admin/` and the console's own design files. Not `server/`, `firestore.rules`, `tool/seo`, the public routes or the staff Android app. Outside the console folder, only these, each named in its batch: tests in `test/` and rigs in `tool/rules/` re-pointed where a pinned word changes on purpose (never loosened); the screenshot harness in `tool/shots/`; the owner's two documents in `docs/` (check_owner_docs). **Need a yes first:** D2-Q2 (a new block in `lib/core/design/tokens.dart`), D3-Q7 (`lib/core/utils/export/`), D2-Q3 and D2-Q4 (additions to `tool/build/`), and **PQ-4 for batch 56: moving AppTheme.console out of `lib/core/theme/app_theme.dart` and `lib/core/routing/app_router.dart` (the public router; route parity and SPA fallback re-run); if refused, batch 56 trims only inside the console.**
- **Guards**: `check_glyphs`, `check_toolbars`, `check_contrast`, `check_motion` and `check_package_consistency` stay green, with every other pipeline check; the first-loaded bundle stays at or below 1,007,011 bytes of its 1,050,000 budget ("trim, never raise").
- **Business rules**: nothing that looks like a bug but might be business logic is fixed silently; it is a BF question, and until answered the screen shows today's behaviour in honest words.

### 7.2 The keep list, with the tests that pin them

All 172 keep items ([KP](audit/KP-keep-list.md); per flow: Quotation 32, Booking 24, Voucher 7, Procurement 38, Accounts 22, Leads and marketing 11, Catalogue 10, Staff and settings 10, Shell 18) are restyled, never removed: the behaviour, its words and its stored values stay; only the look changes, in the batch shown. **Deliberate exceptions, each re-pointing its pin in the same commit:** KP-155 labels (only if N1 is not (c)); KP-161 toggle moves from the top bar into the account menu (key `mf.console.dark` unchanged), and is removed only if D2-Q1 is (b), which would knowingly drop a keep item; KP-162 dialog becomes a panel (strings kept); KP-168 AdminTopBar loses its Back/Forward parameters; KP-017 labels lose their capitals; KP-027 Rates tab hidden only after D3-Q4; KP-001 autosave starts only after the draft choice when a draft already exists (S1). **64 have no test**; for those the before and after pictures and a reviewer reading the diff hold them, and a test is added in the batch where one is cheap. The eight the request names come first.

| Keep item | What must stay (shortened; full text in KP) | Batch | Pinned by |
|---|---|---|---|
| KP-001 *(named)* | Autosave drafts with restore: a new quotation is autosaved every 4 seconds when it changed and once more when… | 1, 5 | test/quotation_phase2_test.dart |
| KP-002 *(named)* | Popup-guided quotation creation: 'New quotation' opens 'New quotation — what are you quoting?' (service cards… | 1, 4 | test/quotation_phase2_test.dart |
| KP-003 *(named)* | Validity indicator: the step rail shows each step as valid, incomplete with the reason under its label, or st… | 5 | test/quotation_phase2_test.dart |
| KP-008 *(named)* | PDF themes Premium and Simple: chosen per quotation on the last step ('Premium — 4-page magazine' / 'Simple —… | 7 | test/d09_local_pdf_test.dart, test/document_theme_test.dart |
| KP-009 *(named)* | Urdu/English pre-print language gate: the gate itself (showPrintLanguageDialog: 'Print language · پرنٹ کی زبا… | 1, 7 | test/quotation_console_phase1_test.dart, test/quotation_adapter_test.dart |
| KP-017 *(named)* | List KPI strip on Quotations: four tappable cards 'Drafts', 'Sent to customer', 'Confirmed', 'Follow-up neede… | 1 | test/quotation_phase2_test.dart |
| KP-018 *(named)* | Per-row quotation actions: 'Open / Edit', 'Download PDF', 'Print PDF', 'Share on WhatsApp', 'Duplicate', plus… | 1 | test/quotation_phase2_test.dart, test/quotation_pdf_actions_test.dart |
| KP-057 *(named)* | Voucher picker: a searchable list of confirmed quotations and bookings ('<booking> › <quotation>') that fills… | 2 | test/quotation_phase2_test.dart |
| KP-161 | Dark mode: top-bar toggle, saved in the browser ('mf.console.dark'), loaded before first paint, navy rail in… | 9 | no test: pictures and review |
| KP-004 | Save gate: 'Save quotation' (and Ctrl+S / Ctrl+Enter) works only when all five readiness checks pass, and the… | 5, 7 | test/phase1_wizard_test.dart, test/quotation_phase2_test.dart |
| KP-005 | The quotation number is issued only by the server on save (MFLY-<TYPE>-<YEAR>-<NNNN>, bookings MFLY-BKG-YYYY-… | 1, 5 | test/phase1_wizard_test.dart, test/quotation_adapter_test.dart |
| KP-006 | Staged save progress and results: 'Saving quotation…', 'Rendering PDF…', 'Storing in Drive…' with elapsed sec… | 5, 7 | test/phase1_wizard_test.dart, test/quotation_console_phase1_test.dart |
| KP-007 | The 'Document' menu (Preview PDF, Print PDF, Download PDF, Save PDF to Drive, Preview voucher, Print voucher)… | 7 | test/d09_local_pdf_test.dart, test/quotation_console_phase1_test.dart |
| KP-010 | Sample and preview marks are decided by the data: a quotation PDF with no number is a sample (isSample) and a… | 1, 7 | test/d09_local_pdf_test.dart, test/quotation_console_phase1_test.dart, test/phase1_goldens_test.dart, test/quotation_adapter_test.dart |
| KP-011 | Reopening a saved quotation loads every field, with honest banners for not found, failed load and Sheets-only… | 5 | test/phase1_wizard_test.dart, test/quotation_adapter_test.dart |
| KP-012 | Rate lists: the four rate masters load in parallel; a failure for one kind leaves the others working and neve… | 3, 5, 6 | test/phase1_goldens_test.dart, test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, tool/rules/quotationnative.test.mjs |
| KP-013 | Stable test handles in the builder: field keys per line ('visa-<n>-type', '-pax', '-rate', 'hotel-<n>-…', 'tr… | 6 | test/phase1_goldens_test.dart, test/phase1_wizard_test.dart, test/admin_redesign_golden_test.dart |
| KP-014 | Keyboard shortcuts: Ctrl+S save, Ctrl+Enter next or save, Ctrl+P print, Esc back (all obey the save gate). | 5 | test/quotation_phase2_test.dart |
| KP-015 | Pricing math: on-screen totals, the PDF and the saved totals come from the same functions (liveQuotationPrici… | 7 | test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, tool/rules/quotationadapter.test.mjs |
| KP-016 | Stored-PDF actions once a quotation has a number (Preview, Print, Download, WhatsApp, Copy link, Email); link… | 1, 7 | test/quotation_pdf_actions_test.dart |
| KP-019 | Duplicate rule: same content, no number, status Draft, payments cleared, 'prepared by' the viewer; a Sheets-o… | 1 | no test: pictures and review |
| KP-020 | PDF status chip per row: 'PDF stored' / 'No PDF yet'. | 1 | test/quotation_phase2_test.dart |
| KP-021 | Refresh keeps rows on screen while reloading (the bookings list reuses its data for 60 seconds, Refresh alway… | 1, 2 | no test: pictures and review |
| KP-022 | Role scope on the quotation list: the owner sees all quotations, staff see their own (by 'prepared by'). | 1 | no test: pictures and review |
| KP-023 | Quotation status colours are mapped onto the shared StatusTone grammar (decision written in the code). | 1, 7 | test/console_states_test.dart, tool/build/check_contrast.mjs |
| KP-024 | Loading and error states on the quotation and bookings lists: delayed skeleton keyed 'console-table-skeleton'… | 1, 2 | test/quotation_console_phase1_test.dart, test/phase1_wizard_test.dart |
| KP-025 | Remembered table state 'admin.quotations' and 'admin.quotation.bookings' (search, sort, columns, page survive… | 1, 2 | no test: pictures and review |
| KP-026 | Wire values: status, client type, discount type, basis and scope labels are sent to and read from the server;… | 2, 6, 7 | test/d09_local_pdf_test.dart, test/phase1_goldens_test.dart |
| KP-027 | The quotation module is one entry with three tabs (list, bookings and vouchers, masters) sharing one adapter,… | 1 | test/admin_redesign_golden_test.dart |
| KP-028 | Document content sources: terms, included and excluded lists come from settings/docs (quotationTerms, quotati… | 41 | no test: pictures and review |
| KP-029 | Share text is amount-free (greeting, customer name, document kind and number, link); WhatsApp link rule (digi… | 1 | test/quotation_pdf_actions_test.dart, tool/rules/quotationnative5.test.mjs |
| KP-030 | Line cards rebuild their text boxes with fresh keys whenever a draft is applied (restore, reopen, duplicate),… | 5, 6 | no test: pictures and review |
| KP-031 | Golden images that pin today's look and need deliberate re-approval after a restyle: redesign-quotation-build… | 1, 5 | test/admin_redesign_golden_test.dart, test/phase1_goldens_test.dart |
| KP-032 | Developer script that writes eight sample PDFs (Premium and Simple, quotation and voucher, English and Urdu). | 7 | no test: pictures and review |
| KP-033 | Booking CRM KPI strip: nine tappable tiles whose counts come from the same lens rules as the list (applyLens,… | 19 | test/booking_lens_test.dart, test/booking_lifecycle_test.dart |
| KP-034 | Deep search: one box finds a booking by PNR, supplier reference, supplier name, invoice or quotation number a… | 19 | test/booking_crm_table_test.dart |
| KP-035 | Booking table: stable unique column ids, numeric sort keys, days-to-travel sorts by number with no date last;… | 19 | test/booking_crm_table_test.dart |
| KP-036 | Per-row Open and the Quick view peek with its own Open button; booking alerts in the bell open the booking. | 19 | test/booking_lens_test.dart |
| KP-037 | 'Load older' widens the 300-booking window; CSV export of what is on screen. | 19 | test/booking_lens_test.dart |
| KP-038 | Write actions are hidden from view-only staff (bookings.update; canManage). | 19, 20 | test/booking_lens_test.dart |
| KP-039 | Booking reports: 'Reports' opens the drawer; preview, Excel and PDF are the same table; exports through the s… | 23 | test/booking_lens_test.dart, test/booking_costs_test.dart, test/booking_lifecycle_test.dart, test/booking_reports_test.dart |
| KP-040 | Report money rules: Selling = invoice revenue net of tax, cancelled invoices excluded; Outstanding = the invo… | 23 | test/booking_reports_outstanding_test.dart, test/booking_reports_test.dart, test/invoice_ledger_test.dart, test/invoice_table_test.dart |
| KP-041 | The booking detail posts nothing to the ledger; MONEY says its figures are 'read from the invoice and the led… | 20 | test/booking_lens_test.dart, test/booking_costs_test.dart |
| KP-042 | A task cannot be marked 'Not required' without a reason. | 20 | test/booking_lens_test.dart |
| KP-043 | Deadlines are chosen with a date picker and carry a time-zone label. | 22 | no test: pictures and review |
| KP-044 | Cancelling needs bookings.cancel and records reason, penalty and refund owed; 'Mark refund paid' is the only… | 20, 22 | no test: pictures and review |
| KP-045 | A booking that no longer exists says so ('is not there any more') instead of spinning. | 20 | test/booking_lens_test.dart |
| KP-046 | The service form is drawn from the service spec; nights are counted from the dates, never typed; switching se… | 22 | test/booking_lens_test.dart |
| KP-047 | Cost and margin hidden unless Accounts or accounts.costing, and hidden cost is carried through an edit, never… | 21, 22 | test/booking_quick_add_widget_test.dart, test/booking_costs_test.dart |
| KP-048 | Add booking is one form and one write: 'Add booking', 'Customer name *', 'WhatsApp number', 'What was booked… | 22 | test/booking_quick_add_widget_test.dart, test/booking_lens_test.dart, tool/rules/gateway.test.mjs |
| KP-049 | Lead conversion hands the booking form everything the lead knows (BookingPrefill.fromLead), keeps the lead id… | 15, 22 | test/booking_lens_test.dart |
| KP-050 | Booking number format MF-BKG-YYMMDD-NNNNN0, made once per save and used as the record id. | 22 | test/doc_number_test.dart |
| KP-051 | The booking pop-up and Add booking cannot be closed by a click on the dimmed background (to be extended to th… | 20, 22 | no test: pictures and review |
| KP-052 | Calendar: reachable from Booking CRM ('Calendar'); draws every booking the user may see, not the current filt… | 19 | test/booking_calendar_test.dart, test/booking_lifecycle_test.dart |
| KP-053 | A new booking's service starts as 'On request', never 'Confirmed'; Confirmed needs a supplier reference to co… | 22 | no test: pictures and review |
| KP-054 | The customer's email is saved in lower case (the customer's My Account page matches on it). | 22 | no test: pictures and review |
| KP-055 | Booking documents are never deleted: uploading into a filled slot supersedes and keeps the old file; required… | 21 | test/booking_documents_test.dart |
| KP-056 | The cost dialog accepts a negative amount as a refund or downward correction. | 21 | test/booking_costs_test.dart |
| KP-058 | A quotation booking row's 'Issue voucher' fills the voucher form's quotation number and switches to the VOUCH… | 2 | test/quotation_phase2_test.dart |
| KP-059 | Voucher money rule: vouchers are price-free. The quotation voucher is always requested with carriesAmounts: f… | 2 | test/phase1_goldens_test.dart, test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, test/document_theme_test.dart |
| KP-060 | Voucher error codes and messages are shown as received: voucher_amount_local, voucher_failed (console), vouch… | 2 | test/quotation_adapter_test.dart, tool/rules/quotationadapter.test.mjs |
| KP-061 | Seven voucher scopes FULL / HOTEL / TRANSPORT / ZIYARAT / VISA / FLIGHT / TOUR, sent as their label. | 2 | tool/rules/quotationnative2.test.mjs, tool/rules/quotationnative5.test.mjs |
| KP-062 | Procurement and Booking CRM vouchers: issue once, then the button shows the number and re-opens it ('Issue vo… | 2, 20, 25 | tool/rules/bookingvoucher.test.mjs |
| KP-063 | Finance voucher PDF: per-row download ('Download voucher PDF'), gated on 'export', still available on voided… | 36 | test/voucher_pdf_button_test.dart |
| KP-064 | Desk KPI strip above the request list: 13 tiles computed from loaded requests and quotes, never stored. | 24 | test/admin_menu_drawer_test.dart |
| KP-065 | Per-row request actions: row menu (retry customer message, send / re-send to vendors, internal costing PDF, c… | 24 | no test: pictures and review |
| KP-066 | Request list: CSV and PDF export follow the active status chip, desk chip and search from one column definiti… | 24 | no test: pictures and review |
| KP-067 | Permission gates pinned by tests: Diagnostics on procurement.manage; 'Central Leads' and 'Booking Data' on cr… | 24, 34 | tool/rules/apigates.test.mjs, tool/rules/gatewaycontract.test.mjs |
| KP-068 | Central Leads dialog with 'Send test row' (reports inline, disabled while running) and the complete submissio… | 34 | tool/rules/centrallead.test.mjs |
| KP-069 | Diagnostics rows 'Vendor sheet privacy' / 'PUBLIC LINK on' and 'SYNC FAILING', a scrolling body and 'Copy rep… | 34 | tool/rules/sharing.test.mjs, tool/rules/vendorhealth.test.mjs |
| KP-070 | Send-to-vendors dialog: vendor preview, re-send warning, per-vendor result streamed live, and an honest 45-se… | 28 | no test: pictures and review |
| KP-071 | Delete request removes its documents in the same batch (owner only). | 28 | no test: pictures and review |
| KP-072 | Cancelling a request always asks first and states the effect on the customer's tracker. | 27 | no test: pictures and review |
| KP-073 | Approval confirmation names the supplier and price, shows selling price, cost, margin, difference from the ch… | 26 | test/fx_quote_cost_test.dart, test/pdf_gallery_test.dart |
| KP-074 | Private costing: approval writes cost and margin to hotelRequests/{id}/private/costing and the selling price… | 26 | tool/rules/costingprivacy.test.mjs, tool/rules/vendorpull.test.mjs |
| KP-075 | Floating-screenshot notice on a quote ('floating-image' marker, 'Supplier pasted the screenshot FLOATING over… | 26 | tool/rules/driveattach.test.mjs, tool/rules/gateway.test.mjs, tool/rules/server.test.mjs |
| KP-076 | Desk PDFs: customer quotation from a quote (selling price only) and the WhatsApp-to-customer link; internal c… | 24, 26 | test/pdf_gallery_test.dart |
| KP-077 | Request numbers: MF-REQ-YYYYMMDD-NNNN from nextRequestNumber, shown exactly as stored; test rows numbered TES… | 24, 25 | no test: pictures and review |
| KP-078 | Request status words: the summary line, supplier and customer state labels, tones, ranks and the order of che… | 24 | test/request_state_test.dart, tool/rules/gateway.test.mjs |
| KP-079 | 'Set final rate' writes the confirmed rate and the selling price together. | 27 | tool/rules/quotedoc.test.mjs |
| KP-080 | Create / Connect / Repair for the Central Leads and Booking Data registers stay single gateway calls (the ser… | 34 | tool/rules/centrallead.test.mjs, tool/rules/gatewaycontract.test.mjs, tool/rules/apigates.test.mjs, tool/rules/bookingmirror.test.mjs |
| KP-081 | Row action 'Refresh this row in the vendor sheets (no messages sent)' (writes rowRepair: true) exists but is… | 24 | no test: pictures and review |
| KP-082 | The manual status chips never offer 'Sent to vendors', 'Waiting for vendor response' or 'Some vendors have re… | 25 | no test: pictures and review |
| KP-083 | 'Need booking' / 'Payment received' result reports both legs separately: sheet updated and WhatsApp sent, or… | 27 | no test: pictures and review |
| KP-084 | Read-status badge on each quote (extracted / reviewed / needs review / failed / off / removed / processing);… | 26 | no test: pictures and review |
| KP-085 | Vendor health: red 'SYNC FAILING' pill with the last error as tooltip, separate from Active; a failed sync re… | 30 | tool/rules/vendorhealth.test.mjs, test/staff_list_timestamp_sweep_test.dart |
| KP-086 | Supplier sheet addresses are credentials: exports show only 'configured' / 'not configured'; supplier health… | 30, 32 | tool/rules/apigates.test.mjs, tool/rules/leadsheet.test.mjs, tool/rules/sharing.test.mjs |
| KP-087 | Delete-vendor confirmation explains the consequence and recommends switching Active off instead; turning OFF… | 30 | no test: pictures and review |
| KP-088 | Double-press guards on Save in the vendor form and the hotel form. | 30, 31 | no test: pictures and review |
| KP-089 | Pinned gateway status strip in the vendor form: reserves its space so buttons never move, shows a spinner and… | 30 | tool/rules/vendorhealth.test.mjs |
| KP-090 | 'Plan migration (dry run)' calls planMigration and reports 'DRY RUN — nothing was changed.'; the 7-minute mes… | 30 | tool/rules/vendorhealth.test.mjs, tool/rules/migratetab.test.mjs, tool/rules/headerplan.test.mjs, tool/rules/migrateexec.test.mjs |
| KP-091 | 'Create sheet' writes the sheet id into the form and the vendor record before sharing, so a second press cann… | 30 | no test: pictures and review |
| KP-092 | The booking-sync panel says 'No sync failures recorded.' rather than showing nothing. | 30 | no test: pictures and review |
| KP-093 | Server rule: a vendor whose services list is empty matches no request ('NO VENDOR MATCHED'); the form's wordi… | 30 | tool/rules/gateway.test.mjs |
| KP-094 | Status glossaries: the supplier and customer lists in the procurement settings keep every backend status as a… | 33 | tool/build/check_glossary.mjs |
| KP-095 | Settings dialogs: the hub opens child panels on the desk after closing itself; the vendor pipeline reloads it… | 33 | no test: pictures and review |
| KP-096 | Credentials in the vendor pipeline: the sheet token is masked by default, revealed on purpose and copied with… | 33 | tool/rules/apigates.test.mjs, tool/rules/gateway.test.mjs |
| KP-097 | First-time warning before customer emails start; sheet and WhatsApp switches are separate per service, with t… | 33 | no test: pictures and review |
| KP-098 | New request form: 'Lead source', 'Campaign (optional)', 'Lead destination' with 'Register only' and routing {… | 29 | tool/rules/centrallead.test.mjs, tool/rules/fanout.test.mjs, tool/build/check_intake.mjs |
| KP-099 | Supplier WhatsApp templates: Test sends the chosen service; the preview comes from the server (no hard-coded… | 53 | tool/rules/wavariables.test.mjs, tool/rules/server.test.mjs |
| KP-100 | Gateway honesty: gateway calls answer with a job id and the console waits per action (default 90 seconds); a… | 2, 27, 28 | test/quotation_console_phase1_test.dart, tool/rules/gateway.test.mjs, tool/rules/rules.test.mjs |
| KP-101 | Delivery tab: send-out records parsed with delivered / failed / not-configured counts; supplier health has si… | 32 | test/delivery_test.dart, tool/rules/fanout.test.mjs, tool/rules/gateway.test.mjs |
| KP-102 | Finance Dashboard KPI strip (eight tiles) and the home screen's Accounts Pulse rule: 'Sales today' / 'Receive… | 13, 39 | test/dashboard_and_aging_test.dart |
| KP-103 | File Costing totals readout 'Sell · Cost · Margin' for the current filter. | 40 | no test: pictures and review |
| KP-104 | Accounts numbering: vouchers docNumber('MF-VCH'), booking files docNumber('MF-FILE') with the existing number… | 36, 40 | test/import_refund_test.dart, test/doc_number_test.dart |
| KP-105 | Tax split on booking import: sale posted net of tax plus a tax journal to Taxes Payable; both dated on the bo… | 40 | test/booking_tax_split_test.dart |
| KP-106 | Debit/credit mapping per voucher type (sale, receipt, bill, payment, expense, transfer, journal). | 36 | test/dashboard_and_aging_test.dart, test/finance_math_test.dart, test/import_refund_test.dart |
| KP-107 | Currency rule: the PKR figure is filled from amount x rate and must pass fxAgreesPkr, the same check as the d… | 36 | test/fintxn_currency_test.dart |
| KP-108 | Void keeps the voucher for the audit trail and asks first ('Void this voucher?'). | 36 | no test: pictures and review |
| KP-109 | Approval flow: entries by users without 'approve' post as PENDING and approvers see 'Approve entry'; a compou… | 36, 37 | tool/rules/rules.test.mjs |
| KP-110 | Voucher attachments stored in finTxns/{id}/blob/main and fetched only when viewed. | 36 | no test: pictures and review |
| KP-111 | Party handling: search-as-you-type by name or phone; create a new customer or vendor from inside the voucher… | 35, 36 | tool/rules/partymatch.test.mjs, test/parse_pkr_test.dart, tool/rules/docextract.test.mjs |
| KP-112 | CSV party import skips existing parties by phone then name and never re-applies an opening balance. | 35 | no test: pictures and review |
| KP-113 | Statement and report PDFs (Statement of Account, report PDFs, party statement 'PDF in new tab' / 'Download st… | 35, 37, 39 | no test: pictures and review |
| KP-114 | Delete booking file asks first with an honest explanation; account edit keeps fields the dialog does not show… | 40, 41 | no test: pictures and review |
| KP-115 | Invoices & Receipts KPI strip: 'Outstanding', 'Collected (receipts)', 'Invoices'. | 16 | no test: pictures and review |
| KP-116 | Invoice table: per-row Open (row click) and quick-view peek; per-row 'Delete' with the ledger-consequence con… | 16 | tool/rules/b2cspeed.test.mjs, test/invoice_table_test.dart |
| KP-117 | Invoice document actions: Print / download PDF (design and theme unchanged), Excel export, Edit, 'Mark paid ›… | 16 | test/pdf_gallery_test.dart, test/invoice_ledger_test.dart |
| KP-118 | New invoices are B2C with no chooser; historical B2B documents still render ('B2B — Travel Agent'). | 17 | tool/rules/b2cspeed.test.mjs |
| KP-119 | Invoice save result says plainly whether it was 'saved and posted to the ledger' or 'SAVED, but NOT posted to… | 17 | no test: pictures and review |
| KP-120 | Tax posting repair: a dry run ('Check what would change') before a confirmed re-post, naming skipped invoices. | 41 | no test: pictures and review |
| KP-121 | Document Branding fields feed every PDF (invoice, receipt, statement, quotation, server-sent quotation); PDF… | 41 | no test: pictures and review |
| KP-122 | Visa CSV import skips rows whose reference is already in the ledger and derives a stable reference per row. | 37 | no test: pictures and review |
| KP-123 | Reconciliation ticks are saved on each voucher, so an accountant can stop and resume. | 38 | no test: pictures and review |
| KP-124 | Leads KPI strip: Today's leads, New / untouched, Follow-ups due, Converted, Lost, Payment pending. | 14 | no test: pictures and review |
| KP-125 | Per-row Open (full lead) and quick-view peek in the leads table; Excel and PDF export with 19 columns includi… | 14 | no test: pictures and review |
| KP-126 | Convert to booking refuses a second booking for the same lead (bookingForLead) and opens the full form prefil… | 15 | test/booking_lens_test.dart |
| KP-127 | Attribution panel 'WHERE THIS LEAD CAME FROM' with the source shown in words (sourceLabel). | 15 | test/attribution_labels_test.dart |
| KP-128 | Bulk delete confirmation that counts inquiries and bookings and warns about passport/CNIC documents; source g… | 14 | tool/rules/b2cspeed.test.mjs |
| KP-129 | The notes box clears only after the note is saved; the New Lead dialog stays open on a failed save; bulk 'Set… | 14, 15 | no test: pictures and review |
| KP-130 | Campaign draft and publish are separate, and Publish asks first naming the campaign and dates; Save is acknow… | 48, 49 | test/campaign_service_key_test.dart, test/campaign_content_keys_test.dart |
| KP-131 | Campaign index and seed guards: Save adds the slug to doc('_index'); the list ignores '_index'; the Saudi see… | 48 | tool/rules/rules.test.mjs |
| KP-132 | Lead performance and CRM Insights arithmetic: pipeline, won and lost PKR, ranking by money, campaign and sour… | 13, 18 | test/marketing_perf_test.dart |
| KP-133 | Dashboard lead figures and the activity feed are narrowed to the user's own department unless owner or Accoun… | 13 | no test: pictures and review |
| KP-134 | Follow-up reminders are sent once per console session when the lead list first loads. | 9 | no test: pictures and review |
| KP-135 | Per-row 'Download PDF' of the package brochure and 'Fare sheet PDF' of a group ticket (designs unchanged). | 42, 43 | no test: pictures and review |
| KP-136 | Group Tickets KPI strip (Active groups, Seats available, Filling fast, Sold out) counts all tickets, while th… | 43 | no test: pictures and review |
| KP-137 | Group ticket cost price hidden from non-cost users in the list, editor, Excel and PDF export (export columns… | 43 | no test: pictures and review |
| KP-138 | Group status follows seats: 0 seats = Sold Out; Closed stays manual. | 43 | no test: pictures and review |
| KP-139 | Packages: 'Save with no price?' guard before a package goes public at PKR 0 and the 'not a number' price chec… | 42 | no test: pictures and review |
| KP-140 | Confirmation before deleting packages, group tickets, services and rates, content items, and before resetting… | 42, 43, 44, 45, 46 | no test: pictures and review |
| KP-141 | Import flow: sample template, required-column check, per-row error list with row numbers, preview before writ… | 47 | no test: pictures and review |
| KP-142 | Visa address (slug) cannot change after creation; visas override built-ins by slug. | 45 | no test: pictures and review |
| KP-143 | Row action gates follow the database rule keys: packages.publish for Show / Hide, packages.delete and groupTi… | 42, 43 | tool/rules/rules.test.mjs |
| KP-144 | Import website content is idempotent: each collection is seeded only while it is empty, so real data is never… | 42 | no test: pictures and review |
| KP-145 | Permission prerequisites ticked automatically and enforced again at save (withPermPrerequisites); permsConfig… | 50 | test/permission_prereq_test.dart, test/booking_costs_test.dart, test/permissions_test.dart |
| KP-146 | Staff mobile number normalised to +92 form and the WhatsApp-verified flag forced off without a valid number;… | 50 | test/phone_test.dart |
| KP-147 | Owner's 'Notification events' matrix: untouched events follow the built-in default (only changes stored); In-… | 51 | test/notify_events_test.dart |
| KP-148 | My notifications: a person can only switch a channel off for themselves; ticks the owner disabled are greyed,… | 12 | test/notify_events_test.dart, tool/rules/apigates.test.mjs |
| KP-149 | Settings: the muted-events banner and 'MUTED' / 'on' chip labels; Marketing & Tracking save reported only aft… | 51 | no test: pictures and review |
| KP-150 | Email & AI: credentials go to write-only vault records and the password and key boxes are cleared after save;… | 52 | tool/rules/configreport.test.mjs, tool/rules/rules.test.mjs |
| KP-151 | Google Sheets lead import: 'Sync now' asks the server first and uses the browser importer only as a fallback;… | 54 | tool/rules/apigates.test.mjs, tool/rules/leadsync.test.mjs |
| KP-152 | Staff WhatsApp templates: 'Reset all to defaults' asks first; live WhatsApp-style preview beside each editor;… | 53 | no test: pictures and review |
| KP-153 | Twilio / WhatsApp setup: credential boxes never pre-filled; changing the sending number shows old and new and… | 52 | no test: pictures and review |
| KP-154 | System Logs: read-only, newest first (limit 120); loading, denied and empty shown differently; rows kept whil… | 55 | no test: pictures and review |
| KP-155 | Sidebar: order, labels and gates of the 36 sections (plus 'Quotations' after 'Dashboard'); the rail receives… | 10 | test/booking_lens_test.dart, tool/build/check_owner_docs.mjs, tool/rules/b2cspeed.test.mjs |
| KP-156 | Sidebar source pins: 'if (inGroup.isEmpty) continue;', the item label as tooltip, the department label, 'Pre-… | 10 | test/console_states_test.dart |
| KP-157 | Menu icon at 960 px wide opens the drawer. | 10 | test/admin_menu_drawer_test.dart |
| KP-158 | Sign-in: never reveals whether an email exists (one message for wrong password and unknown account; 'If an ac… | 8 | no test: pictures and review |
| KP-159 | Forced password change before the console opens while mustChangePassword is true; the flag is cleared on succ… | 8 | no test: pictures and review |
| KP-160 | 'Connecting' screen retries with a widening gap; three access states: still checking (spinner), could not che… | 8 | test/staff_gate_test.dart |
| KP-162 | Notification bell with unread count; Notifications dialog with 'Unread' and group filters, 'Mark all read', t… | 9, 12 | test/notify_events_test.dart |
| KP-163 | Connection banner: a write probe every 120 seconds, three strikes before the alarm, clears on the first succe… | 9 | no test: pictures and review |
| KP-164 | The console code loads only when /admin is opened, in its own theme and error boundary; part of how the bundl… | 8 | tool/build/check_bundle_size.mjs |
| KP-165 | Build guards that apply to any change in the console: check_glyphs (single chevron U+203A, never U+2192), che… | 9 | tool/build/check_glyphs.mjs, tool/build/check_toolbars.mjs, tool/build/check_contrast.mjs, tool/build/check_motion.mjs, tool/build/check_package_consistency.mjs, tool/build/check_density.mjs, tool/build/check_dialog_actions.mjs, tool/build/check_sharing.mjs |
| KP-166 | Rail contrast contract: navigation text, icon and group colours measured against the rail gradient's lightest… | 10 | tool/build/check_contrast.mjs |
| KP-167 | The server serves the console only at the exact path /admin and redirects the admin host's root there; any pe… | 9 | tool/build/check_spa_fallback.mjs |
| KP-168 | Golden test constructors: AdminSidebar and AdminTopBar with their current parameters and kAdminNavItems; Dash… | 0.3, 9, 10 | test/admin_redesign_golden_test.dart |
| KP-169 | dialogWidth keeps every dialog inside the viewport. | 0.3 | test/console_states_test.dart |
| KP-170 | AsyncSection: loading skeleton 'console-skeleton', 'Could not load <what>' and 'Try again'. | 0.3 | test/console_states_test.dart |
| KP-171 | Dashboard KPI strip (Leads Pulse, Pipeline & Payments tiles; 5/4/3/2 columns by pane width, measured on the c… | 13 | no test: pictures and review |
| KP-172 | Money and date shapes: rs() gives 'Rs 45,000' and '(Rs 45,000)' for negatives; dayOf gives '21 Oct 2026'. | 0.3 | no test: pictures and review |

---

## 8. Risks and how each is contained

| # | Risk | How it is contained |
|---|---|---|
| 1 | **A merged batch is assumed to be live**, or a deploy publishes two months of unpublished database rules (the deploy has not succeeded on `main` since 2 October) | Nothing is released until D3-Q1 is settled (compare the live rules, test away from the live database); every changelog says "merged" or "live"; the one-line density repair reaches `main` only with that decision (BL, A05-10) |
| 2 | **A restyle changes a business rule by accident** (a status grouping, a default, a filter) | Display maps only; stored and sent values never change; anything that changes a filter's grouping or a stored value is a BF or D3 question; the safety repairs that change a stored value are held (G14-P40, D3-Q5) |
| 3 | **The money box stops saves staff are used to** | Interim mode stops only saves that would store a different number from the one typed, and says how to type it; needs D3-Q6; BF-18 then settles what the box accepts |
| 4 | **Tests or rule rigs break** (about 60 pinned labels, pinned widget types, 16 rigs reading source, 13 of them the desk's 8,145-line file) | Parts render the Material widgets the tests look for; strings extracted before a file is touched; pins re-pointed in the same commit, never loosened; the desk is split into eleven batches (24 to 34) |
| 5 | **The first-loaded bundle grows** (43 KB of headroom) | All v2 code in the deferred console part; no new package, font or weight; delete in the same batch as replace; size measured every batch; D2-Q3 adds a console-part budget |
| 6 | **The address scheme misbehaves** (a reload of the console, an advertising page view per click, Back unloading the console) | Proved in batch 9 before anything is built on it; query addresses on `/admin` need no server or router change (N2); fallback: the same pages without addresses |
| 7 | **The guards cannot see the new parts** (toolbars, dialog actions, motion) | No part lays out buttons in a Row with a Spacer; every batch is checked by eye at 390 px; D2-Q4 extends the two checks |
| 8 | **New colours ship unmeasured** | The ten new values and every new pair are added to `check_contrast` in the same commit (D2-Q2) |
| 9 | **Keep items without a test drift** (64) | Before and after pictures of every screen in scope; a reviewer reads the diff; a test added where cheap |
| 10 | **Before pictures are incomplete** (7 screens cannot be drawn offline; filled screens need sample data) | D3-Q3 (emulator route), D3-Q2 (data marked SAMPLE, kept out of the app and website) |
| 11 | **Owner answers stall the work** | About 20 questions hold anything (sections 9.1 to 9.4), each only its own batch or item; every other batch ships today's behaviour in honest words; held safety items do not hold their batch |
| 12 | **Dark mode doubles the work** | Dark values come from the same roles as light and are measured once; if D2-Q1 is "remove", the switch goes in batch 9 and the dark column is dropped |
| 13 | **Staff are retrained by renamed sections** | Old names are found by Find; N1 lets the owner keep today's names; the owner's two instruction documents are rewritten in the same change |
| 14 | **Website screens keep promising what they do not do** (FD F1) | Every "live now" claim is removed in batches 42 to 46; no Publish button until BF-123 |
| 15 | **Two people save the same record and the last save wins** (BF-70) | Not changed by this plan: it is the owner's question; the redesign adds no locking and claims none |
| 16 | **A batch is called done without proof** | Done means: the nine checks green, pictures at both widths, the changelog with both bundle sizes; reviewed against this plan's row for that batch |
| 17 | **A screen states what the server or the live database rules do, and the live system differs** (which quotation engine answers is set on the live server; the live rules have not been published since 2 October and may differ from the repository's) | Screens report what each call returned (batches S4, 2, 7, 16, 26); where a message also says what the server does next on its own (the customer being sent the quotation after an approval, batches S4 and 26), it is worded as the server's usual behaviour read from its code, never as a result, and checked once against the live system before that batch is released; a message that rests on the rules in the repository (an approval or a payment by staff outside Accounts) is checked against the live rules when D3-Q1 (a) compares them, before that batch is released; section 4.10 marks each such finding |

---

## 9. Decisions for the owner

**How to answer.** Reply with the id and the letter, for example "D3-Q6: a". The recommended choice is marked. Questions in 9.1 to 9.4 hold work (except D2-Q3 and D2-Q4, which nothing waits for; their own lines say why they are asked early); the rest only shape a batch, which ships with today's behaviour in honest words until you answer.

### 9.1 Before any work starts

- **D3-Q1. How do finished batches reach the live console?** The automatic release has not worked since 2 October, and if it ran now it would also put live two months of database rules (who may read and change which records) that were never published. (a) **Recommended:** first compare those rules with the live ones and test them away from the live database, then release batch by batch with your approval; (b) build and check now, decide releases later (nothing goes live meanwhile).
- **D3-Q2. May the "after" pictures of filled screens use obviously invented sample data** ("Sample Customer A", amounts marked SAMPLE), kept with the camera and never in the app or the website? (a) **Recommended: yes**; (b) no: only empty, loading and error states are photographed.
- **D3-Q3. How should the seven screens that the camera cannot draw on its own be photographed?** They are Settings, booking detail, lead documents, campaign routing, procurement sub-dialogs, the lockout screen and sign-in. (a) **Recommended:** in a real browser run by the test tools, with no change to the console; (b) by adding small test-only switches to their code, only inside the batch that changes them anyway.
- **D2-Q3. Add a size limit for the console's own part of the app download** at today's 394,518 bytes, lowered after each trim? (a) **Recommended: yes**, with a written allowance of at most 20 KB more (about 5%) while the shared building blocks are made (batches 0.3 and 0.4), taken back by the end of the last screen batch (aiming to end at or below 394,518 bytes); (b) no limit. Nothing waits for this answer: it is asked now because the limit would start from today's size. Until you answer, each batch measures the console's part and writes its size in the batch notes; once you say yes, each batch must stay within the limit.

### 9.2 Before the safety repairs (each holds only its own items)

- **D3-Q6. Until you answer BF-18, may a money, percent or count box that would save a different number from the one typed stop the save and say how to type it?** Holds 9 repairs. (a) **Recommended: yes**; nothing that saves correctly today changes; (b) no: leave the boxes as they are until BF-18.
- **BF-19. The Margins & currency form**: may it wait for the stored values before Save, and ask before deleting a currency rate? (a) **Recommended: yes**; (b) no. Holds two repairs (G05-P60, G05-P5) and batch 34.
- **BF-116. May the booking service dropdowns start empty** (staff must choose), so the voucher prints only what was chosen? (a) yes; (b) no. No answer is recommended, because each has a cost: today a pre-set choice such as "Economy" can print on a business-class voucher, and with empty boxes staff must choose every one themselves. Holds one repair (G08-P20).
- **BF-142. May supplier counts be protected** from re-syncs and form saves? (a) **Recommended: yes**; (b) no. Holds one repair (G06-P4).
- **BF-01. Correcting a saved quotation gives it a new number.** Should it keep its number? (a) keep the same number; (b) a new number each time, and the screen says so before saving; (c) new number, old one marked replaced. The "for now" answer holds one repair (G03-P1). **Now, only:** until you choose, may the screen say under the Save button "Saving these changes gives this quotation a new number"? (**recommended: yes**).
- **D3-Q5. Editing a paused lead-sheet connection switches it back on.** Holds one repair (G14-P40, in safety batch S5). Repair it as a fault? (a) **Recommended: yes**; (b) no, it is intended.
- **D3-Q7. May the import window**, which only console screens use but whose code sits outside the console's own folder, be changed as part of this work? Holds one repair (G13-P1, in safety batch S3) and the whole of batch 47 (import from a file). (a) **Recommended: yes** (its sample file becomes CSV, the only kind its file picker accepts); (b) no: the sample file stays an Excel file, which the picker does not accept.

### 9.3 Before the design system and batch 1

- **D2-Q1 (= N12). Dark mode**: (a) **Recommended: finish it** with a full dark set (the switch exists today, and the plan keeps what exists); (b) remove the switch.
- **D2-Q2. Where should the ten new colours be written down** so that the automatic check that text stays readable against its background can measure them? (a) **Recommended:** a new section in the protected file that holds your brand colours, changing none of the lines already there; (b) the console's own file, added to that check.
- **D2-Q4. May two automatic checks be widened so they also see the new parts?** Nothing waits for this answer: until you give it, the new parts are checked by eye and in the pictures. The button-row check learns the new button names, and the animation check, which skips the console today, starts covering it. (a) **Recommended: yes**; (b) no: the new parts are checked by eye and in the pictures only.
- **D3-Q4. A button someone may not use: hide it or grey it?** (a) **Recommended:** hide what they can never do in their role; grey, with one line saying why and whom to ask, what they could do with a permission they lack; (b) always hide; (c) always grey with the reason. Which buttons fall where is BF-54. Whatever the answer, these buttons, which automatic tests guard, keep today's form unless you name them in BF-54: "Need booking", "Payment received" and the email quotation stay greyed, not hidden; 'Open voucher' stays visible on the desk; booking changes stay hidden from view-only staff. If you change any of them, its test is updated in the same change.

### 9.4 Before a specific batch (the batch waits)

- **N2 (batch 9). Page addresses**: today the whole console has one web address, so a refresh drops you on the Dashboard and no page can be bookmarked or sent to a colleague. Each section and record gets its own address. Which form? (a) **Recommended:** addresses like `/admin?s=…`, which need no change to the server; (b) addresses like `/admin/<section>`, which need a separate, approved server change.
- **N1 (batches 10 and 14). The sidebar**: (a) **Recommended:** five groups named Sales, Operations, Website, Accounts and Setup, with the words in section 2.2 of the full plan; (b) five groups with your changes to the words; (c) keep today's order and names, only fold the groups.
- **BF-10 (batch 26). Who may approve a supplier quote**, given that approval also writes a bill into the accounts? Today, when someone outside Accounts approves, the bill is refused but the price still reaches the customer's tracker and the customer is still emailed and, as for any approval, sent a WhatsApp unless the email is opened first (read from the code and the rules in the repository; section 4.10). (a) desk staff approve; the bill waits for Accounts to post, and the message says so; (b) only Accounts or the owner; (c) desk staff approve and the bill is posted for them (a server change).
- **BF-17 (batch 27). "Need booking" and "Payment received"**: today both buttons on an approved supplier quote can be pressed in any order and more than once, so a supplier can be told "payment received, issue now" before being asked to hold, or twice, and issue two tickets or two hotel confirmations. Should the order be enforced? (a) enforce the order and once only (screen only); (b) not enforced, but a second press asks "already sent at <time>, send again?"; (c) no change.
- **BF-19 (batch 34)**: as in 9.2.
- **D3-Q7 (batch 47)**: as in 9.2.
- **PQ-4 (batch 56, new).** May the final trim take the console's look out of two files the public website shares with it (its colour theme and the file that sends each web address to its page), so the file every visitor downloads gets a little smaller? (a) **Recommended: yes**, with the checks that every website address still opens the right page run again, and the console's theme test updated, in the same change; (b) no: batch 56 trims only inside the console and the first file stays as it is.

### 9.5 Before a single button or link (the batch ships without it)

- **N3 (batch 20).** When a quotation booking is added to Bookings, may the quotation number be written into the booking's existing quotation-number field, so the two link both ways? (a) **Recommended: yes**; (b) prefill only.
- **N4 (batch 25).** May a supplier request with an issued voucher be added to Bookings, prefilled? (a) **Recommended: yes**, by a button; (b) no.
- **N6 (batch 20).** May staff correct a booking's customer details and reassign it? (a) yes; (b) owner and managers only; (c) no.
- **N7 (batch 20).** May a service added by mistake be removed when no voucher was issued for it? (a) yes; (b) only marked Cancelled, with clearer words.
- **N8 (batch 35).** May accounts, customers and suppliers be archived (hidden from pickers, history kept)? (a) yes; (b) no.
- **N9 (batch 38).** May "Finish matching" a bank statement save a record (date, closing balance, ticked entries)? (a) yes: this needs a new stored record and a database-rule change, a separate approved change outside this redesign; batch 38 ships with (b) until it lands; (b) no: matching stays tick by tick.
- **N10 (batch 31).** Hotels in Supplier requests: (a) delete, confirmed; (b) hide only, with search.
- **N11 (batches 16, 17).** May invoices and receipts be sent to the customer on WhatsApp or email from the console? (a) yes, with the amount; (b) yes, without; (c) no.
- **N5** is withdrawn (section 3.8) unless batch 1's phone pictures show the row icons do not fit.
- **PQ-1 (batch 49, new).** Two campaign-editor faults whose repair changes what is saved: "Back to the default" does not really reset the questions (FE-3), and a Save made after a colleague paused or published puts the old status back (FE-13). Repair both as faults? (a) yes; (b) only warn on screen, as the plan does until you answer.
- **PQ-2 (batch 2, new).** "Raise invoice" from a quotation booking opens the invoice form with the customer and the quotation number. Which money goes on the invoice? (a) the quotation's net total as one line; (b) one line per block with each block's total, and the whole-quotation discount (including "Round To Total", which the plan keeps) as its own line; (c) no amounts: staff type the lines, as today. Either way, say whether the invoice form's own discount and "Tax / fees" boxes start empty, so nothing is counted twice. Until you answer, the form opens with no amounts.
- **PQ-3 (batches S3 and 36, new).** When the "Cash" account is switched off or no longer marked as a cash or bank account, may a receipt, payment or expense still post to Cash? Today it does, while the box shows a different account. (a) keep posting to Cash, and the box says so (what the plan does until you answer); (b) the entry must choose an account that is switched on, and Save waits until one is chosen. Only choice (b) changes where money is posted, so only that change waits for your answer; until then, entries keep posting to Cash as today, and the box says so.

### 9.6 Questions that shape a batch later

Answer any time; each batch shows today's behaviour in honest words until then. The full entries with every option are in [BF](audit/BF-business-flags.md) and listed shortest-first in [AUDIT §2](AUDIT.md#2-what-you-need-to-decide-before-redesign-work-starts). The ones that matter most to the new screens:

| Question | Plain question | Options | Shapes |
|---|---|---|---|
| **BF-18** | When staff type an amount with paisa or commas, what should happen? | (a) accept commas, round paisa, refuse words, same rule everywhere; (b) refuse anything not a plain whole number; (c) no change | every money box after interim mode |
| **BF-123** | Should prices and words changed in the console appear on mavensflytravel.com? | (a) yes, add a Publish step (server work, separate approval); (b) no, label the catalogue screens "internal only"; (c) retire them | batches 42 to 46; also the notes in batches 24 (website enquiries are not on the desk, now asked as BF-160) and 51 (three settings) |
| **BF-54** | Should the console hide or grey any action the person's rights will be refused for? | (a) yes, all; (b) yes, except ones you name; (c) no change | every screen batch, with D3-Q4 |
| **BF-22** | A "Not yet in the books" list and "Post to ledger" for Accounts, running the existing posting? Today a sales agent's invoice is never posted, and their "Mark paid › receipt" always fails, by the rules in the repository (FA F31) | (a) yes; (b) no | batches 13, 16, 17, 36 |
| **BF-24** | "Record payment" (amount, method, account) on an invoice, using the existing receipt posting? | (a) yes; (b) no | batches 16, 17 |
| **BF-31** | Should a booking remember the invoice raised from it? | (a) yes (a stored field); (b) no, and the tile says "No invoice yet" | batch 20 (blocker G08-P2) |
| **BF-84** | Should staff move a booking through its stages? | (a) yes; (b) only "Completed" by hand; (c) no | batch 20 (blocker G08-P1) |
| **BF-82** | Should "Paid Closed" create a booking, and should backwards moves stop? | (a) both (server change for the first); (b) only stop backwards moves; (c) only explain which statuses create a booking; (d) no change | batch 7 |
| **BF-89** | Keep the quotation tile counts, and make a tap show the same rows the tile counts? | (a) yes; (b) keep exactly as today | batch 1 |
| **BF-57** | Should ordinary staff see only their own department's money figures? | (a) own department, performance for managers and owner; (b) department totals yes, colleagues' performance no; (c) no change | batch 13 |
| **BF-35** | Should an entry need a second person's approval even when its author can approve? | (a) yes, nobody approves their own entry; (b) keep self-approval, but record who posted every journal | batch 36 |
| **BF-45** | Should statements open showing all departments? (Supplier statements open on 'Visas only' too) | (a) yes, 'Visas only' still one tap away; (b) keep 'Visas only' as the default | batches 35, 37 |
| **BF-51** | How should a new staff member confirm their email before first use? | (a) a confirmation link and a 'Confirm your email' step; (b) 'Forgot password?', with the console explaining it; (c) Google sign-in (outside the UI layer) | batches S5, 8 (blocker G01-P1: Sign out ships now) |
| **BF-52** | When the email already has a login, should 'User created' say so and offer a reset link instead of showing a new password? | (a) yes; (b) no change | batches S5, 50 |
| **BF-53** | Should the department-only sections stay department-only? | (a) yes, and the permission editor shows which sections a tick cannot open; (b) no, move them to permission ticks (database rule change, outside the UI layer) | batches 10, 50 (gates unchanged either way) |
| **BF-55** | For the permission screens, which do you want? | (a) show only the ticks that really work, the rest 'not enforced yet'; (b) make every tick work (server checks a separate job); (c) leave as is | batches 41, 50 |
| **BF-08** | Pressing "Issue voucher" again for the same quotation booking: | (a) return the voucher already issued; (b) a new number, but ask "Issue a replacement voucher?" | batch 2 |
| **BF-100** | Is a printable quotation voucher needed before the redesign ships? | (a) yes (server work, separate approval); (b) later | batch 2 |
| **BF-91** | Should a live campaign get "Publish changes" without pausing? | (a) yes; (b) no, pause first | batch 49 |
| **BF-151** | Should every campaign field wait for Publish, or only some? | (a) every field waits, with "Publish changes" on live campaigns (data-shape change, separate approval); (b) only the fields you name wait, the editor marks the others "goes live at Save"; (c) no change, but the Save message says which fields are already live | batch 49 (blocker FE-1) |
| **BF-152** | Should Pause always take the page off, and may an unpublished draft be seen by its link? | (a) Pause, Archive and draft always hide the page; (b) Pause and Archive always hide it, a draft opens by link marked DRAFT; (c) today's rule, with the card saying "Still visible: booking opens <date>" | batch 48 (blocker FE-2; the fix itself is outside the console) |
| BF-145 | Should "Office address" drive the footer, or be removed? | (a) drive it (needs BF-123); (b) remove the box; (c) keep it, labelled "not shown on the website" | batch 46 |
| BF-146 | Is a visa tier with no price ("TBC") allowed? | (a) yes, shown as "Price on request" and left out of the "from" price; (b) no, Save refuses it and says why | batch 45 |
| BF-147 | Should the homepage "from" price ignore prices of PKR 0? | (a) yes, and the "Save at PKR 0" message says so; (b) no, but the message warns the homepage will say "from PKR 0" | batch 42 |
| BF-148 | Should "Hide" on a visa or news post also close its page, and should a renamed post keep its old address? | (a) to (d): close the page or label the switch "Hide from lists only", each with or without keeping old addresses | batches 45, 46 |
| BF-149 | Should the first real review or FAQ replace all the samples at once? | (a) yes, as today, and the console says which set is showing; (b) samples stay until switched off by hand | batch 46 |
| BF-150 | May a group fare or imported package be published at PKR 0 or below? | (a) PKR 0 only after the "Save with no price?" question, below zero refused; (b) never; (c) no change | batches 42 to 44, 47 |
| BF-153 | What is a campaign's name in reports? | (a) the internal name, grouped by its address; (b) the page headline, as today; (c) the address | batches 14, 18, 48 |
| BF-154 | Which "leads" and "conversion" figures should the business use? | (a) both, labelled; (b) the CRM figures only; (c) the page counters only | batches 18, 48 |
| BF-155 | Should air-ticket campaigns be able to change their form questions? | (a) yes (separate approval); (b) the editor says the air-ticket form is fixed | batch 49 |
| BF-156 | With "Notify the team" off, should anyone be told of a campaign lead? | (a) yes, the department always (server change, separate approval); (b) no, and the switch says so | batch 49 |
| BF-157 | Should a new campaign start blank, or from a chosen campaign? | (a) a chosen campaign or blank; (b) always blank; (c) no change | batch 49 |
| BF-158 | Should a campaign enquiry held on the desk still be announced at once? | (a) yes (server change, separate approval); (b) no, as today | outside the console; batch 49 says so |
| BF-159 | Should Duplicate copy the original's questions? | (a) yes, and warn when routing cannot be read; (b) start from the standard questions, and say so | batch 48 |
| BF-160 | Should enquiries and bookings from the forms on mavensflytravel.com appear on the Procurement Desk? | (a) yes, they become desk requests (server change, separate approval); (b) no, they are worked from Leads & CRM only, and the server stops sending them to suppliers (server change, separate approval); (c) no change for now, and the desk says they are not listed there | outside the console; batch 24 says where they are |

Every other BF question waits in the batch it shapes, which ships today's behaviour in honest words until you answer (full entries in [BF](audit/BF-business-flags.md); BF-145 to BF-159 are also placed in section 4.9, and BF-160 in section 4.10): BF-68 (batches S1, 5); BF-32 (batches S2, 20); BF-33 (batches S2, 22); BF-37 (batches S2, 21, 40); BF-75 (batches S2, 48); BF-86 (batches S2, 15, 22); BF-118 (batches S2, 14, 15); BF-23 (batches S3, 36, 40); BF-44 (batches S3, 41); BF-64 (batches S3, 42); BF-90 (batches S3, 43); BF-12 (batches S4, 26); BF-20 (batches S4, 0.4, 34); BF-77 (batches S4, 33, 52); BF-83 (batches S4, 25, 27); BF-133 (batches S4, 30); BF-128 (batches S5, 34, 54); BF-104 (batch 0.4); BF-136 (batches 0.4, 29); BF-49, BF-50, BF-80 (batch 1); BF-58 (batches 1, 11); BF-87 (batch 2); BF-103 (batches 3, 44); BF-69 (batch 5); BF-99 (batches 5, 7); BF-03, BF-04, BF-05, BF-06 (batch 6); BF-02, BF-07, BF-81, BF-95, BF-96, BF-98 (batch 7); BF-63 (batches 8, 50); BF-108 (batches 8, 9); BF-79 (batches 11, 19, 23, 24); BF-60, BF-109, BF-125 (batches 12, 51); BF-107 (batches 12, 32, 55); BF-34 (batches 13, 39); BF-61, BF-106, BF-110, BF-111 (batch 13); BF-74 (batches 13, 42); BF-105 (batch 14); BF-101, BF-102 (batch 15); BF-25, BF-26, BF-27, BF-78 (batch 16); BF-43 (batches 17, 41); BF-112 (batches 18, 48); BF-115 (batches 19, 22); BF-30, BF-70, BF-85 (batch 20); BF-29 (batches 21, 23, 39, 40); BF-117 (batch 21); BF-113, BF-114 (batch 23); BF-88 (batches 24, 25); BF-143 (batches 24, 33); BF-11, BF-13, BF-15, BF-97, BF-130, BF-131, BF-132 (batch 26); BF-16 (batch 27); BF-94 (batches 28, 32, 55); BF-129 (batch 28); BF-134 (batches 28, 30); BF-137 (batch 29); BF-65 (batches 30, 54); BF-66, BF-72, BF-135 (batch 30); BF-122 (batch 31); BF-21 (batches 33, 34); BF-93, BF-139 (batch 33); BF-138 (batches 33, 52); BF-140 (batches 33, 53); BF-36 (batches 35, 41); BF-38, BF-40 (batch 36); BF-39 (batches 36, 37); BF-41 (batches 38, 39); BF-42 (batch 38); BF-144 (batch 39); BF-28, BF-46 (batch 40); BF-56 (batches 41, 50); BF-47, BF-71 (batch 42); BF-59 (batch 43); BF-121 (batches 43, 47); BF-73 (batch 45); BF-126 (batches 46, 52); BF-119, BF-120 (batch 49); BF-62, BF-67 (batch 50); BF-48, BF-76, BF-124, BF-141 (batch 51); BF-92 (batch 53); BF-127 (batch 54). Two are touched by no screen batch: **BF-09** (numbers made in the browser can clash; a check would be data-layer work, formats unchanged) and **BF-14** (which department an unrecognised supplier bill is booked to; it sits inside the approve chain the screens call unchanged).

---

## 10. How this plan was checked

**In plain words.** After the plan was written, two independent reviewers ("skeptics") read it against the audit and the code and raised 30 objections. Each one was checked again here, against the cited file and line, before anything changed. 29 held as written and were applied; one was applied in part, because its deadline would have stopped work on an expected outcome (the size allowance, below). None was rejected outright. The checks found four kinds of fault, and each is now closed:
- **Business rules the plan had decided by itself.** The Saudi seed (now held for BF-75), the money that goes on an invoice raised from a quotation booking (now **PQ-2**), and where a receipt posts when the Cash account is switched off (now **PQ-3**). The screens show today's behaviour honestly until you answer.
- **Keep items the plan would have changed without saying so.** Buttons that tests pin as greyed or visible (KP-067, KP-062, KP-038), labels pinned in capitals, the Rates tab, the error text and job id staff read today (KP-060, KP-100). Each now keeps today's form, or is named in section 7.2 as a deliberate exception with its test re-pointed in the same commit.
- **Checks that were weaker than they claimed.** All 76 rule rigs (not 16) run on every batch; reduced motion gets its own test and picture because `check_motion` does not look at the console; a contrast gap on the selected row is closed; a deleted part (AppMeter) that a test still uses is kept until that test moves.
- **Gaps in what you were told.** Every BF question now appears in section 9 with its batch (159 at that check; 160 since BF-160 was added, see the register update below); batches merge into a separate branch, not `main`, so nothing can publish the database rules by accident; the work outside the console folder is listed in section 7.1, with a new question (**PQ-4**) for the one change to shared files.

**Nothing was built, run or compiled to write this plan.** It is a plan: nothing under `lib/`, `test/`, `tool/`, `server/` or any configuration was edited. "Checked" here means read against the code and recomputed, not executed. Every batch is still done only when the standard nine checks (section 6.1) pass on the built code.

**What was recomputed or re-read for this check** (technical):
- Contrast: the WCAG formula `check_contrast` uses (`tool/build/check_contrast.mjs:25`) gives #6991B8 on #E8F2FC = 2.92, on white 3.31, on #F2F6FC 3.05; #3F5875 on #E8F2FC = 6.47.
- Rule rigs: `ls tool/rules/*.test.mjs` = 76; 16 of them name `features/admin`; `.github/workflows/deploy.yml` runs every rig under the Firestore emulator and triggers only on pushes to `main` and `master`.
- `check_motion.mjs:27` skips `lib/features/admin`; `analysis_options.yaml` excludes only build, android, ios, web and windows, so `test/golden_console_test.dart:124` (`AppMeter(b.done)`) is analysed; MoneyText, ResponsivePage and the five `Admin*` token classes have no user outside their own files.
- `firestore.rules` has no collection for a statement or reconciliation record (N9).
- The invoice form (`admin_invoices.dart:849-907`) already takes a prefilled name, phone, department and first item, and has its own Discount %, Discount PKR, Margin / charges and Tax / fees boxes (PQ-2). The cash box (`admin_finance.dart:1110-1123`, `1424-1427`) shows the first enabled cash account while `_cashAccountId` stays `cash` (PQ-3).
- `lib/core/routing/app_router.dart:96` uses `AppTheme.console`, read also by `test/console_theme_test.dart:38` (PQ-4).
- The capitalised strings are pinned where KP says (`vendorhealth.test.mjs:100` and `:203`, `sharing.test.mjs:114`, `migratetab.test.mjs:246`, `request_state_test.dart:46`).
- A script compared every BF id in section 9 with the 159 then in the register: all 159 appeared (after BF-160 was added, the same check finds all 160), each with its batch read from section 6.3 (the skeptic's list missed BF-02 and BF-144, which the old wording "BF-02 to BF-159" had hidden from the count; both are added). The same script confirms all 65 batches in section 6.3 now state their checks and none has an empty test list.
- `plan/D3-screens.json` still parses, with 369 screens and 65 batches; its standard checks, the four screen records concerned (G04-S16, G06-S4, G10-S8, G12-S20) and the batch records concerned (0.1, S2, S3, S4, S5, 2, 3, 20, 30, 35, 36, 49, 56) carry the same corrections.

**Where the drafts now differ from this plan.** This plan wins. D1 §2.7 and the sales flow (invoice "one line per quotation block"), D2 §2.2 (sentence case), §5.8 (the size end state), and `plan/D3-screens-and-batches.md` (the AppMeter deletion, "the tool/rules rigs", the G06-S4 and G04-S16 rows) still carry the text the corrections replaced; they were not edited, since they are the drafts this plan merged.

The full list, each objection with its evidence, the verdict and what changed, is [plan/PLAN-corrections.md](plan/PLAN-corrections.md).

**After FA, FB and FC were verified (3 December).** The three earliest flow studies were then read again against the code by second reviewers, as FD and FE had been (AUDIT §11): FA, 256 of about 265 references confirmed, 9 errors corrected (in 17 places) and 22 findings added; FB, 147 of 163 cited statements confirmed, 12 errors corrected (in 16 places) and 16 added; FC, 279 of 289 cited lines confirmed, 10 errors corrected (in 20 places), and 4 major problems, 10 minor ones, 2 screen facts, 3 silent actions, the answer to its Settings question and a cross-reference section added. This plan was read against every correction and every added major or blocking break. 11 statements that rested on a corrected claim were rewritten: the voucher PDF (sections 2.7 and 5.1 step 10), which statuses create a booking (5.1 step 8 and its order line), the validity date (5.1 step 7), the send preview (5.2 step 3), what the server sends after an approval (5.2 step 5 and its order line), what "Confirmed" tells the supplier (5.2 step 7), the cross-route check (5.3) and the journal page kept "as today" (4.6). 24 breaks are placed in the new section 4.10: 21 in a screen batch, 2 whose fix is on the server, with a screen note meanwhile (website enquiries never reach the desk; "Need booking" with no supplier recorded), and 1 by wording only. 17 batches carry a bullet marked "Added after FA, FB and FC were verified"; the two safety rows for G03-P1 and G06-P1/G06-P2 are reworded and keep their owner status; risk 17 is new; in section 9 the BF-10 question gains one sentence of context and the BF-22, BF-45 and BF-123 rows are updated. No batch was renumbered, no screen problem moved between batches, and the counts in section 1 (855 problems, 48 blockers, 46 in the safety batches) are unchanged. No owner question was added in that pass: one about website enquiries on the desk was drafted in the audit step, and BF-123 stood in for it until it was added as BF-160; BF-41's wording has since been corrected in the register too (see the next paragraph). Findings that depend on the database rules quote the rules in the repository, which may differ from the live ones. These changes are in this file and in the owner summary (its website section) only: `plan/D3-screens.json`, the drafts and `plan/PLAN-corrections.md` were not edited, and this plan wins where they differ. A skeptic then re-checked 82 statements of this pass against the code and the earlier copies; all 15 of its corrections held and were applied (2 in AUDIT.md, 12 here, 1 in the owner summary), and the section 4.10 row for FB step 1b and the 5.2 "Before" line were brought into line with them: website enquiries are now described as those from the website's own forms, since campaign-page requests do reach the desk; "Confirmed" no longer claims anything about the suppliers' sheet script, which was not read; and screens S4 and 26 word what the server sends next as its usual behaviour, not as a result.

**Register update (3 December).** The desk question from FB step 1b was then added to the register as BF-160 (so there are 160 owner questions, 154 of which can wait) and placed in section 4.10, batch 24 and the section 9.6 table, and BF-41 was corrected to say, as FC A10 found, that the Bank Book picks accounts by name or group and so also lists Cash in Hand; a script confirms all 160 now appear in section 9, no batch was renumbered and no other owner question changed.
