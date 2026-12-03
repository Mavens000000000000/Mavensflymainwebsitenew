# D3. Screen-by-screen plan and delivery batches (draft)

Phase 0d plan document, written 3 December 2026. **Nothing in the console has been changed**, and nothing under `lib/`, `test/`, `tool/`, `server/` or any configuration was edited to write it. It builds on [D1](D1-navigation-and-flows.md) (navigation, page anatomy, the four flows) and [D2](D2-design-system-v2.md) (tokens and the 22 shared parts), and takes every fact from the audit: [AUDIT.md](../AUDIT.md), [INDEX.json](../audit/INDEX.json), [PROBLEMS.md](../audit/PROBLEMS.md), [INVENTORY.md](../audit/INVENTORY.md), [BF](../audit/BF-business-flags.md), [KP](../audit/KP-keep-list.md), [GR](../audit/GR-guardrails-tests-screenshots.md), [BL](../audit/BL-baseline.md), [RS](../audit/RS-best-in-class-patterns.md), [DS1](../audit/DS1-design-system-tokens-components.md), [DS2](../audit/DS2-design-system-usage-drift.md), and the flow studies [FA](../audit/FA-flow-sales.md), [FB](../audit/FB-flow-procurement.md), [FC](../audit/FC-flow-accounts-admin.md), [FD](../audit/FD-flow-catalogue-content.md) and [FE](../audit/FE-flow-campaign-pages.md).

Screen ids (G04-S1), problem ids (G04-P1), owner questions (BF-01) and keep items (KP-001) are the audit's own. Questions raised by D1 are N1 to N12, by D2 D2-Q1 to D2-Q4; the seven raised here are D3-Q1 to D3-Q7 (section 4). The same content as data, one row per screen and per batch, is in [D3-screens.json](D3-screens.json); both files are generated from one table, so they cannot disagree.

**Contents.** 0 The plan on one page · 1 Screen by screen (the 25 patterns, every screen by sidebar section, then how the keep list is kept) · 2 Delivery batches · 3 Safety repairs · 4 What the owner must decide, and when · 5 Where D1 and D2 disagreed, and how this plan settles it · 6 What each design skill changed

---

## 0. The plan on one page

**What gets redesigned.** All 369 screens, dialogs, panels and sheets the audit found. Each one becomes one of **25 patterns** (a list page, a record page, a form sheet, a confirmation, and so on), built from D2's shared parts. A pattern is designed once, so the same job looks and answers the same way everywhere: once a person has learned one list, they have learned them all.

**In what order.**
1. **Batch 0.1: the camera.** A rig photographs every console screen at computer width (1440 px) and phone width (390 px), in light and dark, before anything changes. Today no phone-width picture of the console exists. Nothing you can see changes.
2. **Safety repairs S1 to S5.** Faults that lose money or work today and need no redesign: numbers typed with a comma and saved as 0, saves that fail without a word, lists whose lower rows cannot be reached, forms that throw away typing without asking. They come before the new look because they cost money every day. Each one that touches an owner question waits for that answer; the rest go ahead.
3. **Batches 0.2 to 0.4: the design system.** Colours, type and the theme; the shared parts upgraded in place; the new parts. After 0.2 every plain button and box in the console already looks new.
4. **Batches 1 to 55: one screen or one flow each,** in order of daily use: Quotations (list, bookings and vouchers, rates, the new-quotation popup, the builder in three steps), then the console frame and sidebar, Home, the rest of Sales, Bookings, Supplier requests, Accounts, the Website group and Setup.
5. **Batch 56: trim.** Delete the old pieces and lower the size limits to the new measurements.

**Every batch** is built, checked by the analyzer, the tests, all the build checks, the release build and the size limit, photographed before and after at 1440 and 390 px, described in one plain sentence, and can be undone with one revert. Nothing is called done before all of that is green. Nothing goes live without your approval.

**What does not change.** Quotation, booking, invoice and voucher numbers; prices and how they are worked out; voucher money rules; error codes; every request the console sends to the server; the PDF designs and themes; the Urdu or English question before printing; the brand colours and the two fonts; who may open which section. Autosave with restore, the guided new-quotation popup, the validity indicator, the counts above the quotation list, the per-row Open / Edit, Download, Print, WhatsApp and Duplicate, and the voucher picker are all kept and restyled.

**What you need to decide first** (section 4): how finished batches reach the live console, given that the deploy pipeline would also publish two months of database rules (D3-Q1); whether invented sample data may appear in the "after" pictures (D3-Q2); a yes to the money box's "stop and explain" mode until you answer BF-18 (D3-Q6); dark mode (D2-Q1); where the new colours are declared (D2-Q2); and whether a button a person may not use is hidden or greyed with a reason (D3-Q4). Everything else can wait for the batch that needs it.

---

## 1. Screen by screen

**In plain words.** This section lists every screen once, grouped the way D1 proposes the sidebar (Sales, Operations, Website, Accounts, Setup, plus the frame, Home and the shared parts), with the section's name today in brackets. For each screen: what it becomes, its one main button, how it loads, empties, fails and answers, how it behaves on a phone, which audit problems it settles, which keep-list items it must preserve, and in which batch it is done.

**Rules every row follows** (from D1 §2.1 and D2 §3.0, not repeated per row): one main button per view, top right on a computer and at the bottom of the screen on a phone; every number, status and button explains itself in business words; anything that cannot be undone asks first and names the record; every action answers with progress, then a result or a reason; loading is a skeleton, never a blank or a confident 0; a list emptied by filters says so; nothing scrolls sideways on a phone except inside a table the person widened; the words the tests pin are kept word for word.

### 1.0 The 25 patterns, said once

Every screen below is one of these. A screen that shares a pattern takes its loading, empty, error and success states and its phone layout from this table unless its own row says otherwise.

| Code | Pattern | What it is, in plain words | Default states | Phone | Built from | Screens |
|---|---|---|---|---|---|---|
| P1 | Front door page | One calm page for everything that happens before the console opens: one launch screen for every wait, one sentence for every failure with the technical text behind "Details", and Sign out on every one of them. | Loading: one launch screen (logo, thin progress line, one sentence). Empty: n/a. Error: one plain sentence, technical text under "Details", Try again and Sign out. Done: goes straight on to the next step. | single column, logo above, buttons full width | D1 §4.4 step 1; D2 3.19, 3.20 | 11 |
| P2 | Console frame | The rail, the top bar, the drawer and the account menu. They say where you are, hold Find, alerts and your account, and give every page an address that survives a refresh. | Loading: frame appears at once; only the page area waits. Empty: n/a. Error: front-door error inside the frame with Try again. Done: address updates; browser Back works. | menu icon, page title, Find icon, bell; rail as a drawer | D1 §2.2-2.4, §2.7, §2.9, §3.1 | 7 |
| P3 | List page | Page header with its one main button, the KPI strip where one exists today, one search box with filter chips, then the shared table. A row click peeks; "Open" goes through. On a phone the table becomes cards and the main button sits at the bottom of the screen. | Loading: table skeleton under a visible header and filters. Empty: first use: "No … yet" with the main button; filtered: "No … match these filters" with Clear filters. Error: "Couldn't load …" with Try again and Details; a refusal names the door, not an outage. Done: row actions answer with a toast; filters, scroll and page are kept. | cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | D1 §2.5; D2 3.7, 3.8, 3.11, 3.12, 3.14, 3.19, 3.20, 3.21 | 39 |
| P4 | Record page | One page per record: its number as a reference chip, its status as a word, one main button that changes with the stage, a Related strip linking its quotation, booking, voucher and invoice, and "More" for the rest with destructive items last and in red. | Loading: detail skeleton (header plus two sections). Empty: a record that is gone says so, with Back. Error: "Couldn't load" with Try again; no-access page for a record the person may not see. Done: the main button shows progress; a toast names the reference; the Related strip updates. | one column of folding sections, activity near the top; sticky main button; More as a bottom sheet | D1 §2.5 (record), §2.8 (Related strip); D2 3.9, 3.22 | 7 |
| P5 | Section card | A titled card inside a record, a peek or Home: facts in two columns on a computer, stacked on a phone, at most two quiet actions in its header. | Loading: skeleton inside the card. Empty: one line saying what is missing and the action that adds it. Error: the card alone says "Couldn't load" with Try again; other cards keep working. Done: "Saved" beside the field, or a toast. | label above value; card actions under its More | D2 3.9 (card and detail list) | 43 |
| P6 | Form sheet | Creating or editing opens a panel from the right on a computer and the whole screen on a phone: the fields, then a sticky footer with Cancel and the one save button. Mistakes are explained under the box; the result is shown inside the sheet, never behind it; leaving with changes asks first. | Loading: fields locked under a skeleton until stored values arrive; save button reads "Loading…". Empty: n/a. Error: message under each wrong box plus a banner counting what needs fixing; a failed save keeps everything typed and says why. Done: toast naming the record (the sheet closes), or a success banner when the result must be read. | full screen, Close on the left, sticky save bar, 44 px boxes | D1 §2.5 (forms), §2.9; D2 3.3-3.6, 3.15 | 37 |
| P7 | Small dialog | A question or up to three fields in a small box. The button names the action; a failure stays inside the box. | Loading: the button shows progress. Empty: n/a. Error: a banner inside the dialog; nothing closes. Done: closes, then a toast. | small centred box; buttons stack when they do not fit | D2 3.15 (small dialog) | 28 |
| P8 | Confirm before damage or before a number is issued | Before anything that cannot be undone: the record named in the title, what will happen and what will not, the safe button focused, and the red button named for the action ("Cancel booking", never "OK"). Before an action that issues a number (a voucher, a booking number) the same box with a navy button naming what will be created. Things that can be undone get "Undo" instead of a question. | Loading: the action button shows progress; the safe button keeps focus. Empty: n/a. Error: the reason inside the dialog, and whether anything changed. Done: a toast naming what happened. | small centred box; buttons stack | D2 3.16 | 38 |
| P9 | Menu | "More" and row menus: one action per line, the dangerous ones last and in red, each answering with a toast. | Loading: n/a. Empty: n/a. Error: an item that cannot be used is greyed with the reason. Done: each item answers with a toast or result. | bottom sheet, 48 px rows, destructive last | D2 3.2 (More actions), D1 §3.3 | 10 |
| P10 | KPI strip | The row of figures above a list, as one strip of segments. Each segment is a saved view: tap it and the list shows exactly what it counted. A figure still loading is a grey bar, never a confident 0. | Loading: grey bar per segment. Empty: 0 only once loaded. Error: "—" with "Couldn't load" and Try again. Done: the tapped segment stays highlighted and filters the list. | 2-column grid | D2 3.11 | 7 |
| P11 | Inline banner or result | A message that stays at the top of what it is about until the situation changes: a draft to restore, a save result, a job still running, sample data on screen, a lost connection. | Loading: n/a; a job still running shows a progress bar and elapsed seconds. Empty: n/a. Error: problem tone with the action that fixes it. Done: success tone, or the banner leaves. | one short line plus "Details" | D2 3.18 | 16 |
| P12 | Settings page | Settings in named sections, each at its own address. Nothing can be saved until the stored values have loaded, so a blank form can never overwrite real settings. One sticky bar says "N unsaved changes" with the save button. | Loading: each section as a skeleton; save disabled with "Loading…". Empty: "Not set" where a value is missing. Error: "Couldn't load" with Try again, never an editable blank form. Done: sticky bar › Save › toast "Saved". | sections as a list, each opening full screen; sticky save bar | D1 §2.5 (Settings sub-pages), §4.4 step 7; D2 3.15, 3.18 | 24 |
| P13 | Report view | A report opens as a page with its dates on top, a "Refresh", the table, and one export. Every figure says where it comes from. | Loading: table skeleton with the dates visible. Empty: "No entries in this period" with change dates. Error: "Couldn't load" with Try again; never shown as empty books. Done: Export and PDF buttons show progress, then a toast. | dates on top; rows as cards or a framed table with the first column frozen; export under More | D1 §4.3 (close the month); D2 3.5 (date range), 3.7 | 12 |
| P14 | Guided sequence | Work that has an order (connect a sheet, add a staff member, import a file, a dry run before a re-post) as numbered steps, each showing its own result before the next. | Loading: per step. Empty: n/a. Error: the step shows its own failure and the retry. Done: a result page that says exactly what was created or changed. | one step per screen, Back and Next at the bottom | D1 §4.4 steps 5 and 10; D2 3.15 | 10 |
| P15 | Quotation builder | The builder keeps its own full page, its step rail (the validity indicator) and its autosave. New: one result panel at the top on every step, a leave check on every way out, and an address. | Loading: a saved quotation loads under a skeleton; Save is locked until it has loaded. Empty: n/a. Error: leave check: "Leave without saving?" (Keep editing / Leave without saving). Done: result panel at the top: number as issued, PDF state, next step. | step rail becomes a step list; sticky Next / Save bar | D1 §4.1 steps 3-5; D2 3.23; KP-001, KP-003 | 4 |
| P16 | Builder step | One step of the builder: line cards with labelled boxes, money and count boxes that read back what they will save, and the rate picker. | Loading: each rate list loads on its own; a failed list leaves the others working (KP-012). Empty: "Add a hotel" style prompt for the first line. Error: message under the wrong box; the step rail shows the reason. Done: the step shows as done in the rail. | one column; line cards stack; 44 px count buttons | D2 3.3-3.6, 3.9, 3.23 | 10 |
| P17 | Picker | Date pickers are the Material calendar the console already uses, themed by v2, opened from a date box you can also type into. File pickers are the browser's own window: it cannot be restyled, so the button that opens it says which files it accepts. | Loading: n/a. Empty: a date never set shows "Not set". Error: "Enter a date like 21/08/2026". Done: the date shows as "21 Aug 2026". | full-screen calendar | D2 3.5 (date field); browser file dialog | 12 |
| P18 | Document viewer | Any stored file can be seen, opened in a new tab and downloaded, PDFs included. | Loading: skeleton page. Empty: n/a. Error: "Couldn't open this file" with Download. Done: n/a. | full screen with Download and Open in new tab | D1 §4.6 (G09-P1, G12-P41, G05-P43) | 5 |
| P19 | Calendar | Bookings as a calendar, switched from the list by a List / Calendar control. Chip colours are the status tones and match their legend. | Loading: skeleton grid. Empty: "No bookings in this period". Error: "Couldn't load" with Try again. Done: n/a. | day list by default; month grid from 600 px | D2 3.13 (segmented List / Calendar) | 5 |
| P20 | Activity timeline | A record's history: date with year, what happened, who did it; "Showing the latest 40 · Show earlier" when cut. | Loading: skeleton rows. Empty: "No activity yet". Error: "Couldn't load" with Try again. Done: n/a. | same list, full width | D2 3.9 | 4 |
| P21 | Design-system part | Not a screen of its own: it becomes, or is drawn by, one of the shared parts of the design system, and inherits that part's states. | Loading: the part's own. Empty: the part's own. Error: the part's own. Done: the part's own. | the part's own phone layout | D2 §3 (the 22 parts) | 23 |
| P22 | Sub-pages | One row of tabs in sentence case under the page header, each tab with its own address; never tabs inside tabs. | Loading: the tab row stays; its content shows a skeleton. Empty: per tab. Error: per tab. Done: n/a. | tab row scrolls sideways with a fade at the edge | D1 §2.5 (sub-pages); D2 3.13 | 9 |
| P23 | Status words | A status is one word in a soft pill with a dot, from a fixed table of six meanings. The stored or sent value never changes; only how it is shown. | Loading: n/a. Empty: n/a. Error: n/a. Done: n/a. | same pill | D2 3.10 | 2 |
| P24 | Empty or no-access state | An empty area says why it is empty and what to do next; a "no access" area says what is needed in business words, never a permission key. | Loading: n/a. Empty: as written. Error: n/a. Done: n/a. | same, centred | D2 3.19 | 5 |
| P25 | Home | Home opens with "Needs you today", built for the person's role from figures the console already reads. Every tile and row opens the matching list at its address. Each block loads, empties and fails on its own. | Loading: a skeleton per block. Empty: "Nothing needs you here today". Error: the failed block alone, with Try again. Done: n/a. | blocks stacked; tiles as a 2-column grid | D1 §2.3 | 1 |

**How to read the screen tables.** *Becomes*: the pattern code. *Main button*: the one primary action (labels the tests pin are kept word for word and marked "label kept"). *States*: only what differs from the pattern's defaults (L loading, E empty, X error, OK success feedback); "pattern" means the defaults apply. *Phone*: today's audit verdict at about 390 px, then the phone layout. *Resolves*: every problem id the audit filed against that screen (the batch resolves it; where an owner answer is needed it is in *Waits for*). *Keeps*: keep-list items it touches; how each is kept is in the KP column of its batch (section 2) and in D2 §3.23. *Batch*: the redesign batch; *S1* to *S5* in brackets is the earlier safety repair that touches it.

### 1.1 Console frame

Everything around the pages: the screens before the console opens, the rail, the top bar, the alerts and the account menu. One launch screen replaces four different waits; every page gets an address; the top bar gives the page name its full width on a phone. The navigation changes follow D1 exactly; labels are proposals for the owner (N1).

#### Console frame (sign-in, rail, top bar, alerts) · 24 screens

Front door (G01-S1 to S11) becomes one family of pages (P1). The frame (G01-S12 to S18) follows D1 §2.2 to §2.4: addresses on /admin with no server change, the console's own Back and Forward arrows removed in favour of the browser's, Find in the top bar, personal items in the account menu. The navy "Quotation" shortcut (G03-S2) is kept; D1 did not place it, so this plan puts it beside Find.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G01-S1 | Opening the MavensFly console… | P1 | none (waits, then opens the console) | L: one launch screen: logo, a thin progress line, 'Opening the console…' (the same screen for every wait before the console, G01-P23) | Today: ok. Phone: single column, logo above, buttons full width | none | none | KP-164 | 8 |
| G01-S2 | The console failed to load | P1 | Try again | X: one plain sentence ('Could not open the console. Check your internet and try again.'), the technical text under 'Details', plus Sign out | Today: ok. Phone: single column, logo above, buttons full width | none | none | KP-164 | 8 |
| G01-S3 | The console failed to render | P1 | Try again | X: same front-door page as G01-S2; the raw error moves under 'Details' (G01-P22); Sign out offered | Today: risky. Phone: single column, logo above, buttons full width | G01-P22 | none | none | 8 |
| G01-S4 | Connecting to the backend… / Could not reach the backend | P1 | Try again | L: launch screen reading 'Connecting…'; the widening retry gap is kept (KP-160) · X: plain sentence first, 'Details' after, Try again and Sign out | Today: ok. Phone: single column, logo above, buttons full width | G01-P21 | none | KP-160 | 8 |
| G01-S5 | Session check (bare spinner) / Auth error | P1 | Sign in again | L: the launch screen instead of a bare spinner · X: plain sentence + 'Details'; never a raw auth code | Today: ok. Phone: single column, logo above, buttons full width | none | none | none | 8 |
| G01-S6 | Sign in | P1 | Sign in | X: inline checks before sending ('Enter your work email'); one plain message for a wrong password or unknown account, so nobody learns which emails exist (KP-158) · OK: goes straight to the password step or the console | Today: ok. Phone: single column, logo above, buttons full width | G01-P16, G01-P17, G01-P18, G01-P35 | none | KP-158 | 8 |
| G01-S7 | STAFF PORTAL (left panel of Sign in) | P1 | none (brand panel beside the sign-in form) | pattern | Today: ok. Phone: panel hidden; the logo sits above the form | none | none | none | 8 |
| G01-S8 | Set your own password | P1 | Save & Continue (label kept) | X: every failure shown in the form in plain words, including a failed second step (G01-P2) · OK: opens the console; the flag is cleared only on success (KP-159) | Today: ok. Phone: single column, logo above, buttons full width | G01-P2, G01-P19, G01-P20 | none | KP-159 | 8 |
| G01-S9 | Checking your access… | P1 | none (waits) | L: the same launch screen reading 'Checking your access…' | Today: ok. Phone: single column, logo above, buttons full width | G01-P23 | none | KP-160 | 8 |
| G01-S10 | Could not check your access | P1 | Try again · Sign out | X: a refusal and a lost connection are told apart in words; 'Confirm your email' step once BF-51 is answered; Sign out always present (G01-P38) | Today: ok. Phone: single column, logo above, buttons full width | G01-P1, G01-P38 | BF-51 | KP-160 | 8 (S5) |
| G01-S11 | Awaiting access | P1 | Sign out | E: n/a · X: n/a · OK: n/a. Text names the real section 'Staff and access' and says 'Ask the CEO office' | Today: ok. Phone: single column, logo above, buttons full width | G01-P10 | none | KP-160 | 8 |
| G01-S12 | Console frame (rail + top bar + the selected section) | P2 | none (the frame around every page) | L: page header and tabs at once, data area as a skeleton · X: error boundary shows the front-door error with Try again and Sign out · OK: every section, tab and record has its own address; refresh and browser Back return to it; leaving unsaved work asks first | Today: risky. Phone: menu icon, page title, Find icon, bell; rail as a drawer | G01-P6, G01-P7 | none | KP-134, KP-165, KP-167 | 9 |
| G01-S13 | CONSOLE (navigation rail, expanded) | P2 | none (navigation) | L: n/a (built from the already-filtered list, KP-155) | Today: ok. Phone and tablet: the same rail as a drawer (G01-S15) | G01-P11, G01-P12, G01-P13, G01-P43 | none | KP-155, KP-156, KP-166, KP-168 | 10 |
| G01-S14 | Collapsed icon rail and 'Collapse' toggle | P2 | Collapse / Expand menu | OK: collapsed state remembered in the browser (G01-P15) | Today: ok. 840 to 1199 px: 72 px icon rail, each icon named; phone: drawer only | G01-P14, G01-P15 | none | none | 10 |
| G01-S15 | Navigation drawer (phone and tablet) | P2 | none (drawer) | pattern | Today: ok. Same groups and folding as desktop, active row scrolled into view, account items at its foot; menu icon at 960 px still opens it (KP-157) | none | none | KP-157 | 10 |
| G01-S16 | Signed-in person card (foot of the rail) | P2 | none (moves into the account chip and drawer foot) | E: n/a · OK: name, department and role spelled one way (G01-P31) | Today: ok. Phone: menu icon, page title, Find icon, bell; rail as a drawer | G01-P31 | none | KP-156 | 10 |
| G01-S17 | Top bar (back / forward, group › section title, date, bell, dark mode, View website, accou | P2 | none (holds Find, alerts and the account chip) | pattern | Today: breaks (title about 5 px wide). Phone: menu icon, page title with all remaining width, Find icon, bell; nothing else | G01-P8, G01-P9, G01-P24, G01-P32, G01-P33, G01-P34, G01-P39, G01-P40 | none | KP-161, KP-162, KP-168 | 9 |
| G01-S18 | Account menu | P9 | Sign out | OK: items: My notifications, Change password, Dark mode (D2-Q1), View the live website (new tab), Sign out (asks first only when work is unsaved) | Today: ok. Phone: bottom sheet, 48 px rows, destructive last | G01-P29, G01-P30 | none | KP-161 | 9 |
| G01-S19 | Notifications | P6 | Mark all read | L: skeleton rows, never 'No alerts' while loading (G01-P37) · E: all clear: 'No alerts' with the filter named · X: Couldn't load alerts + Try again · OK: every alert about a record has 'Open', which goes to its address and marks it read; list updates live (G01-P3, G01-P4) | Today: risky. Phone: full-screen panel | G01-P3, G01-P4, G01-P5, G01-P25, G01-P26, G01-P36, G01-P37, G01-P41 | none | KP-162 | 12 |
| G01-S20 | My notifications | P6 | Save | L: ticks locked under a skeleton until the stored choices arrive · X: banner inside the sheet; ticks the owner disabled are greyed with the reason (KP-148) · OK: toast 'Your notification choices are saved' | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G01-P27, G01-P28 | none | KP-148 | 12 |
| G01-S21 | Cannot reach the database (red banner) | P11 | Reload now | X: system banner above the top bar; three-strike timing kept (KP-163, BF-108) | Today: risky. Phone: one short line + 'Details' (G01-P42) | G01-P42 | none | KP-163 | 9 |
| G02-S20 | Connection warning banner ('Cannot reach the database…') | P11 | Reload now | OK: one banner slot with G01-S21; its 'retry' does what it says (G02-P30) | Today: risky. Phone: one short line plus "Details" | G02-P30, G02-P31 | none | KP-163 | 9 |
| G03-S2 | Quotation (navy shortcut button) | P2 | New quotation (the navy shortcut, kept) | pattern | Today: ok. Desktop: a quiet 'New quotation' beside Find; phone: top of the drawer. Kept so no existing shortcut is lost | none | none | none | 9 |
| G07-S19 | My notifications | P6 | Save | OK: offers the same choices as the owner's rules where BF-109 says so; until then, as today with the words corrected | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G07-P88, G07-P89, G07-P90, G07-P95 | BF-109 | KP-148 | 12 |

### 1.2 Home

Home keeps being the first page for everyone, but it opens with "Needs you today" for the person's role, and every tile and row opens the list it counts (D1 §2.3). It shows only figures the console already reads.

#### Home (today: Dashboard) · 12 screens

One Home page (P25) with role blocks. The dashboard widgets that other screens reuse (G02-S11 to S15) are listed under Shared parts and become design-system parts in batch 0.3.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G02-S1 | Dashboard | P25 | by role: New quotation · Add booking · New request · Record a transaction · none for the owner | L: each block loads on its own with a skeleton, never 'Rs 0' while loading (G02-P1) · E: a block with nothing to do says 'Nothing needs you here today' · X: a failed block says so with Try again; the others keep working · OK: every tile and row opens its list at an address | Today: risky. Phone: blocks stacked; tiles as a 2-column grid | G02-P10, G02-P11, G02-P48 | none | KP-133 | 13 |
| G02-S2 | Greeting banner ('Good morning, <first name>') | P11 | none (greeting and date; owner-only 'Sync website content' moves under More with a confirmation, BF-74) | E: n/a | Today: ok. Phone: one short line plus "Details" | G02-P2, G02-P3, G02-P12, G02-P19, G02-P21, G02-P46 | none | none | 13 |
| G02-S3 | Leads Pulse | P5 | none (tiles open Enquiries with that view) | pattern | Today: risky. Phone: label above value; card actions under its More | G02-P9, G02-P15 | BF-111 | KP-171 | 13 |
| G02-S4 | Pipeline & Payments | P5 | none (tiles open their lists) | pattern | Today: risky. Phone: label above value; card actions under its More | G02-P7, G02-P20 | none | KP-171 | 13 |
| G02-S5 | Procurement Pulse | P5 | none (tiles open Supplier requests with that view) | pattern | Today: risky. Phone: label above value; card actions under its More | G02-P13 | none | KP-171 | 13 |
| G02-S6 | Accounts Pulse | P5 | none (tiles open Money overview) | X: retry in place and a link to Money overview (G02-P18); not shown to people who cannot read it (G02-P45, BF-54) | Today: risky. Phone: label above value; card actions under its More | G02-P1, G02-P18, G02-P45 | BF-54 | KP-102 | 13 |
| G02-S7 | Staff performance | P5 | none | OK: shown only to the people BF-57 names; until answered, exactly as today | Today: ok. Phone: label above value; card actions under its More | G02-P47 | none | none | 13 |
| G02-S8 | Campaign & source performance | P5 | none | pattern | Today: ok. Phone: label above value; card actions under its More | G02-P14 | none | KP-132 | 13 |
| G02-S9 | Follow-ups due | P5 | View all follow-ups | OK: each row opens the enquiry (G02-P8); 'due' explained in one line (BF-110) | Today: ok. Phone: label above value; card actions under its More | G02-P8, G02-P17 | BF-110 | none | 13 |
| G02-S10 | Daily work report | P5 | none | pattern | Today: ok. Phone: label above value; card actions under its More | G02-P16 | BF-61 | none | 13 |
| G02-S15 | Dashboard empty state (_DashboardEmpty) | P24 | n/a (becomes the shared empty state, D2 3.19) | pattern | Today: ok. Phone: same, centred | none | none | none | 0.3 |
| G02-S30 | KPI row (_KpiWrap) | P10 | none | OK: 5/4/3/2 columns by pane width kept (KP-171) | Today: risky. Phone: 2-column grid | none | none | KP-171 | 13 |

### 1.3 Sales

Quotations, enquiries, invoices and the sales reports. Quotations go first in the whole plan: most used, most of the keep list, and the two blockers that hide rows (G04-P1, G04-P2).

#### Quotations · 43 screens

Three sub-pages: Quotations, Bookings and vouchers, Rates (no second tab bar). The builder keeps its own page, step rail and autosave; its changes are split into three batches (frame, line steps, last steps) so each can be checked on its own. Every label the tests pin stays word for word.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G03-S1 | Quotations (tabs: QUOTATIONS / BOOKINGS & VOUCHERS / MASTERS) | P22 | none (sub-pages: Quotations · Bookings and vouchers · Rates) | OK: one tab row in sentence case, each tab an address; no tabs inside tabs (G03-P41, G04-P23) | Today: risky. Phone: tab row scrolls sideways with a fade at the edge | G03-P41 | none | KP-027 | 1 |
| G03-S3 | New quotation — what are you quoting? | P7 | Continue | OK: service choices as choice cards with the real step counts (KP-002) | Today: breaks (262 px inside on a phone). Phone: full-screen sheet with the same two questions and '‹ Back' between them; closing on page 2 asks first | G03-P27, G03-P34 | none | KP-002 | 4 |
| G03-S4 | Who is this quotation for? | P7 | Create draft & open builder (label kept) | X: field messages under each box; nothing opens until it is right · OK: opens the builder; cancelling opens nothing (KP-002) | Today: risky. Phone: small centred box; buttons stack when they do not fit | G03-P18, G03-P33, G03-P42, G03-P45 | none | KP-002 | 4 |
| G03-S5 | New quotation — <service>  /  <MFLY number> — <service> (the builder page) | P15 | Next on every step; Save quotation on the last (labels kept) | L: saved quotation loads under a skeleton, Save locked until loaded (G03-P22) · X: leave check on Back, Esc and browser Back (G03-P4) · OK: one result panel at the top on every step (G03-P2) | Today: risky. Phone: step rail becomes a step list; sticky Next / Save bar | G03-P4, G03-P40 | none | KP-001, KP-014, KP-031 | 5 (S1) |
| G03-S6 | Quotation actions (three-dot menu in the builder's top bar) | P9 | none (Quotation actions menu) | pattern | Today: ok. Phone: bottom sheet, 48 px rows, destructive last | G03-P5 | none | none | 5 |
| G03-S7 | Step rail (numbered steps with the validity indicator) | P15 | none (the step rail, kept as the validity indicator) | OK: each step shows done, incomplete with its reason, or to do; display only, never blocks moving between steps (KP-003) | Today: risky. Below 980 px a vertical list, never sideways scroll | G03-P30, G03-P31 | none | KP-003 | 5 |
| G03-S8 | You have an autosaved draft for <customer> … (restore banner) | P11 | Restore draft (label kept) | OK: the choice is made before anything autosaves (G03-P3); Discard offers Undo, not a dialog (G03-P7, KP-001) | Today: risky. Phone: one short line plus "Details" | G03-P3, G03-P7, G03-P28, G03-P48 | BF-68 | KP-001, KP-030 | 5 (S1) |
| G03-S9 | Saved-quotation load banner (loading bar / could not load / saved in the Sheets system) | P11 | none | L: thin progress bar 'Loading MFLY-…' · X: 'Couldn't load this quotation' + Try again; not-found and Sheets-only banners kept (KP-011) | Today: ok. Phone: one short line plus "Details" | G03-P22, G03-P23 | none | KP-011 | 5 |
| G03-S10 | Type & customer (step 1) | P16 | Next | pattern | Today: risky. Phone: one column; line cards stack; 44 px count buttons | G03-P12, G03-P15, G03-P35, G03-P36, G03-P44, G03-P50 | BF-07 | KP-013, KP-026 | 6 |
| G03-S11 | Hotels (step: Hotel lines) | P16 | Next | pattern | Today: risky. Phone: one column; line cards stack; 44 px count buttons | G03-P6, G03-P10, G03-P29 | none | KP-013, KP-030 | 6 |
| G03-S12 | Visas (step: Visa lines) | P16 | Next | pattern | Today: risky. Phone: one column; line cards stack; 44 px count buttons | G03-P39 | none | KP-013 | 6 |
| G03-S13 | Transport & Ziyarat (step) | P16 | Next | pattern | Today: risky. Phone: one column; line cards stack; 44 px count buttons | none | none | KP-013 | 6 |
| G03-S14 | Flights / Tours / Other (step) | P16 | Next | pattern | Today: risky. Phone: one column; line cards stack; 44 px count buttons | G03-P49 | none | KP-013 | 6 |
| G03-S15 | Price summary (step) | P16 | Next | pattern | Today: breaks. Phone: one column, totals as a detail list, figures right-aligned | G03-P11, G03-P16, G03-P26, G03-P47 | none | KP-015 | 7 |
| G03-S16 | Payments & review (last step) | P16 | Save quotation (label kept) | OK: payments list labelled for what it is: kept inside the quotation, not sent to Invoices or the books (BF-02) | Today: risky. Phone: one column; line cards stack; 44 px count buttons | G03-P2, G03-P13, G03-P19, G03-P37, G03-P46 | none | KP-015 | 7 (S1) |
| G03-S17 | Proforma theme and Document language (pickers on the last step) | P16 | none (theme and language as choice cards) | OK: the pickers, the PDF themes and the pre-print language gate are not changed (KP-008, KP-009) | Today: ok. Phone: one column; line cards stack; 44 px count buttons | G03-P43 | none | KP-008, KP-009, KP-032 | 7 |
| G03-S18 | Readiness check (checklist card on the last step) | P16 | none (readiness checklist) | pattern | Today: ok. Phone: one column; line cards stack; 44 px count buttons | G03-P17, G03-P32 | none | KP-004 | 7 |
| G03-S19 | Change status (on the last step) | P8 | Update status (label kept) | OK: a confirmation names the status and says when it creates a booking number (G03-P8); runs the existing status call once (BF-82) | Today: ok. Phone: small centred box; buttons stack | G03-P8 | BF-82 | KP-023, KP-026 | 7 |
| G03-S20 | Save PDF to Drive and stored-PDF actions (on the last step) | P16 | Save PDF to Drive (label kept) | L: pending banner with stage and seconds ('Storing in Drive… (14s)', KP-006) | Today: risky. Phone: one column; line cards stack; 44 px count buttons | G03-P38 | none | KP-006, KP-016 | 7 |
| G03-S21 | Sticky action bar (bottom of the builder) | P15 | Next / Save quotation | OK: Save button on a saved quotation says what it will do (BF-01); stays in loading until the server answers, so it cannot issue two numbers | Today: ok. Phone: step rail becomes a step list; sticky Next / Save bar | G03-P1 | BF-01 | KP-004, KP-005, KP-014 | 5 (S1) |
| G03-S22 | Document (drop-down in the action bar, tooltip 'Document actions') | P9 | none (Document menu) | OK: Preview / Print / Download / Save to Drive / voucher items kept; the language gate still asks first where it asks today (KP-007, KP-009) | Today: ok. Phone: bottom sheet, 48 px rows, destructive last | G03-P20, G03-P21 | none | KP-007, KP-009, KP-010 | 7 |
| G03-S23 | Date picker (Material calendar) | P17 | OK | pattern | Today: ok. Phone: full-screen calendar | none | none | none | 0.2 |
| G03-S24 | Pick from masters (rate picker on every line card) | P21 | none (rate picker becomes a searchable select) | E: 'No rate called …' + type the line by hand · X: masters failure for one kind leaves the others working (KP-012) | Today: ok. Phone: the part's own phone layout | G03-P9, G03-P14, G03-P24 | none | KP-012 | 6 |
| G03-S25 | Autosave chip ('Autosave on' / 'Autosaved 14:32') | P15 | none (autosave line 'Autosave on' / 'Autosaved 14:32', kept) | pattern | Today: ok. Phone: step rail becomes a step list; sticky Next / Save bar | G03-P25 | none | KP-001 | 5 |
| G03-S26 | Masters could not load (…). You can still type each line by hand. (note above the line car | P11 | none | pattern | Today: ok. Phone: one short line plus "Details" | none | none | KP-012 | 5 |
| G03-S27 | Save result box ('Not saved. …' with 'Retry save with the SAME number' / 'Saved. Quotation | P11 | Retry save with the SAME number (label kept) | OK: also shown at the top of the builder on every step, not only on the last (G03-P2) | Today: ok. Phone: one short line plus "Details" | none | none | KP-005, KP-006 | 5 |
| G04-S1 | Quotations | P3 | New quotation | L: table skeleton (key console-table-skeleton) · E: first use 'No quotations yet' + New quotation; filtered 'No quotations match these filters' + Clear filters (G04-P13) · X: Couldn't load quotations + Try again · OK: list scrolls to every row (G04-P1); filters survive tab switches (G04-P61) | Today: breaks. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G04-P1, G04-P4, G04-P10, G04-P11, G04-P13, G04-P16, G04-P21, G04-P22, G04-P57, G04-P61, G04-P63 | BF-58 | KP-002, KP-021, KP-022, KP-023, KP-024, KP-025, KP-031 | 1 (S1) |
| G04-S2 | KPI strip (Drafts / Sent to customer / Confirmed / Follow-up needed) | P10 | none (four saved views, KP-017) | OK: each tile filters the list; counts stay as today until BF-89 is answered | Today: risky. Phone: 2-column grid | G04-P7, G04-P8, G04-P9 | BF-89 | KP-017 | 1 |
| G04-S3 | Continue where you left off | P5 | Continue building (label kept) | OK: interactive card; Discard draft offers Undo (G04-P6, KP-001) | Today: risky. Phone: label above value; card actions under its More | G04-P6 | none | KP-001 | 1 |
| G04-S4 | Numbering notice ('Numbers are issued by the web app on save…') | P11 | none | pattern | Today: ok. Phone: one short line plus "Details" | G04-P15 | none | KP-005 | 1 |
| G04-S5 | Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp, Duplicate, | P21 | Open / Edit (label kept, secondary style) | OK: Download PDF, Print PDF, Share on WhatsApp, Duplicate as named icon buttons; PDF items disabled with the reason until a PDF is stored (KP-018, KP-020) | Today: breaks. Phone: Open / Edit plus the four icons on the card with their words, then More (all one tap, KP-018) | G04-P3, G04-P5, G04-P14, G04-P17, G04-P18, G04-P19, G04-P20, G04-P58 | BF-49, BF-68 | KP-018, KP-019, KP-020, KP-029 | 1 (S1) |
| G04-S6 | More actions (Preview PDF / Copy link / Email) | P9 | none (More actions: Preview PDF, Copy link, Email) | pattern | Today: ok. Phone: bottom sheet, 48 px rows, destructive last | none | none | KP-018 | 1 |
| G04-S7 | Bookings & vouchers | P3 | Issue voucher | OK: one list with a 'Vouchers issued' filter instead of a second tab bar (G04-P23) | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G04-P23, G04-P40 | none | none | 2 |
| G04-S8 | CONFIRMED BOOKINGS | P3 | Issue voucher | OK: list scrolls to every row (G04-P2); a booking number shown as a reference chip | Today: breaks. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G04-P2, G04-P12, G04-P24, G04-P25, G04-P26, G04-P27, G04-P28 | none | KP-021, KP-024, KP-025, KP-058 | 2 (S1) |
| G04-S9 | VOUCHERS | P6 | Issue voucher (label kept) | L: button shows the stage and seconds (G04-P59) · X: voucher error codes shown as received, with plain words above them (KP-060) · OK: confirmation names the booking and says a voucher number will be taken (G04-P30); result names the number; honest 'PDF not available yet' (G04-P31, BF-100) | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G04-P30, G04-P31, G04-P34, G04-P35, G04-P36, G04-P37, G04-P59, G04-P60 | BF-08, BF-87, BF-100 | KP-026, KP-058, KP-059, KP-060, KP-061, KP-100 | 2 |
| G04-S10 | Pick a confirmed quotation (voucher picker) | P21 | none (voucher picker as a free searchable select) | OK: rows read '<booking> › <quotation> · <customer>' with reference chips; a typed number stays as the fallback (KP-057) | Today: ok. Phone: the part's own phone layout | G04-P32, G04-P33, G04-P62 | none | KP-057 | 2 |
| G04-S11 | Issued this session | P5 | none | OK: issued vouchers stay listed for the whole session and on the booking row (G04-P29) | Today: risky. Phone: label above value; card actions under its More | G04-P29, G04-P38, G04-P39 | BF-100 | none | 2 (S1) |
| G04-S12 | Rate masters | P22 | none (read-only; rates are changed in the Google Sheets workbook, BF-103) | pattern | Today: ok. Phone: tab row scrolls sideways with a fade at the edge | G04-P43 | none | none | 3 |
| G04-S13 | HOTEL / VISA / TRANSPORT + ZIYARAT / SERVICE CATALOG (rate master tabs) | P3 | none | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G04-P41, G04-P44, G04-P45, G04-P46 | none | KP-012 | 3 |
| G04-S14 | QUOTATION TYPES | P3 | none | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G04-P47 | none | none | 3 |
| G04-S15 | RATE CHANGE LOG | P20 | none | E: says what the log will show and when (G04-P42) | Today: ok. Phone: same list, full width | G04-P42 | none | none | 3 |
| G04-S16 | Masters are admin-only | P24 | none | OK: the Rates tab is hidden from people who cannot use it and its data is not loaded for them (G04-P48) | Today: ok. Phone: same, centred | G04-P48 | none | none | 3 |
| G04-S22 | Sample rows notice ('Sample rows for now — the live masters need the approved script updat | P11 | none | OK: sample rows look different from real ones and say so (G04-P44) | Today: ok. Phone: one short line plus "Details" | G04-P64 | none | KP-012 | 3 |

#### Enquiries (today: Leads & CRM) · 19 screens

A list page and, new, an enquiry record page in place of the large pop-up. Each field on the record saves in place and answers, which ends the silent saves (G12-P2, G12-P20). "Create quotation" is its main button (D1 §4.1 step 1). Renaming "Lead" to "Enquiry" waits for N1; pinned labels such as "Add Lead" stay until then.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G12-S1 | Leads & CRM | P3 | New lead (word 'enquiry' per N1) | pattern | Today: breaks (header taller than a phone, G12-P12). Phone: cards; KPI 2-column grid; header scrolls away | G12-P12, G12-P35, G12-P52 | none | none | 14 |
| G12-S2 | Leads KPI strip (Today's leads, New / untouched, Follow-ups due, Converted, Lost, Payment  | P10 | none (six saved views, KP-124) | pattern | Today: breaks. Phone: 2-column grid | G12-P26 | none | KP-124 | 14 |
| G12-S3 | Leads filter bar and 'Select all in view' row | P21 | none (filter bar) | pattern | Today: risky. Phone: the part's own phone layout | G12-P7, G12-P8 | none | none | 14 |
| G12-S4 | Leads table (with quick-view peek) | P3 | none | OK: row click peeks (KP-125) | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G12-P24, G12-P51, G12-P53 | none | KP-125 | 14 |
| G12-S5 | Bulk action bar (Assign department, Assign staff, Set status, Delete) | P9 | none (bulk actions bar) | pattern | Today: risky. Phone: bottom sheet, 48 px rows, destructive last | G12-P21 | none | none | 14 |
| G12-S6 | Assign selection to department | P7 | Assign | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G12-P48 | none | none | 14 |
| G12-S7 | Assign selection to staff member | P7 | Assign | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G12-P47 | none | none | 14 |
| G12-S8 | Set status for selection | P7 | Set status | OK: no permission keys on screen (G12-P9) | Today: ok. Phone: small centred box; buttons stack when they do not fit | G12-P9 | none | KP-129 | 14 |
| G12-S9 | Delete N leads? | P8 | Delete N (label kept) | OK: counts enquiries and bookings and warns about passport and CNIC scans (KP-128) | Today: ok. Phone: small centred box; buttons stack | none | none | KP-128 | 14 |
| G12-S10 | New Lead | P6 | Add Lead (label kept until N1) | OK: stays open on a failed save (KP-129) | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G12-P32, G12-P33, G12-P49 | none | KP-129 | 14 |
| G12-S11 | Import Leads | P14 | Choose file | pattern | Today: risky. Phone: one step per screen, Back and Next at the bottom | G12-P34 | none | none | 14 |
| G12-S12 | Lead detail (customer name as title, 'booking'/'inquiry' pill) | P4 | Create quotation | X: every field saves in place with its own 'Saved' or reason; the record never closes on a change (G12-P2, G12-P3) | Today: risky. Phone: full screen; tap-to-call and tap-to-WhatsApp (BF-101) | G12-P2, G12-P3, G12-P27, G12-P28, G12-P45, G12-P50 | BF-118 | KP-127, KP-129 | 15 (S2) |
| G12-S13 | Receipt image viewer | P18 | Download | pattern | Today: ok. Phone: full screen with Download and Open in new tab | none | none | none | 15 |
| G12-S14 | Customer documents | P5 | none | OK: PDF documents can be opened or downloaded (G12-P41) | Today: ok. Phone: label above value; card actions under its More | G12-P40, G12-P41 | none | none | 15 |
| G12-S15 | Convert to booking (opens the New Booking form prefilled) | P6 | Convert to booking (label kept) | OK: refuses a second booking for the same lead, as today (KP-126) | Today: not known. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G12-P42 | BF-86 | KP-049, KP-126 | 15 |
| G12-S16 | CUSTOMER REQUIREMENTS / DEAL VALUE (PKR) / FINAL RESULT inline fields | P5 | Save (per field) | X: 'Saving…', then 'Saved' or the reason beside the field (G12-P20) | Today: risky. Phone: label above value; card actions under its More | G12-P20 | none | none | 15 (S2) |
| G12-S17 | Delete lead? | P8 | Delete | pattern | Today: ok. Phone: small centred box; buttons stack | G12-P46 | none | none | 15 |
| G12-S29 | Set follow-up date picker | P17 | OK | pattern | Today: ok. Phone: full-screen calendar | none | none | none | 0.2 |
| G12-S30 | Document image zoom view | P18 | none | pattern | Today: ok. Phone: full screen with Download and Open in new tab | none | none | none | 15 |

#### Invoices and receipts · 7 screens

List page, invoice record page and the invoice form (the form is listed under Shared parts, G11-S8). "Mark paid › receipt" keeps today's full-balance rule and says so until BF-24.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G11-S1 | Invoices & Receipts | P3 | New invoice | OK: one search, one export (G11-P9); money right-aligned and formatted (G11-P22); a 'Not yet in the books' view once BF-22 is answered | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G11-P9, G11-P10, G11-P11, G11-P12, G11-P20, G11-P21, G11-P22, G11-P63 | BF-57 | KP-115, KP-116 | 16 |
| G11-S2 | Delete invoice <number>? / Delete receipt <number>? | P8 | Delete | OK: the ledger-consequence wording kept (KP-116) | Today: ok. Phone: small centred box; buttons stack | G11-P27 | none | KP-116 | 16 |
| G11-S3 | Invoice quick view (peek) | P5 | Open | pattern | Today: ok. Phone: label above value; card actions under its More | none | none | KP-116 | 16 |
| G11-S4 | Invoice / Official Receipt | P4 | Mark paid › receipt (label kept; reads 'Receive the full balance' until BF-24) | OK: Print / download PDF unchanged (KP-117); destructive items at the bottom of More | Today: risky. Phone: one column of folding sections, activity near the top; sticky main button; More as a bottom sheet | G11-P16, G11-P19 | BF-24 | KP-117 | 16 |
| G11-S5 | Payment received via | P7 | none | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G11-P26 | BF-24 | KP-117 | 16 |
| G11-S6 | Cancel <number>? | P8 | Cancel invoice | pattern | Today: ok. Phone: small centred box; buttons stack | G11-P17 | BF-27 | none | 16 |
| G11-S7 | Delete <number>? | P8 | Delete | pattern | Today: ok. Phone: small centred box; buttons stack | G11-P18 | none | none | 16 |

#### Sales reports (today: CRM Insights) · 4 screens

A read-only report page: the four 13-column tables become the shared table with readable headings; every figure says what it counts (BF-112).

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G02-S16 | CRM Insights | P13 | none (Export under More) | L: table skeleton with the period visible · E: 'No enquiries in this period' + change dates · X: Couldn't load + Try again · OK: every figure says what it counts (BF-112) | Today: risky. Phone: dates on top; rows as cards or a framed table with the first column frozen; export under More | G02-P28, G02-P29 | none | none | 18 |
| G02-S17 | CRM Insights KPI cards | P10 | none | pattern | Today: risky. Phone: 2-column grid | G02-P23, G02-P27 | none | KP-132 | 18 |
| G02-S18 | Campaign performance / Source performance / Department performance / Staff performance | P13 | none | pattern | Today: risky. Phone: each table as cards; the 13 columns become 3 lines per row with the rest under 'Details' | G02-P24, G02-P25, G02-P26 | none | KP-132 | 18 |
| G02-S19 | TEAM ACTIVITY — TODAY | P20 | none | pattern | Today: ok. Phone: same list, full width | G02-P22 | none | none | 18 |

### 1.4 Operations

Bookings and supplier requests. Both get the same list page and record page as Sales, so a booking and a supplier request open, look and answer the same way. The Procurement Desk is the largest file in the console (8,145 lines, 13 build rigs read it), so it is done dialog by dialog in eight small batches.

#### Bookings (today: Booking CRM) · 38 screens

List page with its nine tiles and deep search kept, a calendar view, and a booking record page in place of the 760 px pop-up. Cost and margin stay hidden from people without accounts.costing, and a hidden cost is still carried through an edit (KP-047).

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G08-S1 | Booking CRM | P3 | Add booking | OK: view-only staff see 'Add booking' greyed with the reason, not a permission key (G08-P16); 'Showing the newest 300 · Load older' always visible (G08-P9) | Today: risky. Phone: cards; header scrolls away with the list (G08-P26) | G08-P9, G08-P16, G08-P23, G08-P24, G08-P26 | BF-54 | KP-038 | 19 |
| G08-S2 | Morning board tiles (DEPARTING TODAY, TOMORROW, OVERDUE TASKS, AWAITING SUPPLIER, CHECK-IN | P10 | none (nine saved views, KP-033) | pattern | Today: risky. Phone: 2-column grid | G08-P10, G08-P12, G08-P25, G08-P30 | none | KP-033 | 19 |
| G08-S3 | Filter row (View, Service, Status, Payment, Travel) | P21 | none (filter bar) | pattern | Today: ok. Phone: the part's own phone layout | G08-P11, G08-P17, G08-P22 | none | none | 19 |
| G08-S4 | Bookings table (search 'Booking, customer, PNR, invoice…', Columns, Export) | P3 | none | OK: deep search by PNR, supplier reference and invoice or quotation number kept (KP-034); row click peeks (KP-036) | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G08-P13, G08-P14, G08-P15, G08-P21, G08-P27, G08-P29 | none | KP-034, KP-035, KP-036, KP-037 | 19 |
| G08-S5 | Quick view | P5 | Open | pattern | Today: ok. Phone: label above value; card actions under its More | G08-P28 | none | KP-036 | 19 |
| G08-S6 | Booking detail (title is the customer name, with booking number and status pills) | P4 | by stage: Raise invoice when none exists · status control once BF-84 is answered | L: detail skeleton · X: Couldn't load + Try again; a booking that is gone says 'is not there any more' (KP-045) · OK: Related strip shows quotation, invoice and voucher; destructive actions at the bottom of More, never beside Close (G08-P31) | Today: risky. Phone: one column of folding sections, activity near the top | G08-P1, G08-P31 | BF-84 | KP-038, KP-051 | 20 |
| G08-S7 | Booking detail — loading / 'That booking could not be loaded.' / 'is not there any more' | P4 | Back to Bookings | pattern | Today: ok. Phone: one column of folding sections, activity near the top; sticky main button; More as a bottom sheet | G08-P47 | none | KP-045 | 20 |
| G08-S8 | Alert lines at the top of a booking, with 'Mark refund paid' | P11 | Mark refund paid (label kept) | OK: one 'Needs attention' banner with a fixing button beside each line | Today: ok. Phone: one short line plus "Details" | none | none | KP-044 | 20 |
| G08-S9 | MONEY | P5 | Raise invoice | OK: when BF-31 is answered, shows the linked invoice with 'Open invoice' (G08-P2); figures still read from the invoice and the ledger (KP-041) | Today: ok. Phone: label above value; card actions under its More | G08-P2, G08-P35 | BF-31 | KP-041 | 20 |
| G08-S10 | SERVICES | P5 | Add service | OK: Voucher button busy, then shows the number as a link (KP-062) | Today: risky. Phone: label above value; card actions under its More | G08-P33, G08-P38, G08-P39, G08-P57 | BF-85 | KP-062 | 20 |
| G08-S11 | WORK | P5 | none (checklist) | pattern | Today: ok. Phone: label above value; card actions under its More | G08-P7, G08-P34 | none | none | 20 |
| G08-S12 | Task menu 'Change state' (Pending, Blocked, Completed, Not required) | P9 | none | pattern | Today: ok. Phone: bottom sheet, 48 px rows, destructive last | G08-P45 | none | KP-042 | 20 |
| G08-S13 | Why is this not required? | P7 | Mark not required (label kept) | OK: no waiver without a reason, as today (KP-042) | Today: ok. Phone: small centred box; buttons stack when they do not fit | G08-P44 | none | KP-042 | 20 |
| G08-S14 | CUSTOMER & LINKS | P5 | none ('Edit customer' and 'Reassign' wait for N6) | pattern | Today: risky. Phone: label above value; card actions under its More | G08-P32, G08-P46 | none | none | 20 |
| G08-S15 | HISTORY | P20 | none | OK: 'Showing the latest 40 · Show earlier' (G08-P62) | Today: ok. Phone: same list, full width | G08-P36, G08-P37, G08-P62 | none | none | 20 |
| G08-S16 | Refund handed back? | P8 | Mark paid | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | KP-044 | 20 |
| G08-S17 | Cancel this booking? | P8 | Cancel booking | X: refund and penalty in money boxes that read back the amount (G08-P3); failure kept inside the dialog with the typed values (G08-P6) · OK: toast 'Booking cancelled · refund owed Rs …' | Today: ok. Phone: small centred box; buttons stack | G08-P3, G08-P6, G08-P40 | BF-18, BF-32, BF-54 | KP-044 | 22 (S2) |
| G08-S18 | Add a service / Edit <service, in lower case> (e.g. 'Edit air ticket') | P6 | Save | X: money and count boxes read back what they will save (G08-P4); Save keeps the sheet open until the write lands (G08-P5); empty selects stay empty once BF-116 is answered (G08-P20) · OK: toast, the service appears in the record | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G08-P4, G08-P5, G08-P18, G08-P19, G08-P20, G08-P41, G08-P43, G08-P56 | BF-18, BF-33, BF-116 | KP-046, KP-047, KP-053 | 22 (S2) |
| G08-S19 | Add a deadline | P7 | Pick the moment (label kept) | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G08-P42 | BF-115 | KP-043 | 22 |
| G08-S20 | Add booking | P6 | Save & Open (main) · Save & New · Save & Duplicate (labels kept) | X: second save from the same lead says 'This lead already has booking <number>. Nothing new was saved.' (G08-P8) | Today: breaks. Phone: full-screen sheet; Save & Open as the sticky bar, the other two under it | G08-P8, G08-P48, G08-P49, G08-P50, G08-P51, G08-P52, G08-P54, G08-P58, G08-P59, G08-P60, G08-P63 | BF-33, BF-86 | KP-047, KP-048, KP-049, KP-050, KP-051, KP-054 | 22 (S2) |
| G08-S21 | ADDED IN THIS SITTING | P5 | none | OK: rows open the booking; labelled 'Use as template' (G08-P53) | Today: ok. Phone: label above value; card actions under its More | G08-P53 | none | none | 22 |
| G08-S22 | Service detail fields and date field (shared inputs: one per field the service asks for; ' | P21 | none (service fields drawn from the service spec, KP-046) | pattern | Today: risky. Phone: the part's own phone layout | G08-P55, G08-P61 | none | KP-046 | 22 |
| G08-S23 | Date picker, then time picker (Material pop-ups behind every calendar icon and 'Pick the m | P17 | OK | pattern | Today: ok. Phone: full-screen calendar | none | none | none | 0.2 |
| G09-S1 | DOCUMENTS | P5 | Upload another document (label kept) | pattern | Today: ok. Phone: label above value; card actions under its More | G09-P3, G09-P17 | none | KP-055 | 21 |
| G09-S2 | Required document row (e.g. 'Passport copy' / 'Passport copy (optional)') | P5 | Upload | OK: earlier versions listed with date and uploader, each with Open (G09-P4); never deleted (KP-055) | Today: risky. Phone: label above value; card actions under its More | G09-P4, G09-P18 | none | KP-055 | 21 |
| G09-S3 | ALSO ON FILE | P5 | Open | OK: 'Replace' (the existing supersede), never delete (G09-P42) | Today: ok. Phone: label above value; card actions under its More | G09-P42 | none | KP-055 | 21 |
| G09-S4 | Upload a document (system file chooser 'Images & PDF') | P17 | none (browser file dialog; the button says 'Images or PDF, up to 600 KB') | pattern | Today: ok. Phone: the browser's own file window | G09-P5, G09-P19, G09-P20 | none | none | 21 |
| G09-S5 | Document viewer (dialog titled with the file name) | P18 | Open in new tab · Download | OK: a stored PDF can be seen, downloaded and printed (G09-P1) | Today: ok. Phone: full screen with Download and Open in new tab | G09-P1, G09-P16, G09-P41 | none | none | 21 (S2) |
| G09-S6 | Booking CRM > Calendar | P19 | none | pattern | Today: breaks. Phone: day list by default; the month grid is offered from 600 px | G09-P10 | none | KP-052 | 19 |
| G09-S7 | Calendar toolbar ('Day' / 'Week' / 'Month', Previous, Next, 'Today') | P19 | Today | pattern | Today: ok. Phone: day list by default; month grid from 600 px | G09-P22 | none | none | 19 |
| G09-S8 | Event-type chips ('Service starts', 'Service ends', 'Deadline', 'Task due', 'Show everythi | P19 | none | OK: chip colours match their legend (G09-P6) | Today: ok. Phone: day list by default; month grid from 600 px | G09-P21 | none | none | 19 |
| G09-S9 | Month / week grid with event chips | P19 | none | pattern | Today: breaks. Phone: day list by default; month grid from 600 px | G09-P6, G09-P8, G09-P9, G09-P23 | none | KP-052 | 19 |
| G09-S10 | Day list (e.g. 'Wed 3 December 2026') | P19 | none | pattern | Today: ok. Phone: day list by default; month grid from 600 px | G09-P7 | BF-115 | none | 19 |
| G09-S11 | COSTING & PROFIT | P5 | Add a cost (label kept) | OK: removing a cost line asks first, naming the line and amount (G09-P2) | Today: risky. Phone: label above value; card actions under its More | G09-P2, G09-P11, G09-P26, G09-P27, G09-P36, G09-P37 | BF-37 | KP-047 | 21 (S2) |
| G09-S12 | Add a cost | P7 | Add | OK: negative amount accepted as a refund or correction (KP-056) | Today: ok. Phone: small centred box; buttons stack when they do not fit | G09-P24, G09-P25 | none | KP-056 | 21 |
| G09-S13 | Booking reports | P13 | PDF (label kept) · Excel | pattern | Today: risky. Phone: dates on top; rows as cards or a framed table with the first column frozen; export under More | G09-P28, G09-P34 | none | KP-039 | 23 |
| G09-S14 | Report picker ('OPERATIONS' / 'MONEY' / 'BY SERVICE') | P22 | none | pattern | Today: risky. Phone: tab row scrolls sideways with a fade at the edge | G09-P12, G09-P14 | BF-29 | KP-039 | 23 |
| G09-S15 | Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel / CSV', 'PDF | P13 | PDF | OK: one shared 'Load older' (G09-P39); 'The export contains all of them.' kept (KP-039) | Today: risky. Phone: dates on top; rows as cards or a framed table with the first column frozen; export under More | G09-P13, G09-P15, G09-P29, G09-P30, G09-P31, G09-P32, G09-P33, G09-P35, G09-P38, G09-P39, G09-P40 | BF-29, BF-79 | KP-039, KP-040 | 23 |

#### Supplier requests (today: Procurement Desk) · 67 screens

List page, request record page, quote cards, the confirmation dialogs, the suppliers and hotels tabs, the delivery tab and one settings page. The approve chain, the fan-out and all 24 gateway actions are called exactly as today (D1 §4.2); only what staff see and how results are reported changes. Status words written to suppliers' sheets keep their exact text (check_glossary).

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G02-S26 | DELIVERY (Procurement Desk tab) | P22 | none (rows open the request) | L: skeleton, never 'nothing yet' while loading (G02-P39) | Today: risky. Phone: tab row scrolls sideways with a fade at the edge | G02-P39, G02-P44 | none | KP-101 | 32 |
| G02-S27 | Supplier health | P5 | none (rows open the supplier) | pattern | Today: risky. Phone: label above value; card actions under its More | G02-P42, G02-P43 | none | KP-086, KP-101 | 32 |
| G02-S28 | Recent distributions | P5 | none (rows open the request) | OK: no 'press resend' where no resend exists (G02-P41) | Today: ok. Phone: label above value; card actions under its More | G02-P40, G02-P41 | none | none | 32 |
| G02-S29 | Recent pulls | P5 | none | pattern | Today: ok. Phone: label above value; card actions under its More | none | none | none | 32 |
| G05-S1 | Procurement Desk | P3 | New request | L: page header and filters at once, skeleton rows; KPI figures never 0 while loading (G05-P10) | Today: breaks (the page cannot scroll, G05-P9). Phone: cards; 'Sync all vendor sheets' under More (G05-P8) | G05-P7, G05-P8, G05-P9, G05-P10, G05-P57, G05-P58, G05-P63 | BF-128 | KP-067 | 24 |
| G05-S2 | Guides (menu: Staff guide (PDF) / Supplier guide (PDF)) | P9 | none (More › Guides) | pattern | Today: ok. Phone: bottom sheet, 48 px rows, destructive last | none | none | none | 24 |
| G05-S3 | KPI strip (TODAY, AWAITING VENDORS, QUOTES IN, AVAILABLE, NOT AVAILABLE, UNDER REVIEW, AWA | P10 | none (13 tiles, KP-064) | pattern | Today: risky. Phone: 2-column grid | G05-P11, G05-P12 | none | KP-064 | 24 |
| G05-S4 | REQUESTS (tab) | P3 | none | OK: one search box (G05-P13); filter chips in a Wrap (G05-P14); a 'Next step' column built from fields already on the request | Today: breaks. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G05-P13, G05-P14, G05-P15, G05-P16, G05-P17, G05-P19, G05-P23 | BF-88 | KP-066, KP-077, KP-078 | 24 |
| G05-S5 | Quick view (request peek) | P5 | Open | pattern | Today: ok. Phone: label above value; card actions under its More | G05-P18 | none | none | 24 |
| G05-S6 | More actions (request row menu) | P9 | none (request row menu, every action kept, KP-065) | OK: 'Refresh supplier sheet row (no messages sent)' reachable again (G05-P20, KP-081) | Today: risky. Phone: bottom sheet, 48 px rows, destructive last | G05-P20, G05-P21, G05-P22, G05-P61, G05-P64 | none | KP-065, KP-076, KP-081 | 24 |
| G05-S7 | Central Leads register | P14 | Create the sheet (label kept) | pattern | Today: risky. Phone: one step per screen, Back and Next at the bottom | G05-P1, G05-P3, G05-P24, G05-P25, G05-P26, G05-P27, G05-P59 | BF-128 | KP-067, KP-068, KP-080 | 34 |
| G05-S8 | Confirmed Booking Data | P14 | Create the booking sheet (label kept) | pattern | Today: risky. Phone: one step per screen, Back and Next at the bottom | G05-P2 | none | KP-067, KP-080 | 34 |
| G05-S9 | Connect existing sheet | P7 | Connect | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G05-P28 | none | KP-080 | 34 |
| G05-S10 | Diagnostics | P6 | Copy report | pattern | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G05-P29, G05-P30, G05-P31, G05-P32 | none | KP-069 | 34 |
| G05-S11 | Sheet codes | P7 | Close | pattern | Today: risky. Phone: small centred box; buttons stack when they do not fit | G05-P33 | none | none | 34 |
| G05-S12 | Margins & currency | P6 | Save | L: form locked under a skeleton until the stored margins and rates arrive (G05-P60, BF-19) · X: every margin and rate box reads back what it will save; a box that would save 0 or delete a rate stops Save with a message (G05-P4, G05-P5) | Today: breaks. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G05-P4, G05-P5, G05-P34, G05-P35, G05-P60 | BF-18, BF-19, BF-20 | none | 34 (S4) |
| G05-S13 | Send <request number> to vendors / Re-send <request number> to vendors? | P6 | Send | L: per-supplier result streamed live and the honest 45-second wait kept (KP-070) | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G05-P36, G05-P37 | none | KP-070, KP-100 | 28 |
| G05-S14 | Communications — <request number> | P20 | none | pattern | Today: ok. Phone: same list, full width | G05-P38, G05-P39 | none | none | 28 |
| G05-S15 | Delete <request number>? | P8 | Delete | OK: owner only; documents go in the same batch (KP-071) | Today: ok. Phone: small centred box; buttons stack | none | none | KP-071 | 28 |
| G05-S16 | <request number> — <customer name> (request dialog) | P4 | the next step, by stage: Send to suppliers · Approve and send to customer · Ask <supplier> to hold · Payment received: tell <supplier> to issue · Issue voucher | L: detail skeleton · X: Couldn't load + Try again · OK: stage strip built from facts the server already writes; result of every step shown in the record | Today: breaks (footer cannot fit, G05-P46). Phone: sticky main button + More sheet; the seven 'Move to:' chips become a 'Change status' sheet (BF-83) | G05-P45, G05-P46, G05-P47, G05-P48, G05-P49, G05-P50, G05-P51 | none | KP-077 | 25 |
| G05-S17 | <request number> — complete submission | P5 | none | OK: every attachment, PDFs included, can be opened or downloaded (G05-P43) | Today: risky. Phone: label above value; card actions under its More | G05-P41, G05-P42, G05-P43, G05-P44 | none | none | 25 |
| G05-S18 | Document image viewer (no title) | P18 | Download | pattern | Today: ok. Phone: full screen with Download and Open in new tab | none | none | none | 25 |
| G05-S19 | Final confirmed rate (PKR) | P7 | Confirm rate (label kept) | X: money box reads back 'Will be saved as Rs 185,000'; a misread stops Save (G05-P6, BF-18) · OK: toast; a line says the customer will see this price on the tracker | Today: ok. Phone: small centred box; buttons stack when they do not fit | G05-P6 | BF-18, BF-83 | KP-079 | 27 (S4) |
| G05-S20 | Cancel <request number>? | P8 | Cancel request | OK: says what happens to the tracker, suppliers and the bill, as today (KP-072, BF-16) | Today: ok. Phone: small centred box; buttons stack | G05-P62 | none | KP-072 | 27 |
| G05-S21 | Supplier booking card ('Booking filed by <vendor>' / 'ISSUED by <vendor>') with voucher ro | P5 | Issue voucher | OK: issue once, then the button shows the number and re-opens it (KP-062) | Today: risky. Phone: label above value; card actions under its More | G05-P52 | none | KP-062 | 25 |
| G05-S22 | Ask the vendor to book / Tell the vendor to issue | P7 | Send booking request · Confirm payment & issue (labels kept) | L: button shows seconds; cannot be sent twice while running (G05-P53) · OK: both legs reported separately (KP-083) | Today: risky. Phone: small centred box; buttons stack when they do not fit | G05-P53 | BF-17 | KP-083 | 27 |
| G05-S23 | Approve this quotation? | P8 | Approve | OK: lists every message Approve will send and what it records (supplier, price, cost, margin, difference from the cheapest, KP-073); runs the existing chain once | Today: risky. Phone: small centred box; buttons stack | none | none | KP-073 | 26 |
| G05-S24 | Ask <vendor> to re-quote / Reject this quote / Reopen this quote | P7 | Send request · Reject · Reopen | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G05-P54, G05-P65 | none | none | 26 |
| G05-S25 | Quotation tile (vendor, BEST VALUE / CHEAPEST, price, PDF / email / WhatsApp, Revise / Rej | P5 | Approve | pattern | Today: breaks. Phone: quote as a card; Approve as its one button, the rest under More | G05-P55 | BF-17 | KP-075 | 26 |
| G05-S26 | Remove media? | P8 | Remove | pattern | Today: ok. Phone: small centred box; buttons stack | G05-P56 | none | none | 26 |
| G05-S27 | Quotation emailed / Email not sent | P7 | Close | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | none | none | none | 26 |
| G06-S1 | Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'Move to:' | P4 | the next step (see G05-S16) | OK: three footer buttons and seven chips become one main button, More, and 'Change status' (BF-83) | Today: breaks. Phone: sticky main button + More sheet | G06-P6, G06-P7, G06-P8, G06-P9, G06-P10, G06-P11, G06-P12, G06-P13 | BF-16, BF-17 | KP-082 | 25 |
| G06-S2 | Cancel {request number}? | P8 | Cancel request | pattern | Today: ok. Phone: small centred box; buttons stack | G06-P14 | none | KP-072 | 27 |
| G06-S3 | Booking filed by {vendor} / ISSUED by {vendor} | P5 | none | X: a failed document read is a visible problem banner, not a small italic line (G06-P15) | Today: ok. Phone: label above value; card actions under its More | G06-P15, G06-P16 | none | none | 25 |
| G06-S4 | No customer voucher issued yet / Voucher {number} | P5 | Issue voucher | OK: 'Open voucher' offered only to people the server serves (G06-P81, BF-54) | Today: ok. Phone: label above value; card actions under its More | G06-P17, G06-P18, G06-P19, G06-P81 | BF-54 | KP-062 | 25 |
| G06-S5 | Ask the vendor to book / Tell the vendor to issue | P7 | Send booking request · Confirm payment & issue (labels kept) | OK: honest 'still running' instead of 'failed' (G06-P82); order and repeats as BF-17 decides | Today: ok. Phone: small centred box; buttons stack when they do not fit | G06-P5, G06-P20, G06-P21, G06-P22, G06-P82, G06-P88 | none | KP-083, KP-100 | 27 |
| G06-S6 | Approve this quotation? | P8 | Approve | X: after the chain, one result line per step; a failed step is named in plain words (G06-P1); a vendor bill that could not be posted from this account is said plainly (G06-P2, BF-10) | Today: ok. Phone: small centred box; buttons stack | G06-P1, G06-P2 | BF-10, BF-12 | KP-073, KP-074 | 26 (S4) |
| G06-S7 | Ask {vendor} to re-quote / Reject this quote / Reopen this quote | P7 | Send request · Reject · Reopen | X: every failure reported (G06-P3); the buttons shown or greyed as BF-54 decides | Today: ok. Phone: small centred box; buttons stack when they do not fit | G06-P3, G06-P23, G06-P24, G06-P25 | BF-54, BF-132 | none | 26 (S4) |
| G06-S8 | Quotation tile (one supplier's quote in the request dialog) | P5 | Approve | OK: pill words from the fixed vocabulary (G06-P29); floating-screenshot notice kept (KP-075) | Today: breaks. Phone: one card per quote | G06-P26, G06-P27, G06-P28, G06-P29, G06-P30, G06-P31, G06-P32, G06-P33, G06-P87, G06-P89 | none | KP-075, KP-076, KP-084 | 26 |
| G06-S9 | Remove media? | P8 | Remove | pattern | Today: ok. Phone: small centred box; buttons stack | G06-P34, G06-P35 | none | none | 26 |
| G06-S10 | Quotation emailed / Email not sent | P7 | Close | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G06-P36 | none | none | 26 |
| G06-S11 | Ticket details — {request number} | P6 | Save (mark reviewed) | pattern | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G06-P37, G06-P38, G06-P39 | none | KP-084 | 26 |
| G06-S12 | {n} supplier(s) still in the old list | P11 | Move them across | OK: 'Plan migration (dry run)' and its 'DRY RUN — nothing was changed.' kept (KP-090) | Today: risky. Phone: one short line plus "Details" | G06-P40, G06-P41 | none | KP-090 | 30 |
| G06-S13 | VENDORS | P3 | Add supplier | L: skeleton, never 'No vendors yet' while loading (G06-P42) | Today: breaks. Phone: cards with the health pill on line 1 | G06-P42, G06-P43, G06-P44, G06-P45, G06-P46, G06-P47, G06-P49, G06-P50, G06-P51, G06-P85 | BF-72, BF-142 | KP-085, KP-086 | 30 |
| G06-S14 | Connection test — {vendor} | P7 | Close | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G06-P48, G06-P83 | BF-65 | none | 30 |
| G06-S15 | Delete {vendor}? | P8 | Delete permanently (label kept) | OK: still recommends switching Active off instead (KP-087) | Today: ok. Phone: small centred box; buttons stack | none | none | KP-087 | 30 |
| G06-S16 | {vendor name} (vendor details) | P4 | Edit | pattern | Today: risky. Phone: one column of folding sections, activity near the top; sticky main button; More as a bottom sheet | G06-P52, G06-P53, G06-P54, G06-P55, G06-P56, G06-P86 | none | KP-086 | 30 |
| G06-S17 | {vendor} — connection test | P7 | Close | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G06-P57 | none | none | 30 |
| G06-S18 | Add vendor / Edit vendor — {name} | P6 | Save | X: the sentence under the service chips says what the server really does (G06-P79, BF-133); Save keeps the sync history (G06-P4, BF-142) | Today: breaks. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G06-P4, G06-P58, G06-P59, G06-P60, G06-P61, G06-P62, G06-P63, G06-P64, G06-P79, G06-P80 | BF-133, BF-134, BF-142 | KP-088, KP-093 | 30 (S4) |
| G06-S19 | Sheet Gateway (sheet tools and status strip inside the vendor form) | P5 | Create sheet | OK: status strip keeps its reserved space so buttons never move (KP-089) | Today: ok. Phone: label above value; card actions under its More | G06-P65, G06-P66, G06-P67, G06-P84 | none | KP-089, KP-091 | 30 |
| G06-S20 | Vendor's code | P7 | Verify | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G06-P69 | none | none | 30 |
| G06-S21 | Revoke this vendor's access? | P8 | Revoke | pattern | Today: ok. Phone: small centred box; buttons stack | G06-P68 | none | none | 30 |
| G06-S22 | Turn off "{setting}" for {vendor}? | P8 | Turn it off | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | KP-087 | 30 |
| G06-S23 | HOTELS | P3 | Add hotel | L: skeleton, never 'No hotels' while loading (G06-P71) | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G06-P70, G06-P71, G06-P75, G06-P76 | none | none | 31 |
| G06-S24 | Add hotel / Edit {hotel name} | P6 | Save | pattern | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G06-P72, G06-P73, G06-P74 | none | KP-088 | 31 |
| G06-S25 | RECENT SYNC FAILURES / No sync failures recorded. | P5 | none | pattern | Today: ok. Phone: label above value; card actions under its More | G06-P77, G06-P78 | none | KP-092 | 30 |
| G06-S26 | Vendor row status line: '{n} quotes · {n}% accepted · pull … · tabs …' with expandable 'er | P23 | none | pattern | Today: risky. Phone: same pill | G06-P90 | none | KP-085 | 30 |
| G07-S1 | Procurement settings (tab 'Where things live') | P12 | none (each section saves on its own) | OK: one settings page with sections at its own address; checking two panels is one click (G07-P41) | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G07-P34, G07-P41, G07-P42, G07-P45, G07-P46 | none | KP-095 | 33 |
| G07-S2 | Procurement settings (tab 'What the words mean') | P12 | none (read-only glossary) | OK: supplier and customer status words stay exactly as stored (KP-094, check_glossary) | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G07-P43, G07-P44 | none | KP-094 | 33 |
| G07-S3 | Vendor pipeline | P12 | Save | X: if the stored settings cannot be read: 'Couldn't load' + Try again, never an editable blank form (G07-P19) · OK: token masked by default (KP-096) | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G07-P19, G07-P20, G07-P22, G07-P23, G07-P24, G07-P25, G07-P26, G07-P27, G07-P28, G07-P29, G07-P30, G07-P31 | BF-77 | KP-095, KP-096 | 33 (S4) |
| G07-S4 | Rotate the sheet token? | P8 | Generate new token (label kept) | pattern | Today: ok. Phone: small centred box; buttons stack | G07-P21, G07-P32 | BF-77 | KP-096 | 33 |
| G07-S5 | Services registry | P12 | Save | pattern | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G07-P12, G07-P13, G07-P14, G07-P15, G07-P16, G07-P17, G07-P18, G07-P92 | BF-21, BF-93 | none | 33 |
| G07-S6 | Vendor notification pipelines | P12 | Save | pattern | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G07-P33, G07-P35, G07-P36, G07-P38, G07-P39, G07-P40 | BF-15, BF-93, BF-140 | KP-097 | 33 |
| G07-S7 | <Service> — sample message | P7 | Close | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G07-P37 | none | none | 33 |
| G07-S8 | New procurement request | P6 | Raise request (label kept) | X: the form promises only what the switches will do (G07-P91); a half-save says which part was saved (G07-P2) · OK: ends on the same delivery result panel as Send to suppliers | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G07-P1, G07-P2, G07-P3, G07-P4, G07-P5, G07-P6, G07-P7, G07-P8, G07-P9, G07-P10, G07-P11, G07-P91 | BF-136 | KP-098 | 29 |
| G07-S9 | 'To suppliers' and 'To customer' status labels | P23 | none | OK: derived labels 'NO VENDOR MATCHED', 'HELD', 'DELIVERY FAILED' keep their stored words; only the pill's display changes (KP-078) | Today: not known. Phone: same pill | G07-P47, G07-P48 | none | KP-078 | 24 |
| G07-S20 | Date picker (opened by 'Pick a date') | P17 | OK | pattern | Today: ok. Phone: full-screen calendar | none | none | none | 0.2 |

### 1.5 Website

Packages, group fares, the price list, visas, website content and campaign pages. FD found that nothing saved here reaches mavensflytravel.com today (FD F1): every "live now" sentence must say what really happens: until BF-123 is answered the editors say "Saved" and make no claim about the website. FE found that "Save draft" puts most edits on a live campaign at once (FE-1): the editor says so, and "Publish changes" on a live campaign waits for BF-91.

#### Packages (today: Packages & Services) · 6 screens

List page with cards on a phone and a form sheet. The "Save with no price?" guard stays.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G13-S1 | Packages & Services | P3 | New package | pattern | Today: breaks. Phone: cards with price and status | G13-P12, G13-P14, G13-P15, G13-P17, G13-P42, G13-P43 | none | KP-144 | 42 |
| G13-S2 | Package row (title, type pill, price, Move up / Move down / Download PDF / Hide from websi | P21 | Open (row) | OK: Move up / down and Show / Hide answer with a toast and Undo (G13-P6) | Today: breaks. Phone: the part's own phone layout | G13-P6, G13-P7, G13-P31 | none | KP-135, KP-143 | 42 |
| G13-S3 | New Package / Service  (edit: Edit "<title>") | P6 | Save | X: save runs guarded: busy, toast, error kept in the form (G13-P4) · OK: 'Save with no price?' guard kept (KP-139) | Today: breaks. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G13-P4, G13-P5, G13-P28, G13-P29 | BF-64 | KP-139 | 42 (S3) |
| G13-S4 | Delete "<title>"? | P8 | Delete | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | KP-140 | 42 |
| G13-S5 | Save with no price? | P8 | Save at PKR 0 (label kept) | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | KP-139 | 42 |
| G13-S38 | Service type suggestions (autocomplete list under 'Service type (any — e.g. Honeymoon Tour | P21 | none (searchable select) | pattern | Today: risky. Phone: the part's own phone layout | none | none | none | 42 |

#### Group fares (today: Group Tickets) · 4 screens

List page and form sheet; the KPI strip and cost hidden from non-cost users stay.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G13-S6 | Group Tickets | P3 | New group fare | pattern | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G13-P13, G13-P16, G13-P18 | none | KP-136 | 43 |
| G13-S7 | Group ticket row (airline · route, status pill, trip-type pill, seats, price, Fare sheet P | P21 | Open (row) | X: the show/hide eye waits for the write and says the result (G13-P8) | Today: risky. Phone: the part's own phone layout | G13-P8 | BF-54 | KP-135, KP-137, KP-143 | 43 (S3) |
| G13-S8 | New Group Ticket  (edit: Edit Group Ticket) | P6 | Save group ticket (label kept) | X: price and seat boxes read back what they will save (G13-P3) | Today: breaks. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G13-P3, G13-P32, G13-P33, G13-P34, G13-P49, G13-P50 | BF-18, BF-90 | KP-137, KP-138 | 43 (S3) |
| G13-S9 | Delete group ticket? | P8 | Delete | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | KP-140 | 43 |

#### Price list (today: Services & Rates) · 6 screens

One three-level list (category › service › rate) instead of three unexplained panels, with named "Add" buttons.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G13-S10 | Services & Rates | P3 | Add (for the level being viewed) | OK: a clear three-level list: category › service › rate (G13-P11, G13-P30) | Today: breaks. Phone: one level at a time with '‹ Back' | G13-P11, G13-P30 | none | none | 44 |
| G13-S11 | Categories / Services / Rate options panel | P3 | Add (named, not icon-only) | pattern | Today: breaks. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G13-P10, G13-P40 | BF-71 | none | 44 |
| G13-S12 | New Category  (edit: Edit Category) | P6 | Save | pattern | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | none | none | none | 44 |
| G13-S13 | New Service  (edit: Edit Service) | P6 | Save | pattern | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | none | none | none | 44 |
| G13-S14 | New Rate  (edit: Edit Rate) | P6 | Save | X: '32,000' is read back or stopped, never saved as 0 under 'Rate saved.' (G13-P2) | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G13-P2 | BF-18 | none | 44 (S3) |
| G13-S15 | Delete "<label>"?  (Services & Rates) | P8 | Delete | pattern | Today: ok. Phone: small centred box; buttons stack | G13-P35 | BF-71 | KP-140 | 44 |

#### Visas · 3 screens

List page and form sheet; the address (slug) stays fixed after creation.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G13-S16 | Visas | P3 | New visa | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G13-P47 | none | none | 45 |
| G13-S17 | New Visa  (edit: Edit <country>) | P6 | Save | X: a visa address that already exists asks before replacing it (G13-P25); the address stays fixed after creation (KP-142) | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G13-P24, G13-P25, G13-P27 | none | KP-142 | 45 (S3) |
| G13-S18 | Reset <country> to defaults? | P8 | Reset | OK: says when Reset deletes a hand-made visa (G13-P26, BF-73) | Today: ok. Phone: small centred box; buttons stack | G13-P26 | BF-73 | KP-140 | 45 |

#### Website content · 17 screens

Ten tabs grouped into a few sub-pages; every content list is the same list (G13-S33) and every content form the same sheet (G13-S35).

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G13-S19 | Website Content | P22 | Add (for the list being viewed) | OK: ten tabs grouped into a few sub-pages; no 'live now' promise the website does not keep (FD F1, BF-123) | Today: ok. Phone: tab row scrolls sideways with a fade at the edge | none | none | none | 46 |
| G13-S20 | Reviews (tab) | P3 | Add | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G13-P19 | none | none | 46 |
| G13-S21 | New Review  (edit: Edit Review) | P6 | Save | pattern | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G13-P37 | none | none | 46 |
| G13-S22 | FAQs (tab) and New FAQ / Edit FAQ dialog | P3 | Add | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | none | none | none | 46 |
| G13-S23 | Offers (tab) and New Offer / Edit Offer dialog | P3 | Add | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | none | none | none | 46 |
| G13-S24 | News/Blog (tab) and New Post / Announcement dialog | P3 | Add | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | none | none | none | 46 |
| G13-S25 | Airlines (tab) | P3 | Add | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | none | none | none | 46 |
| G13-S26 | New Airline  (edit: Edit Airline) | P6 | Save | pattern | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | none | none | none | 46 |
| G13-S27 | Booking Docs (tab) and New Required Document / Edit Required Document dialog | P3 | Add | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | none | none | none | 46 |
| G13-S28 | Pricing (tab) — Booking price calculator | P12 | Save | pattern | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G13-P20, G13-P22 | none | none | 46 |
| G13-S29 | AI Bot (tab) — Assistant on the website / Automation rules | P12 | Save texts (label kept) | X: the assistant switch waits for the write and says the result (G13-P21) | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G13-P21, G13-P44 | BF-54 | none | 46 (S3) |
| G13-S30 | New Rule  (edit: Edit Rule) | P6 | Save | pattern | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | none | none | none | 46 |
| G13-S31 | Hero (tab) — Homepage hero text | P12 | Save | pattern | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G13-P23, G13-P38 | none | none | 46 |
| G13-S32 | Contact & Footer (tab) — Contact, footer & socials | P12 | Save | pattern | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | none | none | none | 46 |
| G13-S33 | Content list (generic: Add button, rows with Hide from site / edit / delete icons) | P21 | Add | OK: show/hide and delete answer with a toast (Undo where real) | Today: ok. Phone: the part's own phone layout | G13-P39, G13-P45, G13-P48 | none | none | 46 |
| G13-S34 | Delete this item? | P8 | Delete | pattern | Today: ok. Phone: small centred box; buttons stack | G13-P9 | none | KP-140 | 46 |
| G13-S35 | Generic form dialog (New FAQ, New Offer, New Post / Announcement, New Rule) | P6 | Save | pattern | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G13-P36 | none | none | 46 |

#### Campaign pages (today: Marketing Pages) · 11 screens

Campaign list with cards, and the editor as a wide form sheet with folding sections. Draft and live stay apart for the page-content lines, and Publish keeps its confirmation (KP-130).

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G12-S18 | Marketing Pages | P3 | New campaign | pattern | Today: breaks. Phone: cards | G12-P10, G12-P25 | none | none | 48 |
| G12-S19 | Campaign card (name, status pill, routing pill, form pill, stats line, icon actions) | P5 | none (card actions named, not icon-only; Publish changes on a live campaign once BF-91 is answered) | pattern | Today: breaks. Phone: one card per campaign, actions under More | G12-P4, G12-P5, G12-P13, G12-P29, G12-P30, G12-P31, G12-P44 | BF-91 | none | 48 |
| G12-S20 | No campaigns yet | P24 | Create Saudi Promo campaign (only when that page does not exist, and confirmed) | OK: a filtered list with no match says 'No campaigns match this filter' + Clear filter (G12-P1) | Today: ok. Phone: same, centred | G12-P1, G12-P19 | BF-75 | KP-131 | 48 (S2) |
| G12-S21 | Publish /promo/<slug>? | P8 | Publish (label kept) | OK: names the campaign and dates (KP-130) | Today: ok. Phone: small centred box; buttons stack | none | none | KP-130 | 48 |
| G12-S22 | Duplicate campaign | P7 | Duplicate | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G12-P18 | none | KP-130 | 48 |
| G12-S23 | New campaign / Edit — <slug> | P6 | Save draft (wording per BF-91; FE-1) | X: leave check: Cancel no longer throws away an hour of typing (G12-P6) · OK: server-acknowledged save with read-back kept (KP-130); a line says which fields change the live page at once | Today: risky. Phone: full-screen sheet with folding sections | G12-P6, G12-P15, G12-P16, G12-P17, G12-P22, G12-P43, G12-P54, G12-P55 | none | KP-130 | 49 |
| G12-S24 | Campaign routing | P5 | none | L: locked until routing has loaded, so a blank routing cannot be saved over the real one (FE-8) | Today: risky. Phone: label above value; card actions under its More | G12-P11, G12-P38, G12-P39, G12-P60 | none | KP-130 | 49 |
| G12-S25 | Campaign Google Sheet | P5 | Create campaign sheet (label kept) | pattern | Today: ok. Phone: label above value; card actions under its More | G12-P23, G12-P56 | none | none | 49 |
| G12-S26 | The questions this page asks | P5 | none | pattern | Today: breaks. Phone: one question per card | G12-P36, G12-P57, G12-P58 | none | none | 49 |
| G12-S27 | Question row (Question, Example answer, field key, Required, move up/down, remove, 'Only a | P21 | none | pattern | Today: breaks. Phone: the part's own phone layout | G12-P14, G12-P37, G12-P59 | none | none | 49 |
| G12-S28 | Add back: (question chips) | P21 | none | pattern | Today: ok. Phone: the part's own phone layout | none | none | none | 49 |

### 1.6 Accounts

The accounts screens, ordered by the four jobs accountants think in: bill and collect, pay and record, close the month, costing (D1 §4.3). Every posting ends with its reference; numbering, posting rules and PDFs are untouched.

#### Customer accounts (today: Customers) · 1 screen

List page; each customer opens its ledger and statement.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G10-S9 | Customers | P3 | New customer | pattern | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G10-P22, G10-P28, G10-P35, G10-P37, G10-P53, G10-P55, G10-P59 | none | none | 35 |

#### Supplier accounts (today: Vendors) · 1 screen

Same list page as Customers.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G10-S10 | Vendors | P3 | New supplier | pattern | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | none | none | none | 35 |

#### Customer statements (today: Statements) · 4 screens

Statement page with dates, Download and a Close or Back.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G11-S21 | Account Statements | P13 | Download statement | OK: opens on all departments once BF-45 is answered; until then the 'Visas only' default is shown clearly (G11-P31) | Today: breaks. Phone: one column; statement lines as cards | G11-P28, G11-P29, G11-P30, G11-P31, G11-P35, G11-P36 | BF-45 | KP-113 | 37 |
| G11-S23 | Import Visa Entries (bulk) | P14 | Choose CSV | pattern | Today: ok. Phone: one step per screen, Back and Next at the bottom | G11-P32, G11-P33 | none | KP-122 | 37 |
| G11-S24 | Import finished — <summary> | P7 | Done | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G11-P66 | none | KP-122 | 37 |
| G11-S29 | Statement period (date range picker) | P17 | Save | pattern | Today: ok. Phone: full-screen calendar | none | none | none | 0.2 |

#### Record a transaction (today: Posting Center) · 1 screen

Task launcher: each tile opens the existing voucher form; the result is shown inside the form.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G11-S9 | Posting Center | P5 | none (each tile opens its form) | pattern | Today: ok. Phone: label above value; card actions under its More | G11-P51, G11-P52 | none | none | 36 |

#### Accounting entries (today: Vouchers) · 7 screens

The accounting register, renamed on screen "Accounting entries" so "voucher" keeps its travel meaning (D1 §2.8). The MF-VCH number and stored labels do not change.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G04-S21 | Download voucher PDF (finance row button) | P21 | none (named icon button 'Download voucher PDF') | pattern | Today: ok. Phone: the part's own phone layout | G04-P55 | BF-95 | KP-063 | 36 |
| G10-S3 | Vouchers | P3 | New entry (today 'New Voucher'; the MF-VCH number format is unchanged) | OK: 'Awaiting approval (N)' view with Approve per entry, confirmed and reported (FC D3, BF-35) | Today: breaks. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G10-P16, G10-P17, G10-P33, G10-P38, G10-P47, G10-P49, G10-P56 | none | none | 36 |
| G10-S4 | New Voucher (type menu) | P9 | none | pattern | Today: ok. Phone: bottom sheet, 48 px rows, destructive last | none | none | none | 36 |
| G10-S5 | Voucher row | P21 | none (row of the entries table) | pattern | Today: breaks. Phone: the part's own phone layout | G10-P7, G10-P18, G10-P36, G10-P39 | BF-35 | KP-109 | 36 |
| G10-S6 | Void this voucher? | P8 | Void | OK: asks first and keeps the entry for the audit trail (KP-108) | Today: ok. Phone: small centred box; buttons stack | none | none | KP-108 | 36 |
| G10-S7 | Attached document viewer | P18 | Download | pattern | Today: ok. Phone: full screen with Download and Open in new tab | none | none | KP-110 | 36 |
| G10-S27 | Filter by date range (voucher register) | P17 | Save | pattern | Today: ok. Phone: full-screen calendar | none | none | none | 0.2 |

#### Journal entry · 4 screens

A form page whose result names the journal reference, as today.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G11-S25 | Compound Journal Entry | P6 | Post journal (label kept) | OK: a pending journal is never called 'posted' (G11-P64) | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G11-P37, G11-P38, G11-P39, G11-P40 | none | KP-109 | 37 |
| G11-S26 | Journal <ref> posted | P11 | New journal entry (label kept) | pattern | Today: ok. Phone: one short line plus "Details" | G11-P64 | BF-35 | none | 37 |
| G11-S27 | Journal posting is restricted | P24 | none | pattern | Today: ok. Phone: same, centred | none | none | none | 37 |
| G11-S30 | Journal date (date picker) | P17 | OK | pattern | Today: ok. Phone: full-screen calendar | none | none | none | 0.2 |

#### Bank and cash · 1 screen

List page of bank and cash accounts with Transfer as its main button.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G10-S2 | Bank & Cash Accounts | P3 | Transfer | OK: 'Add a bank or cash account' opens the existing account form (G10-P48) | Today: breaks. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G10-P19, G10-P29, G10-P48 | none | none | 38 |

#### Money overview (today: Finance Dashboard) · 3 screens

Read-only overview whose tiles open their lists or reports.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G10-S1 | Finance Dashboard | P13 | none | OK: each tile opens its filtered list or report (FC D13); blocks a person cannot read are not shown (BF-54) | Today: breaks. Phone: dates on top; rows as cards or a framed table with the first column frozen; export under More | G10-P30, G10-P41, G10-P42 | none | KP-102 | 39 |
| G10-S25 | KPI card | P10 | none | pattern | Today: ok. Phone: 2-column grid | G10-P60 | none | KP-102 | 39 |
| G10-S29 | Dashboard panel ('CASH & BANK BALANCES' / 'SALES BY DEPARTMENT · THIS MONTH') | P5 | none | pattern | Today: breaks. Phone: label above value; card actions under its More | G10-P52 | none | none | 39 |

#### Match bank statement (today: Bank Reconciliation) · 1 screen

Matching page with a signed difference; "Finish matching" waits for N9.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G11-S28 | Bank Reconciliation | P3 | Finish matching (needs N9; until then none) | X: a refused tick says why and stays visible (G11-P4) · OK: signed difference 'Bank is Rs … above the books' (G11-P2) | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G11-P2, G11-P3, G11-P4, G11-P5, G11-P56, G11-P57 | BF-18, BF-42 | KP-123 | 38 |

#### Reports (today: Reports & Statements) · 3 screens

Report index; each report opens as a report view with its own dates.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G10-S21 | Reports & Statements | P13 | none | pattern | Today: ok. Phone: dates on top; rows as cards or a framed table with the first column frozen; export under More | none | none | none | 39 |
| G10-S22 | Report date range picker | P17 | Save | pattern | Today: ok. Phone: full-screen calendar | G10-P31 | BF-39 | none | 39 |
| G10-S23 | Report dialog (title per report, e.g. 'Trial Balance', 'Profit & Loss (1 Dec 26 – 3 Dec 26 | P13 | none (Export under More) | L: skeleton until loaded; never treats 'not loaded' as empty books (G10-P1) | Today: risky. Phone: dates on top; rows as cards or a framed table with the first column frozen; export under More | G10-P1 | none | KP-113 | 39 |

#### Booking file profit (today: File Costing) · 4 screens

List page with search, a form sheet, and "From booking" with progress.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G10-S14 | File Costing | P3 | New file | OK: search in the filter bar (G10-P32); 'Sell · Cost · Margin' readout kept (KP-103) | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G10-P27, G10-P32 | none | KP-103 | 40 |
| G10-S15 | Create file from booking | P6 | none (pick a booking) | L: 'From booking' opens at once with a skeleton list (G10-P8) · X: a partial import says 'File created, sale NOT posted' (G10-P2; 'Post sale now' waits for BF-23) | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G10-P2, G10-P8, G10-P9, G10-P10 | BF-23 | KP-105 | 40 (S3) |
| G10-S16 | New Booking File / File <file no> | P6 | Save file | X: a cost line typed '12,000' is read back or stopped, never dropped (G10-P6) | Today: breaks. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G10-P5, G10-P6, G10-P20, G10-P34, G10-P46 | BF-18 | KP-104 | 40 (S3) |
| G10-S17 | Delete file <file no>? | P8 | Delete | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | KP-114 | 40 |

#### Package costs (today: Service Costing) · 2 screens

List page and form sheet.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G11-S11 | Service Costing | P3 | none | pattern | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G11-P6, G11-P7, G11-P53 | BF-29 | none | 40 |
| G11-S12 | Costing — <item> | P6 | Save costing | pattern | Today: breaks. Phone: full-screen sheet | G11-P54, G11-P65 | BF-18 | none | 40 |

### 1.7 Setup

Set-once screens: staff, permissions, settings, connections, message templates and the activity log. Each becomes a settings page that cannot save blanks over real values, or a guided sequence that shows what it created.

#### Staff and access (today: User Management) · 7 screens

List page and, for adding a person, one guided sequence that writes the same two records as today.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G14-S1 | User Management | P3 | Add staff member (today 'Create User') | E: 'No staff yet' is never shown while loading (G14-P4) | Today: breaks. Phone: cards | G14-P4, G14-P6 | none | none | 50 |
| G14-S2 | User row (name, department, role, status pills, row icons) | P21 | none (row) | OK: Suspend asks first, naming the person (G14-P3) | Today: breaks. Phone: the part's own phone layout | G14-P3, G14-P8 | none | none | 50 |
| G14-S3 | Apply department defaults | P8 | Apply to N (label kept) | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | none | 50 |
| G14-S4 | Delete <email>? | P8 | Delete | OK: plain words about what remains (the login); no instruction to open the Firebase console (G14-P7) | Today: ok. Phone: small centred box; buttons stack | G14-P7 | none | none | 50 |
| G14-S5 | Create development test users? | P8 | Create test users (label kept) | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | none | 50 |
| G14-S6 | Create User / Edit <email> | P14 | Create user · Save changes (labels kept) | X: a failed save shows a banner naming what failed and what was already done (G14-P2) · OK: one sequence: details, department, role preset with its ticks shown, and the finance role for Accounts (BF-53, BF-55) | Today: risky. Phone: one step per screen, Back and Next at the bottom | G14-P2, G14-P5, G14-P9, G14-P10, G14-P11, G14-P13, G14-P14 | BF-52 | KP-145, KP-146 | 50 (S5) |
| G14-S7 | User created | P11 | Done | OK: when the login already existed, says so and offers a password-reset email instead of a password that does not work (G14-P1, BF-52) | Today: ok. Phone: one short line plus "Details" | G14-P1, G14-P12, G14-P56 | BF-52 | none | 50 (S5) |

#### Finance permissions (today: Finance Users) · 2 screens

List page and form sheet, under Setup.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G11-S19 | Finance Users & Permissions | P3 | Add finance user | pattern | Today: breaks. Phone: cards | G11-P41, G11-P43, G11-P44 | BF-56 | none | 41 |
| G11-S20 | Add Finance User / <email> | P6 | Save | OK: ticks that change nothing are marked so (BF-55) | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G11-P42, G11-P45, G11-P46, G11-P62 | BF-55 | none | 41 |

#### Chart of accounts · 2 screens

List page and form sheet, under Setup.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G10-S18 | Chart of Accounts | P3 | New account | pattern | Today: ok. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G10-P25 | BF-55 | none | 41 |
| G10-S19 | New Account / Edit Account | P6 | Save | OK: 'Archive' waits for N8 (G10-P50) | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G10-P26, G10-P50 | none | KP-114 | 41 |

#### Tax and charges · 5 screens

Settings page; read-only for everyone but the owner, with the reason (BF-54).

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G11-S13 | Tax & Charges | P12 | Save | X: Tax % and Discount % boxes read back what they will save; '5 %' can no longer save 0 live (G11-P1) · OK: read-only for everyone but the owner, with the reason (BF-54) | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G11-P1, G11-P47, G11-P48, G11-P55, G11-P60 | BF-18, BF-43, BF-44 | none | 41 (S3) |
| G11-S14 | New Charge / Edit Charge | P6 | Save | pattern | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G11-P49 | none | none | 41 |
| G11-S15 | Remove charge? | P8 | Remove | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | none | 41 |
| G11-S16 | Tax posting repair | P14 | Check what would change (label kept) | pattern | Today: ok. Phone: one step per screen, Back and Next at the bottom | G11-P50 | none | KP-120 | 41 |
| G11-S17 | Move Rs <amount> out of Sales? | P8 | Re-post <n> (label kept) | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | KP-120 | 41 |

#### Document wording (today: Document Branding) · 1 screen

Settings page; the nine keys feeding every PDF are not changed.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G11-S18 | Document Branding | P12 | Save | pattern | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G11-P59 | none | KP-028, KP-121 | 41 |

#### Lead sheets (today: Google Sheets) · 7 screens

List page plus one guided "Connect a sheet" sequence.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G14-S21 | Google Sheets Integration | P3 | Connect a sheet | pattern | Today: breaks. Phone: cards | G14-P45, G14-P46 | none | KP-151 | 54 |
| G14-S22 | Sheet connection row | P21 | none (row; six icons get names) | pattern | Today: breaks. Phone: the part's own phone layout | G14-P41, G14-P44, G14-P47, G14-P48, G14-P52 | none | KP-151 | 54 |
| G14-S23 | Connection OK / Connection test failed — <name> | P7 | Close | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G14-P43, G14-P49 | none | none | 54 |
| G14-S24 | Google Sheets API key | P7 | Save | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G14-P54 | none | none | 54 |
| G14-S25 | Connect Google Sheet / Edit "<name>" | P14 | Save connection (label kept) | X: an edit keeps the connection's on/off state (G14-P40, D3-Q5) | Today: risky. Phone: one step per screen, Back and Next at the bottom | G14-P40, G14-P50 | none | none | 54 (S5) |
| G14-S26 | Column mapping — <name> | P14 | Save mapping (label kept) | pattern | Today: risky. Phone: one step per screen, Back and Next at the bottom | G14-P42, G14-P51 | none | none | 54 |
| G14-S27 | Remove sheet connection? | P8 | Delete | pattern | Today: ok. Phone: small centred box; buttons stack | none | none | none | 54 |

#### Staff WhatsApp messages (today: WhatsApp Templates) · 2 screens

Settings page with one sticky Save and a preview beside each message.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G07-S14 | WhatsApp Templates | P12 | Save (sticky, with 'N unsaved changes') | pattern | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G07-P63, G07-P64, G07-P65, G07-P66, G07-P67, G07-P68, G07-P69, G07-P70 | BF-138 | KP-152 | 53 |
| G07-S15 | Reset all templates? | P8 | Reset all | OK: asks first, as today (KP-152) | Today: ok. Phone: small centred box; buttons stack | G07-P71 | none | KP-152 | 53 |

#### Supplier WhatsApp messages (today: Vendor WA Templates) · 4 screens

List page with a form sheet; every icon named.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G07-S10 | Vendor WhatsApp Templates | P3 | Add template | pattern | Today: breaks. Phone: cards; the six unnamed icons get names, the one that sends a real WhatsApp says so (G07-P52) | G07-P51, G07-P52, G07-P53, G07-P54, G07-P58, G07-P59, G07-P60, G07-P61, G07-P94, G07-P97 | none | KP-099 | 53 |
| G07-S11 | Register template / Edit template | P6 | Save | pattern | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G07-P49, G07-P50, G07-P55 | BF-92 | KP-099 | 53 |
| G07-S12 | Template preview | P7 | Close | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | G07-P62 | none | KP-099 | 53 |
| G07-S13 | Delete this template? | P8 | Delete | pattern | Today: ok. Phone: small centred box; buttons stack | G07-P56, G07-P57 | none | none | 53 |

#### WhatsApp connection (today: Twilio / WhatsApp Setup) · 2 screens

Settings page; credential boxes never pre-filled.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G07-S16 | Twilio / WhatsApp Setup | P12 | Save to secure vault (label kept) · Send test beside it | pattern | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G07-P72, G07-P73, G07-P74, G07-P75, G07-P76, G07-P78, G07-P79 | BF-138 | KP-153 | 52 |
| G07-S17 | Change the WhatsApp sender? | P8 | Change sender (label kept) | OK: shows the old and the new number (KP-153) | Today: ok. Phone: small centred box; buttons stack | G07-P77 | none | KP-153 | 52 |

#### Email and AI connection (today: Email & AI Setup) · 5 screens

Settings page with one Save and one "Send test" per card.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G14-S16 | Email & AI Setup | P12 | Save (one per card) · Send test beside it | pattern | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G14-P39 | none | none | 52 |
| G14-S17 | Live server status | P5 | Refresh | pattern | Today: ok. Phone: label above value; card actions under its More | G14-P32, G14-P35 | BF-94 | none | 52 |
| G14-S18 | COMPANY MAILBOX (SMTP) | P12 | Save to secure vault (label kept) · Send test | pattern | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G14-P33, G14-P34, G14-P37, G14-P58 | none | KP-150 | 52 |
| G14-S19 | AI TICKET EXTRACTION | P12 | Save to secure vault (label kept) | pattern | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G14-P36, G14-P38 | none | KP-150 | 52 |
| G14-S20 | HOW DELIVERY CHOOSES A CHANNEL | P5 | none | pattern | Today: ok. Phone: label above value; card actions under its More | none | none | none | 52 |

#### Activity log (today: System Logs) · 5 screens

Read-only list page with sub-pages; the one place for "did it go out?".

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G02-S21 | System Logs | P3 | none (read-only) | OK: one place for 'did it go out?': a word status per row (Sent / Waiting / Held / Failed), search and dates, rows open their source record | Today: risky. Phone: cards of three lines; KPI strip as a 2-column grid; search plus "Filters (n)" sheet; sticky main button | G02-P32, G02-P34, G02-P37, G02-P38, G02-P50 | none | KP-154 | 55 |
| G02-S22 | EMAIL (System Logs tab) | P22 | none | E: empty state's button opens Settings at that page (G02-P36) | Today: risky. Phone: tab row scrolls sideways with a fade at the edge | G02-P36 | BF-94 | KP-154 | 55 |
| G02-S23 | GATEWAY JOBS (System Logs tab) | P22 | none | pattern | Today: risky. Phone: tab row scrolls sideways with a fade at the edge | G02-P35 | none | KP-154 | 55 |
| G02-S24 | NOTIFICATIONS (System Logs tab) | P22 | none | pattern | Today: risky. Phone: tab row scrolls sideways with a fade at the edge | G02-P33 | none | KP-154 | 55 |
| G02-S25 | INTERNAL QUEUE (System Logs tab) | P22 | none | pattern | Today: risky. Phone: tab row scrolls sideways with a fade at the edge | G02-P49 | none | KP-154 | 55 |

#### Settings · 10 screens

Settings page with sub-pages; the owner's notification rules (G01-S23, G07-S18) live here as one row per event.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G01-S23 | Notification events | P12 | Save | L: matrix locked until the stored rules arrive · X: Couldn't load + Try again · OK: sticky bar 'N unsaved changes' › Save › toast | Today: breaks. Phone: one card per event with its channels as switches (G01-P44) | G01-P44, G01-P45 | none | KP-147 | 51 |
| G07-S18 | Notification events | P12 | Save | OK: one row per event; 'Reset all' really resets (G07-P93, BF-76) | Today: breaks. Phone: one card per event | G07-P80, G07-P81, G07-P82, G07-P83, G07-P84, G07-P85, G07-P86, G07-P87, G07-P93, G07-P96 | BF-76, BF-109 | KP-147 | 51 |
| G14-S8 | Settings | P12 | none (sub-pages: Branding, Payment details, Currency, Notifications, Website tracking) | L: each page waits for its stored values before Save is possible (G14-P22, G14-P23) | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G14-P20 | none | none | 51 |
| G14-S9 | Brand Logo | P12 | Upload new logo (label kept) | OK: logo reset asks first (G14-P25) | Today: risky. Phone: sections as a list, each opening full screen; sticky save bar | G14-P25, G14-P26 | none | none | 51 |
| G14-S10 | Bank Transfer Details | P12 | Save payment details (label kept) | pattern | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G14-P21, G14-P22 | none | none | 51 |
| G14-S11 | Currency Rates | P12 | Save rates (label kept) | pattern | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G14-P15, G14-P16, G14-P17 | BF-123 | none | 51 |
| G14-S12 | WhatsApp & Push Notifications | P12 | Save notification settings (label kept) | pattern | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G14-P18, G14-P27, G14-P28, G14-P29, G14-P55, G14-P57 | none | none | 51 |
| G14-S13 | Muted-events warning banner | P11 | none | pattern | Today: ok. Phone: one short line plus "Details" | G14-P19, G14-P30 | none | KP-149 | 51 |
| G14-S14 | Marketing & Tracking | P12 | Save tracking settings (label kept) | pattern | Today: ok. Phone: sections as a list, each opening full screen; sticky save bar | G14-P23, G14-P24 | none | KP-149 | 51 |
| G14-S15 | Coming next | P11 | none | pattern | Today: ok. Phone: one short line plus "Details" | G14-P31 | none | none | 51 |

### 1.8 Shared parts (used by several sections)

Pieces several sections share. Most become one of the design system's parts (D2 §3) in batch 0.3 or 0.4; the voucher form, the invoice form, the party ledger and the statement are redesigned in the batch of the section that uses them most.

#### Shared parts · 24 screens

See the group introduction above.

| Screen | Today | Becomes | Main button | States (only where different) | Phone | Resolves | Waits for | Keeps | Batch |
|---|---|---|---|---|---|---|---|---|---|
| G01-S22 | Layout helpers (AdaptiveRow, DualPane, ResponsivePage, MoneyText) | P21 | n/a (layout helpers) | OK: AdaptiveRow and DualPane read one set of breakpoints (600 / 840 / 1200); unused ResponsivePage and MoneyText deleted in 0.1 | Today: ok. Phone: the part's own phone layout | none | none | KP-169, KP-170, KP-172 | 0.3 |
| G02-S11 | KPI card (DashboardKpiCard) | P21 | n/a (becomes the KPI strip, D2 3.11) | OK: keeps its constructor as a thin wrapper until the golden test is updated in the same commit (KP-168) | Today: risky. Phone: the part's own phone layout | G02-P4, G02-P5, G02-P6 | none | KP-168, KP-172 | 0.3 |
| G02-S12 | Dashboard panel (DashboardPanel) | P21 | n/a (becomes the card, D2 3.9) | pattern | Today: ok. Phone: the part's own phone layout | none | none | KP-168 | 0.3 |
| G02-S13 | Section header (DashboardSectionHeader) | P21 | n/a (becomes the page and card header, D2 3.9 and 3.14) | pattern | Today: ok. Phone: the part's own phone layout | none | none | KP-168 | 0.3 |
| G02-S14 | Progress bar (DashboardProgressBar) | P21 | n/a (meter inside a card) | pattern | Today: ok. Phone: the part's own phone layout | none | none | none | 0.3 |
| G04-S17 | Stored-PDF actions (Preview PDF / Print PDF / Download PDF / WhatsApp / Copy link / Email) | P21 | none (stored-PDF actions group) | OK: Preview / Print / Download / WhatsApp / Copy link / Email kept; share text stays amount-free (KP-016, KP-029) | Today: ok. Phone: the part's own phone layout | G04-P49, G04-P50, G04-P51 | none | KP-009, KP-010, KP-016, KP-029 | 1 |
| G04-S18 | PDF actions (compact menu) | P9 | none | pattern | Today: ok. Phone: bottom sheet, 48 px rows, destructive last | none | none | none | 1 |
| G04-S19 | Issue-and-open voucher (snackbar 'Voucher <number> for <subject>') | P11 | none (issue-and-open voucher result) | OK: the voucher opens from a link in the result, not a delayed new tab browsers block (G04-P53) | Today: ok. Phone: one short line plus "Details" | G04-P52, G04-P53 | none | KP-060, KP-062 | 2 |
| G04-S20 | <subject> is not ready for a voucher | P7 | Close | pattern | Today: ok. Phone: small centred box; buttons stack when they do not fit | none | none | none | 2 |
| G10-S8 | New <voucher type> (e.g. 'New Sale Invoice') | P6 | Save entry (today 'Save Voucher') | X: the cash or bank box shows only the account that will be used (G10-P4); result inside the form, not behind it (G10-P12) · OK: 'Saved as MF-VCH-…' with 'Open entry' (G10-P11) | Today: ok. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G10-P3, G10-P4, G10-P11, G10-P12, G10-P13, G10-P14, G10-P15, G10-P40, G10-P57, G10-P58 | none | KP-104, KP-106, KP-107, KP-111 | 36 (S3) |
| G10-S11 | Import customers? / Import vendors? | P8 | Import <n> (label kept) | pattern | Today: ok. Phone: small centred box; buttons stack | G10-P51 | none | KP-112 | 35 |
| G10-S12 | New Customer / New Vendor / Edit <name> | P6 | Save | pattern | Today: risky. Phone: full screen, Close on the left, sticky save bar, 44 px boxes | G10-P23, G10-P24 | none | none | 35 |
| G10-S13 | <party name> — Ledger | P13 | Download statement | pattern | Today: risky. Phone: dates on top; rows as cards or a framed table with the first column frozen; export under More | G10-P21, G10-P43 | none | KP-113 | 35 |
| G10-S20 | <account name> — Ledger | P13 | none | pattern | Today: risky. Phone: dates on top; rows as cards or a framed table with the first column frozen; export under More | none | none | none | 41 |
| G10-S24 | Report table | P13 | none (report table moves onto the shared table, money right-aligned) | pattern | Today: risky. Phone: dates on top; rows as cards or a framed table with the first column frozen; export under More | G10-P44, G10-P45 | none | none | 39 |
| G10-S26 | Voucher date picker | P17 | OK | pattern | Today: ok. Phone: full-screen calendar | none | none | none | 0.2 |
| G10-S28 | Party search suggestions | P21 | none (party search becomes the searchable select) | OK: search by name or phone and 'create new' from inside the form kept (KP-111) | Today: not known. Phone: the part's own phone layout | G10-P61 | BF-55 | KP-111 | 35 |
| G10-S30 | Attach document (system file picker) | P17 | none (browser file dialog) | pattern | Today: ok. Phone: the browser's own file window | none | none | KP-110 | 36 |
| G10-S31 | Import file picker (system) | P17 | none (browser file dialog) | pattern | Today: ok. Phone: the browser's own file window | G10-P54 | none | none | 35 |
| G11-S8 | New B2C Invoice / Edit <number> | P6 | Save invoice (label kept) | X: Price, Paid and Qty boxes read back what they will save; '85,000' can no longer become 0 (G11-P61, BF-18) · OK: save result says 'saved and posted' or 'saved, not posted' in plain words (KP-119; for sales staff 'Accounts will post it', BF-22) | Today: breaks. Phone: full-screen sheet, lines as stacked cards | G11-P13, G11-P14, G11-P15, G11-P23, G11-P24, G11-P25, G11-P61 | BF-18 | KP-118, KP-119 | 17 (S3) |
| G11-S10 | Accounts Admin only | P24 | none | OK: says what is needed in business words (G11-P8, BF-54) | Today: ok. Phone: same, centred | G11-P8 | BF-54 | none | 41 |
| G11-S22 | Statement — <party name> | P13 | Download statement | OK: opens as a page with Back, or a sheet with Close (G11-P34) | Today: breaks. Phone: full-screen sheet with Close | G11-P34 | none | KP-113 | 37 |
| G13-S36 | Import <module> (step 1: Sample template / Choose file) | P14 | Choose file | X: the sample template and the file picker accept the same file type, said in words beside the button (G13-P1) | Today: ok. Phone: one step per screen, Back and Next at the bottom | G13-P1 | none | KP-141 | 47 (S3) |
| G13-S37 | Preview — <module title> | P14 | Import N row(s) (label kept) | OK: row-numbered error list and preview before writing kept (KP-141) | Today: risky. Phone: one step per screen, Back and Next at the bottom | G13-P41 | none | KP-141 | 47 |

### 1.9 How the keep list is kept

**In plain words.** Every one of the 172 keep items is restyled, never removed. The eight named in the request are spelled out first; for the rest the rule is the same: the behaviour, its words and its stored values stay exactly as they are; only the look changes, in the batch shown, and the tests named in KP keep passing. Where no test pins an item, the before and after pictures and a reviewer reading the diff hold it.

| Keep item | What must stay | Screens | Batch | How it is kept | Pinned by |
|---|---|---|---|---|---|
| KP-001 (named in the request) | Autosave drafts with restore: a new quotation is autosaved every 4 seconds when it changed and once more when the builder closes unsaved; the slot… | G03-S5, G03-S8, G03-S25, G04-S3 | 1, 5 | The autosave chip becomes a caption line, the restore offer an info banner, "Continue where you left off" an interactive card; Discard offers Undo. The 4-second cadence, the one slot, "never applied silently" and every pinned label stay. S1 adds a blocking choice before a new or duplicated quotation starts autosaving over a stored draft. | test/quotation_phase2_test.dart |
| KP-002 (named in the request) | Popup-guided quotation creation: 'New quotation' opens 'New quotation — what are you quoting?' (service cards with step counts computed from the… | G03-S3, G03-S4, G04-S1 | 1, 4 | Small dialog on a computer, full-screen sheet on a phone, service choices as choice cards. Same two questions, same step counts, "Create draft & open builder", cancelling opens nothing. | test/quotation_phase2_test.dart |
| KP-003 (named in the request) | Validity indicator: the step rail shows each step as valid, incomplete with the reason under its label, or still to do; the reasons are 'customer… | G03-S7 | 5 | The step rail shows done, incomplete with the reason under the label, or to do; horizontal from 980 px, a vertical list below. Display only; it never blocks moving between steps. | test/quotation_phase2_test.dart |
| KP-008 (named in the request) | PDF themes Premium and Simple: chosen per quotation on the last step ('Premium — 4-page magazine' / 'Simple — 1-page dense'), stored as 'premium'… | G03-S17 | 7 | Theme picker as choice cards on the last step. The Premium and Simple PDF designs are not touched. | test/d09_local_pdf_test.dart, test/document_theme_test.dart |
| KP-009 (named in the request) | Urdu/English pre-print language gate: the gate itself (showPrintLanguageDialog: 'Print language · پرنٹ کی زبان', 'Choose the language for this… | G03-S17, G03-S22, G04-S17 | 1, 7 | Language picker as choice cards; the pre-print gate (print_language.dart) and where it asks are not touched. | test/quotation_console_phase1_test.dart, test/quotation_adapter_test.dart |
| KP-017 (named in the request) | List KPI strip on Quotations: four tappable cards 'Drafts', 'Sent to customer', 'Confirmed', 'Follow-up needed' (rendered in capitals) that set… | G04-S2 | 1 | One KPI strip of four segments, each filtering the list and staying highlighted. Counts unchanged until BF-89 is answered. | test/quotation_phase2_test.dart |
| KP-018 (named in the request) | Per-row quotation actions: 'Open / Edit', 'Download PDF', 'Print PDF', 'Share on WhatsApp', 'Duplicate', plus 'More actions' (Preview PDF, Copy… | G04-S5, G04-S6 | 1 | All six actions one click from the row: "Open / Edit" as a secondary button, Download PDF, Print PDF, Share on WhatsApp and Duplicate as named icons, the rest under More. On a phone all are one tap from the card. PDF items disabled with the reason until a PDF is stored. | test/quotation_phase2_test.dart, test/quotation_pdf_actions_test.dart |
| KP-057 (named in the request) | Voucher picker: a searchable list of confirmed quotations and bookings ('<booking> › <quotation>') that fills the number; the typed number stays… | G04-S10 | 2 | A free searchable select whose rows show reference chips ("<booking> › <quotation> · <customer>"); a typed number stays as the fallback. | test/quotation_phase2_test.dart |
| KP-161 | Dark mode: top-bar toggle, saved in the browser ('mf.console.dark'), loaded before first paint, navy rail in both modes, reset when the console is… | G01-S17, G01-S18 | 9 | Finished with a full dark set built from the same roles as light (D2-Q1); toggle, storage key mf.console.dark and the navy rail kept. | no test: pictures and review |
| KP-004 | Save gate: 'Save quotation' (and Ctrl+S / Ctrl+Enter) works only when all five readiness checks pass, and the line 'To save, still needed: …' sits… | G03-S18, G03-S21 | 5, 7 | Restyled only; behaviour, words and stored values unchanged. | test/phase1_wizard_test.dart, test/quotation_phase2_test.dart |
| KP-005 | The quotation number is issued only by the server on save (MFLY-<TYPE>-<YEAR>-<NNNN>, bookings MFLY-BKG-YYYY-NNNN, vouchers MFLY-VCH-YYYY-NNNN);… | G03-S21, G03-S27, G04-S4 | 1, 5 | Restyled only; behaviour, words and stored values unchanged. | test/phase1_wizard_test.dart, test/quotation_adapter_test.dart |
| KP-006 | Staged save progress and results: 'Saving quotation…', 'Rendering PDF…', 'Storing in Drive…' with elapsed seconds; 'Saved. Quotation number:… | G03-S20, G03-S27 | 5, 7 | Restyled only; behaviour, words and stored values unchanged. | test/phase1_wizard_test.dart, test/quotation_console_phase1_test.dart |
| KP-007 | The 'Document' menu (Preview PDF, Print PDF, Download PDF, Save PDF to Drive, Preview voucher, Print voucher) plus visible 'Preview PDF' and 'Save… | G03-S22 | 7 | Restyled only; behaviour, words and stored values unchanged. | test/d09_local_pdf_test.dart, test/quotation_console_phase1_test.dart |
| KP-010 | Sample and preview marks are decided by the data: a quotation PDF with no number is a sample (isSample) and a voucher with no number is a preview… | G03-S22, G04-S17 | 1, 7 | Restyled only; behaviour, words and stored values unchanged. | test/d09_local_pdf_test.dart, test/quotation_console_phase1_test.dart, test/phase1_goldens_test.dart, test/quotation_adapter_test.dart |
| KP-011 | Reopening a saved quotation loads every field, with honest banners for not found, failed load and Sheets-only records. | G03-S9 | 5 | Restyled only; behaviour, words and stored values unchanged. | test/phase1_wizard_test.dart, test/quotation_adapter_test.dart |
| KP-012 | Rate lists: the four rate masters load in parallel; a failure for one kind leaves the others working and never blocks typing a line by hand;… | G03-S24, G03-S26, G04-S13, G04-S22 | 3, 5, 6 | Restyled only; behaviour, words and stored values unchanged. | test/phase1_goldens_test.dart, test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, tool/rules/quotationnative.test.mjs |
| KP-013 | Stable test handles in the builder: field keys per line ('visa-<n>-type', '-pax', '-rate', 'hotel-<n>-…', 'trn-<n>-…', 'svc-<n>-…'),… | G03-S10, G03-S11, G03-S12, G03-S13, G03-S14 | 6 | Restyled only; behaviour, words and stored values unchanged. | test/phase1_goldens_test.dart, test/phase1_wizard_test.dart, test/admin_redesign_golden_test.dart |
| KP-014 | Keyboard shortcuts: Ctrl+S save, Ctrl+Enter next or save, Ctrl+P print, Esc back (all obey the save gate). | G03-S5, G03-S21 | 5 | Restyled only; behaviour, words and stored values unchanged. | test/quotation_phase2_test.dart |
| KP-015 | Pricing math: on-screen totals, the PDF and the saved totals come from the same functions (liveQuotationPricing, QuotationPricing: gross, discount… | G03-S15, G03-S16 | 7 | Restyled only; behaviour, words and stored values unchanged. | test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, tool/rules/quotationadapter.test.mjs |
| KP-016 | Stored-PDF actions once a quotation has a number (Preview, Print, Download, WhatsApp, Copy link, Email); link rule: stored URL first, else the… | G03-S20, G04-S17 | 1, 7 | Restyled only; behaviour, words and stored values unchanged. | test/quotation_pdf_actions_test.dart |
| KP-019 | Duplicate rule: same content, no number, status Draft, payments cleared, 'prepared by' the viewer; a Sheets-only record refuses with 'was saved in… | G04-S5 | 1 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-020 | PDF status chip per row: 'PDF stored' / 'No PDF yet'. | G04-S5 | 1 | Restyled only; behaviour, words and stored values unchanged. | test/quotation_phase2_test.dart |
| KP-021 | Refresh keeps rows on screen while reloading (the bookings list reuses its data for 60 seconds, Refresh always re-reads); the list reloads after… | G04-S1, G04-S8 | 1, 2 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-022 | Role scope on the quotation list: the owner sees all quotations, staff see their own (by 'prepared by'). | G04-S1 | 1 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-023 | Quotation status colours are mapped onto the shared StatusTone grammar (decision written in the code). | G04-S1, G03-S19 | 1, 7 | Restyled only; behaviour, words and stored values unchanged. | test/console_states_test.dart, tool/build/check_contrast.mjs |
| KP-024 | Loading and error states on the quotation and bookings lists: delayed skeleton keyed 'console-table-skeleton', 'Could not load quotations' with… | G04-S1, G04-S8 | 1, 2 | Restyled only; behaviour, words and stored values unchanged. | test/quotation_console_phase1_test.dart, test/phase1_wizard_test.dart |
| KP-025 | Remembered table state 'admin.quotations' and 'admin.quotation.bookings' (search, sort, columns, page survive leaving the section). | G04-S1, G04-S8 | 1, 2 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-026 | Wire values: status, client type, discount type, basis and scope labels are sent to and read from the server; the type code is the number prefix;… | G03-S10, G03-S19, G04-S9 | 2, 6, 7 | Restyled only; behaviour, words and stored values unchanged. | test/d09_local_pdf_test.dart, test/phase1_goldens_test.dart |
| KP-027 | The quotation module is one entry with three tabs (list, bookings and vouchers, masters) sharing one adapter, given the signed-in viewer. | G03-S1 | 1 | Restyled only; behaviour, words and stored values unchanged. | test/admin_redesign_golden_test.dart |
| KP-028 | Document content sources: terms, included and excluded lists come from settings/docs (quotationTerms, quotationTermsUrdu, quotationIncluded,… | G11-S18 | 41 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-029 | Share text is amount-free (greeting, customer name, document kind and number, link); WhatsApp link rule (digits only, leading 0 becomes 92, no… | G04-S5, G04-S17 | 1 | Restyled only; behaviour, words and stored values unchanged. | test/quotation_pdf_actions_test.dart, tool/rules/quotationnative5.test.mjs |
| KP-030 | Line cards rebuild their text boxes with fresh keys whenever a draft is applied (restore, reopen, duplicate), so loaded values always show. | G03-S8, G03-S11 | 5, 6 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-031 | Golden images that pin today's look and need deliberate re-approval after a restyle: redesign-quotation-builder.png,… | G03-S5, G04-S1 | 1, 5 | Restyled only; behaviour, words and stored values unchanged. | test/admin_redesign_golden_test.dart, test/phase1_goldens_test.dart |
| KP-032 | Developer script that writes eight sample PDFs (Premium and Simple, quotation and voucher, English and Urdu). | G03-S17 | 7 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-033 | Booking CRM KPI strip: nine tappable tiles whose counts come from the same lens rules as the list (applyLens, BookingLens ids and labels). | G08-S2 | 19 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart, test/booking_lifecycle_test.dart |
| KP-034 | Deep search: one box finds a booking by PNR, supplier reference, supplier name, invoice or quotation number and any service field, through a… | G08-S4 | 19 | Restyled only; behaviour, words and stored values unchanged. | test/booking_crm_table_test.dart |
| KP-035 | Booking table: stable unique column ids, numeric sort keys, days-to-travel sorts by number with no date last; opens sorted by soonest travel;… | G08-S4 | 19 | Restyled only; behaviour, words and stored values unchanged. | test/booking_crm_table_test.dart |
| KP-036 | Per-row Open and the Quick view peek with its own Open button; booking alerts in the bell open the booking. | G08-S4, G08-S5 | 19 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart |
| KP-037 | 'Load older' widens the 300-booking window; CSV export of what is on screen. | G08-S4 | 19 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart |
| KP-038 | Write actions are hidden from view-only staff (bookings.update; canManage). | G08-S1, G08-S6 | 19, 20 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart |
| KP-039 | Booking reports: 'Reports' opens the drawer; preview, Excel and PDF are the same table; exports through the shared branded writers (report number… | G09-S13, G09-S14, G09-S15 | 23 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart, test/booking_costs_test.dart, test/booking_lifecycle_test.dart, test/booking_reports_test.dart |
| KP-040 | Report money rules: Selling = invoice revenue net of tax, cancelled invoices excluded; Outstanding = the invoice balance. | G09-S15 | 23 | Restyled only; behaviour, words and stored values unchanged. | test/booking_reports_outstanding_test.dart, test/booking_reports_test.dart, test/invoice_ledger_test.dart, test/invoice_table_test.dart |
| KP-041 | The booking detail posts nothing to the ledger; MONEY says its figures are 'read from the invoice and the ledger' and offers the invoice editor;… | G08-S9 | 20 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart, test/booking_costs_test.dart |
| KP-042 | A task cannot be marked 'Not required' without a reason. | G08-S12, G08-S13 | 20 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart |
| KP-043 | Deadlines are chosen with a date picker and carry a time-zone label. | G08-S19 | 22 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-044 | Cancelling needs bookings.cancel and records reason, penalty and refund owed; 'Mark refund paid' is the only control that ends the refund chase,… | G08-S8, G08-S16, G08-S17 | 20, 22 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-045 | A booking that no longer exists says so ('is not there any more') instead of spinning. | G08-S7 | 20 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart |
| KP-046 | The service form is drawn from the service spec; nights are counted from the dates, never typed; switching service keeps the answers both services… | G08-S18, G08-S22 | 22 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart |
| KP-047 | Cost and margin hidden unless Accounts or accounts.costing, and hidden cost is carried through an edit, never zeroed; Add booking never asks for… | G08-S18, G08-S20, G09-S11 | 21, 22 | Restyled only; behaviour, words and stored values unchanged. | test/booking_quick_add_widget_test.dart, test/booking_costs_test.dart |
| KP-048 | Add booking is one form and one write: 'Add booking', 'Customer name *', 'WhatsApp number', 'What was booked *', 'Selling price (PKR) *', 'Save &… | G08-S20 | 22 | Restyled only; behaviour, words and stored values unchanged. | test/booking_quick_add_widget_test.dart, test/booking_lens_test.dart, tool/rules/gateway.test.mjs |
| KP-049 | Lead conversion hands the booking form everything the lead knows (BookingPrefill.fromLead), keeps the lead id and request reference, and Add… | G08-S20, G12-S15 | 15, 22 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart |
| KP-050 | Booking number format MF-BKG-YYMMDD-NNNNN0, made once per save and used as the record id. | G08-S20 | 22 | Restyled only; behaviour, words and stored values unchanged. | test/doc_number_test.dart |
| KP-051 | The booking pop-up and Add booking cannot be closed by a click on the dimmed background (to be extended to the service, cancel and deadline dialogs). | G08-S6, G08-S20 | 20, 22 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-052 | Calendar: reachable from Booking CRM ('Calendar'); draws every booking the user may see, not the current filter; events only from… | G09-S6, G09-S9 | 19 | Restyled only; behaviour, words and stored values unchanged. | test/booking_calendar_test.dart, test/booking_lifecycle_test.dart |
| KP-053 | A new booking's service starts as 'On request', never 'Confirmed'; Confirmed needs a supplier reference to count. | G08-S18 | 22 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-054 | The customer's email is saved in lower case (the customer's My Account page matches on it). | G08-S20 | 22 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-055 | Booking documents are never deleted: uploading into a filled slot supersedes and keeps the old file; required slots come from each service's spec,… | G09-S1, G09-S2, G09-S3 | 21 | Restyled only; behaviour, words and stored values unchanged. | test/booking_documents_test.dart |
| KP-056 | The cost dialog accepts a negative amount as a refund or downward correction. | G09-S12 | 21 | Restyled only; behaviour, words and stored values unchanged. | test/booking_costs_test.dart |
| KP-058 | A quotation booking row's 'Issue voucher' fills the voucher form's quotation number and switches to the VOUCHERS tab; 'Open quotation' opens the… | G04-S8, G04-S9 | 2 | Restyled only; behaviour, words and stored values unchanged. | test/quotation_phase2_test.dart |
| KP-059 | Voucher money rule: vouchers are price-free. The quotation voucher is always requested with carriesAmounts: false and an amount refuses before any… | G04-S9 | 2 | Restyled only; behaviour, words and stored values unchanged. | test/phase1_goldens_test.dart, test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, test/document_theme_test.dart |
| KP-060 | Voucher error codes and messages are shown as received: voucher_amount_local, voucher_failed (console), voucher_refused, voucher_state_unknown… | G04-S9, G04-S19 | 2 | Restyled only; behaviour, words and stored values unchanged. | test/quotation_adapter_test.dart, tool/rules/quotationadapter.test.mjs |
| KP-061 | Seven voucher scopes FULL / HOTEL / TRANSPORT / ZIYARAT / VISA / FLIGHT / TOUR, sent as their label. | G04-S9 | 2 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/quotationnative2.test.mjs, tool/rules/quotationnative5.test.mjs |
| KP-062 | Procurement and Booking CRM vouchers: issue once, then the button shows the number and re-opens it ('Issue voucher' / 'Open voucher'); a 409 'not… | G04-S19, G05-S21, G06-S4, G08-S10 | 2, 20, 25 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/bookingvoucher.test.mjs |
| KP-063 | Finance voucher PDF: per-row download ('Download voucher PDF'), gated on 'export', still available on voided vouchers. | G04-S21 | 36 | Restyled only; behaviour, words and stored values unchanged. | test/voucher_pdf_button_test.dart |
| KP-064 | Desk KPI strip above the request list: 13 tiles computed from loaded requests and quotes, never stored. | G05-S3 | 24 | Restyled only; behaviour, words and stored values unchanged. | test/admin_menu_drawer_test.dart |
| KP-065 | Per-row request actions: row menu (retry customer message, send / re-send to vendors, internal costing PDF, communications log, delete) plus Open;… | G05-S6 | 24 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-066 | Request list: CSV and PDF export follow the active status chip, desk chip and search from one column definition; table state key 'desk-requests';… | G05-S4 | 24 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-067 | Permission gates pinned by tests: Diagnostics on procurement.manage; 'Central Leads' and 'Booking Data' on crm.edit; 'Need booking', 'Payment… | G05-S1, G05-S7, G05-S8 | 24, 34 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/apigates.test.mjs, tool/rules/gatewaycontract.test.mjs |
| KP-068 | Central Leads dialog with 'Send test row' (reports inline, disabled while running) and the complete submission view ('Everything submitted',… | G05-S7 | 34 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/centrallead.test.mjs |
| KP-069 | Diagnostics rows 'Vendor sheet privacy' / 'PUBLIC LINK on' and 'SYNC FAILING', a scrolling body and 'Copy report'. | G05-S10 | 34 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/sharing.test.mjs, tool/rules/vendorhealth.test.mjs |
| KP-070 | Send-to-vendors dialog: vendor preview, re-send warning, per-vendor result streamed live, and an honest 45-second stop that never says 'failed'… | G05-S13 | 28 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-071 | Delete request removes its documents in the same batch (owner only). | G05-S15 | 28 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-072 | Cancelling a request always asks first and states the effect on the customer's tracker. | G05-S20, G06-S2 | 27 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-073 | Approval confirmation names the supplier and price, shows selling price, cost, margin, difference from the cheapest and the cautions from the… | G05-S23, G06-S6 | 26 | Restyled only; behaviour, words and stored values unchanged. | test/fx_quote_cost_test.dart, test/pdf_gallery_test.dart |
| KP-074 | Private costing: approval writes cost and margin to hotelRequests/{id}/private/costing and the selling price on the request; the customer price is… | G06-S6 | 26 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/costingprivacy.test.mjs, tool/rules/vendorpull.test.mjs |
| KP-075 | Floating-screenshot notice on a quote ('floating-image' marker, 'Supplier pasted the screenshot FLOATING over the sheet…') and the extraction note… | G05-S25, G06-S8 | 26 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/driveattach.test.mjs, tool/rules/gateway.test.mjs, tool/rules/server.test.mjs |
| KP-076 | Desk PDFs: customer quotation from a quote (selling price only) and the WhatsApp-to-customer link; internal costing sheet from the row menu,… | G05-S6, G06-S8 | 24, 26 | Restyled only; behaviour, words and stored values unchanged. | test/pdf_gallery_test.dart |
| KP-077 | Request numbers: MF-REQ-YYYYMMDD-NNNN from nextRequestNumber, shown exactly as stored; test rows numbered TEST-<milliseconds>; the success message… | G05-S4, G05-S16 | 24, 25 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-078 | Request status words: the summary line, supplier and customer state labels, tones, ranks and the order of checks ('NO VENDOR MATCHED', 'HELD',… | G05-S4, G07-S9 | 24 | Restyled only; behaviour, words and stored values unchanged. | test/request_state_test.dart, tool/rules/gateway.test.mjs |
| KP-079 | 'Set final rate' writes the confirmed rate and the selling price together. | G05-S19 | 27 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/quotedoc.test.mjs |
| KP-080 | Create / Connect / Repair for the Central Leads and Booking Data registers stay single gateway calls (the server refuses a second press); the… | G05-S7, G05-S8, G05-S9 | 34 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/centrallead.test.mjs, tool/rules/gatewaycontract.test.mjs, tool/rules/apigates.test.mjs, tool/rules/bookingmirror.test.mjs |
| KP-081 | Row action 'Refresh this row in the vendor sheets (no messages sent)' (writes rowRepair: true) exists but is unreachable today; the redesign… | G05-S6 | 24 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-082 | The manual status chips never offer 'Sent to vendors', 'Waiting for vendor response' or 'Some vendors have replied'; only the system sets those. | G06-S1 | 25 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-083 | 'Need booking' / 'Payment received' result reports both legs separately: sheet updated and WhatsApp sent, or 'sheet updated, but WhatsApp did NOT… | G05-S22, G06-S5 | 27 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-084 | Read-status badge on each quote (extracted / reviewed / needs review / failed / off / removed / processing); saving the ticket form marks it reviewed. | G06-S8, G06-S11 | 26 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-085 | Vendor health: red 'SYNC FAILING' pill with the last error as tooltip, separate from Active; a failed sync records health and never touches… | G06-S13, G06-S26 | 30 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/vendorhealth.test.mjs, test/staff_list_timestamp_sweep_test.dart |
| KP-086 | Supplier sheet addresses are credentials: exports show only 'configured' / 'not configured'; supplier health never shows the sheet URL;… | G02-S27, G06-S13, G06-S16 | 30, 32 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/apigates.test.mjs, tool/rules/leadsheet.test.mjs, tool/rules/sharing.test.mjs |
| KP-087 | Delete-vendor confirmation explains the consequence and recommends switching Active off instead; turning OFF 'Include in auto fan-out' or 'Active… | G06-S15, G06-S22 | 30 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-088 | Double-press guards on Save in the vendor form and the hotel form. | G06-S18, G06-S24 | 30, 31 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-089 | Pinned gateway status strip in the vendor form: reserves its space so buttons never move, shows a spinner and a seconds counter while running ('s… | G06-S19 | 30 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/vendorhealth.test.mjs |
| KP-090 | 'Plan migration (dry run)' calls planMigration and reports 'DRY RUN — nothing was changed.'; the 7-minute message 'STILL RUNNING after seven… | G06-S12 | 30 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/vendorhealth.test.mjs, tool/rules/migratetab.test.mjs, tool/rules/headerplan.test.mjs, tool/rules/migrateexec.test.mjs |
| KP-091 | 'Create sheet' writes the sheet id into the form and the vendor record before sharing, so a second press cannot create a second sheet; the Sheet… | G06-S19 | 30 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-092 | The booking-sync panel says 'No sync failures recorded.' rather than showing nothing. | G06-S25 | 30 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-093 | Server rule: a vendor whose services list is empty matches no request ('NO VENDOR MATCHED'); the form's wording must follow this rule (see BF flag… | G06-S18 | 30 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/gateway.test.mjs |
| KP-094 | Status glossaries: the supplier and customer lists in the procurement settings keep every backend status as a quoted string; the customer tracker… | G07-S2 | 33 | Restyled only; behaviour, words and stored values unchanged. | tool/build/check_glossary.mjs |
| KP-095 | Settings dialogs: the hub opens child panels on the desk after closing itself; the vendor pipeline reloads its settings on every open so a stale… | G07-S1, G07-S3 | 33 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-096 | Credentials in the vendor pipeline: the sheet token is masked by default, revealed on purpose and copied without being shown; rotating asks first… | G07-S3, G07-S4 | 33 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/apigates.test.mjs, tool/rules/gateway.test.mjs |
| KP-097 | First-time warning before customer emails start; sheet and WhatsApp switches are separate per service, with template coverage shown beside the switch. | G07-S6 | 33 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-098 | New request form: 'Lead source', 'Campaign (optional)', 'Lead destination' with 'Register only' and routing {vendors: …}; calendar date pickers… | G07-S8 | 29 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/centrallead.test.mjs, tool/rules/fanout.test.mjs, tool/build/check_intake.mjs |
| KP-099 | Supplier WhatsApp templates: Test sends the chosen service; the preview comes from the server (no hard-coded sample); a just-saved template is… | G07-S10, G07-S11, G07-S12 | 53 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/wavariables.test.mjs, tool/rules/server.test.mjs |
| KP-100 | Gateway honesty: gateway calls answer with a job id and the console waits per action (default 90 seconds); a wait that runs out is 'Still running… | G04-S9, G05-S13, G06-S5 | 2, 27, 28 | Restyled only; behaviour, words and stored values unchanged. | test/quotation_console_phase1_test.dart, tool/rules/gateway.test.mjs, tool/rules/rules.test.mjs |
| KP-101 | Delivery tab: send-out records parsed with delivered / failed / not-configured counts; supplier health has six states including the neutral… | G02-S26, G02-S27 | 32 | Restyled only; behaviour, words and stored values unchanged. | test/delivery_test.dart, tool/rules/fanout.test.mjs, tool/rules/gateway.test.mjs |
| KP-102 | Finance Dashboard KPI strip (eight tiles) and the home screen's Accounts Pulse rule: 'Sales today' / 'Received today' count only live (approved,… | G02-S6, G10-S1, G10-S25 | 13, 39 | Restyled only; behaviour, words and stored values unchanged. | test/dashboard_and_aging_test.dart |
| KP-103 | File Costing totals readout 'Sell · Cost · Margin' for the current filter. | G10-S14 | 40 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-104 | Accounts numbering: vouchers docNumber('MF-VCH'), booking files docNumber('MF-FILE') with the existing number kept on edit, stable import numbers… | G10-S8, G10-S16 | 36, 40 | Restyled only; behaviour, words and stored values unchanged. | test/import_refund_test.dart, test/doc_number_test.dart |
| KP-105 | Tax split on booking import: sale posted net of tax plus a tax journal to Taxes Payable; both dated on the booking's date, not the import date. | G10-S15 | 40 | Restyled only; behaviour, words and stored values unchanged. | test/booking_tax_split_test.dart |
| KP-106 | Debit/credit mapping per voucher type (sale, receipt, bill, payment, expense, transfer, journal). | G10-S8 | 36 | Restyled only; behaviour, words and stored values unchanged. | test/dashboard_and_aging_test.dart, test/finance_math_test.dart, test/import_refund_test.dart |
| KP-107 | Currency rule: the PKR figure is filled from amount x rate and must pass fxAgreesPkr, the same check as the database rule; the voucher dialog… | G10-S8 | 36 | Restyled only; behaviour, words and stored values unchanged. | test/fintxn_currency_test.dart |
| KP-108 | Void keeps the voucher for the audit trail and asks first ('Void this voucher?'). | G10-S6 | 36 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-109 | Approval flow: entries by users without 'approve' post as PENDING and approvers see 'Approve entry'; a compound journal posts all lines in one… | G10-S5, G11-S25 | 36, 37 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/rules.test.mjs |
| KP-110 | Voucher attachments stored in finTxns/{id}/blob/main and fetched only when viewed. | G10-S7, G10-S30 | 36 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-111 | Party handling: search-as-you-type by name or phone; create a new customer or vendor from inside the voucher form and have it selected; typing… | G10-S8, G10-S28 | 35, 36 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/partymatch.test.mjs, test/parse_pkr_test.dart, tool/rules/docextract.test.mjs |
| KP-112 | CSV party import skips existing parties by phone then name and never re-applies an opening balance. | G10-S11 | 35 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-113 | Statement and report PDFs (Statement of Account, report PDFs, party statement 'PDF in new tab' / 'Download statement' with scope label, opening,… | G10-S13, G10-S23, G11-S21, G11-S22 | 35, 37, 39 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-114 | Delete booking file asks first with an honest explanation; account edit keeps fields the dialog does not show (parent, currency, notes). | G10-S17, G10-S19 | 40, 41 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-115 | Invoices & Receipts KPI strip: 'Outstanding', 'Collected (receipts)', 'Invoices'. | G11-S1 | 16 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-116 | Invoice table: per-row Open (row click) and quick-view peek; per-row 'Delete' with the ledger-consequence confirmation ('receivables and revenue… | G11-S1, G11-S2, G11-S3 | 16 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/b2cspeed.test.mjs, test/invoice_table_test.dart |
| KP-117 | Invoice document actions: Print / download PDF (design and theme unchanged), Excel export, Edit, 'Mark paid › receipt' (prints the receipt PDF… | G11-S4, G11-S5 | 16 | Restyled only; behaviour, words and stored values unchanged. | test/pdf_gallery_test.dart, test/invoice_ledger_test.dart |
| KP-118 | New invoices are B2C with no chooser; historical B2B documents still render ('B2B — Travel Agent'). | G11-S8 | 17 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/b2cspeed.test.mjs |
| KP-119 | Invoice save result says plainly whether it was 'saved and posted to the ledger' or 'SAVED, but NOT posted to the ledger'. | G11-S8 | 17 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-120 | Tax posting repair: a dry run ('Check what would change') before a confirmed re-post, naming skipped invoices. | G11-S16, G11-S17 | 41 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-121 | Document Branding fields feed every PDF (invoice, receipt, statement, quotation, server-sent quotation); PDF layouts and the Premium / Simple… | G11-S18 | 41 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-122 | Visa CSV import skips rows whose reference is already in the ledger and derives a stable reference per row. | G11-S23, G11-S24 | 37 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-123 | Reconciliation ticks are saved on each voucher, so an accountant can stop and resume. | G11-S28 | 38 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-124 | Leads KPI strip: Today's leads, New / untouched, Follow-ups due, Converted, Lost, Payment pending. | G12-S2 | 14 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-125 | Per-row Open (full lead) and quick-view peek in the leads table; Excel and PDF export with 19 columns including Reference and Value (PDF through… | G12-S4 | 14 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-126 | Convert to booking refuses a second booking for the same lead (bookingForLead) and opens the full form prefilled. | G12-S15 | 15 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart |
| KP-127 | Attribution panel 'WHERE THIS LEAD CAME FROM' with the source shown in words (sourceLabel). | G12-S12 | 15 | Restyled only; behaviour, words and stored values unchanged. | test/attribution_labels_test.dart |
| KP-128 | Bulk delete confirmation that counts inquiries and bookings and warns about passport/CNIC documents; source guards on 'Load older leads', the 250… | G12-S9 | 14 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/b2cspeed.test.mjs |
| KP-129 | The notes box clears only after the note is saved; the New Lead dialog stays open on a failed save; bulk 'Set status' skips booking leads the… | G12-S8, G12-S10, G12-S12 | 14, 15 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-130 | Campaign draft and publish are separate, and Publish asks first naming the campaign and dates; Save is acknowledged by the server (bounded write,… | G12-S21, G12-S22, G12-S23, G12-S24 | 48, 49 | Restyled only; behaviour, words and stored values unchanged. | test/campaign_service_key_test.dart, test/campaign_content_keys_test.dart |
| KP-131 | Campaign index and seed guards: Save adds the slug to doc('_index'); the list ignores '_index'; the Saudi seed writes its routing record with merge. | G12-S20 | 48 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/rules.test.mjs |
| KP-132 | Lead performance and CRM Insights arithmetic: pipeline, won and lost PKR, ranking by money, campaign and source as separate tables; the screen… | G02-S8, G02-S17, G02-S18 | 13, 18 | Restyled only; behaviour, words and stored values unchanged. | test/marketing_perf_test.dart |
| KP-133 | Dashboard lead figures and the activity feed are narrowed to the user's own department unless owner or Accounts. | G02-S1 | 13 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-134 | Follow-up reminders are sent once per console session when the lead list first loads. | G01-S12 | 9 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-135 | Per-row 'Download PDF' of the package brochure and 'Fare sheet PDF' of a group ticket (designs unchanged). | G13-S2, G13-S7 | 42, 43 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-136 | Group Tickets KPI strip (Active groups, Seats available, Filling fast, Sold out) counts all tickets, while the list count follows the filters. | G13-S6 | 43 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-137 | Group ticket cost price hidden from non-cost users in the list, editor, Excel and PDF export (export columns mirror each other). | G13-S7, G13-S8 | 43 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-138 | Group status follows seats: 0 seats = Sold Out; Closed stays manual. | G13-S8 | 43 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-139 | Packages: 'Save with no price?' guard before a package goes public at PKR 0 and the 'not a number' price check; the editor cannot be closed by… | G13-S3, G13-S5 | 42 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-140 | Confirmation before deleting packages, group tickets, services and rates, content items, and before resetting a visa; content and service dialogs… | G13-S4, G13-S9, G13-S15, G13-S18, G13-S34 | 42, 43, 44, 45, 46 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-141 | Import flow: sample template, required-column check, per-row error list with row numbers, preview before writing, only valid rows imported. | G13-S36, G13-S37 | 47 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-142 | Visa address (slug) cannot change after creation; visas override built-ins by slug. | G13-S17 | 45 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-143 | Row action gates follow the database rule keys: packages.publish for Show / Hide, packages.delete and groupTickets.delete for Delete. | G13-S2, G13-S7 | 42, 43 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/rules.test.mjs |
| KP-144 | Import website content is idempotent: each collection is seeded only while it is empty, so real data is never overwritten. | G13-S1 | 42 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-145 | Permission prerequisites ticked automatically and enforced again at save (withPermPrerequisites); permsConfigured: true written on every save so… | G14-S6 | 50 | Restyled only; behaviour, words and stored values unchanged. | test/permission_prereq_test.dart, test/booking_costs_test.dart, test/permissions_test.dart |
| KP-146 | Staff mobile number normalised to +92 form and the WhatsApp-verified flag forced off without a valid number; password-reset success claimed only… | G14-S6 | 50 | Restyled only; behaviour, words and stored values unchanged. | test/phone_test.dart |
| KP-147 | Owner's 'Notification events' matrix: untouched events follow the built-in default (only changes stored); In-app is always ticked; Settings opens… | G01-S23, G07-S18 | 51 | Restyled only; behaviour, words and stored values unchanged. | test/notify_events_test.dart |
| KP-148 | My notifications: a person can only switch a channel off for themselves; ticks the owner disabled are greyed, not ignored; in-app can never be… | G01-S20, G07-S19 | 12 | Restyled only; behaviour, words and stored values unchanged. | test/notify_events_test.dart, tool/rules/apigates.test.mjs |
| KP-149 | Settings: the muted-events banner and 'MUTED' / 'on' chip labels; Marketing & Tracking save reported only after reading the values back from the… | G14-S13, G14-S14 | 51 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-150 | Email & AI: credentials go to write-only vault records and the password and key boxes are cleared after save; 'Send test email' shows its result… | G14-S18, G14-S19 | 52 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/configreport.test.mjs, tool/rules/rules.test.mjs |
| KP-151 | Google Sheets lead import: 'Sync now' asks the server first and uses the browser importer only as a fallback; row 'Test connection' dry run;… | G14-S21, G14-S22 | 54 | Restyled only; behaviour, words and stored values unchanged. | tool/rules/apigates.test.mjs, tool/rules/leadsync.test.mjs |
| KP-152 | Staff WhatsApp templates: 'Reset all to defaults' asks first; live WhatsApp-style preview beside each editor; the default messages keep their… | G07-S14, G07-S15 | 53 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-153 | Twilio / WhatsApp setup: credential boxes never pre-filled; changing the sending number shows old and new and asks first; a blank sender keeps the… | G07-S16, G07-S17 | 52 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-154 | System Logs: read-only, newest first (limit 120); loading, denied and empty shown differently; rows kept while refreshing; 'Failures only' filter… | G02-S21, G02-S22, G02-S23, G02-S24, G02-S25 | 55 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-155 | Sidebar: order, labels and gates of the 36 sections (plus 'Quotations' after 'Dashboard'); the rail receives only the already-filtered list; the… | G01-S13 | 10 | Restyled only; behaviour, words and stored values unchanged. | test/booking_lens_test.dart, tool/build/check_owner_docs.mjs, tool/rules/b2cspeed.test.mjs |
| KP-156 | Sidebar source pins: 'if (inGroup.isEmpty) continue;', the item label as tooltip, the department label, 'Pre-filtered, permission-visible… | G01-S13, G01-S16 | 10 | Restyled only; behaviour, words and stored values unchanged. | test/console_states_test.dart |
| KP-157 | Menu icon at 960 px wide opens the drawer. | G01-S15 | 10 | Restyled only; behaviour, words and stored values unchanged. | test/admin_menu_drawer_test.dart |
| KP-158 | Sign-in: never reveals whether an email exists (one message for wrong password and unknown account; 'If an account exists…' reset wording);… | G01-S6 | 8 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-159 | Forced password change before the console opens while mustChangePassword is true; the flag is cleared on success. | G01-S8 | 8 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-160 | 'Connecting' screen retries with a widening gap; three access states: still checking (spinner), could not check (retry), confirmed no access (sign… | G01-S4, G01-S9, G01-S10, G01-S11 | 8 | Restyled only; behaviour, words and stored values unchanged. | test/staff_gate_test.dart |
| KP-162 | Notification bell with unread count; Notifications dialog with 'Unread' and group filters, 'Mark all read', the loud pill only on unread urgent /… | G01-S17, G01-S19 | 9, 12 | Restyled only; behaviour, words and stored values unchanged. | test/notify_events_test.dart |
| KP-163 | Connection banner: a write probe every 120 seconds, three strikes before the alarm, clears on the first success, 'Reload now'. | G01-S21, G02-S20 | 9 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-164 | The console code loads only when /admin is opened, in its own theme and error boundary; part of how the bundle budget (1,050,000 bytes brotli) is met. | G01-S1, G01-S2 | 8 | Restyled only; behaviour, words and stored values unchanged. | tool/build/check_bundle_size.mjs |
| KP-165 | Build guards that apply to any change in the console: check_glyphs (single chevron U+203A, never U+2192), check_toolbars (a Row with a Flexible;… | G01-S12 | 9 | Restyled only; behaviour, words and stored values unchanged. | tool/build/check_glyphs.mjs, tool/build/check_toolbars.mjs, tool/build/check_contrast.mjs, tool/build/check_motion.mjs, tool/build/check_package_consistency.mjs, tool/build/check_density.mjs, tool/build/check_dialog_actions.mjs, tool/build/check_sharing.mjs |
| KP-166 | Rail contrast contract: navigation text, icon and group colours measured against the rail gradient's lightest stop and kept AA. | G01-S13 | 10 | Restyled only; behaviour, words and stored values unchanged. | tool/build/check_contrast.mjs |
| KP-167 | The server serves the console only at the exact path /admin and redirects the admin host's root there; any per-section address must stay on /admin… | G01-S12 | 9 | Restyled only; behaviour, words and stored values unchanged. | tool/build/check_spa_fallback.mjs |
| KP-168 | Golden test constructors: AdminSidebar and AdminTopBar with their current parameters and kAdminNavItems; DashboardSectionHeader, DashboardKpiCard… | G01-S13, G01-S17, G02-S11, G02-S12, G02-S13 | 0.3, 9, 10 | Restyled only; behaviour, words and stored values unchanged. | test/admin_redesign_golden_test.dart |
| KP-169 | dialogWidth keeps every dialog inside the viewport. | G01-S22 | 0.3 | Restyled only; behaviour, words and stored values unchanged. | test/console_states_test.dart |
| KP-170 | AsyncSection: loading skeleton 'console-skeleton', 'Could not load <what>' and 'Try again'. | G01-S22 | 0.3 | Restyled only; behaviour, words and stored values unchanged. | test/console_states_test.dart |
| KP-171 | Dashboard KPI strip (Leads Pulse, Pipeline & Payments tiles; 5/4/3/2 columns by pane width, measured on the content pane); department pulses gated… | G02-S3, G02-S4, G02-S5, G02-S30 | 13 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |
| KP-172 | Money and date shapes: rs() gives 'Rs 45,000' and '(Rs 45,000)' for negatives; dayOf gives '21 Oct 2026'. | G01-S22, G02-S11 | 0.3 | Restyled only; behaviour, words and stored values unchanged. | no test: pictures and review |

## 2. Delivery batches

### 2.0 What every batch does

**In plain words.** A batch is one screen or one flow, small enough to be photographed, checked and undone on its own. It is called done only when every check below is green, and its before and after pictures and its one-line changelog are ready for you to look at on a phone.

**The standard checks** (every batch; the list in the JSON repeats it per batch):
1. `flutter analyze` with no issues.
2. `flutter test --exclude-tags golden` with every test passing (today 1,318 pass; the 13 golden failures are excluded by the pipeline, BL).
3. The five source guards: `check_glyphs` (every character in both Montserrat and Nunito; "›" U+203A, never the arrow U+2192), `check_toolbars` (no Row with a Spacer and two fixed-width buttons), `check_contrast`, `check_motion`, `check_package_consistency`.
4. The other pipeline checks, because a batch must be green both in the Coolify image and in the GitHub pipeline (GR item 2): `check_density`, `check_dialog_actions`, `check_glossary`, `check_vouchers`, `check_deadfields`, `check_owner_docs`, `check_campaign_fields`, `check_sharing`, `check_intake`, `check_indexes`, and the 16 `tool/rules/*.test.mjs` rigs that read console source.
5. Routes parity and SPA fallback: `check_routes_parity`, `check_spa_fallback` (no route is added; the console stays at `/admin`).
6. The release build: `flutter build web --release --no-web-resources-cdn`.
7. Size: `precompress.mjs` then `check_bundle_size.mjs`. The first-loaded file `main.dart.js.br` may not grow past today's 1,007,011 bytes (budget 1,050,000: "trim, never raise"); the console's own part (today 394,518 bytes) is measured and written in the changelog, and held to its budget once D2-Q3 is approved.
8. Before and after pictures from `tool/shots/admin_console_shot_test.dart` at 1440x900 and 390x844, light and dark, for every screen in scope.
9. A look by eye at 390 px: no overflow, no sideways page scroll, the main button within reach. The toolbar and dialog guards read text and cannot see custom parts (GR item 6), so this step is not optional.

**Tests first, then pixels.** Before a file is touched, the strings the `tool/rules` rigs and the tests read from it are listed (GR item 13); a v2 part always renders the Material widget the tests look for (D2 §3.0), so tests change only where words change on purpose, in the same commit.

**Changelog.** One sentence per batch in business words, written below and in the JSON, plus the measured size of both bundles. No file names in the owner's version.

**Rollback.** Each batch is one branch and one merge commit. None of them changes a stored value, a gateway action or payload, a number format or a price, so reverting the merge restores today's screens exactly. Batches that rewrite the owner's two instruction documents or re-point test pins revert those in the same commit. Reverting a safety batch brings its silent fault back, which the changelog says.

**Risk scale.** *Low*: a small read-only or rarely used screen, no pinned tests in the way. *Medium*: a daily screen or many pinned labels, but no write path changes. *High*: a screen where money, numbers or a chain of server calls are triggered, or many tests and rigs read the file; these get the closest reading and a second reviewer.

**Order, and why.** Highest use and reuse first (D2 §4.3): the quotations list, bookings and vouchers and the builder carry most of the keep list and two blockers. The frame and sidebar follow, because Home's tiles and every Related link need addresses (D1 §2.7). The two largest bespoke areas (Accounts and the Procurement Desk) come once the parts are proven on simpler screens; Setup is last because it is set once and used rarely.

### 2.1 The order at a glance

| Batch | What | Screens | Risk | Must be answered first | Plain-language changelog |
|---|---|---|---|---|---|
| 0.1 | Screenshot harness, before pictures and housekeeping | 0 | low | D3-Q2, D3-Q3 | Nothing you can see changes. We set up the camera that photographs every console screen at computer and phone width, take the "before" pictures, and tidy unused code. |
| 0.2 | Colours, type and the console theme (light and dark) | 8 | medium | D2-Q1, D2-Q2 | Every button, box, tab, menu and message in the console takes the new calm navy-and-white look at once. Dark mode keeps its shapes instead of switching to a different kit. |
| 0.3 | Shared parts upgraded in place | 6 | medium | none | Lists scroll to their last row with the headings fixed on top, statuses become plain words in soft colours, every list has a designed loading, empty and error state, and the figures above lists become one strip you can tap. |
| 0.4 | New shared parts | 0 | low | none | Nothing changes on screen yet. The new buttons, boxes, money box, date box, side panels, messages, tabs and the reference chip are built and tested on their own, ready for each screen. |
| S1 | Safety repairs: quotations | 8 | medium | held items: BF-01 | Quotation and booking lists scroll to every row; the builder asks before you leave unsaved work; a new or duplicated quotation can no longer silently replace your unfinished draft; the save result shows on every step; vouchers you issued stay listed. |
| S2 | Safety repairs: bookings and enquiries | 8 | medium | held items: D3-Q6, BF-116 | Booking and enquiry changes no longer vanish without a word: each save waits, then says "Saved" or why not. A refund or price typed with a comma is no longer stored as 0. Uploaded PDFs open. Removing a cost line asks first. |
| S3 | Safety repairs: money boxes and silent switches in accounts and the website catalogue | 12 | medium | held items: D3-Q6, D3-Q7 | Invoices, tax, cost lines, website rates and group fares can no longer save "85,000" as 0. The cash or bank box shows the account that will really be used. Show/hide switches and package saves say whether they worked. |
| S4 | Safety repairs: supplier requests | 6 | high | held items: D3-Q6, BF-19, BF-142 | Margins and currency rates can no longer be saved as 0 or deleted by a typo or a slow connection; the final rate is read back before saving; an approval that half-failed now says which step failed; editing a supplier stops claiming a rule the server does not follow. |
| S5 | Safety repairs: sign-in and staff | 4 | low | held items: D3-Q5 | A new staff member stuck on "Could not check your access" can sign out; a failed staff save says what failed and what was already done; re-creating a login no longer shows a password that does not work; editing a paused sheet connection no longer switches it on. |
| 1 | Quotations list | 9 | medium | D3-Q4 | The quotations list gets one clear "New quotation" button, a tappable strip of four counts, one search box, quieter row buttons and cards on a phone. Every row action you use today is still one click away. |
| 2 | Quotations › Bookings and vouchers | 7 | high | none | Confirmed bookings and vouchers become one list with a "Vouchers issued" filter. Issuing a voucher asks first, shows its progress, and names the number it took. The voucher picker keeps working as today. |
| 3 | Quotations › Rates | 6 | low | none | The rate lists become plain read-only tables that say the workbook is where rates change; people who cannot use them no longer see the tab. |
| 4 | New quotation: the guided popup | 2 | low | none | The "what are you quoting?" popup keeps its two questions, shows its choices as clear cards, and fills the whole screen on a phone. |
| 5 | Quotation builder: frame, autosave and save result | 9 | high | none | The builder keeps its steps, its autosave and its checklist. New: it has its own address, it shows the save result at the top on every step, and it never closes on unsaved work without asking. |
| 6 | Quotation builder: line steps | 6 | high | none | Hotel, visa, transport, flight and tour lines get labelled boxes that read back the amount they will save, and a searchable rate picker. Prices are worked out exactly as today. |
| 7 | Quotation builder: price, payments, PDF and status | 7 | high | none | The last steps get a clear price summary, a payments list labelled for what it is, theme and language as clear choices (the PDF designs and the language question do not change), and a status change that says when it creates a booking number. |
| 8 | Front door: opening, sign-in, first login, access | 11 | medium | none | Opening the console shows one calm launch screen. Every problem before the console opens is one plain sentence with Sign out beside it. New staff are told what to do instead of "connection problem". |
| 9 | Console frame: addresses, top bar, account menu, leave check | 6 | high | N2 | Every page now has its own web address: refresh, the browser's Back button and links sent to colleagues work. The top bar shows the page name in full on a phone. Your account menu gains Change password and My notifications. The console asks before it throws away unsaved typing. |
| 10 | Sidebar: five groups | 4 | medium | N1 | The long sidebar becomes five folding groups named for the work (Sales, Operations, Website, Accounts, Setup). Nobody gains or loses a section. |
| 11 | Find, pinned and recent | 0 | medium | none | One search box in the top bar (or Ctrl+K) finds a customer, phone number, PNR or any quotation, booking, invoice or voucher number you are allowed to see, and remembers your recent records. |
| 12 | Alerts and My notifications | 3 | medium | none | The bell opens a live panel; every alert about a record has "Open". Loading, failure and "no alerts" look different. |
| 13 | Home | 11 | medium | none | Home opens with "Needs you today" for your role. Every tile and row opens the list it counts. Nothing shows "Rs 0" while it is still loading. |
| 14 | Enquiries list | 11 | medium | N1 | The enquiries list gets one main button, a tappable strip of counts, one search, and cards on a phone. Bulk actions and the delete warning about passport scans stay. |
| 15 | Enquiry record | 7 | high | none | An enquiry opens as its own page. Each change saves in place and says "Saved" or why not. "Create quotation" starts a quotation with the customer already filled in. |
| 16 | Invoices and receipts | 7 | high | none | The invoice list and invoice page get one search, one export, amounts right-aligned, and the dangerous actions moved to the bottom of "More". "Mark paid › receipt" says it takes the full balance. |
| 17 | Invoice form | 1 | high | none | The invoice form reads back every amount before saving and says plainly whether the invoice was posted to the books. |
| 18 | Sales reports | 4 | low | none | Sales reports become readable tables with the period on top, and every figure says what it counts. |
| 19 | Bookings list and calendar | 10 | medium | none | The bookings list keeps its nine tappable tiles and deep search; older bookings are always reachable with "Load older"; on a phone the list is cards and the calendar opens on a day list. |
| 20 | Booking record | 11 | high | none | A booking opens as its own page with its quotation, invoice and voucher linked at the top, and one main button for the next step. Dangerous actions move away from Close. |
| 21 | Booking documents and costs | 7 | medium | none | Documents show every earlier version and open in a new tab; costs say what removing a line will do and ask first. |
| 22 | Booking forms: add booking, service, cancel, deadline | 6 | high | none | Adding a booking or a service, and cancelling one, use clear forms whose amount boxes read back what they will save and that stay open until the save has really happened. |
| 23 | Booking reports | 3 | low | none | Booking reports open as pages with their dates and one export, and say when they count only the newest bookings. |
| 24 | Supplier requests list | 7 | high | none | The supplier requests page can scroll again on a phone, has one search box, keeps its 13 counts, and gains a "Next step" column so you can see what each request is waiting for. |
| 25 | Supplier request record | 7 | high | none | A request opens as its own page with a stage strip and one main button that always names the next step. Attachments, PDFs included, open. |
| 26 | Supplier quotes and approval | 11 | high | BF-10 | Approving a quote lists every message it will send before it sends them, runs once, and then reports each step's result. |
| 27 | Hold, issue, final rate, cancel | 5 | high | BF-17 | "Ask to hold", "Payment received" and "Set final rate" show their progress in seconds, cannot be pressed twice, and report each leg; cancelling says what happens to suppliers and the bill. |
| 28 | Sending to suppliers, messages log, delete | 3 | medium | none | Sending to suppliers shows who received it and why anyone was held; the messages log reads as a timeline. |
| 29 | New request | 1 | medium | none | The new request form promises only what its switches will do and ends on the same delivery result as sending to suppliers. |
| 30 | Suppliers | 13 | high | none | The suppliers tab becomes a clear list with health shown as a word; editing a supplier keeps its sync history and says truthfully who will hear about which requests. |
| 31 | Hotels | 2 | low | none | Hotels get search and a row menu; loading no longer looks like "no hotels". |
| 32 | Delivery | 4 | medium | none | "Did it go out?" per supplier is shown in words; every row opens the request or the supplier it is about. |
| 33 | Procurement settings | 7 | high | none | The procurement settings become one page with sections and an address, and never open as a blank form when they could not be read. |
| 34 | Registers, diagnostics, margins and currency | 6 | high | BF-19 | Margins and currency rates wait for their stored values before they can be saved, and every box reads back what it will save. |
| 35 | Customer and supplier accounts | 7 | medium | none | Customer and supplier accounts become searchable lists with one "New" button; each party opens its ledger and statement. |
| 36 | Record a transaction and accounting entries | 9 | high | none | Saving an accounting entry now shows its reference ("Saved as MF-VCH-…") inside the form; approving is a confirmed, reported action; the register is called "Accounting entries" so "voucher" keeps its travel meaning. |
| 37 | Statements and journal | 7 | medium | none | Statements open as pages with a Close or Back, and say which departments they include; a journal waiting for approval is never called "posted". |
| 38 | Bank and cash, matching the bank statement | 2 | medium | none | Bank and cash shows its accounts clearly; matching a bank statement shows the difference with its sign and says when a tick was refused. |
| 39 | Money overview and reports | 7 | medium | none | Every figure on the money overview opens the list behind it, and every report opens as a page with its dates and a Refresh; nothing shows empty books while it is still loading. |
| 40 | Booking file profit and package costs | 6 | medium | none | Booking files get search; "From booking" shows its progress; a cost line typed with a comma is never dropped. |
| 41 | Accounts setup: chart of accounts, tax and charges, document wording, finance permissions | 12 | high | none | The four set-once accounts screens move under Setup, say who may change them, and their number boxes read back what they will save. |
| 42 | Packages | 6 | medium | none | Packages get one main button, cards on a phone, and saves that say whether they worked. Until BF-123 is answered the editors say "Saved" and drop every "live now" claim, because nothing saved here reaches mavensflytravel.com today (FD F1). |
| 43 | Group fares | 4 | medium | none | Group fares get clear price and seat boxes and a show/hide switch that reports its result. |
| 44 | Price list | 6 | medium | none | The price list becomes a clear three-level list (category › service › rate) with named buttons. |
| 45 | Visas | 3 | low | none | Visas get a confirmation before one visa replaces another, and Reset says when it deletes. |
| 46 | Website content | 17 | medium | none | Website content's ten tabs are grouped into a few clear sub-pages, each list with one "Add" button and switches that report their result. |
| 47 | Import from a file | 2 | low | none | Importing from a file says which file type it accepts, and the sample template matches it. |
| 48 | Campaign pages: list and cards | 5 | medium | none | Campaign cards name their buttons in words; the "Create Saudi Promo campaign" button no longer appears on a merely filtered list. |
| 49 | Campaign page editor | 6 | high | none | The campaign editor becomes a full-height panel with sections, asks before throwing away typing, and says which changes go live at once. |
| 50 | Staff and access | 7 | high | none | Adding a staff member becomes one guided sequence that shows exactly what was created; suspending and deleting ask first and say what happens. |
| 51 | Settings and notification rules | 10 | high | none | Settings split into clear sub-pages that cannot save blanks over real settings; each WhatsApp event is switched in one place. |
| 52 | WhatsApp, email and AI connections | 7 | medium | none | Each connection card has one Save and a "Send test" beside it; credential boxes are never pre-filled. |
| 53 | Message templates (staff and supplier) | 6 | medium | none | Staff and supplier message templates get one sticky Save, named buttons (including the one that sends a real WhatsApp) and a preview beside each. |
| 54 | Lead sheets | 7 | medium | none | Connecting a lead sheet becomes one guided sequence: link › map columns › test › switch on, each step showing its result. |
| 55 | Activity log | 5 | low | none | The activity log becomes the one place to check whether a message went out, with a status word per row and a link to its record. |
| 56 | Trim and lower the budgets | 0 | low | none | Nothing changes on screen. Old code is deleted and the size limits are lowered to the new measurements. |

### 2.2 Each batch in detail

For each batch: what it covers, what it resolves, its risk, the keep-list items with the test files that pin them (from KP), what is checked beyond the standard list, the owner decisions (in bold when the batch must wait for the answer), the changelog line and how to undo it.

#### Batch 0.1 · Screenshot harness, before pictures and housekeeping

- **Scope:** no screen redesigned.
- **Risk:** low.
- **Checked before it is called done:** the standard list (section 2.0) plus: harness runs and writes docs/admin-redesign/screenshots/before/ (at least 222 images: 37 sections x 2 widths x 3 states) without a screen throwing; check_density passes after the one-line marker on quotation_new_flow.dart:139 (BL, commit f99db3c); tool/rules/ required strings extracted for every file the plan will touch (admin_hotel_desk.dart is read by 13 rigs); unused AdminColors/AdminSpacing/AdminRadius/AdminShadow/AdminType, AppMeter, MoneyText, ResponsivePage deleted with no analyzer issue.
- **Owner decisions:** none; other questions: **D3-Q2**, **D3-Q3**, D2-Q3. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Note:** GR §4.6 Route A for the 36 sections that render offline; Route C (emulator + tool/demo/admin-shot.mjs) or small injection seams for Settings, Booking detail, Lead documents, the campaign routing panel, procurement sub-dialogs, the lockout screen and the sign-in form (D3-Q3). Populated pictures wait for the sample-data convention (D3-Q2).
- **Changelog line:** Nothing you can see changes. We set up the camera that photographs every console screen at computer and phone width, take the "before" pictures, and tidy unused code.
- **Rollback:** Revert the commit. The harness lives in tool/shots/ (outside test/ and outside the app), so removing it changes nothing staff see.

#### Batch 0.2 · Colours, type and the console theme (light and dark)

- **Scope:** G03-S23, G07-S20, G08-S23, G10-S26, G10-S27, G11-S29, G11-S30, G12-S29.
- **Risk:** medium.
- **Checked before it is called done:** the standard list (section 2.0) plus: console_theme_test re-pointed in the same commit, values changed only where intended; check_contrast measures every new colour pair (D2-Q2 route); no change to lib/core/design/tokens.dart or typography.dart unless D2-Q2 (a) is approved.
- **Owner decisions:** none; other questions: **D2-Q1**, **D2-Q2**. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Every button, box, tab, menu and message in the console takes the new calm navy-and-white look at once. Dark mode keeps its shapes instead of switching to a different kit.
- **Rollback:** Revert the commit: the theme is one file wired at the console root (admin_dashboard.dart), and the router's AppTheme.console is untouched until batch 56.

#### Batch 0.3 · Shared parts upgraded in place

- **Scope:** G01-S22, G02-S11, G02-S12, G02-S13, G02-S14, G02-S15. Also touches: G04-S1, G04-S8, G08-S4, G11-S1, G12-S4, G05-S4.
- **Resolves:** G02-P4, G02-P5, G02-P6.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-002, KP-021, KP-022, KP-023, KP-024, KP-025, KP-031, KP-034, KP-035, KP-036, KP-037, KP-058, KP-066, KP-077, KP-078, KP-115, KP-116, KP-125, KP-168, KP-169, KP-170, KP-172. Tests: test/quotation_phase2_test.dart, test/console_states_test.dart, tool/build/check_contrast.mjs, test/quotation_console_phase1_test.dart, test/phase1_wizard_test.dart, test/admin_redesign_golden_test.dart, test/phase1_goldens_test.dart, test/booking_crm_table_test.dart, test/booking_lens_test.dart, test/request_state_test.dart, tool/rules/gateway.test.mjs, tool/rules/b2cspeed.test.mjs, test/invoice_table_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: app_table_widget_test, booking_crm_table_test, invoice_table_test, console_states_test pass unchanged except deliberate word changes; golden constructors (DashboardPanel, DashboardKpiCard, DashboardSectionHeader, SectionToolbar) still compile (KP-168).
- **Owner decisions:** none; other questions: D2-Q4. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Lists scroll to their last row with the headings fixed on top, statuses become plain words in soft colours, every list has a designed loading, empty and error state, and the figures above lists become one strip you can tap.
- **Rollback:** Revert the commit: each part keeps its old constructor as a thin wrapper, so screens did not change; the revert restores the old parts.

#### Batch 0.4 · New shared parts

- **Scope:** no screen redesigned.
- **Risk:** low.
- **Checked before it is called done:** the standard list (section 2.0) plus: widget tests per part at 1440 and 390 px; unit tests for the money box reading table (what each typed form saves) and the status word maps.
- **Owner decisions:** BF-18, BF-19, BF-20, BF-104, BF-136; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Nothing changes on screen yet. The new buttons, boxes, money box, date box, side panels, messages, tabs and the reference chip are built and tested on their own, ready for each screen.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch S1 · Safety repairs: quotations

- **Scope:** G03-S5, G03-S8, G03-S16, G03-S21, G04-S1, G04-S5, G04-S8, G04-S11 (problems G04-P1, G04-P2, G03-P4, G03-P3, G04-P5, G03-P2, G03-P1, G04-P29; detail in section 3).
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-001, KP-002, KP-004, KP-005, KP-014, KP-015, KP-018, KP-019, KP-020, KP-021, KP-022, KP-023, KP-024, KP-025, KP-029, KP-030, KP-031, KP-058. Tests: test/quotation_phase2_test.dart, test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, tool/rules/quotationadapter.test.mjs, test/quotation_pdf_actions_test.dart, test/console_states_test.dart, tool/build/check_contrast.mjs, test/quotation_console_phase1_test.dart, tool/rules/quotationnative5.test.mjs, test/admin_redesign_golden_test.dart, test/phase1_goldens_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: quotation_phase2_test, quotation_console_phase1_test, quotation_pdf_actions_test pass with "Restore draft", "Continue where you left off", "Discard draft", "Retry save with the SAME number" unchanged.
- **Owner decisions:** **BF-01**, BF-68; other questions: none. Bold: the items G03-P1 wait for that answer; everything else in the batch goes ahead.
- **Changelog line:** Quotation and booking lists scroll to every row; the builder asks before you leave unsaved work; a new or duplicated quotation can no longer silently replace your unfinished draft; the save result shows on every step; vouchers you issued stay listed.
- **Rollback:** Revert the commit. Note: reverting brings the silent faults back.

#### Batch S2 · Safety repairs: bookings and enquiries

- **Scope:** G08-S17, G08-S18, G08-S20, G09-S5, G09-S11, G12-S12, G12-S16, G12-S20 (problems G08-P5, G08-P6, G08-P3, G08-P4, G08-P20, G08-P8, G09-P1, G09-P2, G12-P2, G12-P20, G12-P1; detail in section 3).
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-044, KP-046, KP-047, KP-048, KP-049, KP-050, KP-051, KP-053, KP-054, KP-127, KP-129, KP-131. Tests: test/booking_lens_test.dart, test/booking_quick_add_widget_test.dart, test/booking_costs_test.dart, tool/rules/gateway.test.mjs, test/doc_number_test.dart, test/attribution_labels_test.dart, tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: booking_quick_add_widget_test (Save & Open, Save & New, Save & Duplicate), booking_lens_test, booking_costs_test, booking_document_test pass.
- **Owner decisions:** BF-18, **BF-116**, BF-32, BF-33, BF-86, BF-118, BF-75, BF-37; other questions: **D3-Q6**. Bold: the items G08-P3, G08-P4, G08-P20 wait for that answer; everything else in the batch goes ahead.
- **Changelog line:** Booking and enquiry changes no longer vanish without a word: each save waits, then says "Saved" or why not. A refund or price typed with a comma is no longer stored as 0. Uploaded PDFs open. Removing a cost line asks first.
- **Rollback:** Revert the commit. Note: reverting brings the silent faults back.

#### Batch S3 · Safety repairs: money boxes and silent switches in accounts and the website catalogue

- **Scope:** G10-S8, G10-S15, G10-S16, G11-S8, G11-S13, G13-S3, G13-S7, G13-S8, G13-S14, G13-S17, G13-S29, G13-S36 (problems G11-P61, G11-P1, G10-P6, G10-P4, G10-P8, G10-P2, G13-P2, G13-P3, G13-P4, G13-P8, G13-P21, G13-P25, G13-P1; detail in section 3).
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-104, KP-105, KP-106, KP-107, KP-111, KP-118, KP-119, KP-135, KP-137, KP-138, KP-139, KP-141, KP-142, KP-143. Tests: test/import_refund_test.dart, test/doc_number_test.dart, test/booking_tax_split_test.dart, test/dashboard_and_aging_test.dart, test/finance_math_test.dart, test/fintxn_currency_test.dart, tool/rules/partymatch.test.mjs, test/parse_pkr_test.dart, tool/rules/docextract.test.mjs, tool/rules/b2cspeed.test.mjs, tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: invoice_ledger_test, invoice_advance_test, finance_math_test pass; check_package_consistency unchanged (no sample data touched).
- **Owner decisions:** BF-18, BF-44, BF-90, BF-23, BF-64, BF-54; other questions: **D3-Q6**, **D3-Q7**. Bold: the items G11-P61, G11-P1, G10-P6, G13-P2, G13-P3, G13-P1 wait for that answer; everything else in the batch goes ahead.
- **Changelog line:** Invoices, tax, cost lines, website rates and group fares can no longer save "85,000" as 0. The cash or bank box shows the account that will really be used. Show/hide switches and package saves say whether they worked.
- **Rollback:** Revert the commit. Note: reverting brings the silent faults back.

#### Batch S4 · Safety repairs: supplier requests

- **Scope:** G05-S12, G05-S19, G06-S6, G06-S7, G06-S18, G07-S3 (problems G05-P4, G05-P60, G05-P5, G05-P6, G06-P1, G06-P2, G06-P3, G06-P4, G06-P79, G07-P19; detail in section 3).
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-073, KP-074, KP-079, KP-088, KP-093, KP-095, KP-096. Tests: test/fx_quote_cost_test.dart, test/pdf_gallery_test.dart, tool/rules/costingprivacy.test.mjs, tool/rules/vendorpull.test.mjs, tool/rules/quotedoc.test.mjs, tool/rules/gateway.test.mjs, tool/rules/apigates.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: strings for admin_hotel_desk.dart extracted from the 13 tool/rules rigs before the edit; request_state_test, procurement_test, vendor_copy_test, desk_metrics_test pass; check_glossary passes.
- **Owner decisions:** BF-18, **BF-19**, BF-20, BF-83, BF-10, BF-12, BF-54, **BF-142**, BF-133, BF-77; other questions: **D3-Q6**. Bold: the items G05-P4, G05-P60, G05-P5, G05-P6, G06-P4 wait for that answer; everything else in the batch goes ahead.
- **Changelog line:** Margins and currency rates can no longer be saved as 0 or deleted by a typo or a slow connection; the final rate is read back before saving; an approval that half-failed now says which step failed; editing a supplier stops claiming a rule the server does not follow.
- **Rollback:** Revert the commit. Note: reverting brings the silent faults back.

#### Batch S5 · Safety repairs: sign-in and staff

- **Scope:** G01-S10, G14-S6, G14-S7, G14-S25 (problems G01-P1, G14-P2, G14-P1, G14-P40; detail in section 3).
- **Risk:** low.
- **Keep-list items and the tests that pin them:** KP-145, KP-146, KP-160. Tests: test/permission_prereq_test.dart, test/booking_costs_test.dart, test/permissions_test.dart, test/phone_test.dart, test/staff_gate_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: staff_gate_test, console_states_test (pinned permission sentence) pass.
- **Owner decisions:** BF-51, BF-52, BF-128; other questions: **D3-Q5**. Bold: the items G14-P40 wait for that answer; everything else in the batch goes ahead.
- **Changelog line:** A new staff member stuck on "Could not check your access" can sign out; a failed staff save says what failed and what was already done; re-creating a login no longer shows a password that does not work; editing a paused sheet connection no longer switches it on.
- **Rollback:** Revert the commit. Note: reverting brings the silent faults back.

#### Batch 1 · Quotations list

- **Scope:** G03-S1, G04-S1, G04-S2, G04-S3, G04-S4, G04-S5, G04-S6, G04-S17, G04-S18.
- **Resolves:** G03-P41, G04-P1, G04-P3, G04-P4, G04-P5, G04-P6, G04-P7, G04-P8, G04-P9, G04-P10, G04-P11, G04-P13, G04-P14, G04-P15, G04-P16, G04-P17, G04-P18, G04-P19, G04-P20, G04-P21, G04-P22, G04-P49, G04-P50, G04-P51, G04-P57, G04-P58, G04-P61, G04-P63.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-001, KP-002, KP-005, KP-009, KP-010, KP-016, KP-017, KP-018, KP-019, KP-020, KP-021, KP-022, KP-023, KP-024, KP-025, KP-027, KP-029, KP-031. Tests: test/quotation_phase2_test.dart, test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, test/quotation_console_phase1_test.dart, test/d09_local_pdf_test.dart, test/phase1_goldens_test.dart, test/quotation_pdf_actions_test.dart, test/console_states_test.dart, tool/build/check_contrast.mjs, test/admin_redesign_golden_test.dart, tool/rules/quotationnative5.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: quotation_phase2_test and quotation_pdf_actions_test pins: "Open / Edit", "Download PDF", "Print PDF", "Share on WhatsApp", "Continue where you left off"; KP-031 goldens re-approved on purpose (they do not gate the pipeline).
- **Owner decisions:** BF-89, BF-58, BF-80, BF-50, BF-49; other questions: **D3-Q4**. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The quotations list gets one clear "New quotation" button, a tappable strip of four counts, one search box, quieter row buttons and cards on a phone. Every row action you use today is still one click away.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 2 · Quotations › Bookings and vouchers

- **Scope:** G04-S7, G04-S8, G04-S9, G04-S10, G04-S11, G04-S19, G04-S20.
- **Resolves:** G04-P2, G04-P12, G04-P23, G04-P24, G04-P25, G04-P26, G04-P27, G04-P28, G04-P29, G04-P30, G04-P31, G04-P32, G04-P33, G04-P34, G04-P35, G04-P36, G04-P37, G04-P38, G04-P39, G04-P40, G04-P52, G04-P53, G04-P59, G04-P60, G04-P62.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-021, KP-024, KP-025, KP-026, KP-057, KP-058, KP-059, KP-060, KP-061, KP-062, KP-100. Tests: test/quotation_console_phase1_test.dart, test/phase1_wizard_test.dart, test/d09_local_pdf_test.dart, test/phase1_goldens_test.dart, test/quotation_phase2_test.dart, test/quotation_adapter_test.dart, test/document_theme_test.dart, tool/rules/quotationadapter.test.mjs, tool/rules/quotationnative2.test.mjs, tool/rules/quotationnative5.test.mjs, tool/rules/bookingvoucher.test.mjs, tool/rules/gateway.test.mjs, tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: voucher_pdf_test, voucher_pdf_button_test, check_vouchers pass; voucher requests still carry no amounts (KP-059).
- **Owner decisions:** BF-08, BF-100, BF-87; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Confirmed bookings and vouchers become one list with a "Vouchers issued" filter. Issuing a voucher asks first, shows its progress, and names the number it took. The voucher picker keeps working as today.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 3 · Quotations › Rates

- **Scope:** G04-S12, G04-S13, G04-S14, G04-S15, G04-S16, G04-S22.
- **Resolves:** G04-P41, G04-P42, G04-P43, G04-P44, G04-P45, G04-P46, G04-P47, G04-P48, G04-P64.
- **Risk:** low.
- **Keep-list items and the tests that pin them:** KP-012. Tests: test/phase1_goldens_test.dart, test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, tool/rules/quotationnative.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-103; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The rate lists become plain read-only tables that say the workbook is where rates change; people who cannot use them no longer see the tab.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 4 · New quotation: the guided popup

- **Scope:** G03-S3, G03-S4.
- **Resolves:** G03-P18, G03-P27, G03-P33, G03-P34, G03-P42, G03-P45.
- **Risk:** low.
- **Keep-list items and the tests that pin them:** KP-002. Tests: test/quotation_phase2_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: quotation_phase2_test pins "Create draft & open builder"; check_density marker kept.
- **Owner decisions:** none; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The "what are you quoting?" popup keeps its two questions, shows its choices as clear cards, and fills the whole screen on a phone.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 5 · Quotation builder: frame, autosave and save result

- **Scope:** G03-S5, G03-S6, G03-S7, G03-S8, G03-S9, G03-S21, G03-S25, G03-S26, G03-S27.
- **Resolves:** G03-P1, G03-P3, G03-P4, G03-P5, G03-P7, G03-P22, G03-P23, G03-P25, G03-P28, G03-P30, G03-P31, G03-P40, G03-P48.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-001, KP-003, KP-004, KP-005, KP-006, KP-011, KP-012, KP-014, KP-030, KP-031. Tests: test/quotation_phase2_test.dart, test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, test/quotation_console_phase1_test.dart, test/phase1_goldens_test.dart, tool/rules/quotationnative.test.mjs, test/admin_redesign_golden_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: KP-013 field keys and KP-014 shortcuts pass (Ctrl+S, Ctrl+Enter, Ctrl+P, Esc); autosave cadence (4 s) and the single draft slot unchanged.
- **Owner decisions:** BF-01, BF-68, BF-69, BF-99; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The builder keeps its steps, its autosave and its checklist. New: it has its own address, it shows the save result at the top on every step, and it never closes on unsaved work without asking.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 6 · Quotation builder: line steps

- **Scope:** G03-S10, G03-S11, G03-S12, G03-S13, G03-S14, G03-S24.
- **Resolves:** G03-P6, G03-P9, G03-P10, G03-P12, G03-P14, G03-P15, G03-P24, G03-P29, G03-P35, G03-P36, G03-P39, G03-P44, G03-P49, G03-P50.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-012, KP-013, KP-026, KP-030. Tests: test/phase1_goldens_test.dart, test/phase1_wizard_test.dart, test/quotation_adapter_test.dart, tool/rules/quotationnative.test.mjs, test/admin_redesign_golden_test.dart, test/d09_local_pdf_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: KP-015 pricing tests pass unchanged (liveQuotationPricing); visa-<n>-type|-pax|-rate keys found by tests.
- **Owner decisions:** BF-03, BF-04, BF-05, BF-06, BF-18; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Hotel, visa, transport, flight and tour lines get labelled boxes that read back the amount they will save, and a searchable rate picker. Prices are worked out exactly as today.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 7 · Quotation builder: price, payments, PDF and status

- **Scope:** G03-S15, G03-S16, G03-S17, G03-S18, G03-S19, G03-S20, G03-S22.
- **Resolves:** G03-P2, G03-P8, G03-P11, G03-P13, G03-P16, G03-P17, G03-P19, G03-P20, G03-P21, G03-P26, G03-P32, G03-P37, G03-P38, G03-P43, G03-P46, G03-P47.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-004, KP-006, KP-007, KP-008, KP-009, KP-010, KP-015, KP-016, KP-023, KP-026, KP-032. Tests: test/phase1_wizard_test.dart, test/quotation_phase2_test.dart, test/quotation_console_phase1_test.dart, test/d09_local_pdf_test.dart, test/document_theme_test.dart, test/quotation_adapter_test.dart, test/phase1_goldens_test.dart, tool/rules/quotationadapter.test.mjs, test/quotation_pdf_actions_test.dart, test/console_states_test.dart, tool/build/check_contrast.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: quotation PDF goldens and the eight sample PDFs (KP-032) unchanged byte for byte in content; print_language.dart not modified.
- **Owner decisions:** BF-02, BF-82, BF-81, BF-95, BF-96, BF-98, BF-99, BF-07; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The last steps get a clear price summary, a payments list labelled for what it is, theme and language as clear choices (the PDF designs and the language question do not change), and a status change that says when it creates a booking number.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 8 · Front door: opening, sign-in, first login, access

- **Scope:** G01-S1, G01-S2, G01-S3, G01-S4, G01-S5, G01-S6, G01-S7, G01-S8, G01-S9, G01-S10, G01-S11.
- **Resolves:** G01-P1, G01-P2, G01-P10, G01-P16, G01-P17, G01-P18, G01-P19, G01-P20, G01-P21, G01-P22, G01-P23, G01-P35, G01-P38.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-158, KP-159, KP-160, KP-164. Tests: test/staff_gate_test.dart, tool/build/check_bundle_size.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: staff_gate_test, console_states_test pass; sign-in never reveals whether an email exists (KP-158).
- **Owner decisions:** BF-51, BF-63, BF-108; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Opening the console shows one calm launch screen. Every problem before the console opens is one plain sentence with Sign out beside it. New staff are told what to do instead of "connection problem".
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 9 · Console frame: addresses, top bar, account menu, leave check

- **Scope:** G01-S12, G01-S17, G01-S18, G01-S21, G02-S20, G03-S2.
- **Resolves:** G01-P6, G01-P7, G01-P8, G01-P9, G01-P24, G01-P29, G01-P30, G01-P32, G01-P33, G01-P34, G01-P39, G01-P40, G01-P42, G02-P30, G02-P31.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-134, KP-161, KP-162, KP-163, KP-165, KP-167, KP-168. Tests: test/notify_events_test.dart, tool/build/check_glyphs.mjs, tool/build/check_toolbars.mjs, tool/build/check_contrast.mjs, tool/build/check_motion.mjs, tool/build/check_package_consistency.mjs, tool/build/check_density.mjs, tool/build/check_dialog_actions.mjs, tool/build/check_sharing.mjs, tool/build/check_spa_fallback.mjs, test/admin_redesign_golden_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: spike first: same page on a query change, deferred library stays loaded, no Meta Pixel page view for console addresses (D1 §2.7); notify_events_test and admin_redesign_golden_test re-pointed in one commit (AdminTopBar constructor); check_routes_parity and check_spa_fallback untouched and passing (no route table change).
- **Owner decisions:** BF-108; other questions: **N2**. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Every page now has its own web address: refresh, the browser's Back button and links sent to colleagues work. The top bar shows the page name in full on a phone. Your account menu gains Change password and My notifications. The console asks before it throws away unsaved typing.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 10 · Sidebar: five groups

- **Scope:** G01-S13, G01-S14, G01-S15, G01-S16.
- **Resolves:** G01-P11, G01-P12, G01-P13, G01-P14, G01-P15, G01-P31, G01-P43.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-155, KP-156, KP-157, KP-166, KP-168. Tests: test/booking_lens_test.dart, tool/build/check_owner_docs.mjs, tool/rules/b2cspeed.test.mjs, test/console_states_test.dart, test/admin_menu_drawer_test.dart, tool/build/check_contrast.mjs, test/admin_redesign_golden_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: the "re-point the pins" commit: console_states_test, booking_lens_test, notify_events_test, tool/rules/b2cspeed.test.mjs, admin_redesign_golden_test; check_owner_docs passes with docs/OWNER-TODO.md and docs/COWORK-OWNER-TASKS.md rewritten in the same commit; admin_menu_drawer_test: menu icon at 960 px opens the drawer.
- **Owner decisions:** BF-53; other questions: **N1**. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The long sidebar becomes five folding groups named for the work (Sales, Operations, Website, Accounts, Setup). Nobody gains or loses a section.
- **Rollback:** Revert the commit, including the owner documents rewritten with it.

#### Batch 11 · Find, pinned and recent

- **Scope:** no screen redesigned. Also touches: G01-S17.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-161, KP-162, KP-168. Tests: test/notify_events_test.dart, test/admin_redesign_golden_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: no new package; nothing added to main.dart.js; Find only searches lists already loaded and says which window it searched.
- **Owner decisions:** BF-79, BF-58; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** One search box in the top bar (or Ctrl+K) finds a customer, phone number, PNR or any quotation, booking, invoice or voucher number you are allowed to see, and remembers your recent records.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 12 · Alerts and My notifications

- **Scope:** G01-S19, G01-S20, G07-S19.
- **Resolves:** G01-P3, G01-P4, G01-P5, G01-P25, G01-P26, G01-P27, G01-P28, G01-P36, G01-P37, G01-P41, G07-P88, G07-P89, G07-P90, G07-P95.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-148, KP-162. Tests: test/notify_events_test.dart, tool/rules/apigates.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: notify_events_test re-pointed if the panel moves file.
- **Owner decisions:** BF-109, BF-60, BF-125, BF-107; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The bell opens a live panel; every alert about a record has "Open". Loading, failure and "no alerts" look different.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 13 · Home

- **Scope:** G02-S1, G02-S2, G02-S3, G02-S4, G02-S5, G02-S6, G02-S7, G02-S8, G02-S9, G02-S10, G02-S30.
- **Resolves:** G02-P1, G02-P2, G02-P3, G02-P7, G02-P8, G02-P9, G02-P10, G02-P11, G02-P12, G02-P13, G02-P14, G02-P15, G02-P16, G02-P17, G02-P18, G02-P19, G02-P20, G02-P21, G02-P45, G02-P46, G02-P47, G02-P48.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-102, KP-132, KP-133, KP-171. Tests: test/dashboard_and_aging_test.dart, test/marketing_perf_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: KP-171 5/4/3/2 columns by pane width; KP-133 department narrowing unchanged.
- **Owner decisions:** BF-57, BF-54, BF-110, BF-111, BF-61, BF-74, BF-106, BF-34; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Home opens with "Needs you today" for your role. Every tile and row opens the list it counts. Nothing shows "Rs 0" while it is still loading.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 14 · Enquiries list

- **Scope:** G12-S1, G12-S2, G12-S3, G12-S4, G12-S5, G12-S6, G12-S7, G12-S8, G12-S9, G12-S10, G12-S11.
- **Resolves:** G12-P7, G12-P8, G12-P9, G12-P12, G12-P21, G12-P24, G12-P26, G12-P32, G12-P33, G12-P34, G12-P35, G12-P47, G12-P48, G12-P49, G12-P51, G12-P52, G12-P53.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-124, KP-125, KP-128, KP-129. Tests: tool/rules/b2cspeed.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-118, BF-105; other questions: **N1**. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The enquiries list gets one main button, a tappable strip of counts, one search, and cards on a phone. Bulk actions and the delete warning about passport scans stay.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 15 · Enquiry record

- **Scope:** G12-S12, G12-S13, G12-S14, G12-S15, G12-S16, G12-S17, G12-S30.
- **Resolves:** G12-P2, G12-P3, G12-P20, G12-P27, G12-P28, G12-P40, G12-P41, G12-P42, G12-P45, G12-P46, G12-P50.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-049, KP-126, KP-127, KP-129. Tests: test/booking_lens_test.dart, test/attribution_labels_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: attribution_labels_test reads DetailRow('Source', …) from source.
- **Owner decisions:** BF-86, BF-101, BF-118, BF-102; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** An enquiry opens as its own page. Each change saves in place and says "Saved" or why not. "Create quotation" starts a quotation with the customer already filled in.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 16 · Invoices and receipts

- **Scope:** G11-S1, G11-S2, G11-S3, G11-S4, G11-S5, G11-S6, G11-S7.
- **Resolves:** G11-P9, G11-P10, G11-P11, G11-P12, G11-P16, G11-P17, G11-P18, G11-P19, G11-P20, G11-P21, G11-P22, G11-P26, G11-P27, G11-P63.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-115, KP-116, KP-117. Tests: tool/rules/b2cspeed.test.mjs, test/invoice_table_test.dart, test/pdf_gallery_test.dart, test/invoice_ledger_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: invoice_table_test, invoice_ledger_test, invoice_cancel_test pass; invoice PDF unchanged.
- **Owner decisions:** BF-22, BF-24, BF-25, BF-26, BF-27, BF-54, BF-78; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The invoice list and invoice page get one search, one export, amounts right-aligned, and the dangerous actions moved to the bottom of "More". "Mark paid › receipt" says it takes the full balance.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 17 · Invoice form

- **Scope:** G11-S8.
- **Resolves:** G11-P13, G11-P14, G11-P15, G11-P23, G11-P24, G11-P25, G11-P61.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-118, KP-119. Tests: tool/rules/b2cspeed.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: invoice_advance_test passes; numbering MF-INV unchanged.
- **Owner decisions:** BF-18, BF-22, BF-43; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The invoice form reads back every amount before saving and says plainly whether the invoice was posted to the books.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 18 · Sales reports

- **Scope:** G02-S16, G02-S17, G02-S18, G02-S19.
- **Resolves:** G02-P22, G02-P23, G02-P24, G02-P25, G02-P26, G02-P27, G02-P28, G02-P29.
- **Risk:** low.
- **Keep-list items and the tests that pin them:** KP-132. Tests: test/marketing_perf_test.dart.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-112, BF-57; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Sales reports become readable tables with the period on top, and every figure says what it counts.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 19 · Bookings list and calendar

- **Scope:** G08-S1, G08-S2, G08-S3, G08-S4, G08-S5, G09-S6, G09-S7, G09-S8, G09-S9, G09-S10.
- **Resolves:** G08-P9, G08-P10, G08-P11, G08-P12, G08-P13, G08-P14, G08-P15, G08-P16, G08-P17, G08-P21, G08-P22, G08-P23, G08-P24, G08-P25, G08-P26, G08-P27, G08-P28, G08-P29, G08-P30, G09-P6, G09-P7, G09-P8, G09-P9, G09-P10, G09-P21, G09-P22, G09-P23.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-033, KP-034, KP-035, KP-036, KP-037, KP-038, KP-052. Tests: test/booking_lens_test.dart, test/booking_lifecycle_test.dart, test/booking_crm_table_test.dart, test/booking_calendar_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: booking_crm_table_test, booking_lens_test, booking_calendar_test pass; label: Text('Calendar') kept.
- **Owner decisions:** BF-79, BF-54, BF-115; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The bookings list keeps its nine tappable tiles and deep search; older bookings are always reachable with "Load older"; on a phone the list is cards and the calendar opens on a day list.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 20 · Booking record

- **Scope:** G08-S6, G08-S7, G08-S8, G08-S9, G08-S10, G08-S11, G08-S12, G08-S13, G08-S14, G08-S15, G08-S16.
- **Resolves:** G08-P1, G08-P2, G08-P7, G08-P31, G08-P32, G08-P33, G08-P34, G08-P35, G08-P36, G08-P37, G08-P38, G08-P39, G08-P44, G08-P45, G08-P46, G08-P47, G08-P57, G08-P62.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-038, KP-041, KP-042, KP-044, KP-045, KP-051, KP-062. Tests: test/booking_lens_test.dart, test/booking_costs_test.dart, tool/rules/bookingvoucher.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: booking_crm_test, booking_lifecycle_test pass; cost and margin still hidden from people without accounts.costing (KP-047).
- **Owner decisions:** BF-84, BF-31, BF-85, BF-70, BF-32, BF-30; other questions: N3, N6, N7. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** A booking opens as its own page with its quotation, invoice and voucher linked at the top, and one main button for the next step. Dangerous actions move away from Close.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 21 · Booking documents and costs

- **Scope:** G09-S1, G09-S2, G09-S3, G09-S4, G09-S5, G09-S11, G09-S12.
- **Resolves:** G09-P1, G09-P2, G09-P3, G09-P4, G09-P5, G09-P11, G09-P16, G09-P17, G09-P18, G09-P19, G09-P20, G09-P24, G09-P25, G09-P26, G09-P27, G09-P36, G09-P37, G09-P41, G09-P42.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-047, KP-055, KP-056. Tests: test/booking_quick_add_widget_test.dart, test/booking_costs_test.dart, test/booking_documents_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: booking_document_test, booking_documents_test, booking_costs_test pass; documents are never deleted (KP-055).
- **Owner decisions:** BF-37, BF-117, BF-29; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Documents show every earlier version and open in a new tab; costs say what removing a line will do and ask first.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 22 · Booking forms: add booking, service, cancel, deadline

- **Scope:** G08-S17, G08-S18, G08-S19, G08-S20, G08-S21, G08-S22.
- **Resolves:** G08-P3, G08-P4, G08-P5, G08-P6, G08-P8, G08-P18, G08-P19, G08-P20, G08-P40, G08-P41, G08-P42, G08-P43, G08-P48, G08-P49, G08-P50, G08-P51, G08-P52, G08-P53, G08-P54, G08-P55, G08-P56, G08-P58, G08-P59, G08-P60, G08-P61, G08-P63.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-043, KP-044, KP-046, KP-047, KP-048, KP-049, KP-050, KP-051, KP-053, KP-054. Tests: test/booking_lens_test.dart, test/booking_quick_add_widget_test.dart, test/booking_costs_test.dart, tool/rules/gateway.test.mjs, test/doc_number_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: booking_quick_add_widget_test: no "Cost", "Margin", "Profit" text for desk users; Save & Open / Save & New / Save & Duplicate kept.
- **Owner decisions:** BF-18, BF-33, BF-116, BF-86, BF-115; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Adding a booking or a service, and cancelling one, use clear forms whose amount boxes read back what they will save and that stay open until the save has really happened.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 23 · Booking reports

- **Scope:** G09-S13, G09-S14, G09-S15.
- **Resolves:** G09-P12, G09-P13, G09-P14, G09-P15, G09-P28, G09-P29, G09-P30, G09-P31, G09-P32, G09-P33, G09-P34, G09-P35, G09-P38, G09-P39, G09-P40.
- **Risk:** low.
- **Keep-list items and the tests that pin them:** KP-039, KP-040. Tests: test/booking_lens_test.dart, test/booking_costs_test.dart, test/booking_lifecycle_test.dart, test/booking_reports_test.dart, test/booking_reports_outstanding_test.dart, test/invoice_ledger_test.dart, test/invoice_table_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: booking_reports_test, booking_reports_outstanding_test pass ("Load more", "The export contains all of them.").
- **Owner decisions:** BF-79, BF-113, BF-114, BF-29; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Booking reports open as pages with their dates and one export, and say when they count only the newest bookings.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 24 · Supplier requests list

- **Scope:** G05-S1, G05-S2, G05-S3, G05-S4, G05-S5, G05-S6, G07-S9.
- **Resolves:** G05-P7, G05-P8, G05-P9, G05-P10, G05-P11, G05-P12, G05-P13, G05-P14, G05-P15, G05-P16, G05-P17, G05-P18, G05-P19, G05-P20, G05-P21, G05-P22, G05-P23, G05-P57, G05-P58, G05-P61, G05-P63, G05-P64, G07-P47, G07-P48.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-064, KP-065, KP-066, KP-067, KP-076, KP-077, KP-078, KP-081. Tests: test/admin_menu_drawer_test.dart, tool/rules/apigates.test.mjs, tool/rules/gatewaycontract.test.mjs, test/pdf_gallery_test.dart, test/request_state_test.dart, tool/rules/gateway.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: strings for admin_hotel_desk.dart re-checked against the 13 tool/rules rigs; request_state_test, desk_metrics_test, request_summary_test pass.
- **Owner decisions:** BF-88, BF-79, BF-143; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The supplier requests page can scroll again on a phone, has one search box, keeps its 13 counts, and gains a "Next step" column so you can see what each request is waiting for.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 25 · Supplier request record

- **Scope:** G05-S16, G05-S17, G05-S18, G05-S21, G06-S1, G06-S3, G06-S4.
- **Resolves:** G05-P41, G05-P42, G05-P43, G05-P44, G05-P45, G05-P46, G05-P47, G05-P48, G05-P49, G05-P50, G05-P51, G05-P52, G06-P6, G06-P7, G06-P8, G06-P9, G06-P10, G06-P11, G06-P12, G06-P13, G06-P15, G06-P16, G06-P17, G06-P18, G06-P19, G06-P81.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-062, KP-077, KP-082. Tests: tool/rules/bookingvoucher.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: request_state_test pins the derived words; procurement_test passes.
- **Owner decisions:** BF-83, BF-17, BF-54, BF-88; other questions: N4. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** A request opens as its own page with a stage strip and one main button that always names the next step. Attachments, PDFs included, open.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 26 · Supplier quotes and approval

- **Scope:** G05-S23, G05-S24, G05-S25, G05-S26, G05-S27, G06-S6, G06-S7, G06-S8, G06-S9, G06-S10, G06-S11.
- **Resolves:** G05-P54, G05-P55, G05-P56, G05-P65, G06-P1, G06-P2, G06-P3, G06-P23, G06-P24, G06-P25, G06-P26, G06-P27, G06-P28, G06-P29, G06-P30, G06-P31, G06-P32, G06-P33, G06-P34, G06-P35, G06-P36, G06-P37, G06-P38, G06-P39, G06-P87, G06-P89.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-073, KP-074, KP-075, KP-076, KP-084. Tests: test/fx_quote_cost_test.dart, test/pdf_gallery_test.dart, tool/rules/costingprivacy.test.mjs, tool/rules/vendorpull.test.mjs, tool/rules/driveattach.test.mjs, tool/rules/gateway.test.mjs, tool/rules/server.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: the approve chain (compareQuotes, applyMargin, costOf, autoPost) called once and never recomputed on screen; costingprivacy rig passes.
- **Owner decisions:** **BF-10**, BF-11, BF-12, BF-13, BF-15, BF-19, BF-130, BF-131, BF-132, BF-97; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Approving a quote lists every message it will send before it sends them, runs once, and then reports each step's result.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 27 · Hold, issue, final rate, cancel

- **Scope:** G05-S19, G05-S20, G05-S22, G06-S2, G06-S5.
- **Resolves:** G05-P6, G05-P53, G05-P62, G06-P5, G06-P14, G06-P20, G06-P21, G06-P22, G06-P82, G06-P88.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-072, KP-079, KP-083, KP-100. Tests: tool/rules/quotedoc.test.mjs, test/quotation_console_phase1_test.dart, tool/rules/gateway.test.mjs, tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** **BF-17**, BF-16, BF-18, BF-83; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** "Ask to hold", "Payment received" and "Set final rate" show their progress in seconds, cannot be pressed twice, and report each leg; cancelling says what happens to suppliers and the bill.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 28 · Sending to suppliers, messages log, delete

- **Scope:** G05-S13, G05-S14, G05-S15.
- **Resolves:** G05-P36, G05-P37, G05-P38, G05-P39.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-070, KP-071, KP-100. Tests: test/quotation_console_phase1_test.dart, tool/rules/gateway.test.mjs, tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: fanout and gateway rigs pass; KP-070 honest 45-second wait kept.
- **Owner decisions:** BF-129, BF-134, BF-94; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Sending to suppliers shows who received it and why anyone was held; the messages log reads as a timeline.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 29 · New request

- **Scope:** G07-S8.
- **Resolves:** G07-P1, G07-P2, G07-P3, G07-P4, G07-P5, G07-P6, G07-P7, G07-P8, G07-P9, G07-P10, G07-P11, G07-P91.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-098. Tests: tool/rules/centrallead.test.mjs, tool/rules/fanout.test.mjs, tool/build/check_intake.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: request_intake_test, check_intake pass.
- **Owner decisions:** BF-136, BF-137; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The new request form promises only what its switches will do and ends on the same delivery result as sending to suppliers.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 30 · Suppliers

- **Scope:** G06-S12, G06-S13, G06-S14, G06-S15, G06-S16, G06-S17, G06-S18, G06-S19, G06-S20, G06-S21, G06-S22, G06-S25, G06-S26.
- **Resolves:** G06-P4, G06-P40, G06-P41, G06-P42, G06-P43, G06-P44, G06-P45, G06-P46, G06-P47, G06-P48, G06-P49, G06-P50, G06-P51, G06-P52, G06-P53, G06-P54, G06-P55, G06-P56, G06-P57, G06-P58, G06-P59, G06-P60, G06-P61, G06-P62, G06-P63, G06-P64, G06-P65, G06-P66, G06-P67, G06-P68, G06-P69, G06-P77, G06-P78, G06-P79, G06-P80, G06-P83, G06-P84, G06-P85, G06-P86, G06-P90.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-085, KP-086, KP-087, KP-088, KP-089, KP-090, KP-091, KP-092, KP-093. Tests: tool/rules/vendorhealth.test.mjs, test/staff_list_timestamp_sweep_test.dart, tool/rules/apigates.test.mjs, tool/rules/leadsheet.test.mjs, tool/rules/sharing.test.mjs, tool/rules/migratetab.test.mjs, tool/rules/headerplan.test.mjs, tool/rules/migrateexec.test.mjs, tool/rules/gateway.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: vendor_copy_test, vendor_urls_test pass; sheet addresses still shown only as configured / not configured (KP-086).
- **Owner decisions:** BF-133, BF-134, BF-142, BF-66, BF-72, BF-65, BF-135; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The suppliers tab becomes a clear list with health shown as a word; editing a supplier keeps its sync history and says truthfully who will hear about which requests.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 31 · Hotels

- **Scope:** G06-S23, G06-S24.
- **Resolves:** G06-P70, G06-P71, G06-P72, G06-P73, G06-P74, G06-P75, G06-P76.
- **Risk:** low.
- **Keep-list items and the tests that pin them:** KP-088. Tests: none pin them today (checked by eye and by the screenshot set).
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-122; other questions: N10. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Hotels get search and a row menu; loading no longer looks like "no hotels".
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 32 · Delivery

- **Scope:** G02-S26, G02-S27, G02-S28, G02-S29.
- **Resolves:** G02-P39, G02-P40, G02-P41, G02-P42, G02-P43, G02-P44.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-086, KP-101. Tests: tool/rules/apigates.test.mjs, tool/rules/leadsheet.test.mjs, tool/rules/sharing.test.mjs, test/delivery_test.dart, tool/rules/fanout.test.mjs, tool/rules/gateway.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-94, BF-107; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** "Did it go out?" per supplier is shown in words; every row opens the request or the supplier it is about.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 33 · Procurement settings

- **Scope:** G07-S1, G07-S2, G07-S3, G07-S4, G07-S5, G07-S6, G07-S7.
- **Resolves:** G07-P12, G07-P13, G07-P14, G07-P15, G07-P16, G07-P17, G07-P18, G07-P19, G07-P20, G07-P21, G07-P22, G07-P23, G07-P24, G07-P25, G07-P26, G07-P27, G07-P28, G07-P29, G07-P30, G07-P31, G07-P32, G07-P33, G07-P34, G07-P35, G07-P36, G07-P37, G07-P38, G07-P39, G07-P40, G07-P41, G07-P42, G07-P43, G07-P44, G07-P45, G07-P46, G07-P92.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-094, KP-095, KP-096, KP-097. Tests: tool/build/check_glossary.mjs, tool/rules/apigates.test.mjs, tool/rules/gateway.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: check_glossary passes (status words as single-quoted literals in procurement_settings.dart).
- **Owner decisions:** BF-21, BF-77, BF-93, BF-138, BF-139, BF-140, BF-143; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The procurement settings become one page with sections and an address, and never open as a blank form when they could not be read.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 34 · Registers, diagnostics, margins and currency

- **Scope:** G05-S7, G05-S8, G05-S9, G05-S10, G05-S11, G05-S12.
- **Resolves:** G05-P1, G05-P2, G05-P3, G05-P4, G05-P5, G05-P24, G05-P25, G05-P26, G05-P27, G05-P28, G05-P29, G05-P30, G05-P31, G05-P32, G05-P33, G05-P34, G05-P35, G05-P59, G05-P60.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-067, KP-068, KP-069, KP-080. Tests: tool/rules/apigates.test.mjs, tool/rules/gatewaycontract.test.mjs, tool/rules/centrallead.test.mjs, tool/rules/sharing.test.mjs, tool/rules/vendorhealth.test.mjs, tool/rules/bookingmirror.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: centrallead rig passes; Create / Connect / Repair stay single gateway calls (KP-080).
- **Owner decisions:** **BF-19**, BF-20, BF-128, BF-21; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Margins and currency rates wait for their stored values before they can be saved, and every box reads back what it will save.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 35 · Customer and supplier accounts

- **Scope:** G10-S9, G10-S10, G10-S11, G10-S12, G10-S13, G10-S28, G10-S31.
- **Resolves:** G10-P21, G10-P22, G10-P23, G10-P24, G10-P28, G10-P35, G10-P37, G10-P43, G10-P51, G10-P53, G10-P54, G10-P55, G10-P59, G10-P61.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-111, KP-112, KP-113. Tests: tool/rules/partymatch.test.mjs, test/parse_pkr_test.dart, tool/rules/docextract.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-36; other questions: N8. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Customer and supplier accounts become searchable lists with one "New" button; each party opens its ledger and statement.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 36 · Record a transaction and accounting entries

- **Scope:** G04-S21, G10-S3, G10-S4, G10-S5, G10-S6, G10-S7, G10-S8, G10-S30, G11-S9.
- **Resolves:** G04-P55, G10-P3, G10-P4, G10-P7, G10-P11, G10-P12, G10-P13, G10-P14, G10-P15, G10-P16, G10-P17, G10-P18, G10-P33, G10-P36, G10-P38, G10-P39, G10-P40, G10-P47, G10-P49, G10-P56, G10-P57, G10-P58, G11-P51, G11-P52.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-063, KP-104, KP-106, KP-107, KP-108, KP-109, KP-110, KP-111. Tests: test/voucher_pdf_button_test.dart, test/import_refund_test.dart, test/doc_number_test.dart, test/dashboard_and_aging_test.dart, test/finance_math_test.dart, test/fintxn_currency_test.dart, tool/rules/rules.test.mjs, tool/rules/partymatch.test.mjs, test/parse_pkr_test.dart, tool/rules/docextract.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0) plus: finance_math_test passes; MF-VCH numbering and the debit/credit map unchanged (KP-104, KP-106).
- **Owner decisions:** BF-35, BF-38, BF-39, BF-40, BF-23; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Saving an accounting entry now shows its reference ("Saved as MF-VCH-…") inside the form; approving is a confirmed, reported action; the register is called "Accounting entries" so "voucher" keeps its travel meaning.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 37 · Statements and journal

- **Scope:** G11-S21, G11-S22, G11-S23, G11-S24, G11-S25, G11-S26, G11-S27.
- **Resolves:** G11-P28, G11-P29, G11-P30, G11-P31, G11-P32, G11-P33, G11-P34, G11-P35, G11-P36, G11-P37, G11-P38, G11-P39, G11-P40, G11-P64, G11-P66.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-109, KP-113, KP-122. Tests: tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-45, BF-39; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Statements open as pages with a Close or Back, and say which departments they include; a journal waiting for approval is never called "posted".
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 38 · Bank and cash, matching the bank statement

- **Scope:** G10-S2, G11-S28.
- **Resolves:** G10-P19, G10-P29, G10-P48, G11-P2, G11-P3, G11-P4, G11-P5, G11-P56, G11-P57.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-123. Tests: none pin them today (checked by eye and by the screenshot set).
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-41, BF-42; other questions: N9. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Bank and cash shows its accounts clearly; matching a bank statement shows the difference with its sign and says when a tick was refused.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 39 · Money overview and reports

- **Scope:** G10-S1, G10-S21, G10-S22, G10-S23, G10-S24, G10-S25, G10-S29.
- **Resolves:** G10-P1, G10-P30, G10-P31, G10-P41, G10-P42, G10-P44, G10-P45, G10-P52, G10-P60.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-102, KP-113. Tests: test/dashboard_and_aging_test.dart.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-29, BF-34, BF-41, BF-57, BF-144; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Every figure on the money overview opens the list behind it, and every report opens as a page with its dates and a Refresh; nothing shows empty books while it is still loading.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 40 · Booking file profit and package costs

- **Scope:** G10-S14, G10-S15, G10-S16, G10-S17, G11-S11, G11-S12.
- **Resolves:** G10-P2, G10-P5, G10-P6, G10-P8, G10-P9, G10-P10, G10-P20, G10-P27, G10-P32, G10-P34, G10-P46, G11-P6, G11-P7, G11-P53, G11-P54, G11-P65.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-103, KP-104, KP-105, KP-114. Tests: test/import_refund_test.dart, test/doc_number_test.dart, test/booking_tax_split_test.dart.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-23, BF-37, BF-46, BF-28, BF-29; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Booking files get search; "From booking" shows its progress; a cost line typed with a comma is never dropped.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 41 · Accounts setup: chart of accounts, tax and charges, document wording, finance permissions

- **Scope:** G10-S18, G10-S19, G10-S20, G11-S10, G11-S13, G11-S14, G11-S15, G11-S16, G11-S17, G11-S18, G11-S19, G11-S20.
- **Resolves:** G10-P25, G10-P26, G10-P50, G11-P1, G11-P8, G11-P41, G11-P42, G11-P43, G11-P44, G11-P45, G11-P46, G11-P47, G11-P48, G11-P49, G11-P50, G11-P55, G11-P59, G11-P60, G11-P62.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-028, KP-114, KP-120, KP-121. Tests: none pin them today (checked by eye and by the screenshot set).
- **Checked before it is called done:** the standard list (section 2.0) plus: document PDFs unchanged (KP-121): the nine Document Branding keys untouched.
- **Owner decisions:** BF-54, BF-43, BF-44, BF-55, BF-56, BF-36; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The four set-once accounts screens move under Setup, say who may change them, and their number boxes read back what they will save.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 42 · Packages

- **Scope:** G13-S1, G13-S2, G13-S3, G13-S4, G13-S5, G13-S38.
- **Resolves:** G13-P4, G13-P5, G13-P6, G13-P7, G13-P12, G13-P14, G13-P15, G13-P17, G13-P28, G13-P29, G13-P31, G13-P42, G13-P43.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-135, KP-139, KP-140, KP-143, KP-144. Tests: tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-123, BF-64, BF-47, BF-74, BF-71; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Packages get one main button, cards on a phone, and saves that say whether they worked. Until BF-123 is answered the editors say "Saved" and drop every "live now" claim, because nothing saved here reaches mavensflytravel.com today (FD F1).
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 43 · Group fares

- **Scope:** G13-S6, G13-S7, G13-S8, G13-S9.
- **Resolves:** G13-P3, G13-P8, G13-P13, G13-P16, G13-P18, G13-P32, G13-P33, G13-P34, G13-P49, G13-P50.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-135, KP-136, KP-137, KP-138, KP-140, KP-143. Tests: tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-90, BF-121, BF-18, BF-123, BF-59; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Group fares get clear price and seat boxes and a show/hide switch that reports its result.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 44 · Price list

- **Scope:** G13-S10, G13-S11, G13-S12, G13-S13, G13-S14, G13-S15.
- **Resolves:** G13-P2, G13-P10, G13-P11, G13-P30, G13-P35, G13-P40.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-140. Tests: none pin them today (checked by eye and by the screenshot set).
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-18, BF-123, BF-103; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The price list becomes a clear three-level list (category › service › rate) with named buttons.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 45 · Visas

- **Scope:** G13-S16, G13-S17, G13-S18.
- **Resolves:** G13-P24, G13-P25, G13-P26, G13-P27, G13-P47.
- **Risk:** low.
- **Keep-list items and the tests that pin them:** KP-140, KP-142. Tests: none pin them today (checked by eye and by the screenshot set).
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-73, BF-123; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Visas get a confirmation before one visa replaces another, and Reset says when it deletes.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 46 · Website content

- **Scope:** G13-S19, G13-S20, G13-S21, G13-S22, G13-S23, G13-S24, G13-S25, G13-S26, G13-S27, G13-S28, G13-S29, G13-S30, G13-S31, G13-S32, G13-S33, G13-S34, G13-S35.
- **Resolves:** G13-P9, G13-P19, G13-P20, G13-P21, G13-P22, G13-P23, G13-P36, G13-P37, G13-P38, G13-P39, G13-P44, G13-P45, G13-P48.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-140. Tests: none pin them today (checked by eye and by the screenshot set).
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-123, BF-126, BF-54; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Website content's ten tabs are grouped into a few clear sub-pages, each list with one "Add" button and switches that report their result.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 47 · Import from a file

- **Scope:** G13-S36, G13-S37.
- **Resolves:** G13-P1, G13-P41.
- **Risk:** low.
- **Keep-list items and the tests that pin them:** KP-141. Tests: none pin them today (checked by eye and by the screenshot set).
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-121; other questions: D3-Q7. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Importing from a file says which file type it accepts, and the sample template matches it.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 48 · Campaign pages: list and cards

- **Scope:** G12-S18, G12-S19, G12-S20, G12-S21, G12-S22.
- **Resolves:** G12-P1, G12-P4, G12-P5, G12-P10, G12-P13, G12-P18, G12-P19, G12-P25, G12-P29, G12-P30, G12-P31, G12-P44.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-130, KP-131. Tests: test/campaign_service_key_test.dart, test/campaign_content_keys_test.dart, tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-91, BF-75, BF-112; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Campaign cards name their buttons in words; the "Create Saudi Promo campaign" button no longer appears on a merely filtered list.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 49 · Campaign page editor

- **Scope:** G12-S23, G12-S24, G12-S25, G12-S26, G12-S27, G12-S28.
- **Resolves:** G12-P6, G12-P11, G12-P14, G12-P15, G12-P16, G12-P17, G12-P22, G12-P23, G12-P36, G12-P37, G12-P38, G12-P39, G12-P43, G12-P54, G12-P55, G12-P56, G12-P57, G12-P58, G12-P59, G12-P60.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-130. Tests: test/campaign_service_key_test.dart, test/campaign_content_keys_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: campaign_form_data_test, campaign_content_keys_test, campaign_form_spec_test, check_campaign_fields pass; campaignlead and campaignseo rigs pass.
- **Owner decisions:** BF-91, BF-119, BF-120; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The campaign editor becomes a full-height panel with sections, asks before throwing away typing, and says which changes go live at once.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 50 · Staff and access

- **Scope:** G14-S1, G14-S2, G14-S3, G14-S4, G14-S5, G14-S6, G14-S7.
- **Resolves:** G14-P1, G14-P2, G14-P3, G14-P4, G14-P5, G14-P6, G14-P7, G14-P8, G14-P9, G14-P10, G14-P11, G14-P12, G14-P13, G14-P14, G14-P56.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-145, KP-146. Tests: test/permission_prereq_test.dart, test/booking_costs_test.dart, test/permissions_test.dart, test/phone_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: staff_gate_test, staff_list_timestamp_test pass; prerequisites still ticked and enforced (KP-145).
- **Owner decisions:** BF-52, BF-53, BF-55, BF-56, BF-62, BF-67, BF-63; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Adding a staff member becomes one guided sequence that shows exactly what was created; suspending and deleting ask first and say what happens.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 51 · Settings and notification rules

- **Scope:** G01-S23, G07-S18, G14-S8, G14-S9, G14-S10, G14-S11, G14-S12, G14-S13, G14-S14, G14-S15.
- **Resolves:** G01-P44, G01-P45, G07-P80, G07-P81, G07-P82, G07-P83, G07-P84, G07-P85, G07-P86, G07-P87, G07-P93, G07-P96, G14-P15, G14-P16, G14-P17, G14-P18, G14-P19, G14-P20, G14-P21, G14-P22, G14-P23, G14-P24, G14-P25, G14-P26, G14-P27, G14-P28, G14-P29, G14-P30, G14-P31, G14-P55, G14-P57.
- **Risk:** high.
- **Keep-list items and the tests that pin them:** KP-147, KP-149. Tests: test/notify_events_test.dart.
- **Checked before it is called done:** the standard list (section 2.0) plus: notify_events_test passes; only overrides stored in the owner's rules (KP-147).
- **Owner decisions:** BF-48, BF-76, BF-109, BF-124, BF-125, BF-141, BF-60; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Settings split into clear sub-pages that cannot save blanks over real settings; each WhatsApp event is switched in one place.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 52 · WhatsApp, email and AI connections

- **Scope:** G07-S16, G07-S17, G14-S16, G14-S17, G14-S18, G14-S19, G14-S20.
- **Resolves:** G07-P72, G07-P73, G07-P74, G07-P75, G07-P76, G07-P77, G07-P78, G07-P79, G14-P32, G14-P33, G14-P34, G14-P35, G14-P36, G14-P37, G14-P38, G14-P39, G14-P58.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-150, KP-153. Tests: tool/rules/configreport.test.mjs, tool/rules/rules.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-126, BF-138, BF-77; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Each connection card has one Save and a "Send test" beside it; credential boxes are never pre-filled.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 53 · Message templates (staff and supplier)

- **Scope:** G07-S10, G07-S11, G07-S12, G07-S13, G07-S14, G07-S15.
- **Resolves:** G07-P49, G07-P50, G07-P51, G07-P52, G07-P53, G07-P54, G07-P55, G07-P56, G07-P57, G07-P58, G07-P59, G07-P60, G07-P61, G07-P62, G07-P63, G07-P64, G07-P65, G07-P66, G07-P67, G07-P68, G07-P69, G07-P70, G07-P71, G07-P94, G07-P97.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-099, KP-152. Tests: tool/rules/wavariables.test.mjs, tool/rules/server.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-92, BF-140; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Staff and supplier message templates get one sticky Save, named buttons (including the one that sends a real WhatsApp) and a preview beside each.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 54 · Lead sheets

- **Scope:** G14-S21, G14-S22, G14-S23, G14-S24, G14-S25, G14-S26, G14-S27.
- **Resolves:** G14-P40, G14-P41, G14-P42, G14-P43, G14-P44, G14-P45, G14-P46, G14-P47, G14-P48, G14-P49, G14-P50, G14-P51, G14-P52, G14-P54.
- **Risk:** medium.
- **Keep-list items and the tests that pin them:** KP-151. Tests: tool/rules/apigates.test.mjs, tool/rules/leadsync.test.mjs.
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-127, BF-128, BF-65; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Connecting a lead sheet becomes one guided sequence: link › map columns › test › switch on, each step showing its result.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 55 · Activity log

- **Scope:** G02-S21, G02-S22, G02-S23, G02-S24, G02-S25.
- **Resolves:** G02-P32, G02-P33, G02-P34, G02-P35, G02-P36, G02-P37, G02-P38, G02-P49, G02-P50.
- **Risk:** low.
- **Keep-list items and the tests that pin them:** KP-154. Tests: none pin them today (checked by eye and by the screenshot set).
- **Checked before it is called done:** the standard list (section 2.0).
- **Owner decisions:** BF-94, BF-107; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** The activity log becomes the one place to check whether a message went out, with a status word per row and a link to its record.
- **Rollback:** Revert the batch's merge commit. No stored value, gateway call or number format changed, so the revert restores today's screens exactly; re-run the checks.

#### Batch 56 · Trim and lower the budgets

- **Scope:** no screen redesigned.
- **Risk:** low.
- **Checked before it is called done:** the standard list (section 2.0) plus: main.dart.js.br below 1,007,011 B after AppTheme.console's console block leaves the first-loaded file; console part budget lowered to the measured size (D2-Q3).
- **Owner decisions:** none; other questions: none. Bold: the batch waits for the answer. The rest ship with today's behaviour in honest words and change once answered.
- **Changelog line:** Nothing changes on screen. Old code is deleted and the size limits are lowered to the new measurements.
- **Rollback:** Revert the commit; the old pieces return unused.

## 3. Safety repairs

**In plain words.** These are faults in the screens themselves, not in the business rules: a box that saves 0 when you type 85,000, a save that fails without telling anyone, rows you cannot scroll to, a form that throws away your typing. Each repair changes only what the screen shows or asks; no price, number format, gateway call or stored field shape changes. Where a repair would decide something the owner has a question about, the repair is **held** until the answer, and the rest of the batch goes ahead without it.

**Why before the new look.** Money is being saved wrongly today (AUDIT §1, items 2 to 4). These repairs need only the "before" pictures from batch 0.1, so they can be checked and shipped before the redesign starts. They are built in today's look; the logic they add (the money box's reading, the guarded save, the leave check) is written once and reused by D2's parts in batch 0.4, so nothing is built twice.

**How the money box works before BF-18 is answered** (D2 §3.6, "interim mode"): the box is given the screen's own existing way of reading a number and compares it with what was typed. If they agree, it shows "Will be saved as Rs 85,000" and Save goes ahead exactly as today. If they disagree, Save stops with "This box would save Rs 0 for '85,000'. Type it as 85000." A save that would have stored the wrong number is stopped; nothing that saves correctly today changes. This needs one yes from you (D3-Q6) because a save that used to "work" will now stop.

#### S1 · Quotations

| Problem | Screen | What goes wrong today | Repair (screen layer only) | Owner decision |
|---|---|---|---|---|
| G04-P1 (blocker) | G04-S1 | Quotations past the first screenful cannot be reached; the list does not scroll down. | Give today's table one vertical scroller with the header fixed (the same change Table v2 inherits in 0.3). | Go ahead: no business rule involved. |
| G04-P2 (blocker) | G04-S8 | Same for the confirmed bookings list. | Same scroller. | Go ahead. |
| G03-P4 (blocker) | G03-S5 | Edits to a saved quotation are lost without a word on Back or Esc. | Leave check on Back, Esc and browser Back: "Leave without saving?" (Keep editing / Leave without saving). Ctrl+S and the other shortcuts unchanged (KP-014). | Go ahead. |
| G03-P3 (blocker) | G03-S8 | While the "Restore draft" banner is still open, the 4-second autosave overwrites the stored draft. | Nothing autosaves until the person chooses "Continue the draft for <customer>" or "Start new (replaces that draft)". Autosave itself, its slot and its labels unchanged (KP-001). | Go ahead; BF-68 (which login the slot belongs to) can change the slot later. |
| G04-P5 (blocker) | G04-S5 | Duplicate silently replaces the unfinished draft. | Same choice before the copy starts autosaving. | Go ahead; BF-68 as above. |
| G03-P2 (blocker) | G03-S16 | The save result is drawn only at the bottom of the last step. | Show the same result box (pinned words kept, KP-006) at the top of the builder on every step, plus a toast. | Go ahead. |
| G03-P1 (blocker) | G03-S21 | Saving a corrected quotation gives it a new number; the screen says nothing. | Words only: a line under "Save quotation" on a saved quotation: "Saving these changes gives this quotation a new number." No change to what Save does. | Needs the owner first: BF-01 decides the real behaviour; the interim line describes today exactly and needs only a yes. |
| G04-P29 (blocker) | G04-S11 | Vouchers issued in this session vanish when the tab is left. | Hold the session list above the tab so it survives tab switches; show the last voucher on its booking row. | Go ahead (repeat issue is BF-08, untouched). |

#### S2 · Bookings and enquiries

| Problem | Screen | What goes wrong today | Repair (screen layer only) | Owner decision |
|---|---|---|---|---|
| G08-P5 (blocker) | G08-S18 | The service dialog closes before saving; a refused save loses everything typed, silently. | Keep the dialog open with a busy Save; close only on success with a toast; show the reason inside on failure. | Go ahead. |
| G08-P6 (blocker) | G08-S17 | Cancelling a booking can fail silently; the reason and amounts are lost. | Same pattern inside the cancel dialog. | Go ahead; who may see Cancel is BF-54, untouched. |
| G08-P3 (blocker) | G08-S17 | A refund typed "25,000" is saved as 0. | The money box in interim mode (D2 3.6): it reads back "Will be saved as Rs 25,000" when the screen's own reading agrees, and stops Save with "This box would save Rs 0 for '25,000'. Type it as 25000." when it does not. A blank box still means what it means today, and the read-back says so ("Will be saved as Rs 0: no refund owed"). | Needs the owner first: a yes to the BF-18 interim mode. BF-32 (correcting refunds) untouched. |
| G08-P4 (blocker) | G08-S18 | Selling price or cost typed "45,000", or travellers "2 adults", saved as 0. | Money and count boxes in interim mode. | Needs the BF-18 interim yes; BF-33 (no zero-price bookings) kept as it is. |
| G08-P20 (blocker) | G08-S18 | Empty dropdowns are silently set to their first option and saved. | Leave unanswered selects empty with "Choose…". | Needs the owner first: BF-116 (small booking rules that rely on these values). Not done until answered. |
| G08-P8 (blocker) | G08-S20 | A second save from the same lead silently returns the first booking. | Read the repository's "already existed" answer and say "This lead already has booking <number>. Nothing new was saved." with Open booking. | Go ahead; BF-86 (when a lead is marked Won) untouched. |
| G09-P1 (blocker) | G09-S5 | An uploaded PDF cannot be opened. | "Open in new tab" and "Download" from the stored file. | Go ahead. |
| G09-P2 (blocker) | G09-S11 | One click on a small X deletes a cost line, no confirm, no undo. | Confirm naming the line and amount (D2 3.16 level 2). | Go ahead; BF-37 (trace and reversal) untouched. |
| G12-P2 (blocker) | G12-S12 | Department, assignee, payment and document changes on a lead can fail silently and the panel closes. | Await each write; keep the panel open; "Saved" or the reason beside the field. | Go ahead; BF-118 (the department list) untouched. |
| G12-P20 (blocker) | G12-S16 | Requirements, deal value and final result saves are silent on failure. | "Saving…", then "Saved" or the reason beside the field. | Go ahead. |
| G12-P1 (blocker) | G12-S20 | On a filtered campaign list with no match, the seed button overwrites the live Saudi page. | Filtered-empty message with Clear filter; the seed button only when that page does not exist, with a confirmation. | Go ahead; BF-75 (what the seed itself does) untouched. |

#### S3 · Money boxes and silent switches in accounts and the website catalogue

| Problem | Screen | What goes wrong today | Repair (screen layer only) | Owner decision |
|---|---|---|---|---|
| G11-P61 (blocker) | G11-S8 | Invoice price "85,000" saved as 0; "1.5" quantity becomes 1. | Money and count boxes in interim mode. | Needs the BF-18 interim yes. |
| G11-P1 (blocker) | G11-S13 | Tax % typed "5 %" saves 0 and goes live. | Percent box in interim mode. | Needs the BF-18 interim yes; BF-44 (which screen owns tax) untouched. |
| G10-P6 (blocker) | G10-S16 | A cost line "12,000" with no description is silently dropped. | Money box in interim mode; a line is never dropped without a message. | Needs the BF-18 interim yes. |
| G10-P4 (blocker) | G10-S8 | The cash or bank box shows one account while the entry posts to another. | The box starts on the account that will really be used, or empty with "Choose…". | Go ahead. |
| G10-P8 (blocker) | G10-S15 | "From Booking" looks dead on a slow line and fails silently. | Open at once with a skeleton list; error with Try again. | Go ahead. |
| G10-P2 (blocker) | G10-S15 | A half-finished import says "Import failed" and then blocks a re-import. | Say "File created, sale NOT posted" plainly. | Go ahead with the words; a "Post sale now" button needs BF-23. |
| G13-P2 (blocker) | G13-S14 | A website rate "32,000" saved as 0 under "Rate saved." | Money box in interim mode. | Needs the BF-18 interim yes. |
| G13-P3 (blocker) | G13-S8 | Group fare price or seats typed with a comma saved as 0 (0 seats also flips it to Sold Out). | Money and count boxes in interim mode. No new "seats not above total" rule is added. | Needs the BF-18 interim yes; a seats rule would be BF-90. |
| G13-P4 (blocker) | G13-S3 | A refused package save escapes with no message. | Run the save guarded: busy, toast, reason kept in the form. | Go ahead; BF-64 (publish right) untouched. |
| G13-P8 (blocker) | G13-S7 | The group fare show/hide eye fails silently for people the rules refuse. | Await the write; toast or reason. | Go ahead; hiding the eye from them is BF-54. |
| G13-P21 (blocker) | G13-S29 | The website assistant switch flips back with no message. | Await the write; toast or reason. | Go ahead; read-only for non-owners is BF-54. |
| G13-P25 (blocker) | G13-S17 | A new visa with an existing address silently replaces that visa. | Ask first: "A visa at /<address> already exists. Replace it?" The override-by-address rule stays (KP-142). | Go ahead with a confirmation; refusing outright would be a rule change and is not proposed. |
| G13-P1 (blocker) | G13-S36 | The sample template downloads as Excel but the picker takes only CSV. | Offer the sample as CSV, and say "CSV file" beside the button. | Needs a yes first (D3-Q7): the dialog lives in lib/core/utils/export/import_preview.dart, outside lib/features/admin/, although only console screens use it. |

#### S4 · Supplier requests

| Problem | Screen | What goes wrong today | Repair (screen layer only) | Owner decision |
|---|---|---|---|---|
| G05-P4 (blocker) | G05-S12 | Margins typed "12%" or "1,500" saved as 0, so quotes go out at cost. | Percent and money boxes in interim mode. | Needs the BF-18 interim yes; a 0% deal is BF-20. |
| G05-P60 (blocker) | G05-S12 | The margins form can open before the stored margins load, and Save then writes 0 over them. | Lock the form under a skeleton until the stored values are there. | Needs the owner first: BF-19 asks exactly this (expected answer: yes). |
| G05-P5 (blocker) | G05-S12 | A blank or mistyped currency box deletes that currency. | Removing a rate becomes an explicit "Remove" with a confirmation. | Needs the owner first: BF-19 (what a blank box means). |
| G05-P6 (blocker) | G05-S19 | "Set final rate" has no error handling, and "185000.50" becomes Rs 18,500,050. | Guarded write with busy state and toast; money box in interim mode. | Needs the BF-18 interim yes; BF-83 (reopening a confirmed request) untouched. |
| G06-P1 (blocker) | G06-S6 | When a later step of Approve fails, staff get a raw error and cannot tell what was done. | After the chain, one result line per step, the failed step named in plain words. | Go ahead with the report; a "Finish approval" button needs BF-10 and BF-12. |
| G06-P2 (blocker) | G06-S6 | For non-Accounts staff the vendor bill is refused and the message wrongly says nothing changed. | Two outcomes reported separately: "Approved. The vendor bill could not be posted from your account." | Go ahead with the words; who may approve is BF-10. |
| G06-P3 (blocker) | G06-S7 | Revise, Reject and Reopen fail silently for staff without the right. | Run them guarded; every failure reported. | Go ahead; showing or greying the buttons is BF-54. |
| G06-P4 (blocker) | G06-S18 | Saving the supplier form wipes its sync history. | Carry the stored sync fields through the form unchanged ("hidden is not zeroed"). | Needs the owner first: BF-142 (protecting supplier counters). |
| G06-P79 (blocker) | G06-S18 | The form says "no service ticked = hears about every request"; the server sends such a supplier nothing. | Make the sentence true today: "With no service ticked, this supplier receives no requests." | Go ahead with the words; requiring a service or adding "All services" is BF-133. |
| G07-P19 (blocker) | G07-S3 | If the pipeline settings cannot be read, a blank editable form opens and can be saved. | "Couldn't load" with Try again instead of the form. | Go ahead; what blank credential boxes mean is BF-77. |

#### S5 · Sign-in and staff

| Problem | Screen | What goes wrong today | Repair (screen layer only) | Owner decision |
|---|---|---|---|---|
| G01-P1 (blocker) | G01-S10 | New staff are told "connection problem" and cannot sign out. | Add Sign out to that card (also G01-P38); tell a refusal from a lost connection in words. | Go ahead with Sign out and the words; the "Confirm your email" step needs BF-51. |
| G14-P2 (blocker) | G14-S6 | A failed staff save shows nothing and can leave a half-created login. | Guarded save with a banner naming what failed and what was already done. | Go ahead; BF-52 for re-creating logins. |
| G14-P1 (blocker) | G14-S7 | Re-creating a login shows a password that does not work. | Say "This email already had a login; the password shown was not set." | Go ahead with the words; a one-click reset email needs BF-52. |
| G14-P40 (blocker) | G14-S25 | Editing a paused sheet connection switches it back on. | Carry the stored on/off state through the edit and show it in the form. | Needs a yes first: it changes a stored value, so the owner confirms it is a fault (D3-Q5). |

**Coverage.** 46 of the 48 blockers are in the safety batches (30 with "go ahead", 16 held for an owner answer). The 2 not in them need a business answer before any screen can change, so they are planned in their screen batch:

- G08-P1 on G08-S6 (batch 20): A booking's stage never moves: nothing on screen sets Processing, Travelling or Completed. A status control would write stages the business has never used, so it is BF-84's answer, not a repair. Waits for BF-84.
- G08-P2 on G08-S9 (batch 20): "Raise invoice" never links the invoice back to its booking. Storing the link writes a field on the booking, which BF-31 must approve; until then the booking keeps showing the estimate, labelled as such. Waits for BF-31.

## 4. What the owner must decide, and when

**In plain words.** Most questions can wait until the batch that needs them; that batch then ships with today's behaviour and honest words, and changes once you answer. A few must be answered before work starts, because the first batches depend on them. Each question below has a recommendation; reply with the id and your choice.

### 4.1 Before batch 0.1 starts

| Id | Question | Why now | Recommendation |
|---|---|---|---|
| **D3-Q1** | How do finished batches reach admin.mavensflytravel.com? The deploy workflow has not succeeded on `main` since 2 October, and a green run would also publish two months of unpublished database rules to production (BL, correction). | Building and checking can start without it, but no batch, not even a safety repair, can go live until it is settled. | Settle the pipeline and rules question first (compare the live rules, test away from the live database), then release batch by batch. This is outside the screen layer; it is listed so nobody assumes a batch is live because it is merged. |
| **D3-Q2** | May the "after" pictures of filled-in screens use obviously invented sample data (names like "Sample Customer A", amounts and numbers marked SAMPLE, kept in `tool/shots/` only)? The rule today is that no business figures are invented for screenshots (`test/admin_redesign_golden_test.dart:5-6`, GR item 20). | Without it, batch 0.1 can photograph only empty, loading and error states. | Yes, with the SAMPLE marking; fixtures never enter `lib/` or the website bundle. |
| **D3-Q3** | Seven screens cannot be drawn offline (the Settings first screen, booking detail, lead documents, the campaign routing panel, the procurement sub-dialogs, the lockout screen, the sign-in form, GR item 18). Photograph them through the emulator and a browser script (no app change), or add small injection points to their code? | They are needed for complete before pictures. | The emulator route in batch 0.1; injection points only inside the batch that touches those files anyway. |
| D2-Q3 | Add a size budget for the console's own part at today's 394,518 bytes, lowered after each trim. | Best set before the first part lands. | Yes (D2 §5.8), with a written temporary allowance of at most 20 KB during 0.3 and 0.4. |

### 4.2 Before the safety repairs

An unanswered item is held back; the rest of its batch goes ahead.

| Id | Question | Holds | Recommendation |
|---|---|---|---|
| **D3-Q6** | Until you answer BF-18, may a money, percentage or count box that would store a different number from the one typed stop the save and say how to type it? | 9 repairs in S2, S3 and S4 (G08-P3, G08-P4, G11-P61, G11-P1, G10-P6, G13-P2, G13-P3, G05-P4, G05-P6) | Yes. It changes nothing that saves correctly today. |
| **BF-19** | The Margins & currency form: wait for stored margins before Save is possible; ask before deleting a currency rate. | G05-P60, G05-P5 (S4) | Yes to both (the BF entry's own first choice). |
| **BF-116** | May empty selects on the booking service form stay empty instead of being set to their first option? | G08-P20 (S2) | Owner's call: BF-116 lists booking rules that read these values. |
| **BF-142** | May the supplier form stop wiping a supplier's sync history and counters? | G06-P4 (S4) | Yes. |
| **BF-01** | Correcting a saved quotation gives it a new number. Until you choose, may the screen say so under the Save button? | G03-P1 interim line (S1) | Yes to the line now (it is BF-01's own second choice, "the screen must say so before saving"). BF-01 itself can wait; the line stays until it is answered. |
| **D3-Q5** | Editing a paused lead-sheet connection switches it back on (G14-P40). Is that a fault to repair? | G14-P40 (S5) | Yes, it looks like a fault; it changes a stored value, so it is asked, not assumed. |
| **D3-Q7** | The import dialog lives in `lib/core/utils/export/import_preview.dart`, outside `lib/features/admin/`, although only console screens use it. May it be edited as part of this UI work (or moved under the console)? | G13-P1 (S3), batch 47 | Yes; it is used only by the console (checked with a search of `lib/`). |

### 4.3 Before the design system (batches 0.2 to 0.4) and batch 1

| Id | Question | Recommendation |
|---|---|---|
| **D2-Q1** (also D1 N12) | Dark mode: finish it with a full dark set, or remove the switch? | Finish it (it is on the keep list, KP-161). |
| **D2-Q2** | Where the new colours are declared so `check_contrast` measures them: a new block in `tokens.dart` (no existing line changed), or the console's own token file added to the check. | The new block in `tokens.dart`; it needs your yes because that file is locked by your 3 July 2026 directive. |
| D2-Q4 | Two small check extensions so the toolbar and motion guards can see the new parts. | Yes; until then the rules are held by hand and by the 390 px pictures. |
| **D3-Q4** | A button a person may not use: hidden, or greyed with one line saying why and whom to ask? The console's standing rule is "hidden" (backend-app-ux #15, GR §5.1); D1 rule 5 and the desk audit (#6) say "greyed with the reason". | One rule for the whole console: hide what a person can never do in their role; grey with the reason what they could do with a permission they lack. Which buttons fall where is BF-54. Needed before batch 1, because every screen batch places its buttons by this rule. |

**Batch 1 needs nothing else.** It keeps today's counts on the four tiles (BF-89), today's rule that staff see their own quotations (BF-58) and today's hiding of quotations with missing data (BF-80), with honest words where they surprise.

### 4.4 What can wait, and until when

The table lists every question a batch waits for, in whole (bold) or in part. Every other BF named in section 2 is "shapes it later": the batch ships with today's behaviour and words that say exactly what happens.

| Question | Before batch | What it decides there |
|---|---|---|
| **N2** Addresses as /admin?s=… with no server change (D1 §2.7) | 9 Console frame: addresses, top bar, account menu, leave check | the batch waits for it |
| **N1** Sidebar groups and business-word labels (D1 §2.2) | 10 Sidebar: five groups | the batch waits for it |
| N1 Sidebar groups and business-word labels (D1 §2.2) | 14 Enquiries list | only the new words wait; the batch ships with today's labels |
| N3 Write the quotation number into a booking added from a quotation | 20 Booking record | only that one link or button waits; the batch ships without it |
| N6 Edit customer and Reassign on a booking | 20 Booking record | only that one link or button waits; the batch ships without it |
| N7 Remove a service added by mistake | 20 Booking record | only that one link or button waits; the batch ships without it |
| N4 Add a supplier request with an issued voucher to Bookings | 25 Supplier request record | only that one link or button waits; the batch ships without it |
| **BF-10** Approving a supplier quote posts a vendor bill that the approver may not be allowed to post, and the message always says 'vendor bill posted' | 26 Supplier quotes and approval | the batch waits for it |
| **BF-17** 'Need booking' and 'Payment received' can be sent in any order, and twice | 27 Hold, issue, final rate, cancel | the batch waits for it |
| N10 Delete or only hide hotels | 31 Hotels | only that one link or button waits; the batch ships without it |
| **BF-19** The Margins & currency form can delete stored rates or save zero margins | 34 Registers, diagnostics, margins and currency | the batch waits for it |
| N8 Archive accounts and parties | 35 Customer and supplier accounts | only that one link or button waits; the batch ships without it |
| N9 Finish matching saves a record | 38 Bank and cash, matching the bank statement | only that one link or button waits; the batch ships without it |

**Shape later, never block** (136 questions): BF-02, BF-03, BF-04, BF-05, BF-06, BF-07, BF-08, BF-11, BF-12, BF-13, BF-15, BF-16, BF-18, BF-20, BF-21, BF-22, BF-23, BF-24, BF-25, BF-26, BF-27, BF-28, BF-29, BF-30, BF-31, BF-32, BF-33, BF-34, BF-35, BF-36, BF-37, BF-38, BF-39, BF-40, BF-41, BF-42, BF-43, BF-44, BF-45, BF-46, BF-47, BF-48, BF-49, BF-50, BF-51, BF-52, BF-53, BF-54, BF-55, BF-56, BF-57, BF-58, BF-59, BF-60, BF-61, BF-62, BF-63, BF-64, BF-65, BF-66, BF-67, BF-68, BF-69, BF-70, BF-71, BF-72, BF-73, BF-74, BF-75, BF-76, BF-77, BF-78, BF-79, BF-80, BF-81, BF-82, BF-83, BF-84, BF-85, BF-86, BF-87, BF-88, BF-89, BF-90, BF-91, BF-92, BF-93, BF-94, BF-95, BF-96, BF-97, BF-98, BF-99, BF-100, BF-101, BF-102, BF-103, BF-104, BF-105, BF-106, BF-107, BF-108, BF-109, BF-110, BF-111, BF-112, BF-113, BF-114, BF-115, BF-117, BF-118, BF-119, BF-120, BF-121, BF-122, BF-123, BF-124, BF-125, BF-126, BF-127, BF-128, BF-129, BF-130, BF-131, BF-132, BF-133, BF-134, BF-135, BF-136, BF-137, BF-138, BF-139, BF-140, BF-141, BF-143, BF-144. Each is named in the batch it shapes (section 2.2); until it is answered that batch shows today's behaviour in honest words. The safety items held for BF-01, BF-19, BF-116, BF-142 are listed in 4.2.

**Not touched by any screen batch** (2 of the 144 in BF today): BF-09 (booking, invoice and request numbers made in the browser; a clash check would be data-layer work, and the formats stay as they are) and BF-14 (which department an unrecognised supplier bill is booked to; it sits inside the approve chain, which the screens call unchanged). Questions FD and FE add to the register after this draft (BF-145 onwards) are not yet placed in a batch; they belong to batches 42 to 49.

## 5. Where D1 and D2 disagreed, and how this plan settles it

| Topic | D1 says | D2 says | This plan |
|---|---|---|---|
| Row actions on a phone card (KP-018) | Print and Duplicate move into the card's "More", two taps away, if the owner agrees (N5) | All five stay one tap from the card; four 44 px icons with their words fit in 358 px (D2 3.8) | **D2.** KP-018 is kept without a question; N5 is withdrawn unless the 390 px pictures of batch 1 show the four icons do not fit, in which case it is asked then. |
| A row click below 1200 px | Opens the record page | Peeks; the narrow peek is a `BottomSheet` (pinned by `app_table_widget_test` :413-434, GR §5.1 #10) | **Peek everywhere**: beside the list from 1200 px, as a sheet below it, full height on a phone, with "Open" as the sheet's main button. The pinned behaviour stays; the record is one tap further, as D1 intends. |
| Actions a person may not use | Greyed with the reason (rule 5) | Disabled state always carries its reason (3.0) | The console's standing rule is "hidden" (GR §5.1 #15). Asked once as **D3-Q4**. |
| The navy "Quotation" shortcut (G03-S2) | Not placed in the new top bar | n/a | **Kept** as a quiet "New quotation" beside Find (top of the drawer on a phone), so no existing shortcut disappears. |
| Order of the shell work | Nav-0 to Nav-6 as their own sequence | Shell as step 5(d), after the sales screens | Shell (batches 8 to 12) right after the quotation batches and before Home, because Home's tiles and the Related links need addresses. |
| Safety repairs | not covered | Money box "interim mode" (3.6) | Done as early batches S1 to S5, in today's look, before 0.2; their logic is reused by the 0.4 parts. |
| Website catalogue and campaign flows | Left open until FD and FE (D1 §4.5) | n/a | Completed from FD and FE: every "live now" sentence must match what really happens (FD F1): until BF-123 is answered the editors say "Saved" and make no claim about the website (batches 42 to 46); the campaign editor says which fields change a live page at once (FE-1), and "Publish changes" on a live campaign waits for BF-91 (batch 49); the routing panel is locked until loaded (FE-8). |
| BF-53 before the sidebar | Nav-2 needs N1 and BF-53 | n/a | Only **N1** holds batch 10. The regrouping keeps every gate exactly, whatever BF-53 says; BF-53 shapes only the permission editor in batch 50. |
| Quotation sub-page name | "Bookings and vouchers" as one list with a "Vouchers issued" filter | Tabs never nest (3.13) | Same: batch 2. |

---

## 6. What each design skill changed in this draft

- **interface-design.** Started from the person (an agent between WhatsApp calls, an accountant at month end) and the job each screen exists for, which turned 369 screens into 25 patterns with one focal point each: the main button column in every table is that focal point, named before anything else. "States are not optional" produced the four-state contract per screen (loading, empty, error, success) and the rule that a row may only list what differs from its pattern. "Use what exists" kept AppTable, the builder's step rail, runGuarded, confirmDialog and the Material widgets the tests pin, and ruled out new packages. The squint and token tests were applied to the patterns: one depth strategy, colour only for meaning, sentence case.
- **steve-jobs-design-review.** Forced the cut list. Each screen had to state its One Thing in a few words (the main button column), and every screen that could not became "none (read-only)" instead of an invented action. Subtraction decided: the console's own Back and Forward arrows, the second tab bar in Quotations, the three save models on Settings, two search boxes on one page, three export buttons, seven "Move to:" chips, and the icon-only actions on campaign cards are cut or folded. "Show me what happens when it fails" is why every safety repair is about a failure path, and why they come before the new look. "Demo or it doesn't exist" is the screenshot rig as batch 0.1 and the rule that no batch is done without before and after pictures on a phone.
- **redesign-existing-projects.** Scan, diagnose, fix, never rewrite: every batch improves the screen in place and keeps its behaviour, labels and wire values; the old kit is deleted only as its last user moves (batch 56). Its audit list added the checks against dead buttons (every disabled control carries a reason), missing states (skeletons, designed empty states), the active-page indicator (the rail's selected row kept in view), "Oops"-style errors (plain sentences with "Details"), and title case (sentence case everywhere except pinned labels).
- **impeccable.** Classified the console as Operate mode: earned familiarity over novelty, standard affordances, density where data lives and air where decisions are made, motion only to show state. Its "harden" checklist shaped section 3 (errors, edge cases, double presses, slow connections) and its rule of bounded verification shaped section 2.0: one batched round of pictures at both widths per batch, fix, confirm once, stop.

### Design review of this plan (steve-jobs-design-review format)

**Verdict:** NOT DONE until the owner decisions in section 4.1 to 4.3 are answered and batch 0.1's before pictures exist (score 7/10: two of the seven diagnostic rows fail today: there is no working demo on the real device, and the reviewer has not used it cold).
**The One Thing:** a travel agent can find any record, see what it is waiting for, and do the next step with one button, on a desk or a phone, without losing work or money.
**Keeps its promise?** Yes on paper: every screen has one main button and four designed states, every blocker that is a screen fault is repaired first, and no business rule is changed without its BF answer. Not yet proven: no picture exists.
**Cut list:** console Back/Forward arrows; the group word in the top bar; the second tab bar in Quotations; duplicate search boxes and export buttons; the seven "Move to:" chips; icon-only send buttons; capitals as hierarchy; the unused "Mavens Live" token file.
**Fix list (ranked):** (1) answer D3-Q1, D3-Q6, D2-Q1, D2-Q2, D3-Q4; (2) run batch 0.1 and look at the 390 px pictures; (3) ship S1 to S5; (4) prove the patterns on batches 1 to 4 before scaling to the desk and accounts.
**Back of the fence:** the front-door pages, the empty and error states of every list, the activity log and the settings pages get the same care as the quotation list; they are where today's console is plainest.
