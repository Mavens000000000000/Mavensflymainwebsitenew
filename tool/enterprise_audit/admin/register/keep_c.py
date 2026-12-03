# Keep list part C: accounts, leads and marketing, catalogue, staff and settings, shell.
K = []
def add(flow, behaviour, src, why, pats=(), named=None, xwhere=()):
    K.append(dict(flow=flow, behaviour=behaviour, src=list(src), why=why, pats=list(pats), named=named, xwhere=list(xwhere)))

A = 'Accounts'
add(A, "Finance Dashboard KPI strip (eight tiles) and the home screen's Accounts Pulse rule: 'Sales today' / 'Received today' count only live (approved, not voided) vouchers dated today.",
    [318, 28], "Money rule pinned by test ('Sales today counts what the rest of the screen counts').",
    ["Sales today counts what the rest of the screen counts"])
add(A, "File Costing totals readout 'Sell · Cost · Margin' for the current filter.",
    [319], "Accounts' quick check of file profit.",
    [])
add(A, "Accounts numbering: vouchers docNumber('MF-VCH'), booking files docNumber('MF-FILE') with the existing number kept on edit, stable import numbers MF-FILE / MF-VCH-BK plus '-TAX' that make re-import safe, and the invoice number made once per editor with a double-submit guard (one invoice per Save however many taps).",
    [307, 308, 309, 335], "Numbering formats are a hard constraint; stable import numbers stop double posting on re-import.",
    ["MF-VCH", "stableImportRef", "MF-FILE", "MF-INV"])
add(A, "Tax split on booking import: sale posted net of tax plus a tax journal to Taxes Payable; both dated on the booking's date, not the import date.",
    [310, 327], "Money rule; keeps the sale in the right month's P&L.",
    ["-TAX", "Taxes Payable"])
add(A, "Debit/credit mapping per voucher type (sale, receipt, bill, payment, expense, transfer, journal).",
    [311], "The core accounting rule.",
    ["VoucherType.receipt", "kAccountsReceivableId"])
add(A, "Currency rule: the PKR figure is filled from amount x rate and must pass fxAgreesPkr, the same check as the database rule; the voucher dialog shows the conversion live as you type.",
    [312], "Money rule; the database refuses a voucher that does not agree.",
    ["fxAgreesPkr"])
add(A, "Void keeps the voucher for the audit trail and asks first ('Void this voucher?').",
    [314], "Vouchers are never deleted.",
    ["Void this voucher?"])
add(A, "Approval flow: entries by users without 'approve' post as PENDING and approvers see 'Approve entry'; a compound journal posts all lines in one batch and only when balanced.",
    [315, 346], "The only separation of duties the console has (see BF flag on self-approval).",
    ["Approve entry", "PENDING"])
add(A, "Voucher attachments stored in finTxns/{id}/blob/main and fetched only when viewed.",
    [320], "Keeps the ledger fast.",
    ["blob"])
add(A, "Party handling: search-as-you-type by name or phone; create a new customer or vendor from inside the voucher form and have it selected; typing past a selection clears it; Posting Center sale tiles limit the picker to customers; the voucher date allows two years ahead; decimals rounded; the 'is not a number' message.",
    [321, 326, 340], "Pinned by the party-matching source guards.",
    ["partymatch", "nameKey", "is not a number"])
add(A, "CSV party import skips existing parties by phone then name and never re-applies an opening balance.",
    [322], "Prevents doubled opening balances.",
    ["openingPkr"])
add(A, "Statement and report PDFs (Statement of Account, report PDFs, party statement 'PDF in new tab' / 'Download statement' with scope label, opening, lines and aging) built by the shared branded writer; aging computed as of the period's last moment so lines and buckets agree.",
    [323, 343, 344], "Document designs are a hard constraint.",
    ["downloadPartyStatementPdf", "openPartyStatementPdfInTab", "aging"])
add(A, "Delete booking file asks first with an honest explanation; account edit keeps fields the dialog does not show (parent, currency, notes).",
    [324, 325], "No silent loss of account data.",
    [])
add(A, "Invoices & Receipts KPI strip: 'Outstanding', 'Collected (receipts)', 'Invoices'.",
    [328], "Same pattern as the quotation KPI strip (see BF flag on company-wide totals).",
    ["Collected (receipts)"])
add(A, "Invoice table: per-row Open (row click) and quick-view peek; per-row 'Delete' with the ledger-consequence confirmation ('receivables and revenue go back', 'its receipt is a separate', 'needs the Super Admin account', 'you are signed in as …'); invoiceColumns() with numeric sorts, Outstanding from the balance, receipts labelled RECEIPT; 'Load older (showing newest N)'.",
    [329, 330, 331, 337, 338], "Pinned by the invoice table test and source guards.",
    ["receivables and revenue go back", "invoiceColumns", "Load older"])
add(A, "Invoice document actions: Print / download PDF (design and theme unchanged), Excel export, Edit, 'Mark paid › receipt' (prints the receipt PDF after posting), 'Cancel invoice' (void plus refund) offered only to holders of the finance 'void' right; 'Mark paid' hidden for receipts, paid, cancelled or nothing-outstanding invoices.",
    [332, 333, 334, 348], "The accountant's daily invoice actions (see BF flags on part payments and cancellations).",
    ["Mark paid › receipt", "printInvoicePdf", "Cancel invoice"])
add(A, "New invoices are B2C with no chooser; historical B2B documents still render ('B2B — Travel Agent').",
    [336], "The business is B2C; old documents must still open.",
    ["B2B — Travel Agent"])
add(A, "Invoice save result says plainly whether it was 'saved and posted to the ledger' or 'SAVED, but NOT posted to the ledger'.",
    [339], "The only signal that an invoice is not in the books (see BF flag on unposted invoices).",
    ["NOT posted to the ledger", "saved and posted to the ledger"])
add(A, "Tax posting repair: a dry run ('Check what would change') before a confirmed re-post, naming skipped invoices.",
    [341], "The model pattern for any bulk money change.",
    ["Check what would change"])
add(A, "Document Branding fields feed every PDF (invoice, receipt, statement, quotation, server-sent quotation); PDF layouts and the Premium / Simple themes must not change.",
    [342], "Hard constraint.",
    ["Document Branding", "documentTheme"])
add(A, "Visa CSV import skips rows whose reference is already in the ledger and derives a stable reference per row.",
    [345], "No double posting on re-import.",
    ["ledgerRefExists"])
add(A, "Reconciliation ticks are saved on each voucher, so an accountant can stop and resume.",
    [347], "Month-end work survives interruptions.",
    ["reconciled"])

LM = 'Leads and marketing'
add(LM, "Leads KPI strip: Today's leads, New / untouched, Follow-ups due, Converted, Lost, Payment pending.",
    [349], "Same pattern as the quotation KPI strip.",
    ["New / untouched"])
add(LM, "Per-row Open (full lead) and quick-view peek in the leads table; Excel and PDF export with 19 columns including Reference and Value (PDF through the house document theme).",
    [350, 351], "Daily actions; PDF design unchanged.",
    [])
add(LM, "Convert to booking refuses a second booking for the same lead (bookingForLead) and opens the full form prefilled.",
    [352], "A lead converts once.",
    ["bookingForLead"])
add(LM, "Attribution panel 'WHERE THIS LEAD CAME FROM' with the source shown in words (sourceLabel).",
    [353], "Marketing spend decisions depend on it.",
    ["sourceLabel", "WHERE THIS LEAD CAME FROM"])
add(LM, "Bulk delete confirmation that counts inquiries and bookings and warns about passport/CNIC documents; source guards on 'Load older leads', the 250 ms search pause, 'Delete', 'passport / CNIC', 'needs the Super Admin account', 'you are signed in as …'.",
    [354, 368], "Leads carry identity documents.",
    ["passport / CNIC", "Load older leads", "needs the Super Admin account"])
add(LM, "The notes box clears only after the note is saved; the New Lead dialog stays open on a failed save; bulk 'Set status' skips booking leads the account cannot change and reports the count.",
    [355, 356], "No lost notes or silent partial updates.",
    [])
add(LM, "Campaign draft and publish are separate, and Publish asks first naming the campaign and dates; Save is acknowledged by the server (bounded write, read-back, dialog stays open on failure); page and routing are written in one batch at Save and Duplicate; Save merges over the draft and carries the countdown title; the editor cannot be closed by clicking outside; new campaigns default to No-index; fare mismatch hint warns but never blocks; Duplicate asks for the new address and refuses an existing one; form question keys cannot be renamed; the routing banner says whether supplier routing is configured.",
    [357, 358, 359, 360, 361, 362, 363, 364, 365, 366], "A campaign page is a live advert; these stop accidental publishing and broken lead routing.",
    ["campaignDocuments", "countdownTitle", "Vendor routing is not configured", "noindex"])
add(LM, "Campaign index and seed guards: Save adds the slug to doc('_index'); the list ignores '_index'; the Saudi seed writes its routing record with merge.",
    [369, 370], "Pinned by source guards (see BF flag on the Saudi seed).",
    ["_index", "campaignRouting/saudi-promo-tickets"])
add(LM, "Lead performance and CRM Insights arithmetic: pipeline, won and lost PKR, ranking by money, campaign and source as separate tables; the screen table and both exports built from the same headers and rows; Excel and branded PDF export.",
    [367, 33, 34, 35], "Pinned by the marketing performance test; PDF design unchanged.",
    ["rankedByValue", "groupLeads", "LeadPerf"])
add(LM, "Dashboard lead figures and the activity feed are narrowed to the user's own department unless owner or Accounts.",
    [45], "A privacy rule, not a layout choice.",
    [])
add(LM, "Follow-up reminders are sent once per console session when the lead list first loads.",
    [13], "Today's only reminder mechanism (see BF flag).",
    ["followupNotified"])

C = 'Catalogue'
add(C, "Per-row 'Download PDF' of the package brochure and 'Fare sheet PDF' of a group ticket (designs unchanged).",
    [371, 372], "Sales send these to customers; PDF designs are a hard constraint.",
    ["Fare sheet PDF"])
add(C, "Group Tickets KPI strip (Active groups, Seats available, Filling fast, Sold out) counts all tickets, while the list count follows the filters.",
    [373, 385], "Same pattern as the quotation KPI strip.",
    ["Filling fast"])
add(C, "Group ticket cost price hidden from non-cost users in the list, editor, Excel and PDF export (export columns mirror each other).",
    [374], "Supplier cost is secret.",
    ["Cost price"])
add(C, "Group status follows seats: 0 seats = Sold Out; Closed stays manual.",
    [375], "Stated rule (see BF flag).",
    ["soldOut"])
add(C, "Packages: 'Save with no price?' guard before a package goes public at PKR 0 and the 'not a number' price check; the editor cannot be closed by clicking outside; package type is free text with suggestions.",
    [376, 377, 383], "Stops a free package appearing on the website.",
    ["Save with no price?", "kPackageTypes"])
add(C, "Confirmation before deleting packages, group tickets, services and rates, content items, and before resetting a visa; content and service dialogs stay open with the reason when a save is refused.",
    [378, 379], "Website content is live.",
    [])
add(C, "Import flow: sample template, required-column check, per-row error list with row numbers, preview before writing, only valid rows imported.",
    [380], "The model import pattern.",
    ["import_preview", "ImportPreview"])
add(C, "Visa address (slug) cannot change after creation; visas override built-ins by slug.",
    [381], "Website addresses and links depend on it.",
    [])
add(C, "Row action gates follow the database rule keys: packages.publish for Show / Hide, packages.delete and groupTickets.delete for Delete.",
    [382], "Buttons match what the database allows.",
    ["packages.publish"])
add(C, "Import website content is idempotent: each collection is seeded only while it is empty, so real data is never overwritten.",
    [384], "Keep this if the button is rescoped (see BF flag on sample group tickets).",
    ["seedFrontendData", "seed_frontend_data"])

S = 'Staff and settings'
add(S, "Permission prerequisites ticked automatically and enforced again at save (withPermPrerequisites); permsConfigured: true written on every save so an emptied account is not treated as unrestricted; department admins locked to their department and to permissions they hold; 'Apply department defaults' skips deliberately emptied accounts.",
    [386, 387, 388, 390], "Pinned by the permission tests; security rules.",
    ["withPermPrerequisites", "permsConfigured"])
add(S, "Staff mobile number normalised to +92 form and the WhatsApp-verified flag forced off without a valid number; password-reset success claimed only on success, with a specific 'has no login yet' message; Delete user asks first.",
    [389, 391, 392], "Honest staff administration.",
    ["has no login yet"])
add(S, "Owner's 'Notification events' matrix: untouched events follow the built-in default (only changes stored); In-app is always ticked; Settings opens it with showNotifyMatrix(context) ('Event & channel matrix').",
    [26, 393, 242], "Pinned by the notification tests.",
    ["showNotifyMatrix(context)", "notifyChannelLive("])
add(S, "My notifications: a person can only switch a channel off for themselves; ticks the owner disabled are greyed, not ignored; in-app can never be switched off; staff are offered WhatsApp and Push; the unverified-number warning says 'not verified'; the dashboard calls showMyNotifications(context).",
    [16, 23, 237, 238, 239, 240, 241], "Pinned by the notification tests (see BF flag on the Email channel).",
    ["for (final ch in ['whatsapp', 'push'])", "ch == 'inApp' || !enabled", "not verified", "showMyNotifications(context)"])
add(S, "Settings: the muted-events banner and 'MUTED' / 'on' chip labels; Marketing & Tracking save reported only after reading the values back from the server.",
    [394, 395], "The read-back is one of the two model save confirmations in the console.",
    ["MUTED"])
add(S, "Email & AI: credentials go to write-only vault records and the password and key boxes are cleared after save; 'Send test email' shows its result inline.",
    [396, 397], "Credentials never sit in readable settings.",
    ["Send test email", "secrets/smtp"])
add(S, "Google Sheets lead import: 'Sync now' asks the server first and uses the browser importer only as a fallback; row 'Test connection' dry run; health pills 'connected' / 'never synced' / 'sync error'; sync allowed for sheets.sync, sheets.manage or crm.edit and managing for sheets.manage; Edit keeps server-owned status fields; Remove asks first and says imported leads stay.",
    [398, 399, 400, 401, 402, 403], "Pinned by the lead-sync and permission source guards.",
    ["_canSync", "never synced", "leadsync"])
add(S, "Staff WhatsApp templates: 'Reset all to defaults' asks first; live WhatsApp-style preview beside each editor; the default messages keep their emoji and symbols (shown with a fallback font; do not strip the wording to satisfy the glyph check, which skips this message file at tool/build/check_glyphs.mjs:166).",
    [231, 232, 246], "These are the messages staff and the owner receive.",
    [])
add(S, "Twilio / WhatsApp setup: credential boxes never pre-filled; changing the sending number shows old and new and asks first; a blank sender keeps the stored one; saving credentials never switches WhatsApp on; the test verdict is printed inside the card.",
    [233, 234, 235, 236], "Credential safety and honest tests.",
    ["whatsappEnabled"])
add(S, "System Logs: read-only, newest first (limit 120); loading, denied and empty shown differently; rows kept while refreshing; 'Failures only' filter on all four tabs; phone numbers masked.",
    [37, 38, 39, 48], "The owner's audit view.",
    ["_maskPhone", "Failures only"])

H = 'Shell'
add(H, "Sidebar: order, labels and gates of the 36 sections (plus 'Quotations' after 'Dashboard'); the rail receives only the already-filtered list; the owner-documents guard reads section names from this table; 'AdminBookingCrmSection' with _perm('bookings.view'); no 'Agents' ledger entry (historical agent vouchers explained in a comment).",
    [0, 1, 21, 24], "The build fails if an owner document names a missing section; several tests read this file.",
    ["AdminBookingCrmSection", "check_owner_docs", "HISTORICAL agent vouchers keep"])
add(H, "Sidebar source pins: 'if (inGroup.isEmpty) continue;', the item label as tooltip, the department label, 'Pre-filtered, permission-visible destinations in nav order.', 'active: i == selected,', '_CollapseToggle', 'onToggleCollapse'.",
    [4], "Pinned by the console states test.",
    ["if (inGroup.isEmpty) continue;", "_CollapseToggle", "Pre-filtered, permission-visible destinations in nav order."])
add(H, "Menu icon at 960 px wide opens the drawer.",
    [3], "Pinned by the menu drawer test.",
    ["Icons.menu"])
add(H, "Sign-in: never reveals whether an email exists (one message for wrong password and unknown account; 'If an account exists…' reset wording); password managers can fill it; Enter submits; the button truly disables with a spinner; no public registration link.",
    [7, 8, 9], "Security and convenience.",
    ["If an account exists"])
add(H, "Forced password change before the console opens while mustChangePassword is true; the flag is cleared on success.",
    [10], "New staff must replace the temporary password.",
    ["mustChangePassword"])
add(H, "'Connecting' screen retries with a widening gap; three access states: still checking (spinner), could not check (retry), confirmed no access (sign out); 'no answer yet' is never shown as 'no access'.",
    [11, 12], "A slow network must not lock staff out.",
    ["staff_gate"])
add(H, "Dark mode: top-bar toggle, saved in the browser ('mf.console.dark'), loaded before first paint, navy rail in both modes, reset when the console is left.",
    [14], "Staff preference; the reset protects the old storefront.",
    ["mf.console.dark"])
add(H, "Notification bell with unread count; Notifications dialog with 'Unread' and group filters, 'Mark all read', the loud pill only on unread urgent / high alerts, booking alerts opening the booking; source pins in the notification test.",
    [15, 22], "Pinned by the notification tests.",
    ["Nothing matches that filter.", "if (loud && unread)", "tap to open"])
add(H, "Connection banner: a write probe every 120 seconds, three strikes before the alarm, clears on the first success, 'Reload now'.",
    [17, 36], "Stops false alarms (see BF flag).",
    ["_canary", "Reload now"])
add(H, "The console code loads only when /admin is opened, in its own theme and error boundary; part of how the bundle budget (1,050,000 bytes brotli) is met.",
    [18], "Hard constraint: bundle size.",
    ["check_bundle_size", "deferred"])
add(H, "Build guards that apply to any change in the console: check_glyphs (single chevron U+203A, never U+2192), check_toolbars (a Row with a Flexible; action bars as Wrap), check_contrast, check_motion, check_density ('// density: generous' on wide padding), check_dialog_actions (no Spacer or Expanded directly in a dialog's actions), check_sharing, check_package_consistency.",
    [19, 49, 88, 199, 200, 243, 244, 245], "The request requires these to stay green.",
    ["check_glyphs", "check_toolbars", "check_contrast", "check_motion", "check_package_consistency", "check_density", "check_dialog_actions", "check_sharing"])
add(H, "Rail contrast contract: navigation text, icon and group colours measured against the rail gradient's lightest stop and kept AA.",
    [20], "Readability; check_contrast.",
    ["check_contrast"])
add(H, "The server serves the console only at the exact path /admin and redirects the admin host's root there; any per-section address must stay on /admin (query or fragment) or needs a server change.",
    [25], "Outside the UI layer; gated by check_spa_fallback.",
    ["check_spa_fallback"])
add(H, "Golden test constructors: AdminSidebar and AdminTopBar with their current parameters and kAdminNavItems; DashboardSectionHeader, DashboardKpiCard and DashboardPanel in 'redesign: dashboard components'.",
    [5, 30], "A restyle must keep these compiling or update them on purpose.",
    ["kAdminNavItems", "redesign: dashboard components", "DashboardKpiCard"])
add(H, "dialogWidth keeps every dialog inside the viewport.",
    [6, 317], "Pinned by the console states test.",
    ["dialogWidth"])
add(H, "AsyncSection: loading skeleton 'console-skeleton', 'Could not load <what>' and 'Try again'.",
    [31, 316], "The shared loading and error pattern.",
    ["console-skeleton", "Could not load"])
add(H, "Dashboard KPI strip (Leads Pulse, Pipeline & Payments tiles; 5/4/3/2 columns by pane width, measured on the content pane); department pulses gated before subscribing; the procurement tile is 'Awaiting payment', not 'Payment pending' (different things).",
    [27, 46, 32, 47], "Same pattern as the quotation KPI strip; labels must not collide.",
    ["Awaiting payment"])
add(H, "Money and date shapes: rs() gives 'Rs 45,000' and '(Rs 45,000)' for negatives; dayOf gives '21 Oct 2026'.",
    [29, 140], "One money and date language across the console.",
    ["Rs 45,000", "dayOf"])
