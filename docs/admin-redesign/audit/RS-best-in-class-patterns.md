# RS: Best-in-class admin console patterns, and what MavensFLY should take from them

Research for the MavensFLY admin console redesign, written 3 December 2026. Read-only: nothing under lib/, test/, server/ or tool/ was changed.

**Web access: available.** Every pattern credited to Linear, Stripe, Notion, HubSpot, Material, WCAG, Primer or NN/g cites a URL I opened and read in this run (list in §0). A claim marked *(general knowledge)* was not read from a page in this run. Every claim about today's console cites `path:line` in this repository.

## Summary for synthesis

What a designer must carry into the redesign plan. Verdicts: ADOPT = take as is, ADAPT = take with a MavensFLY change, AVOID = do not build.

1. **Every screen and record gets an address.** Today the whole console is one URL (`/admin`, lib/core/routing/app_router.dart:84) and sections are an index into a list (admin_dashboard.dart:297). Stripe ties tabs and detail views to routes so Back, bookmarks and shared links work (docs.stripe.com/stripe-apps/patterns/full-page-apps). ADOPT, but see the routing constraint in §1.6: app_router.dart is shared with the public site and is guarded by check_routes_parity and the SPA-fallback check.
2. **Navigation: keep the grouped navy rail; make it shorter.** There are 37 entries in 3 groups, all always open (admin_dashboard.dart:115-251, 477-483). Take three ideas. Collapsible group headers (Notion), a **Pinned and recent** block at the top (Stripe "Shortcuts", Notion Recents/Favorites), and a **Ctrl+K quick find** for customers, phone numbers, quotation, booking and invoice numbers, PNRs and sections (Linear, Notion). The breadcrumb today is the group name in capitals ("OPERATIONS", admin_topbar.dart:127). It should name the list and the record instead ("Bookings › MFLY-BKG-…").
3. **Lists: one list grammar on AppTable**, which 6 screens already use (app_table.dart). Keep its search, sort, column chooser, select-the-filtered-set rule, peek and export. Add three things. Filter **chips** that show their value and a **Clear filters** link (Stripe), replacing the `FilterDropdown` that reads "Status: All statuses" (admin_ui.dart:607). **Saved views as tabs** (HubSpot pins 5). The Booking CRM's 11 lenses (admin_booking_crm.dart:39-55) are already saved views without the tab bar. And a **row overflow menu** in place of the 560px action cluster (admin_quotation_list.dart:511). Rule: every action a row button runs must stay one click away.
4. **KPI strip: the count a tile shows must equal what clicking it shows.** Today it does not. "Sent to customer" counts sent plus follow-up (admin_quotation_list.dart:631-635) but its click filters to Sent only (656). "Confirmed" counts 4 statuses (admin_quotation_models.dart:80-84) but its click filters to 1 (664). The Booking CRM gets this right: tile and list run the same function (admin_booking_crm.dart:129-131).
5. **Detail pages: a header with the status and one primary action. Sections down the page on a phone; a side column on desktop.** The booking detail is a 760px dialog with 8 stacked sections and the activity timeline last (booking_detail.dart:84-110). Its "Cancel booking" sits beside "Close" (booking_detail.dart:115-129). Copy the HubSpot record layout: key facts on the left, activity in the middle, related items on the right (knowledge.hubspot.com/records/work-with-records). ADAPT: the dialog becomes a routed page on a phone and a wide side panel on desktop.
6. **Forms and wizards.** The quotation builder is already the best screen in the console. It has a validity-aware step rail (admin_quotation_builder.dart:3445-3599), a sticky action bar with one primary (3608-3833), "To save, still needed: …" on every step (602, 3821-3828), an autosave chip (1054-1085), restore (1090-1137) and keyboard shortcuts (1161-1182). Missing: **no unsaved-changes guard anywhere**. There are 0 `PopScope` in lib/features/admin. Esc on step 1 leaves at once (1175-1180), and a saved quotation has no autosave (159). Stripe's FocusView asks before closing a task (`confirmCloseMessages`).
7. **Feedback: say the result, offer Undo when the action can be reversed, never show a raw exception.** Today there are 305 `SnackBar(` call sites, 0 `SnackBarAction` (no undo anywhere) and 12 raw `Failed: $e` / `$e` texts (e.g. admin_ui.dart:769, 374). Stripe toasts: 30 characters or fewer, 4 s, 6 s with an action, a pending toast stays until it is updated. Banners are for problems that persist. WCAG 4.1.3 requires these messages to be announced.
8. **Empty, loading and error are three different states, in that order of checks.** Write empty states as title and action that answer each other, with a description under 14 words (Stripe). A list that is empty because of filters must not invite you to create the first record. Today the quotation list does exactly that: its dropdown filters run outside the table, so a filtered-out list reads "No quotations / Quotations you prepare will appear here." (admin_quotation_list.dart:179-188, 512-515). Skeletons exist and are good: shown after a 200 ms delay and static under reduced motion (admin_ui.dart:472-520). ADOPT that pattern everywhere.
9. **Status: one vocabulary of 6 meanings, written as words, in readable type.** `StatusTone` already defines 6 meanings (admin_ui.dart:108-135) and lines up with Stripe's 6 badge types. Only 3 call sites use it. The Booking CRM keeps its own colour switch (admin_booking_crm.dart:200-214). Pills render at **8.5 px in capitals** (admin_ui.dart:170-174). There are 30 font sizes under 10 px in the console. Minimum for the redesign: 11-12 px, sentence case.
10. **Confirmation proportional to damage.** No confirmation for actions that can be reversed (offer Undo instead). A simple dialog whose button names the action ("Delete invoice", never "Yes" or "OK") for one record. Type-to-confirm only for wide or permanent damage: HubSpot makes you type the record count for a bulk delete; Primer reserves typing for repository-wide impact. Today `confirmDialog` defaults its button to 'Delete' (admin_ui.dart:718), and "Discard draft" has neither a confirmation nor an undo (admin_quotation_list.dart:325-328, 771).
11. **Permissions: hide what a person can never open; show what they cannot do in business words.** The sidebar already hides what is gated (admin_dashboard.dart:484-486). But staff see raw permission keys: "View only — changes need "bookings.update"." (admin_booking_crm.dart:333).
12. **Responsive: 390 px is a working width, not an overflow case.** Today there are about 11 different breakpoint values (640, 420, 720, 1100, 760, 940, 980, 1080, 1180, 560, 400) and two classes both named `AdminBreakpoints` (admin_tokens.dart:189-194 and widgets/admin_responsive.dart:24-29). The quotations table needs about 1,640 px before it scrolls sideways: 9 columns at 120 px plus a 560 px action slot (app_table.dart:329-339, admin_quotation_list.dart:511). Use the Material width classes: under 600 phone (lists become cards, drawer navigation, full-screen sheets); 600 to 839 tablet; 840 and over desktop; 1200 and over desktop with a side peek. WCAG 1.4.10 lets a data table scroll in two directions, but not the search, filters or pagination around it.
13. **Keyboard: Ctrl+K quick find, "?" for the shortcut list, the builder's shortcuts kept.** Flutter's built-in Shortcuts and Actions are enough; no package is needed. Write key names as plain text ("Ctrl+K"): every character must exist in Montserrat and Nunito (tool/build/check_glyphs.mjs). Never U+2192 "→"; use "›" (U+203A).
14. **Dark mode: ADAPT (keep only with a dark set from day one, else drop).** Today's dark palette works (console_palette.dart, toggle in admin_topbar.dart:193-201). The newer "Mavens Live" `AdminColors` has no dark values at all (admin_tokens.dart:20-60). Owner decision: either the v2 token set ships light and dark together and check_contrast covers both, or the toggle is removed. A half-dark console is worse than none.
15. **Motion: feedback only, 100-200 ms; never move content around.** This matches what the console already does (AppMotion.uiFast 110 ms and uiBase 160 ms, tokens.dart:473-474; rail hover 160 ms, admin_sidebar.dart:222). Material's short durations are 50-200 ms. Note that tool/build/check_motion.mjs **skips lib/features/admin** (check_motion.mjs line `const SKIP`). The redesign's loops (skeleton pulse) must read reduced motion on their own, as ConsoleTableSkeleton does.

**Key numbers:** 37 nav entries, 3 groups, 1 URL. AppTable on 6 screens: 38 px rows, 50 per page, peek beside the table at 1180 px and over, otherwise an 82% bottom sheet. 305 snackbars with 0 undo. 112 `showDialog`, 21 `confirmDialog`. 0 unsaved-changes guards. 1 screen with shortcuts. 12 raw-exception messages. 30 font sizes under 10 px. About 11 breakpoints. Bundle: main.dart.js.br is 1,007,011 of 1,050,000 bytes (43 KB headroom, BL-baseline). The console is a deferred library (app_router.dart:84-95, `admin.loadLibrary`) of 394,518 bytes with no budget of its own. So no heavy package goes anywhere near main.dart.js, and console-only code has more room but still costs load time.

**Hard constraints touched (see §17):** per-screen URLs touch the shared router. Undo must never fake reversing a server action: numbering, a booking created by a confirmed status, vouchers. Error messages map server codes to words without changing the codes. The print-language gate and the PDF themes stay exactly as they are.

---

## 0. Sources read in this run

Stripe (Stripe Apps design patterns are the public written form of Stripe Dashboard conventions):
- https://docs.stripe.com/stripe-apps/patterns
- https://docs.stripe.com/stripe-apps/style
- https://docs.stripe.com/stripe-apps/patterns/full-page-apps
- https://docs.stripe.com/stripe-apps/patterns/lists
- https://docs.stripe.com/stripe-apps/patterns/filter-controls
- https://docs.stripe.com/stripe-apps/patterns/action-buttons
- https://docs.stripe.com/stripe-apps/patterns/back-link
- https://docs.stripe.com/stripe-apps/patterns/communicating-state
- https://docs.stripe.com/stripe-apps/patterns/empty-state
- https://docs.stripe.com/stripe-apps/patterns/loading
- https://docs.stripe.com/stripe-apps/patterns/progress-stepping
- https://docs.stripe.com/stripe-apps/components/focusview.md?app-sdk-version=9
- https://docs.stripe.com/stripe-apps/components/badge.md?app-sdk-version=9
- https://docs.stripe.com/stripe-apps/components/toast.md?app-sdk-version=9
- https://docs.stripe.com/dashboard/basics
- https://docs.stripe.com/dashboard/search

Linear:
- https://linear.app/now/how-we-redesigned-the-linear-ui
- https://linear.app/now/behind-the-latest-design-refresh
- https://linear.app/changelog/2024-12-18-personalized-sidebar
- https://linear.app/enablement/guides/navigating-linear
- https://linear.app/docs/conceptual-model (no navigation content; not cited further)
- Not reachable: linear.app/docs/peek and linear.app/docs/peek.md both returned 404. Peek is described from search-result summaries only and marked so.

Notion:
- https://www.notion.com/help/navigate-with-the-sidebar
- https://www.notion.com/help/duplicate-delete-and-restore-content

HubSpot:
- https://canvas.hubspot.com/ answers 301 to blog.hubspot.com/website/design-system. **The public Canvas design-system site no longer exists.** HubSpot's public guidance now lives in its developer UI-extension docs and its knowledge base:
- https://developers.hubspot.com/docs/apps/developer-platform/add-features/ui-extensions/ui-components/standard-components/empty-state
- https://developers.hubspot.com/docs/apps/developer-platform/add-features/ui-extensions/ui-components/patterns/tables
- https://knowledge.hubspot.com/records/manage-saved-views-in-the-updated-index-page
- https://knowledge.hubspot.com/records/work-with-records
- https://knowledge.hubspot.com/records/bulk-edit-records

Material and Android (m3.material.io renders with script and returned only its title, so the same guidance was read from Material's own repository and Android docs):
- https://raw.githubusercontent.com/material-components/material-components-android/master/docs/components/Snackbar.md
- https://raw.githubusercontent.com/material-components/material-components-android/master/docs/theming/Motion.md
- https://developer.android.com/develop/adaptive-apps/guides/use-window-size-classes?hl=en
- https://developer.android.com/codelabs/adaptive-material-guidance?hl=en

WCAG 2.2 (W3C Understanding documents):
- https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html (2.5.8)
- https://www.w3.org/WAI/WCAG22/Understanding/status-messages.html (4.1.3)
- https://www.w3.org/WAI/WCAG22/Understanding/error-suggestion.html (3.3.3)
- https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html (2.4.11)
- https://www.w3.org/WAI/WCAG22/Understanding/redundant-entry.html (3.3.7)
- https://www.w3.org/WAI/WCAG22/Understanding/reflow.html (1.4.10)
- https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions.html (2.3.3)

Confirmation and deletion:
- https://www.nngroup.com/articles/confirmation-dialog/
- https://primer.style/product/scenario-patterns/delete
- https://primer.style/product/components/confirmation-dialog/guidelines

## How the verdicts were decided

A pattern is ADOPT when it fits all of these:
- Flutter web, with no new heavy package (main bundle headroom is 43 KB; the console's deferred part has no budget but loads on every staff sign-in).
- Montserrat and Nunito only, and every rendered character must exist in both (check_glyphs.mjs).
- Works at desktop and at 390 px.
- Non-technical travel staff can use it without training.
- English UI.
- Nothing in it touches the hard constraints (numbering, pricing, voucher money rules, error codes, gateway contract, PDF designs, print-language gate, the KEEP list).

ADAPT means the idea is right but MavensFLY needs a change. AVOID means it costs more than it gives this team.

---

## 1. Navigation model

### 1.1 Grouped sidebar

**Best consoles.** Linear's sidebar separates personal work ("Inbox: shows updates that need your attention", "My Issues: shows work assigned to you") from shared workspace and team areas (linear.app/enablement/guides/navigating-linear). Stripe's first sidebar section holds the everyday objects (Balances, Transactions, Customers, Product catalog). Then comes a "Shortcuts" section of pinned and recent pages, then "Products", with rarer products behind **More** (docs.stripe.com/dashboard/basics). Linear's 2026 refresh made the sidebar "a few notches dimmer, allowing the main content area" to take precedence, under the principle "Don't compete for attention you haven't earned" (linear.app/now/behind-the-latest-design-refresh). Linear also lets each person "hide items you don't need frequently behind a More menu" (linear.app/changelog/2024-12-18-personalized-sidebar).

**MavensFLY today.**
- 37 entries in three groups headed in capitals: 'OPERATIONS' (13 entries including Quotations), 'ACCOUNTING' (16) and 'MANAGE' (8). Sources: admin_dashboard.dart:115-251 and 477-483; group order in widgets/admin_nav_config.dart:64.
- The group headers are plain text (admin_sidebar.dart:119-131). They cannot be collapsed.
- The rail is a navy gradient in both brightnesses: 248 px open, 72 px icon-only (admin_sidebar.dart:5-21, 72). In icon-only mode each icon has a tooltip (293-305).
- A person only sees what they may open. The list is filtered before the sidebar gets it (admin_dashboard.dart:484-486, 500-512).
- Labels mix business words with vendor and technical names: 'Twilio / WhatsApp Setup', 'Vendor WA Templates', 'Posting Center', 'System Logs' (admin_dashboard.dart:237-247).

**Benefit for staff.** A sales agent uses about five screens all day. The other 32 entries are noise to scroll past on a laptop and in the phone drawer.

**Verdict: ADAPT.**
- Keep the navy rail: it is the brand moment.
- Reorder each group by how often it is used.
- Put the owner's setup screens behind one "Setup" entry with its own sub-list, like Stripe's "More".
- Rename vendor and technical names into business words. For example, "WhatsApp connection" instead of 'Twilio / WhatsApp Setup', and "Activity log" instead of 'System Logs'. These are suggestions; final words are the owner's call.
- Do not let people reorder entries on their own. A shared desk where everyone's sidebar differs makes phone support ("click the third item") impossible. Pinning (§1.5) gives the same benefit.

### 1.2 Collapsible groups

**Best consoles.** Notion: "Click on the name of a sidebar section" to collapse it, and each section's "Show" setting limits how many pages appear before a "More" link (notion.com/help/navigate-with-the-sidebar).

**MavensFLY today.** No group collapses (admin_sidebar.dart:102-143). An Accounts user sees all 16 ACCOUNTING entries at all times.

**Benefit for staff.** Accounts staff, who see 16 or more entries, can fold away MANAGE. A super admin's 37 entries fit on one laptop screen.

**Verdict: ADOPT.**
- Collapse state is per person, kept in localStorage like the brightness preference is today (console_palette.dart:215-236).
- The group holding the current screen is always open.
- In the 72 px icon rail, groups show as a divider only, as they do today (admin_sidebar.dart:111-117).

### 1.3 Breadcrumbs

**Best consoles.** In Stripe, a detail view carries breadcrumbs back to its list ("Customers" › customer name) because "the tab bar isn't visible. The breadcrumb provides the path back to the list" (docs.stripe.com/stripe-apps/patterns/full-page-apps). Back links must "Clearly label where the user is navigating to" (docs.stripe.com/stripe-apps/patterns/back-link).

**MavensFLY today.**
- The top bar shows the group name in capitals, then a chevron, then the section title (admin_topbar.dart:120-138), for example "OPERATIONS › Booking CRM".
- Tapping the group jumps to the first section of that group (admin_dashboard.dart:554-558). The group is not a place, so that jump goes somewhere the person did not ask for.
- Below 760 px the group crumb is hidden (admin_topbar.dart:78, 120).
- Records (bookings, quotations) open as dialogs or pushed routes outside this bar: booking_detail.dart:33-41, admin_quotation_list.dart:260-261. So the bar never says which record is open.
- The console's own Back and Forward buttons, with the tooltips "Nothing to go back to" and "Nothing ahead" (admin_topbar.dart:109-118), exist because the browser's Back leaves the console (admin_dashboard.dart:261-267).

**Benefit for staff.** "Where am I and how do I get back to my list" answered in one glance. The record number is visible to read out on the phone.

**Verdict: ADAPT.**
- The breadcrumb is list › record: "Quotations › MFLY-UMR-2026-0042 — Ahmed Khan". Drop the group crumb.
- On a phone show only "‹ Quotations" as a back link, with the record title as the page title. Use "‹" (U+2039) or a chevron icon, never "←" or "→".
- Once screens have URLs (§1.6), the browser Back button works again and the console's own Back and Forward pair can go.

### 1.4 Command palette / Ctrl+K quick find

**Best consoles.**
- Linear: "Press Cmd + K on Mac or Ctrl + K on Windows, then type the page or action you need". "/" searches issues, and an issue can be found "by its identifier" (linear.app/enablement/guides/navigating-linear).
- Notion: "cmd/ctrl + K: open search", which can "jump to a recently visited page" (notion.com/help/navigate-with-the-sidebar).
- Stripe's search accepts card last-4 digits, receipt numbers, names and dates. "Use object identifiers ... to take you directly to the object". Search terms live in the URL, so a search can be bookmarked or shared (docs.stripe.com/dashboard/search).

**MavensFLY today.**
- No search exists in the shell. The top bar holds trail buttons, breadcrumb, date chip, bell, brightness toggle, website link and account menu (admin_topbar.dart:101-217).
- Search exists only inside each table (app_table.dart:502-544). Its hint text is per screen, e.g. 'Search number, customer…' (admin_quotation_list.dart:507) and 'Booking, customer, PNR, invoice…' (admin_booking_crm.dart:358).
- The Booking CRM already builds the "deep" index a quick find needs: PNRs, supplier references and every service field, as a hidden column (admin_booking_crm.dart:646-672).

**Benefit for staff.** A customer calls with a phone number or a PNR. Today the agent must guess which section holds the record, open it, then search. Quick find makes that one box from anywhere.

**Verdict: ADAPT.**
- Build a **Find** box in the top bar (a full-width search screen on a phone) that also opens with Ctrl+K and with "/".
- Scope it to records and sections first: customer name or phone, quotation, booking, invoice or voucher number, PNR, and section names.
- Do not offer a general "run any command" palette. Typed commands suit engineers, not travel agents, and every action already has a button.
- Show "Recent" (§1.5) when the box is empty.
- Results open the record's URL.
- Constraint: it searches data the person may already see (the same scoping the lists use, e.g. admin_quotation_list.dart:175-177). It adds no new gateway action unless one already exists.
- On screen, write "Ctrl+K", never "⌘K": that glyph is not verified to exist in both bundled fonts (check_glyphs.mjs).

### 1.5 Recent items / pinned

**Best consoles.** Stripe: "Use the Shortcuts section to display your pinned and most recently visited pages. After you visit a page, it appears under this section, where you can pin it" (docs.stripe.com/dashboard/basics). Linear and Notion have Favorites (linear.app/enablement/guides/navigating-linear; notion.com/help/navigate-with-the-sidebar).

**MavensFLY today.** None. The only memory of where someone has been is the Back trail (admin_dashboard.dart:267-295), and it is lost on reload.

**Benefit for staff.** A booking worked on all week, or the file of a group departing Friday, is one click away.

**Verdict: ADOPT, small.**
- The last 5 records opened plus up to 5 pins, per person, in localStorage. Wrap every read in try/catch, the way the quotation banner already does (admin_quotation_list.dart:122-124).
- Show them in quick find when it is empty, and as a short "Pinned" block at the top of the rail.
- Never store money or customer data beyond number and name.

### 1.6 Per-screen URLs

**Best consoles.** Stripe: routing "gives users bookmarkable URLs, browser back/forward navigation, and shareable links to specific tabs". A detail view is "its own route" (docs.stripe.com/stripe-apps/patterns/full-page-apps).

**MavensFLY today.**
- One route, `path: '/admin'` (lib/core/routing/app_router.dart:84), loaded as a deferred library (app_router.dart:85-95).
- The section is `int _index` (admin_dashboard.dart:297). Reloading always returns to Dashboard.
- A notification about a booking opens a dialog (admin_dashboard.dart:705-713, booking_detail.dart:33-41). Nobody can send a colleague a link to booking MFLY-BKG-….
- AppTable remembers search, sort and page per session only, deliberately not persisted (app_table.dart:182-185).

**Benefit for staff.**
- Paste a link in the staff WhatsApp group and the colleague lands on the record.
- Reload no longer loses your place.
- Browser Back works.

**Verdict: ADAPT (needs an owner decision).**
- `app_router.dart` also declares the public routes. It is checked by `check_routes_parity.mjs` (53 declared paths) and `check_spa_fallback.mjs` (BL-baseline.md). "Not public routes" is a hard constraint.
- Option A: sub-routes under `/admin/...`. This touches app_router.dart, and admin.mavensflytravel.com must serve the app for those paths.
- Option B: the console reads its section and record from the query string of `/admin` (for example `?s=bookings&id=MFLY-BKG-…`) inside AdminScreen. This leaves app_router.dart's route table alone. I believe go_router exposes the current URI to the subtree *(general knowledge)*; to be confirmed.
- Either way: record numbers appear in URLs exactly as issued (MFLY-… formats unchanged, only URL-escaped). Opening a URL for a record the person may not see shows the same "no access" words as the section gate, never the record.

---

## 2. List pages

### 2.1 Filter bar

**Best consoles.** Stripe's filter chips have two states:
- A suggested chip ("+" opens a menu).
- An active chip, which shows the chosen value with a clear "x".

A **Clear filters** link appears "only when at least one filter is active". Filter labels "match the column names". Data is filtered before it reaches the table, so counts and pagination stay true (docs.stripe.com/stripe-apps/patterns/filter-controls). HubSpot pairs quick filters with an "Advanced filters" panel (knowledge.hubspot.com/records/manage-saved-views-in-the-updated-index-page).

**MavensFLY today.**
- Filters are `FilterDropdown`s whose every item renders as "label: value", e.g. "Status: All statuses", "Client: All" (admin_ui.dart:597-611; admin_quotation_list.dart:405-425).
- The Booking CRM has five: "View", "Service", "Status", "Payment", "Travel" (admin_booking_crm.dart:455-506).
- There is no "Clear filters" anywhere.
- On the quotation list the dropdowns sit in the page header with the "New quotation" button (admin_quotation_list.dart:399-445), not above the table they filter.
- The table's own row count, "N rows" or "X of N", counts only the search, not the dropdowns (app_table.dart:545-551), because the dropdowns filter outside it (admin_quotation_list.dart:179-188).

**Benefit for staff.** You see at a glance which filters are hiding rows, and clear them in one click instead of resetting five dropdowns.

**Verdict: ADOPT.**
- Chips row directly above the table, with active chips showing their value and an "x".
- "Clear filters" appears only when a filter is on.
- Filters move into AppTable, so the count reads "12 of 140 bookings" honestly.
- On a phone the chips scroll sideways in one line, and "Filters (2)" opens a full-screen sheet.
- Use Icons.close for the "x", not a text glyph.

### 2.2 Saved views

**Best consoles.** HubSpot index pages:
- Views are tabs. "Up to 5 tabs automatically remain pinned"; a sixth closes the first.
- "If you drag a tab to the leftmost position, it will become the default view."
- Filter and display changes "are automatically saved for your user profile".
- Views can be Private, Team or Everyone.

Source: knowledge.hubspot.com/records/manage-saved-views-in-the-updated-index-page.

**MavensFLY today.**
- The Booking CRM already has 11 named views: "Needs attention", "Departing today", "Tomorrow", "Next 7 days", "Check-ins today", "Awaiting supplier", "Overdue tasks", "Payment outstanding", "Refund owed", "Ready to travel" and "All bookings" (admin_booking_crm.dart:39-55).
- They are reached two ways: through the tiles (384-428) and through a "View" dropdown (462-468).
- The quotation list has none beyond the KPI tiles (admin_quotation_list.dart:627-678).

**Benefit for staff.** Each desk opens straight onto its question ("what departs tomorrow"), not onto a list it must filter every morning.

**Verdict: ADAPT.**
- Provide **fixed, team-wide views** defined in code, shown as tabs or chips: the Booking CRM lenses, and for quotations "Drafts / Sent / Follow-up / Confirmed / All".
- Remember the last view per person.
- Do not build user-created, shared views. That is a data-model feature (who owns a view, who sees it) with no backend for it today, and staff can live without it.

### 2.3 Search

**Best consoles.** Stripe search shows top results immediately and supports field filters ("amount:", "email:", "status:"). The terms live in the URL (docs.stripe.com/dashboard/search).

**MavensFLY today.** AppTable search is good:
- Every word must match ("khan hotel" finds rows with both) (app_table.dart:119-148).
- Hidden columns are searched (138-139).
- 250 ms debounce (266-278).
- Clear button (523-537).
- An honest empty result: "Nothing matches "…"" / "N rows are loaded — the search is hiding them, nothing is missing." / "Clear the search" (app_table.dart:944-970).
- The 260 px fixed width (509) is wider than the room it has at 390 px once padding is taken off; it then wraps to its own line.

**Benefit for staff.** Search by what the customer says on the phone: name, phone, PNR, number.

**Verdict: ADOPT as is.** Make the field full width under 600 px. Put the search text in the URL with §1.6. No field-prefix syntax ("amount:"): it is engineer grammar.

### 2.4 Sortable columns

**Best consoles.** Stripe's DataTable shows "sortable columns, status indicators, and clickable rows" (docs.stripe.com/stripe-apps/patterns/full-page-apps).

**MavensFLY today.**
- Every header sorts on tap, with an up or down arrow icon on the sorted column (app_table.dart:775-802).
- Dates sort by value, not by text (84-86, e.g. admin_quotation_list.dart:536).
- Nothing marks a header as sortable before it is tapped. No hover state on headers beyond the InkWell.

**Benefit for staff.** "Who travels first" and "biggest balance first" without exporting to Excel.

**Verdict: ADOPT.** Show a faint sort icon on hover (desktop). Give the header a readable 12 px label. Announce "Sorted by Date, newest first" as a status message (WCAG 4.1.3, w3.org/WAI/WCAG22/Understanding/status-messages.html). On phone cards, sorting moves into a "Sort" control in the filter sheet.

### 2.5 Row hover actions and the overflow menu

**Best consoles.**
- HubSpot: "A row should only contain a button if there's an action directly associated with the row". Use extra-small secondary buttons, right-aligned. Put long content "in a Panel that opens from the row" (developers.hubspot.com/…/patterns/tables).
- Stripe gives one primary action per page header; a detail view lists "the primary action first" (docs.stripe.com/stripe-apps/patterns/action-buttons).

**MavensFLY today.** The quotation row holds, all at once:
- a filled "Open / Edit" button;
- an outlined "Download PDF" button;
- Print, WhatsApp and Duplicate icons;
- a "More actions" menu with "Preview PDF / Copy link / Email";
- **plus** the table's own "Open" icon, so "Open" appears twice in one row.

Sources: admin_quotation_list.dart:797-938 and app_table.dart:890-902. This needs a 560 px slot (admin_quotation_list.dart:511). It is drawn inside a `FittedBox(fit: BoxFit.scaleDown)` (839-842), which shrinks the buttons and their text when the slot is tighter. A filled primary button on every row means the page has 50 primary buttons.

**Benefit for staff.** A calmer list where the customer name and amount are what you read first, and one obvious way into a quotation.

**Verdict: ADAPT, within the KEEP rule.** Open, Edit, Download, Print, WhatsApp and Duplicate must stay one click from the row.
- A click on the row opens it. The row is the Open/Edit control, and keyboard Enter does the same.
- Show 2 icon buttons on the right: Download PDF and WhatsApp.
- A "⋯" overflow holds Print, Duplicate, Preview PDF, Copy link and Email.
- On desktop, show the icon buttons on hover and focus, but **always visible on touch and under 600 px**, because hover does not exist on a phone *(general knowledge)*.
- Each icon target is at least 24 x 24 CSS px (WCAG 2.5.8, w3.org/WAI/WCAG22/Understanding/target-size-minimum.html); 32 px or more is better for fingers.
- Disabled PDF actions keep their reason ("PDF not stored yet — save the PDF to Drive first", admin_quotation_list.dart:801) and the "PDF stored / No PDF yet" column (587-611).
- Remove the duplicate table-level "Open" icon whenever the row has its own open action.

### 2.6 Bulk actions

**Best consoles.** HubSpot:
- The header checkbox selects the current page.
- A "Select all [number] [records]" link selects the whole view.
- The toolbar offers Assign, Edit, Delete and Create tasks.
- Bulk delete "enter the number of records and click Delete", and it is "a restorable delete".

Source: knowledge.hubspot.com/records/bulk-edit-records.

**MavensFLY today.** AppTable's rules are already best in class:
- Select-all selects **the filtered set** (app_table.dart:25-29, 753-765).
- The bar states rows the filter hides: "N selected (M not shown by this filter)" (653-658).
- Destructive bulk actions are outlined in red and confirm by default (666-682, 702-725).
- A screen with a better dialog can switch the generic one off (108-116).
- Weakness: the generic confirm title is "{label} N rows?" and its button repeats the label (707-717), but it says nothing about what is lost.

**Benefit for staff.** Assigning 20 new leads, or exporting a week's departures, in one go.

**Verdict: ADOPT the existing model.** Change the generic dialog to name the record type and the consequence ("Delete 4 leads? Their notes and follow-ups go too."). Use type-the-count only where nothing can be restored (§10).

### 2.7 KPI strip

**Best consoles.** Stripe overview tabs "Lead with a high-level overview and let users discover details" (docs.stripe.com/stripe-apps/patterns/full-page-apps). *(General knowledge:)* a metric tile that opens a list must open exactly the rows it counted.

**MavensFLY today.**
- The quotation list has four `StatCard`s, "Drafts", "Sent to customer", "Confirmed" and "Follow-up needed", with captions "waiting for reply", "bookings created" and "follow up soon" (admin_quotation_list.dart:644-674).
- Two of them disagree with their own click:
  - "Sent to customer" counts sent plus follow-up (631-635) but filters to Sent only (656).
  - "Confirmed" counts `isConfirmedFamily` (confirmed, partly paid, fully paid, paid closed; admin_quotation_models.dart:80-84) but filters to Confirmed only (664).
- No tile shows that it is the active filter.
- The Booking CRM tiles are right: "Every tile is ZERO-ABLE" and the count and the list are "the same function" (admin_booking_crm.dart:12-15, 129-131).

**Benefit for staff.** The number you click is the number of rows you get. Trust in the board is the board's whole value.

**Verdict: ADOPT (it is on the KEEP list).**
- Rule: every tile is a saved view, and its count comes from the same filter function as its list.
- The active tile is visibly selected.
- Under 600 px tiles go into a 2-column grid, not the sideways scroll the Booking CRM uses today (admin_booking_crm.dart:396-427).

### 2.8 Pagination vs infinite scroll

**Best consoles.** Stripe's DataTable uses `pagination={{pageSize: 10}}`, and filtering happens before data reaches the table "to keep pagination and row counts accurate" (docs.stripe.com/stripe-apps/patterns/filter-controls and full-page-apps).

**MavensFLY today.**
- AppTable pages at 50 with "1–50 of 312" and prev/next (app_table.dart:205, 911-933).
- The Booking CRM separately loads a bounded window and offers "Load older (showing the newest N)" (admin_booking_crm.dart:430-450). The reason: an unbounded stream once exhausted the daily read quota (comment at 430-435).

**Benefit for staff.** Predictable position ("page 3"). A finance person can say "the row 12 on page 2".

**Verdict: ADOPT pagination; AVOID infinite scroll.** Infinite scroll on a Firestore-backed list grows read costs, and the project already hit the quota once (admin_booking_crm.dart:430-435). On phone cards, a "Show 50 more" button is fine, because it is an explicit request.

---

## 3. Detail pages

### 3.1 Header with status and one primary action

**Best consoles.**
- Stripe DetailPage: title, breadcrumbs, "actions ... with the primary action first" (docs.stripe.com/stripe-apps/patterns/action-buttons and full-page-apps).
- HubSpot record: the left sidebar's top "displays the primary and secondary display properties". An **Actions** menu holds follow, history, merge, clone and delete (knowledge.hubspot.com/records/work-with-records).

**MavensFLY today.**
- The booking detail is an `AlertDialog` 760 px wide (booking_detail.dart:84-89), not dismissible by clicking outside (39).
- Its footer has "Cancel booking" in red text right next to "Close" (booking_detail.dart:115-129). Two text buttons whose words both begin "C" and both mean "stop", side by side.
- The quotation builder's title is "New quotation — Umrah Full Package" or "MFLY-… — {type}" (admin_quotation_builder.dart:1149-1152). The status lives inside a step, not in the header.

**Benefit for staff.** Open a record and see in the first 2 seconds who it is, where it stands, and the one thing to do next.

**Verdict: ADOPT.** Every record header carries:
- the number (as issued) and the customer name;
- the status pill;
- the validity indicator where one exists (KEEP list);
- one filled primary button that changes with the stage (e.g. "Send to customer", "Record payment");
- a "⋯" menu for the rest.

Destructive actions ("Cancel booking") live in that menu, separated and in red, never beside "Close".

### 3.2 Tabs vs sections

**Best consoles.**
- Stripe: "Structure your app into logical tabs"; keep the tab bar visible while a tab loads (docs.stripe.com/stripe-apps/patterns/full-page-apps; …/loading: "Don't wrap Tabs in a loading state").
- HubSpot's middle column has tabs (About, Activities, …) (knowledge.hubspot.com/records/work-with-records).

**MavensFLY today.** The booking detail is one scroll of 8 sections, in this order: alerts, money, costing (if allowed), services, tasks, documents, customer, timeline (booking_detail.dart:94-110). The customer's name and phone are second from the bottom.

**Benefit for staff.** The money section stops pushing the services you need off screen. And on a phone a long scroll of eight panels is hard to find your way in.

**Verdict: ADAPT.**
- Desktop: two columns. The left column (Overview) holds customer, money and alerts. The main column holds the services and tasks. Activity is a tab or the right column (§3.3).
- Phone: one column of collapsible sections with the same order. Not tabs: tabs plus a narrow screen plus a long form means content hidden twice.
- Keep at most 4 tabs if tabs are used. *(general knowledge)*

### 3.3 Activity timeline

**Best consoles.** HubSpot's Activities tab:
- "displays a timeline of activities and engagements on the record";
- filters by date range, owner and type;
- has "Search activities";
- each entry has an actions menu.

Source: knowledge.hubspot.com/records/work-with-records.

**MavensFLY today.** A `_Timeline` reads the booking's `timeline` sub-collection (booking_detail.dart:740-757). It is the last section of the dialog (110).

**Benefit for staff.** "Who changed the hotel and when" is the first question when a customer complains. The answer should be one click, not a scroll to the bottom.

**Verdict: ADOPT.** Put the timeline beside the work on desktop (right column) and as a section near the top on a phone. Add a simple type filter (Payments / Supplier / Notes / All). No new data: same collection, same reads.

### 3.4 Side panel / peek

**Best consoles.**
- HubSpot: put lengthy content "in a Panel that opens from the row" (developers.hubspot.com/…/patterns/tables).
- Linear has a peek preview toggled by Space. This comes from search-result summaries of linear.app/docs/peek, which returned 404 when fetched, so it is not verified here.
- Stripe opens create and edit flows in a FocusView drawer that "overlays the current view without interrupting the user's place in the app" (docs.stripe.com/stripe-apps/patterns/full-page-apps).

**MavensFLY today.** AppTable already has a peek:
- One click on a row opens "Quick view", a 380 px panel beside the table at 1180 px and over, otherwise a bottom sheet at 82% height (app_table.dart:222-228, 476-484, 980-995).
- Its "Open" button opens the full record (1033-1044).
- Double-click is deliberately not used, to keep single clicks instant (808-821).
- The Booking CRM peek shows name, number, status pills, phone, assigned, "Travels in", selling, outstanding and progress (admin_booking_crm.dart:702-732).
- Inconsistency: on the quotation list there is no `quickView`, so a row click opens the builder full screen (admin_quotation_list.dart:516; app_table.dart:822-824). On the Booking CRM a row click only peeks. Same gesture, two outcomes.

**Benefit for staff.** Scan ten bookings for "who still owes money" without opening and closing ten dialogs.

**Verdict: ADOPT.** One rule for every list. A row click peeks on desktop (1200 px and over) and opens the record's page on a phone. The peek always has the record's primary action and "Open". Esc closes the peek.

---

## 4. Forms and wizards

### 4.1 Stepper

**Best consoles.** Stripe: "Place progress stepping components in the footer", and "Make the final action a primary Button" (docs.stripe.com/stripe-apps/patterns/progress-stepping). WCAG 3.3.7 Redundant Entry: information "previously entered ... is either: auto-populated, or available for the user to select" (w3.org/WAI/WCAG22/Understanding/redundant-entry.html).

**MavensFLY today.**
- The builder's `_StepRail` is better than the reference. Each step shows its validity: a green check when valid, an amber ring when incomplete with the reason under the label, a muted number when not reached (admin_quotation_builder.dart:3440-3599).
- Steps are tappable in any order (3494, 1194).
- Steps by type: "Type & customer", "Hotels", "Visas", "Transport & Ziyarat", "Flights / Tours / Other", "Price summary", "Payments & review" (admin_quotation_list.dart:783-791).
- The popup-guided start (`showNewQuotationFlow`, admin_quotation_list.dart:271-287) carries the customer basics into the builder, which satisfies redundant entry.
- At 390 px the rail scrolls sideways (3472-3474). Labels are 12.5 px and the reasons 10.5 px (3578, 3590).

**Benefit for staff.** Agents can jump to "Hotels" when a customer changes the hotel, and see at once what still blocks Save.

**Verdict: ADOPT, keep (popup-guided creation is on the KEEP list).** On a phone show "Step 3 of 6 — Visas" with a tap-to-open step list (a sheet), instead of a sideways-scrolling rail. Raise the reason text to 12 px or more.

### 4.2 Sticky footer actions

**Best consoles.** Stripe FocusView puts `primaryAction` ("Save" or "Continue") and `secondaryAction` ("Cancel") in the footer (docs.stripe.com/stripe-apps/components/focusview.md?app-sdk-version=9). WCAG 2.4.11 warns that "sticky footers, sticky headers, and non-modal dialogs" must not entirely hide the focused control (w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html).

**MavensFLY today.**
- The `_ActionBar` is pinned under the content (admin_quotation_builder.dart:1219-1242, 3608-3833). Its layout:
  - "Back" (3677).
  - Then one primary: "Next" while building (3803-3813), "Save quotation" on the last step (3797-3801).
  - On the last step only, an outlined "Preview PDF" (3792-3796) and a "Document" menu: "Preview PDF / Print PDF / Download PDF / Save PDF to Drive / Preview voucher / Print voucher" (3692-3791).
- The buttons sit in a `Wrap`, so they wrap instead of overflowing; check_toolbars.mjs enforces this (3678-3684).
- A second, partly duplicate menu sits in the app bar: "Save quotation / Preview PDF / Print PDF / Download PDF / Preview voucher / Print voucher" (1260-1300). Its "Save quotation" item calls `_save()`, which silently returns when not ready (630), so the item can do nothing with no message.

**Benefit for staff.** The way forward is always in the same place, at the bottom where the thumb is on a phone.

**Verdict: ADOPT.**
- Keep one footer. Remove the duplicate app-bar menu, or make it identical and honest: a disabled item with the reason.
- The page body gets bottom padding equal to the footer height, so the last field is never hidden behind it (WCAG 2.4.11).
- The voucher picker and Preview, Print and Download stay (KEEP list).

### 4.3 Inline validation

**Best consoles.** WCAG 3.3.3: "If an input error is automatically detected and suggestions for correction are known, then the suggestions are provided to the user" (w3.org/WAI/WCAG22/Understanding/error-suggestion.html). WCAG 4.1.3 gives "Invalid entry" and "5 errors on page" as status-message examples (…/status-messages.html).

**MavensFLY today.**
- The builder summarises: "To save, still needed: {list}." under the buttons on every step (admin_quotation_builder.dart:596-603, 3819-3828).
- Across the console, fields rarely say what is wrong where it is wrong: only 5 `errorText:` and 11 `validator:` in lib/features/admin.
- A good local example exists in finance: 'Enter an amount in rupees — "$typed" is not a number.' (admin_finance.dart:1387-1394).

**Benefit for staff.** The agent fixes the field they are looking at, in words they understand, before pressing Save.

**Verdict: ADOPT.**
- Validate on leaving a field (not on every key).
- Show the message under the field in plain words with the fix ("Enter the number of nights, 1 to 60"). Mark the field.
- Keep the summary line and make each item in it a link that jumps to the field.
- Messages are UI text only. Error codes from the gateway (e.g. `upsert_failed`, admin_quotation_builder.dart:666) are mapped to words, never renamed.

### 4.4 Autosave indicator

**Best consoles.** HubSpot views: "Your changes are automatically saved for your user profile" (knowledge.hubspot.com/records/manage-saved-views-in-the-updated-index-page). *(General knowledge:)* Notion and Linear show no Save button at all, and say "Saved" or "Saving…".

**MavensFLY today.**
- A green chip reads "Autosave on", then "Autosaved 14:32" (admin_quotation_builder.dart:1051-1085). Only new quotations autosave (159).
- On reopening there is a restore banner: "You have an autosaved draft for {who} ({type}, saved {age}). Restore it, or discard it and start fresh." with "Discard" and "Restore draft" (1090-1137).
- The list has a "Continue where you left off" card with step progress, "Continue building" and "Discard draft" (admin_quotation_list.dart:683-780).

**Benefit for staff.** A dropped connection or a closed tab loses nothing. On Lahore connections this matters every day.

**Verdict: ADOPT, keep (on the KEEP list).**
- Make the chip say what was saved where: "Draft saved on this computer 14:32". Autosave writes to the local store, not the server (admin_quotation_builder.dart:145-157), and staff must not believe a colleague can see it.
- Add a "Saving…" state.
- Give "Discard draft" an undo (§5.1).

### 4.5 Unsaved-changes guard

**Best consoles.** Stripe FocusView takes `confirmCloseMessages` (title, description, exit and cancel labels), shown "when the user closes the FocusView" (docs.stripe.com/stripe-apps/components/focusview.md?app-sdk-version=9).

**MavensFLY today.**
- **No guard anywhere**: 0 `PopScope` / `WillPopScope` in lib/features/admin.
- In the builder, Esc on the first step calls `Navigator.maybePop()` (admin_quotation_builder.dart:1175-1180).
- For an existing quotation (it has an MFLY number) autosave is off (159), so edits made since the last Save are lost on leaving.
- The booking detail makes the opposite trade: it cannot be dismissed by clicking outside at all, so as not to lose your place (booking_detail.dart:36-39).

**Benefit for staff.** No silent loss of an edited hotel rate after twenty minutes of work.

**Verdict: ADOPT.**
- Any form with unsaved changes asks before leaving: "Leave without saving? Your changes to MFLY-… will be lost." with "Keep editing" and "Leave".
- New drafts are covered by autosave and do not need to ask.
- Browser tab close is covered by the existing best-effort autosave on dispose (admin_quotation_builder.dart:349-354). For saved records, the browser's own leave prompt is acceptable *(general knowledge)*.

---

## 5. Feedback

### 5.1 Toasts with undo

**Best consoles.**
- Stripe toasts: messages "should be short, and fewer than four words on one line. The maximum character length for a toast is 30". Timeout 4 s, or 6 s with an action. A `pending` toast has no timeout and is updated with the result. Example: 'Message "sent"' with an "Undo" action (docs.stripe.com/stripe-apps/patterns/communicating-state; …/components/toast.md?app-sdk-version=9).
- Material: snackbars "provide brief messages about app processes at the bottom of the screen". "Only one snackbar will be shown at a time". An action can undo or retry (raw.githubusercontent.com/…/Snackbar.md).
- Primer: "Offer an undo window for actions you can reverse, instead of a prompt that blocks everyone up front" (primer.style/product/scenario-patterns/delete).
- Notion moves deleted pages to Trash for 30 days by default (notion.com/help/duplicate-delete-and-restore-content).

**MavensFLY today.**
- 305 `SnackBar(` call sites and **0** `SnackBarAction`: no undo anywhere.
- Messages are often long sentences. For example: "Exported 12 rows and 6 columns — exactly what is on screen, not the whole list." (app_table.dart:390-394), and "{number} was saved in the Sheets system — its lines cannot be duplicated here yet. Open it to work on the original." (admin_quotation_list.dart:340-347).

**Benefit for staff.** A mis-click on "Discard draft" or "Remove service" costs one tap to fix, and staff stop dreading the console.

**Verdict: ADAPT.**
- Use a short toast (aim for 40 characters or fewer; Stripe's 30 is tight for record numbers like "MFLY-UMR-2026-0042"). Shown 4 s, or 6 s with an action, one at a time.
- Add "Undo" **only where the undo is real**: a local draft discard, a filter change, a client-side edit before Save, or a soft delete the server supports.
- **Never** offer undo on an action the server cannot reverse: issuing a number, a status change that creates a booking ("A confirmed status creates the booking (MFLY-BKG-…)", admin_quotation_builder.dart:683-684, 2811), posting a voucher. Those take a confirmation (§10).
- Longer explanations become a banner on the page (§5.3).

### 5.2 Optimistic UI

**Best consoles.** Stripe's Button `pending` prop "sets the button to a pending visual style and disables it, which helps prevent double submission" (docs.stripe.com/stripe-apps/patterns/loading).

**MavensFLY today.**
- The quotation list updates a row optimistically after a save, "Display only — the save itself already waited for the real result (never optimistic money)" (admin_quotation_list.dart:223-257).
- A save shows stage and elapsed time on the button, e.g. "Rendering PDF… (12s)" (admin_quotation_builder.dart:195-203, 3636-3637, 3800).

**Benefit for staff.** The list does not blink empty after every save, and nobody double-clicks Save into two quotation numbers.

**Verdict: ADOPT the current rule as a console-wide principle.** Optimistic for display and for reversible local changes. Never for money, numbers or status changes: wait for the server, and show the pending state on the button that was pressed.

### 5.3 Inline errors that give the reason

**Best consoles.**
- Stripe: banners for "unexpected system-level requirements, changes, or issues", placed "at the top of the related content", and they need an action to dismiss (docs.stripe.com/stripe-apps/patterns/communicating-state).
- Primer: "If deletion fails, keep the dialog open and show a Banner ... inside it so people can retry" (primer.style/product/scenario-patterns/delete).

**MavensFLY today.** Mixed.
- Good: "Could not save this quotation. Nothing was saved. Check the connection and try again." (admin_quotation_builder.dart:673-675).
- Good: "Could not check your access" / "This is a connection problem, not a permission one — your access is unchanged." (admin_dashboard.dart:408-414). But it then appends the raw `${self.error}` (414).
- Bad: `runGuarded`'s fallback is "Failed: $e" (admin_ui.dart:769).
- Bad: AsyncSection shows "A connection problem, not lost data. $e" (admin_ui.dart:374).
- 12 such raw-exception texts across lib/features/admin.

**Benefit for staff.** "Failed: [cloud_firestore/unavailable] …" means nothing to a travel agent. "Couldn't reach the server. Nothing was changed. Try again." tells them what happened, what state they are in, and what to do.

**Verdict: ADOPT.** Every error message has three parts:
1. What failed, in business words.
2. Whether anything changed.
3. What to do next, with a "Try again" button where retry makes sense.

Technical detail goes behind a "Details" toggle for the owner, not in the main text. The server's error codes are unchanged; only the words around them change.

### 5.4 Progress for long jobs

**Best consoles.** Stripe: a `pending` toast with no timeout, later updated ("Refreshing data", then "Data could not be refreshed"). Loading delays of "200–300ms for most data fetches", "0ms for known-slow operations" (docs.stripe.com/stripe-apps/components/toast.md?app-sdk-version=9; …/patterns/loading).

**MavensFLY today.** Saves and Drive uploads show the stage plus elapsed seconds on the button and in the Document menu (admin_quotation_builder.dart:195-203, 3743-3745, 3782). The list's background refresh shows a small spinner in place of the refresh icon (admin_quotation_list.dart:428-438).

**Benefit for staff.** An 18-second PDF render reads as "working", not "frozen".

**Verdict: ADOPT.** Generalise "stage + elapsed" to every job over about 2 s: PDF renders, exports, Sheets sync, bulk actions. Keep it on the pressed button, with a page banner if the job outlives the screen.

---

## 6. Empty states

**Best consoles.**
- Stripe: "Explain why it's empty" ("No transactions yet" beats "No transactions"). The title and the action "work as a call-and-response" ("No customers yet" / "Add customer"). Descriptions under 14 words, in active voice. "Don't show a 'create first item' call to action when items exist but are filtered out". Pair the filtered message with "Clear filters". Render order: "loading first, then error ... then empty ... then content" (docs.stripe.com/stripe-apps/patterns/empty-state).
- HubSpot: "make empty states informative", "make empty states actionable", "Don't ... make empty states too long" (developers.hubspot.com/…/standard-components/empty-state).

**MavensFLY today.**
- AppTable's default is "Nothing here yet" (app_table.dart:207). Its search-empty state is good (944-970).
- Quotation list: "No quotations" / "Quotations you prepare will appear here." (admin_quotation_list.dart:512-515). This is shown even when the Status, Type or Client dropdowns hide every row, because those filter outside the table (179-188). That is exactly the mistake Stripe warns against.
- The Booking CRM is a model to copy: "Nothing needs attention" / "No confirmed booking has an overdue task, a deadline inside a week, or a supplier still to confirm. This is the state to aim for." (admin_booking_crm.dart:363-370).
- The notification centre has a filtered and an unfiltered message: "Nothing matches that filter." vs "Nothing yet — leads, bookings, deadlines, payments and imports appear here." (admin_dashboard.dart:669-677).
- `EmptyState` exists (icon in a circle, title, message, optional action; admin_ui.dart:644-690) but has only 15 call sites.

**Benefit for staff.** A new agent knows what the screen is for and what to do first. A filtered-empty list says "your filter did this", not "you have no work".

**Verdict: ADOPT.**
- Three variants for every list: **first use** (title + one action named like the title), **filtered empty** ("No quotations match these filters." + "Clear filters"), and **cleared board** (Booking CRM style, "the state to aim for").
- No illustrations: they cost bundle bytes and say nothing.

---

## 7. Skeleton loading

**Best consoles.** Stripe: "Match the loading indicator to the scope of what's loading". Use a delay of 200-300 ms "to avoid showing indicators for fast operations". Keep tabs visible while their content loads (docs.stripe.com/stripe-apps/patterns/loading). *(Stripe Apps use spinners, not skeletons; skeletons are general practice.)*

**MavensFLY today.**
- `ConsoleTableSkeleton` (header bar plus 8 row placeholders) appears only after a 200 ms delay. It pulses at 1,100 ms and is static under reduced motion (admin_ui.dart:465-520). Used by the quotation list (admin_quotation_list.dart:487-488).
- `AsyncSection` uses a generic page skeleton (admin_ui.dart:360, 389-466).
- 24 bare `CircularProgressIndicator`s remain in lib/features/admin, e.g. "Checking your access…" (admin_dashboard.dart:374-389).

**Benefit for staff.** The page holds its shape, so nothing jumps under the cursor just as you click.

**Verdict: ADOPT the existing component.**
- Three shapes only: table rows, card grid (phone lists), detail page (header + 2 sections).
- Always the 200 ms delay. The section header and filters render at once; only the data area is a skeleton.
- Spinners stay inside buttons only.

---

## 8. Status badges and colour semantics

**Best consoles.**
- Stripe Badge types, each with a meaning, not just a colour (docs.stripe.com/stripe-apps/components/badge.md?app-sdk-version=9):
  - "Neutral (everything is working as expected)"
  - "Info"
  - "Positive"
  - "Negative"
  - "Warning: Needs immediate action, optional to resolve"
  - "Urgent: Needs immediate action, strong requirement to resolve"
- Badges "are read-only and don't perform any actions".
- Primer: "Pair the danger color with a clear text label so the intent doesn't depend on color alone" (primer.style/product/scenario-patterns/delete).

**MavensFLY today.**
- `StatusTone` defines 6 meanings: waiting, working, needsReview, good, bad, idle (admin_ui.dart:93-135). Its doc comment records why: four screens had each kept their own colour switch.
- Only 3 call sites use `StatusPill.tone(`, against about 43 that pass a raw colour to `StatusPill(text, colour)`.
- The Booking CRM keeps private `tierColour` and `stageColour` switches (admin_booking_crm.dart:200-214). Every non-listed stage there is `gold700`, the same colour as "high" alert tier.
- Pills render the text **upper-cased at 8.5 px** (admin_ui.dart:170-174). Across lib/features/admin there are 30 font sizes under 10 px. Examples: admin_hotel_desk.dart:3838 and admin_finance.dart:362, plus the bell badge at 8.5 px (admin_topbar.dart:187).
- The "Needs doing" column writes problems in words ("2 overdue: …", "refund PKR … owed"; admin_booking_crm.dart:576-593, 676-699). That is the right idea: colour plus words.

**Benefit for staff.** "Red" means the same thing on every screen, and a status can be read without squinting or knowing the colour code.

**Verdict: ADOPT.**
- One status component, keyed by meaning: map `StatusTone`'s 6 onto Stripe's 6 (waiting ≈ info, working ≈ neutral-blue, needsReview ≈ warning, good ≈ positive, bad ≈ negative, plus urgent for "departs today, not ready").
- Sentence case. At least 11 px, 12 px preferred, in Nunito semibold.
- Icon or dot plus word, never colour alone.
- Every screen maps its own status words onto a tone, and no screen picks a colour itself.
- Contrast for every tone is in check_contrast.mjs in both themes if dark stays (§14).

---

## 9. Density

**Best consoles.** Linear's refresh kept "information density without making the interface feel overwhelming". It "reduces icon usage, scales their sizes down", and reduced dividers under the principle "Structure should be felt not seen" (linear.app/now/behind-the-latest-design-refresh). Stripe's spacing scale is 2/4/8/16/24/32/48 px (docs.stripe.com/stripe-apps/style).

**MavensFLY today.**
- Rows are 38 px with `dense: true` by default, 46 px when not dense (app_table.dart:729, 831).
- The top bar is 52 px: "ten pixels of chrome on every screen is ten pixels of rows an operator cannot see" (admin_topbar.dart:84-86). Sidebar rows are 44 px (admin_sidebar.dart:224).
- Page titles were cut from 32 to 24 px for the same reason (admin_ui.dart:274-278).
- But: many sub-10 px labels (§8). Every icon button in a row is 32-36 px (app_table.dart:893-899; admin_quotation_list.dart:819).

**Benefit for staff.** Agents scan 30-50 rows a session. Density is speed, as long as text stays readable.

**Verdict: ADOPT "comfortable-compact", one density, no user toggle.**
- Desktop rows 40 px. Phone cards 72-88 px with 3 lines.
- Body 14 px, secondary 12 px, nothing under 11 px.
- Touch targets at least 24 px (WCAG 2.5.8), 40 px or more on phone.
- Spacing on a 4/8 px scale like Stripe's. The console already has `AppSpace` and `AdminSpacing`: pick one (DS1/DS2 audits cover the drift).

---

## 10. Destructive-action confirmation (simple vs typed)

**Best consoles.**
- NN/g: "Use a confirmation dialog before committing to actions with serious consequences". "Do not use confirmation dialogs for routine actions". "Be specific". "Instead of Yes/No answers, provide response options that summarize what will happen". "if you warn people too much, they stop paying attention" (nngroup.com/articles/confirmation-dialog/).
- Primer: "Use type-to-confirm for org-wide or repo-wide impact, a simple dialog for single resources", no confirmation for reversible actions; titles "ideally under 5 words", buttons "1-3 words", avoid "Are you sure?" (primer.style/product/scenario-patterns/delete; …/confirmation-dialog/guidelines).
- HubSpot bulk delete: "enter the number of records" (knowledge.hubspot.com/records/bulk-edit-records).

**MavensFLY today.**
- `confirmDialog` takes a title and a message. Its button defaults to "Delete" in red (admin_ui.dart:714-738). There are 21 call sites and 112 `showDialog` overall.
- AppTable's bulk confirmation says "This applies to every selected row, including any the current filter is not showing." (app_table.dart:707-710). That is good on hidden rows, but says nothing on consequences.
- No action types to confirm.
- "Discard draft" on the list card discards immediately: no confirmation, no undo (admin_quotation_list.dart:325-328, 768-774).
- "Cancel booking" sits next to "Close" (booking_detail.dart:115-129). The cancel flow itself (`_cancel`) is not reviewed here.

**Benefit for staff.** Real protection where it matters (cancelling a booking, deleting a customer), no nagging where it does not.

**Verdict: ADOPT a three-level rule.**
1. **Reversible** (filter, local draft, removing a line before Save): no dialog. Use a toast with Undo.
2. **One record, not reversible** (delete an invoice, cancel a booking, change a status that creates a booking or voucher): a dialog. The title names the record ("Cancel booking MFLY-BKG-…?"), the body states the consequence (refund owed, supplier to be told), and the buttons are "Cancel booking" / "Keep booking".
3. **Many records, or permanent with wide reach** (bulk delete, deleting a party with ledger history): type the count, or the record number.

Keep the pre-print language gate (lib/core/utils/export/print_language.dart) exactly as it is. It is a required choice, not a confirmation, and the hard constraints protect it.

---

## 11. Permissions: shown vs hidden

**Best consoles.** HubSpot shows view-level roles in words ("Owner", "Collaborator", "Member": "read-only access to the view's configuration") (knowledge.hubspot.com/records/manage-saved-views-in-the-updated-index-page). Stripe documents per-team-member access levels, e.g. a support team that can handle refunds (docs.stripe.com/dashboard/basics). *(General knowledge:)* best consoles hide destinations a role can never use, and disable with a reason actions the role could be granted.

**MavensFLY today.**
- Navigation is hidden by permission, with careful reasons in comments (admin_dashboard.dart:60-113). Example: finance screens are hidden from non-accounts users because otherwise they "rendered every ledger as silently-empty books — worse than absent" (107-110).
- In-screen, the words are technical: "View only — changes need "bookings.update"." (admin_booking_crm.dart:333).
- "Your account does not have permission for this action. Ask an admin to grant it under User Management." (admin_ui.dart:766-768) is good wording.
- Quotation scope is shown as "All quotations — ADMIN view" / "Your quotations — STAFF view" (admin_quotation_list.dart:401-403). This is understandable, but in capitals and system vocabulary.

**Benefit for staff.** People are not confused by screens that are always empty for them. When they cannot do something, they know why and whom to ask.

**Verdict: ADOPT.**
- Hide sections a role can never use (as today).
- Inside a screen, show actions the person lacks as **disabled with a reason in words**: "Only Operations can edit bookings. Ask your manager." Never show a permission key.
- For scope: "Showing your quotations" / "Showing all staff's quotations".

---

## 12. Responsive collapse

**Best consoles.**
- Android/Material width classes: compact under 600dp (99.96% of phones in portrait); medium 600-839; expanded 840-1199; large 1200-1599; extra-large 1600 and over, "Desktop displays" (developer.android.com/develop/adaptive-apps/guides/use-window-size-classes).
- Size classes are "not intended for isTablet-type logic"; they follow the window.
- "Navigation components that work on mobile, create ergonomic issues on large formats", and "Components can adapt by switching out for functionality equivalent components" (developer.android.com/codelabs/adaptive-material-guidance).
- WCAG 1.4.10 Reflow: content works at 320 CSS px. Data tables may keep "two-dimensional layout", but "headings, search fields, and pagination are not excepted" (w3.org/WAI/WCAG22/Understanding/reflow.html).

**MavensFLY today.**
- About 11 different breakpoints:
  - 980: rail vs drawer (admin_dashboard.dart:488)
  - 760: top bar (admin_topbar.dart:78)
  - 1180: table peek (app_table.dart:405, 981)
  - 640: SectionToolbar (admin_ui.dart:307)
  - 640 and 420: `AdminBreakpoints.narrow/compact` (widgets/admin_responsive.dart:24-29)
  - 720 and 1100: a **second** `AdminBreakpoints` (design/admin_tokens.dart:189-194)
  - 940 (admin_screen.dart:333), 1080 (booking_quick_add.dart:202), 640/400/560 (quotation_new_flow.dart:193, 431)
- Tables never become cards. They scroll sideways once narrower than their minimum (app_table.dart:440-469), and the quotation table's minimum is about 1,640 px (§Summary 12).
- The phone navigation is a 264 px drawer (admin_dashboard.dart:530-532).
- The table peek becomes a bottom sheet under 1180 px (app_table.dart:980-995).
- KPI tiles scroll sideways on the Booking CRM (admin_booking_crm.dart:396-427).

**Benefit for staff.** Agents answer WhatsApp leads on their phones. At 390 px they need to find a booking, read its status and send the PDF without pinch-zooming a 1,640 px table.

**Verdict: ADOPT with these choices.**
- **One breakpoint set**: under 600 phone, 600-839 tablet, 840-1199 desktop, 1200 and over desktop with peek. Delete the other 9 values.
- **Tables become cards under 600.** Each card has 3 lines: name + status / number + date / amount + one action. Same AppTable data, a second layout.
- **Navigation: keep the drawer (AVOID a bottom nav bar).** A bottom bar holds 3-5 destinations *(general knowledge of Material)*, and staff roles need 5-37. A bottom bar would either hide most of the console or differ per role. Pair the drawer with the top-bar Find (§1.4) and a "Pinned" block.
- **Full-screen sheets on phone** for filters, the peek, create and edit dialogs and the booking detail. Today's 82% bottom sheet (app_table.dart:988-989) becomes full screen with a title bar and Close.
- Toolbars use `Wrap` or `Expanded`, never a `Spacer` with two intrinsic-width controls (check_toolbars.mjs).

---

## 13. Keyboard shortcuts

**Best consoles.** Linear: Ctrl/Cmd+K command menu, "/" search, "G then I" Inbox, "?" for the full list (linear.app/enablement/guides/navigating-linear). Stripe: "press the question mark key (?) for a list of available keyboard shortcuts" (docs.stripe.com/dashboard/basics). Notion: Ctrl+K search, Ctrl+\ toggles the sidebar (notion.com/help/navigate-with-the-sidebar).

**MavensFLY today.** Shortcuts exist only in the quotation builder: Ctrl+S save, Ctrl+Enter next/save, Ctrl+P print, Esc back (admin_quotation_builder.dart:1157-1182). The comment there says "a shortcut can never save what the button would refuse". Nothing tells staff these exist.

**Benefit for staff.** Heavy daily users (accounts, operations) save seconds per record. Nobody needs to know them to do the job.

**Verdict: ADOPT a small set, all discoverable.**
- Ctrl+K or "/" to Find. "?" for the shortcut sheet. Esc to close peek or sheet.
- J/K or up/down arrows to move between rows, Enter to open. "N" for the screen's primary "New …".
- Keep the builder's four.
- Show each shortcut in the tooltip of its button ("New quotation (N)").
- No two-key "G then X" chords: too much to learn for this team.
- Flutter `Shortcuts`/`Actions` only, no package.
- Disable single-letter keys while a text field has focus *(general knowledge)*.

---

## 14. Dark mode: keep or drop?

**Best consoles.** Linear rebuilt light and dark from one generator, cutting "98 variables to three inputs: base color, accent color, and contrast". It added a contrast input for "super high-contrast themes" (linear.app/now/how-we-redesigned-the-linear-ui).

**MavensFLY today.**
- The console has a working dark palette applied at one root, covering Material's own surfaces (admin_dashboard.dart:333-366).
- It is persisted per browser and reset when leaving the console, so the public site is never painted dark (admin_dashboard.dart:317-331; console_palette.dart:215-236).
- It is toggled from the top bar: "Switch to dark" / "Switch to light" (admin_topbar.dart:193-201).
- There are about 1,118 `cc.` palette reads across lib/features/admin.
- check_contrast passes for it (weakest exempt pair dark.lineStrong 3.75:1, borders only; BL-baseline.md).
- The newer "Mavens Live" `AdminColors` is light only (design/admin_tokens.dart:20-60).

**Benefit for staff.** Comfort for people at a screen all day, and evening shifts. But no staff request for dark mode is recorded in the code or the audits read.

**Verdict: ADAPT, owner decision.**
- **Keep** only if the v2 token set is defined as light and dark pairs from the start, generated together (Linear's lesson), and check_contrast checks both.
- Otherwise **drop** the toggle in the redesign and ship light only. A dark mode that half the new screens do not follow is a defect, not a feature.
- Either way the navy rail stays navy (admin_sidebar.dart:5-10).
- PDFs and the print preview are never themed by the console mode (hard constraint).

---

## 15. Motion

**Best consoles.**
- Material durations: short 50-200 ms, medium 250-400 ms, long 450-600 ms. "duration should increase as the area/traversal of an animation increases". Standard easing for "utility focused animations" (raw.githubusercontent.com/…/theming/Motion.md).
- WCAG 2.3.3 (AAA): "Motion animation triggered by interaction can be disabled" (w3.org/WAI/WCAG22/Understanding/animation-from-interactions.html).

**MavensFLY today.**
- The site-wide `AppMotion.ambient` is off. The console has its own `ui` switch, on: `uiFast` 110 ms, `uiBase` 160 ms ("an operator crosses this interface hundreds of times a day"; tokens.dart:428-474).
- Sidebar hover 160 ms (admin_sidebar.dart:222). Step markers 160 ms (admin_quotation_builder.dart:3535).
- The skeleton pulses and checks reduced motion itself (admin_ui.dart:422-453, 515-552).
- tool/build/check_motion.mjs **skips lib/features/admin** (its `SKIP` pattern), so nothing enforces reduced motion in the console.

**Benefit for staff.** Feedback that a click landed, without waiting for animations hundreds of times a day.

**Verdict: ADOPT the current philosophy, written down.**
- **What animates:** hover and press tint (≤110 ms), panels, sheets and peek opening (160-200 ms, standard decelerate), toasts in and out (160 ms), skeleton pulse (static under reduced motion).
- **What never animates:** list re-sorts, row insertions, page-to-page route changes (a cut is fine), numbers counting up, anything on PDF or print screens.
- Every looping animation reads `AppMotion.reduced` even though the guard does not check admin. Optionally extend check_motion.mjs to admin; that is a tool/ change, outside this audit.

---

## 16. MavensFLY console principles

Twelve rules a designer can apply screen by screen. Each has today's example.

1. **Every screen and every record has an address.**
   - *Rule:* Opening a list, a filter view or a record changes the URL. Reload and Back return to it, and a link pasted in WhatsApp opens it.
   - *Today:* the whole console is `/admin` (app_router.dart:84), and a notification opens booking MFLY-BKG-… in an unlinkable dialog (admin_dashboard.dart:705-713).

2. **One primary action per view, always in the same place.**
   - *Rule:* One filled button per screen: top right on desktop, bottom sticky on phone. Everything else is outlined, an icon or in "⋯".
   - *Today:* the quotation list has "New quotation" filled (admin_quotation_list.dart:439-443), but also a filled "Open / Edit" on every one of up to 50 rows (847-857).

3. **The number on a tile is the number of rows it opens.**
   - *Rule:* Tiles and views share one filter function. The active tile looks selected.
   - *Today:* "Sent to customer" counts sent and follow-up but opens Sent only (admin_quotation_list.dart:631-635 vs 656). The Booking CRM does it right (admin_booking_crm.dart:129-131).

4. **Say it in words; colour is the second signal.**
   - *Rule:* Every status is a word, in sentence case, at least 11 px, on one of six meaning-tones.
   - *Today:* pills are 8.5 px capitals (admin_ui.dart:170-174). The "Needs doing" column, which writes "2 overdue: …" in words, is the model (admin_booking_crm.dart:576-593).

5. **Every action answers within a moment, and says what happened.**
   - *Rule:* A pending state on the pressed button. A short toast with the result. "Undo" when the undo is real. A banner when something needs attention.
   - *Today:* 305 snackbars, 0 undo. The builder's "Rendering PDF… (12s)" (admin_quotation_builder.dart:3636-3637) is the model for long jobs.

6. **Never lose someone's work.**
   - *Rule:* Drafts autosave and offer restore. Any form with unsaved changes asks before leaving. Discarding a draft can be undone.
   - *Today:* autosave and restore are excellent (admin_quotation_builder.dart:1051-1137). But there are 0 leave guards, Esc on step 1 exits (1175-1180), and "Discard draft" is instant and final (admin_quotation_list.dart:325-328).

7. **Friction matches damage.**
   - *Rule:* Reversible: Undo, no dialog. One record, permanent: a dialog that names the record and the consequence, with the action as the button label. Many records or wide damage: type to confirm. Destructive buttons never sit next to Close.
   - *Today:* "Cancel booking" beside "Close" (booking_detail.dart:115-129). The confirm button defaults to "Delete" whatever the action is (admin_ui.dart:718).

8. **Errors give the reason and the next step, never the exception.**
   - *Rule:* What failed, whether anything changed, what to do, plus "Try again". Technical text goes behind "Details".
   - *Today:* "Failed: $e" (admin_ui.dart:769). The model is "Could not save this quotation. Nothing was saved. Check the connection and try again." (admin_quotation_builder.dart:673-675).

9. **Show people only what they may use, and explain the rest in business words.**
   - *Rule:* Hide sections a role can never open. Inside a screen, disable with a reason, and never print a permission key.
   - *Today:* the sidebar hides gated sections well (admin_dashboard.dart:484-486), but the Booking CRM prints 'changes need "bookings.update"' (admin_booking_crm.dart:333).

10. **The phone is a working desk.**
    - *Rule:* Under 600 px, lists are cards, filters and edits open as full-screen sheets, the primary action is reachable by thumb, and nothing needs sideways scrolling except inside a data table.
    - *Today:* the quotation table needs about 1,640 px (admin_quotation_list.dart:511, app_table.dart:329-339), and about 11 breakpoints disagree (§12).

11. **Find anything from anywhere.**
    - *Rule:* One Find box (Ctrl+K or "/") searches records by name, phone, number and PNR, plus section names, and shows recent and pinned items when empty.
    - *Today:* the Booking CRM already builds a deep PNR and supplier-reference index, but only inside its own table (admin_booking_crm.dart:646-672).

12. **Calm chrome, clear content, quick motion.**
    - *Rule:* The navy rail is the only dark brand surface. Content gets the contrast. Motion is feedback only, 110-200 ms, and static under reduced motion. Every glyph exists in Montserrat and Nunito ("›" not "→").
    - *Today:* rail hover 160 ms (admin_sidebar.dart:222) and uiFast 110 ms (tokens.dart:473) already fit. check_motion skips admin, so this must be a design rule, not a hope.

---

## 17. Where these patterns touch the hard constraints

| Pattern | Constraint touched | What the redesign must do |
|---|---|---|
| Per-screen URLs (§1.6) | "Not public routes": app_router.dart also declares the public site's routes; check_routes_parity.mjs and check_spa_fallback.mjs guard them | Owner decision between `/admin/...` sub-routes and query-string state inside `/admin`. Record numbers appear exactly as issued. |
| Undo toasts (§5.1) | Numbering, voucher money rules, backend contract | Undo only for client-side or genuinely reversible actions. Never for number issue, status changes that create a booking (admin_quotation_builder.dart:2811) or voucher posting. No new gateway actions. |
| Optimistic UI (§5.2) | Pricing math, money | Keep "never optimistic money" (admin_quotation_list.dart:223-226). |
| Inline errors (§4.3, §5.3) | Error codes | Map codes such as `upsert_failed` (admin_quotation_builder.dart:666) to words. Never rename or swallow the code; keep the retry-with-same-number path. |
| Confirmation levels (§10) | Print-language gate | Leave lib/core/utils/export/print_language.dart and its pre-print choice untouched. |
| Row actions (§2.5) | KEEP: Open/Edit/Download/Print/WhatsApp/Duplicate | All six stay one click from the row (icon or overflow), with today's disabled-with-reason PDF rule (admin_quotation_list.dart:801). |
| Wizard, autosave, validity, KPI strip, voucher picker | KEEP list | Restyle only. Step rail, autosave chip, restore banner, continue card and Document menu stay functionally identical. |
| Dark mode (§14) | Document/PDF themes | Console theme never reaches PDFs or the print preview. |
| Glyphs (§1.4, §13) | check_glyphs.mjs | Write "Ctrl+K", "›" (U+203A), "‹" (U+2039) after verifying in both fonts. Never "⌘", "→" or emoji. |
| Toolbars (§2.1, §4.2) | check_toolbars.mjs | Filter bars and footers use Wrap or Expanded, as AppTable's toolbar (app_table.dart:502-506) and the builder footer (admin_quotation_builder.dart:3678-3684) already do. |
| Any new UI library | Bundle budget (main 43 KB headroom; console deferred, unbudgeted) | Build chips, sheets, cards, Find and shortcuts from Flutter's own widgets. Keep console-only code inside the deferred admin library so it never lands in main.dart.js. |
