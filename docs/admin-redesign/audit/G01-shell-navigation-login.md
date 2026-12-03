# Console shell: sign-in, navigation, sidebar, top bar, notifications — audit

Group G01. Read from code, security rules and tests on 3 Dec 2026. Nothing was run in a browser; where a width is given it is arithmetic from the widget sizes in the source. Data file: `G01-shell-navigation-login.json` (22 screens, 37 problems, validator OK).

## Summary for synthesis

**What these screens are for.** Everything a staff member passes through before and around their work: opening `/admin`, signing in, the forced first password, the "no access" cards, and then the frame that never leaves the screen — the navy navigation rail (37 possible sections), the top bar (back/forward, section title, bell, dark mode, View website, account) and the notification centre.

**Count.** 22 entries: 11 full-page states before the console opens (S1–S11), the console frame (S12), 4 navigation pieces (S13–S16), the top bar and its account menu (S17–S18), 2 dialogs (S19 Notifications, S20 My notifications), 1 system banner (S21), 1 set of shared layout helpers (S22). 37 problems: 2 blockers, 17 major, 18 minor. 15 business-logic flags.

**The five worst problems.**
1. **G01-P1 (blocker)** — A new staff member who signs in with the temporary password is told "Could not check your access … This is a connection problem, not a permission one". By the code it is a permission refusal: the server rules and the API only accept a verified email (the API's own refusal says to sign in with Google), the sign-in page offers only email + password, and nothing ever asks the person to confirm their address. "Try again" loops for ever. (Read from code and rules; needs one live confirmation.)
2. **G01-P2 (blocker)** — "Set your own password": if the second half of the save fails, nothing is shown. The password has already changed, the page stays, the button goes back to "Save & Continue".
3. **G01-P6 + P7 (major)** — The console has one address (`/admin`) for all 37 sections. Refresh returns to Dashboard, nothing can be bookmarked or shared, browser Back leaves the console, and switching section throws away whatever was open or half-typed with no warning.
4. **G01-P8 (major)** — On a 390px phone the top bar's fixed buttons use about 380px, leaving the section title 5–30px. A phone user cannot see which section they are in.
5. **G01-P3 + P4 + P37 (major)** — The notification centre is a frozen copy of the list (tapping an alert changes nothing on screen), only booking alerts open anything, and a failed or still-loading read looks exactly like "no alerts".

Close behind: P9 ("View website" replaces the console with the old Flutter storefront, not the live site), P11–P13 (37 entries, no search, jargon and twin names), P10 (suspended staff told they are "awaiting access").

**What is already good.**
- Sign-in error messages are written for people and never reveal whether an email exists; password managers work; Enter submits; the button truly disables.
- Three separate access states (checking / could not check / no access), each with a way out, and automatic reconnection.
- The rail only ever receives entries the person may open; contrast on the navy rail is measured; collapsed rail has tooltips; empty groups are skipped.
- Every icon button in these files has a tooltip (7 of 7). Dialog widths clamp to the viewport.
- Dark mode is remembered and loaded before first paint.

**Design systems.** The shell uses the OLDER system only: `AppColors` (45), `cc` (37), `AppType` (49), `AppSpace` (43). The newer "Mavens Live" `AdminColors/AdminSpacing/AdminRadius/AdminShadow` tokens are used 0 times here, although the rail and top bar were built in that redesign. 24 hand-set font sizes, down to 8px.

**Hard constraints touched.**
- **Permissions:** the 37 gates must not change (table under S13). They mirror `firestore.rules`.
- **Build guards:** `check_owner_docs.mjs` parses section names out of `admin_dashboard.dart` (renames must keep the pattern and the owner documents in step); `check_toolbars.mjs` passes the top-bar Row only because it holds a `Flexible`; `check_glyphs.mjs` covers the strings here (they use `›`, `…`, `—`, `·`, curly quotes; no U+2192); `check_density.mjs` needs the `// density: generous` comments.
- **Tests:** 3 golden images (rail expanded, rail collapsed, top bar), the drawer regression test, and 7 exact source strings in `admin_sidebar.dart`.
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
| `lib/features/admin/admin_notify_matrix.dart` | 452 | 270–452 (the "My notifications" dialog the bell opens; this is where the notification-preferences UI lives) |
| `lib/features/admin/firestore_health.dart` | 145 | 1–145 (banner the shell mounts above the top bar) |

Followed into, to learn what actions do: `admin_providers.dart` (auth and staff providers 18–96, `sendFollowUpReminders` 915–955), `lib/data/models/permissions.dart` (`staffCan` 458–471, department defaults 328–432), `lib/data/models/cms_models.dart` (Department 5–29), `lib/data/models/notify_events.dart` (groups, `notifyChannelLive`), `lib/core/design/console_palette.dart` (brightness 213–238), `lib/core/theme/app_theme.dart` (console theme 168–330), `widgets/admin_ui.dart` (`dialogWidth` 566, `runGuarded` 747), `firestore.rules` (26–48, 563–584, 1007–1073), `docker/nginx.conf` (461–475), tests `admin_menu_drawer_test.dart`, `admin_redesign_golden_test.dart`, `console_states_test.dart`.

## Screen inventory

### G01-S1 "Opening the MavensFly console…"
- **Where:** `lib/core/routing/app_router.dart:99` (the `loading:` widget of the `/admin` route).
- **Reached from:** typing or bookmarking `/admin`; shown while the console code downloads.
- **Who:** anyone (public route). **Purpose:** placeholder during the code download.
- **Primary action:** none.
- **Data shown:** a blue spinner and the text `'Opening the MavensFly console…'` in the default font (no `AppType`).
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
- **Error:** a red alert box under the fields. Eight codes have written messages (`:188`–`:210`), e.g. `'Email or password is incorrect. If your account was just created, use “Forgot password?” below to set your own.'`, `'This account has been suspended. Contact the CEO office.'`, `'Too many attempts from this device. …'`, `'Could not reach the server. …'`. Anything else shows Firebase's own text (`:212`) or the raw exception (`:235`).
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
- **Data shown:** 28px spinner and `'Checking your access…'` in the default text style.
- **Loading:** spinner. **Narrow:** fine. **Design system:** none (Material default text).

### G01-S10 "Could not check your access"
- **Where:** `admin_dashboard.dart:394`. **Reached from:** the staff-record read failing after five attempts (`admin_providers.dart:74`–`96`).
- **Purpose:** say the check failed and offer a retry.
- **Primary action:** `'Try again'` — re-runs the staff-record read.
- **Data shown:** cloud-off icon; `'Could not check your access'`; `'This is a connection problem, not a permission one — your access is unchanged. <raw error>'` (`:412`–`:414`).
- **Actions:** `'Try again'` only. No sign out.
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
- **Data shown, left to right:** menu icon (below 980px); back arrow; forward arrow; group word, e.g. `'OPERATIONS'` + small chevron (above 760px only); section title (15px bold, ellipsis); date pill, e.g. `'Thu, 3 Dec 2026'` (above 760px only); bell with red count; divider; moon/sun; shop-front; divider; account chip.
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

## UX problems

| ID | Sev. | Category | Screen | Where | Quoted | What a new staff member experiences | Fix |
|---|---|---|---|---|---|---|---|
| G01-P1 | blocker | error-state | S10 | `admin_dashboard.dart:412` | `'This is a connection problem, not a permission '` | Signing in with the temporary password ends on "Could not check your access … connection problem, not a permission one" plus a raw permission-denied line. By the code it is a refusal: `firestore.rules:26-48` needs a verified email; accounts made in User Management (`admin_staff.dart:40`) start unverified; the sign-in page has no step to confirm it. "Try again" loops. The API gateway turns the same account away and tells it to sign in with Google (`server/app.js:740-743`), a button the console does not have. Read from code, not run live. | Detect an unverified address and show a "Confirm your email" step; keep the connection wording for real connection failures. |
| G01-P2 | blocker | error-state | S8 | `admin_screen.dart:666` | `} on FirebaseAuthException catch (e) {` | Password is changed first, then the staff record. If the second step fails nothing is shown; the button returns to "Save & Continue" and the person does not know the password already changed. | Catch every failure, say which half worked, retry only the staff-record step. |
| G01-P3 | major | feedback | S19 | `admin_dashboard.dart:585` | `builder: (context) => _NotificationCentre(me: me, items: items),` | The dialog shows a copy of the list from the moment it opened. Tapping an alert leaves it bold with its dot; "Unread (n)" does not move; new alerts never appear until the dialog is reopened. | Read the live list. |
| G01-P4 | major | navigation-dead-end | S19 | `admin_dashboard.dart:781` | `const prefix = 'confirmedBookings/';` | Only booking alerts open anything. "Follow-up due", new lead, payment, invoice and import alerts are text only. | A destination for every alert type that has a record, with a visible "Open". |
| G01-P5 | major | error-state | S19 | `admin_dashboard.dart:637` | `markNotificationRead(n.id, me.email);` | "Mark all read" fires the writes without waiting and closes; a failed write shows nothing and the red count stays. | Wait, dim rows in place, report failures. |
| G01-P6 | major | navigation-dead-end | S12 | `admin_dashboard.dart:297` | `int _index = 0;` | One address for 37 sections: refresh returns to Dashboard, no bookmarks or shareable links, browser Back leaves the console, the tab title never changes (`main.dart:106`). | One address and tab title per section. |
| G01-P7 | major | other | S12 | `admin_dashboard.dart:569` | `Expanded(child: visible[index].builder()),` | Any sidebar click, crumb click, Back or Forward swaps the section at once; filters, open records and unsaved forms in the previous section are discarded with no warning, and Back does not restore them. | Keep sections alive; ask before leaving unsaved work. |
| G01-P8 | major | responsive | S17 | `admin_topbar.dart:162` | `const Spacer(),` | At 390px the fixed controls take about 380px; the section title gets 5–30px and shows as "…". Group crumb and date are already hidden, so a phone user has no page name; at 360px the row overflows. | Phones: menu, title, bell only; the rest into the drawer or account menu. |
| G01-P9 | major | navigation-dead-end | S17 | `admin_dashboard.dart:565` | `onViewWebsite: () => context.go('/'),` | "View website" (top-bar icon and again in the account menu) replaces the console in the same tab with the old Flutter storefront inside this app, not the live site; unsaved work is gone; a refresh there bounces to `/admin` (`docker/nginx.conf:470-472`). | Open the live site in a new tab, once, from the account menu. |
| G01-P10 | major | status-clarity | S11 | `admin_dashboard.dart:450` | `'Your account exists but hasn\'t been assigned a '` | A suspended person gets the same card as a new one and is told they "haven't been assigned a department yet"; the card points to "Staff", but the section is called "User Management". | Separate "No access yet" and "Account suspended"; name the section correctly. |
| G01-P11 | major | hierarchy | S13 | `admin_dashboard.dart:115` | `final _sections = <_Section>[` | Up to 37 rows in one scrolling list, 16 look-alike rows under ACCOUNTING, no search, no folding, no favourites. The rail search was removed in the 30 Oct redesign (`test/console_states_test.dart:181-188`). | Fewer foldable groups, a search / jump box, pinned or recent sections. |
| G01-P12 | major | label-jargon | S13 | `admin_dashboard.dart:128` | `_Section(Icons.event_available_outlined, 'Booking CRM',` | System words as section names: "Booking CRM", "Leads & CRM", "CRM Insights", "Procurement Desk" (hotel icon), "Posting Center", "Vendor WA Templates", "Twilio / WhatsApp Setup", "Email & AI Setup", "System Logs"; group headings in capitals. | Rename in business language; update the owner documents the guard checks. |
| G01-P13 | major | consistency | S13 | `admin_dashboard.dart:190` | `_Section(Icons.description_outlined, 'Statements',` | Twin names: "Statements" / "Reports & Statements"; "Packages & Services" / "Services & Rates"; "File Costing" / "Service Costing"; "WhatsApp Templates" / "Vendor WA Templates"; "User Management" / "Finance Users"; "Customers" under ACCOUNTING beside "Leads & CRM". | Names that say what is inside, or merge twins into tabs. |
| G01-P14 | minor | consistency | S14 | `admin_dashboard.dart:246` | `_Section(Icons.receipt_long_outlined, 'System Logs',` | "Invoices & Receipts" and "System Logs" share an icon; "Vendors" shares the "View website" shop-front. Indistinguishable in the collapsed rail without hovering. | One distinct icon per destination. |
| G01-P15 | minor | consistency | S14 | `admin_dashboard.dart:298` | `bool _navCollapsed = false;` | The collapsed rail is forgotten on every load; dark mode beside it is remembered. | Remember it per browser. |
| G01-P16 | major | error-state | S6 | `admin_screen.dart:212` | `return e.message ?? e.code;` | Failures outside the eight handled codes (e.g. empty password) show Firebase's own text or a code word; non-Firebase failures show the raw exception (line 235). | Check empties first; one plain fallback sentence. |
| G01-P17 | minor | label-jargon | S6 | `admin_screen.dart:208` | `'Email sign-in is switched off for this project. Enable it '` | Staff are told to go to "Firebase Console › Authentication › Sign-in method › Email/Password". | "Sign-in is switched off. Contact the CEO office." |
| G01-P18 | minor | form-validation | S6 | `admin_screen.dart:216` | `Future<void> _signIn() async {` | No check before sending, no required marks; "Forgot password?" has no busy state and confirms with a snackbar away from the form. | Inline checks, busy state, confirmation inside the form. |
| G01-P19 | major | consistency | S8 | `admin_screen.dart:710` | `hintText: 'New password (8+ characters)'),` | The screen after Sign in looks like another product: card on navy, different button, placeholder-only labels (which lines 266-269 of the same file warn against), no show-password, loose red error text. | One page frame and one field component for all pre-console pages. |
| G01-P20 | minor | feedback | S8 | `admin_screen.dart:730` | `onPressed: _busy ? () {} : _change,` | While saving, the button says "Saving…" but still looks and clicks like a live button; fields stay editable. | Really disable, spinner in the button. |
| G01-P21 | minor | label-jargon | S4 | `admin_screen.dart:119` | `'Connecting to the backend…'` | "Backend" three times: "Connecting to the backend…", "Could not reach the backend", "This build has no backend configured." | "Connecting…" / "Cannot connect right now." |
| G01-P22 | major | error-state | S3 | `app_router.dart:750` | `Text('The console failed to render',` | A crash replaces the whole console with exception text and a stack trace; "Try again" redraws the same screen; no other way out. The download failure prints the raw error (line 656) and the session check prints "Auth error: …" (`admin_screen.dart:53`). | Plain sentence, "Try again" and "Go to Dashboard", details collapsed. |
| G01-P23 | minor | perceived-performance | S9 | `admin_dashboard.dart:385` | `Text('Checking your access…'),` | Up to four different waiting screens in a row on a cold start, each with its own spinner and font. | One launch screen, then the console skeleton. |
| G01-P24 | minor | status-clarity | S17 | `admin_topbar.dart:183` | `child: Text('$dueCount',` | Bell count at 8.5px in a 15px dot with no cap ("120" does not fit); tooltip "1 unread notifications". | Cap at "99+", readable size, fix the singular. |
| G01-P25 | minor | consistency | S19 | `admin_dashboard.dart:624` | `tooltip: 'What I get notified about',` | Alert settings hide behind an unlabelled sliders icon; tooltip and dialog title differ; pressing it closes the list; not in the account menu. | A labelled "Notification settings" link here and in the account menu. |
| G01-P26 | minor | hierarchy | S19 | `admin_dashboard.dart:764` | `.copyWith(fontSize: 10.5)),` | Message, department, time and "tap to open" share two lines of 10.5px; a long message cuts off the time and the hint. Newest 120 (owner) or 60 + 60 only; no "older"; no day headings. | Message on its own line, time at the right, day headings, "Show older". |
| G01-P27 | minor | responsive | S20 | `admin_notify_matrix.dart:398` | `width: 92,` | Two fixed 92px tick cells per row leave under 80px for the event name on a phone; no column headings — "WhatsApp" and "Push" repeat on every row. | Headings once, compact switches, stack on phones. |
| G01-P28 | minor | feedback | S20 | `admin_notify_matrix.dart:436` | `if (context.mounted) Navigator.pop(context);` | "Save" closes the dialog even when the save failed; the ticks are gone. "Close" discards without asking. Save does nothing if the account has no email (line 425). | Stay open on failure; ask before discarding. |
| G01-P29 | minor | destructive-confirm | S18 | `admin_topbar.dart:326` | `Text('Sign out',` | "Sign out" acts on one click directly under "View website" with no unsaved-work check; the banner's "Reload now" (`firestore_health.dart:139`) is the same. | Ask only when something is unsaved. |
| G01-P30 | major | navigation-dead-end | S18 | `admin_topbar.dart:294` | `itemBuilder: (_) => [` | The account menu offers only "View website" and "Sign out". No way to change your own password, see your permissions or reach alert settings. | Add "Change password", "My notifications", "My access". |
| G01-P31 | minor | consistency | S16 | `admin_sidebar.dart:328` | `? 'CEO · SUPER ADMIN'` | Name and role shown twice on desktop, and the owner's role is written two ways ("CEO · SUPER ADMIN" / "CEO / SUPER ADMIN", `admin_topbar.dart:360`). The rail card looks clickable and is not. | One identity control, one spelling. |
| G01-P32 | minor | navigation-dead-end | S17 | `admin_topbar.dart:122` | `onTap: onGroup,` | The group word is a hidden link that jumps to the first section of the group the person can see — different per person for MANAGE. Gone below 760px. | Open the group's list, or make it plain text. |
| G01-P33 | minor | consistency | S17 | `admin_dashboard.dart:267` | `final _back = <int>[];` | Console Back/Forward arrows sit under the browser's and do different things. The trail stores row positions, so a permission change mid-session can send Back to a different section. | With real addresses the browser buttons do this; remove the extra arrows. |
| G01-P34 | major | accessibility-contrast | S17 | `admin_topbar.dart:363` | `.copyWith(fontSize: 8, letterSpacing: 1.2)),` | Text below a readable size: role under the name 8px, bell count 8.5px, rail role 9px, alert details 10.5px, sign-in labels 10.5px capitals. | A type scale with a 12px floor. |
| G01-P35 | minor | consistency | S6 | `admin_screen.dart:335` | `backgroundColor: AppColors.paper,` | A dark-mode user gets bright white sign-in, connecting and password screens first; the live value is reset whenever the console is left (`admin_dashboard.dart:329`). | Apply the saved brightness to the pre-console pages. |
| G01-P36 | minor | empty-state | S19 | `admin_dashboard.dart:674` | `'Nothing yet — leads, bookings, deadlines, '` | One small grey sentence in a 520px dialog; with a filter on, "Nothing matches that filter." and no "clear". | Designed empty state with "Clear filters". |
| G01-P37 | major | error-state | S19 | `admin_dashboard.dart:493` | `for (final n in ref.watch(notificationsProvider(me)).value ??` | While loading, and when the read fails, the list counts as empty: no red count, and the dialog says "Nothing yet". "No alerts" and "alerts could not be loaded" look the same. | Real loading and error states for the panel and a neutral bell while loading. |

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

## Must-keep behaviours found here

None of the named quotation behaviours (autosave drafts, popup-guided creation, validity indicator, KPI strip, row actions, voucher picker, print-language gate, PDF themes) live in these files. What the shell must keep:

- **Gates and order** of the 37 entries exactly as in the table (`admin_dashboard.dart:115`, `:479`); the rail only receives the filtered list.
- **Quotations for everyone, right after Dashboard** (`admin_dashboard.dart:479`).
- **`check_owner_docs.mjs` (lines 122–129)** reads section names with the pattern `_Section(Icons.<x>, '<Label>'` and group names from `group: '<NAME>'`; fewer than 20 parsed, or an owner document naming a missing section, fails the build.
- **`test/admin_menu_drawer_test.dart`** — at 960px the menu icon exists and opens the drawer through `_scaffoldKey` (`admin_dashboard.dart:306`).
- **`test/console_states_test.dart:191-231`** — these exact strings must stay in `admin_sidebar.dart`: `if (inGroup.isEmpty) continue;`, `message: widget.item.label`, `me.department.label`, `Pre-filtered, permission-visible destinations in nav order.`, `active: i == selected,`, `_CollapseToggle`, `onToggleCollapse`.
- **Golden images** `redesign-sidebar-expanded.png`, `redesign-sidebar-collapsed.png`, `redesign-topbar.png` (`test/admin_redesign_golden_test.dart:109-163`) — pin the look and the constructor parameters of `AdminSidebar` / `AdminTopBar`; regenerate deliberately.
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

Server rules these depend on: `firestore.rules:26-48` (verified email, enabled staff), `:563-579` (notifications read / read-receipt update), `:1061-1072` (a person may change only `mustChangePassword` and `notify` on their own record).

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
- S10 splits into "Connection problem" and "Confirm your email"; S11 splits into "No access yet" and "Account suspended". Both keep "Sign out".
- Phone: the same single column; nothing to change.

**B. Sign in (S6, S7) and Set your own password (S8) share one form page.**
- Two panes on desktop (brand left, form right), single column with a slim brand strip on phones.
- One field component: label above, show/hide on passwords, inline message under the field, required check before sending.
- Primary action is the one filled button under the fields ("Sign in" / "Save & Continue"), disabled with a spinner while busy.
- "Forgot password?" confirmation appears inside the form, not as a snackbar.
- S8 reports every failure, including the staff-record step.

**C. App shell (S12, S13, S14, S15, S16, S17, S18) — one navigation model.**
- An address per section under `/admin`, tab title = section name, browser Back/Forward inside the console; drop the two extra arrows.
- Rail: same gates, fewer foldable groups with plain names, a search / jump box, distinct icons, remembered collapsed state, optional small counts.
- Top bar: breadcrumb + title on the left that always fits, and a reserved slot on the right for the open section's single primary button; bell and account at the far right.
- Account menu is the one home for personal things: name, email, department, "My notifications", "Change password", "Dark mode", "View website" (new tab, live site), "Sign out".
- Keep sections alive when switching; one shared "Leave without saving?" check used by section switches, Sign out, View website and Reload.
- Phone (390px): top bar shows menu, title and bell only; drawer carries the rail plus the account actions; consider a bottom bar with the four most-used sections for that person.
- One set of breakpoints for the whole console.

**D. Notifications (S19, S20) — one side panel.**
- S19 becomes a right-side panel (full-screen sheet on phones) fed by the live list: day headings, message on its own line, time at the right, "Open" on every alert that has a record, filters kept, "Mark all read" confirming in place.
- Loading, empty ("You're all caught up", with "Clear filters" when filtered) and error ("Could not load notifications — Try again") states.
- S20 becomes a settings sheet reached from the panel and the account menu: column headings once, one row per event, a lock note on admin-disabled channels, Save that stays open and reports failure.

**E. System banner (S21).**
- One slot above the top bar for system-wide messages, styled once; "Reload now" uses the shared unsaved-work check.

**F. Layout helpers (S22).**
- Keep `AdaptiveRow`, `DualPane`, `ResponsivePage`, `MoneyText` as the start of the shared layout kit and move the shell onto them and onto one token set.
