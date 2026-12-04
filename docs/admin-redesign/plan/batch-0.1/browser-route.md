# b01 · browser-route: Route C for the seven surfaces Route A cannot draw

Read-only study, 4 Dec 2026, branch `claude/homepage-travel-redesign-lceb3b` (HEAD 7247603). Nothing was built, installed, run or edited. One network check was made (a single `curl -sI` invocation, see 4). Every claim cites file:line; things I could not settle are in section 8.

## 0. Bottom line

- Route C is feasible on this machine: Java 21 is installed, Playwright 1.63.0 and its Chromium 1243 are installed, the Firestore emulator jar host answered 200. The only missing tool is firebase-tools (not installed anywhere here).
- Do **not** reuse `tool/demo/admin-shot.mjs` as it stands. It seeds the owner's real email (`admin-shot.mjs:18`), creates that user unverified (`:36-39`) although the rules have required a verified email since 1 Oct (`firestore.rules:26-36`, commit f528cf6; the script was last changed 12 Aug, 480fad7), so every staff read it makes would be refused. It also requires firebase-admin from `functions/`, which has no node_modules here (`admin-shot.mjs:12-14`). It also relays the Firebase SDK from gstatic through node (`:83-92`), which the vendored SDK in `web/index.html:411-458` makes unnecessary. Write a new driver under `tool/shots/` (Route C beside the Route A camera), with SAMPLE identities.
- Build once into a separate folder with four defines, serve it on 127.0.0.1, and block the network in three independent layers: build defines, a Chromium host-resolver rule, and a Playwright route that only lets `http://127.0.0.1:{5055,8080,9099}` through. Then add driver rules: a fresh context per identity, no reload after sign-in, no "Forgot password?", and no mobile user agent.
- Two of the seven surfaces cannot be photographed as the plan imagines without a caveat. (a) "Awaiting access" (G01-S11) cannot be reached under today's rules by any email/password account. A new account sees "Could not check your access" (G01-S10) instead. S11 needs a test-only rules variant loaded into the emulator for that one shot. (b) At 390 px the Procurement Desk does not scroll (G05-P9), so the request row (and the send and approve dialogs behind it) may be unreachable on a phone. Fall back to opening the dialog at 1440 and resizing, and caption it as such.
- Settings is the one **section** Route A cannot draw (GR §4.5 row 37). The batch-0.1 target of "at least 222 images (37 x 2 x 3)" therefore needs Route C's Settings frames: 2 widths x 3 states. Route A alone gives 36 x 2 x 3 = 216.

## 1. Build command, and whether the build can reach the live project

### 1.1 The command

```sh
# in the batch-0.1 working copy, after the page-speed job has finished
/root/flutter-sdk/flutter/bin/flutter build web --release --no-web-resources-cdn \
  --output "$PWD/build/web-shots" \
  --dart-define=FIRESTORE_EMULATOR=127.0.0.1:8080 \
  --dart-define=AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=API_BASE=http://127.0.0.1:5055 \
  --dart-define=FORCE_SEMANTICS=true
# the implicit pub get rewrites these on this SDK (BL-baseline.md:10,44); put them back
git checkout -- pubspec.lock windows/flutter/generated_plugin_registrant.cc windows/flutter/generated_plugins.cmake
```

What each piece does:
- `FIRESTORE_EMULATOR`: `useFirestoreEmulator` runs right after `initializeApp`, with no await in between (`lib/data/firebase/firebase_bootstrap.dart:97-125`). `AUTH_EMULATOR` is only read when FIRESTORE_EMULATOR is set (`:83-88`, `:132`). Both are `const String.fromEnvironment`, so dart2js inlines them (`:120`, `:129-132`).
- `API_BASE`: the existing override hook (`lib/data/api_base.dart:8-15`, default `https://api.mavensflytravel.com`). Pointing it at the harness's own origin means adminGateway, vouchers and the Diagnostics probes go to a local stub with no CORS preflight (`lib/data/admin_api.dart:35-44`, `:152-158`; `admin_hotel_desk.dart:1111`, `:1138`).
- `FORCE_SEMANTICS`: publishes the semantics tree so flt-semantics nodes and DOM inputs exist (`lib/main.dart:20-33`, comment "the end-to-end run in tool/demo needs it"). Neither existing demo script passes it (`procurement-demo.mjs:129-131`).
- `--no-web-resources-cdn` is the pipeline's own flag (`.github/workflows/deploy.yml:138-141`). It bundles CanvasKit locally, so nothing is fetched from `www.gstatic.com/flutter-canvaskit`.
- `--output` is supported for `build web` (`/root/flutter-sdk/flutter/packages/flutter_tools/lib/src/runner/options/common_options.dart:35-43`, alias `--output-dir`, absolute path). A separate folder keeps the emulator-wired bundle away from everything that deploys or is measured. Hosting serves `build/web` (`firebase.json:4`). The Docker image builds its own (`Dockerfile:59`, `:73`; `build/` is in `.dockerignore`). precompress and check_bundle_size read `build/web` (`tool/build/precompress.mjs:30`, `tool/build/check_bundle_size.mjs:26`). `build/` is git-ignored (`.gitignore:33`).
- The Firebase JS SDK 12.15.0 ships in the build from `web/vendor/firebase/` (4 files: app, auth, firestore-pipelines, analytics). It is imported with relative paths and published as the globals the plugin checks (`web/index.html:377-458`; `firebase_core_web-3.9.1/lib/src/firebase_core_web.dart:201-236` skips the gstatic injection when `window.firebase_core` exists). The vendored version equals the plugin's (`firebase_sdk_version.dart:9`, `'12.15.0'`; `firebase-app.js` contains "12.15.0").

Post-build guards (cheap greps the driver runs before starting):
- `127.0.0.1:8080` and `127.0.0.1:9099` must be in `build/web-shots/main.dart.js`, because the bootstrap is imported by `main.dart:17`.
- `127.0.0.1:5055` must be in some `build/web-shots/*.js`.
- `api.mavensflytravel.com` must be in none (its only source is `api_base.dart:14`).
- `build/web-shots/vendor/firebase/firebase-app.js` and `build/web-shots/canvaskit/` must exist.
- `build/web/main.dart.js`, if present, must NOT contain `127.0.0.1:8080`. The deployable folder stays clean.

### 1.2 Could such a build ever talk to the live project?

The live identifiers stay compiled in whatever the defines (`firebase_bootstrap.dart:22-33`, passed to `initializeApp` at `:97-107`): apiKey, authDomain `mavensfly.firebaseapp.com`, projectId `mavensfly`, storageBucket, appId, measurementId. So the honest answer is **yes in principle, through specific paths; no in practice with the layers in 1.4**.

| Channel | Redirected by the defines? | Residual live path | Evidence |
|---|---|---|---|
| Project id | No. It stays `mavensfly`. The emulators must therefore run with `--project mavensfly`, as both demo scripts do (`admin-shot.mjs:4-5`, `procurement-demo.mjs:20-21`), so that browser data, seed data and the rules line up. | none by itself | `firebase_bootstrap.dart:27` |
| Firestore | Yes. The emulator is wired synchronously after initializeApp, before any provider can run. | none found. A request to `firestore.googleapis.com` would mean the wiring failed, and the run must abort. | `firebase_bootstrap.dart:108-125` |
| Auth | **Only once someone signs in through the form.** `useAuthEmulator` is called inside `_signIn` only. | (i) A persisted session: on start-up the Auth SDK reloads a stored user against identitytoolkit, before the emulator is wired (vendored `firebase-auth.js`, `reloadAndSetCurrentUserOrClear`). (ii) "Forgot password?" before any sign-in attempt calls `sendPasswordResetEmail` against the LIVE Auth API. (iii) A mobile, Safari or iOS user agent makes the Auth SDK load `https://mavensfly.firebaseapp.com/__/auth/iframe` at start-up (`get _shouldInitProactively(){return _isMobileBrowser()\|\|_isSafari()\|\|_isIOS()}`). | `admin_screen.dart:216-239` (wiring `:224-229`), `:241-249` (forgot password), `:40-55` (authStateChanges watched first); `firebase_auth_web-6.2.5/lib/src/interop/auth.dart:22-36` (browserPopupRedirectResolver), `:778-779` |
| Storage | Not used. There is no firebase_storage in the pubspec. Documents are data URIs in Firestore. | none | `pubspec.yaml:18-38`; storageBucket only as config `firebase_bootstrap.dart:28`; `grep firebasestorage lib/` finds only that line |
| Functions | Not used. There is no cloud_functions; the backend is plain HTTP on kApiBase. | none | `api_base.dart:1-15` (cloudfunctions only in a comment, `:5`) |
| HTTP gateway / API | Yes, by API_BASE. | Without the define everything goes to `https://api.mavensflytravel.com` with the emulator-issued ID token. | `admin_api.dart:29-44`, `:146-158`; `admin_hotel_desk.dart:1108-1176`, `:1326`, `:1357` |
| Tags / analytics | No. | The GTM snippet (GTM-55QKTLFW) loads on every page, /admin included. Meta Pixel and GTM are injected at boot if `settings/marketing` holds IDs. Analytics is lazy (public pages only), but if created it calls firebaseinstallations and firebase.googleapis.com for the live app. | `web/index.html:10-14`, `:253-254`; `main.dart:65-77`; `lib/core/analytics.dart:14-18`; vendored `firebase-analytics.js` (hosts listed in 1.3) |

### 1.3 Every outside host the app would call, and what stops it

The hosts come from literal URLs in lib/ (`grep -rhoE "https?://..." lib/`), the vendored SDK and index.html.

| Host | Who calls it, when | Stopped by |
|---|---|---|
| www.googletagmanager.com | `web/index.html:10-14` on every load; `main.dart:75-76` gtmInit if `settings/marketing.gtmId`; analytics gtag | L2 + L3 (+ seed keeps gtmId empty) |
| www.google-analytics.com and other GA hosts | fired by GTM / GA4 tags | never loaded (GTM blocked); L2 + L3 |
| connect.facebook.net | Meta Pixel if `settings/marketing.metaPixelId` (`main.dart:69-74`) | seed keeps it empty; L2 + L3 |
| fonts.gstatic.com, fonts.googleapis.com | preconnect `index.html:60`; CanvasKit glyph fallback; google_fonts runtime fetch for a weight that is not bundled (bundled faces: `pubspec.yaml:57-60`, `:101-104`) | L2 + L3. Log it: a blocked font means a picture may show fallback text |
| www.gstatic.com (`firebasejs/12.15.0/*`, `flutter-canvaskit/*`) | preconnect `index.html:75`; CDN fallback only if the vendored SDK fails (`index.html:451-454`) or if built without `--no-web-resources-cdn` | L2 + L3. **Abort the run if seen** (the bundle is not self-contained) |
| firestore.googleapis.com | preconnect `index.html:76`; real traffic only if the emulator wiring failed | L2 + L3. **Abort the run if seen** |
| identitytoolkit.googleapis.com, securetoken.googleapis.com | Auth before `useAuthEmulator` (1.2 i-ii) | driver rules + L2 + L3. **Abort if seen** |
| mavensfly.firebaseapp.com (authDomain) | Auth iframe with a mobile, Safari or iOS UA, or popup/redirect | desktop UA only + L2 + L3. **Abort if seen** |
| apis.google.com, www.google.com/recaptcha | Auth popup (gapi) and reCAPTCHA code paths in the vendored SDK; not used by email/password | L2 + L3 |
| firebaseinstallations.googleapis.com, firebase.googleapis.com | Analytics, if instantiated (vendored `firebase-analytics.js`) | L2 + L3. **Abort if seen** (that is the live app) |
| api.mavensflytravel.com | kApiBase default | API_BASE define + L2 + L3. **Abort if seen** |
| mavensflytravel.com | "Preview / open live page" (`admin_marketing.dart:326-330`); footer links | never tapped + L2 + L3 |
| docs.google.com, sheets.googleapis.com | sheet sync (`lib/data/sheets/sheets_sync.dart:258`, `:271-278`); "open sheet" in routing (`campaign_routing_panel.dart:480`) | never tapped; no sheetConnections seeded; L2 + L3 |
| script.google.com | Ramadan enrol form (public page, `ramadan_enrol_service.dart:20`) | not on /admin; L2 + L3 |
| images.unsplash.com | public imagery (`brand_images.dart:5`, `visa_countries_data.dart:7`) | not on the seven surfaces; L2 + L3 |
| wa.me, drive.google.com, www.google.com/maps, social links | url_launcher on tap only | never tapped; L2 + L3 |

### 1.4 The blocking layers

- **L1 build:** the four defines in 1.1, the vendored SDK, `--no-web-resources-cdn`, and `build/web-shots` (never deployed).
- **L2 Chromium network:** launch with `--no-proxy-server` and `--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1`, plus the existing `--no-sandbox --lang=en-US --enable-unsafe-swiftshader` (`admin-shot.mjs:73-74`). This layer matters because the preconnect and dns-prefetch hints in `index.html:60`, `:75-80` open connections that **Playwright routing never sees**, and two of them are firestore.googleapis.com and www.gstatic.com.
- **L3 Playwright:** `browser.newContext({ serviceWorkers: 'block', ... })`, then `context.route('**/*', r => allowed(r) ? r.continue() : (log(r), r.abort()))`. `allowed` means protocol `http:` and host in `{127.0.0.1:5055, 127.0.0.1:8080, 127.0.0.1:9099}`. Without `serviceWorkers: 'block'`, requests made by a service worker bypass routing. The app unregisters service workers anyway (`web/flutter_bootstrap.js:11-15`). The context route also covers popups.
- **L4 driver rules:**
  - A fresh context for every (identity, width, theme).
  - Never reload or `goto` a signed-in page; navigate by taps only.
  - Never tap "Forgot password?", "Preview / open live page" or any external link.
  - Desktop user agent only; use a plain `viewport: {width: 390, height: 844}` and **never** a Playwright device descriptor (an iPhone or Android UA would trigger 1.2 iii).
- **L5 verdict:** the run exits non-zero and the pictures are discarded if any blocked URL matches `*.googleapis.com`, `*.firebaseapp.com`, `*.web.app`, `*mavensflytravel.com`, or `www.gstatic.com/(firebasejs|flutter-canvaskit)`. It also fails if the Auth emulator's banner `p.firebase-emulator-warning` is **absent** after sign-in, which proves `connectAuthEmulator` ran (vendored `firebase-auth.js`, `emitEmulatorWarning`; FlutterFire passes no `disableWarnings`, `auth.dart:778-779`). Hide the banner afterwards with an init-script style `.firebase-emulator-warning{display:none!important}`, because it is `position:fixed; bottom:0; z-index:10000` and would cover every picture. GTM and font aborts are expected and only counted.
- **L6 processes:** firebase-tools runs with no credentials. There is no `.firebaserc`, no ADC file, and GOOGLE_APPLICATION_CREDENTIALS and FIREBASE_TOKEN are unset; also unset `CLOUDSDK_AUTH_ACCESS_TOKEN` for that process. Allowed commands are only `firebase setup:emulators:firestore` and `firebase emulators:exec`: never `login` or `deploy`, never `--token`. Optional, to verify on first run: give `emulators:exec` `HTTPS_PROXY=http://127.0.0.1:9` once the jar is cached, so the CLI itself has no route out. The driver's own node process only talks to 127.0.0.1; it seeds by REST, see 2.0.

## 2. Seed data (all SAMPLE, D3-Q2), kept in `tool/shots/` only

### 2.0 Identities, conventions and how to seed

Conventions:
- Every name starts with `SAMPLE`.
- Emails end in `@example.invalid` (the existing test identity uses `demo@example.invalid`, `admin_redesign_golden_test.dart:32-37`).
- Phones are `00000000000`.
- Amounts are round (100,000 / 200,000 ...).
- Numbers use the real formats on 31 Dec 2099: requests `MF-REQ-20991231-0001` (the demo checks `/^MF-REQ-\d{8}-\d{4}$/`, `procurement-demo.mjs:336`); bookings `MF-BKG-991231-000001` (`lib/data/doc_numbers.dart:5-16`, `:74`, prefix-YYMMDD-6 digits).
- Dates are relative to the run (now ± N days) so that "days to travel" reads naturally.
- Populated frames get a small DOM tag "SAMPLE DATA · test harness" (fixed, bottom right, pointer-events none) injected just before the screenshot. The tag lives in the page, not in the console code.

Identities: the password is generated per run and never written down.
- `sample.owner@example.invalid`
  - Auth user with **emailVerified: true**.
  - `staff/sample.owner@example.invalid` = `{name:'SAMPLE Owner', department:'super', role:'systemAdmin', enabled:true, mustChangePassword:false, isTestAccount:true}`.
  - `department:'super'` gives the owner's screens in the client (`_superOnly`, `admin_dashboard.dart:87`; Department id `'super'`, `cms_models.dart:6`; Settings is `_superOnly`, `:249-250`; the desk's Settings hub uses the same test, `admin_hotel_desk.dart:2574-2575`).
  - `role:'systemAdmin'` plus a verified email passes `isStaff()`/`hasPerm()` in the rules (`firestore.rules:43-48`, `:105-118`).
  - It is NOT `isSuperAdmin()`, which is a hard-coded list of two real addresses (`:30-36`, mirrored client-side `admin_providers.dart:18-21`). Consequences: every read the seven surfaces make is allowed (list in 2.8); settings writes are refused (`:832-835`), which is fine because the driver never saves; `isAccounts()` reads are refused (`:641-647`), so the landing Dashboard's money tiles may show permission errors. That screen is not one of the seven.
- `sample.newstaff@example.invalid`
  - Auth user with emailVerified **false**, which is what User Management creates.
  - `staff/...` = `{name:'SAMPLE New Staff', department:'sales', role:'staff', enabled:true, isTestAccount:true}`.
  - Gives G01-S9/S10 under the real rules (2.6).
- `sample.noaccess@example.invalid`: Auth user with emailVerified true and **no** staff doc. Gives G01-S11, but only with the rules variant (2.6).

How to seed, with no firebase-admin needed:
- Firestore: REST with `Authorization: Bearer owner` (bypasses rules) to `http://127.0.0.1:8080/v1/projects/mavensfly/databases/(default)/documents/<col>/<id>`, values typed as stringValue, integerValue, booleanValue, arrayValue, mapValue and so on. Dates are ISO strings, as the app stores them.
- Clear first with `DELETE http://127.0.0.1:8080/emulator/v1/projects/mavensfly/databases/(default)/documents`, the endpoint the rigs use (`tool/rules/fresh.mjs:47-58`).
- Auth: the emulator's admin create `POST http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/projects/mavensfly/accounts` with `Bearer owner` and `{email,password,emailVerified}`. **Exact shape to verify on first run.** The fallback is firebase-admin `createUser({emailVerified:true})` from `server/node_modules` after `(cd server && npm ci)`, which the rigs need anyway (`deploy.yml:313-321`).
- Assert `FIRESTORE_EMULATOR_HOST` and `FIREBASE_AUTH_EMULATOR_HOST` point at 127.0.0.1 before any write; `emulators:exec` sets them.

### 2.1 Sign-in form (G01 login)

- No data needed.
- The 1440 layout is two panes when width ≥ 940 (`admin_screen.dart:333-345`).
- The ops panel shows a PKT clock that ticks every 30 s (`admin_screen.dart:519-530`), so the picture carries the capture time.
- The email field autofocuses (`:376`), so the gold focus ring and a blinking caret drawn on canvas may or may not appear.
- Optional "error" frame: type a wrong password. `_signIn` wires the emulator first (`:224-229`), so the friendly message comes from the emulator (`:188-212`).

### 2.2 Settings first screen (section 37)

- Reads, all `isPublicSetting || isStaff` (`firestore.rules:817-835`):
  - `settings/branding` (`admin_providers.dart:442-448`)
  - `settings/payment` (`lib/data/repositories.dart:92-100`)
  - `settings/currency` (`lib/core/currency/app_currency.dart:39-53`)
  - `settings/notifications` (`lib/data/notifications.dart:196-203`)
  - `settings/marketing`, a direct ungated read in `initState` (`admin_settings.dart:740-748`)
- State **empty**: no settings docs.
- State **SAMPLE**, written by REST mid-run:
  - `payment {bankName:'SAMPLE Bank (not real)', accountTitle:'SAMPLE ACCOUNT', iban:'PK00 SAMP 0000 0000 0000 0000', cardEnabled:false}`
  - `currency {usd:100, sar:100, gbp:100, aed:100}`
  - `notifications {ceoWhatsApp:'00000000000', whatsappEnabled:true, pushEnabled:true, emailEnabled:true, mutedTypes:[]}`
  - `marketing {metaPixelId:'', gtmId:''}`. Keep both empty on purpose: if set, `main.dart:69-77` injects Meta and GTM scripts at boot.
  - Field names come from `admin_settings.dart:71-74`, `:173-175`, `:223`, `:507-512`, `:745-746`.
- State **connection lost**: `context.setOffline(true)` before Settings is first opened in that context.

### 2.3 Booking detail

Reads, all `hasPerm('bookings.view')` / `invoices.view` (`firestore.rules:901-948`, `:608-609`):
- `confirmedBookings/{n}` (`booking_providers.dart:60-70`)
- `/timeline` ordered by `at` (`booking_detail.dart:740-760`)
- `/documents` (`booking_documents.dart:172-183`)
- `invoices` (`admin_providers.dart:416`)

`MF-BKG-991231-000001`:
- Header: `{number, stage:'processing', customerName:'SAMPLE Customer A', phone:'00000000000', email:'sample.customer.a@example.invalid', dept:'umrah', assignedTo:'sample.owner@example.invalid', requestRef:'MF-REQ-20991231-0001'}`.
- `components:[`
  - `{id:'c1', kind:'flight', status:'confirmed', pax:2, sellPkr:200000, costPkr:180000, supplierName:'SAMPLE Airline', supplierRef:'SAMPLE-PNR', startAt:+30d, endAt:+30d, deadlines:[{kind:'ticketing', at:+5d}]}`
  - `{id:'c2', kind:'hotel', status:'requested', ...300000/270000}`
  - `{id:'c3', kind:'visa', status:'draft', ...100000/90000}]`
- `tasks:[{code:'sample', title:'SAMPLE task: collect passport copies', state:'pending', dueAt:+3d, componentId:'c3', blocking:true}]`.
- `notes:'SAMPLE booking'`, `createdAt/confirmedAt/updatedAt` ISO, `travelStartAt/travelEndAt/nextDeadlineAt`, `vouchers:{}`.
- Field list: `booking_crm.dart:968-1010`; component keys from `BookingComponent.fromMap`; kinds from `booking_spec.dart:572-582`.
- `/timeline/t1..t3`: `{at, what:'SAMPLE: booking created', detail:'', by:'sample.owner@example.invalid'}`.
- `/documents/d1`: `{slot:'passport', componentId:'c1', label:'SAMPLE passport (blank)', fileName:'sample.png', mime:'image/png', sizeBytes:68, uploadedBy, uploadedAt}`. Slot keys per kind: `booking_spec.dart:229-233` (flight: passport, eticket, itinerary), `:281-283`, `:335-343`. Fields: `booking_documents.dart:85-98`. The other slots show MISSING.
- `updatedAt` is required, because the list orders by it (`booking_providers.dart:44-55`).

Bare booking `MF-BKG-991231-000002`: `{stage:'confirmed', customerName:'SAMPLE Customer B', components:[]}`. Its documents panel says "Add a service and the paperwork it needs appears here." (`booking_documents_panel.dart:73`).

### 2.4 Lead detail and its documents

- Leads come from `inquiries` + `bookings`, both ordered by `createdAt` (`admin_providers.dart:213-237`, `_leadFromBooking` `:298-316`). Raw keys are read by Lead (`cms_models.dart:920-1060`).
- `bookings/sample-lead-a`: `{customerName:'SAMPLE Customer D', phone:'00000000000', email:'sample.customer.d@example.invalid', packageTitle:'SAMPLE package', travelers:2, notes:'SAMPLE', dept:'umrah', crmStatus:'new', createdAt: -2d}`. **No `followUpAt`.** A due follow-up makes the console write `followupNotified` and push a notification as soon as leads load (`admin_dashboard.dart:352-358` → `admin_providers.dart:918-955`).
- `bookings/sample-lead-a/documents/{d1,d2}`: `{title:'SAMPLE passport scan', fileName:'sample-passport.png', data:'data:image/png;base64,<1x1 blank png>'}` and a `data:application/pdf;base64,...` one, both read by `admin_leads.dart:1534-1585`.
- `bookings/sample-lead-b` with no documents gives "No documents were uploaded with this booking." (`admin_leads.dart:1546-1548`).
- Rules: `hasPerm('bookings.view')` (`firestore.rules:859-890`); notes need `bookings.view` or `crm.view` (`:869-873`).

### 2.5 Marketing campaign routing panel

Reads:
- `marketingPages` list (`admin_marketing.dart:50-62`; rules `firestore.rules:388-407`, list on `marketing.view`)
- `campaignRouting` (`admin_marketing.dart:37-48`; rules `:417-421`)
- `vendors` ordered by name (`admin_hotel_desk.dart:75-84`)
- `staff` (`admin_providers.dart:127`)

Seed:
- `marketingPages/sample-campaign-a`: `{slug, internalName:'SAMPLE campaign A (routed)', status:'draft', serviceKey:'flight', draft:{}, published:{}, seo:{noindex:true}, views:0, leads:0, waClicks:0, updatedAt}`. Keys: `MarketingPage.fromMap`.
- `campaignRouting/sample-campaign-a`: `{serviceKey:'flight', name:'SAMPLE routing', leadDept:'ticketing', assignTo:['sample.owner@example.invalid'], notifyOnLead:true, mode:'campaignVendors', vendorIds:['sample-vendor-1'], sheetId:'', sheetUrl:'', sheetTab:'', maxVendors:1, slaHours:24, sheetEnabled:true, waEnabled:true, marginPct:0, lastSyncAt:''}`. Fields from `marketing_page.dart:296-345`.
- `marketingPages/sample-campaign-b` with no routing doc gives mode none, the loud "reaches nobody" banner (`campaign_routing_panel.dart:1-11`, `:116`).
- Never use slug `saudi-promo-tickets`; the editor treats it specially (`admin_marketing.dart:684-699`).

### 2.6 "Awaiting access" lockout

- Under the real rules `staff/{email}` is readable only by `isStaff()` (`firestore.rules:1007-1008`), and isStaff needs the doc to exist, `enabled == true` and a verified email (`:43-48`). A non-staff account is therefore refused. `_staffRecordStream` retries 5 times, 400+800+1600+3200 ms (`admin_providers.dart:74-94`), then errors.
- The console then shows **"Checking your access…" (G01-S9, `admin_dashboard.dart:374-389`) for about 6 s, then "Could not check your access" (G01-S10, `:394-430`)**. "Awaiting access" (G01-S11, `:432-468`) needs `me == null` with no error, which happens only for an account with no email (`admin_providers.dart:53-54`) or a successful read of a missing or disabled doc, which the rules forbid.
- The audit already says this for switched-off accounts (`docs/admin-redesign/audit/G01-shell-navigation-login.md:388`, G01-P10). I find it also holds for brand-new accounts.
- Plan:
  - Photograph S9 and S10 with `sample.newstaff` under the real rules: the truthful "before".
  - Photograph S11 with `sample.noaccess` after loading a **test-only rules variant**, the real file plus `match /staff/{email} { allow get: if request.auth != null && request.auth.token.email == email; }`, through the emulator's `PUT /emulator/v1/projects/mavensfly:securityRules`. That endpoint shape is to verify on first run. Restore the real rules after, and caption the frame "reachable only with a rules change".
  - S11 renders the signed-in email (`:452`), so the SAMPLE address appears on screen.

### 2.7 Procurement sub-dialogs (health, send, approve, vendor sheet)

Reads, rules `procurement.view` / `isStaff` (`firestore.rules:282-310`, `:364-380`, `:438-444`, `:484-485`):
- `hotelRequests` by `createdAt` (`admin_hotel_desk.dart:62-67`)
- `hotelQuotes` by `respondedAt` (`:185-194`)
- `vendors`
- `settings/currencyRates` (`:131-136`), `settings/margins` and `settings/serviceRegistry` (`:141-171`)
- `settings/integrations`, `settings/notifications`, `vendorWaTemplates` (Diagnostics `:1178-1240`)
- `requestFanout/hotelRequests_<id>` (send ledger `:3040-3041`)

Seed. Keys come from `HotelRequest.fromMap`, `VendorQuote.fromMap` (`lib/data/models/hotel_procurement.dart:57`, `:326`) and `Vendor.fromMap` (`lib/data/models/vendor.dart:27`).
- `hotelRequests/sample-req-1`: `{number:'MF-REQ-20991231-0001', service:'hotel', customerName:'SAMPLE Customer C', phone:'00000000000', email:'sample.customer.c@example.invalid', country:'SAMPLE country', city:'SAMPLE city', hotelName:'SAMPLE Hotel', checkIn:+30d, checkOut:+37d, rooms:1, adults:2, children:0, stars:4, mealPlan:'Room only', budgetPkr:0, notes:'SAMPLE request', status:'QUOTATIONS_RECEIVED', timeline:[], createdAt:-1d, fanout:{done:true, delivered:1, deliveryFailed:false, vendors:[]}}`.
- `hotelQuotes/sample-vendor-1_MF-REQ-20991231-0001`: `{requestNumber, vendorId:'sample-vendor-1', vendorName:'SAMPLE Supplier 1', available:true, rate:100000, currency:'PKR', ratePkr:100000, rateBasis:'total', notes:'SAMPLE quote', status:'pending', respondedAt:now, syncedAt:now, validity:+7d}`. A second quote from `sample-vendor-2` at 120000 means the approve dialog can say "cheapest". Approve is shown only for `status=='pending'` and enabled on `available` (`admin_hotel_desk.dart:5094-5097`, `quote_status.dart:17-22`). PKR avoids the "cost unknown" refusal (`:5120-5129`).
- `vendors/sample-vendor-1`: `{name:'SAMPLE Supplier 1', phone:'00000000000', email:'sample.supplier.1@example.invalid', enabled:true, includeInFanout:true, services:['hotel','flight'], tier:'preferred', sheetId:'SAMPLE-sheet-id', syncHealthy:true, quotesCount:1, acceptedCount:0}`.
- `vendors/sample-vendor-2`: WhatsApp-only, with `sheetId:''`.
- `settings/integrations {gatewayUrl:'SAMPLE-not-a-gateway', sheetToken:'SAMPLE-TOKEN', pullMinutes:5}`. Never called by the browser; displayed by Diagnostics and Sheet codes (`:1180-1196`, `:1593-1625`).
- `settings/notifications` adds `{twilioConfigured:true, twilioFromDisplay:'SAMPLE sender'}` (`:1200-1205`).
- `vendorWaTemplates/sample-1 {event:'request.new', enabled:true}` (`:1212-1240`).
- `requestFanout/hotelRequests_sample-req-1 {at, vendors:[{name:'SAMPLE Supplier 1', sheet:'ok'}]}` (`:3195-3255`).

API stub, served by the harness on 127.0.0.1:5055, the same origin as the app (synchronous answers, no `jobId`, so `adminGateway` returns at once, `admin_api.dart:55-59`):
- `GET /healthz` → `{ok:true, uptimeSec:86400, email:'smtp', emailVerifiedAt:'2099-12-31T00:00:00Z', aiExtraction:'configured'}`, read at `admin_hotel_desk.dart:1108-1131`.
- `GET /healthz/reads?limit=3` → `{projectedPerDay:1000, observedHours:24, top:[{site:'SAMPLE', docs:100}]}`, read at `:1135-1158`.
- `POST /admin/gateway`:
  - `testGateway` → `{ok:true, reachable:true, auth:'valid', version:'SAMPLE'}` (`:1161-1176`)
  - `listVendorSheets` → `{ok:true, sheets:[{id:'SAMPLE-sheet-id'}]}` (`:1326`)
  - `auditVendorSheets` → `{ok:true, sheets:[]}` (`:1355-1365`)
  - anything else → `{ok:true}`, no side effects.
- A "down" mode answers 503 for the Diagnostics error-state frame.

### 2.8 Every read above is allowed for `sample.owner` under the real rules

The applicable rule lines are given per surface in 2.2-2.7. The only refusals for this identity are `isSuperAdmin`-only or `isAccounts` collections: notificationOutbox and internalMessages (`firestore.rules:581-589`, System Logs) and fin* (`:641-800`, Accounting). None is read by the seven surfaces.

## 3. Navigating the CanvasKit app (FORCE_SEMANTICS build)

### 3.0 Driver primitives

- **Ready-wait:** poll a `pageText()` that walks aria-label, input values and leaf text, piercing shadow roots (copy `procurement-demo.mjs:306-325`). Cap it at 90 s instead of fixed 26-30 s sleeps (`admin-shot.mjs:97`, `procurement-demo.mjs:42`).
- **Labels:** Flutter web puts a node's label in `aria-label` when it has children and in DOM text when it is a leaf. A tooltip is prepended to the label (`/root/flutter-sdk/flutter/engine/src/flutter/lib/web_ui/lib/src/engine/semantics/label_and_value.dart:458-516`, `:622-644`). So match both `[aria-label="X"]` and exact leaf text.
- **Tap:** walk up to the nearest element with `flt-tappable` (set on every node with a tap action, `.../semantics/tappable.dart:68`) and `dispatchEvent('click')`. That is the path the demo found Flutter turns into SemanticsAction.tap (`procurement-demo.mjs:275-283`). It is more precise than clicking every node that contains the text (`admin-shot.mjs:112-118`).
- **Typing:** click `input` nth(0) and nth(1), wait 350 ms, `keyboard.type` with a 25 ms delay. The login captions are separate Text widgets, so the inputs have no label (`procurement-demo.mjs:422-431`; `admin_screen.dart:283-326`).
- **Lazy lists:** the rail is a `ListView` (`widgets/admin_sidebar.dart:81-87`), which builds only what is near the viewport. "Settings" is the last MANAGE row (`admin_dashboard.dart:249-250`), so wheel-scroll over the rail before looking for it: rail 248 px wide (`admin_sidebar.dart:72`), drawer 264 px (`admin_dashboard.dart:532`). Restrict rail hits to x < 260.
- **Theme:** `context.addInitScript(() => localStorage.setItem('mf.console.dark', '1'))` for dark. The key is at `lib/core/design/console_palette.dart:215-238`, read in AdminDashboard.initState (`admin_dashboard.dart:314`). The sign-in page uses static AppColors (`admin_screen.dart:335`), so it looks the same in dark.
- **Context options:** `viewport {1440,900}` and `{390,844}`; `deviceScaleFactor: 2`, to match Route A's `pixelRatio: 2.0` (GR §4.1); `locale 'en-US'`; `timezoneId 'Asia/Karachi'`; `serviceWorkers 'block'`; desktop UA.
- **Reduced motion:** a 390 pass with `reducedMotion: 'reduce'` covers PLAN.md:1208. Flutter web maps it to `disableAnimations` (`.../engine/platform_dispatcher.dart:1354-1367`).
- **Throw detection:** "The console failed to render" (`lib/core/routing/app_router.dart:695-760`; FlutterError.onError replaces the whole console) and any console error line are a frame failure, which is the batch's "without a screen throwing" test.
- **Screenshots:** `page.screenshot({animations:'disabled'})` after the marker text plus 1.5 s; move the mouse to (0,0) first to avoid hover tints (`widgets/app_table.dart:829`).

### 3.1 Per surface: taps and markers

| Surface | 1440 x 900 path | 390 x 844 path | Ready marker | Notes |
|---|---|---|---|---|
| Sign-in form | goto `/admin`, wait | same | "Sign in" + "Forgot password?" (`admin_screen.dart:364`, `:466-470`) | Never tap "Forgot password?" |
| Sign in | input 0 = email, input 1 = password, Enter | same | top bar / "Dashboard" | then assert the emulator banner and hide it |
| Settings | scroll rail; tap "Settings" | tap `[aria-label="Open navigation"]` (`widgets/admin_topbar.dart:104-107`), scroll the drawer, tap "Settings"; the drawer closes itself (`admin_dashboard.dart:516-519`) | "Settings", "Brand Logo" (`admin_settings.dart:316`, `:324`) | first screen only; optional extra wheel frames |
| Booking detail | rail "Booking CRM" (`admin_dashboard.dart:128-130`); tap the SAMPLE row, which opens the side peek at ≥1180 px; tap "Open" (`app_table.dart:980-984`, `:1031-1043`) | row tap opens a bottom sheet (`app_table.dart:985-995`); tap "Open" | "DOCUMENTS" (`booking_documents_panel.dart:50`), "HISTORY" (`booking_detail.dart:751`) | dialog not barrier-dismissible; close with "Close" (`booking_detail.dart:33-41`, `:127-129`) |
| Lead detail + documents | rail "Leads & CRM"; row; "Open" (`admin_leads.dart:391-394`); then "Documents" (`:1249-1256`) | same via drawer and sheet | "Customer documents" (`:1531`) | two frames: lead dialog, documents dialog; plus lead B (empty) |
| Routing panel | rail "Marketing Pages"; on the SAMPLE A card tap `[aria-label="Edit content & settings"]` (`admin_marketing.dart:335-337`) | same via drawer | "Campaign routing" (`campaign_routing_panel.dart:113-114`) | leave with "Cancel", never "Save draft" (`admin_marketing.dart:1534-1540`); never tap "Preview / open live page" |
| Diagnostics (health) | rail "Procurement Desk"; "Diagnostics" (`admin_hotel_desk.dart:2218-2223`) | same; it sits in the header Wrap | rows leave "checking…" (`:1080-1094`) | stub-ok and stub-down frames |
| Send | desk "REQUESTS" tab (`:2385`); SAMPLE row; "Open" (`:2483-2486`); "Send to vendors" (`:4019-4022`) | **may be unreachable**: G05-P9, nothing scrolls and there is no room for the table at 390 (`audit/G05-procurement-desk-1.md:322`) | dialog title (`:3121`) | photograph before its own send button; never tap `[aria-label="Send to vendors now"]`, it writes at once (`:3514-3531`) |
| Approve | in the request dialog, "Approve" on the SAMPLE 1 quote (`:5094-5097`, `:5303-5307`) | as Send | "Approve this quotation?" (`:4492`) | then "Cancel" (`:4548-4550`); never confirm |
| Vendor sheet | desk "VENDORS" tab (`:2386`); `[aria-label="Edit"]` on SAMPLE Supplier 1 (`:5787-5795`); scroll the dialog to the Gateway panel | via drawer | "Create sheet", "Re-share" (`:7649`, `:7688`) | no build-time network in `_VendorDialog` (calls only in handlers `:6433`, `:6560-7094`) |
| S9/S10 lockout | fresh context, sign in as `sample.newstaff`; screenshot at about 1 s (S9) and about 10 s (S10) | same | "Checking your access…" / "Could not check your access" | real rules |
| S11 lockout | rules variant in; fresh context, sign in as `sample.noaccess` | same | "Awaiting access" (`admin_dashboard.dart:447`) | restore rules; caption |

Fallback when a 390 path is not reachable today: open at 1440, then `page.setViewportSize({width:390, height:844})`. The dialog stays open and re-lays itself out. Caption it "reached by resizing; a phone cannot reach it today (G05-P9)" and record that in the manifest.

## 4. Tools available here (checked 4 Dec)

- **Java:** OpenJDK 21.0.13.1 at `/usr/bin/java`, JAVA_HOME `/usr/lib/jvm/java-21-openjdk-amd64`. That meets firebase-tools' Java 21 minimum (`deploy.yml:279-290`).
  - `JAVA_TOOL_OPTIONS` sets an https proxy with nonProxyHosts covering `127.0.0.1|localhost`, so emulator loopback traffic is not proxied.
  - `_JAVA_OPTIONS` disables two base64 intrinsics; keep it.
  - `java -version` prints "Picked up ..." lines before the version line. I could not confirm that firebase-tools' version parser tolerates them, because its source is not on this machine. If the check misfires, unset `JAVA_TOOL_OPTIONS` for that one process.
- **firebase-tools:** not installed. There is no global package, no npx cache, no copy in any node_modules (`find / -maxdepth 6 -name firebase-tools` found nothing), and no `~/.cache/firebase/emulators`. It has to be installed: `npm install -g firebase-tools@<pinned>` (the pipeline installs it unpinned, `deploy.yml:276-277`).
- **npm registry:** `registry.npmjs.org` is on the NO_PROXY list, so it is reached directly. The npm cache holds 423 registry responses fetched at 2 Dec 2026 23:16:52 UTC (`~/.npm/_cacache` index; firebase-admin, express, node-cron, nodemailer among them), so the registry answered from this container two days ago. The registry line of my one `curl -sI` was cut off by my own output truncation, and I did not repeat the request to stay within the single-check limit. So reachability **today** is very likely but unconfirmed.
- **Emulator jar host:** `curl -sI https://storage.googleapis.com/firebase-preview-drop/emulator/cloud-firestore-emulator-v1.19.8.jar` → **200**, content-length 63,634,791, 0.29 s (through the agent proxy).
  - The URL pattern is from my knowledge of firebase-tools' `downloadableEmulators.ts`, not from local source.
  - v1.19.8 is an older known version used as a probe. The version a fresh firebase-tools requests is unknown until it is installed; `firebase setup:emulators:firestore` prints it.
  - The Auth emulator is part of firebase-tools (no download). The UI emulator is off (`firebase.json:165`).
- **Playwright:** `npm ls -g` → `playwright@1.63.0 -> /opt/node-tools/node_modules/playwright`. `/opt/node22/lib/node_modules/playwright` is a symlink to it, so the import path in `admin-shot.mjs:11` resolves. `PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers` holds `chromium-1243` (Chrome for Testing 153.0.8010.12, the revision in `playwright-core/browsers.json`) plus `chromium_headless_shell-1243`; `/opt/pw-browsers/chromium` links to it.
- **Node:** v22.23.5 (`/opt/node22`; the pipeline uses 20).
- **firebase-admin:** absent (no `functions/node_modules`, no `server/node_modules`). REST seeding avoids it; `(cd server && npm ci)` brings it.
- **Ports:** 8080, 9099, 5055, 4400, 4500 and 9150 were free at the time of the check (`ss -ltn`). 8080 and 9099 are compiled into the build, so if another job takes them, wait.

## 5. Order of steps and rough time

All of this runs after the page-speed measurement, in the batch-0.1 copy, with nothing pushed.

1. **Preflight** (seconds): java, node, Playwright, Chromium, free ports, `build/web` not emulator-wired.
2. **Tools** (1-3 min, network): `npm i -g firebase-tools@<pin>` and `firebase setup:emulators:firestore`, which caches the jar (about 64 MB).
3. **Build** (about 2-4 min, CPU heavy; BL measured 94 s for the plain release build, `BL-baseline.md:25`): the command in 1.1, then restore the lock files, then the post-build greps.
4. **Rules baseline** (independent of the pictures, unknown duration; estimate 5-15 min plus 1-2 min for npm ci):
   ```sh
   (cd tool/rules && npm ci)
   (cd server && npm ci)
   NODE_PATH=$PWD/server/node_modules firebase emulators:exec --only firestore \
     --project mavensfly-rules-test "cd tool/rules && node --test --test-concurrency=1 *.test.mjs"
   ```
   This is exactly `deploy.yml:313-321`; there are 76 rigs (`ls tool/rules/*.test.mjs`). Record pass and fail per rig. Running it first also proves the emulator works here.
5. **Route C run**: `firebase emulators:exec --only firestore,auth --project mavensfly "node tool/shots/<route-c-driver>.mjs"`. Inside the driver: clear the emulators, seed, start the static server and stub on :5055, and drive:
   - 4 owner contexts (2 widths x 2 themes) of about 16 frames each, about 3-5 min each.
   - 12 short contexts (S9/S10, S11, Settings-offline, each x 4) of about 1 min each.
   - an optional 390 reduced-motion pass of about 5 min.
   - Browser time is about 30-40 min, CPU heavy (SwiftShader).
6. **Review** (10-20 min): the manifest must show zero live-host attempts, zero "console failed to render", the emulator banner seen in each signed-in context, and the SAMPLE tag on populated frames. Then a look by eye.
7. **Commit** the PNGs, manifest and driver on the batch branch, not main.

Total: about 1 h of machine time; with first-run selector fixes, plan 2-3 h.

Output: about 76 frames (19 x 2 widths x 2 themes), plus about 19 reduced-motion frames. They go to `docs/admin-redesign/screenshots/before/browser/` with a `manifest.json` that lists, per frame: route C, data (empty/SAMPLE), rules (real / variant), API (stub-ok / stub-down / none), reached (normal / resize-fallback), blocked URLs and console errors. Settings frames also follow Route A's name scheme (`<nn>-settings--<state>--<WxH>.png`, GR §4.6) so that they count towards the 222.

## 6. Fallback if the emulator cannot be had

- If the registry is unreachable, try `npx --yes firebase-tools@<pin>`. If that also fails, or the jar cannot be downloaded, there is **no** browser fallback: without the emulators the build would either talk to live Firebase (forbidden) or sit on "Connecting to the backend…" (`admin_screen.dart:26-39`, `:94-155`).
- Then record the seven as "not photographed: needs the emulator" in the manifest, with no fake pictures.
- Report batch 0.1 as **216 + Settings deferred**, because Route A cannot draw Settings.
- Defer the 76 rigs. Check 4 of the standard nine stays open, so the batch cannot be called done.

## 7. Findings that change the plan or the earlier audit

1. `campaignRequestsStream` (`campaign_routing_panel.dart:507-516`) is **called nowhere** (`grep -rn campaignRequestsStream lib/` finds only the definition). The routing panel reads only gated providers (`:103-111`, `:326`), and its gateway call happens on a tap (`:69-98`). GR §4.5 row 6 ("routing panel throws if it mounts the requests stream") looks stale. The panel is probably drawable by Route A with provider overrides. That is not run; it only matters if Route C time is short.
2. G01-S11 "Awaiting access" cannot be reached under today's rules by an email account (2.6). The truthful "before" for a new account is G01-S10, which supports G01-P1.
3. `admin-shot.mjs` and `procurement-demo.mjs` predate the verified-email rule and use the owner's real address. Copy their mechanics, not their data (section 0).
4. Hazards the plan does not mention:
   - a mobile UA or device descriptor would make the Auth SDK contact `mavensfly.firebaseapp.com`;
   - "Forgot password?" before sign-in goes to the live Auth API;
   - reloading a signed-in page sends a token lookup to live identitytoolkit;
   - index.html preconnects to firestore.googleapis.com and gstatic, which routing cannot block, hence L2.
5. The 222 count needs Route C's Settings frames (section 0).
6. At 390 the desk cannot scroll today (G05-P9), so the send and approve pictures at 390 need the resize fallback and a caption.

## 8. What I could not determine

- The exact firestore-emulator jar version a current firebase-tools downloads, and its download URL as written in its source (not installed here; the pattern and host were confirmed only for v1.19.8).
- Whether the npm registry answers today (indirect evidence only, see 4).
- The exact REST shapes of the Auth emulator's admin create (`projects/<id>/accounts` with `emailVerified`) and of the Firestore emulator's rules PUT. Both are from memory and must be verified on first run, with firebase-admin from `server/node_modules` as the fallback.
- Whether firebase-tools' Java version check tolerates the "Picked up JAVA_TOOL_OPTIONS" lines.
- Whether the Firestore emulator in `singleProjectMode` (`firebase.json:166`) would serve project `mavensfly` correctly if started under another id. That is why the design keeps `--project mavensfly`, like both existing scripts.
- Real timings: nothing was run. Times are estimates from BL's build time and the demo scripts' waits.
- Whether `printing`'s web PDF preview loads pdf.js from a CDN. It is not on the seven surfaces and not checked.
