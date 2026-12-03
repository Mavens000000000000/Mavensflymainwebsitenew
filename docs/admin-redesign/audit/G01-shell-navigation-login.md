# Console shell: sign-in, navigation, sidebar, top bar, notifications — audit

Verified 2026-12-03 by an independent re-read: 0 refuted, 11 corrected, 1 screens added, 8 problems added.

Group G01. Read from code, security rules and tests on 3 Dec 2026. Nothing was run in a browser; where a width is given it is arithmetic from the widget sizes in the source (the top-bar figures were checked against the 1280px reference render in `docs/admin-redesign/screenshots/before/redesign-topbar.png`). Data file: `G01-shell-navigation-login.json` (23 screens, 45 problems, validator OK).

## Summary for synthesis

**What these screens are for.** Everything a staff member passes through before and around their work: opening `/admin`, signing in, the forced first password, the "no access" cards, and then the frame that never leaves the screen — the navy navigation rail (37 possible sections), the top bar (back/forward, section title, bell, dark mode, View website, account) and the notification centre.

**Count.** 23 entries: 11 full-page states before the console opens (S1–S11), the console frame (S12), 4 navigation pieces (S13–S16), the top bar and its account menu (S17–S18), 3 dialogs (S19 Notifications, S20 My notifications, S23 the owner's Notification events), 1 system banner (S21), 1 set of shared layout helpers (S22). 45 problems: 1 blocker, 21 major, 23 minor. 17 business-logic flags. On verification nothing was refuted; 11 entries were corrected (two severities changed: P2 blocker to major, P5 major to minor), and 1 screen and 8 problems were added.

**The five worst problems.**
1. **G01-P1 + P38 (blocker / major)** — A new staff member who signs in with the temporary password is told "Could not check your access … This is a connection problem, not a permission one". By the code it is a permission refusal: the server rules and the API only accept a verified email (the API's own refusal says to sign in with Google), the sign-in page offers only email + password, and nothing ever asks the person to confirm their address. "Try again" loops for ever, and the card has no "Sign out", so the person cannot even get back to "Forgot password?". (Read from code and rules; needs one live confirmation.)
2. **G01-P6 + P7 (major)** — The console has one address (`/admin`) for all 37 sections. Refresh returns to Dashboard, nothing can be bookmarked or shared, browser Back leaves the console, and switching section rebuilds it from scratch, discarding whatever was open or half-typed (except where a section keeps its own draft, as the quotation builder does).
3. **G01-P8 + P39 (major)** — The top-bar title, the only "where am I" cue outside the rail, gets half of whatever width is left over. That is 5px on a 390px phone, about 15px on an upright tablet, and never more than about 120px for any window up to about 1,180px wide. Longer section names are cut on tablets and small laptops as well as phones.
4. **G01-P3 + P4 + P37 (major)** — The notification centre is a frozen copy of the list (tapping an alert changes nothing on screen), only booking alerts open anything, and a failed or still-loading read looks exactly like "no alerts".
5. **G01-P40 (major)** — "Switch to dark" swaps in Flutter's stock dark theme, which carries none of the console's own button, field, dialog or text settings. By the code the dark console has different button shapes, field heights and dialog corners from the light one.

Close behind: P2 (a failed second step on "Set your own password" shows nothing; the password has already changed), P9 ("View website" replaces the console with the old Flutter storefront, not the live site), P11–P13 (37 entries, no search, jargon and twin names), P10 (suspended staff told they are "awaiting access"), P44 (the owner's notification matrix cannot be used on a phone).

**What is already good.**
- Sign-in error messages are written for people and never reveal whether an email exists; password managers work; Enter submits; the button truly disables.
- Three separate access states (checking / could not check / no access), each with a way out, and automatic reconnection.
- The rail only ever receives entries the person may open; contrast on the navy rail is measured; collapsed rail has tooltips; empty groups are skipped.
- Every icon button in the seven shell files has a tooltip (7 of 7); the close cross in the owner's matrix dialog (S23) has none. Dialog widths clamp to the viewport.
- Dark mode is remembered and loaded before first paint (but see P40 for what it does to shapes).

**Design systems.** The shell uses the OLDER system only: `AppColors` (45), `cc` (37), `AppType` (49), `AppSpace` (43). The newer "Mavens Live" `AdminColors/AdminSpacing/AdminRadius/AdminShadow` tokens are used 0 times here, although the rail and top bar were built in that redesign. 24 hand-set font sizes, down to 8px, and `AppType.labelSmall` (used for the group word, the date pill, the account-menu email and "Collapse") is itself 9px.

**Hard constraints touched.**
- **Permissions:** the 37 gates must not change (table under S13). They mirror `firestore.rules`.
- **Build guards:** `check_owner_docs.mjs` parses section names out of `admin_dashboard.dart` (renames must keep the pattern and the owner documents in step); `check_toolbars.mjs` passes the top-bar Row only because it holds a `Flexible`; `check_glyphs.mjs` covers the strings here (they use `›`, `…`, `—`, `·`, curly quotes; no U+2192); `check_density.mjs` needs the `// density: generous` comments.
- **Tests:** the golden test that renders the rail (expanded, collapsed) and the top bar (its three PNGs are not committed under `test/goldens`; it pins the constructors, not pixels), the drawer regression test, 7 exact source strings in `admin_sidebar.dart`, and further source-string pins on `admin_dashboard.dart` and `admin_notify_matrix.dart` in `test/booking_lens_test.dart`, `test/notify_events_test.dart` and `tool/rules/b2cspeed.test.mjs`.
- **Server routing:** the server gives the app only the exact path `/admin` (`docker/nginx.conf:168-171`). An address per section must stay on `/admin` (query or fragment) unless the server config is changed, which is outside the UI layer.
- **Bundle budget:** the console is a deferred library loaded at `/admin`; keep it so.
- Not touched here: quotation/booking/voucher numbering, pricing, PDFs, the Urdu/English print gate, the gateway API (the shell makes no gateway call).

## Files covered

| File | Lines | Range read |
|---|---|---|
| `lib/features/admin/admin_screen.dart` | 745 | 1–745 |
| `lib/features/admin/admin_dashboard.dart` | 787 | 1–787 |
| `lib/features/admin/widgets/admin_sidebar.dart` | 433 | 1–433 |
| `lib/features/admin/widgets/admin_topbar.dart` | 373 | 1–373 |
| `lib/features/admin/widgets/admin_nav_config.dart` | 301 | 1–301 |
| `lib/features/admin/widgets/admin_responsive.dart` | 216 | 1–216 |
| `lib/data/notifications.dart` | 270 | 1–270 (no UI in this file: model, streams, `pushNotification`, `markNotificationRead`) |
| `lib/core/routing/app_router.dart` | 781 | 60–150 and 505–781 (the `/admin` route and its loading / error wrappers) |
| `lib/features/admin/admin_notify_matrix.dart` | 452 | 1–452 (the "My notifications" dialog the bell opens, 292–452, is where the notification-preferences UI lives; the owner's "Notification events" dialog, 36–290, was added on verification) |
| `lib/features/admin/firestore_health.dart` | 145 | 1–145 (banner the shell mounts above the top bar) |

Followed into, to learn what actions do: `admin_providers.dart` (auth and staff providers 18–96, `sendFollowUpReminders` 915–955), `lib/data/models/permissions.dart` (`staffCan` 458–471, department defaults 328–432), `lib/data/models/cms_models.dart` (Department 5–29), `lib/data/models/notify_events.dart` (groups, `notifyChannelLive`), `lib/core/design/console_palette.dart` (brightness 213–238), `lib/core/theme/app_theme.dart` (console theme 168–330), `widgets/admin_ui.dart` (`dialogWidth` 566, `runGuarded` 747), `firestore.rules` (26–48, 563–584, 1007–1073), `docker/nginx.conf` (461–475), tests `admin_menu_drawer_test.dart`, `admin_redesign_golden_test.dart`, `console_states_test.dart`.

## Screen inventory

### G01-S1 "Opening the MavensFly console…"
- **Where:** `lib/core/routing/app_router.dart:99` (the `loading:` widget of the `/admin` route).
- **Reached from:** typing or bookmarking `/admin`; shown while the console code downloads.
- **Who:** anyone (public route). **Purpose:** placeholder during the code download.
- **Primary action:** none.
- **Data shown:** a blue spinner and the text `'Opening the MavensFly console…'` in the theme's plain text style (no explicit `AppType` style).
- **Actions:** none.
- **Loading:** this is the loading state. **Empty:** n/a. **Error:** goes to S2.
- **Feedback / destructive:** n/a. **Forms:** none.
- **Narrow:** fine (centred column).
- **Design system:** older (`AppColors.paper`, `AppColors.gold500`).

### G01-S2 "The console failed to load"
- **Where:** `app_router.dart:634` (`_DeferredLoadError`), title set at `:113`.
- **Reached from:** the code download failing. **Who:** anyone.
- **Purpose:** say the download failed and offer a retry.
- **Primary action:** `'Try again'` (refresh icon) — calls the library load again; no navigation.
- **Data shown:** cloud-off icon, `'The console failed to load'`, then the raw error object (`Text('$error')`, `:656`).
- **Loading / Empty:** n/a. **Error:** this is the error state; text is raw.
- **Feedback:** none while retrying (screen flips back to S1).
- **Narrow:** fine (max width 420). **Design system:** older.

### G01-S3 "The console failed to render"
- **Where:** `app_router.dart:695` (`_AdminErrorBoundary`).
- **Reached from:** any widget under `/admin` throwing while it draws. **Who:** anyone on `/admin`.
- **Purpose:** replace Flutter's grey box with something readable.
- **Primary action:** `'Try again'` — clears the error and rebuilds the same screen.
- **Data shown:** error icon, `'The console failed to render'`, the exception text (selectable), a 200px scrolling box with the stack trace in 11px monospace (`:763`).
- **Actions:** `'Try again'` only. No "go to Dashboard", no sign out.
- **Error:** raw. **Feedback:** none.
- **Narrow:** max width 640, padded 24; the stack trace lines wrap heavily on a phone. Risky.
- **Design system:** older; one raw `TextStyle(fontSize: 11, fontFamily: 'monospace')`.

### G01-S4 "Connecting to the backend…" / "Could not reach the backend"
- **Where:** `lib/features/admin/admin_screen.dart:63` (`_Connecting`).
- **Reached from:** `/admin` when the database connection is not ready at start-up. **Who:** anyone.
- **Purpose:** wait for the connection, retry automatically, then offer a manual retry.
- **Primary action:** `'Try again'` (only in the failed state).
- **Data shown — connecting:** spinner, `'Connecting to the backend…'`, `'This can take a few seconds on a slow connection. The console opens by itself as soon as it is ready — nothing is wrong yet.'`
- **Data shown — failed:** cloud-off icon, `'Could not reach the backend'`, `'Tried N time(s). Your sign-in and your data are unaffected — this is a connection problem between this browser and the server.'`
- **Third variant:** `'This build has no backend configured.'` (`:101`) — a mis-built copy only.
- **Loading:** spinner with explanation. **Error:** explained, with retry.
- **Feedback:** repaints by itself when the connection comes up.
- **Narrow:** fine (max 420). **Design system:** older (`AppType`, `AppColors`, `AppSpace`).

### G01-S5 Session check (bare spinner) / "Auth error: …"
- **Where:** `admin_screen.dart:50`–`53`.
- **Reached from:** `/admin` while Firebase restores a saved sign-in. **Who:** anyone.
- **Purpose:** hold the screen until it is known whether somebody is signed in.
- **Primary action:** none.
- **Data shown:** a centred spinner and nothing else; on failure the single line `'Auth error: $e'`.
- **Loading:** spinner, no words. **Error:** raw, no retry, no way out.
- **Narrow:** fine. **Design system:** none (Material defaults).

### G01-S6 "Sign in"
- **Where:** `admin_screen.dart:158` (`_AdminLogin`).
- **Reached from:** `/admin` with nobody signed in; after any `'Sign out'`.
- **Who:** anyone can see the page; only accounts created in User Management can sign in.
- **Purpose:** staff enter work email and password.
- **Primary action:** `'Sign in'` (navy filled button, lock icon, 52px tall).
- **Data shown:** on phones the logo; `'Sign in'`; `'MavensFly staff and department console.'`; footnote `'Accounts are created by an administrator. There is no public sign-up — if you need access, contact your department admin or the CEO office.'`
- **Actions:**
  - `'Sign in'` — `FirebaseAuth.signInWithEmailAndPassword` (`:230`). Disabled with an in-button spinner while busy.
  - Eye icon, tooltip `'Show password'` / `'Hide password'`.
  - `'Forgot password?'` — `sendPasswordResetEmail` (`:249`); needs the email typed first.
  - Enter in either field submits.
- **Loading:** in-button spinner; fields disabled.
- **Error:** a red alert box under the fields. Nine Firebase codes map to six written messages (`:190`–`:210`), e.g. `'Email or password is incorrect. If your account was just created, use “Forgot password?” below to set your own.'`, `'This account has been suspended. Contact the CEO office.'`, `'Too many attempts from this device. …'`, `'Could not reach the server. …'`. Anything else shows Firebase's own text (`:212`) or the raw exception (`:235`).
- **Feedback:** reset request answers with a snackbar: `'If an account exists for <email>, a reset link is on its way. Check the spam folder too.'`
- **Destructive:** none.
- **Forms:** two fields, labels above the inputs rendered in capitals (`'WORK EMAIL'`, `'PASSWORD'`, 10.5px). No required marks, no check before sending. `'Forgot password?'` with no email shows `'Enter your email above, then tap "Forgot password".'`
- **Narrow:** below 940px the left panel is dropped and the form scrolls; max width 380, side padding 32. Fine at 390px.
- **Design system:** older (`AppColors` static light palette; dark mode never applies here).

### G01-S7 "STAFF PORTAL" panel
- **Where:** `admin_screen.dart:512` (`_OpsPanel`). **Reached from:** left side of S6 at 940px and wider.
- **Purpose:** brand panel with a clock.
- **Primary action:** none.
- **Data shown:** white logo; `'STAFF PORTAL'`; `'The desk behind every journey.'`; three lines with icons — `'Passenger & passport files'`, `'Invoices, payments and ledgers'`, `'Live fares and seat blocks'`; clock `HH:MM` `'PKT'`; `'Lahore, Pakistan · UTC+5'`. The clock ticks every 30 seconds and is computed as UTC+5, not from the device time zone.
- **States:** none. **Narrow:** not shown.
- **Design system:** older (`AppColors.inkGradient`, `GeometricPattern`, `BrandLogo`).

### G01-S8 "Set your own password"
- **Where:** `admin_screen.dart:623` (`_ForcePasswordChange`).
- **Reached from:** automatic after sign-in when the staff record has `mustChangePassword` (`:45`).
- **Who:** signed-in staff with that flag. The two owner addresses never see it.
- **Purpose:** replace the temporary password before the console opens.
- **Primary action:** `'Save & Continue'` (reads `'Saving…'` while busy).
- **Data shown:** key icon; `'Set your own password'`; `'You signed in with a temporary password. Choose your own secure password to continue.'`
- **Actions:**
  - `'Save & Continue'` — `currentUser.updatePassword` (`:661`), then Firestore `staff/<email>` set `{mustChangePassword: false}` (`:663`).
  - `'Sign out'` — `FirebaseAuth.signOut`.
- **Loading:** label changes to `'Saving…'`; the button stays clickable (`onPressed: _busy ? () {} : _change`).
- **Error:** loose red text: `'Use at least 8 characters.'`, `'Passwords do not match.'`, `'Session expired — sign out and back in, then set your new password.'`, otherwise Firebase's own text. A failure of the Firestore write is not caught (`:666` catches `FirebaseAuthException` only) — silent.
- **Feedback:** on success the console simply opens. No "password changed" message.
- **Forms:** two password fields with placeholder text only (`'New password (8+ characters)'`, `'Confirm new password'`), no labels, no show/hide, checks run on submit.
- **Narrow:** card max 440 with 16px outer padding; fine.
- **Design system:** older, and different from S6 (card on navy gradient, `GoldButton`).

### G01-S9 "Checking your access…"
- **Where:** `admin_dashboard.dart:374`. **Reached from:** automatic after sign-in.
- **Purpose:** wait for the staff record. **Primary action:** none.
- **Data shown:** 28px spinner and `'Checking your access…'` in the theme's plain text style.
- **Loading:** spinner. **Narrow:** fine. **Design system:** none (Material default text).

### G01-S10 "Could not check your access"
- **Where:** `admin_dashboard.dart:394`. **Reached from:** the staff-record read failing after five attempts (`admin_providers.dart:74`–`96`).
- **Purpose:** say the check failed and offer a retry.
- **Primary action:** `'Try again'` — re-runs the staff-record read.
- **Data shown:** cloud-off icon; `'Could not check your access'`; `'This is a connection problem, not a permission one — your access is unchanged. <raw error>'` (`:412`–`:414`).
- **Actions:** `'Try again'` only. No sign out (see P38): a reload restores the same session and the same card.
- **Error:** raw text appended; the fixed sentence is wrong when the cause is a refusal (see P1).
- **Narrow:** card max 440; fine. **Design system:** mixed (`cc.gold600` icon, `AppType`, Material `Card`).

### G01-S11 "Awaiting access"
- **Where:** `admin_dashboard.dart:432`. **Reached from:** signed in, but no enabled staff record.
- **Purpose:** tell the person they have no access and whom to ask.
- **Primary action:** `'Sign out'`.
- **Data shown:** hourglass icon; `'Awaiting access'`; `'Your account exists but hasn't been assigned a department yet. Ask the Super Admin to add "<email>" under Staff.'`
- **Actions:** `'Sign out'` (outlined). The card updates by itself when the record appears.
- **Narrow:** card max 440; fine. **Design system:** mixed.

### G01-S12 Console frame
- **Where:** `admin_dashboard.dart:253` (`AdminDashboard`), layout at `:527`.
- **Reached from:** automatic for enabled staff. **Who:** enabled staff; sections filtered per person.
- **Purpose:** host the rail, the top bar and the selected section.
- **Primary action:** none of its own.
- **Layout:** `[rail | (health banner, top bar, divider, section)]`. Rail inline at 980px and wider (`:488`), drawer below.
- **Navigation model:** one integer (`_index`, `:297`) into the person's visible list. No per-section address. Two in-memory trails (`_back`, `_forward`, `:267`) for the top bar's arrows.
- **Side effect on load:** first time the lead list loads, `sendFollowUpReminders` runs (`:352`).
- **Loading / Empty / Error:** each section supplies its own; the frame has none.
- **Destructive:** switching section discards the previous section's state without asking.
- **Narrow:** frame itself adapts (drawer); the top bar does not (S17).
- **Design system:** mixed (`cc.paper`, console theme wrapper for dark mode).

### G01-S13 "CONSOLE" navigation rail (expanded, 248px)
- **Where:** `widgets/admin_sidebar.dart:34`; entries defined at `admin_dashboard.dart:115`–`251` and `:479`.
- **Reached from:** always visible at 980px and wider.
- **Purpose:** list every section the person may open.
- **Primary action:** none (navigation).
- **Data shown:** white logo with `'CONSOLE'` under it; group headings `'OPERATIONS'`, `'ACCOUNTING'`, `'MANAGE'` (11px capitals); one 44px row per section (icon + label, 13.5px); the signed-in card (S16); `'Collapse'`.
- **Actions:** click a row — selects that section (`_go`, `:270`). Active row: blue gradient fill, white bold text, shadow. Hover: faint white tint.
- **Empty:** a group with no visible entries is skipped entirely.
- **Narrow:** not shown inline below 980px (see S15).
- **Design system:** mixed — written in the 30 Oct "Mavens Live" redesign but uses `AppColors` nav tokens, `Colors.white` with alpha (16 uses) and 3 raw `Color(0x…)` literals; no `AdminColors`.

**The 37 entries, in the order staff see them, with each gate** (predicates at `admin_dashboard.dart:76`–`113`):

| # | Label (exact) | Group | Gate | Line | Departments that see it by default |
|---|---|---|---|---|---|
| 1 | Dashboard | OPERATIONS | `_any` — every enabled staff member | 116 | all |
| 2 | Quotations | OPERATIONS | `_any` — owner order 2026-10-30 | 479 | all |
| 3 | Leads & CRM | OPERATIONS | `_perm('crm.view')` | 119 | Accounts, Sales, Umrah, Tours, Visa, Hotels, Transport, Ticketing, Group Tickets, Digital Marketing |
| 4 | CRM Insights | OPERATIONS | `_perm('crm.insights')` | 122 | Sales, Digital Marketing |
| 5 | Booking CRM | OPERATIONS | `_perm('bookings.view')` | 128 | Sales, Umrah, Tours, Visa, Hotels, Transport, Ticketing, Group Tickets |
| 6 | Marketing Pages | OPERATIONS | `_perm('marketing.view')` | 131 | Digital Marketing |
| 7 | Google Sheets | OPERATIONS | `_perm('sheets.view')` | 136 | none by default |
| 8 | Invoices & Receipts | OPERATIONS | `_perm('invoices.view')` | 148 | Accounts, Sales, Umrah, Tours, Visa, Hotels, Ticketing, Group Tickets |
| 9 | Packages & Services | OPERATIONS | `_perm('packages.view')` | 151 | Sales, Umrah, Tours, Visa, Hotels, Transport |
| 10 | Group Tickets | OPERATIONS | `_perm('groupTickets.view')` | 154 | Sales, Ticketing, Group Tickets |
| 11 | Services & Rates | OPERATIONS | `_serviceDepts` — department is Visa, Hotels, Ticketing or Transport, or owner | 157 | Visa, Hotels, Ticketing, Transport |
| 12 | Visas | OPERATIONS | `_visaDept` — department is Visa, or owner | 160 | Visa |
| 13 | Procurement Desk | OPERATIONS | `_perm('procurement.view')` | 163 | Hotels, Transport, Ticketing |
| 14 | Finance Dashboard | ACCOUNTING | `_accountsDept` — owner, or department Accounts AND `accounts.view` | 167 | Accounts |
| 15 | Chart of Accounts | ACCOUNTING | `_accountsDept` | 170 | Accounts |
| 16 | Journal Entry | ACCOUNTING | `_accountsDept` | 173 | Accounts |
| 17 | Bank Reconciliation | ACCOUNTING | `_accountsDept` | 176 | Accounts |
| 18 | Customers | ACCOUNTING | `_accountsDept` | 184 | Accounts |
| 19 | Vendors | ACCOUNTING | `_accountsDept` | 187 | Accounts |
| 20 | Statements | ACCOUNTING | `_accountsDept` | 190 | Accounts |
| 21 | Posting Center | ACCOUNTING | `_accountsDept` | 193 | Accounts |
| 22 | Vouchers | ACCOUNTING | `_accountsDept` | 201 | Accounts |
| 23 | Bank & Cash | ACCOUNTING | `_accountsDept` | 204 | Accounts |
| 24 | File Costing | ACCOUNTING | `_accountsDept` | 207 | Accounts |
| 25 | Service Costing | ACCOUNTING | `_accountsDept` | 210 | Accounts |
| 26 | Reports & Statements | ACCOUNTING | `_accountsDept` | 213 | Accounts |
| 27 | Tax & Charges | ACCOUNTING | `_accountsDept` | 216 | Accounts |
| 28 | Document Branding | ACCOUNTING | `_accountsDept` | 219 | Accounts |
| 29 | Finance Users | ACCOUNTING | `_accountsDept` | 222 | Accounts |
| 30 | Website Content | MANAGE | `_perm('content.edit')` | 230 | Digital Marketing |
| 31 | User Management | MANAGE | `_userAdmins` — owner, or `staffCan('users.view')` | 232 | HR |
| 32 | WhatsApp Templates | MANAGE | `_superOnly` — the two owner emails | 234 | owner only |
| 33 | Vendor WA Templates | MANAGE | `_perm('procurement.manage')` | 237 | Hotels, Transport |
| 34 | Twilio / WhatsApp Setup | MANAGE | `_superOnly` | 240 | owner only |
| 35 | Email & AI Setup | MANAGE | `_superOnly` | 243 | owner only |
| 36 | System Logs | MANAGE | `_superOnly` | 246 | owner only |
| 37 | Settings | MANAGE | `_superOnly` | 249 | owner only |

How `_perm` resolves (`permissions.dart:458`): the owner and anyone with the System Admin role hold every key; an account with a saved permission map is checked against that map; otherwise the department defaults apply. The last column is computed from those defaults; a person's own permission map overrides it. An HR login by default sees three rows: Dashboard, Quotations, User Management.

`widgets/admin_nav_config.dart` holds a second copy of this list (`kAdminNavItems`, 37 items). The dashboard does not use it — it builds its own items (`admin_dashboard.dart:503`) with an empty `permissionKey` — and the copy has drifted: it puts Quotations after Procurement Desk. Only the golden tests read it.

### G01-S14 Collapsed icon rail and "Collapse" toggle
- **Where:** `admin_sidebar.dart:385` (`_CollapseToggle`), rail mode at `:71`.
- **Reached from:** `'Collapse'` row at the foot of the rail (chevron-left + word). Desktop only.
- **Purpose:** shrink the rail to 72px.
- **Primary action:** `'Collapse'`; when collapsed, a bare chevron-right with no label and no tooltip.
- **Data shown (collapsed):** logo mark, icons only, thin dividers between groups; no group headings, no signed-in card.
- **Actions:** each icon has a styled tooltip with the section name (300ms delay).
- **Feedback:** rail resizes at once. The choice is not saved (`_navCollapsed`, `admin_dashboard.dart:298`).
- **Narrow:** n/a (drawer is always expanded). **Design system:** mixed.

### G01-S15 Navigation drawer (below 980px)
- **Where:** `admin_dashboard.dart:530` (`Drawer(width: 264, …)`).
- **Reached from:** menu icon in the top bar, tooltip `'Open navigation'`.
- **Purpose:** the same rail as a slide-in drawer.
- **Primary action:** none.
- **Data shown:** same as S13 without the `'Collapse'` row; signed-in card included.
- **Actions:** tap a row — selects and closes the drawer. Tap outside or swipe to close. No close button, no sign out inside it.
- **Narrow:** 264px of a 390px screen; fine.
- **Pinned by:** `test/admin_menu_drawer_test.dart` (opens via `_scaffoldKey`).

### G01-S16 Signed-in person card
- **Where:** `admin_sidebar.dart:315` (`_UserCard`). **Reached from:** foot of the expanded rail / drawer.
- **Purpose:** show who is signed in.
- **Data shown:** circle with the first letter; name (or the part of the email before @); role in 9px capitals — `'CEO · SUPER ADMIN'` for the owner, otherwise the department label, e.g. `'SALES DEPARTMENT'`.
- **Actions:** none (by design it is not tappable).
- **Narrow:** fine. **Design system:** mixed.

### G01-S17 Top bar
- **Where:** `widgets/admin_topbar.dart:32`; wired at `admin_dashboard.dart:542`.
- **Purpose:** say where you are; hold console-wide controls. 52px tall.
- **Primary action:** none.
- **Data shown, left to right:** menu icon (below 980px); back arrow; forward arrow; group word, e.g. `'OPERATIONS'` (9px) + small chevron (above 760px only); section title (15px bold, ellipsis); date pill, e.g. `'Thu, 3 Dec 2026'` (9px, above 760px only); bell with red count; divider; moon/sun; shop-front; divider; account chip.
- **Actions:**
  - Menu — tooltip `'Open navigation'` — opens S15.
  - Back — tooltip `'Back'` / `'Nothing to go back to'` — previous section in this session's trail.
  - Forward — tooltip `'Forward'` / `'Nothing ahead'`.
  - Group word — no tooltip — jumps to the first visible section of that group (`admin_dashboard.dart:554`).
  - Bell — tooltip `'Notifications'` / `'N unread notifications'` — opens S19.
  - Moon/sun — tooltip `'Switch to dark'` / `'Switch to light'` — `setConsoleBrightness`, saved in the browser.
  - Shop-front — tooltip `'View website'` — `context.go('/')`.
  - Account chip — tooltip `'Account'` — opens S18.
- **Feedback:** immediate. **Destructive:** `'View website'` leaves the console in the same tab without asking.
- **Narrow (390px):** fixed widths on a phone browser — padding 24 + menu 48 + back 40 + forward 40 + gap 4 + bell 48 + divider 13 + dark 48 + website 48 + divider 13 + gap 4 + account chip 50 = 380px. The title (`Flexible`, `:134`) and the `Spacer` (`:162`) split the last 10px. On a desktop browser narrowed to 390px the buttons are 8px smaller each and the title gets about 30px. Either way the title is unreadable; at 360px the row overflows. **Breaks.**
- **Tablet and small laptop (761–1,180px):** the title is a `Flexible` beside a `Spacer`, so it gets at most half of the leftover width. On the 1280px reference render everything else needs about 690px (738px with the menu button). The title therefore gets about 15px at 768px, 20–45px at 980–1,024px (the rail takes 248px from 980px) and at most about 120px anywhere up to about 1,180px (P39).
- **Design system:** mixed — `cc` palette (25 uses), `AppType`, one raw shadow colour `Color(0x0F004577)`, one raw `TextStyle` (the badge).

### G01-S18 Account menu
- **Where:** `admin_topbar.dart:261` (`_AccountMenu`, a `PopupMenuButton`).
- **Reached from:** the account chip (avatar; plus name, role and a small chevron above 760px).
- **Purpose:** identity and sign out.
- **Primary action:** `'Sign out'` (red).
- **Data shown:** disabled header with display name and email.
- **Actions:** `'View website'` (same as the top-bar icon); `'Sign out'` — `FirebaseAuth.signOut` at once.
- **Destructive:** sign out does not confirm and does not check for unsaved work.
- **Missing:** change password, my notifications, my access.
- **Narrow:** standard popup; fine. **Design system:** older (`cc`, `AppType`).

### G01-S19 "Notifications" (dialog)
- **Where:** `admin_dashboard.dart:589` (`_NotificationCentre`), opened by `_openNotifications` at `:581`.
- **Reached from:** the bell.
- **Who:** every enabled staff member. Which alerts: owner and System Admin role see all; others see alerts addressed to them, to their department, or to nobody (`notifications.dart:76`, `:124`–`:156`).
- **Purpose:** read recent alerts and mark them read.
- **Primary action:** `'Mark all read'` (text button in the title row; disabled when nothing is unread).
- **Data shown per row:** icon by group; title (bold if unread); a pill `'URGENT'` or `'HIGH'` only on unread loud alerts; second line in 10.5px = message · department · date-time · `'tap to open'`, two lines maximum; a small blue dot if unread.
- **Actions:**
  - Sliders icon — tooltip `'What I get notified about'` — closes this dialog and opens S20.
  - `'Mark all read'` — one Firestore `notifications/<id>` update per unread alert (`readBy` arrayUnion), not awaited; closes the dialog.
  - Chip `'Unread'` / `'Unread (n)'` — filter.
  - One chip per group present, alphabetical: `'Bookings'`, `'General'`, `'Leads'`, `'Money'`, `'Procurement'`, `'System'`, `'Work'` — filter, one at a time.
  - Tap a row — marks it read; if it is about a confirmed booking, closes the dialog and opens the booking detail (`showBookingDetail`). Other alert types do nothing more.
  - `'Close'`.
- **Loading:** none — while the list loads it is treated as empty (`admin_dashboard.dart:493`).
- **Empty:** `'Nothing yet — leads, bookings, deadlines, payments and imports appear here.'`; with a filter: `'Nothing matches that filter.'` Plain grey text.
- **Error:** silent — a failed read also shows the empty text; failed mark-read writes show nothing.
- **Feedback:** none inside the dialog; it shows the list as it was when opened (`:585`).
- **Narrow:** content `dialogWidth(context, 520)` × 520 high. At 390px the dialog is about 310 wide; the title row has to fit `'Notifications'`, a 48px icon and `'Mark all read'` in about 262px — the title wraps. Chips scroll sideways. Risky.
- **Design system:** older (Material `AlertDialog`, `ListTile`, `FilterChip`; `cc` colours; `StatusPill`).

### G01-S20 "My notifications" (dialog)
- **Where:** `lib/features/admin/admin_notify_matrix.dart:299` (`_MyNotifyDialog`), opened by `showMyNotifications` at `:294`.
- **Reached from:** the sliders icon in S19. Not reachable from the account menu.
- **Who:** every enabled staff member; writes only their own record.
- **Purpose:** switch off WhatsApp or push alerts per event for yourself.
- **Primary action:** `'Save'`.
- **Data shown:** `'Switch off what you do not want. You cannot switch on a channel the admin has disabled — those are shown greyed.'`; a status line — `'WhatsApp goes to <number> (verified).'` or `'Your mobile number is not verified, so you will receive no WhatsApp at all. Ask an admin to verify it under User Management.'`; then every event grouped under `'LEADS'`, `'PROCUREMENT'`, `'BOOKINGS'`, `'WORK'`, `'MONEY'`, `'SYSTEM'` with two tick boxes per row labelled `'WhatsApp'` and `'Push'` (10.5px).
- **Actions:** tick boxes (greyed when the admin has the channel off); `'Close'`; `'Save'` — Firestore `staff/<email>` set `{notify: {events: …}}` merge (`:429`) through `runGuarded`.
- **Loading:** none (boxes show defaults until the saved choices arrive, then switch).
- **Error:** red snackbar `'Your account could not save its own preferences.'` or `'Failed: <raw error>'`.
- **Feedback:** snackbar `'Saved.'`; the dialog closes either way (`:436`).
- **Forms:** no validation needed. No "unsaved changes" check on `'Close'`.
- **Narrow:** `dialogWidth(context, 620)`, height 70% of the screen; each row has two fixed 92px cells (`:398`), leaving under 80px for the event name on a phone. Risky.
- **Design system:** older.

### G01-S21 "Cannot reach the database" banner
- **Where:** `lib/features/admin/firestore_health.dart:44`; mounted at `admin_dashboard.dart:541`.
- **Reached from:** automatic after three failed write probes, two minutes apart.
- **Purpose:** warn that saves from this tab may not be stored.
- **Primary action:** `'Reload now'` — reloads the page.
- **Data shown:** red bar, cloud-off icon, `'Cannot reach the database — this tab has failed to write for several minutes, so anything you save may not be stored. Check your connection, then retry.'`
- **Feedback:** clears by itself on the first good probe. **Destructive:** `'Reload now'` does not ask, and a reload returns to Dashboard.
- **Narrow:** text is `Expanded` beside the button; wraps to several lines at 390px. Risky.
- **Design system:** older (`cc.error`, `cc.onAccent`).

### G01-S22 Layout helpers
- **Where:** `widgets/admin_responsive.dart:47` (`AdaptiveRow`), `:107` (`DualPane`), `:154` (`ResponsivePage`), `:190` (`MoneyText`), breakpoints at `:24`.
- **Used from:** other sections (not opened by staff).
- **What they do:** `AdaptiveRow` turns a row into a column below 640px; `DualPane` stacks a 250px side pane above the main pane below 640px (side capped at 220px high); `ResponsivePage` pads 32 / 24 / 16px and caps width at 1440; `MoneyText` right-aligns figures with tabular digits.
- **Note:** the shell itself does not use them and uses four other breakpoints: 760 (top bar), 940 (sign-in), 980 (rail / drawer), plus 640 and 420 here.
- **Design system:** older (`AppSpace`, `AppType`, `cc`).

### G01-S23 "Notification events" (dialog) [added on verification]
- **Where:** `lib/features/admin/admin_notify_matrix.dart:41` (`_NotifyMatrixDialog`), opened by `showNotifyMatrix` at `:36`.
- **Reached from:** Settings, notifications card, button `'Event & channel matrix'` (`admin_settings.dart:577`). Not reachable from the bell. The Settings group may describe it again; it is recorded here because it is the other half of S20 and no other group file covers this file.
- **Who:** the owner in practice (Settings is `_superOnly`; the save is refused for anyone else with `'Changing notification policy needs settings permission.'`).
- **Purpose:** decide per event whether it notifies at all, how loud it is, and which channels it may use. Staff can only narrow this for themselves in S20.
- **Primary action:** `'Save'` (filled, save icon) — `saveSettings('notifications', {events})` = Firestore `settings/notifications` merge (`:281`, `admin_providers.dart:1889`).
- **Data shown:** title `'Notification events'`; `'What the business notifies about, and on which channel. Staff can switch a channel off for themselves — never back on.'`; a close cross (no tooltip); when WhatsApp or Push is switched off globally, an amber line `'WhatsApp and Push are switched off for everything in the settings card above. These ticks will take effect when it is switched back on.'`; then 36 events under `'LEADS'`, `'PROCUREMENT'`, `'BOOKINGS'`, `'WORK'`, `'MONEY'`, `'SYSTEM'`. Each row: event name; a 10.5px line with who is told (`'The person it is assigned to'`, `'The owning department'`, `'Accounts & Finance'`, `'The owner only'`) and a note; a priority box listing `urgent`, `high`, `normal`, `low` in lower case; four tick boxes labelled `'In-app'`, `'WhatsApp'`, `'Push'`, `'Email'` (9.5px; In-app always ticked and locked); a switch labelled `'On'`. Footer: `'N event(s) overridden. Anything not touched follows the built-in default, so a future change to that default still reaches you.'`
- **Actions:** priority box, tick boxes, `'On'` switch (all local until saved); `'Reset all to defaults'` (clears the local changes, no confirmation, nothing is written until Save); `'Save'`; close cross (discards unsaved changes without asking).
- **Loading:** none — rows show the built-in defaults until the saved settings arrive.
- **Error:** red snackbar, the fixed "needs settings permission" sentence or `'Failed: <raw error>'`.
- **Feedback:** snackbar `'Saved. It applies to the next notification sent, including any still queued.'`; the dialog stays open.
- **Destructive:** `'Reset all to defaults'` and the close cross do not confirm.
- **Narrow:** `dialogWidth(context, 900)`, 86% of the screen height. Each row has 470px of fixed cells (108 + 4×70 + 74 + 8) in a `Row` that cannot wrap; at 390px about 286px is available. **Breaks** (P44).
- **Design system:** older (`cc`, `AppType`, `AdminPanel`, Material `Dialog`, `DropdownButtonFormField`, `Checkbox`, `Switch`).

## UX problems

| ID | Sev. | Category | Screen | Where | Quoted | What a new staff member experiences | Fix |
|---|---|---|---|---|---|---|---|
| G01-P1 | blocker | error-state | S10 | `admin_dashboard.dart:412` | `'This is a connection problem, not a permission '` | (corrected: no "Sign out" on the card and the creation flow added) A new staff member who signs in with the temporary password is told 'Could not check your access … This is a connection problem, not a permission one', followed by a raw '[cloud_firestore/permission-denied]' line. By the code this is a permission refusal: firestore.rules:26-48 lets an account read its staff record only when its email is verified, and accounts made in User Management (admin_staff.dart:33-40, 860) start unverified; the 'User created' dialog only tells the admin to share the temporary password. 'Try again' repeats the same refusal for ever, and the card has no 'Sign out' (see G01-P38), so the person cannot get back to the sign-in page, which is the only place 'Forgot password?' lives. The one written hint ('If your account was just created, use “Forgot password?” below', admin_screen.dart:194-195) is shown only after a failed sign-in, not after a successful one. The API gateway turns the same account away and tells it to sign in with Google (server/app.js:740-743), a button the console does not have. Read from code and rules, not run live; confirm once with a freshly created account. | Detect an unverified address after sign-in and show a 'Confirm your email' step (send link, 'I have confirmed', 'Sign out'); keep the connection wording only for real connection failures. |
| G01-P2 | major | error-state | S8 | `admin_screen.dart:666` | `} on FirebaseAuthException catch (e) {` | (severity corrected: was blocker) The new password is saved first, then the staff record is updated (lines 661-665). Only FirebaseAuthException is caught: a refused or failed staff-record write is a different error type, so no message is set and nothing tells the person that the password has already changed. Rated major, not blocker: firestore.rules:1069-1072 explicitly lets a verified account clear its own mustChangePassword, so this needs a dropped connection or a rules change to happen, and pressing the button again repeats both steps. | Catch every failure, say which half worked ('Password changed. Could not finish setup. Try again'), and retry only the staff-record update. |
| G01-P3 | major | feedback | S19 | `admin_dashboard.dart:585` | `builder: (context) => _NotificationCentre(me: me, items: items),` | The dialog is handed a copy of the list as it was when the bell was pressed. Tapping a lead or payment alert marks it read on the server but the row stays bold with its dot and 'Unread (n)' does not change until the dialog is closed and reopened; alerts that arrive while it is open never appear. | Make the notification panel read the live list so a tapped row dims at once and new alerts slide in. |
| G01-P4 | major | navigation-dead-end | S19 | `admin_dashboard.dart:781` | `const prefix = 'confirmedBookings/';` | Only booking alerts open anything ('tap to open'). 'Follow-up due: <lead>', new lead, payment, invoice and import alerts are text only: the person reads the alert, closes the dialog and goes hunting for the record in the right section. | Give every alert type that has a record a destination (lead, invoice, payment, procurement request) and show a clear 'Open' affordance on those rows. |
| G01-P5 | minor | error-state | S19 | `admin_dashboard.dart:637` | `markNotificationRead(n.id, me.email);` | (severity corrected: was major) 'Mark all read' fires one write per alert without waiting and closes the dialog straight away; a tap on a row does the same. If a write fails nothing is shown and the red count on the bell simply stays. Rated minor: the rules allow every staff member this exact update (firestore.rules:575-577), so a failure needs a lost connection. | Wait for the writes, dim the rows in place, and show a short message if some could not be marked. |
| G01-P6 | major | navigation-dead-end | S12 | `admin_dashboard.dart:297` | `int _index = 0;` | (fix corrected: server serves only the exact path /admin) The open section lives only in memory. The address bar always reads /admin, so refreshing the page, a browser crash or reopening the tab drops the person back on Dashboard; a section cannot be bookmarked or sent to a colleague; the browser's Back button leaves the console altogether. The browser tab title never changes either (main.dart:106). | Give each section its own address and set the tab title to the section name, so refresh, bookmarks, links and browser Back all work. Constraint: the server hands the app only to the exact path /admin (docker/nginx.conf:168-171, map $mf_spa_fallback, gated by check_spa_fallback.mjs); /admin/vouchers gets the server's 404 today. A sub-path needs a server-config change outside the UI layer; a query or fragment on /admin (for example /admin?s=vouchers) works with today's server. |
| G01-P7 | major | other | S12 | `admin_dashboard.dart:569` | `Expanded(child: visible[index].builder()),` | (corrected: sections with their own draft keep it) Clicking any sidebar entry, the breadcrumb group, Back or Forward swaps the section immediately: the frame builds a fresh copy of the section each time (no IndexedStack or keep-alive). Filters, scroll position, an open record or a half-typed form in the previous section are gone with no warning unless that section keeps its own draft (the quotation builder autosaves, lib/features/admin/quotation/quotation_draft_store.dart), and the console's own Back button returns to the section's first view, not to where the person was. | Keep each section alive while the console is open and ask 'Leave without saving?' when a form has unsaved changes. |
| G01-P8 | major | responsive | S17 | `admin_topbar.dart:162` | `const Spacer(),` | (corrected: widths itemised) On a 390px phone the fixed controls (padding 24, menu 48, back 40, forward 40, bell 48, dark mode 48, View website 48, account chip 50, two 13px dividers, two 4px gaps) add up to 380px. The section title is a Flexible next to a Spacer, so it can take at most half of what is left: 5px. It shows as nothing or a lone '…'. The group crumb and date are already hidden at 760px and below, so with the drawer closed a phone user has no page name at all; at 360px the row overflows and the account chip is cut off. Arithmetic from the widget sizes; not run on a phone. | On phones show only menu, title and bell; move back/forward, dark mode and View website into the drawer or account menu. |
| G01-P9 | major | navigation-dead-end | S17 | `admin_dashboard.dart:565` | `onViewWebsite: () => context.go('/'),` | 'View website' (shop-front icon in the top bar, and again in the account menu) replaces the console in the same tab with the old Flutter storefront that still lives inside this app, not the live site at mavensflytravel.com. Unsaved console work is gone, and a refresh there bounces back to /admin (docker/nginx.conf:470-472). | Open https://mavensflytravel.com in a new browser tab, offer it once (account menu only), and keep the console where it was. |
| G01-P10 | major | status-clarity | S11 | `admin_dashboard.dart:450` | `'Your account exists but hasn\'t been assigned a '` | A switched-off account cannot reach the 'Awaiting access' card: by the database rules (firestore.rules:1007-1008, isStaff() at :20-24) it may not read its own staff record, so it gets the 'Could not check your access … This is a connection problem' card (G01-P1) instead; admin_providers.dart:84 would show 'Awaiting access' only if that read succeeded. A brand-new account that can read its record sees 'Awaiting access', which sends it to 'Staff', a section that does not exist; it is called 'User Management'. (corrected after the consolidated audit's check: was 'a suspended person is told they haven't been assigned a department yet') | Separate 'No access yet' from 'Account suspended', and name 'User Management' exactly. |
| G01-P11 | major | hierarchy | S13 | `admin_dashboard.dart:115` | `final _sections = <_Section>[` | The owner sees 37 entries in one long scrolling list; an accountant sees 16 look-alike rows under ACCOUNTING. There is no search, no folding of groups, no favourites and no recent list. A rail search existed until the 30 Oct 2026 redesign removed it (test/console_states_test.dart:181-188). | Fewer, foldable groups in plain words, a search / jump box at the top of the rail, and pinned or recent sections. |
| G01-P12 | major | label-jargon | S13 | `admin_dashboard.dart:128` | `_Section(Icons.event_available_outlined, 'Booking CRM',` | Several sidebar names are system words a travel agent would not use: 'Booking CRM', 'Leads & CRM', 'CRM Insights', 'Procurement Desk' (drawn with a hotel icon), 'Posting Center', 'Vendor WA Templates', 'Twilio / WhatsApp Setup', 'Email & AI Setup', 'System Logs'. The three group headings are shouted in capitals: 'OPERATIONS', 'ACCOUNTING', 'MANAGE'. | Rename in business language (for example 'Bookings', 'Enquiries', 'Sales reports', 'Hotel & transport requests', 'Post to accounts', 'Supplier WhatsApp messages') and update the owner documents the build guard checks. |
| G01-P13 | major | consistency | S13 | `admin_dashboard.dart:190` | `_Section(Icons.description_outlined, 'Statements',` | Near-twin names sit in the same list and staff must open each to learn the difference: 'Statements' and 'Reports & Statements'; 'Packages & Services' and 'Services & Rates'; 'File Costing' and 'Service Costing'; 'WhatsApp Templates' and 'Vendor WA Templates'; 'User Management' and 'Finance Users'; 'Customers' under ACCOUNTING next to 'Leads & CRM'. | Give each destination a name that says what is inside, or merge twins into one section with tabs. |
| G01-P14 | minor | consistency | S14 | `admin_dashboard.dart:246` | `_Section(Icons.receipt_long_outlined, 'System Logs',` | Two sections share one icon ('Invoices & Receipts' and 'System Logs' both use the long receipt), and 'Vendors' uses the same shop-front icon as the 'View website' button. In the collapsed rail the only way to tell them apart is to hover each one. | One distinct icon per destination; keep the shop-front for one meaning only. |
| G01-P15 | minor | consistency | S14 | `admin_dashboard.dart:298` | `bool _navCollapsed = false;` | The collapsed rail is forgotten on every page load, while the dark-mode choice next to it is remembered. A person who prefers the narrow rail collapses it again every morning. | Remember the rail width per browser the same way dark mode is remembered. |
| G01-P16 | major | error-state | S6 | `admin_screen.dart:212` | `return e.message ?? e.code;` | (corrected: nine codes, not eight) Nine Firebase codes are mapped to six written messages (lines 190-210). Any other failure (for example pressing 'Sign in' with the password left empty) shows Firebase's own English or a code word in the red box, and any non-Firebase failure shows the raw exception text ('$e' at line 235). | Check for empty fields before sending, and end the list with one plain fallback ('Could not sign in. Try again, or contact the CEO office.'). |
| G01-P17 | minor | label-jargon | S6 | `admin_screen.dart:208` | `'Email sign-in is switched off for this project. Enable it '` | If email sign-in is disabled, staff at the login box are told to go to 'Firebase Console › Authentication › Sign-in method › Email/Password', an instruction for a developer. | Tell staff 'Sign-in is switched off. Contact the CEO office.' and keep the technical hint in the logs. |
| G01-P18 | minor | form-validation | S6 | `admin_screen.dart:216` | `Future<void> _signIn() async {` | Neither field is checked before the request is sent and neither is marked required; the person learns about an empty or mistyped email only after a round trip. 'Forgot password?' has no busy state, so it can be pressed several times, and its confirmation is a snackbar at the bottom of the page, away from the form. | Inline checks on both fields, a busy state on 'Forgot password?', and the 'reset link is on its way' message shown inside the form. |
| G01-P19 | major | consistency | S8 | `admin_screen.dart:710` | `hintText: 'New password (8+ characters)'),` | The very next screen after Sign in looks like a different product: a card on a navy gradient, a different button style, grey placeholder text instead of labels (it vanishes on typing, which the sign-in file itself warns against at lines 266-269), no show-password eye, and errors as loose red text instead of the alert box. | Build Sign in, Set your own password and the access cards from one page frame and one field component. |
| G01-P20 | minor | feedback | S8 | `admin_screen.dart:730` | `onPressed: _busy ? () {} : _change,` | While the password is saving the button reads 'Saving…' but still looks and clicks like a live button, and both fields stay editable. | Disable the button and the fields while saving, with a spinner inside the button as on Sign in. |
| G01-P21 | minor | label-jargon | S4 | `admin_screen.dart:119` | `'Connecting to the backend…'` | 'Backend' is an engineer's word. Staff see 'Connecting to the backend…', then 'Could not reach the backend', and in a mis-built copy 'This build has no backend configured.' | Say 'Connecting…' and 'Cannot connect right now. Check your internet and try again.' |
| G01-P22 | major | error-state | S3 | `app_router.dart:750` | `Text('The console failed to render',` | When any console screen crashes while drawing, the whole console is replaced by the exception text and a 200px box of stack trace in monospace. 'Try again' redraws the same screen, which crashes again if the fault is in the data, and there is no other way out except reloading the page. The download-failure screen likewise prints the raw error ('$error' at line 656) and the session screen prints 'Auth error: …' (admin_screen.dart:53). | Plain sentence first, 'Try again' and 'Go to Dashboard' buttons, technical text collapsed under 'Details' with a copy button. |
| G01-P23 | minor | perceived-performance | S9 | `admin_dashboard.dart:385` | `Text('Checking your access…'),` | (corrected: the text is theme-styled, not a default font) A cold start can show up to four different waiting screens one after another, each with its own spinner size and text style: 'Opening the MavensFly console…' (blue spinner, plain theme text), 'Connecting to the backend…' (26px spinner, heading style), a bare spinner with no words, then 'Checking your access…' (28px spinner, plain theme text). It reads as the page restarting several times. | One launch screen for all of them, then the console skeleton. |
| G01-P24 | minor | status-clarity | S17 | `admin_topbar.dart:183` | `child: Text('$dueCount',` | The unread count on the bell is drawn at 8.5px inside a 15px dot with no upper limit, so '120' does not fit; the tooltip reads '1 unread notifications'. | Cap the badge at '99+', use a readable size, and fix the singular. |
| G01-P25 | minor | consistency | S19 | `admin_dashboard.dart:624` | `tooltip: 'What I get notified about',` | Personal alert settings hide behind an unlabelled sliders icon inside the Notifications dialog; its tooltip says 'What I get notified about' but the dialog it opens is titled 'My notifications', and pressing it closes the list. It is not in the account menu, where people look for their own settings. | A labelled 'Notification settings' link in the panel and the same item in the account menu, opening a sheet with the same name. |
| G01-P26 | minor | hierarchy | S19 | `admin_dashboard.dart:764` | `.copyWith(fontSize: 10.5)),` | Each alert's second line packs message, department, time and 'tap to open' into two lines of 10.5px text joined by dots; with a long message the time and the 'tap to open' hint are cut off. The list stops at the newest 120 (owner) or 60 + 60 (staff) with no way to see older ones and no day headings. | Message on its own line, time right-aligned, day headings, an explicit 'Open' link and a 'Show older' control. |
| G01-P27 | minor | responsive | S20 | `admin_notify_matrix.dart:398` | `width: 92,` | Every row keeps two fixed 92px tick-box cells. In a phone-width dialog that leaves under 80px for the event name, so names wrap to three or four lines over about 36 rows. There are no column headings: the words 'WhatsApp' and 'Push' are repeated in 10.5px on every row. | Column headings once, compact switches, and event names with room to read; stack per event on phones. |
| G01-P28 | minor | feedback | S20 | `admin_notify_matrix.dart:436` | `if (context.mounted) Navigator.pop(context);` | 'Save' closes the dialog whether or not the save worked, so after a failure the red 'Failed: …' snackbar appears over the console and the ticks just changed are gone. 'Close' discards changes without asking, and Save does nothing at all if the account has no email (line 425). | Stay open on failure with the message inside the dialog, and ask before discarding unsaved ticks. |
| G01-P29 | minor | destructive-confirm | S18 | `admin_topbar.dart:326` | `Text('Sign out',` | 'Sign out' acts on a single click directly under 'View website', with no check for an unsaved form in the section behind it. The red banner's 'Reload now' (firestore_health.dart:139) is the same. | Ask first only when something is unsaved; otherwise sign out at once. |
| G01-P30 | major | navigation-dead-end | S18 | `admin_topbar.dart:294` | `itemBuilder: (_) => [` | The account menu holds only 'View website' and 'Sign out'. A signed-in person cannot change their own password, see which permissions they hold, or reach their alert settings from it; to change a password they must sign out and use 'Forgot password?'. | Add 'Change password', 'My notifications' and a read-only 'My access' entry to the account menu. |
| G01-P31 | minor | consistency | S16 | `admin_sidebar.dart:328` | `? 'CEO · SUPER ADMIN'` | (corrected wording) On desktop the person's name and role appear twice, at the foot of the rail and in the top-bar chip, and the owner's role is written two ways: 'CEO · SUPER ADMIN' in the rail, 'CEO / SUPER ADMIN' in the top bar (admin_topbar.dart:360). The rail card is drawn as a bordered card like a control but is display only (deliberately, per the comment at admin_sidebar.dart:311-314). | One identity control, one spelling of each role. |
| G01-P32 | minor | navigation-dead-end | S17 | `admin_topbar.dart:122` | `onTap: onGroup,` | The group word in the top bar ('OPERATIONS', 'ACCOUNTING', 'MANAGE') is a link with no visual hint that it is one. Clicking it jumps to the first section of that group the person may see, which for MANAGE differs from person to person. It disappears below 760px. | Either make the crumb open the group's list of sections or show it as plain text. |
| G01-P33 | minor | consistency | S17 | `admin_dashboard.dart:267` | `final _back = <int>[];` | The console's own Back and Forward arrows sit one centimetre below the browser's, and they do different things: the console's move between sections, the browser's leaves the console. The trail stores row positions, so if an admin changes the person's permissions mid-session the same Back press can land on a different section. | With one address per section the browser buttons do this job and the two extra arrows can go. |
| G01-P34 | major | accessibility-contrast | S17 | `admin_topbar.dart:363` | `.copyWith(fontSize: 8, letterSpacing: 1.2)),` | (corrected: the 9px labelSmall texts added) The shell sets many texts well below a readable size. Hand-set: the role under the name in the top bar 8px, the bell count 8.5px, the role in the rail card 9px, alert details 10.5px, sign-in field labels 10.5px capitals. Through AppType.labelSmall, which is 9px (lib/core/design/typography.dart:146-148): the group word in the top bar (admin_topbar.dart:128), the date pill (:156), the email in the account menu (:306) and the word 'Collapse' at the foot of the rail (admin_sidebar.dart:424). | A type scale with a 12px floor for anything staff need to read, including labelSmall. |
| G01-P35 | minor | consistency | S6 | `admin_screen.dart:335` | `backgroundColor: AppColors.paper,` | Dark mode applies only once the console frame is open. A person who works in dark mode gets a bright white sign-in, connecting and password screen first; the choice is also reset whenever the console is left (admin_dashboard.dart:329). | Read the saved brightness before the first console screen and apply it to the launch, sign-in and password pages too. |
| G01-P36 | minor | empty-state | S19 | `admin_dashboard.dart:674` | `'Nothing yet — leads, bookings, deadlines, '` | With no alerts the 520px-tall dialog shows one small grey sentence in the middle; with a filter on it says 'Nothing matches that filter.' and offers no way to clear the filter except finding the selected chip again. | A designed empty state (icon, one line, 'Clear filters' when a filter is on). |
| G01-P37 | major | error-state | S19 | `admin_dashboard.dart:493` | `for (final n in ref.watch(notificationsProvider(me)).value ??` | While the alert list is still loading, and equally when the read fails, the list is treated as empty: the bell shows no red count and the dialog says 'Nothing yet — leads, bookings, deadlines, payments and imports appear here.' A person cannot tell 'no alerts' from 'alerts could not be loaded', so an URGENT booking deadline can be missed without any sign. | Give the panel real loading and error states ('Could not load notifications — Try again') and a neutral bell while loading. |
| G01-P38 | major | navigation-dead-end | S10 | `admin_dashboard.dart:422` | `child: const Text('Try again'),` | [added on verification] 'Could not check your access' offers 'Try again' and nothing else. A person who signed in with the wrong address, or with an account the rules refuse (G01-P1), cannot sign out: reloading the page restores the same session and the same card. 'Awaiting access' and 'Set your own password' both have 'Sign out'; this card, the 'Auth error' line (admin_screen.dart:53) and 'The console failed to render' (app_router.dart:769) do not. | Put 'Sign out' on every pre-console and crash screen. |
| G01-P39 | major | responsive | S17 | `admin_topbar.dart:78` | `final wide = MediaQuery.sizeOf(context).width > 760;` | [added on verification] The squeeze in G01-P8 is not only a phone problem. From 761px the group word, the date pill and the full name-and-role chip all come back, and from 980px the rail takes another 248px, while the title still gets only half of the leftover width (it shares it with the Spacer at line 162). Measured on the 1280px reference render (docs/admin-redesign/screenshots/before/redesign-topbar.png) everything except the title needs about 690px, 738px with the menu button. That leaves the title about 15px at 768px (tablet upright), 20 to 45px between 980 and 1,024px (tablet on its side, rail showing) and never more than about 120px, roughly fourteen letters, for any window from 761px up to about 1,180px wide (a dozen pixels more on a desktop browser, whose buttons are slightly smaller). 'Reports & Statements' or 'Twilio / WhatsApp Setup' is cut to a few letters. A longer staff name makes the chip wider (the name has no width limit, lines 356-357) and the title shorter still. Arithmetic checked against the reference render; not run at these widths. | Give the title the space first: let the date pill, group word and name text drop out in that order as the bar narrows, cap the chip's name with an ellipsis, and stop the Spacer competing with the title. |
| G01-P40 | major | consistency | S17 | `admin_dashboard.dart:362` | `data: consoleTheme(cc, Theme.of(context)),` | [added on verification] 'Switch to dark' changes more than colours. The dark theme is built from Flutter's stock dark theme (lib/core/design/console_palette.dart:255-314) and carries over none of the console's own settings from lib/core/theme/app_theme.dart:168-330: compact buttons with 8px corners and a focus ring, dense bordered fields, the dialog border and title style, tab, list-row and chip styles, and the Montserrat/Nunito text styles. By the code, in dark mode the Notifications dialog, every 'Try again' / 'Save' / 'Close' button and every text field in the console take Material's default shapes and sizes, so the same screen looks like two products depending on the switch. Read from the theme code, not seen in a browser; the design-system report DS1 (§12) records the same. | Build the dark theme from the console theme so only colours change, or remove the switch until dark is finished. |
| G01-P41 | minor | responsive | S19 | `admin_dashboard.dart:622` | `const Expanded(child: Text('Notifications')),` | [added on verification] On a 390px phone the dialog is about 310px wide and its title row has to hold the word 'Notifications' (18px bold), a 48px sliders button and the 'Mark all read' button in about 262px. The word gets roughly 100px and needs about 130px, so it breaks across two lines mid-word. Arithmetic from the widget sizes; not run on a phone. | On phones show the panel full-screen with the title on its own line and the two actions in a row beneath it or in a menu. |
| G01-P42 | minor | responsive | S21 | `firestore_health.dart:128` | `'Cannot reach the database — this tab has failed to write '` | [added on verification] The red banner keeps its 170-character sentence beside the 'Reload now' button at every width. On a 390px phone the text column is about 210px, so the bold sentence runs to about seven lines and the banner pushes the top bar and the page down by roughly 190px. Arithmetic from the widget sizes; not run on a phone. | On phones stack a short line ('Not connected. Changes may not be saved.') above the button and put the rest behind 'Details'. |
| G01-P43 | minor | status-clarity | S13 | `admin_sidebar.dart:81` | `child: ListView(` | [added on verification] The rail is a plain scrolling list with no code to bring the highlighted row into view. With more rows than fit (the owner has 37 at 46px each), moving by Back, Forward or the group word can leave the highlight scrolled out of sight, and the phone drawer is rebuilt at the top of the list every time it opens, so the row for the open section is often below the fold. The only remaining cue is the top-bar title, which is itself cut on narrow screens (G01-P8, G01-P39). | Scroll the active row into view when the section changes and when the drawer opens. |
| G01-P44 | major | responsive | S23 | `admin_notify_matrix.dart:235` | `width: 70,` | [added on verification] Each event row in 'Notification events' has fixed cells: a 108px priority box, four 70px tick-box cells ('In-app', 'WhatsApp', 'Push', 'Email') and a 74px 'On' switch, 470px before the event name gets any room, inside a Row that cannot wrap. On a 390px phone the dialog offers about 286px, so the row overflows and the right-hand boxes and the switch are cut off; the name column only becomes readable from about 700px. The channel words and 'On' are repeated on all 36 rows at 9.5px instead of one heading row. Arithmetic from the widget sizes; not run on a phone. | One sticky heading row; on phones one card per event with the channels as labelled switches. |
| G01-P45 | minor | label-jargon | S23 | `admin_notify_matrix.dart:151` | `'${_events.length} event(s) overridden. Anything not '` | [added on verification] The owner's notification dialog speaks in system words: the button that opens it is 'Event & channel matrix' (admin_settings.dart:577) while the dialog is titled 'Notification events'; the footer says 'N event(s) overridden … follows the built-in default'; the priority list shows the raw lower-case words 'urgent', 'high', 'normal', 'low'; the warning says WhatsApp or Push is switched off 'in the settings card above' although the card is behind the dialog. The close cross has no tooltip and discards unsaved changes without asking, and nothing shows while the saved settings are still loading (the rows show defaults until they arrive). | One name for the button and the dialog ('Notification rules'), 'N changed from standard', capitalised priority names, 'Discard changes?' on close. |

## Business-logic flags (not UX fixes)

1. **`firestore.rules:26`** — every staff read and write needs a verified email; the comment says "Staff sign in with Google". The console has only email + password sign-in and no Google sign-in exists under `lib/`. The API gateway applies the same test and tells the caller to sign in with Google (`server/app.js:740-743`). The rule is deliberate (commit f528cf6); the unanswered question is how a new staff account gets verified.
2. **`admin_dashboard.dart:479`** — "Quotations" is open to every signed-in staff member and placed after Dashboard (owner order 2026-10-30).
3. **`admin_dashboard.dart:111`** — ACCOUNTING needs department Accounts AND `accounts.view`; a System Admin in another department holds every permission and still sees no ACCOUNTING group. Matches the server rules.
4. **`admin_dashboard.dart:87`** — five MANAGE sections are limited to the two owner emails, not the System Admin role.
5. **`admin_dashboard.dart:91`** — "Services & Rates" and "Visas" are gated by department, so they cannot be granted by ticking a permission.
6. **`admin_dashboard.dart:237`** — "Vendor WA Templates" on `procurement.manage`, "WhatsApp Templates" owner-only.
7. **`admin_dashboard.dart:352`** — opening the console sends up to 15 follow-up reminders and stamps each lead; it only happens when someone who can read leads opens the console that day.
8. **`lib/data/notifications.dart:76`** — the System Admin role sees every department's alerts.
9. **`lib/data/notifications.dart:254`** — each alert is two separate writes (list + delivery queue); if the second fails the alert is never delivered outside the console.
10. **`admin_providers.dart:55`** — the two owner emails get a made-up staff record ("CEO" / "Super Admin"); forced password change and the enabled switch never apply to them.
11. **`admin_screen.dart:647`** — the forced new password needs only 8 characters and may equal the temporary one.
12. **`lib/data/models/cms_models.dart:28`** — an unknown department id is treated as "Umrah Packages".
13. **`admin_dashboard.dart:329`** — leaving the console switches the live dark-mode value off on purpose.
14. **`admin_screen.dart:258`** — reset and wrong-password messages are deliberately vague so staff emails cannot be discovered.
15. **`lib/data/models/permissions.dart:353`** — a `notifications.view` permission exists in every department's defaults but the bell never checks it.
16. **`admin_notify_matrix.dart:396`** [added on verification] — "My notifications" gives staff only WhatsApp and Push boxes. The owner's matrix has a fourth channel, Email, and the shared rule lets a person turn it off for themselves, but staff have no Email box. The two-channel list is pinned by a test, so it may be deliberate while Email is off by default everywhere.
17. **`admin_dashboard.dart:352`** [added on verification] — the shell subscribes to the whole lead list for every signed-in person, whatever their permissions, only to trigger the follow-up reminders; for a person who may not read leads the refusal is never shown.

## Must-keep behaviours found here

None of the named quotation behaviours (autosave drafts, popup-guided creation, validity indicator, KPI strip, row actions, voucher picker, print-language gate, PDF themes) live in these files. What the shell must keep:

- **Gates and order** of the 37 entries exactly as in the table (`admin_dashboard.dart:115`, `:479`); the rail only receives the filtered list.
- **Quotations for everyone, right after Dashboard** (`admin_dashboard.dart:479`).
- **`check_owner_docs.mjs` (lines 122–129)** reads section names with the pattern `_Section(Icons.<x>, '<Label>'` and group names from `group: '<NAME>'`; fewer than 20 parsed, or an owner document naming a missing section, fails the build.
- **`test/admin_menu_drawer_test.dart`** — at 960px the menu icon exists and opens the drawer through `_scaffoldKey` (`admin_dashboard.dart:306`).
- **`test/console_states_test.dart:191-231`** — these exact strings must stay in `admin_sidebar.dart`: `if (inGroup.isEmpty) continue;`, `message: widget.item.label`, `me.department.label`, `Pre-filtered, permission-visible destinations in nav order.`, `active: i == selected,`, `_CollapseToggle`, `onToggleCollapse`.
- **Golden test** `test/admin_redesign_golden_test.dart:109-163` (corrected on verification) — tagged `golden`, excluded in CI, and described in its own header as "Not pixel-comparison goldens — read by a human". It builds `AdminSidebar` and `AdminTopBar` with today's constructor parameters and `kAdminNavItems`. The three PNGs it names (`redesign-sidebar-expanded.png`, `redesign-sidebar-collapsed.png`, `redesign-topbar.png`) are not committed under `test/goldens`; copies sit in `docs/admin-redesign/screenshots/before/`. It pins the constructors, not the pixels.
- **`test/booking_lens_test.dart:248-251`** [added on verification] — `admin_dashboard.dart` must contain `AdminBookingCrmSection` and `_perm('bookings.view')`.
- **`test/notify_events_test.dart:175-241`** [added on verification] — `admin_dashboard.dart` must contain `showMyNotifications(context)`, `_unreadOnly`, `Nothing matches that filter.`, `if (loud && unread)`, `showBookingDetail(context, opens)`, `const prefix = 'confirmedBookings/'`, `if (opens.isNotEmpty) 'tap to open'`, `_ => switch (n.type) {`. Moving the notification centre to its own file means updating this test on purpose.
- **`test/notify_events_test.dart:141-170`** [added on verification] — `admin_notify_matrix.dart` must call `notifyChannelLive(` at least three times, must not contain `resolveChannels`, and must contain `onChanged: notifyChannelLive(e.id, ch, matrix: matrix)`, `ch == 'inApp' || !enabled`, `for (final ch in ['whatsapp', 'push'])`, `not verified`; `admin_settings.dart` must contain `showNotifyMatrix(context)`.
- **`tool/rules/b2cspeed.test.mjs:261-267`** [added on verification] — no "Agents" ledger entry in the sidebar, and the comment explaining why (`HISTORICAL agent vouchers keep / rendering`, `admin_dashboard.dart:181`) must stay.
- **Server routing** [added on verification] — the app is served only for the exact path `/admin` and the admin host's root redirects there (`docker/nginx.conf:168-171`, `:470-472`; gated by `check_spa_fallback.mjs`). Per-section addresses must work within that or come with a server change.
- **Owner's matrix (S23)** [added on verification] — only overrides are stored, so untouched events follow the catalogue default; In-app is shown ticked and cannot be unticked (`admin_notify_matrix.dart:245`).
- **`dialogWidth`** viewport clamp (tests at `console_states_test.dart:111-136`).
- **Sign-in:** no account enumeration (`admin_screen.dart:194`, `:258`); password-manager autofill and Enter-to-submit (`:296`–`:300`); truly disabled submit with spinner (`:437`); no public sign-up (`:486`).
- **Forced password change** before the console opens (`admin_screen.dart:45`), clearing the flag on success.
- **Automatic reconnect** on the connecting screen (`admin_screen.dart:76`); three distinct access states (`admin_dashboard.dart:374`, `:394`, `:432`).
- **Follow-up reminders once per session** (`admin_dashboard.dart:352`).
- **Dark mode:** toggle, saved under `mf.console.dark`, loaded before first paint, rail stays navy, value reset on leaving (`admin_dashboard.dart:314`, `:329`).
- **Notifications:** bell with unread count; "Unread" and group filters; "Mark all read"; loud pill only on unread urgent/high; booking alerts open the booking detail (`admin_dashboard.dart:620`–`:786`).
- **My notifications rule:** a person may only switch a channel off; admin-disabled boxes greyed; in-app always on (`admin_notify_matrix.dart:406`).
- **Health banner:** three strikes to show, one good probe to clear (`firestore_health.dart:62`).
- **Deferred console library** at `/admin` with its own theme and error boundary (`app_router.dart:93`) — part of the bundle budget.
- **Rail contrast** measured against the gradient's lightest stop (`admin_sidebar.dart:11`–`14`).
- **Glyphs:** strings here use `›` (U+203A), `…`, `—`, `·`, `“ ”`; never U+2192.

## Backend contract touched

No `POST /admin/gateway` action is called from these files.

| Kind | Call | Where |
|---|---|---|
| auth | `signInWithEmailAndPassword` | `admin_screen.dart:230` |
| auth | `useAuthEmulator` (emulator builds only) | `admin_screen.dart:226` |
| auth | `sendPasswordResetEmail` | `admin_screen.dart:249` |
| auth | `currentUser.updatePassword` | `admin_screen.dart:661` |
| auth | `signOut` | `admin_screen.dart:734`, `admin_dashboard.dart:459`, `admin_dashboard.dart:566` |
| auth | `authStateChanges` | `admin_providers.dart:26` |
| firestore-write | `staff/{email}` set `{mustChangePassword: false}` merge | `admin_screen.dart:663` |
| firestore-read | `staff/{email}` live (5 attempts, backoff) | `admin_providers.dart:79` |
| firestore-read | `notifications` newest 120 (owner / System Admin) | `lib/data/notifications.dart:136` |
| firestore-read | `notifications` where `toEmail == me`, newest 60 | `lib/data/notifications.dart:142` |
| firestore-read | `notifications` where `toEmail == ''` and `dept in ['', mine]`, newest 60 | `lib/data/notifications.dart:148` |
| firestore-write | `notifications/{id}` update `readBy` arrayUnion | `lib/data/notifications.dart:268` |
| firestore-write | `notifications` add | `lib/data/notifications.dart:254` |
| firestore-write | `notificationOutbox` add | `lib/data/notifications.dart:259` |
| firestore-read | `settings/notifications` live | `lib/data/notifications.dart:200` |
| firestore-read | `settings/waTemplates` live | `lib/data/notifications.dart:211` |
| firestore-read | `staff/{email}.notify` live | `admin_notify_matrix.dart:446` |
| firestore-write | `staff/{email}` set `{notify: {events}}` merge | `admin_notify_matrix.dart:429` |
| firestore-write | lead document update `{followupNotified}` (reminders fired by the shell) | `admin_providers.dart:936` |
| firestore-write | `_canary/probe` set (probe, expected to be refused) | `firestore_health.dart:88` |
| other | browser localStorage `mf.console.dark` | `lib/core/design/console_palette.dart:215` |
| other | in-app route change to `/` (View website) | `admin_dashboard.dart:565` |
| other | deferred download of the admin library | `app_router.dart:93` |
| other | full page reload | `firestore_health.dart:139` |
| firestore-write | `settings/notifications` set `{events}` merge, from the owner's Notification events dialog [added on verification] | `admin_providers.dart:1889` |
| firestore-read | lead list (`leadsProvider`), subscribed by the shell for the reminders [added on verification] | `admin_providers.dart:333` |
| other | Firebase start-up retry (`FirebaseBootstrap.retryUntilUp`) from the Connecting screen [added on verification] | `lib/data/firebase/firebase_bootstrap.dart:186` |

Server rules these depend on: `firestore.rules:26-48` (verified email, enabled staff), `:563-578` (notifications read / read-receipt update), `:1061-1072` (a person may change only `mustChangePassword` and `notify` on their own record, and only with a verified email).

## Design-system usage

Counted over the seven assigned files only:

```
F="lib/features/admin/admin_screen.dart lib/features/admin/admin_dashboard.dart \
   lib/features/admin/widgets/admin_sidebar.dart lib/features/admin/widgets/admin_topbar.dart \
   lib/features/admin/widgets/admin_nav_config.dart lib/features/admin/widgets/admin_responsive.dart \
   lib/data/notifications.dart"
grep -o -- 'Color(0x' $F | wc -l          # and the same form for each pattern below
grep -oE '(^|[^p])Colors\.' $F | wc -l    # Colors.<name> without counting AppColors.
grep -o -- '\bcc\.' $F | wc -l
```

| What | Count | Where |
|---|---|---|
| raw `Color(0x…)` literals | 4 | sidebar 3 (dividers, shadow), top bar 1 (shadow) |
| `Colors.<name>` | 21 | sidebar 16, sign-in file 4, top bar 1 (almost all `Colors.white`) |
| `cc.<name>` (older console palette) | 37 | top bar 25, dashboard 11, responsive 1 |
| `AppColors.*` (older static tokens) | 45 | sign-in file 33, sidebar 11, top bar 1 |
| `AdminColors.*` / `AdminSpacing` / `AdminRadius` / `AdminShadow` | 0 | — |
| `fontSize:` literals | 24 | sign-in file 11, sidebar 7, top bar 5, dashboard 1 (values 8, 8.5, 9, 10.5 ×2, 11 ×4, 12 ×2, 12.5 ×2, 13, 13.5 ×2, 14, 15 ×4, 30, 34, 40) |
| `TextStyle(` | 1 | top bar (bell badge) |
| `AppType.*` | 49 | sign-in file 22, top bar 10, sidebar 8, dashboard 7, responsive 2 |
| `GoogleFonts.*` | 0 | — |
| `AppSpace.*` / `AppRadius.*` | 43 / 13 | — |
| `ElevatedButton` | 0 | — |
| `FilledButton` | 3 buttons (+1 `styleFrom`) | "Try again" ×2, "Sign in" |
| `OutlinedButton` | 1 | "Sign out" on Awaiting access |
| `TextButton` | 4 | "Forgot password?", "Sign out", "Mark all read", "Close" |
| `IconButton` | 7 | all 7 have a tooltip; 0 without |
| `GoldButton` (older shared) | 1 | "Save & Continue" |
| `SnackBar` | 1 | reset-link message |
| `AlertDialog` | 1 | Notifications |
| `CircularProgressIndicator` | 4 | connecting, session check, sign-in button, checking access |
| `LinearProgressIndicator` | 0 | — |
| skeleton widgets | 0 | — |
| Shared components used | — | `BrandLogo` ×4, `GeometricPattern` ×1, `GoldButton` ×1, `StatusPill` ×1, `dialogWidth` ×1, `FirestoreHealthBanner` ×1, `PopupMenuButton` ×1, `FilterChip` ×2, `Tooltip` ×1 |

In the three extra files: `app_router.dart` adds 1 spinner (the `/admin` placeholder), 2 `FilledButton.icon` ("Try again") and 1 raw `TextStyle`; the "My notifications" dialog adds 1 `AlertDialog`, 1 `TextButton`, 1 `FilledButton`, and snackbars through `runGuarded`; the health banner adds 1 `OutlinedButton`.

Breakpoints in use in the shell: 420, 640 (`admin_responsive.dart:26-29`), 760 (`admin_topbar.dart:78`), 940 (`admin_screen.dart:333`), 980 (`admin_dashboard.dart:488`).

## Redesign recommendations

Behaviour, gates and every backend call stay as they are.

**A. One "front door" pattern for S1, S2, S3, S4, S5, S9, S10, S11.**
- One centred page frame: logo, one title, one sentence, at most one primary button and one quiet link.
- Waiting states (S1, S4, S5) share one screen so nothing jumps; S9 becomes the console skeleton (rail + top bar + grey blocks).
- Failure states (S2, S3, S10) lead with a plain sentence; technical text sits under "Details" with a copy button; S3 gains "Go to Dashboard".
- S10 splits into "Connection problem" and "Confirm your email"; S11 splits into "No access yet" and "Account suspended". Every one of these screens carries "Sign out" once somebody is signed in (S10, S5's error and S3 have none today).
- Phone: the same single column; nothing to change.

**B. Sign in (S6, S7) and Set your own password (S8) share one form page.**
- Two panes on desktop (brand left, form right), single column with a slim brand strip on phones.
- One field component: label above, show/hide on passwords, inline message under the field, required check before sending.
- Primary action is the one filled button under the fields ("Sign in" / "Save & Continue"), disabled with a spinner while busy.
- "Forgot password?" confirmation appears inside the form, not as a snackbar.
- S8 reports every failure, including the staff-record step.

**C. App shell (S12, S13, S14, S15, S16, S17, S18) — one navigation model.**
- An address per section, tab title = section name, browser Back/Forward inside the console; drop the two extra arrows. The server serves only the exact path `/admin`, so use a query or fragment on it unless a server change is approved.
- Rail: same gates, fewer foldable groups with plain names, a search / jump box, distinct icons, remembered collapsed state, optional small counts.
- Top bar: breadcrumb + title on the left that always fits (the title gets width first; date, group word and the name text give way in that order), and a reserved slot on the right for the open section's single primary button; bell and account at the far right.
- Rail: bring the active row into view when the section changes and when the drawer opens.
- Dark mode: build it from the console theme so only colours change, or withdraw the switch until it is finished (P40; see DS1).
- Account menu is the one home for personal things: name, email, department, "My notifications", "Change password", "Dark mode", "View website" (new tab, live site), "Sign out".
- Keep sections alive when switching; one shared "Leave without saving?" check used by section switches, Sign out, View website and Reload.
- Phone (390px): top bar shows menu, title and bell only; drawer carries the rail plus the account actions; consider a bottom bar with the four most-used sections for that person.
- One set of breakpoints for the whole console.

**D. Notifications (S19, S20) — one side panel.**
- S19 becomes a right-side panel (full-screen sheet on phones) fed by the live list: day headings, message on its own line, time at the right, "Open" on every alert that has a record, filters kept, "Mark all read" confirming in place.
- Loading, empty ("You're all caught up", with "Clear filters" when filtered) and error ("Could not load notifications — Try again") states.
- S20 becomes a settings sheet reached from the panel and the account menu: column headings once, one row per event, a lock note on admin-disabled channels, Save that stays open and reports failure.
- S23 (the owner's version) becomes a page inside Settings built from the same rows: one heading row, capitalised priority names, a "changed from standard" mark, "Discard changes?" on leaving, cards per event on phones.

**E. System banner (S21).**
- One slot above the top bar for system-wide messages, styled once; "Reload now" uses the shared unsaved-work check. On phones: one short line above the button, the rest under "Details".

**F. Layout helpers (S22).**
- Keep `AdaptiveRow`, `DualPane`, `ResponsivePage`, `MoneyText` as the start of the shared layout kit and move the shell onto them and onto one token set.

## Refuted on verification

None. All 37 original problems were opened at their cited lines and the code says what was claimed. Ten were corrected rather than removed (marked in the table): P2 and P5 changed severity; P1, P6, P7, P8, P16, P23, P31 and P34 had facts added or fixed. One must-keep entry was wrong and is corrected: the three "golden images" are not committed under `test/goldens` and the test does not compare pixels.
