# Permissions and data loss flags.
F = []
def add(**k): F.append(dict(sec='perm', **k))

add(title="New staff cannot get in until their email is verified, and nothing tells them",
 src=[0], xwhere=["lib/features/admin/admin_screen.dart:230", "lib/features/admin/admin_staff.dart:40", "server/app.js:740"], xrel=["G01-P1", "FC B1"],
 today="Every staff read and write requires a verified email (`verifiedEmail()` inside `isStaff()`, firestore.rules:26); the rule's comment says 'Staff sign in with Google'. The sign-in page offers only email and password (admin_screen.dart:230) and there is no Google sign-in in lib/. Accounts created in User Management (admin_staff.dart:40) start unverified. The API gateway refuses the same account and tells it to sign in with Google (server/app.js:740-743). The new person sees 'Could not check your access … This is a connection problem, not a permission one' (G01-P1).",
 why="The security rule is deliberate (commit f528cf6). How new staff are meant to become verified is not shown anywhere in the console.",
 risk="Every new hire is locked out on day one with a message that blames the connection; 'Try again' repeats the refusal for ever.",
 question="How should a new staff member confirm their email before first use?",
 opts=["The console sends a confirmation link at sign-up and shows a 'Confirm your email' step", "They use 'Forgot password?' (admin tells them), and the console explains this", "Add Google sign-in (bigger change, outside the UI layer)"])

add(title="Re-creating a staff login that already exists shows a password that does not work",
 src=[268], xrel=["FC B2"],
 today="`createAuthAccount` returns success when the email already has a login, so the staff record is saved and a new temporary password is shown although it was never applied (admin_staff.dart:46).",
 why="Intended so an existing login can be given access again by a staff record. Combined with 'delete user leaves the login', it hands out wrong credentials.",
 risk="An admin re-adds a former employee, sends them the shown password, and they cannot sign in.",
 question="When the email already has a login, should the 'User created' box say 'This person already has a password; send them a reset link' instead of showing a new password?",
 opts=["Yes", "No change"])

add(title="Some sections are given by department, not by permission ticks",
 src=[2, 3, 4, 5, 153], xwhere=["firestore.rules:595"],
 today="The 16 ACCOUNTING sections need department = Accounts and accounts.view (or the owner) (admin_dashboard.dart:111). 'WhatsApp Templates', 'Twilio / WhatsApp Setup', 'Email & AI Setup', 'System Logs' and 'Settings' are for the two owner addresses only (87). 'Services & Rates' goes by department (Visa, Hotels, Ticketing, Transport, owner) and 'Visas' by department (Visa, owner) (91). 'Vendor WA Templates' is open to anyone with procurement.manage while 'WhatsApp Templates' is owner-only (237-238).",
 why="Each gate follows the database rules, per the comments. But a person with the 'System Admin' role holds every permission and still cannot open Settings or Accounting, and Umrah or Tours staff cannot be given 'Services & Rates' however their ticks are set.",
 risk="An admin ticks a permission for a person, the person still cannot see the section, and nobody can tell why.",
 question="Should these department-only sections stay department-only?",
 opts=["Yes; the permission editor should show which sections a tick cannot open", "No: move them to permission ticks (needs database rule changes, outside the UI layer)"])

add(title="Buttons are shown to people whom the database will then refuse",
 src=[230, 36, 251, 177, 77, 125], xwhere=["firestore.rules:834", "firestore.rules:915", "server/app.js:926", "tool/rules/voucherperm.test.mjs:96"], xrel=["G02-P45", "G06-P81", "G11-P8", "FC A14"],
 today="Tax & Charges and Document Branding are in every Accounts user's sidebar but open only for the owner, with a lock that says 'Accounts Admin only' (admin_finance_saas.dart:39, 658-662). 'Accounts Pulse' is offered to the System Admin role, which the ledger rules refuse (admin_dashboard_home.dart:393; firestore.rules:641-647). Leads 'Delete' is offered to Accounts overseers but the rules allow the owner only (admin_leads.dart:599). 'Cancel booking' shows for bookings.cancel alone, while the rule needs bookings.update too (booking_detail.dart:120; firestore.rules:915). 'Pause' / 'Resume' on Central Leads and Booking Data are offered with crm.edit but write a setting only the owner may write (admin_hotel_desk.dart:749-753, 897-901; firestore.rules:834). 'Open voucher' is shown without the two voucher rights, which the server checks (admin_hotel_desk.dart:4341; server/app.js:926-927), and a test pins it visible (tool/rules/voucherperm.test.mjs:96-98).",
 why="Some may be meant to let the database be the single gate; some are leftovers.",
 risk="Staff press a button, get a silent failure or a raw permission error, and conclude the console is broken; in the bookings case a cancellation they believe they made never happened.",
 question="Should the console hide (or grey out with the reason) any action the person's rights will be refused for?",
 opts=["Yes, for all of these", "Yes, except the ones you name in your note", "No change"])

add(title="Many permission ticks change nothing",
 src=[14, 240, 215, 200, 201, 202, 203, 214, 228, 231], xwhere=["lib/data/models/finance_models.dart:483", "firestore.rules:648"], xrel=["G11-P62", "G11-P42", "G11-P46", "FC A16"],
 today="Seven of the 14 finance permissions in Finance Users are checked by no screen and no rule: 'view', 'invoice', 'reports', 'coa', 'costingView', 'edit', 'users' (finance_models.dart:483). The others are enforced only by hiding buttons; the database lets every Accounts member write accounts, parties and booking files (firestore.rules:648-655, 760-762); only 'approve' and 'void' are enforced by the server. A 'Posting User' without 'reports' still sees P&L (admin_finance.dart:3067); 'journal' is not checked on 'New Voucher › Journal' (489); 'export' is checked on two exports but not on ledgers and reports (2060, 3040, 3581); File Costing ignores 'costing' (2345); the voucher form creates parties without 'parties' (1070). The 'Account enabled' switch is saved but never read (admin_finance_saas.dart:1453). 'Finance Manager' and 'Accounts Admin' grant the same rights (1373). In User Management, 'notifications.view' is in every default but the bell ignores it (permissions.dart:353).",
 why="Some may be meant ('statements are routine', 'never block posting'); together they mean the permission screen promises controls that do not exist.",
 risk="The owner sets an accountant to 'View Only' and believes they cannot post or see costs; they can. A 'DISABLED' finance user keeps working.",
 question="For the permission screens, which do you want?",
 opts=["Show only the ticks that really work, and list the rest as 'not enforced yet'", "Make every tick work (screen checks now; server checks are a separate backend job)", "Leave as is"])

add(title="Accounts staff with no Finance Users record get full finance rights",
 src=[227], xwhere=["lib/features/admin/admin_providers.dart:104"], xrel=["FC A16"],
 today="The Finance Users help text says Accounts staff without a record get full finance access; `finPermsProvider` returns full admin when there is no record or while the list loads (admin_providers.dart:104-123; admin_finance_saas.dart:1306).",
 why="Documented as the deliberate 'first hire' bridge in firestore.rules. It is a security-relevant default.",
 risk="An owner who never visits Finance Users has no separation of duties: every accountant can approve, void and change the chart of accounts.",
 question="Should a new Accounts member start with limited finance rights until the owner sets them?",
 opts=["Yes: start as 'Posting User' (or another preset the owner names)", "No: keep full rights by default"])

add(title="Who sees company-wide sales and money figures",
 src=[17, 38, 39, 217, 218], xrel=["G11-P11"],
 today="Accounts staff see every department's leads on their home screen (admin_dashboard_home.dart:49). 'Staff performance' (each colleague's leads, wins and win-rate bar) is shown to every staff login, narrowed to their department (410); its comment calls it 'the Main Admin's view' (400-401). CRM Insights is never narrowed: anyone with crm.insights sees every department's 'Won (PKR)' and 'Pipeline (PKR)' (admin_crm_insights.dart:46). On Invoices & Receipts the 'Outstanding' and 'Collected' tiles sum all loaded documents while the table shows only the user's department (admin_invoices.dart:147); the department filter runs on the device after every department's invoices are loaded (117).",
 why="Some may be intended (Accounts chase payments everywhere; agents see company progress). Whether ordinary staff should see colleagues' win rates and company totals is a management decision.",
 risk="A Umrah agent sees company-wide outstanding money and colleagues' sales; the tiles disagree with the list beneath them.",
 question="Should ordinary staff see only their own department's money figures and not colleagues' performance?",
 opts=["Yes: own department only, performance for managers and owner", "Department totals yes, colleagues' performance no", "No change"])

add(title="Who sees other agents' quotations",
 src=[1, 57, 58], xwhere=["lib/features/admin/quotation/quotation_adapter.dart:924"],
 today="'Quotations' is shown to every signed-in staff member, after 'Dashboard' (owner order of 2026-10-30, admin_dashboard.dart:479). On the Quotations tab staff see their own, by comparing the row's 'prepared by' text with their display name after the whole list is downloaded (admin_quotation_list.dart:176; quotation_adapter.dart:924-927). The BOOKINGS tab and the voucher picker list every booking and confirmed quotation to everyone (admin_quotation_bookings.dart:225, 486-494), and 'Open quotation' opens anyone's quotation with prices (251-266).",
 why="Operations may need all bookings. The 'own quotations' rule is enforced on screen only, by name.",
 risk="An agent who cannot see a colleague's quotation on one tab opens it, with prices, from the next tab; a renamed agent, or two agents with the same name, see the wrong list.",
 question="Should staff be able to open other agents' quotations from the bookings tab?",
 opts=["Yes: operations need it (as today)", "View the booking only; opening the priced quotation needs a manager", "No"])

add(title="Supplier cost is hidden by department in one place and by permission in another",
 src=[171, 259],
 today="In the Booking CRM, cost and margin show only to Accounts, the owner / System Admin and anyone given accounts.costing (booking_providers.dart:206), pinned by tests. In Group Tickets, cost price shows to the owner or Accounts by department only, not by a permission (admin_group_tickets.dart:54), while the import template offers a 'Cost price' column to everyone (406).",
 why="Both are deliberate secrecy rules; they use different tests.",
 risk="A sales manager given accounts.costing sees cost in bookings but not in group tickets; an agent can type a cost through the import.",
 question="Should both screens use the same rule (Accounts, owner, or the costing permission)?",
 opts=["Yes", "No change"])

add(title="A System Admin reads every department's notifications",
 src=[7], xwhere=["firestore.rules:563"],
 today="The owner and anyone with the System Admin role see every department's notifications; other staff see their own, their department's, or unaddressed ones (notifications.dart:76; matches firestore.rules:563-571).",
 why="Matches the server rule.",
 risk="A System Admin in Sales reads Accounts alerts that may contain customer payments.",
 question="Is that intended?",
 opts=["Yes", "No: System Admin sees only their department"])

add(title="The daily work report shows entries with no department to every department",
 src=[18],
 today="'Daily work report' for a department user shows that department's entries plus every entry with a blank department (admin_dashboard_home.dart:571). The comment above says a visa operator must not read other departments' day.",
 why="Blank-department entries may be meant as company-wide.",
 risk="Entries that carry customer names but no department are visible to every department.",
 question="Should entries with no department be shown to everyone?",
 opts=["Yes (company-wide)", "No: only to the owner"])

add(title="The two owner accounts are written into the code",
 src=[9], xwhere=["firestore.rules:32"],
 today="The two owner addresses get a made-up staff record named 'CEO' or 'Super Admin' without reading the database (admin_providers.dart:55), so the forced password change, the enabled switch and personal details never apply to them. The same two addresses are written into firestore.rules:32-35.",
 why="Deliberate pairing with the rules.",
 risk="The owner's phone number is unknown to the console (see the notifications flag), and the owner accounts cannot be suspended from the console.",
 question="Keep the owner accounts fixed in code?",
 opts=["Yes", "No (needs rules and server change)"])

add(title="Staff password rule: 8 characters, may equal the temporary password",
 src=[10],
 today="The forced new password only has to be 8 characters and match its confirmation; it may equal the temporary password (admin_screen.dart:647).",
 why="Password policy is a business decision.",
 risk="Staff keep the temporary password the admin chose; anyone who saw it can sign in to a system holding passports and payments.",
 question="Should the new password be required to differ from the temporary one?",
 opts=["Yes", "Yes, and require a number or symbol", "No change"])

add(title="A new package goes live on the website without the 'publish' right",
 src=[261], xwhere=["firestore.rules:136"],
 today="A new package is saved switched on (`enabled: true`, admin_packages.dart:756), and the create rule does not check packages.publish (firestore.rules:136). For existing packages, showing or hiding needs packages.publish.",
 why="Publishing is a separate permission for existing packages, so this looks like a gap.",
 risk="A junior with 'create' but not 'publish' puts an unchecked package with a wrong price on the live site.",
 question="Should a new package start hidden unless its creator has 'publish'?",
 opts=["Yes", "No change"])

add(title="The supplier sheet token is sent from the browser in a test link",
 src=[113],
 today="The row icon 'Test connection' reads the shared sheet token from settings/integrations in the browser and sends it as part of the address to the supplier's Apps Script (admin_hotel_desk.dart:5861). Elsewhere the file treats sheet addresses and tokens as credentials (5831-5834).",
 why="May be an accepted trade-off for a quick test. The vendor form's own notes say verification moved to the server (6469-6475).",
 risk="The token appears in browser history and network logs; anyone who gets it can write to supplier sheets.",
 question="Should 'Test connection' go through the server like the vendor form's test?",
 opts=["Yes", "No"])

add(title="Any editor can mark a supplier's WhatsApp as verified without a code",
 src=[115],
 today="'Mark verified' sets the vendor's WhatsApp as verified with no code sent; 'Clear' removes it (admin_hotel_desk.dart:7497). The comment says this is deliberate for suppliers staff talk to daily, and that verification is not a gate on sending (7452-7455).",
 why="Stated as intended.",
 risk="Small, since sending is not gated on it; the 'verified' badge may be trusted more than it deserves.",
 question="Keep 'Mark verified' as a manual tick?",
 opts=["Yes", "No: remove the badge"])

add(title="Staff screen rules that look odd but are intended",
 src=[269, 270, 271, 282], xwhere=["test/permission_prereq_test.dart:1", "test/permissions_test.dart:202", "tool/rules/apigates.test.mjs:84"],
 today="Department admins see only their own department's users (admin_staff.dart:88). 'Create test users (dev)' uses a shared password and exists only in debug builds (450, 153). Saving a user adds prerequisite rights and sets `permsConfigured: true` even for an empty set (887), pinned by test/permission_prereq_test.dart and test/permissions_test.dart:202. On Google Sheets, people with only 'sync' rights may pause an importer (admin_sheets.dart:44, 379-381), pinned by tool/rules/apigates.test.mjs:84-93.",
 why="All four are stated as deliberate in code and pinned by tests.",
 risk="Low. Listed so the redesign keeps them.",
 question="Keep all four as they are?",
 opts=["Yes", "No: discuss"])

add(title="The quotation autosave is tied to the staff member's display name on one computer",
 src=[51], xwhere=["test/quotation_phase2_test.dart:172"],
 today="The autosave slot is keyed by the staff member's display name in lower case, one slot per name, in this browser only; an edit of a saved quotation is never autosaved (quotation_draft_store.dart:68, 11-14).",
 why="Single slot and new-quotations-only are documented design choices.",
 risk="Two agents with the same display name on a shared office computer overwrite each other's draft; an agent renamed by the admin loses theirs; edits to a saved quotation are lost if the tab closes.",
 question="Should the autosave be tied to the staff login (email) instead of the display name, and also cover edits of saved quotations?",
 opts=["Login only", "Login, and cover edits too", "No change"])

add(key="unsaved", title="Several fields typed in the quotation builder are never saved",
 src=[53], xwhere=["lib/features/admin/quotation/document/document_wiring.dart:165", "functions/quotation-native.js:795"],
 today="The save body (`QuotationDraft.toJson()`, quotation_adapter.dart:235) carries no remarks, document title, agent or agency, agent code, validity or language. The builder collects all of them and requires the agent pair before a B2B quotation can be saved (document_wiring.dart:165-172). Only the PDF built on this computer sees the title and (Simple theme) the remarks; the agent pair is printed by no PDF. The server, finding no agent, records the customer's name as the agent (functions/quotation-native.js:795). The autosave keeps them in the browser only (quotation_draft_store.dart:85).",
 why="The save body is a backend contract and must not change in the redesign. They may be meant as PDF-only fields.",
 risk="An agent types the B2B agent details and remarks, saves, and reopens the next day to find them empty; the stored PDF and the server's record name the customer as the agent.",
 question="For remarks, document title and B2B agent details:",
 opts=["Mark them on screen as 'PDF only, not saved' (no contract change)", "Store them with the quotation (backend contract change, separate approval)"])

add(title="Two staff editing one booking overwrite each other",
 src=[169, 168],
 today="Every booking edit writes the whole booking (all tasks and services) from the copy in that browser, with merge (booking_repo.dart:134). Saving the service dialog builds a new service from the form; supplierId and the time-zone label are not carried over, and any stored field the form does not show is dropped (booking_detail.dart:1150).",
 why="Possibly accepted for a small desk. supplierId is unused and the time zone is always PKT today, so nothing is lost yet.",
 risk="Two staff tick different tasks on one booking; the last save wins and the other person's work disappears without a message.",
 question="Is it acceptable that the last person to save a booking wins?",
 opts=["No: warn 'changed by <name> since you opened it' (developer to design)", "Yes, accepted"])

add(title="Deleting a request or a category leaves records behind",
 src=[89, 264],
 today="Deleting a procurement request removes the request, its documents, public status, delivery record and quotes, but not its private costing record (written at admin_hotel_desk.dart:5212) or its vendor messages (3796). Deleting a category or service in Services & Rates deletes only that record; its services or rates keep pointing at it (admin_services_cms.dart:598).",
 why="The costing record may be kept on purpose as a finance record. Nothing in the screens can re-attach orphaned services.",
 risk="Orphaned supplier costs and margins stay in the database with no request; orphaned rates may still appear on any public page that does not check their parent.",
 question="When a request or category is deleted, should its dependent records go too?",
 opts=["Yes, delete them (after a confirmation that lists them)", "Keep the costing record only; delete the rest", "No change"])

add(title="A deleted supplier can come back from the old supplier list",
 src=[112], xwhere=["lib/features/admin/admin_providers.dart:590"],
 today="Deleting a vendor removes only the `vendors` record (admin_hotel_desk.dart:5954). If the same supplier is still in the old `hotelVendors` list, the VENDORS tab banner counts it as 'still in the old list' and 'Move them across' recreates it (5621-5624; admin_providers.dart:590-599).",
 why="Probably an oversight from the migration.",
 risk="A supplier removed for poor service is brought back by the next 'Move them across' and starts receiving requests.",
 question="Should deleting a supplier also remove it from the old list?",
 opts=["Yes", "No"])

add(title="'Reset to defaults' on a visa deletes it entirely when there is no built-in version",
 src=[263],
 today="'Reset to defaults' deletes the visas/{slug} record (admin_visas.dart:242). For a visa that has no built-in entry, this removes the visa completely.",
 why="Override-by-slug is a deliberate design (cms_providers.dart:103). The same button means 'restore' or 'delete' depending on the visa.",
 risk="An editor resets a visa added by staff and it disappears from the website.",
 question="For a visa with no built-in version, should the button say 'Delete visa' instead?",
 opts=["Yes", "No"])

add(title="'Sync website content' re-creates sample group tickets",
 src=[35, 266], xwhere=["firestore.rules:209"],
 today="'Sync website content' / 'Import website content' seeds sample group tickets (40 seats, status 'available', placeholder note) whenever the group ticket list is empty (seed_frontend_data.dart:120).",
 why="The seed is idempotent and meant for first setup.",
 risk="After a season's tickets are all deleted, one click from an unrelated screen creates sample fares in a list anyone can read (firestore.rules:209), which may show as bookable.",
 question="Should the seed skip group tickets after first setup?",
 opts=["Yes", "No"])

add(title="The Saudi campaign seed publishes at once and wipes counters, routing and dates",
 src=[241, 242, 258], xwhere=["tool/rules/campaignlead.test.mjs:1"],
 today="The Saudi seed writes status 'published' straight away (both draft and published = saudiPromoSeed), sets views, WhatsApp clicks and leads to 0 and writes an unconfigured routing record, all with merge (admin_marketing.dart:570); it also writes start and end dates as empty (583; marketing_page.dart:200-201). Publishing 'saudi-promo-tickets' with an empty draft publishes the built-in seed (405).",
 why="Meant for first-run only. The comment says merge never overwrites configured routing, but the written fields do overwrite.",
 risk="Pressing the seed again on a live campaign resets its counters and supplier routing and clears its visibility window, with one unconfirmed click.",
 question="Should the seed refuse to run when the campaign already exists?",
 opts=["Yes", "Ask first and say what will be reset", "No change"])

add(title="Resetting the notification matrix and then changing one event keeps the old settings",
 src=[150], xrel=["G07-P93"],
 today="'Reset all to defaults' empties the local list of overrides; Save then writes the remaining overrides with merge (admin_notify_matrix.dart:160; admin_providers.dart:1888). An empty list replaces the stored one; a non-empty list only adds or changes the events it names.",
 why="The stored shape must not change; the effect looks unintended.",
 risk="The owner resets everything, turns one event back on, saves, and every old override is still in force.",
 question="May the redesign make 'Reset all' clear every stored override (same stored shape)?",
 opts=["Yes", "No"])

add(title="Supplier messaging credentials: rotating, cancelling and blank boxes",
 src=[126, 127, 128], xrel=["G07-P19"],
 today="'Generate new token' changes the token at once on the server (vendor_pipeline_dialogs.dart:568); suppliers are marked as needing the new token only on a later 'Save' (751-764), in one batch read of every supplier, outside the error handling (756). A blank 'Sheet token' or Gateway URL never overwrites the stored value, but the master sheet address is written as typed, blank included (785); after a failed load the guard protects nothing (779-782).",
 why="Atomic rotation is intended. The flagging step and the unguarded master sheet look misplaced.",
 risk="An owner rotates the token, presses Cancel, and every supplier sheet stops working with nobody told; a blank form wipes the master sheet address.",
 question="May the redesign mark suppliers at the moment of rotation and guard the master sheet address like the token (no server change)?",
 opts=["Yes", "No"])

add(title="Invoice and journal authors are not kept",
 src=[220], xwhere=["lib/features/admin/admin_journal.dart:107"],
 today="Editing an invoice overwrites `createdBy` with the editor's email (admin_invoices.dart:1198). Compound journal lines are written without `createdBy` (admin_journal.dart:107).",
 why="'Last edited by' may be intended for invoices.",
 risk="Nobody can tell who raised an invoice once it has been edited, or who posted a journal.",
 question="Should the original author be kept, with 'last edited by' recorded separately?",
 opts=["Yes", "No"])

add(title="Totals count only the newest 250, 300 or 400 records",
 src=[26, 37, 250, 172, 191, 199], xwhere=["lib/features/admin/admin_leads.dart:297", "lib/features/admin/admin_hotel_desk.dart:2460"],
 today="Leads load the newest 250 inquiries and 250 bookings for everyone; Leads & CRM widens this by 250 by itself up to 1,000 for a department user (admin_providers.dart:205; admin_leads.dart:297-303). The Dashboard uses the same window with no reach-back (admin_dashboard_home.dart:53). The Booking CRM holds the 300 most recently updated bookings (booking_providers.dart:31); reports use those 300 and the newest 250 invoices (booking_reports_panel.dart:68-70). The 'Load older' button compares the department count with 300, so department users rarely see it (admin_booking_crm.dart:437-438).",
 why="A performance and database-cost trade-off, stated in code. It makes totals partial without saying so.",
 risk="'Total leads' and 'Converted' are wrong on a busy month; a booking made months ago and not touched since is missing from the list on the day the customer travels; a booking whose invoice is outside the window shows 0 received.",
 question="Should every total that counts a partial window say so on screen ('of the newest 300')?",
 opts=["Yes, and add a 'Load all' for reports", "Yes, wording only", "No change"])

add(title="Quotations with missing data are hidden from the list",
 src=[65],
 today="Bookings without both a take-off and a return date are skipped; quotations with an unknown type, client type or status, or no date, are skipped too (quotation_adapter.dart:1367, 1269-1300). The skipped counts are kept but never shown.",
 why="The stated rule is 'skipped, never invented'.",
 risk="A quotation saved in Sheets with a typo in its status never appears in the console; the agent thinks it was lost.",
 question="Should the list show 'N records could not be shown' with a way to see them?",
 opts=["Yes", "No"])
