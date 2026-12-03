# G13 Packages, services, visas, group tickets, site content and CSV import — audit

Verified 2026-12-03 by an independent re-read: 1 refuted, 14 corrected, 1 screens added, 3 problems added.

## Summary for synthesis

- **What these screens are for.** The catalogue and website-content back office: what the public site sells and says. Five sidebar sections, Packages & Services, Group Tickets, Services & Rates, Visas and Website Content (ten tabs), plus the shared CSV import wizard (also used by Leads & CRM).
- **Count.** 38 screens in the data file: 5 sections, 10 tabs, 1 panel, 3 row/list widgets, 1 menu (the package "Service type" suggestions) and 18 dialogs (editors, confirms, import steps). 49 problems: 7 blocker, 30 major, 12 minor.
- **None of it uses the gateway.** Every write goes straight to Firestore through `AdminRepo` (`saveDoc`, `addDoc`, `deleteDoc`, `setEnabled`, `setOrder`, `savePackage`, `saveSettings`). All styling is the older console system (`cc`, `AppSpace`, `AppType`, `admin_ui.dart`), with zero `AdminColors`.
- **The 7 blockers:**
  1. **G13-P1.** The import "Sample template" downloads an **.xlsx**, but "Choose file" accepts only **.csv/.txt**. Staff following the instructions cannot pick the file they just filled in. "Import Excel" does not import Excel.
  2. **G13-P2 and G13-P3.** Rate prices and group-ticket prices and seats ignore commas. Typing "32,000" or "118,000" saves **0**, and the screen still says "saved". On group tickets, 0 seats also turns the group into Sold Out on the website.
  3. **G13-P4.** The package editor's Save has no error handling. The editor is offered to every `packages.view` holder (Standard Agent, View Only, Sales), the rules refuse their save, and Save simply does nothing.
  4. **G13-P8 and G13-P21.** Controls shown to people the rules refuse, failing with no message: the group-ticket show/hide eye (no permission check; view-only roles see it) and the website-assistant on/off switch (Super Admin only in the rules; content editors see it).
  5. **G13-P25.** A "New Visa" whose slug is already taken (the label's own example, "uae") silently overwrites that visa's prices.
- **Also notable (major):**
  - Fire-and-forget writes with no success or failure message: package show/hide (P6), content delete and show/hide (P9), every Services & Rates row action (P10). The screen gates match the rules here, so the silent case is a dropped connection, not a refusal (severity corrected from blocker).
  - Services & Rates has no loading or error state; a slow or failed read looks like an empty price list (P11, severity corrected from blocker: the "Import website content" seed it offers is idempotent).
  - Filtered-empty lists say "No packages in the backend yet" or "No group tickets yet" (P12, P13).
  - "Import website content" seeds *every* empty collection, including sample group fares, with no error handling (P14).
  - Exports and imports do not round-trip, so re-importing creates duplicates and loses status and flight numbers (P17, P18).
  - The Website Content settings tabs (Pricing, AI Bot, Hero, Contact & Footer) can be saved only by the Super Admin, though content editors can open them (P20).
  - "Reset to defaults" deletes a custom visa outright (P26).
  - The group-ticket and visa editors close on a stray click outside and lose everything typed; the package editor deliberately prevents this (P49) [added on verification].
  - Group-ticket dates and times are free text and the starred "From *"/"To *" are not enforced (P50) [added on verification].
  - The package, group-ticket and services editors break at phone width (P29 to P32).
- **What is already good:**
  - Packages, Group Tickets and Visas use `AsyncSection` with a skeleton, a plain error and "Try again". The content lists also get the skeleton and error, but without "Try again" and with raw collection ids in the message (P48). Services & Rates has neither.
  - Every delete has a confirm, and visa reset has a strongly worded one.
  - A "Save with no price?" guard stops a package going live at PKR 0.
  - The package editor cannot be dismissed by a stray click.
  - Content, service and group-ticket dialogs stay open with the reason when a save is refused.
  - The import preview lists every bad row by number and imports only valid rows.
  - Cost price is hidden from non-cost users in the list, the editor and both exports.
  - Group Tickets has a KPI strip.
- **Hard constraints touched:**
  - Per-row PDFs. "Download PDF" builds the package brochure (`package_pdf.dart`) and "Fare sheet PDF" builds the group-ticket sheet (`group_ticket_pdf.dart`). These are document designs: restyle the buttons only.
  - `exportPdf` report header with its `MF-RPT-` reference.
  - Group status-follows-seats rule.
  - Emoji in labels are allowed by `check_glyphs.mjs`.
  - Several header Rows (Services & Rates header, `_EntityColumn` header, segment header, Bot header) are Row + Spacer/Expanded shapes that the redesign must rebuild as Wrap to stay within `check_toolbars.mjs`.
  - No pricing math, numbering or gateway contract lives here.
- **Tests.** No test in `test/` references any class, label or Key in these six files (grep below), so nothing pins them.

## Files covered

| File | Lines | Read |
|---|---|---|
| lib/features/admin/admin_packages.dart | 834 | 1-834 |
| lib/features/admin/admin_content_cms.dart | 1147 | 1-1147 |
| lib/features/admin/admin_services_cms.dart | 616 | 1-616 |
| lib/features/admin/admin_visas.dart | 330 | 1-330 |
| lib/features/admin/admin_group_tickets.dart | 894 | 1-894 |
| lib/core/utils/export/import_preview.dart | 343 | 1-343 |

Followed into, and read the relevant parts only:
- `admin_ui.dart`: `SectionToolbar` 251, `AsyncSection` 339, `dialogWidth` 566, `FilterDropdown` 572, `ToolbarSearch` 618, `EmptyState` 644, `AdminPanel` 693, `confirmDialog` 715, `runGuarded` 747.
- `admin_providers.dart`: `saveDoc` 624 to `deletePackage` 671, `saveSettings` 1887, `adminPackagesProvider` 150.
- `cms_providers.dart`, `seed_frontend_data.dart`, `csv_import.dart` (`pickCsvRows`), `exporter.dart`/`xlsx.dart`, `travel_package.dart`, `group_ticket.dart`.
- `firestore.rules` 126-216 and 832-835.
- `admin_dashboard.dart` 80-161 and 230.

## Screen inventory

### G13-S1 Packages & Services
- **Where:** admin_packages.dart:40 (`AdminPackagesSection`). **Reached from:** sidebar "Packages & Services" (admin_dashboard.dart:151).
- **Who:** `packages.view`.
  - The row eye needs `packages.publish` (`_canPublish`, line 50) and Delete needs `packages.delete` (line 52).
  - "New Package / Service", "Import Excel", row tap and Move arrows have no gate, although rules need `packages.edit` or `packages.create` (firestore.rules:136-140).
- **Purpose:** the website's catalogue of sellable packages and services.
- **Primary action:** "New Package / Service" (line 123).
- **Data shown:**
  - Toolbar title "Packages & Services", subtitle "Every sellable product — flexible for any service type, fully manual fields.", and a count badge of the filtered items.
  - Search hint "Search title / type / destination…" and filter "Type: All / <types>".
  - One row per package (see S2), sorted by order, then title.
- **Actions:**
  - "Import Excel" opens S36 (`_import`, line 349).
  - "Excel" downloads mavensfly-packages.xlsx through `exportSheet`.
  - "PDF" builds a "Packages & Services Catalogue" report (`exportPdf`).
  - "New Package / Service" opens S3.
  - Empty state button "Import website content" runs `seedFrontendData` (line 159).
- **States:**
  - Loading: skeleton (`AsyncSection`).
  - Error: "Could not load the packages", then either the permission sentence or "A connection problem, not lost data. <raw error>", with "Try again".
  - Empty: "No packages in the backend yet" / "Import everything currently shown on the website with one click, then edit freely — or start from a blank package." This also shows when a filter matches nothing (P12).
- **Feedback:**
  - Seeding: "<n> records imported from the website content."
  - Exports: none.
- **Narrow:** `SectionToolbar` stacks below 640px and wraps (good); `ToolbarSearch` is a fixed 230px (fits). Rows break (S2).
- **Design system:** old.

### G13-S2 Package row
- **Where:** admin_packages.dart:189 `_tile`, inside `AdminPanel` + `ListTile`.
- **Data shown:**
  - Leading circle icon: a mosque for umrah, otherwise travel_explore; gold when enabled, grey when hidden.
  - Title, a type pill, "featured" pill and "hidden" pill (red).
  - Subtitle: subtitle · "<n> nights / <n+1> days" · destination.
  - Price via `formatPkr`.
- **Actions:**
  - Row tap opens S3.
  - "Move up" / "Move down" (tooltips) run `_swapOrder`, which awaits two `saveDoc` order writes but is called from `onPressed` with no error handling, so a failed move is silent (P7). *(corrected on verification: was "two un-awaited writes")*
  - "Download PDF" runs `printPackagePdf` (brochure PDF; design is constrained).
  - "Hide from website" / "Show on website" (only with `packages.publish`) runs `saveDoc('packages', id, {'enabled': …})` un-awaited (P6).
  - "Delete" (only with `packages.delete`) opens S4.
- **Feedback:** delete gives a snackbar "\"<title>\" deleted."; hide, show and move give none.
- **Narrow:** the trailing Row holds the price plus up to five 48px buttons, and the title Row holds up to three non-wrapping pills, so it breaks (P31).
- **Design system:** old (`cc.gold600`, `StatusPill`).

### G13-S3 New Package / Service (edit title: Edit "<title>")
- **Where:** admin_packages.dart:417 `_edit`, which calls `showDialog(barrierDismissible: false)`, and `_PackageEditor` at 428. AlertDialog width `dialogWidth(context, 700)`.
- **Fields:**
  - "Service type (any — e.g. Honeymoon Tour)": autocomplete over `kPackageTypes`.
  - "Storefront section": "Umrah pages" / "Tours pages".
  - "Featured" switch.
  - "Title *", "Subtitle", "Description".
  - "Price *", "Currency" (default PKR), "Nights (0 = n/a)", "Destination".
  - "Makkah hotel (Umrah)", "Madinah hotel (Umrah)".
  - "Image URL" and "Gallery photo URLs (one per line)".
  - "Inclusions (one per line)" and "Exclusions (one per line)".
  - "Itinerary / plan (one per line)" and "Required documents (one per line)".
  - "Terms & conditions".
  - "FAQS" rows (Question / Answer) and "CUSTOM FIELDS — any structure this service needs" rows ("Label (e.g. Visa validity)" / "Value (e.g. 90 days)"), each with "Add row" and an untooltipped X.
- **Validation:** on submit only, through snackbars that appear behind the dialog.
  - "Give the package a title before saving."
  - "The price is not a number — digits only, e.g. 185000."
  - A 0 or blank price leads to S5.
  - Nights: none (P28).
- **Actions:** "Cancel"; "Save" calls `savePackage(pkg, existingId)`, a full `set()` (admin_providers.dart:662).
- **Feedback:** none on success (the dialog closes). On failure: none, because the exception is unhandled (P4). No busy state, so double saves are possible (P5).
- **Destructive:** row X buttons remove typed rows without a confirm (minor).
- **Narrow:** breaks; fixed 130px and 90px boxes sit inside multi-field Rows (P29).
- **Design system:** old.

### G13-S4 Delete "<title>"?
- **Where:** admin_packages.dart:287 (`confirmDialog`).
- **Message:** "The package is removed from the backend and the website."
- **Buttons:** "Cancel" / "Delete" (red).
- **On confirm:** `runGuarded(deletePackage)` with success "\"<title>\" deleted.". A denial is explained.

### G13-S5 Save with no price?
- **Where:** admin_packages.dart:699.
- **Message:** "The public page will show this package at PKR 0. Continue only if that is intended."
- **Buttons:** "Cancel" / "Save at PKR 0" (not red).
- Good guard; keep it.

### G13-S6 Group Tickets
- **Where:** admin_group_tickets.dart:36. **Reached from:** sidebar "Group Tickets" (admin_dashboard.dart:154).
- **Who:**
  - `groupTickets.view`.
  - Delete needs `groupTickets.delete`.
  - `seesCost` is true for the Super Admin or Accounts department (line 54).
  - New, Edit, Import and the eye are ungated.
- **Primary action:** "New Group Ticket".
- **Data shown:**
  - Toolbar "Group Tickets" with subtitle "Blocked-seat inventory — one-way, return and multi-city groups." and a filtered count.
  - **KPI strip** (`StatCard` ×4, fixed 190px wide each, in a Wrap): "Active groups", "Seats available", "Filling fast", "Sold out". Counted over all tickets, not the filtered ones.
  - Search "Search route / airline…", "Type: All/One Way/Return/Multi-City", "Status: All/Available/Filling Fast/Sold Out/Closed".
  - Rows (S7).
- **Actions:**
  - "Import Excel" opens S36.
  - "Excel" exports an xlsx; its cost column appears only when `seesCost` is true.
  - "PDF" builds the "Group Tickets Inventory" report.
  - "New Group Ticket" opens S8.
  - Empty state button "Add first group".
- **States:**
  - Loading: skeleton.
  - Error: "Could not load the group tickets" with "Try again".
  - Empty: "No group tickets yet" / "Add your blocked-seat groups manually or import a full inventory from Excel." This also shows under filters (P13).
- **Narrow:** the toolbar and KPI cards wrap; rows are risky (S7).
- **Design system:** old.

### G13-S7 Group ticket row
- **Where:** admin_group_tickets.dart:208.
- **Data shown:**
  - Status-coloured circle with a trip icon.
  - "<airline> · <route>", a status pill, a trip-type pill and "hidden".
  - Subtitle: "Departs …", "Returns …", class, baggage, "<avail>/<total> seats".
  - "<currency> <selling>", plus "cost <n>" for cost users.
- **Actions:**
  - "Fare sheet PDF" runs `printGroupTicketPdf` (constrained PDF design).
  - "Hide from website" / "Show on website" runs an un-awaited `saveDoc`, with no gate (P8).
  - "Delete" (`groupTickets.delete`) opens S9.
  - Row tap opens S8.
- **Narrow:** trailing price column plus three icons, and a title Row with three pills: risky.

### G13-S8 New Group Ticket (edit title: Edit Group Ticket)
- **Where:** admin_group_tickets.dart:481 `_edit`, which opens `_GroupTicketEditor` (489). Width `dialogWidth(680)`; dismissible by an outside click, which discards everything typed (P49).
- **Fields:**
  - "Trip type" (One Way / Return / Multi-City). Changing it trims or adds segments (P34).
  - "Class" (Economy / Premium Economy / Business / First).
  - "Status" (Available / Filling Fast / Sold Out / Closed).
  - "FLIGHT SEGMENTS": cards headed "OUTBOUND"/"RETURN" or "SEGMENT n", with "Airline", "Flight #", "From *", "To *", "Date (15 Sep 2026)", "Departs", "Arrives" (all free text, P50), and an untooltipped X.
  - "Add segment" (multi-city only).
  - "Baggage (30kg + 7kg)", "Seats total", "Seats available".
  - "Cost price (internal)" (cost users only), "Selling price *", "Currency".
  - "Notes", "Terms & conditions (shown on PDF)".
- **Validation:** only "Add at least one flight segment." (snackbar). Numbers are parsed silently to 0 (P3). Status is recomputed from seats (P33).
- **Primary action:** "Save group ticket" runs `runGuarded(saveDoc)` with success "Group ticket saved." and an explained denial. No busy state.
- **Narrow:** breaks (P32).
- **Design system:** old.

### G13-S9 Delete group ticket?
- **Where:** admin_group_tickets.dart:303.
- **Message:** "\"<airline> <route>\" will be removed from the backend and the website."
- **On confirm:** guarded delete with "<route> deleted.".

### G13-S10 Services & Rates
- **Where:** admin_services_cms.dart:18. **Reached from:** sidebar "Services & Rates" (admin_dashboard.dart:157).
- **Who:** the Super Admin or the Visas, Hotels, Ticketing or Transport department (`_serviceDepts`, admin_dashboard.dart:91; corrected on verification, was :89), matching the rules' `isServiceDept`.
- **Data shown:**
  - Header "Services & Rates" with "Categories › services › rate options. Everything here shows live on the public site (Services pages)."
  - Three columns: Categories, then "Services" (after a category is picked; until then "Select a category"), then "Rate options" (after a service is picked; until then "Select a service").
- **Actions:**
  - "Import Excel" opens S36.
  - "Excel" downloads mavensfly-services-rates.xlsx.
  - "Import website content" (shown when there are no categories, including while loading) runs the seed.
- **Primary action:** none clear. "Add" is an icon in each column.
- **States:** loading none, error silent (`.value ?? []`, P11); empty "Nothing yet — add one.".
- **Narrow:** breaks (P30).
- **Design system:** old.

### G13-S11 Categories / Services / Rate options panel
- **Where:** admin_services_cms.dart:481 `_EntityColumn`.
- **Header:** title plus "Add" (icon, gold).
- **Rows:**
  - Label and detail. Categories show the department label plus " · hidden"; services show "hidden"; rates show "PKR n · detail · hidden".
  - The selected row is tinted `cc.gold100`.
- **Row actions:**
  - "Move up" calls `setOrder` with the previous row's order − 1. There is no Move down.
  - "Disable (hide from site)" / "Enable" calls `setEnabled`.
  - "Edit".
  - "Delete" opens S15.
- None of the row writes is awaited and none gives feedback (P10).

### G13-S12 New Category / Edit Category
- **Where:** admin_services_cms.dart:290.
- **Fields:** "Title (e.g. Umrah Visa)", "Short subtitle", "Owning department" (every department except Super Admin). No validation.
- **Save:** `runGuarded(saveDoc)` with "Category saved.". The dialog stays open on failure.

### G13-S13 New Service / Edit Service
- **Where:** admin_services_cms.dart:357.
- **Fields:** "Title (e.g. Saudi Umrah Visa)", "Description", "Photo URL (optional)". No validation.
- **Save:** "Service saved.".

### G13-S14 New Rate / Edit Rate
- **Where:** admin_services_cms.dart:418.
- **Fields:** "Label (e.g. 28 Days Visa)", "Price PKR", "Detail (e.g. 3–7 working days)".
- **Price:** parsed with `int.tryParse(price.text.trim()) ?? 0` (P2).
- **Save:** "Rate saved.".

### G13-S15 Delete "<label>"? (Services & Rates)
- **Where:** admin_services_cms.dart:588.
- **Message:** "This service/rate disappears from the public website immediately. There is no undo." The same text is used for categories (P35).
- **On confirm:** an un-awaited `deleteDoc` with no feedback.

### G13-S16 Visas
- **Where:** admin_visas.dart:17. **Reached from:** sidebar "Visas" (admin_dashboard.dart:160).
- **Who:** the Super Admin or the Visas department.
- **Page header:** no title. A grey sentence reads "Visa rates, requirements and covers — customers see changes instantly. \"Visa is charged as per number of days\" — manage the day tiers per visa.", followed by the "New Visa" button.
- **Rows:**
  - A card per visa. The icon is approval, or a crossed eye when hidden.
  - Country plus a "POPULAR" pill.
  - Subtitle "<visa type> · <tier>: PKR n · …" or "no rates set".
  - Pencil "Edit"; a row tap also edits.
- **States:**
  - Loading: skeleton.
  - Error: "Could not load the visa list" with "Try again".
  - Empty: "No visas configured yet" / "Press New Visa to add the first country — rates, day tiers, requirements and cover photo." This practically never shows, because built-ins always merge in.
- **Narrow:** ok.

### G13-S17 New Visa (edit title: Edit <country>)
- **Where:** admin_visas.dart:129. `Form` with `TextFormField`s at width `dialogWidth(560)`.
- **Fields:**
  - "Visible" switch and "Popular" switch.
  - "Country / destination *" (inline "Required").
  - "URL slug * (e.g. uae — cannot change later)": inline "Required" or "Lowercase letters, numbers and dashes only"; disabled when editing.
  - "Visa type (e.g. Visit visa 30/60 day)", "Processing time", "Length of stay", "Cover photo URL (https://…)".
  - "Rates by days — one per line as: 30 days | 32000" (P24).
  - "Required documents — one per line", "Overview (customer-facing)", "Note banner (optional)".
- **Buttons:** "Reset to defaults" (red text, edit only) opens S18; "Cancel"; "Save" / "Saving…".
- **Save:** `saveDoc('visas', slug, …)` merges and closes the dialog with no message. On error the snackbar shows "Save failed: <raw>" (P27). A taken slug overwrites (P25).
- This is the only editor in the group with real inline validation.

### G13-S18 Reset <country> to defaults?
- **Where:** admin_visas.dart:231.
- **Message:** "Every price tier, processing time and document requirement typed for <country> is deleted and the built-in defaults come back. This cannot be undone."
- **Buttons:** "Cancel" / "Reset" (red).
- **On confirm:** guarded `deleteDoc`, with "<country> reset to defaults.". For a custom visa this deletes the visa entirely (P26).

### G13-S19 Website Content
- **Where:** admin_content_cms.dart:17. A `DefaultTabController` with a scrollable TabBar holding ten tabs: "Reviews", "FAQs", "Offers", "News/Blog", "Airlines", "Booking Docs", "Pricing", "AI Bot", "Hero", "Contact & Footer".
- **Who:** `content.edit` (admin_dashboard.dart:230).
  - The rules allow the content collections to `canEditContent()`.
  - `settings/*` (Pricing, AI Bot texts and switch, Hero, Contact & Footer) is Super-Admin-only (firestore.rules:834).
- **Header:** no page title or explanation; the tab bar starts at the top.

### G13-S20 Reviews (tab)
- **Where:** admin_content_cms.dart:438, which wraps `_CrudList` (S33).
- **Row label:** "<name> — <n>-star" plus emoji "📷" (photo) or "🎬" (video).
- **Row detail:** the quote.
- Customer-submitted reviews arrive hidden and are not marked as waiting (P19).

### G13-S21 New Review / Edit Review
- **Where:** admin_content_cms.dart:455.
- **Fields:** "Customer name", "Detail (e.g. Executive Umrah — Lahore)", "Quote", "Stars (1–5)", "Video URL (YouTube or .mp4, optional)".
- **Photo:** "Add photo / screenshot" / "Photo attached", plus "Remove photo". The limit is 600 KB: "Image too large (max 600 KB)." The image is stored as base64 in the document.
- **Save:** guarded, with "Review saved.". No validation (P36, P37).

### G13-S22 FAQs
- **Where:** admin_content_cms.dart:903.
- **Row:** question, then "<category> · <answer>".
- **Dialog:** "New FAQ"/"Edit FAQ" with "Question", "Answer", "Category (Bookings/Umrah/Visas/Payments…)" (default "General").

### G13-S23 Offers
- **Where:** admin_content_cms.dart:943.
- **Row:** "<badge> — <title>", then "<detail> › <targetPath>".
- **Dialog:** "New Offer"/"Edit Offer" with "Title (e.g. Ramadan Umrah Early-Bird)", "Detail line", "Badge (OFFER / HOT / NEW)", "Target path (/umrah-packages)".

### G13-S24 News/Blog
- **Where:** admin_content_cms.dart:987.
- **Dialog:** "New Post / Announcement"/"Edit Post" with "Title", "Body (plain text, blank line = paragraph)" (8 lines), "Image URL (optional)".

### G13-S25 / S26 Airlines and New Airline / Edit Airline
- **Where:** admin_content_cms.dart:577 and 593.
- **Row:** name plus "🖼", then "Logo uploaded — shown on the homepage card" or "No logo yet — a monogram badge is shown instead".
- **Dialog:**
  - "Airline name (e.g. QATAR AIRWAYS)".
  - Logo preview at 42px, "Upload logo (PNG best)" / "Replace logo", "Remove logo".
  - "Logo too large (max 600 KB). PNG with transparency looks best."
  - Save gives "Airline saved.".

### G13-S27 Booking Docs
- **Where:** admin_content_cms.dart:704.
- **Row:** the title, then "Required for: <all|umrah|tours>", showing the raw id.
- **Dialog:** "New Required Document"/"Edit Required Document" with "Document title (e.g. Passport front page)" and "Required for bookings of": "All bookings" / "Umrah packages only" / "Tours only".
- **Save:** "Booking document saved.".

### G13-S28 Pricing — "Booking price calculator"
- **Where:** admin_content_cms.dart:792.
- **Help text:** "Applied live in the booking summary: subtotal − discount, then tax on the remainder. Set 0 to hide a line."
- **Fields:** "Tax %" and "Discount %" (suffix %). Parsed with `double.tryParse ?? 0` (P22).
- **Save:** "Save" / "Saving…".
  - Success: "Saved — live now.".
  - Error: red "Nothing was saved: <e>". For non-super users this reads "Bad state: permission-denied: …" (P20).
- **Loading:** blank fields (P23).

### G13-S29 AI Bot
- **Where:** admin_content_cms.dart:88.
- **Assistant card:**
  - "Assistant on the website" with an unlabelled Switch that writes un-awaited (P21).
  - Help text: "The bot answers from your rules below first, then built-in knowledge (…). Anything it can't answer is handed to WhatsApp and logged as a lead."
  - "Greeting message" and "Fallback (when the bot has no answer)".
  - "Save texts" / "Saving…", with "Saved — live now." or "Nothing was saved: …".
- **"Automation rules":**
  - Help text: "If a visitor's message contains any keyword, the bot sends your reply. Example — keywords: \"ramadan, ramzan\" › reply with your Ramadan offer."
  - A `_CrudList` of botRules in a fixed 420px box (P44).
- **Narrow:** ok; the header Row is Text + Spacer + Switch.

### G13-S30 New Rule / Edit Rule
- **Where:** admin_content_cms.dart:223, through `_formDialog`.
- **Fields:** "Keywords (comma separated)" (lower-cased) and "Bot reply".
- **Save:** "Saved.".

### G13-S31 Hero — "Homepage hero text"
- **Where:** admin_content_cms.dart:54, which builds `_SettingsFormTab` (1030).
- **Fields:** "Headline (use \n for line break)", "Sub-headline", "Headline (Urdu, optional)", "Sub-headline (Urdu, optional)".
- **Help text:** "Leave a field empty to use the built-in default."
- **Save:** as in Pricing, writing to settings/hero.

### G13-S32 Contact & Footer — "Contact, footer & socials"
- **Where:** admin_content_cms.dart:64.
- **Fields:** "WhatsApp number (92XXXXXXXXXX)", "Phone shown on site", "Footer company description", "Facebook URL", "Instagram URL", "TikTok URL", "Office address". No format validation.
- **Save:** writes to settings/site.

### G13-S33 Content list (generic `_CrudList`)
- **Where:** admin_content_cms.dart:257.
- **Header:** "Add" (filled, right-aligned).
- **Rows:** dense cards; disabled rows are greyed.
- **Row actions:**
  - Eye ("Hide from site"/"Show on site") calls `setEnabled` un-awaited.
  - Pencil (no tooltip).
  - Red bin (no tooltip) opens S34.
- **Empty:** "Nothing yet — the site shows its built-in content until you add items here."
- **Error:** "Could not load the <collection> list", for example "the docRequirements list", showing the collection id to staff. No retry (P48).

### G13-S34 Delete this item?
- **Where:** admin_content_cms.dart:355.
- **Message:** "It disappears from the public website immediately. There is no undo."
- **On confirm:** an un-awaited `deleteDoc` (P9).

### G13-S35 Generic form dialog
- **Where:** admin_content_cms.dart:386.
- **Save:** `runGuarded(onSave, success: 'Saved.')`. It closes only on success, which is good. No validation (P36).

### G13-S36 Import <module> (step 1)
- **Where:** import_preview.dart:70 `_pickAndParse`. Fixed width 420, clamped on phones.
- **Text:** "Upload an Excel-compatible CSV file. Start from the sample template so the columns match — extra columns are ignored."
- **Column chips:** required columns carry " *", with no legend.
- **Buttons:**
  - "Cancel".
  - "Sample template" downloads an **.xlsx** (P1).
  - "Choose file" opens a csv/txt picker.
- **Error:** "The file has no data rows below the header.".
- **Column sets:**
  - Packages: Title*, Type, Category, Subtitle, Price PKR*, Nights, Destination, Makkah hotel, Madinah hotel, Inclusions, Exclusions, Itinerary, Required documents, Terms, Featured.
  - Group tickets: Trip type*, Airline*, Departure city*, Arrival city*, Departure date*, Return date, Flight number, Class, Baggage, Seats total*, Seats available, Cost price, Selling price*, Currency, Status, Notes.
  - Services: Category*, Department, Service*, Description, Rate label, Price PKR, Rate detail.

### G13-S37 Preview — <module title>
- **Where:** import_preview.dart:135. Fixed width 760, clamped.
- **Missing columns:** "Missing required columns: <list>. Download the sample template and match its headers." (red).
- **Otherwise:**
  - Summary line "<n> valid row(s) ready · <m> row(s) with problems".
  - A scrollable error box with lines like "Row 4: Title is empty, Price PKR must be a number" (errors follow the column order; corrected on verification).
  - A DataTable of the first 12 valid rows, each column a fixed 130px.
  - "…and <k> more row(s)".
- **Import:** "Import <n> row(s)" with a spinner while busy. The result is "<n> record(s) imported." or "Import failed: <raw>". A partial write is not reported (P41).

### G13-S38 Service type suggestions [added on verification]
- **Where:** admin_packages.dart:771, an `Autocomplete<String>` behind the "Service type (any — e.g. Honeymoon Tour)" field of S3.
- **Shows:** the nine `kPackageTypes` (line 28): "Umrah Package", "International Tour", "Honeymoon Tour", "Family Tour", "Visa Service", "Transport Service", "Ticketing Service", "Group Ticket", "Hotel Package", filtered by what is typed. Free text stays allowed.
- **Empty:** when nothing matches, no list appears (blank); nothing says the typed value will be used as-is.
- **Narrow:** the field is the flex-2 part of S3's first Row, about 130px wide on a phone, so the suggestion list is cramped (risky).
- **Design system:** old (Material default overlay).

## UX problems

(Full text in the JSON. Severity after verification: blocker 7, major 30, minor 12. Was: blocker 11, major 27, minor 9.)

| ID | Sev | Category | Screen | Where | Quote | Fix (short) |
|---|---|---|---|---|---|---|
| G13-P1 | blocker | form-validation | S36 | import_preview.dart:109 | `'Sample template'` downloads .xlsx; picker takes .csv/.txt | Template and picker agree; say the file type |
| G13-P2 | blocker | form-validation | S14 | admin_services_cms.dart:462 | `int.tryParse(price.text.trim()) ?? 0`; corrected: the group-ticket editor has the same gap, so not "every other price field" strips commas | Money input accepting commas, inline error |
| G13-P3 | blocker | form-validation | S8 | admin_group_tickets.dart:869 | `int.tryParse(_sell.text) ?? 0` (also seats); corrected: '40 ' parses fine, '40 seats' or '4O' saves 0 | Inline-validated numbers |
| G13-P4 | blocker | error-state | S3 | admin_packages.dart:761 | `.savePackage(pkg, existingId: e?.id);` unguarded | Guarded save with toast/error |
| G13-P5 | major | perceived-performance | S3 | admin_packages.dart:764 | `'Save'` no busy state, so duplicate packages | Disable while saving |
| G13-P6 | major (severity corrected: was blocker) | error-state | S2 | admin_packages.dart:276 | un-awaited `{'enabled': !p.enabled}` | Await, toast, error |
| G13-P7 | major | other | S2 | admin_packages.dart:307 | `a.order == b.order ? b.order + 1`; corrected: the writes are awaited, the caller has no error handling | Renumber / drag reorder |
| G13-P8 | blocker | error-state | S7 | admin_group_tickets.dart:291 | ungated, un-awaited eye | Gate + await + toast |
| G13-P9 | major (severity corrected: was blocker) | error-state | S34 | admin_content_cms.dart:364 | `repo.deleteDoc(` un-awaited | Await + toast |
| G13-P10 | major (severity corrected: was blocker) | error-state | S11 | admin_services_cms.dart:598 | delete/order/enable un-awaited | Await + toast |
| G13-P11 | major (severity corrected: was blocker) | loading-state | S10 | admin_services_cms.dart:33 | `.value ?? const <ServiceCategory>[]` | AsyncSection |
| G13-P12 | major | empty-state | S1 | admin_packages.dart:152 | `'No packages in the backend yet'` on filtered list | Separate no-results state |
| G13-P13 | major | empty-state | S6 | admin_group_tickets.dart:183 | `'No group tickets yet'` on filtered list | Separate no-results state |
| G13-P14 | major | other | S1 | admin_packages.dart:171 | `'Import website content'` seeds all empty collections | Scope + explain + confirm |
| G13-P15 | minor (severity corrected: was major) | label-jargon | S1 | admin_packages.dart:290 | "backend" | Plain words |
| G13-P16 | minor (severity corrected: was major) | label-jargon | S6 | admin_group_tickets.dart:105 | `'Excel'` / `'PDF'` / `'Import Excel'` | Import / Export menus |
| G13-P17 | major | other | S1 | admin_packages.dart:388 | `id: '',` import always creates; Enabled ignored | Match-or-create preview |
| G13-P18 | major | other | S6 | admin_group_tickets.dart:325 | `'Flight numbers'` vs import `'Flight number'`; status labels vs ids | One column definition |
| G13-P19 | major | status-clarity | S20 | admin_content_cms.dart:318 | pending reviews only greyed | "Waiting for approval" |
| G13-P20 | major | error-state | S28 | admin_content_cms.dart:887 | `'Nothing was saved: $e'` for every non-super save | Read-only for non-super |
| G13-P21 | blocker | error-state | S29 | admin_content_cms.dart:137 | `saveSettings('bot', {'enabled': v})` un-awaited | Labelled, awaited switch |
| G13-P22 | major | form-validation | S28 | admin_content_cms.dart:858 | `double.tryParse(...) ?? 0` | 0-100 inline check |
| G13-P23 | major | loading-state | S31 | admin_content_cms.dart:1069 | blank fields until load; Save can blank live text | Skeleton, Save disabled until loaded |
| G13-P24 | major | form-validation | S17 | admin_visas.dart:306 | lines without `'|'` dropped | Tier table editor |
| G13-P25 | blocker | other | S17 | admin_visas.dart:318 | new slug merges over existing visa | Inline "already exists" |
| G13-P26 | major | destructive-confirm | S18 | admin_visas.dart:234 | reset deletes custom visa | Wording by case |
| G13-P27 | minor (severity corrected: was major) | feedback | S17 | admin_visas.dart:324 | `'Save failed: $e'`, no success toast | Guarded helper |
| G13-P28 | major | form-validation | S3 | admin_packages.dart:723 | nights silently 0 for '14 nights' (corrected: '14 ' parses fine); checks as snackbars | Inline validation |
| G13-P29 | major | responsive | S3 | admin_packages.dart:528 | `width: 130,` in multi-field rows | Single column on phone |
| G13-P30 | major | responsive | S10 | admin_services_cms.dart:122 | three columns in one Row | Drill-down on phone |
| G13-P31 | major | responsive | S2 | admin_packages.dart:242 | trailing Row of price + 5 icons | Card + overflow menu |
| G13-P32 | major | responsive | S8 | admin_group_tickets.dart:704 | 3 dropdowns / 4 fields per Row | Stack on phone |
| G13-P33 | major | status-clarity | S8 | admin_group_tickets.dart:855 | status silently recomputed | Explain + live preview |
| G13-P34 | minor | destructive-confirm | S8 | admin_group_tickets.dart:614 | trip-type change discards segments | Keep or ask |
| G13-P35 | major | destructive-confirm | S15 | admin_services_cms.dart:593 | category delete orphans children | Name level + child count |
| G13-P36 | major | form-validation | S35 | admin_content_cms.dart:427 | no required checks in content forms | Required markers + inline |
| G13-P37 | minor | form-validation | S21 | admin_content_cms.dart:555 | Stars clamped silently | Star picker |
| G13-P38 | major | label-jargon | S31 | admin_content_cms.dart:58 | "use \n for line break", "Target path", "URL slug", "Hero", "AI Bot" | Plain labels |
| G13-P39 | minor | accessibility-contrast | S33 | admin_content_cms.dart:342 | 4 icon buttons without tooltip | Tooltips + semantics |
| G13-P40 | minor | consistency | S11 | admin_services_cms.dart:110 | five ways to say "hidden" | One Live/Hidden badge |
| G13-P41 | major | other | S37 | import_preview.dart:335 | `'Import failed: $e'` hides partial import | Report N of M written |
| G13-P42 | major | hierarchy | S1 | admin_packages.dart:123 | write buttons shown to view-only users | Hide/disable with reason |
| G13-P43 | minor | feedback | S1 | admin_packages.dart:263 | PDF/Excel with no busy or error | Busy + error toast |
| G13-P44 | minor | other | S29 | admin_content_cms.dart:210 | `height: 420,` nested scroll | Grow with page |
| G13-P45 | minor | other | S33 | admin_content_cms.dart:301 | no reorder; plain empty | Designed empty + reorder |
| G13-P47 | minor | label-jargon | S16 | admin_visas.dart:43 | untitled page, no search | Title, search, "Customised" badge |
| G13-P48 | minor | error-state | S33 | admin_content_cms.dart:297 | `what: 'the $collection list'`: "Could not load the docRequirements list", no Try again [added on verification] | Plain names + Try again |
| G13-P49 | major | destructive-confirm | S8 | admin_group_tickets.dart:482 | group-ticket and visa (admin_visas.dart:122) editors close on an outside click, losing typed data [added on verification] | No outside dismiss; "Discard changes?" |
| G13-P50 | major | form-validation | S8 | admin_group_tickets.dart:730 | `'Date (15 Sep 2026)'` free text; "From *"/"To *" not enforced (line 840 uses OR) [added on verification] | Date picker, inline required checks |

What a new staff member experiences, for the blockers:
- **P1.** You fill the downloaded template, press "Choose file", and your file is greyed out in the picker.
- **P2 and P3.** You type a price the normal way with a comma, see "saved", and the website shows PKR 0, or the group shows Sold Out.
- **P4.** You are a sales agent, you open a package, change it and press Save: the dialog just stays there, with no message.
- **P8 and P21.** You press the eye on a group, or the assistant switch, and it does not stick; nothing tells you that your account cannot do this.
- **P25.** "New Visa" with slug "uae" silently replaces the live UAE visa prices.

## Business-logic flags (not UX fixes)

1. **admin_group_tickets.dart:54.** Cost price visibility is by department (Super Admin, Accounts), not by a permission. Meanwhile the import template offers "Cost price" to everyone (line 406).
2. **admin_group_tickets.dart:855.** Status follows seats: 0 seats means soldOut; seats above 0 undo a manual soldOut; only closed is manual. The code comment says this is intended. Keep it and explain it.
3. **admin_packages.dart:756.** A new package is created with `enabled: true`, and the create rule does not check `packages.publish`, so a creator without publish rights can put a package live.
4. **admin_packages.dart:243.** The list always formats as PKR although the editor saves a free "Currency".
5. **admin_visas.dart:242.** "Reset to defaults" deletes `visas/{slug}`, which is a restore for built-in slugs and a full delete for custom ones.
6. **admin_services_cms.dart:598.** Deleting a category or service leaves its children orphaned.
7. **admin_content_cms.dart:792.** A tax/discount % for the booking calculator lives in Website Content, separate from the finance "Tax & Charges" section.
   - Also to confirm with the owner: whether the static public site still reads `settings/pricing|hero|site|bot` and the content collections. The success text says "Saved — live now.", and the readers found are Flutter public screens (booking_screen.dart, home_screen.dart, assistant_widget.dart).
8. **seed_frontend_data.dart:120.** The seed creates sample group tickets (40 seats, placeholder note) when Group Tickets is empty. It is triggered from Packages and from Services & Rates.
9. **admin_group_tickets.dart:422.** Import maps any unknown trip type to one-way, and a Return row without a return date gets only the outbound segment.

## Must-keep behaviours found here

- Per-row "Download PDF" package brochure (admin_packages.dart:261) and "Fare sheet PDF" (admin_group_tickets.dart:277). Their PDF designs must not change.
- Group Tickets **KPI strip** (admin_group_tickets.dart:126).
- Cost hidden from non-cost users in the list, the editor and both exports (admin_group_tickets.dart:359).
- Status-follows-seats rule (admin_group_tickets.dart:855).
- "Save with no price?" guard and the price-not-a-number check (admin_packages.dart:698).
- `barrierDismissible: false` on the package editor (admin_packages.dart:422).
- Confirms on every delete and on visa reset (admin_visas.dart:231).
- Dialogs stay open on a refused save (admin_content_cms.dart:427).
- The import flow: template, required-column check, per-row errors with row numbers, preview, only valid rows written (import_preview.dart:168).
- Visa slug is immutable after creation, and the per-slug override model (admin_visas.dart:194).
- Row action gates on `packages.publish`, `packages.delete` and `groupTickets.delete` (admin_packages.dart:265).
- Free-text package type with suggestions (admin_packages.dart:28).
- "Import website content" only seeds collections that are empty on the server, so it never overwrites real data (seed_frontend_data.dart:21) [added on verification].
- The Group Tickets KPI strip counts all tickets, while the list count follows the filters (admin_group_tickets.dart:81) [added on verification].
- None of the quotation must-keeps (drafts, popup creation, validity, voucher picker, language gate, PDF theme choice) appear in these files.
- **Tests:** none pin these files. Command run:

```
grep -rln "AdminPackagesSection\|AdminContentCms\|AdminServicesCms\|AdminVisasScreen\|AdminGroupTicketsSection\|showCsvImportDialog\|ImportColumn\|requiredNumber\|optionalNumber\|admin_packages\|admin_content_cms\|admin_services_cms\|admin_visas\|admin_group_tickets\|import_preview" test tool
# → no output
```

## Backend contract touched

No gateway actions and no HTTP calls. Every call is a direct Firestore read or write through `AdminRepo` (admin_providers.dart:624-674 and 1887), and each write also adds an `activity` document (`_log`, admin_providers.dart:612).

| Kind | Name | Where |
|---|---|---|
| read | packages stream | admin_providers.dart:150 |
| write | packages set (savePackage) / merge enabled / merge order ×2 / delete / add per import row | admin_packages.dart:761, 276, 308, 295, 387 |
| write | seedFrontendData: packages, categories, services, rates, groupTickets, docRequirements (only empty collections) | admin_packages.dart:159; admin_services_cms.dart:83 |
| read | groupTickets stream | group_tickets_providers.dart:8 |
| write | groupTickets add/merge, merge enabled, delete, add per import row | admin_group_tickets.dart:882, 291, 311, 447 |
| read | categories, services, rates | cms_providers.dart:36-43 |
| write | categories/services/rates saveDoc, setOrder, setEnabled, deleteDoc, addDoc on import | admin_services_cms.dart:336, 562, 572, 598, 245 |
| read | visas (merged over built-ins) | cms_providers.dart:103 |
| write | visas/{slug} merge; delete on reset | admin_visas.dart:317, 244 |
| read | reviews, faqs, offers, posts, airlines, docRequirements, botRules | cms_providers.dart:45-139 |
| write | those collections saveDoc / setEnabled / deleteDoc | admin_content_cms.dart:548, 334, 364 |
| read | settings/site, hero, pricing, bot | cms_providers.dart:62, 82, 129, 143 |
| write | settings/bot, settings/pricing, settings/hero, settings/site (saveSettings merge, Super Admin only) | admin_content_cms.dart:137, 167, 856, 1102 |
| auth | staffSelfProvider (`staffCan` keys, department for cost) | admin_packages.dart:51; admin_group_tickets.dart:53 |
| other | file_selector pickers (csv/txt; png/jpg/jpeg/webp); client-side xlsx/PDF generation | import_preview.dart:122; admin_content_cms.dart:499 |

## Design-system usage (numbers from grep over YOUR files only; show the commands)

```
F="lib/features/admin/admin_packages.dart lib/features/admin/admin_content_cms.dart lib/features/admin/admin_services_cms.dart lib/features/admin/admin_visas.dart lib/features/admin/admin_group_tickets.dart lib/core/utils/export/import_preview.dart"
grep -cE '<pattern>' $F     # lines per file, order: packages, content_cms, services_cms, visas, group_tickets, import_preview
```

| Pattern | pkg | content | services | visas | groups | import | Total |
|---|---|---|---|---|---|---|---|
| `Color\(0x` raw literals | 0 | 0 | 0 | 0 | 0 | 0 | **0** |
| `(^|[^A-Za-z])Colors\.` | 0 | 0 | 0 | 0 | 0 | 0 | **0** |
| `\bcc\.` (older console palette) | 12 | 9 | 5 | 7 | 13 | 0 | **46** |
| `AppColors\.` (older tokens) | 0 | 0 | 0 | 0 | 0 | 6 | **6** |
| `AdminColors\.` (new tokens) | 0 | 0 | 0 | 0 | 0 | 0 | **0** |
| `AdminSpacing\.` | 0 | 0 | 0 | 0 | 0 | 0 | **0** |
| `AppSpace\.` | 30 | 21 | 13 | 7 | 26 | 4 | **101** |
| `fontSize:` literals | 2 | 3 | 2 | 2 | 4 | 4 | **17** |
| `TextStyle\(` | 0 | 0 | 0 | 1 | 0 | 0 | **1** |
| `AppType\.` | 5 | 11 | 8 | 4 | 6 | 8 | **42** |
| `GoogleFonts\.` | 0 | 0 | 0 | 0 | 0 | 0 | **0** |
| `ElevatedButton` | 0 | 0 | 0 | 0 | 0 | 0 | **0** |
| `FilledButton` | 3 | 8 | 4 | 2 | 3 | 2 | **22** |
| `OutlinedButton` | 3 | 2 | 2 | 0 | 3 | 1 | **11** |
| `TextButton` | 2 | 4 | 3 | 2 | 2 | 2 | **15** |
| `IconButton\(` | 6 | 5 | 5 | 1 | 4 | 0 | **21** |
| `tooltip:` | 5 | 3 | 5 | 1 | 3 | 0 | 17 |
| IconButtons with no tooltip | 1 (819) | 2 (342, 349) | 0 | 0 | 1 (685) | 0 | **4** |
| `(^|[^a-zA-Z])SnackBar\(` | | | | | | | **17** (`grep -oE … \| wc -l`) |
| `AlertDialog\(` | 1 | 4 | 3 | 1 | 1 | 2 | **12** |
| `showDialog` | 1 | 4 | 3 | 1 | 1 | 2 | **12** |
| `CircularProgressIndicator` | 0 | 0 | 0 | 0 | 0 | 1 | **1** (import button) |
| `LinearProgressIndicator` | 0 | 0 | 0 | 0 | 0 | 0 | **0** |
| skeleton widgets in these files | 0 | 0 | 0 | 0 | 0 | 0 | 0 (skeleton comes from `AsyncSection`) |

Shared components used (`grep -oE … | wc -l`):
- `runGuarded(` 11, `confirmDialog(` 6, `dialogWidth(` 10, `AsyncSection<` 4.
- `EmptyState(` 3, `SectionToolbar(` 2, `StatusPill(` 6, `StatCard(` 4.
- `AdminPanel(` 2, `ToolbarSearch(` 2, `FilterDropdown<` 3.
- No `AppTable` and no new-system widget.

**Verdict:** these files are entirely in the older console system. There are no raw colours, so the swap to `AdminColors` is mechanical. `TextStyle(color: cc.error)` appears once (admin_visas.dart:251). The `fontSize` overrides on `AppType` are 15, 14, 11.5, 11, 10, 9.5, 9 and 8.5.

## Redesign recommendations

**Pattern A: Catalogue list page.** Applies to Packages & Services (S1/S2), Group Tickets (S6/S7) and Visas (S16).
- **Header:** page title and count, one primary button ("New package" / "New group ticket" / "New visa"), and a secondary "Import / Export" menu holding "Import from Excel", "Download as Excel" and "Download as PDF".
- **Filter bar:** search plus dropdowns, and "Clear filters".
- **KPI strip:** Group Tickets keeps its four cards and makes them clickable filters.
- **List:**
  - Desktop: a table.
  - Phone: cards with title, wrapping badges, price, and one overflow menu (Edit, Download PDF/Fare sheet, Show/Hide on website, Move, Delete).
  - Every write is awaited, with a toast and a readable error.
  - Write actions are hidden or disabled for view-only users.
- **States:** skeleton; error with "Try again"; first-use empty versus "No matches"; a Live / Hidden / Featured / Customised badge.
- **Behaviour and backend unchanged:** same providers, `saveDoc`/`savePackage`/`deleteDoc` calls and PDFs.

**Pattern B: Record editor side sheet.** Applies to S3, S8 and S17.
- Right-hand sheet on desktop, full screen on a phone. Single column below 600px.
- Named sections, inline validation (money inputs accept commas; seats available ≤ total; visa slug unique and well-formed; tiers as a row table).
- Sticky footer with "Cancel" / primary "Save …" showing "Saving…" and blocking double submit; toast on success; error kept in the sheet.
- Keep `barrierDismissible: false`, the "Save with no price?" guard, and the status-follows-seats rule with visible explanatory text.
- Danger actions ("Reset to built-in values" / "Delete this visa") in a separated footer area with case-specific wording.

**Pattern C: Hierarchical master-detail.** Applies to Services & Rates (S10 to S15).
- Three panels on desktop; a drill-down with breadcrumb ("Umrah Visa › Saudi Umrah Visa") on phones.
- Each panel has a labelled "+ Add …" button and its own empty state.
- Real loading and error states from `AsyncSection`.
- Delete confirm names the level and child count.
- Up/down reorder renumbers.

**Pattern D: Content list.** Applies to Reviews, FAQs, Offers, News, Airlines, Booking documents and Automatic replies (S20 to S27, S29 rules, S33 to S35).
- One `ContentList` component: primary "Add <thing>", Live/Hidden badge, reorder, row menu, designed empty state with its own Add button.
- Reviews add a "Waiting for approval" filter and an Approve action.
- Shared `FormDialog` with required markers, inline errors, saving state and "stays open on failure".
- Pickers replace typed values: badge, link target page, stars, applies-to.

**Pattern E: Settings card.** Applies to Pricing, Assistant settings, Homepage headline, Contact & footer (S28, S29 top, S31, S32).
- Skeleton until loaded.
- Fields validated: % 0-100, phone format, URLs.
- Save disabled until loaded and changed; toast "Saved — live now".
- For non-Super-Admins: read-only with "Only the Super Admin can change website settings" shown up front.
- The assistant switch is labelled and confirmed.
- Consider grouping these under a "Website settings" sub-page, separate from the content lists.

**Pattern F: Import wizard.** Applies to S36 and S37; shared with Leads & CRM.
- **Step 1:** explain required versus optional columns; the template must be a file the picker accepts.
- **Step 2:** preview with counts (valid / problems / new / matching existing), the row error list, and the preview table.
- **Step 3:** result: "Imported N of M", and on failure exactly where it stopped.
- Same `onImport` callbacks and the same writes.
- Export and import column sets for each module are defined once, so a downloaded sheet can be re-imported.

## Refuted on verification

- **G13-P46** (emoji attachment markers in review and airline rows): a style opinion, not something staff trip over. The emoji carry meaning (photo, video, logo attached), render through Flutter's fallback emoji font, and `check_glyphs.mjs` exempts codepoints at or above U+1F000 on purpose.
- Earlier refutations recorded by the auditor and confirmed on re-read (in the JSON `refuted` list): import dialogs overflowing a phone (G13-R1, `AlertDialog` clamps them), emoji breaking the glyph guard (G13-R2), package edit losing fields (G13-R3, the editor rebuilds every field `toMap` writes), gateway calls (G13-R4, none in these files).
