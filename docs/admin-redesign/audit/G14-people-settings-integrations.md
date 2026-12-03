# G14 Staff, settings, email/AI setup and Google Sheets: audit

Verified 2026-12-03 by an independent re-read: 1 refuted, 9 corrected, 0 screens added, 4 problems added.

## Summary for synthesis

**What these screens do.** Four sidebar sections the owner and admins use to run the console:
- **User Management** creates staff logins, sets permissions, and handles suspend, delete and password reset.
- **Settings** is one long page of six cards: logo, bank details, website currency, notifications, ad tracking, and a stale "Coming next" card.
- **Email & AI Setup** stores the mailbox and AI key in a write-only vault, with a server health strip.
- **Google Sheets** connects campaign lead sheets to Leads & CRM. Each connection can be synced, tested, mapped, edited, paused or removed.

**Counts.** 27 screens: 4 sections, 10 panels/cards, 1 banner, 2 row widgets and 10 dialogs. 57 problems: 3 blocker, 21 major, 33 minor. 15 business flags. 5 refuted claims (4 from the first pass, 1 on verification).

**The 5 worst problems**
1. **G14-P1 (blocker).** You can re-create a deleted user, or create a user whose email already has a login. The "User created" dialog then shows a temporary password that was never set, so the new person cannot sign in. Cause: `admin_staff.dart:46` treats "email already in use" as success, and deleting a user leaves the login behind.
2. **G14-P40 (blocker).** Editing a Google Sheet connection silently turns a paused importer back on. The edit form does not carry `enabled`, and the model defaults it to `true`.
3. **G14-P2 (blocker).** A failed save in the user editor is silent (try/finally, no catch). For a new user the Firebase login already exists by then, so the person is half-created. Department Admins hit this for real: firestore.rules refuses a staff write that grants a permission the admin does not hold. The same missing catch on "Save rates" (G14-P15) and "Save notification settings" (G14-P18) is major, not blocker: Settings is Super-Admin-only, so the realistic failure there is a button that stays on "Saving…".
4. **Settings cards that can save blanks over real data (major).** None of these cards waits for its data before allowing Save:
   - Bank Transfer Details (G14-P22) can wipe the bank block printed on quotations.
   - WhatsApp & Push Notifications (G14-P55, added on verification) can wipe the CEO WhatsApp number and the mute list.
   - Marketing & Tracking (G14-P23) swallows a failed load with `catchError((_) {})`, so Save then writes blank IDs.
5. **Unconfirmed destructive actions and unreadable rows (major).**
   - Suspend, Pause importer and Reset logo act on one click with no confirm (G14-P3, P44, P25).
   - The Sheets row has six unlabelled icons and breaks at phone width (G14-P41).
   - Choosing a permission preset silently wipes the ticked permissions (G14-P5).

**Already good**
- Delete user and Remove connection confirm first.
- Password reset reports success only when it worked.
- The user editor validates the phone number inline, and the WhatsApp-verified switch is disabled until a valid number is entered.
- Delegated administration: Department Admins can only grant permissions they hold.
- Marketing & Tracking confirms a save only after reading it back from the server.
- The muted-events chips say "MUTED"/"on" in words.
- Sheets has a designed empty state with an action, a dry-run "Test connection", and health pills based on verified results.
- All 11 icon buttons have tooltips.
- User Management and Google Sheets use the shared skeleton/error component (`AsyncSection`).

**Touches a hard constraint**
- **Bank Transfer Details** (`settings/payment`) feeds the payment block on quotation PDFs (`quotation_pdf.dart:403`) and on server quotation emails (`server/app.js:876`, `:2026`). This is document content, not design, but the card says it is for "the booking page".
- **Gateway actions used here:** `testEmail`, `syncLeadSheet` (with `dryRun`) and `readLeadsSheet`. All must stay unchanged.

**Design system.** All four files are entirely the older console system: `cc.*` on 64 lines (68 occurrences), `AppType.*` on 55 lines, and **zero** `AdminColors`. Settings uses plain Material `Card` instead of `AdminPanel`/`SectionToolbar` like its neighbours.

**Business questions for the owner (flags)**
- Currency Rates, Card payments and Meta Pixel/GTM were built for the Flutter public site, which has now moved to static HTML. They may no longer reach customers.
- There are two currency tables: Settings writes `settings/currency`, while procurement uses `settings/currencyRates`.

## Files covered

| File | Lines | Range read |
|---|---|---|
| lib/features/admin/admin_staff.dart | 943 | 1-943 |
| lib/features/admin/admin_settings.dart | 880 | 1-880 |
| lib/features/admin/admin_email_ai.dart | 434 | 1-434 |
| lib/features/admin/admin_sheets.dart | 756 | 1-756 |

I also read these, to follow calls:
- `admin_dashboard.dart` 87-105, 130-150 and 228-252 (sidebar gates)
- `admin_providers.dart` 620-660 and 1860-1920 (saveDoc, saveStaff, deleteStaff, saveSettings, saveSecret)
- `widgets/admin_ui.dart` 251-392, 566-571 and 715-800 (SectionToolbar, AsyncSection, dialogWidth, confirmDialog, runGuarded, InfoHint)
- `lib/data/models/sheet_connection.dart` 54-150
- `lib/data/sheets/sheets_sync.dart` 36-60, 160-232 and 289-300
- `lib/data/models/fx.dart` 36-60
- `lib/core/currency/app_currency.dart` 39-52
- `server/app.js` 870-880 and 2020-2030

## Screen inventory

### G14-S1 User Management
- **Where:** `admin_staff.dart:64` (`AdminStaffSection`).
- **Reached from:** sidebar item "User Management" (`admin_dashboard.dart:232`).
- **Who:** Super Admin or `users.view` (`_userAdmins`, `admin_dashboard.dart:104`). Department Admins see only their own department (`:88`).
- **Purpose:** list, search and create staff logins.
- **Primary action:** "Create User" (`:164`, shown only with `users.create`).
- **Data shown:**
  - Toolbar title "User Management" with a count.
  - Subtitle: "Accounts are created here only — public registration is disabled. New users must change their temporary password on first login." (`:110-112`)
  - Search box "Search name / email / department…" (`:170`).
  - One row per person (S2), sorted by name.
- **Actions:**
  - "Apply department defaults (N)" (Super Admin only, and only when unconfigured accounts exist; `:135`) opens S3. Next to it is an info icon with a hover tooltip: "Accounts with no permission map are treated as they were before permissions existed — effectively unrestricted…" (`:139-144`).
  - "Create test users (dev)" appears only in debug builds (`:153-159`) and opens S5.
  - "Create User" opens S6.
- **Loading:** skeleton (`AsyncSection`, `admin_ui.dart:362`).
- **Empty:** "No users yet" / "Create accounts for every staff member — each with a department, role and its own permission set." (`:179-183`). The same text also appears when a search finds nothing (G14-P4). A Department Admin always sees at least their own row, so for them it appears only on a search.
- **Error:** "Could not load the staff list" followed by "A connection problem, not lost data. <raw error>" and "Try again" (`admin_ui.dart:371-385`). A permission-denied error gets a plain sentence instead.
- **Feedback:** snackbars from the row actions and dialogs.
- **Destructive actions:** see S2.
- **Narrow width:** SectionToolbar stacks below 640px (`admin_ui.dart:306`), but the rows break (G14-P8).
- **Design system:** old (`cc.*`, `AppType`, `AppSpace`, `AdminPanel`, `StatusPill`).

### G14-S2 User row
- **Where:** `admin_staff.dart:200` (`_userTile`).
- **Shows:**
  - An avatar initial.
  - The name (or the email if there is no name).
  - Pills: department label, role label, "suspended", "TEST — dev only" (`:227-241`).
  - Subtitle: email · job title · branch · phone "(verified)" · "reports to …", on one line with ellipsis (`:243-255`).
- **Actions:**
  - Tap the row (needs `users.edit`) to open S6.
  - Icon "Send password-reset email" (needs `users.resetPassword`) calls Auth `sendPasswordResetEmail` (`:268`). On success the snackbar says "Password-reset email sent to <email>." On failure: "<email> has no login yet — create the user first." or "Could not send the reset email: <raw>" (`:270-283`).
  - Toggle icon "Suspend" / "Activate" (needs `users.suspend`) writes `staff/{email}.enabled` (`:298-301`). There is no confirm, no feedback and no error handling (G14-P3).
  - Icon "Delete" (Super Admin only) opens S4, then runs `runGuarded(deleteStaff)` with success text "<email> removed." (`:316-318`).
- **Narrow width:** breaks. The title is a non-wrapping Row of a name and up to 4 pills, plus 3 trailing icons.
- **Design system:** old.

### G14-S3 Apply department defaults (dialog)
- **Where:** `admin_staff.dart:361`.
- **Text:**
  - "N account(s) have no permissions set, so they are currently treated as if they may do anything. This gives each one the standard set for its department." (`:369-371`)
  - A list of each person with "<Dept>: N permission(s)", text at fontSize 12.5.
  - "You can still adjust any individual afterwards. Nobody is signed out by this." (`:396-399`)
- **Buttons:** "Cancel" and "Apply to N".
- **Behaviour:** writes `perms` and `permsConfigured` for each account (`:418-424`), continuing past failures. The snackbar says "Applied defaults to N account(s)." or "Applied to X of N. Re-run for the rest." (`:433-435`).
- **Width:** `dialogWidth(context, 460)`, so it fits a phone.
- **Design system:** old.

### G14-S4 Delete <email>? (confirm)
- **Where:** `admin_staff.dart:309`, using the shared `confirmDialog`.
- **Message:** "The account loses all access immediately. The Firebase Auth login should also be removed from the Firebase console." (`:311-314`; G14-P7).
- **Buttons:** "Cancel" and a red "Delete".
- **Feedback:** success snackbar "<email> removed."; failure shows "Failed: <raw>".

### G14-S5 Create development test users? (debug only)
- **Where:** `admin_staff.dart:441`.
- **Message:** "One clearly-marked TEST account per department will be created (see docs/TESTING_CREDENTIALS.md for the list). Remove them before going live."
- **Buttons:** "Cancel" and "Create test users".
- **Result:** a snackbar showing "<n> test users created. Shared password: MavensFly@Test2026" or the list of failures (`:487-490`).
- Not reachable in release builds.

### G14-S6 Create User / Edit <email> (dialog)
- **Where:** `admin_staff.dart:494` (`_UserEditor`), `dialogWidth(context, 640)`.
- **Title:** "Create User" or "Edit <email>".
- **Fields:**
  - "Full name *" and "Email *". Email is locked when editing.
  - "Mobile number": inline error from `phoneFieldError`, plus helper text "Will be saved as <E.164>".
  - "Job title".
  - Switch "Verified mobile — receives WhatsApp notifications for their department". It is disabled until the number is valid. Its subtitle reads either "Turn on only after confirming the number above is this person's own WhatsApp." or the long warning in G14-P13.
  - "Branch / office" and "Reporting manager (email)".
  - "Department" dropdown, locked for Department Admins.
  - "Role" dropdown. System Admin is disabled unless the editor is a System Admin.
  - "Active" switch in a fixed 120px box.
- **New users only:**
  - "Temporary password (user must change it on first login)", pre-filled as `Mf@` plus 8 random characters.
  - Icons "Generate new" and "Copy". Copy gives no feedback.
- **Permissions:**
  - Heading "PERMISSION PROFILE".
  - Dropdown "Apply a preset, then fine-tune below". Choosing a preset clears every tick first (G14-P5).
  - One block per module: the heading at 9px, then FilterChips at 11px.
  - A chip's tooltip names its prerequisite. Ticking a chip also ticks its prerequisite, and unticking removes the chips that depend on it.
  - Footnote for non-system admins: "You can only grant permissions you hold yourself, inside your own department."
- **Buttons:** "Cancel" and "Create user" / "Save changes". The busy label is always "Creating…" (G14-P10).
- **Validation:** on submit, via snackbar:
  - "Enter a full name and a valid email." (`:847`)
  - "Temporary password must be at least 8 characters." (`:856`)
  - An Auth error appears as "Could not create the login: <raw>" (`:864`).
  - Only the phone field validates inline.
- **Save path:**
  - For a new user, `createAuthAccount` on a secondary Firebase app (`:33-53`).
  - Then `saveStaff`, a full `set()` (`admin_providers.dart:1866-1874`), with prerequisites added, `permsConfigured: true` and the phone saved as E.164.
  - A failed `saveStaff` is silent (G14-P2).
- **Narrow width:** risky (G14-P9). Fields are two-up, plus a three-up row with a fixed 120px switch.
- **Design system:** old.

### G14-S7 User created (dialog)
- **Where:** `admin_staff.dart:915`.
- **Selectable text:** "Share these credentials securely with the new user: Email: … Temporary password: … They must change the password on first login."
- **Buttons:**
  - "Copy" copies the email and password to the clipboard, with no feedback (G14-P12).
  - "Done".
- The password shown can be wrong if the login already existed (G14-P1).
- [added on verification] Opened with the default `barrierDismissible`, so a click outside closes it and the password cannot be shown again (G14-P56).

### G14-S8 Settings (section)
- **Where:** `admin_settings.dart:243`.
- **Reached from:** sidebar "Settings" (`admin_dashboard.dart:249`). Super Admin only.
- **Layout:** a plain `Text('Settings')` heading, then six stacked Material Cards: S9, S10, S11, S12, S14, S15.
- **No primary action:** four Save buttons ("Save payment details", "Save rates", "Save notification settings", "Save tracking settings"), plus "Upload new logo", "Reset to default" and the "Card payments" switch, which save on click (G14-P20). There is no unsaved-changes guard: changing sidebar section rebuilds the content (`admin_dashboard.dart:569`).
- **States:**
  - Loading: none at page level. Each card's fields appear empty until loaded.
  - Errors vary by card. Several are silent.
- **Narrow width:** risky (the logo Row).
- **Design system:** old, and inconsistent with the other sections, which use SectionToolbar and AdminPanel.

### G14-S9 Brand Logo (card)
- **Where:** `admin_settings.dart:324`.
- **Text:** "Shown in the website header, footer, mobile menu and loading screen. Use a transparent PNG, up to 600 KB."
- **Previews:** light and dark logo previews in a non-wrapping Row (`:333`).
- **Buttons:**
  - "Upload new logo" (busy label "Working…"): opens a file picker and checks the 600 KB limit.
  - "Reset to default": writes `logoData: null` with no confirm.
- **Messages (inline, below the buttons):**
  - "Logo updated — live everywhere."
  - "Reverted to the default logo."
  - "Image is too large (max 600 KB)…"
  - "Upload failed: <raw>"
- A failed reset is silent: there is no catch (`:299-307`).

### G14-S10 Bank Transfer Details (card)
- **Where:** `admin_settings.dart:123`.
- **Text:** "Shown to customers on the booking page. Leave empty to share details on WhatsApp instead." This is misleading: the details also print on quotation PDFs and emails (G14-P21).
- **Fields:** "Bank name (e.g. Meezan Bank)", "Account title (MavensFly Travel And Tours Pvt Ltd)" and "IBAN / Account no.". None is required and none is validated.
- **Card payments switch:** "Card payments" with subtitle "Turn on once your PayFast merchant account is live. Off = shown as "Coming soon" at checkout." It writes `cardEnabled` immediately, with no feedback and no catch.
- **Primary:** "Save payment details" (busy "Saving…"). Snackbars: "Payment details saved — live at checkout now." or "Save failed: <raw>".
- **Loading:** none, so saving before the data loads writes blanks (G14-P22).

### G14-S11 Currency Rates (card)
- **Where:** `admin_settings.dart:24`.
- **Text:** "PKR per 1 unit — used for the "≈" display prices when visitors switch currency. Prices remain PKR for booking."
- **Fields:** "1 USD = ? PKR", "1 SAR = ? PKR", "1 GBP = ? PKR" and "1 AED = ? PKR", two per row.
- **Primary:** "Save rates". Success snackbar: "Currency rates saved — live on the site."
- **Problems:**
  - Failure is silent (G14-P15).
  - Non-numeric values are dropped silently (G14-P16).
  - It is the wrong table for procurement conversion (G14-P17).

### G14-S12 WhatsApp & Push Notifications (card)
- **Where:** `admin_settings.dart:416`.
- **Intro:** "Delivery runs on the API server (the outbox listener and its three-minute sweep)… Twilio credentials are entered on Admin › Twilio / WhatsApp Setup — never here."
- **Switches** (local until saved):
  - "WhatsApp notifications (Twilio)"
  - "Mobile push notifications", with subtitle "Needs the mobile app — not live yet."
  - "Email notifications"
- **Field:** "CEO WhatsApp number (always notified)", hint "+92 300 1234567". There is no validation.
- **Button:** "Event & channel matrix" opens `showNotifyMatrix` (in `admin_notify_matrix.dart`, not audited here).
- **Mutes:**
  - Banner S13.
  - "Muted event types" explainer.
  - FilterChips labelled "<event> — MUTED" / "<event> — on", with tooltips "Nothing is delivered for … Click to deliver it again." / "Delivered normally. Click to mute it."
  - The "Everything else" paragraph.
- **Primary:** "Save notification settings". Snackbar: "Notification settings saved." Failure is silent (G14-P18).
- [added on verification] **Loading:** none. Until `settings/notifications` arrives the card shows defaults (all switches on, empty CEO number, nothing muted), and Save writes them (G14-P55). The CEO number is not checked or normalised (G14-P57).

### G14-S13 Muted-events banner
- **Where:** `admin_settings.dart:448`.
- **When all events are muted (red):** "Every event type is muted. NOTHING is being delivered — not WhatsApp, not push, not the in-app centre." This contradicts the explainer below it (G14-P19).
- **When some are muted (amber):** "N of M event types are muted. Those are not delivered on any channel."
- **When WhatsApp or push is on:** an extra line, "The switches above say … on. A channel switch cannot override a mute…". It ignores email (G14-P30).

### G14-S14 Marketing & Tracking (card)
- **Where:** `admin_settings.dart:725`.
- **Fields:**
  - "Meta Pixel ID", helper "Meta Events Manager -> Data sources -> your pixel (numbers only)".
  - "Google Tag Manager container ID", helper "Looks like GTM-XXXXXXX…".
- **Primary:** "Save tracking settings".
- **Format check on submit** (red snackbar):
  - "A GTM container ID looks like GTM-XXXXXXX — copy it from Tag Manager."
  - "A Meta Pixel ID is numbers only — copy it from Meta Events Manager."
- **Save:** writes, then reads back from the server.
  - Success: "Saved — verified on the server. Pixel … · GTM-… — tracking arms on the next page load."
  - Timeout: "Save NOT confirmed by the server — it may not have been stored. Check your connection and save again."
  - Failure: "Save FAILED: <raw>".
- **Load:** a failed initial read is swallowed (G14-P23).

### G14-S15 Coming next (card)
- **Where:** `admin_settings.dart:390`.
- Lists "• Currency rates & multi-language content" and "• Payment gateway settings (PayFast card payments)". Both already exist on the page (G14-P31).

### G14-S16 Email & AI Setup (section)
- **Where:** `admin_email_ai.dart:28`.
- **Reached from:** sidebar "Email & AI Setup" (`admin_dashboard.dart:243`). Super Admin only.
- **Toolbar:**
  - Title "Email & AI Setup".
  - Subtitle: "The ticketing mailbox that sends customer quotations, and the AI that reads vendor ticket screenshots — configured here, nothing on the command line."
  - Pill "mailbox saved · <user>" or "mailbox not saved".
- **Content:** max width 760, containing panels S17-S20.
- Two buttons both labelled "Save to secure vault": one per panel, with no single primary.
- **Design system:** old.

### G14-S17 Live server status (panel)
- **Where:** `admin_email_ai.dart:231`.
- **Text:** "Server says: email sends via the company mailbox (SMTP) | the Google Gateway fallback · AI extraction ARMED | OFF." or "Server unreachable — the live status could not be read."
- **Button:** "Refresh" (busy label "Checking…").
- While the first check is running, it already shows "Server unreachable" (G14-P32). Only the Refresh button says "Checking…".
- **Backend:** GET `$kApiBase/healthz` with a 12 s timeout. It also re-runs 31 s after each save.

### G14-S18 COMPANY MAILBOX (SMTP) (panel)
- **Where:** `admin_email_ai.dart:264`.
- **Text:** "Customer quotations send from this mailbox. The password is stored in a write-only vault … Hostinger: hPanel › Emails › Mailboxes » Change password if you do not know it."
- **Fields:**
  - "SMTP host" and "Port" (helper "465 = SSL"), pre-filled with `smtp.hostinger.com` / `465`.
  - "Mailbox address (SMTP user)", pre-filled with `ticketing@…`.
  - "Mailbox password", obscured.
  - "Sender display name", with helper "How the sender appears in the customer's inbox".
- **Buttons:** sit in a Wrap.
  - "Save to secure vault" (busy "Saving…").
  - "Send test email" (busy "Sending…"). The result appears inline in green or red: "Sent via <via> — check your own inbox (the signed-in admin address)." or "Failed: …".
- **Validation on submit** (snackbar):
  - "The SMTP host looks wrong — Hostinger uses smtp.hostinger.com."
  - "The SMTP user is the full mailbox address, e.g. ticketing@mavensflytravel.com."
  - "Enter the mailbox password (Hostinger hPanel › Emails › Mailboxes)."
- **Success:** "Mailbox saved to the secure vault. The server picks it up within 30 seconds — use "Send test email" to verify."
- [added on verification] The password is required on every save, even to change only the sender name (G14-P58). The saved address does appear in the toolbar pill "mailbox saved · <user>".

### G14-S19 AI TICKET EXTRACTION (panel)
- **Where:** `admin_email_ai.dart:353`.
- **Heading row:** the heading, a Spacer and a pill "key saved · <model>" / "no key saved" (G14-P38).
- **Text:** "Reads vendor ticket screenshots on the Procurement Desk into editable flight details. Create a key at console.anthropic.com › API Keys (billing must be enabled)…"
- **Fields:**
  - "Anthropic API key (sk-ant-…)", obscured.
  - "Model", helper "Leave as claude-sonnet-5 unless advised otherwise".
- **Button:** "Save to secure vault".
- **Validation:** "An Anthropic API key starts with "sk-ant-" — create one at console.anthropic.com › API Keys."
- **Success:** "AI key saved to the secure vault. New quote screenshots will start extracting automatically."

### G14-S20 HOW DELIVERY CHOOSES A CHANNEL (panel)
- **Where:** `admin_email_ai.dart:407`.
- Static numbered list:
  1. Company mailbox (SMTP).
  2. "Google Gateway — the Apps Script fallback".
  3. "Legacy master-sheet webhook — old setups only".
- Ends with "… recorded in Admin › System Logs › Email."

### G14-S21 Google Sheets Integration (section)
- **Where:** `admin_sheets.dart:26`.
- **Reached from:** sidebar "Google Sheets" (`admin_dashboard.dart:136`). Needs `sheets.view`.
- **Toolbar:**
  - Title "Google Sheets Integration" with a count.
  - Subtitle: "Campaign sheets connected to Leads & CRM — the server imports new rows every 5 minutes, even with this screen closed."
  - "Add API key" / "API key set": Super Admin only; opens S24.
  - "Sync all now": disabled with no reason if there is no list or no sync right. It has no busy state.
  - "Connect Sheet" (primary, needs `sheets.manage`): opens S25.
- **Empty (designed):** "No sheets connected yet" / "Connect the Google Sheet behind a campaign form and its leads will appear in Leads & CRM automatically." with the button "Connect your first sheet" (managers only).
- **Loading:** skeleton.
- **Error:** "Could not load the connected sheets" plus "Try again".
- **Background sync:** a 5-minute timer syncs every auto-sync connection quietly while the screen is open (`:60`).
- **Design system:** old.

### G14-S22 Sheet connection row
- **Where:** `admin_sheets.dart:279`.
- **Shows:**
  - A circle icon: green when enabled, grey when off.
  - The name.
  - Pill "auto-sync" / "manual" / "off".
  - Health pill "sync error" / "never synced" / "connected".
  - Subtitle at 11.5px, two lines max: "Campaign: …" · "Dept: …" · "N lead(s) imported" · "last run: N new, N known, N unusable" · "last sync d MMM, h:mm a" · <error>.
- **Actions** (six icon buttons):
  1. "Test connection (reads, writes nothing)" opens S23.
  2. "Sync now": shows a spinner in place of the icon. Its snackbar is either "\"<name>\": N new lead(s) imported, N already in CRM, N row(s) had no name or phone." or the fallback/failure text.
  3. "Column mapping" opens S26.
  4. "Edit" opens S25.
  5. "Disable" / "Enable": an immediate write with no feedback.
  6. "Remove" opens S27.
- **Disabled tooltips:** Test and Sync, when disabled, say "Needs Sheets · Run syncs (or CRM · Edit)". The others give no reason.
- **Narrow width:** breaks.

### G14-S23 Connection OK / Connection test failed — <name> (dialog)
- **Where:** `admin_sheets.dart:133`, `dialogWidth 480`.
- **Success shows:**
  - "Tab: … · N data row(s) · N would import now · N already in CRM · N unusable (no name/phone)".
  - In red when it applies: "NOTE: the sheet is longer than the 5000-row read window…".
  - "Column mapping in effect:" with lines "  phone  ‹  "Phone Number"". These are internal keys.
  - If nothing is mapped: "— none recognised; open Column mapping —".
  - "Nothing was written — this test is read-only."
- **Failure shows:** the raw error, e.g. "Exception: API answered 502 with no JSON." (`admin_api.dart:163-173`).
- **Button:** "Close".

### G14-S24 Google Sheets API key (dialog)
- **Where:** `admin_sheets.dart:422`.
- **Text:** "LEGACY sheets only — the ones connected by URL before the Gateway … Never make a vendor sheet public to silence a sync error…"
- **Field:** "API key", in clear text.
- **Buttons:** "Cancel" and "Save". Saving uses `runGuarded`, with success "Google Sheets API key saved."

### G14-S25 Connect Google Sheet / Edit "<name>" (dialog)
- **Where:** `admin_sheets.dart:485`, `dialogWidth 520`.
- **Fields:**
  - "Connection name *", hint "Umrah Ramadan Campaign — Meta form".
  - "Google Sheet link *", hint "https://docs.google.com/spreadsheets/d/…".
  - "Tab name (optional)", hint "Form Responses 1", and "Campaign name", two-up.
  - "Default department" (no HR or Super Admin) and the "Auto-sync" switch, two-up.
- **Validation on submit:** "Enter a name and a valid Google Sheet link."
- **Primary:** "Save connection". `runGuarded` shows "Sheet connection saved."
- Editing re-enables a paused connection (G14-P40).

### G14-S26 Column mapping — <name> (dialog)
- **Where:** `admin_sheets.dart:623`.
- **Before the dialog opens:** it reads the sheet's headers through the Gateway, with no visible progress (G14-P42). If the read fails and no headers are stored, the snackbar says "Could not read the sheet headers: <raw>".
- **Contents:**
  - Text: "Bind each CRM field to a column of the sheet. Every unmapped column is still imported as a custom question & answer on the lead."
  - One row per CRM field: a fixed 160px label and a dropdown with "— not mapped —" plus each header.
  - On first open it guesses matches from the header names.
- **Buttons:** "Cancel" and "Save mapping" (success "Column mapping saved.").

### G14-S27 Remove sheet connection? (confirm)
- **Where:** `admin_sheets.dart:401`.
- **Message:** "Leads already imported from "<name>" stay in the CRM. Only the connection is removed."
- **Buttons:** a red "Delete". On success: "\"<name>\" disconnected."

## UX problems

All 57 are in the JSON with exact quotes. Each line gives the ID, then the severity, the category, the screen and the location.

**Blockers**
- **G14-P1 (blocker, other, S7, `admin_staff.dart:46`).** `if (e.code == 'email-already-in-use') return null;` makes the screen show a temporary password that was never applied. Fix: detect an existing login and offer a password reset instead.
- **G14-P2 (blocker, error-state, S6, `:869`).** A failed `saveStaff` is silent, and on create the Auth login has already been made. Fix: a guarded save with an inline error.
- **G14-P40 (blocker, other, S25, `admin_sheets.dart:586`).** Editing a connection writes `enabled: true`, which un-pauses it.

**Major**
- **G14-P15 (S11, `admin_settings.dart:52`) (severity corrected: was blocker).** A failed "Save rates" is silent, and a hung write leaves "Saving…" up with no timeout. Rare: the page is Super-Admin-only, so permission denial cannot occur.
- **G14-P18 (S12, `admin_settings.dart:689`) (severity corrected: was blocker).** The same for "Save notification settings". Rare, but the consequence is missed alerts.
- **G14-P23 (S14, `admin_settings.dart:748`) (severity corrected: was blocker).** `catchError((_) {})` turns a failed load into blank fields, and Save then wipes the Pixel and GTM IDs. It needs a failed read and then a save. It is the same class as G14-P22, which is major, and per business flag `:743` the pixel now only loads in the console anyway.
- **G14-P55 (S12, `admin_settings.dart:505`) [added on verification].** The Notifications card has no loading state. Save before the data arrives (or after a failed load) writes `ceoWhatsApp: ''` and `mutedTypes: []` over the real values.
- **G14-P3 (S2, `admin_staff.dart:298`).** Suspend/Activate acts on one click, with no confirm, no toast and no error handling.
- **G14-P4 (S1, `:179`).** A search with no matches says "No users yet". (Corrected: the first pass also claimed a lone Department Admin sees it, but they always see their own row.)
- **G14-P5 (S6, `:751`).** A preset clears the ticked permissions without asking.
- **G14-P6 (S1, `:139`).** Unrestricted accounts are explained only in a hover tooltip ("permission map").
- **G14-P7 (S4, `:312`).** The delete message sends staff to the Firebase console.
- **G14-P8 (S2, `:221`).** The row title Row with up to four pills breaks at 390px.
- **G14-P9 (S6, `:699`).** Two- and three-up fields, including a fixed 120px switch, are cramped on a phone.
- **G14-P17 (S11, `admin_settings.dart:90`).** "Currency Rates" is not the table procurement converts with.
- **G14-P19 (S13, `:474`).** The banner says the in-app centre gets nothing; the explainer says it still records.
- **G14-P20 (S8, `:227`).** Mixed save models: an immediate switch, two logo buttons that save on click, and four Save buttons (corrected: was "five"). There is no unsaved-changes guard.
- **G14-P21 (S10, `:188`).** The bank details card hides that it changes every quotation PDF and email.
- **G14-P22 (S10, `:172`).** There is no loading state, so saving early blanks the bank details.
- **G14-P25 (S9, `admin_settings.dart:302`).** "Reset to default" has no confirm and fails silently.
- **G14-P41 (S22, `admin_sheets.dart:344`).** Six unlabelled icons, and the row breaks on a phone.
- **G14-P42 (S26, `:627`).** No feedback while the Column mapping headers load; stale headers are used silently.
- **G14-P43 (S23, `:143`).** A failed test shows the raw exception text, e.g. "Exception: API answered 502 with no JSON." (Corrected: the Apps Script "Manage deployments" paragraph comes from `fetchRows`, which Test connection does not call. It appears in the Column mapping snackbar and in the browser-fallback sync toast.)
- **G14-P44 (S22, `:385`).** The pause toggle has no confirm, toast or error handling.

**Minor**
- **G14-P10 (S6, `admin_staff.dart:836`).** The button says "Creating…" when editing.
- **G14-P11 (S6, `:847`).** Validation happens only on submit, via a snackbar under the dialog barrier.
- **G14-P12 (S7, `:926`).** Copy gives no "Copied" feedback.
- **G14-P13 (S6, `:627`).** The verified-WhatsApp helper is developer prose.
- **G14-P14 (S6, `:766`).** Permission headings are 9px and chips are 11px.
- **G14-P16 (S11, `admin_settings.dart:53`).** Non-numeric rates are dropped silently.
- **G14-P24 (S14, `:766`).** The format checks are snackbars, not inline errors.
- **G14-P26 (S9, `:342`).** The logo previews sit in a non-wrapping Row. With the bundled 1200×443 logo, the pair is about 384px wide against about 326px available at 390px, so it overflows.
- **G14-P27 (S12, `:526`).** "Outbox listener / three-minute sweep" jargon.
- **G14-P28 (S12, `:548`).** Push defaults to ON although it is "not live yet".
- **G14-P29 (S12, `:672`).** The "Everything else" trap is buried in a seven-line paragraph.
- **G14-P30 (S13, `:452`).** The banner ignores the email channel.
- **G14-P31 (S15, `:396`).** The stale "Coming next" card. (Corrected: the first pass said both items already exist. Currency rates and the PayFast on/off switch do exist on the page; multi-language content does not.)
- **G14-P32 (S17, `admin_email_ai.dart:246`) (severity corrected: was major).** It shows "Server unreachable" while still checking. This is usually a brief false alarm, and the Refresh button already says "Checking…".
- **G14-P33 (S18, `admin_email_ai.dart:37`) (severity corrected: was major).** Hard-coded defaults fill the form as if they were the saved configuration. The toolbar and AI pills do show the saved mailbox and model, so the screen contradicts itself rather than hiding the truth.
- **G14-P34 (S18, `admin_email_ai.dart:286`).** SMTP, Port, vault and ARMED jargon.
- **G14-P35 (S17, `:249`).** Any non-'smtp' value is reported as "Google Gateway fallback".
- **G14-P36 (S19, `:390`).** "Model" is unvalidated free text.
- **G14-P37 (S18, `:90`).** A bad port silently becomes 465.
- **G14-P38 (S19, `:362`).** The heading + Spacer + pill Row is risky at 390px.
- **G14-P39 (S16, `:130`).** "Save failed: <raw>".
- **G14-P45 (S21, `admin_sheets.dart:222`).** The legacy API-key button sits in the main toolbar.
- **G14-P46 (S21, `:234`).** "Sync all now" has no progress and produces a stack of snackbars.
- **G14-P47 (S22, `:340`).** The sync error is truncated to two lines at 11.5px.
- **G14-P48 (S22, `:102`).** "browser fallback — API said: <raw>" in the toast.
- **G14-P49 (S23, `:173`).** Internal field keys in the test result.
- **G14-P50 (S25, `:582`).** Link and name validation only on submit.
- **G14-P51 (S26, `:692`).** Fixed 160px label column.
- **G14-P52 (S22, `:367`).** Disabled manage actions do not say why.
- **G14-P54 (S24, `:450`).** The API key is shown in clear text.
- **G14-P56 (S7, `admin_staff.dart:918`) [added on verification].** "User created" can be dismissed by clicking outside it, losing the only display of the temporary password.
- **G14-P57 (S12, `admin_settings.dart:567`) [added on verification].** "CEO WhatsApp number (always notified)" is saved as typed, with no check. The staff editor's mobile field validates and normalises; this one does not.
- **G14-P58 (S18, `admin_email_ai.dart:101`) [added on verification].** The mailbox password is required on every save, even to change only "Sender display name", and untouched fields are saved from hard-coded defaults.

## Business-logic flags (not UX fixes)

**User Management (`admin_staff.dart`)**
- **`:46`.** An existing Auth login counts as success, so the shown temporary password may be wrong. This is intended for re-granting access, but harmful together with delete-leaves-login.
- **`:88`.** Department Admins see only their own department. This is intended delegated administration.
- **`:450`.** The shared test password is hard-coded, but only in debug builds.
- **`:887`.** The save adds prerequisite permissions and sets `permsConfigured: true` even for an empty map. This is intended and pinned by tests.

**Settings (`admin_settings.dart`)**
- **`:23`.** Two currency tables. `settings/currency` is the storefront display table; `settings/currencyRates` is used by procurement and the vendor pull. `fx.dart:41-51` says they must stay separate.
- **`:93`.** Currency rates feed Flutter storefront widgets (`package_card.dart`, `shortlist.dart`). Customers may no longer see these now that the public site is static HTML.
- **`:149`.** `settings/payment` feeds the quotation PDF payment block and server quotation emails. This is document content.
- **`:225`.** `cardEnabled` toggles "Coming soon" at the old Flutter checkout. Unclear whether anything still reads it.
- **`:743`.** The Meta Pixel and GTM IDs are loaded only by the Flutter app (`lib/main.dart:84-90`), which is now the admin console. They may fire on staff page views and not on the public static site.
- **`:427`.** Push defaults to enabled although there is no mobile app.

**Email & AI Setup (`admin_email_ai.dart`)**
- **`:249`.** Any non-'smtp' value is read as the Gateway fallback.
- **`:43`.** The default AI model `claude-sonnet-5` and free-text model choice are a cost and quality decision.

**Google Sheets (`admin_sheets.dart`)**
- **`:60`.** The browser syncs every 5 minutes, on top of the server cron. If the server call fails, the in-browser importer writes `inquiries` directly.
- **`:545`.** HR is excluded from the sheet default departments.
- **`:44`.** A holder of sync rights can pause an importer. This is deliberate and pinned by the rules tests.

## Must-keep behaviours found here

None of the brief's named must-keeps appear in these files: autosave, the quotation popup, the validity indicator, the KPI strip, quotation row actions, the voucher picker, the print-language gate and PDF theme. What these files must keep is below.

**Pinned by tests**
- **Permission prerequisites.** Auto-ticked in the editor and enforced again at save with `withPermPrerequisites` (`admin_staff.dart:887`). Pinned by `test/permission_prereq_test.dart`.
- **`permsConfigured: true` on every save** (`admin_staff.dart:896`). Pinned by `test/permissions_test.dart:202`.
- **The "Event & channel matrix" button calling `showNotifyMatrix(context)`** (`admin_settings.dart:578`). Pinned by `test/notify_events_test.dart:173`.
- **Sync now asks the server (`serverSyncConnection`) before the browser fallback** (`admin_sheets.dart:90-98`). Pinned by `tool/rules/leadsync.test.mjs:256-260`.
- **The `_testConnection(c)` row action** (`:351`). Pinned by `tool/rules/leadsync.test.mjs:261-262`.
- **The health pill strings 'connected', 'never synced' and 'sync error', and the comment "VERIFIED fact, not a saved form"** (`:318-325`). Pinned by `tool/rules/leadsync.test.mjs:263-267`.
- **`_canSync` (`sheets.sync`, `sheets.manage` or `crm.edit`) and `_canManage` (`sheets.manage`)** (`:44-54`). Pinned by `tool/rules/apigates.test.mjs:84-93`.

**Not pinned, but intentional**
- **User Management (`admin_staff.dart`)**
  - Delegated-admin limits (`:536-539`).
  - Phone saved as E.164, and the verified flag forced off without a valid number (`:878`, `:902`).
  - Department defaults skip accounts that were deliberately emptied (`:122`).
  - Password reset claims success only when it worked (`:267-284`).
  - Delete user confirms first.
- **Settings and Email & AI Setup**
  - The mute banner and the "MUTED"/"on" chip labels (`admin_settings.dart:448`, `:634`).
  - Marketing save verified by a server read-back (`admin_settings.dart:786-806`).
  - Write-only vault, with the secret fields cleared after save (`admin_email_ai.dart:110-125`).
  - Inline test-email result (`admin_email_ai.dart:169-189`).
- **Google Sheets**
  - An edit keeps the server-owned `lastError`, `status` and `lastSyncAt` (`admin_sheets.dart:598-601`).
  - Remove connection confirms first (`admin_sheets.dart:401`).

## Backend contract touched

**Gateway (POST /admin/gateway)**
- `testEmail` (`admin_email_ai.dart:175`).
- `syncLeadSheet {connectionId}` (`admin_sheets.dart:91`, via `sheets_sync.dart:215`).
- `syncLeadSheet {connectionId, dryRun:true}` (`admin_sheets.dart:124`).
- `readLeadsSheet {sheetId, tab, gid}` (`admin_sheets.dart:627`, via `fetchRows`, `sheets_sync.dart:223`). It falls back to the Sheets API with a key, then to the public CSV.

**HTTP**
- GET `$kApiBase/healthz` (`admin_email_ai.dart:73`).

**Auth**
- `createUserWithEmailAndPassword` on a secondary app (`admin_staff.dart:40`).
- `sendPasswordResetEmail` (`:268`).

**Firestore reads**
- `staff` (`admin_staff.dart:77`).
- `settings/currency` (`admin_settings.dart:69`).
- `settings/payment` (`:171`).
- `settings/notifications` (`:504`; `admin_email_ai.dart:201`).
- `settings/marketing` (`admin_settings.dart:743`, plus the server read-back at `:790`).
- `sheetConnections` (`admin_sheets.dart:194`).
- `settings/integrations` (`:195`).

**Firestore writes**
- **User Management (`admin_staff.dart`):** `staff/{email}`. Merge of `enabled` (`:298`); delete (`:317`); merge of `perms`/`permsConfigured` (`:418`); full `set()` (`:462`, `:869`).
- **Settings and Email & AI Setup:**
  - `settings/currency` (`admin_settings.dart:52`).
  - `settings/payment` (`:149`, `:227`).
  - `settings/branding` (`:290`, `:302`).
  - `settings/notifications` (`:689`; `admin_email_ai.dart:121`, `:153`).
  - `settings/marketing` (`admin_settings.dart:788`).
  - `secrets/smtp` (`admin_email_ai.dart:110`) and `secrets/anthropic` (`:146`).
- **Google Sheets (`admin_sheets.dart`):**
  - `sheetConnections`: `enabled` (`:385`); delete (`:409`); add/merge (`:606`); `mapping`/`headers` (`:738`).
  - `settings/integrations` (`:463`).
  - `inquiries`, plus `sheetConnections` stamps, from the browser fallback (`:98`, via `sheets_sync.dart:289`).
- **Every AdminRepo save or delete** also writes an activity log entry (`admin_providers.dart:633`).

## Design-system usage (numbers from grep over these four files only)

Commands, run in `lib/features/admin`, with `F="admin_staff.dart admin_settings.dart admin_email_ai.dart admin_sheets.dart"` and `grep -c -- "<pattern>" $F`:

| Pattern | staff | settings | email_ai | sheets | Total |
|---|---|---|---|---|---|
| `Color(0x` | 0 | 0 | 0 | 0 | 0 |
| `Colors\.` (Material) | 0 | 0 (the 1 hit is `AppColors.inkGradient`, `:348`) | 0 | 0 | 0 |
| `cc\.` (older palette) | 20 | 18 | 10 | 16 | 64 |
| `AdminColors\.` | 0 | 0 | 0 | 0 | 0 |
| `fontSize:` | 5 | 9 | 0 | 2 | 16 |
| `TextStyle(` | 2 | 1 | 0 | 0 | 3 |
| `AppType\.` | 9 | 25 | 8 | 13 | 55 |
| `GoogleFonts\.` | 0 | 0 | 0 | 0 | 0 |
| ElevatedButton | 0 | 0 | 0 | 0 | 0 |
| FilledButton | 4 | 5 | 2 | 5 | 16 |
| OutlinedButton | 2 | 2 | 1 | 2 | 7 |
| TextButton | 3 | 0 | 1 | 4 | 8 |
| `IconButton(` | 5 | 0 | 0 | 6 | 11 (all have a tooltip) |
| `SnackBar(` | 8 | 10 | 1 | 4 | 23 |
| `AlertDialog(` | 3 | 0 | 0 | 4 | 7 (plus 2 shared `confirmDialog`) |
| CircularProgressIndicator | 0 | 0 | 0 | 1 | 1 |
| LinearProgressIndicator | 0 | 0 | 0 | 0 | 0 |
| Skeleton widgets used directly | 0 | 0 | 0 | 0 | 0 (skeleton comes via `AsyncSection` in staff and sheets) |

The `fontSize:` literals are:
- staff: 15, 12.5, 12, 9 and 11
- settings: 18 (×6), 15, 12 and 12
- sheets: 15 and 11.5

Shared components used:
- `SectionToolbar` (staff, email_ai, sheets)
- `AsyncSection` (staff, sheets)
- `EmptyState` (staff, sheets)
- `StatusPill` (10 uses)
- `AdminPanel` (6)
- `ToolbarSearch`, `InfoHint`, `confirmDialog` (3), `runGuarded` (5), `dialogWidth` (6)

Settings instead uses 6 plain Material `Card`s and a raw `Text('Settings', style: AppType.h2Page())`. Verdict: all four files use the old system, and none uses the "Mavens Live" tokens.

## Redesign recommendations

Behaviour, permission gates and backend calls stay identical throughout.

**Pattern A: management list page.** Applies to S1/S2 and S21/S22.
- **Header:** title, count, and one filled primary ("Add staff member" / "Connect a sheet").
- **Secondary actions** go in a Wrap: "Sync all" with progress. Legacy or rare actions go in an overflow menu: "Legacy sheet access key", "Apply department defaults".
- **Filter bar:** search plus filters.
- **List:** a table on desktop and stacked cards under 600px. Each row has one status badge and a labelled overflow menu for its actions.
  - "Suspend login…" and "Pause importing…" ask for confirmation and show a toast.
  - "Delete" / "Remove" use the shared destructive dialog.
- **States:** a skeleton while loading; separate empty states for "nothing yet" and "no match"; on error, a plain sentence plus Retry.
- **Warning banner:** for "N accounts have unrestricted access".

**Pattern B: form in a side sheet.** Applies to S6, S25, S26 and S24.
- Opens immediately; S26 shows a loading state while it reads headers.
- Single column under 600px.
- Inline validation on blur.
- Sticky footer with Cancel and one primary.
- A guarded save that shows the error inside the sheet.
- The preset picker in S6 asks "Replace or add?".
- S25 keeps the current on/off state when editing.

**Pattern C: settings with sub-navigation.** Applies to S8-S15.
- Sub-pages: Branding, Payment details (titled to say it prints on quotations), Notifications, Website tracking, Website display currency.
- Each sub-page loads its document behind a skeleton and keeps inputs disabled until it has loaded. A failed load shows Retry and never blank fields.
- One sticky "Save changes" bar appears when anything changes, with a leave-without-saving guard.
- Immediate toggles (Card payments) join the form.
- Remove "Coming next".
- The mute banner uses the shared warning banner, with one consistent sentence.

**Pattern D: integration setup.** Applies to S16-S20.
- A status header with three states (Checking / Connected / Cannot reach), in plain words.
- Two cards ("Company email", "Automatic ticket reading"), each with one Save and a Test button. The test result appears inline.
- Host, port and model go under "Advanced".
- Saved values are shown as status; defaults appear only as placeholders.
- The channel explainer becomes a help disclosure.

**Confirmation and success dialogs.** S3, S4, S7, S23 and S27 use the shared dialog components:
- Destructive confirm with a specific verb.
- Success panel whose copy action confirms "Copied".
- Result sheet with stat tiles, field labels, and technical detail collapsed.
- S7 must handle the case where the login already existed.

## Refuted on verification

- **G14-P53** (blank sheet header duplicates the "— not mapped —" value). Only a debug-mode assert fails. Staff run release builds, where that assert is stripped and the dropdown still works: it shows one extra empty item, which nobody trips over.
- Earlier refutations by the first auditor (G14-R1 to G14-R4: tooltips, Email & AI button Wrap, edit blanking status, settings permission denial) were re-checked against the code and stand.
