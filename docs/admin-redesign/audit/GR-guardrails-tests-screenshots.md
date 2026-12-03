# GR: Guardrails, pinned tests and screenshot capability for the admin console redesign

Phase 0 audit, read-only. Branch `claude/homepage-travel-redesign-lceb3b`, HEAD `fc8d596`, read and run on 2026-12-03.

## Summary for synthesis

**State of the guards today (all 13 named guards read and run, plus 6 more):**

1. 17 of 19 guards pass. `check_bundle_size` could not run (no `build/web`; needs a build). **`check_density` FAILS on HEAD**: `lib/features/admin/quotation/quotation_new_flow.dart:139` (`EdgeInsets.all(AppSpace.lg)` with no `// density: generous`). The same unacknowledged line is on `main` and `origin/main`, so the GitHub workflow step "The console stays dense" fails there too; fix it in batch 0.
2. Guards run in three places with different sets. The Coolify image (what serves the console) runs only glyphs, contrast, motion, package consistency, toolbars, links, bundle size. Density, dialog actions, glossary, dead fields, vouchers, owner docs, `flutter analyze` and `flutter test --exclude-tags golden` run only in `.github/workflows/deploy.yml` (on every PR) and `deploy.sh`. A batch must be green on both.
3. Bundle budget: `main.dart.js.br` <= 1,050,000 bytes; the last recorded CI build was 1,014,180, so about **35,800 bytes of headroom**. No new packages, no new font weights; delete the old visual system as the new one lands.

**Rules a designer must carry:**

4. Glyphs: only characters present in BOTH Montserrat and Nunito. Safe: `› ‹ » « – — · • … × ≈ ≤ ≥` and curly quotes. Not safe (verified against the 10 bundled TTFs): all arrows, ticks and crosses, triangles, stars, the rupee sign, the warning and info signs. Use Material icons. Emoji pass the guard but need a runtime font download: do not use them.
5. Contrast: the guard checks ONLY `lib/core/design/tokens.dart` by token name; the newer `AdminColors` palette is unmeasured. Renaming or removing any of about 45 token names breaks the build. Margins are thin (`lineStrong` 3.05:1 vs 3.0; `textTertiary` 4.53:1 vs 4.5). **Ice blue `#0E7BDA` is 4.32:1 on white and 3.98:1 on the page ground: not usable for body text, and white labels on an ice-blue button fail 4.5:1.** Navy and blue are fine.
6. Toolbars: no `Row` with `Spacer()` + two Material buttons and nothing elastic; use `Wrap` or `Expanded`. Dialogs: no `Spacer`/`Expanded` directly inside any `actions: [...]` list (applies to any widget parameter named `actions`). Both guards scan by text and go blind to custom button components, so the rule must also be held by hand at 390px.
7. Density guard only sees `EdgeInsets.all(AppSpace.lg|xl|xxl)` and bare `AppType.h2()`; a move to `AdminSpacing` bypasses it. Decide: extend it or retire it, in the same batch.
8. `tokens.dart` and `typography.dart` are "byte-locked" by owner directive (2026-07-03), not by any hash. No file under the console is hash-pinned. New tokens go in `admin_tokens.dart` unless the owner approves otherwise.

**What tests pin (35 files import admin code; 3 are goldens and do not run in CI):**

9. Navigation is pinned by source text in four places: `check_owner_docs.mjs` needs the `_Section(Icons.x, 'Label'` table in `admin_dashboard.dart` (>= 20 entries) and checks 63 labels in the owner's two instruction documents; `console_states_test.dart` reads `widgets/admin_sidebar.dart`; `notify_events_test.dart` and `booking_lens_test.dart` read `admin_dashboard.dart`. "One navigation model" will break all four: plan one "re-point the pins" commit and update `docs/OWNER-TODO.md` and `docs/COWORK-OWNER-TASKS.md` with it.
10. `admin_menu_drawer_test.dart` pins the phone/tablet nav: `Icons.menu` opens a Material `Drawer` on the first `Scaffold` at 960 wide (breakpoint 980).
11. About 60 exact labels are pinned by `find.text`, including the whole KEEP list for quotations ("Restore draft", "Continue where you left off", "Open / Edit", "Issue voucher", "Preview PDF", "Print PDF", "Download PDF", "Payments & review", "Save quotation") and "Try again", "Save & New", "Save & Duplicate", "Add booking", "Calendar", "Load more". Full list in 3.4.
12. Widget types are pinned: `FilledButton`/`OutlinedButton`/`TextButton` with labels, `PopupMenuButton<String>`, `TextField`, `TextFormField` with `ValueKey('visa-…-type|-pax|-rate')`, `Checkbox`, `BottomSheet`, absence of `CircularProgressIndicator`, keys `console-skeleton` and `console-table-skeleton`. Custom components must wrap the Material widget, or tests must be moved to Keys BEFORE the visual work starts.
13. 16 node rigs under `tool/rules/` (run on every PR) also grep admin Dart source; `admin_hotel_desk.dart` is read by 13 of them. Their required strings were not extracted here: do that before touching each file.
14. Goldens: 8 console PNGs in `test/goldens/`; the 9 `redesign-*` goldens are missing from that folder. Goldens never gate CI, but a constructor change that breaks a golden test file still fails `flutter analyze`.

**Screenshots:**

15. 17 "before" images exist, but 9 were rendered with `setSurfaceSize` only (layout built for 800 wide, painted at 1280), the "empty state" quotation list actually shows the error state, and the 3 booking-list shots are a hand-built mock. Only 5 are true 1440x900 renders of real screens. **None exists at 390 wide; none shows the full shell.** Re-capture the baseline.
16. Offline rendering is cheap: every provider returns empty when Firebase is not initialised (73 gates), so with one override (`staffSelfProvider`) the shell plus the first screen of **36 of 37 sections** should render in its empty state (2 proven by existing tests, 34 deduced, not run). Settings is the exception: `_MarketingTrackingCard.initState` calls `FirebaseFirestore.instance` directly (`admin_settings.dart:741`).
17. Quotations takes a `QuotationAdapter` in its constructor and 4 fake adapters already exist; populated states for the other sections need fixtures for about 23 model types (none exist).
18. Cannot be rendered by overrides: Settings first screen, Booking detail, Lead detail documents, Marketing routing panel, Procurement sub-dialogs, the lockout screen, the login form. Use the emulator + Playwright script (`tool/demo/admin-shot.mjs`) or add small injection seams (a plan decision).
19. Proposed harness: `tool/shots/admin_console_shot_test.dart` (outside `test/`), real shell, sidebar tap to select, `tester.view.physicalSize` at 1440x900 and 390x844, states empty / loading / two errors / populated, light and dark; minimum 222 images per set. Details in 4.6.
20. Existing rule: "no business figures are invented for these screenshots" (`test/admin_redesign_golden_test.dart:5-6`). Older tests break it. Populated shots need an owner-approved convention for obviously synthetic sample data.

**Earlier UX decisions to honour (section 5):** row click peeks, never navigates; Save / Save & New / Save & Duplicate; one export per screen; list state remembered per session only; skeletons not spinners; permission-denied copy differs from connection copy; domain-specific delete confirmations (not a generic one); cost and margin hidden from the desk in Booking CRM but shown in Procurement; forms generated from `BookingSpec`. **To revisit on purpose:** the dropped rail search (37 destinations), hidden vs disabled for permission-gated actions (two specs disagree), the density numbers, and 83 list call sites that still turn an error into an empty list.
---

## 1. Build guards that can fail on UI code

### 1.0 Where each guard runs

Three places run the guards, and they do not run the same set.

| Guard | Dockerfile (Coolify image, admin.mavensflytravel.com) | `.github/workflows/deploy.yml` (PR + push to main) | `deploy.sh` (manual) | Needs a build? |
|---|---|---|---|---|
| `check_glyphs.mjs` | yes, `Dockerfile:80` | yes, `deploy.yml:113` | yes (`deploy.sh:24` loops `tool/build/check_*.mjs`) | no |
| `check_contrast.mjs` | yes, `Dockerfile:87` | yes, `deploy.yml:114` | yes | no |
| `check_motion.mjs` | yes, `Dockerfile:94` | yes, `deploy.yml:115` | yes | no |
| `check_package_consistency.mjs` | yes, `Dockerfile:104` | yes, `deploy.yml:116` | yes | no |
| `check_toolbars.mjs` | yes, `Dockerfile:112` | yes, `deploy.yml:117` | yes | no |
| `check_routes_parity.mjs` | no | yes, `deploy.yml:127` | yes | no |
| `check_links.mjs` | yes, `Dockerfile:121` (after prerender) | no | yes (source links only, before the build exists) | partly: crawlable links need `build/web` |
| `check_bundle_size.mjs` | yes, `Dockerfile:162` (after `precompress.mjs`, `Dockerfile:151`) | yes, `deploy.yml:161-164` | yes, but the loop at `deploy.sh:24` runs BEFORE `flutter build` (`deploy.sh:28`), so on a clean checkout it fails with "missing" | yes |
| `check_glossary.mjs` | no | yes, `deploy.yml:181` | yes | no |
| `check_vouchers.mjs` | no | yes, `deploy.yml:225` | yes | no |
| `check_deadfields.mjs` | no | yes, `deploy.yml:235` | yes | no |
| `check_dialog_actions.mjs` | no | yes, `deploy.yml:244` | yes | no |
| `check_density.mjs` | no | yes, `deploy.yml:246-247` ("The console stays dense") | yes | no |
| `flutter analyze` | no | yes, `deploy.yml:90-91` | yes, `deploy.sh:20` | no |
| `flutter test --exclude-tags golden` | no | yes, `deploy.yml:93-96` | yes, `deploy.sh:21` | no |

Consequences for the redesign:

- The Coolify image (which is what serves admin.mavensflytravel.com) only enforces glyphs, contrast, motion, package consistency, toolbars, links and bundle size. Density, dialog actions, glossary, dead fields, vouchers, routes parity, the analyzer and the Dart tests are enforced only by the GitHub workflow and `deploy.sh`. A redesign batch must be green on BOTH lists.
- `deploy.yml` runs on `pull_request` to `main`/`master` (`deploy.yml:37-40`), so every guard below is a PR gate. Deploy steps are skipped on PRs (`if: github.event_name != 'pull_request'`, e.g. `deploy.yml:326`).
- Goldens are NOT run in CI: `flutter test --exclude-tags golden` (`deploy.yml:96`). `dart_test.yaml:1-12` declares the `golden` tag: "pixel goldens — local only, SDK-pinned; excluded in CI". A restyle cannot turn CI red through a golden PNG; it can only do so through non-golden widget tests (section 3).
- The analyzer is a gate: "Analyzer errors are build errors" (`deploy.yml:87-91`). `analysis_options.yaml:22` includes `package:flutter_lints/flutter.yaml`; the only override is `deprecated_member_use: ignore` (`analysis_options.yaml:15`). `flutter analyze` exits 1 on info-level lints too (`analysis_options.yaml:10-12`), so an unused import or an unused private widget left behind by a restyle fails the PR.

### 1.1 Results of running every guard today (2026-12-03, this checkout)

Command: `cd /home/user/Mavensflymainwebsitenew && node tool/build/<name>.mjs`.

| Guard | Exit | Output (last line) |
|---|---|---|
| `check_glyphs` | 0 PASS | "glyph check: every rendered character is covered by the 10 bundled fonts" |
| `check_toolbars` | 0 PASS | "toolbar check — 350 Rows across lib/features/admin / no Row pushes buttons off the screen with a Spacer" |
| `check_contrast` | 0 PASS | "all pass" (tightest: `lineStrong` 3.05:1 needs 3; `textTertiary` 4.53:1 needs 4.5; `success` on its tint 4.72:1 needs 4.5) |
| `check_motion` | 0 PASS | "reduced-motion check: 8 file(s) with looping animation ... all pass" |
| `check_package_consistency` | 0 PASS | "10 packages checked, 5 matched against lib/data/sample_data.dart, no disagreements" (5 non-fatal notes) |
| `check_bundle_size` | 1 CANNOT RUN | "FAIL main.dart.js.br — missing (run after precompress.mjs)". There is no `build/web` in this checkout, and this audit must not build. Not a real failure. |
| `check_density` | **1 FAIL** | "DENSITY CHECK FAILED — 1 problem(s): lib/features/admin/quotation/quotation_new_flow.dart:139 panel padded at AppSpace.lg or wider." |
| `check_dialog_actions` | 0 PASS | "dialog-actions check: 109 actions list(s) across lib/ / none puts a Flex child where there is no Flex" |
| `check_glossary` | 0 PASS | "every status the backend writes is defined (10 vendor, 7 customer)" |
| `check_deadfields` | 0 PASS | "dead-field check: 75 stored field(s) across 4 models" |
| `check_routes_parity` | 0 PASS | "145 manifest routes; 53 declared router paths (65 runtime literals, 10 :param patterns, 12 city slugs) / all manifest routes resolve to a runtime route" |
| `check_links` | 0 PASS (source only) | "check_links: build/web not present — source links only / link check: 53 routes; 34 in-app navigations and 0 crawlable links resolved" |
| `check_vouchers` | 0 PASS | "voucher check — 3 companion voucher(s) across 1 file(s): -TAX, -ADV, -REFUND" |

**One guard is red on HEAD today.** `check_density.mjs` fails on `lib/features/admin/quotation/quotation_new_flow.dart:139`:

```dart
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
```

This is the popup-guided "new quotation" dialog (added in `504019a feat(console): Phase 2 — autosave drafts, popup flow, validity rail, list actions`). The line has no `// density: generous` acknowledgement. Because `deploy.yml:246-247` runs this guard, the GitHub workflow step "The console stays dense" fails for this branch as it stands. `git show main:…quotation_new_flow.dart` and `origin/main` carry the identical line 139, so the default branch has the same failure (I checked the source line, not the CI run history). The redesign must either append `// density: generous` to that line or drop the padding to `AppSpace.md`; it should not inherit a red baseline silently. (The Coolify image does not run this guard, so the admin console still builds and ships.)

### 1.2 `check_glyphs.mjs`

- **Scans:** every `.dart` file under `lib/` (`check_glyphs.mjs:22`, `:168`), minus `lib/data/models/notification_templates.dart` (`:166`). Skips whole-line comments (`:174`), trailing `//` comments outside a string (`:185`, `stripTrailingComment` `:146-159`) and any line containing `debugPrint(` (`:187`). It does NOT parse strings: any non-ASCII character anywhere on a code line counts, whether or not it is ever rendered.
- **Rule:** every code point >= 128 must be in the **intersection** of the cmaps of all 10 TTFs in `assets/google_fonts` (5 Montserrat, 5 Nunito) (`:128-135`, "INTERSECT, do not union" `:112`). Exempt ranges ("delegated", `:48-56`): Arabic U+0600-06FF and U+FB50-FDFF, Devanagari/Bengali U+0900-09FF, everything >= U+1F000 (emoji), U+FE0F, and the bidi controls U+200E-200F, U+202A-202E, U+2066-2069.
- **Failure text:** "GLYPH CHECK FAILED — these render as tofu without a runtime font download" then "Use a character the bundled faces have (› – — · » are all safe), or a Material icon." (`:203-209`).
- **How to comply:** use Material icons for arrows, ticks, crosses, stars and bullets-as-status. For text separators use only characters in both families.

I probed the 10 bundled fonts with the guard's own cmap reader (copied to a scratch file, nothing in the repo touched). Result for characters a redesign is likely to reach for:

| SAFE in both families (allowed) | FAILS the guard (missing from Nunito, or from both) |
|---|---|
| `›` U+203A, `‹` U+2039, `»` U+00BB, `«` U+00AB | `→` U+2192, `←` U+2190, `↑` U+2191, `↓` U+2193, `↗` U+2197, `↔` U+2194 (Montserrat has them, Nunito does not) |
| `–` U+2013, `—` U+2014, `−` U+2212, `·` U+00B7, `•` U+2022, `∙` U+2219, `…` U+2026 | `✓` U+2713, `✔` U+2714, `✕` U+2715, `✗` U+2717 (in neither) |
| `×` U+00D7, `÷` U+00F7, `≈` U+2248, `≤` U+2264, `≥` U+2265, `±` U+00B1 | `▲` U+25B2, `▼` U+25BC, `▶` U+25B6, `◀` U+25C0, `■` U+25A0, `□` U+25A1 (Montserrat only); `►` `●` `○` (neither) |
| `€` `£` `¥` `©` `®` `™` `°` `№` `½` `′` `″` | `★` U+2605, `☆` U+2606, `⚠` U+26A0, `ℹ` U+2139, `✈` `☎` `✉` `❯` `⟶` `⋯` `⌘` `⏎` (neither) |
| curly quotes `“ ” ‘ ’`, no-break space U+00A0, thin space U+2009, figure space U+2007 | `₨` U+20A8 (rupee sign; write "PKR" or "Rs"), narrow no-break space U+202F |

Note the trap: emoji (>= U+1F000) pass the guard but depend on a runtime download from fonts.gstatic.com (`check_glyphs.mjs:44-47`: "A visitor on a network that blocks fonts.gstatic.com sees boxes. That is a reason to be sparing with emoji in UI copy"). For a staff console used all day, treat emoji as not allowed in UI copy even though the guard lets them through.

- **Bad / good:**

```dart
Text('Lahore → Jeddah')            // BAD: U+2192 is not in Nunito
Text('Lahore › Jeddah')            // GOOD
Text('✓ Saved')                    // BAD: U+2713 is in neither face
Row(children: [Icon(Icons.check, size: 16), Text('Saved')])   // GOOD
```

### 1.3 `check_toolbars.mjs`

- **Scans:** every `.dart` under `lib/features/admin` (`check_toolbars.mjs:37`). 350 `Row(` calls today.
- **Rule (`:71-83`):** for every line matching `\bRow\(`, take the text up to the matching `)`. It fails when ALL of these hold: the block contains `Spacer()`; the block contains none of `Expanded(`, `Flexible(`, `Wrap(`; and the block mentions two or more of `FilledButton|OutlinedButton|TextButton|ElevatedButton|SegmentedButton|DropdownButton` (`:63-64`).
- **What it does not see:** `IconButton`, `PopupMenuButton`, `DropdownButtonFormField` (the regex is `\bDropdownButton\b`, and the word boundary stops it matching the longer name), custom buttons (for example a new `AdminButton` widget), and controls returned by a helper method. It is a text scan: the block is matched by counting parentheses only, so a `Spacer()` in a nested Row counts against the outer Row too, and a nested `Expanded(` anywhere inside excuses the outer Row.
- **Why it matters for 390px:** "a Spacer cannot go negative, and a button sized to its own label cannot shrink ... the right-hand end — which is where the primary action lives — is simply clipped off the screen. Nothing throws in a release build" (`:8-13`). Three were live: Files toolbar, Quotations toolbar, Reminder row (`:17-23`). The most recent fix is in git: `6e315e1 Fix toolbar check: Wrap instead of Row+Spacer in quotation new flow`.
- **How to comply:** `Wrap(spacing:, runSpacing:)` for toolbars, or give the Row an `Expanded`/`Flexible` child (`:91-93`).
- **Design consequence:** if the redesign introduces its own button components (not named `FilledButton` etc.), this guard goes blind to them. The rule still has to be honoured by hand at 390px, and `test/responsive_overflow_test.dart` (section 3) is the behavioural back-stop.
- **Bad / good:**

```dart
// BAD
Row(children: [
  Text('Quotations'),
  const Spacer(),
  OutlinedButton(onPressed: f, child: const Text('Export')),
  FilledButton(onPressed: g, child: const Text('New quotation')),
])
// GOOD (a)
Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [...])
// GOOD (b)
Row(children: [
  const Expanded(child: Text('Quotations', overflow: TextOverflow.ellipsis)),
  OutlinedButton(...), FilledButton(...),
])
```

### 1.4 `check_contrast.mjs`

- **Scans:** ONE file, `lib/core/design/tokens.dart` (`check_contrast.mjs:23`). It reads token values by regex `static const <name> = Color(0x(FF)?RRGGBB)` and follows aliases up to depth 4 (`:49-63`). It does **not** read `lib/features/admin/design/admin_tokens.dart` (AdminColors) or `lib/core/design/console_palette.dart`. The newer "Mavens Live" palette is therefore not contrast-checked by any guard.
- **Rule:** text needs 4.5:1, icons and large type 3:1 (`:66`, `:160`).
  - Site foregrounds `textPrimary, textSecondary, textTertiary, gold700 (text), gold600 (icon), ink500 (text), ink400 (icon), ink300 (icon, exempt as decorative)` against 7 light grounds: `FFFFFF, F4F3EF, E5EBF1, C8D7EB, BACDE6, E6EFFA, D7E5F5` (`:67-71`, `:96-104`, `:109`).
  - Console foregrounds `success, error, warning` (text) and `lineStrong` (icon) against `FFFFFF` and console page ground `F2F6FC` (`:80-92`).
  - Fixed pairs (`:123-137`): `navGroup`/`navItem`/`navIcon` on `ink500`; white on `navSelected`; white on `ink800`; `success`/`error` on their own 9% tint; `warning` on its own 10% tint.
  - Dark console: 22 `ConsoleDark` slots against 6 `ConsoleDark` grounds `paper, surface, mist, ink50, ink100, gold100` (`:221-254`).
- **Hard dependency on token NAMES.** The script throws `token <name> not found in tokens.dart` (`:62`) or `class ConsoleDark not found in tokens.dart` (`:40`) if any name it looks up is renamed or removed. Names that must keep existing in `lib/core/design/tokens.dart` as `static const X = Color(0x...)` or an alias: `textPrimary, textSecondary, textTertiary, gold700, gold600, ink500, ink400, ink300, ink800, success, error, warning, lineStrong, navGroup, navItem, navIcon, navSelected`, and inside `abstract final class ConsoleDark {`: `paper, surface, mist, ink50, ink100, gold100, textPrimary, textSecondary, textTertiary, accent, accentStrong, success, error, warning, info, ink950, ink900, ink800, ink700, ink600, ink500, ink400, ink300, gold700, gold600, gold500, gold400, lineStrong`. The class must stay declared in the exact form `abstract final class ConsoleDark {` ... newline `}` (`:38-39`).
- **Current headroom is thin:** `lineStrong #6991B8` is 3.05:1 on `F2F6FC` (needs 3.0); `textTertiary #3F5875` is 4.53:1 (needs 4.5); `gold700 #0052A6` 4.70:1; `success #1A7A4C` 4.72:1 on its tint; `error #B3442E` 4.87:1 on its tint. Any redesign that lightens these, or darkens the page ground, tips the guard.
- **Brand colours against the guard's grounds:** navy `#102748` is `textPrimary` today (9.22:1 worst case). Blue `#004577` is `ink500` (6.12:1). Ice blue `#0E7BDA` is not a token the guard checks. Computed with the guard's own formula: **4.32:1 on white, 3.98:1 on the console page ground `F2F6FC`**, and white text on an ice-blue fill is also 4.32:1. All three are under the 4.5:1 text floor. So ice blue is NOT safe as body-size text, and an ice-blue primary button with a white label fails at normal label sizes. Use ice blue for icons, focus rings, selection outlines, charts and large type (3:1 applies); put white labels on blue `#004577` (9.92:1) or navy `#102748` (14.94:1); for text links use `gold700 #0052A6` (4.70:1 worst case) or darker.
- **How to comply:** change values in `tokens.dart` only with the guard run after; add any new semantic colour pair the redesign introduces (for example AdminColors text on AdminColors surface) to the script's lists in the same commit, otherwise the new palette ships unmeasured.
- **Bad / good:**

```dart
static const lineStrong = Color(0xFF8FB0D1);   // BAD: 2.08:1 on F2F6FC, guard fails (needs 3:1)
static const lineStrong = Color(0xFF6991B8);   // GOOD: 3.05:1
```

### 1.5 `check_motion.mjs`

- **Scans:** `.dart` under `lib/`, **excluding** `lib/features/admin/` and `lib/features/account/` (`check_motion.mjs:27`: "The admin console is a private back-office tool used by staff on a desktop ... out of scope here").
- **Rule:** a file that contains `.repeat(`, `repeat: true` or `repeat(reverse:` (`:31`) must also contain `AppMotion.reduced(` or a comment containing `reduced-motion-exempt:` (`:36-37`).
- **Reach into the redesign:** code inside `lib/features/admin/**` is not policed. Shared code under `lib/core/**` IS. If a new skeleton shimmer, spinner or pulsing status dot for the console is written in `lib/core/widgets/` or `lib/core/design/`, it must read `AppMotion.reduced(context)`. 8 files loop today, all excused.
- **Recommendation beyond the guard:** premium SaaS standard means honouring reduced motion in the console too, even though the guard does not force it.
- **Bad / good:**

```dart
// lib/core/widgets/skeleton.dart
_c = AnimationController(vsync: this, duration: d)..repeat();              // BAD (no AppMotion.reduced in file)
if (!AppMotion.reduced(context)) _c.repeat(); else _c.value = 1;           // GOOD
```

### 1.6 `check_package_consistency.mjs`

- **Scans:** `lib/data/sample_data.dart` and `tool/seo/routes.mjs` (`check_package_consistency.mjs:37-38`).
- **Rule:** for each package id in the SEO manifest that also exists in `sample_data.dart`: same `pricePkr`, same `nights`, SEO `days == nights + 1`, and the app title must be contained in the SEO title (`:108-133`). Fails if either parser matches zero packages (`:83-90`).
- **Reach into the redesign:** none, as long as the UI-only redesign does not touch `lib/data/sample_data.dart`. Do not reformat that file (the parser depends on `id: '...'`, `title: '...'`, `pricePkr: N`, `nights: N` shapes, `:45-50`). This file also feeds fallback data to any admin "Packages & Services" screen when Firestore is empty, so it is tempting to edit for screenshots: do not.

### 1.7 `check_bundle_size.mjs`

- **Scans:** `build/web/*.br` after `tool/build/precompress.mjs` (`check_bundle_size.mjs:26`, `:29-37`).
- **Rule:** `main.dart.js.br` <= **1,050,000 bytes** (required); `canvaskit/canvaskit.wasm.br` and `canvaskit/chromium/canvaskit.wasm.br` <= 2,500,000; `canvaskit/skwasm.wasm.br` <= 1,400,000; `canvaskit/canvaskit.js.br`, `canvaskit/skwasm.js.br` <= 40,000; `flutter_bootstrap.js.br` <= 20,000. At least one `.wasm.br` must exist (`:61-64`).
- **Headroom:** the script's own notes record "live 993,481 B; CI-built 1,014,180 B" on 18 Nov 2026 (`:21-22`). Against the CI figure that leaves about **35,800 bytes of brotli** before the build fails. "never raise a budget to make a red build green without a written reason" (`:11-12`).
- **Could not run today:** no `build/web` in this checkout and this audit may not build. The current real size on this branch is unknown; the redesign's first batch should record it before adding anything.
- **How to comply:** no new packages (charts, icon packs, animation libraries, data-table packages). No new bundled font weights. Prefer deleting the older visual system as the newer one replaces it, in the same batch, so net bytes fall. Put heavy admin-only screens behind the existing deferred-import pattern if one exists (check `lib/core/routing/app_router.dart` before assuming). Measure with `flutter build web --release --no-web-resources-cdn && node tool/build/precompress.mjs && node tool/build/check_bundle_size.mjs` after every batch.

### 1.8 `check_density.mjs`

- **Scans:** `.dart` under `lib/features/admin` (`check_density.mjs:36`), line by line.
- **Rule 1 (`:62-71`):** a line matching `EdgeInsets.all(AppSpace.(lg|xl|xxl))` must contain the text `density: generous` on the same line. Today there are 7 such lines, 6 acknowledged, 1 not (the failure in 1.1).
- **Rule 2 (`:80-87`):** a line containing `AppType.h2()` with no `fontSize:` on that line or the next, and no `density: generous`, fails: "bare AppType.h2() is 32px. A console section title is AppType.h2Page() (24)."
- **What it does not see:** `EdgeInsets.symmetric(...)`, `EdgeInsets.fromLTRB(...)`, raw numbers (`EdgeInsets.all(24)`), and the newer tokens (`AdminSpacing.*`). A redesign that moves the console onto AdminSpacing will pass this guard trivially, which means the guard stops protecting density. Decide deliberately: either extend the guard to AdminSpacing in the same batch, or record that density is now carried by the design system's component padding.
- **The stated intent to honour:** "The console is an application, not a page. Dense where data lives, generous where decisions are made — and say which is which on the line." (`:108-110`). History: "`h2` at 32 sat at the top of every section and 64 panels padded themselves at 24px" (`:6-10`).
- **Bad / good:**

```dart
padding: const EdgeInsets.all(AppSpace.lg),                        // BAD
padding: const EdgeInsets.all(AppSpace.md),                        // GOOD (data surface)
padding: const EdgeInsets.all(AppSpace.lg), // density: generous   // GOOD (empty state, confirmation)
Text('Vendors', style: AppType.h2())                               // BAD (32px)
Text('Vendors', style: AppType.h2Page())                           // GOOD (24px)
```

### 1.9 `check_dialog_actions.mjs`

- **Scans:** every `.dart` under `lib/` (`check_dialog_actions.mjs:46`); 109 `actions: [` lists today.
- **Rule (`:48-78`):** inside any `actions: [ ... ]` list, a DIRECT child (bracket depth 1) may not be `Spacer(` or `Expanded(`. Nested ones are fine.
- **Why:** "`AlertDialog.actions` is an OverflowBar, not a Flex ... `Expanded` outside a Flex throws at LAYOUT time ... In a release web build Flutter paints a thrown layout as a plain grey box." The "Add booking" form shipped as a grey rectangle this way (`:4-15`).
- **Note:** the regex is `\bactions:\s*\[`, so it also matches `AppBar(actions: [...])` and any custom widget with an `actions:` parameter. If the redesign builds an `AdminPageHeader(actions: [...])` that lays its actions out in a Row, an `Expanded` as a direct child would be legal Flutter but still fail this guard. Name that parameter something else (`trailing:`) or keep Flex children out of it.
- **How to comply:** left-aligned destructive buttons in a confirm dialog ("Delete" on the left, "Cancel / Save" on the right) must be done in the dialog CONTENT, or with `actionsAlignment: MainAxisAlignment.spaceBetween`, never with a `Spacer()`.
- **Bad / good:**

```dart
AlertDialog(actions: [TextButton(...), const Spacer(), FilledButton(...)])        // BAD
AlertDialog(actionsAlignment: MainAxisAlignment.spaceBetween,
            actions: [TextButton(...), FilledButton(...)])                          // GOOD
```

### 1.10 `check_glossary.mjs`

- **Scans:** `functions/vendor-status.js` (exports `VENDOR_STATUS`), `functions/track.js` (`const CUSTOMER_STATUS = {` block) and `lib/features/admin/procurement_settings.dart` (`check_glossary.mjs:19-34`).
- **Rule (`:43-51`):** every vendor status value and every customer status label (except "Cancelled") must appear in `procurement_settings.dart` as a single-quoted Dart string literal, exactly, e.g. `'Awaiting quote'` with the quotes.
- **Reach into the redesign:** this pins a FILE PATH and exact STRING LITERALS. If the Procurement Settings glossary moves to another file, is renamed, or its terms are re-cased, re-worded or switched to double quotes, the guard fails with "MISSING vendor status: ... has no definition in the glossary". 10 vendor + 7 customer terms today. The status vocabulary is also written into vendor sheets and customer trackers by the backend, so the words themselves are out of scope for UI copy changes.

### 1.11 `check_deadfields.mjs`

- **Scans:** fields of 4 files: `lib/data/models/booking_crm.dart`, `lib/data/models/booking_spec.dart`, `lib/features/admin/booking_documents.dart`, `lib/features/admin/booking_providers.dart` (`check_deadfields.mjs:45-50`); looks for readers under `lib/`, `functions/`, `server/` (`:54-56`).
- **Rule:** a `final` field that is serialised (`'name': x` in the file) and that nothing reads as `.name` outside its own file, nor inside it on a non-plumbing line, must have `READ BY NOTHING` in its doc comment (`:72`, `:117-146`).
- **Reach into the redesign:** indirect but real. If a restyle REMOVES the only place a Booking CRM field is displayed (for example drops a column or a detail row to simplify a screen), that field becomes "read by nothing" and this guard fails. 75 stored fields are tracked. When a screen stops showing a field, either keep a reader or add the acknowledgement; better, treat a field disappearing from the UI as a product decision to flag, not a styling one.

### 1.12 `check_routes_parity.mjs` and 1.13 `check_links.mjs`

- **Scans:** `lib/core/routing/app_router.dart`, `lib/data/content/city_data.dart`, `tool/seo/routes.mjs` (`check_routes_parity.mjs:28-30`); `check_links.mjs` additionally scans every `.dart` under `lib/` for `context.go('/x')`, `context.push('/x')`, `context.replace('/x')` with a literal path (`check_links.mjs:64`, `:80-91`) and every redirect target in the router (`:72-78`), plus `<a href>` in `build/web/**/index.html` when a build exists.
- **Rule:** every prerendered manifest path must resolve to a router path; every literal navigation target in `lib/` must match a declared `path: '...'` in the router.
- **Reach into the redesign:** the console has no per-section URL today (the sidebar swaps a builder). If the redesign adds deep links (`context.go('/admin/quotations')`), each literal target must be declared as a `path:` in `app_router.dart` in the same commit or `check_links` fails with `navigates to "/admin/quotations" — no such route`. Interpolated targets (`'/admin/$section'`) are not checked at all (`NAV` excludes `$`, `:64`), so they can 404 silently: prefer literals. Changing `app_router.dart` also puts the redesign in range of `check_routes_parity` and `tool/build/check_spa_fallback.mjs` (`deploy.yml:135-136`), which proves the nginx SPA-fallback maps agree with the router. Adding admin routes is therefore not "UI only": it touches `docker/nginx.conf` maps. Flag for the plan.

### 1.14 `check_vouchers.mjs`

- **Scans:** every `.dart` under `lib/` containing `refNo:` (`check_vouchers.mjs:67`, `:84-86`).
- **Rule:** every `refNo: '${...}-SUFFIX'` must have a matching `_voidAutoVoucher('${...}-SUFFIX'` in the SAME file or a comment `// check_vouchers: -SUFFIX is terminal — <why>` (`:70-74`, `:98-103`). The three anchors `TAX`, `ADV`, `REFUND` must still be found somewhere or the guard fails as stale (`:131-141`).
- **Reach into the redesign:** this guards voucher money rules in `lib/features/admin/admin_providers.dart` (the single file with all three today). It is a hard-constraint area: the redesign must not move, split or re-word the `autoPost(... refNo: '${doc.number}-TAX' ...)` calls. If someone tidies `admin_providers.dart` by moving the void branch into another file, the guard fails by design ("The retraction must live in the SAME file as the posting", `:76-79`).

### 1.15 Guards that exist but are outside this assignment's list

Run by `deploy.yml` and able to fail on files near the console (all six were also run today and all exit 0: `check_owner_docs` "63 in-admin navigation labels checked against 37 sections", `check_sharing` "335 files, no copy advises publishing a sheet", `check_intake`, `check_campaign_fields`, `check_spa_fallback`, `check_indexes`): `check_spa_fallback.mjs` (`deploy.yml:136`), `check_indexes.mjs` (`:196`), `check_sharing.mjs` (`:205`, bans copy that tells anyone to publish a sheet: relevant to any re-worded helper text on the Google Sheets and Vendors screens), `check_intake.mjs` (`:214`, intake form field keys vs vendor columns), `check_campaign_fields.mjs` (`:258`), `check_owner_docs.mjs` (`:274`, walks every in-console navigation path the owner's instructions tell them to follow: see section 2.4). These are detailed in section 2 where they pin strings.


---

## 2. Byte-locked, hash-pinned and source-pinned files

Method: `grep -rnIiE "sha256|sha1|md5|byte-locked|byte-identical|createHash|\.digest\("` over `test/`, `tool/build`, `tool/rules`, `tool/seo`, `.github`, `Dockerfile`, `deploy.sh`, `lib/`, plus a search for every test and guard that opens a source file with `File(...)`/`readFileSync`.

### 2.1 True hash or byte pins: none on console UI files

No test or guard computes a hash of any file under `lib/features/admin/`, `lib/core/design/` or `lib/core/utils/export/`. The only hashes found:

| Where | What it hashes | Reach into the redesign |
|---|---|---|
| `tool/seo/prerender.mjs:245-251` | sha256 of each prerendered route's `[title, desc, h1, body, jsonld]`, for sitemap `lastmod` | none (public SEO) |
| `tool/build/check_spa_fallback.mjs:12` | a comment recording an old md5 of homepage HTML | none |
| `tool/rules/quotationnative.test.mjs:498` | asserts a value is a 64-hex sha256 (server-side quotation integrity) | none on UI; it is a backend contract |
| `tool/rules/bookingmirror.test.mjs:74`, `:586` | "BOOKING_COLUMNS matches the Gateway byte for byte" (JS vs Apps Script column lists) | none on UI |

### 2.2 "Byte-locked" by written directive (no machine check, but a hard constraint)

| File | The directive | Enforced by |
|---|---|---|
| `lib/core/design/tokens.dart` | "BRAND-LOCKED (owner directive, 2026-07-03): ink800 (#102748) and ink500 (#004577) are sampled from the official logo ... Do not change these — or the fonts in typography.dart — without the owner's approval." (`tokens.dart:13-16`). Dark palette is a separate class so "Nothing here touches them" (`tokens.dart:250-255`). | Nothing hashes it. `check_contrast.mjs` reads token NAMES and VALUES from it (section 1.4), so renames break the build. `test/console_states_test.dart:151-169` pins `StatusTone` colours to `AppColors.warning/success/error/textTertiary`. |
| `lib/core/design/typography.dart` | Named as byte-locked by `lib/features/admin/design/admin_tokens.dart:5-6`: "it does not modify the shared brand files (`tokens.dart`, `typography.dart` — both byte-locked)". | `check_density.mjs` depends on the names `AppType.h2()` / `AppType.h2Page()` and `AppSpace.lg|xl|xxl`. |
| `lib/core/design/console_palette.dart` | "`ConsolePalette.light` is a compile-time alias of the tokens the console already used, so the light console is provably byte-identical after the sweep" (`console_palette.dart:48-52`). Keeps `AppColors` names on purpose. | The golden tests import `cc` from it (`admin_redesign_golden_test.dart:17`, `golden_console_test.dart:26`, `phase1_goldens_test.dart:23`). |
| `lib/features/admin/design/admin_tokens.dart` | "Admin-only. ... MUST NOT be imported by public-site code" (`admin_tokens.dart:3-4`). | Nothing. A convention the redesign should keep, because importing it from public code pulls console styles into the public bundle. |
| `assets/google_fonts/*.ttf` (10 files) | Subsets with a fixed unicode range; "re-subset it with the SAME range" (`assets/google_fonts/README.md`). | `check_glyphs.mjs` reads their cmaps; `test/flutter_test_config.dart:90-101` lists exactly these 10 faces and sets `allowRuntimeFetching = false` (`:82`), so asking for a weight that is not bundled (for example Montserrat w300 or w900) fails every test file's setup. The three golden tests register the same 10 files by name. |
| `lib/core/utils/export/print_language.dart` | The Urdu/English gate: "Every PDF generation action in the admin console asks through [showPrintLanguageDialog] BEFORE building the document" (`print_language.dart:1-7`). Hard constraint: do not change. | `test/quotation_console_phase1_test.dart` drives it by label (`find.text('Urdu — اردو')`, and asserts `find.text('Print language')` is absent in one flow). |

So "byte-locked" for the two brand files is a rule the previous redesign (2026-10-30) chose to honour by adding a new token file instead of editing them. The new redesign must decide once: either keep that rule (all new tokens go in `admin_tokens.dart`) or get the owner's approval to consolidate. It cannot quietly edit `tokens.dart`.

### 2.3 Source-pinned files: tests and guards that read Dart source as text

These are the pins a restyle is most likely to trip, because they fail on a moved file, a renamed helper or a re-worded string even when behaviour is unchanged.

**Guards (run on every PR):**

| Guard | File it opens | What must survive |
|---|---|---|
| `check_owner_docs.mjs:122-136` | `lib/features/admin/admin_dashboard.dart` | The literal pattern `_Section(Icons.<name>, '<Label>'` must yield at least 20 sections, and `group: '<NAME>'` must list the rail groups. If the redesign replaces the `_sections` table with another structure (a nav config file, an enum, routes), this guard fails with "only N console sections parsed from admin_dashboard.dart — the pattern has moved". It also checks 63 bold navigation labels in `docs/OWNER-TODO.md` and `docs/COWORK-OWNER-TASKS.md` against section names and Dart string literals: **renaming a sidebar section or a button the owner's instructions mention fails the build until the docs are updated in the same commit.** Passes today: "63 in-admin navigation labels checked against 37 sections". |
| `check_glossary.mjs:32-34` | `lib/features/admin/procurement_settings.dart` | Path and single-quoted status literals (section 1.10). |
| `check_contrast.mjs:23` | `lib/core/design/tokens.dart` | Token names and class shape (section 1.4). |
| `check_deadfields.mjs:45-50` | 4 Booking CRM files incl. `lib/features/admin/booking_documents.dart`, `booking_providers.dart` | File paths; fields still read somewhere (section 1.11). |
| `check_vouchers.mjs` | any `lib/**.dart` with `refNo:` | `-TAX`, `-ADV`, `-REFUND` post and void in the same file (section 1.14). |
| `check_sharing.mjs` | every string literal in `lib/`, `server/`, `functions/`, `tool/sheets` | No UI copy may contain "anyone with (the) link" unless a negation (`never|not|don't|do not|no longer|avoid|without`) appears within the 90 characters before it. Relevant when re-writing helper text on Vendors / Google Sheets / Procurement screens. |
| `check_routes_parity.mjs`, `check_links.mjs`, `check_spa_fallback.mjs` | `lib/core/routing/app_router.dart` | `path: '...'` literals (section 1.12). |

**Dart tests that read admin source (run on every PR, `flutter test --exclude-tags golden`):** listed per file in section 3 (column "source-read"). The files they open: `admin_sidebar.dart`, `admin_dashboard.dart`, `admin_leads.dart`, `admin_booking_crm.dart`, `booking_calendar_view.dart`, `booking_detail.dart`, `booking_documents.dart`, `booking_documents_panel.dart`, `booking_reports_panel.dart`, `booking_quick_add.dart`, `admin_marketing.dart`, `admin_notify_matrix.dart`, `admin_settings.dart`, `admin_hotel_desk.dart`, plus `lib/data/models/booking_crm.dart`, `lib/data/models/marketing_page.dart`, `lib/features/marketing/campaign_screen.dart` and `firestore.rules`.

**Node rigs under `tool/rules/` that read admin Dart source** (run on every PR by `deploy.yml:313-321`, `node --test --test-concurrency=1 *.test.mjs` under the Firestore emulator; 76 rigs in total). 16 of them open files under `lib/features/admin/`. `admin_hotel_desk.dart` alone is opened by 13 rigs:

| Rig | Admin Dart files it opens |
|---|---|
| `apigates.test.mjs` | `admin_hotel_desk.dart`, `admin_sheets.dart` |
| `b2cspeed.test.mjs` | `admin_dashboard.dart`, `admin_hotel_desk.dart`, `admin_invoices.dart`, `admin_leads.dart`, `admin_marketing.dart`, `admin_providers.dart` (and public files) |
| `bookingvoucher.test.mjs` | `admin_hotel_desk.dart`, `booking_detail.dart`, `voucher_action.dart` |
| `campaignlead.test.mjs` | `admin_marketing.dart` |
| `centrallead.test.mjs`, `costingprivacy.test.mjs`, `driveattach.test.mjs`, `migratetab.test.mjs`, `quotedoc.test.mjs`, `sheetcreate.test.mjs`, `vendorhealth.test.mjs`, `voucherperm.test.mjs` | `admin_hotel_desk.dart` |
| `leadsync.test.mjs` | `admin_sheets.dart` |
| `partymatch.test.mjs` | `admin_finance.dart`, `admin_finance_saas.dart`, `admin_providers.dart` |
| `sharing.test.mjs` | `admin_hotel_desk.dart`, `admin_sheets.dart` |
| `wavariables.test.mjs` | `admin_wa_vendor_templates.dart` |

I listed these by grepping the rigs for `.dart` paths. I did NOT read each rig's assertions line by line (they are outside this assignment's test list), so the exact strings they require are not recorded here. `docs/specs/backend-app-ux.md:395-401` records that two of them were "source-grep assertions" matching `_confirmDelete(context)` and `_confirmDelete(context, ref)` in `b2cspeed.test.mjs`, and that they broke when a dialog moved from a row widget to its screen. **Action for the plan:** before any batch touches `admin_hotel_desk.dart`, `admin_invoices.dart`, `admin_leads.dart`, `admin_sheets.dart`, `admin_marketing.dart`, `admin_finance*.dart` or `admin_wa_vendor_templates.dart`, grep the 16 rigs for the strings they require from that file and carry the list into the batch.

### 2.4 Golden PNGs

| Golden files | Written by | In git? | Compared in CI? |
|---|---|---|---|
| `test/goldens/console-booking-list.png`, `-dark.png`, `-peek.png` (4320x2700 each = 1440x900 at 3x) | `test/golden_console_test.dart:294,314,331` | yes | no (`@Tags(['golden'])`, `golden_console_test.dart:17`) |
| `test/goldens/phase1-builder-step7.png`, `phase1-list-skeleton.png`, `phase1-list-rows.png`, `phase1-vouchers-tab.png`, `phase1-pdf-actions-panel.png` (1440x900 at 1x) | `test/phase1_goldens_test.dart:212,226,267,283,301` | yes (last regenerated in `6434d7e test(console): regenerate Phase 1 goldens for Phase 2 screens`) | no |
| `test/goldens/promo-desktop.png`, `promo-mobile.png` | `test/golden_promo_test.dart:107,115` | yes | no; public page, out of scope |
| `goldens/redesign-sidebar-expanded.png`, `-sidebar-collapsed.png`, `-topbar.png`, `-dashboard.png`, `-quotation-list.png`, `-quotation-builder.png`, `-quotation-review.png`, `-vouchers-scope.png`, `-quotation-button.png` | `test/admin_redesign_golden_test.dart:124-269` | **NOT in `test/goldens/`** (10 files there, none named `redesign-*`). Copies exist in `docs/admin-redesign/screenshots/before/`. | no |

Consequences:

- `flutter test --tags golden` run locally without `--update-goldens` fails all 9 tests in `admin_redesign_golden_test.dart` today, because their golden files are missing. This is by design ("Not pixel-comparison goldens — read by a human", `admin_redesign_golden_test.dart:3-4`) but it means "the goldens pass" is not a usable gate.
- Every golden will differ after a restyle. That is expected; regenerate with `--update-goldens` and LOOK at them. `golden_console_test.dart:11-16` records the SDK they were rendered on (Flutter 3.47.2 stable) and that a different stable shifts stroked edges by a fraction of a percent.
- `test/phase1_goldens_test.dart:349-350` writes a PDF to `../phase1-screenshots/preview-voucher.pdf`, OUTSIDE the repository. Anyone running the golden tag gets a stray directory beside the checkout.

---

## 3. Tests that pin admin UI

35 files under `test/` import `lib/features/admin` (11,693 lines). CI runs all of them except the three tagged `golden`.

Method and limits: the six harness files named in section 4 were read in full (`flutter_test_config`, `admin_menu_drawer_test`, `console_states_test`, `admin_redesign_golden_test`, `golden_console_test`, `phase1_goldens_test`), as was `responsive_overflow_test`. For the other files I extracted and read every `group(`/`test(`/`testWidgets(` name, every `find.*` expression and every source-read assertion (`contains(`, `allMatches`, `RegExp`), not every line of every test body. Pure-logic bodies (expected numbers in pricing, ledger and report maths) were not read line by line; they pin behaviour the redesign may not touch anyway.

"Restyle breaks it?" means: would a UI-layer redesign that keeps behaviour but changes labels, widget types, layout and file structure turn this test red.

### 3.1 Widget tests (they build the UI and find things in it)

| Test file | What it pins | Restyle breaks it? |
|---|---|---|
| `admin_menu_drawer_test.dart` (1 testWidgets) | Pumps the real `AdminDashboard` at 960x700 with 8 provider overrides (`:39-63`). **By icon:** `find.byIcon(Icons.menu)` must find exactly one (`:81`). **By type:** `find.byType(Scaffold).first` must be the Scaffold whose `isDrawerOpen` flips to true after the tap (`:84-95`). Implies: below 980px the nav is a Material `Drawer` on the first `Scaffold`, opened by an `Icons.menu` button. | **YES** if the redesign changes the hamburger icon, uses a bottom sheet / custom overlay / `NavigationDrawer` on a different Scaffold, or changes the 980 breakpoint above 960. Update deliberately. |
| `console_states_test.dart` (9 testWidgets, 10 tests) | `AsyncSection` states. **By Key:** `ValueKey('console-skeleton')` present while loading (`:43`); **by type:** `CircularProgressIndicator` must be ABSENT while loading and with data (`:45`, `:99`). **Exact/partial labels:** "Could not load the leads", "does not have access", "Ask an admin", must NOT say "connection problem" for a denied read (`:58-64`); "not lost data" for other failures; exact button label **"Try again"** (`:77`, `:87`). `dialogWidth(c, ideal)`: 560 on desktop, `390 - 48` on a 390 phone, >= 280 at 300 wide, 380 stays 380 (`:111-135`). `StatusTone` colours: all distinct; `needsReview == AppColors.warning`; `good == AppColors.success`; `bad == AppColors.error`; `idle == AppColors.textTertiary`; `StatusPill.tone('WON', StatusTone.good).color == AppColors.success` (`:141-169`). **Source-read** of `widgets/admin_sidebar.dart`: must contain `if (inGroup.isEmpty) continue;`, `message: widget.item.label`, `me.department.label`, the comment text `Pre-filtered, permission-visible destinations in nav order.`, `active: i == selected,`, `_CollapseToggle`, `onToggleCollapse` (`:199-230`). | **YES**, several ways: rewording the error copy or "Try again"; a loading state that uses a spinner or drops the `console-skeleton` key; changing dialog margins (the 48px rule); re-mapping status colours to AdminColors; and ANY rewrite or move of `admin_sidebar.dart` (the source-read fails on a renamed private class or even a reworded comment). |
| `app_table_widget_test.dart` (16 testWidgets, 6 tests) | The shared `AppTable<T>`. **Widget types:** first `TextField` is the search; first `Checkbox` is select-all; `find.widgetWithText(FilledButton, 'Open')`, `(FilledButton, 'Tag')`, `(OutlinedButton, 'Delete')`, `(TextButton, 'Cancel')`; narrow quick view is a `BottomSheet`. **Tooltips:** 'Next page', 'Clear search'. **Exact labels:** "4 rows", "2 of 4", "4 selected", "2 selected", "4 selected (2 not shown by this filter)", "1–10 of 25", "11–20 of 25", "21–25 of 25", "1 / 3", "Clear the search", "No bookings yet"; partial: "Nothing matches", "4 rows are loaded", "Delete 4 rows?". Behaviour: 250ms search debounce (unfiltered at 50ms, filtered at 300ms); state remembered per `stateKey`; lays out at laptop height. | **YES**, heavily. Any change to the table's counter wording, pager format, bulk-bar wording, button widget types (FilledButton vs a custom button) or replacing the mobile peek `BottomSheet` with a full-screen page breaks it. This is the single most restyle-sensitive test. |
| `booking_quick_add_widget_test.dart` (9 testWidgets) | The Add booking form. **Exact labels:** "Add booking", "Customer name *", "WhatsApp number", "What was booked *", "Selling price (PKR) *", "Airline *", "Hotel *", "City *", "Save & Open", "Save & New", "Save & Duplicate"; partial "needs a customer name", "ADDED IN THIS SITTING" (present wide, absent narrow). Must NOT find text containing "Cost", "Margin", "Profit". The first `TextButton` in the tree is tapped in one test. | **YES** on any field label change (including the " *" required marker style), the three save-button labels, or the "ADDED IN THIS SITTING" heading. The no-Cost/Margin/Profit assertion is a privacy rule: keep it. |
| `quotation_console_phase1_test.dart` (11 testWidgets, 8 tests) | Builder, list, bookings, PDF actions with a fake adapter. **By Key:** `ValueKey('console-table-skeleton')` on list and bookings loading (3 uses); `CircularProgressIndicator` absent. **By type:** `PopupMenuButton<String>`, `OutlinedButton`, and `TextFormField` found by key predicate. **Exact labels:** "Visas", "Add Adult line", "Payments & review", "Document", "Save quotation", "Preview PDF", "Print PDF", "Download PDF", "Urdu — اردو", "Could not build the PDF on this device. Try again."; partial: "Saving quotation", "Rendering PDF", "Storing in Drive", "Saved. Quotation number: MFLY-UMR-2026-0001", "Could not load the rate masters"; must NOT show "PlatformException" or a raw error marker. Also `kGatewayWait['quotationVoucher'] == Duration(seconds: 210)` and the voucher PREVIEW band (hard-constraint territory). | **YES** on step names, button labels, save-stage wording, switching `OutlinedButton`/`PopupMenuButton<String>` to custom widgets, or dropping the skeleton key. |
| `phase1_wizard_test.dart` (9 testWidgets, 15 tests) | Pricing maths (hard constraint, do not touch) plus builder UI. **Keys:** `TextFormField`s keyed `ValueKey('visa-…-type')`, `…-pax`, `…-rate` (found by predicate). **Exact labels:** "Payments & review" (6 uses), "Save quotation", "Visas", "Add Adult line", "Price summary", "PKR 15400", "Saved. Quotation number: MFLY-UMR-2026-0001", "Retry save with the SAME number", "Try again", "Could not load quotations"; partial: "Not saved.", "Could not load the saved quotation", "saved in the Sheets system", "Do not save from this screen". | **YES** on labels and on the `TextFormField` + key scheme of visa lines. Note "PKR 15400" pins the money FORMAT in the price summary (no thousands separator there). |
| `quotation_phase2_test.dart` (7 testWidgets, 9 tests) | The KEEP list: autosave drafts, restore, popup flow, validity, list KPIs, row actions, voucher picker. **Exact labels:** "New quotation — what are you quoting?", "Umrah Full Package", "Who is this quotation for?", "7 steps", "4-step builder · number issued on save", `widgetWithText(FilledButton, 'Create draft & open builder')`, `widgetWithText(TextField, 'Customer name')`, "Continue where you left off", "Continue building", "Restore draft", "Discard draft", "DRAFTS", "SENT TO CUSTOMER", "CONFIRMED", "FOLLOW-UP NEEDED", "PDF stored", "No PDF yet", "Open / Edit", "Open quotation", "Download PDF", "Issue voucher", "Issued this session", "Hotels", "Hotel"; partial "Step 2 of 7", "Autosaved". Tooltip 'Refresh'. Keyboard: Ctrl+S saves, Ctrl+Enter advances. Draft store wording via `autosaveAgeLabel`. | **YES**. This file is the executable form of the "KEEP (restyle, never remove)" list. Every label above either stays or the test is updated in the same commit, with the feature still present. |
| `quotation_pdf_actions_test.dart` (6 testWidgets, 9 tests) | `QuotationPdfActions`. **By type:** `OutlinedButton` ancestors, `PopupMenuButton<String>`, `Tooltip`. **Exact labels:** "Download PDF", "Copy link", "Share on WhatsApp", "Email", "PDF not stored yet — save the PDF to Drive first", "PDF link copied". Logic: share text carries number + customer + link and NO amounts; 03xx becomes 92xx for WhatsApp. | **YES** on labels and on button widget types. |
| `voucher_pdf_button_test.dart` (1 testWidgets) | `find.byTooltip('Download voucher PDF')` and `find.byIcon(Icons.download)`, one each. | **YES** if the icon or tooltip changes. |
| `campaign_service_key_test.dart` (7 testWidgets, 15 tests) | Mostly the PUBLIC campaign page (`MarketingLeadForm`, `FlightInquirySection`), out of scope. Admin part is a **source-read** of `admin_marketing.dart`: `campaignDocuments(` must occur exactly 2 times; batch-write anchors `set(ref, pageMap` and `set(target, docs.page` must exist. | **YES** if `admin_marketing.dart` is split into several files or its save code is refactored, even with identical behaviour. |

### 3.2 Golden tests (tagged `golden`, not run in CI)

| Test file | What it renders | Restyle breaks it? |
|---|---|---|
| `admin_redesign_golden_test.dart` (9) | `AdminSidebar(items: kAdminNavItems, selected: 1, …)` expanded 300x900 and collapsed 120x900; `AdminTopBar(title: 'Quotations', group: 'OPERATIONS', dueCount: 3, …)` 1280x64; `DashboardSectionHeader`, `DashboardKpiCard`, `DashboardPanel`; `AdminQuotationList`, `AdminQuotationBuilder`, `AdminQuotationBookings`, `AdminQuotationButton`. Finds by text "Payments & review", "Readiness check", "VOUCHERS". | Pixel output always changes. **Compile breaks** if constructor parameters of `AdminSidebar`, `AdminTopBar`, `DashboardKpiCard`, `DashboardPanel`, `DashboardSectionHeader`, `AdminQuotationButton` change or `kAdminNavItems` is removed, and a compile error in ANY file under `test/` shows up in `flutter analyze`, which IS a CI gate. So signature changes must update this file in the same commit even though the test itself is excluded. |
| `golden_console_test.dart` (3) | `SectionToolbar(title:, subtitle:, count:)`, `AppTable` with `AppColumn`, `AppBulkAction`, `StatusPill`, `AppMeter`, `DetailRow`; light and dark (`consoleBrightness.value = true`, `consoleTheme(ConsolePalette.night, AppTheme.light)`). Taps `find.byType(Checkbox).at(1)` and `find.text('Bilal Ahmed')`. | Same: pixels always; compile on any signature change to the older kit. |
| `phase1_goldens_test.dart` (5 + 1 PDF) | Builder step 7, list skeleton, list rows, vouchers tab, PDF actions panel at a true 1440x900. Same labels and keys as `phase1_wizard_test`. Implements all 12 members of `QuotationAdapter` in `_GoldenFake` (`:35-94`). | Same. Also breaks to compile if the `QuotationAdapter` interface changes (hard constraint says it should not). |

### 3.3 Source-read and logic tests (no widget is built)

| Test file | What it pins | Restyle breaks it? |
|---|---|---|
| `booking_lens_test.dart` (47 tests, 13 source reads) | **Source-read** of `admin_booking_crm.dart`: `applyLens(` occurrence count; `int n(BookingLens l) => applyLens(`; `staffCan(me, 'bookings.update')`; `if (canManage)`; `bookingWindowProvider.notifier`; `.widen()`; `showBookingDetail(context, b.number)`; `showNewBooking(context, ref)`; `showBookingReports(context)`; must not contain `Placeholder`. Of `admin_dashboard.dart`: `AdminBookingCrmSection`, `_perm('bookings.view')`. Of `admin_leads.dart`: the label `Convert to booking`, `bookingForLead`, `BookingPrefill.fromLead(`. Of `booking_detail.dart`: `read from the invoice and the ledger`, `showInvoiceEditor`, `if (reason.trim().isEmpty) return;`, `showDatePicker`, `tzLabel`, `staffCan(me, 'bookings.cancel')`, `async.hasValue && !async.hasError`, `is not there any more`, `bookingSpecFor(_kind).fields`, `for (final f in spec.fields) _field(f)`. Of `booking_reports_panel.dart`: `"Load more"`, `exportSheet(`, `exportPdf(`. Of `booking_quick_add.dart`: `repo.create(draft)` exactly once, `_inputs.values()`, `sellPkr: sell`, `needs a customer name`, `what the customer is paying`, `labelText: 'WhatsApp number'`, `_inputs.missing()`, `still needs:`, `nothing was written`, `class BookingPrefill`. Also `firestore.rules`. | **YES**, the most fragile source pin. It fixes private helper names, exact call expressions and user-facing phrases across 6 Booking CRM files. Splitting any of those files, renaming a helper, or re-wording "Convert to booking", "Load more", "is not there any more", "still needs:" breaks it. Treat as a checklist of behaviours to preserve, then update the strings deliberately. |
| `notify_events_test.dart` (27 tests, 6 source reads) | **Source-read** of `admin_notify_matrix.dart`: `notifyChannelLive(` count; no `resolveChannels`; `ch == 'inApp' || !enabled`; `for (final ch in ['whatsapp', 'push'])`; `not verified`. Of `admin_settings.dart`: `showNotifyMatrix(context)`. Of `admin_dashboard.dart`: `showMyNotifications(context)`, `_unreadOnly`, the label `Nothing matches that filter.`, `if (loud && unread)`, `showBookingDetail(context, opens)`, `const prefix = 'confirmedBookings/'`, `if (opens.isNotEmpty) 'tap to open'`, `_ => switch (n.type) {`. Counts `pushNotification(` vs `event: '` in several files. | **YES** if the notification centre moves out of `admin_dashboard.dart` (likely in a shell redesign) or is rewritten. All strings exist today (verified by grep). |
| `booking_calendar_test.dart` (28 tests, 2 source reads) | `booking_calendar_view.dart`: contains `calendarEvents(`; `_grid(` exactly 2; `showBookingDetail(` exactly 2; no `confirmedBookingsProvider`. `admin_booking_crm.dart`: `BookingCalendar(bookings: mine)` and **`label: Text('Calendar')`**. Logic: event titles "Check-in — Hotel", "Check-out — Hotel", "Departs — Air ticket", "Returns — Air ticket", "Free cancellation ends". | **YES**: `label: Text('Calendar')` pins both the label and the widget that carries it (a `label:` parameter, e.g. a SegmentedButton segment or a button). Event titles are data-layer strings shown to staff. |
| `booking_documents_test.dart` (22 tests, 5 source reads) | `booking_documents.dart` and `booking_documents_panel.dart` must not contain `.delete(`; panel must not contain "remove document" in any case; `supersededAt` present; no `'dataUri'`; `collection('blob')`; `booking_detail.dart` contains `BookingDocumentsPanel(`. Slot labels 'passport', 'eticket', 'photo'. | **YES** if the documents panel is no longer mounted from `booking_detail.dart`, or if a restyle adds a "Remove document" action (a product rule: nothing is deleted, it is superseded). |
| `booking_reports_test.dart` (43 tests, 1 source read) | `booking_reports_panel.dart`: `buildBookingReport(` exactly once; `table.headers`, `table.rows`; the import line `import '../../core/utils/export/exporter.dart'`; `exportSheet(`, `exportPdf(`; `myBookingsProvider` and not `confirmedBookingsProvider`; `table.isEmpty || _busy`; `kReportPreviewRows`; the sentence **"The export contains all of them."** Report headers: 'Airline', 'PNR / airline locator', 'Check-in', 'Nights/days'. | **YES** if the panel file moves directory (the relative import string is pinned), or the preview-cap sentence is reworded. |
| `booking_crm_test.dart` (55 tests, 3 source reads) | Several files must NOT contain `autoPost(`, `FinTxn(`, `collection('finTxns')`, `partyIdFor(` (Booking CRM never posts to the ledger). `booking_detail.dart` contains `b.leadId` and `b.leadCollection`. Model comments in `lib/data/models/booking_crm.dart`. | Low. Breaks only if the lead link stops being shown on the booking detail. |
| `attribution_labels_test.dart` (21 tests, 1 source read) | `admin_leads.dart` contains `attributionRows(lead.attribution)` and `DetailRow('Source', sourceLabel(lead.source))`; must not contain `utm_term`. Labels: 'Paid social', 'Came from'. | **YES** if the lead detail stops using the `DetailRow` widget from `admin_ui.dart` for the Source row (widget-type pin by source text). |
| `request_summary_test.dart` (29 tests, 1 source read) | `admin_hotel_desk.dart`: no inline `${…nights…} nights` or `${…rooms…} rooms` formatting (regex); `requestSummaryLine(` exactly once; `_requestSummary(r)` occurrence count. | **YES** if a restyle formats nights/rooms inline in a new card, or calls the summary from a second place. |
| `campaign_content_keys_test.dart` (7 tests, 4 source reads) | `admin_marketing.dart`: no "Why-us bullets"; `final draft = <String, dynamic>{` followed within 700 chars by the merge expression; `countdownTitle: _cfg.countdownTitle`; no `_campCountdownTitle`. | **YES** if the campaign editor's save code is restructured. |
| `request_state_test.dart` (18 tests) | `request_state.dart` labels: "NO VENDOR MATCHED", "HELD", "PIPELINE OFF", "DELIVERY FAILED", "DELIVERED 2", "NOT SENT", and their sort ranks and tones. | **YES** if status wording or casing is changed in the derivation (for example to sentence case "Delivery failed"). Change the display at the pill, not in the derived label, or update the test deliberately. |
| `booking_crm_table_test.dart` (12 tests) | `admin_booking_crm.dart` column definitions via `app_table.dart`: the hidden `_deep` search column finds PNR, supplier and service field values and stays out of the CSV; every numeric column has a `sortKey`. | Breaks if the Booking CRM list stops using `AppTable`/`AppColumn` or drops the `_deep` column. A new table component must keep these three behaviours. |
| `invoice_table_test.dart` (12 tests) | `admin_invoices.dart` columns: money sorts as money; outstanding from `balancePkr`; receipt is not given an invoice status; search reaches hidden columns. | Same as above for Invoices & Receipts. |
| `booking_reports_outstanding_test.dart`, `booking_costs_test.dart`, `booking_lifecycle_test.dart` | Report maths, `canSeeBookingCosts`, report ids ('margin', 'profitService', 'profitDay', 'all', 'upcoming', 'ttl', 'freecancel'), lifecycle through `BookingRepo` with a fake Firestore. | No, unless report ids or headers are renamed. |
| `invoice_ledger_test.dart` | `admin_providers.dart` ledger write order and `autoPost` results (voucher money rules: hard constraint). | No. Do not touch. |
| `quotation_adapter_test.dart` (37 tests) | `QuotationDraft.toJson/fromJson`, adapter calls, numbering "MFLY-UMR-2026-0352" (hard constraints). | No. Do not touch. |
| `d09_local_pdf_test.dart`, `document_theme_test.dart` | PDF render and Premium/Simple themes (hard constraint). | No. Do not touch. |
| `delivery_test.dart`, `marketing_perf_test.dart` | Pure functions in `admin_delivery.dart`, `marketing_perf.dart`. | No, unless those functions move file (import path). |

### 3.4 What this means in practice

- **Exact-label pins to carry into the copy deck** (changing any of these needs a same-commit test edit): "Try again", "Save quotation", "Payments & review", "Price summary", "Preview PDF", "Print PDF", "Download PDF", "Copy link", "Share on WhatsApp", "Email", "Issue voucher", "Open / Edit", "Open quotation", "Restore draft", "Discard draft", "Continue where you left off", "Continue building", "Add booking", "Save & Open", "Save & New", "Save & Duplicate", "Customer name *", "Selling price (PKR) *", "Convert to booking", "Calendar", "Load more", "Clear the search", "No bookings yet", the table counters ("4 rows", "2 of 4", "4 selected (2 not shown by this filter)", "1–10 of 25", "1 / 3"), the status words "DRAFTS", "SENT TO CUSTOMER", "CONFIRMED", "FOLLOW-UP NEEDED", "VOUCHERS", "NO VENDOR MATCHED", "HELD", "PIPELINE OFF", "DELIVERY FAILED", "NOT SENT".
- **Key pins:** `ValueKey('console-skeleton')`, `ValueKey('console-table-skeleton')`, visa line fields `ValueKey('visa-<id>-type' | '-pax' | '-rate')`.
- **Widget-type pins:** Material `Scaffold` + drawer + `Icons.menu`; `TextField` (table search, new-quotation customer name); `TextFormField` (builder lines); `Checkbox` (row select); `FilledButton`, `OutlinedButton`, `TextButton` with specific labels; `PopupMenuButton<String>` (row/PDF menus); `BottomSheet` (narrow quick view); `Tooltip`; absence of `CircularProgressIndicator` in loading states; `Icons.download`.
- **A premium redesign that introduces its own button, input or menu components will break the `widgetWithText(FilledButton, …)`, `byType(OutlinedButton)`, `byType(PopupMenuButton<String>)` finders even if labels are unchanged.** Two ways through: build the new components as thin wrappers that still render the Material widget inside (finders keep working), or change the tests to find by Key / semantics label in the first batch, before any visual change, so later batches are judged on behaviour.
- **Four structural moves are pinned by source text:** the sidebar file (`widgets/admin_sidebar.dart`), the section table (`_Section(Icons.…, '…'` in `admin_dashboard.dart`), the notification centre living in `admin_dashboard.dart`, and the Booking CRM file layout. The "one navigation model" goal touches all four. Plan a "re-point the pins" commit as part of the shell batch.

---

## 4. Screenshot capability: what can be rendered offline today, and a harness for before/after

### 4.1 The three rendering routes that already exist

**Route A: widget render in `flutter test` (offline, no Firebase).** Used by the three golden tests and by `tool/shots/campaign_shot_test.dart`. What makes it work:

- `test/flutter_test_config.dart:77-105` runs before every test file: sets `GoogleFonts.config.allowRuntimeFetching = false` and primes the 10 bundled faces. It "does NOT register the faces for rendering" (`:56-60`); each screenshot file must do that itself.
- Font registration for real text: the golden tests load each TTF under the per-weight family name google_fonts asks for (`Montserrat_700`, `Nunito_500`, …) with `FontLoader` (`golden_console_test.dart:226-252`, `admin_redesign_golden_test.dart:52-77`). Without it text paints as Ahem boxes.
- Icon registration: `MaterialIcons-Regular.otf` is loaded from `$FLUTTER_ROOT/bin/cache/artifacts/material_fonts` or `$HOME/flutter-sdk/bin/cache/artifacts/material_fonts` (`golden_console_test.dart:273-285`). If neither path exists every icon renders as an empty box, silently.
- Real theme: `AppTheme.light` (`admin_redesign_golden_test.dart:93-104`), or `consoleTheme(ConsolePalette.night, AppTheme.light)` plus `consoleBrightness.value = true` for dark (`golden_console_test.dart:137-143`, `:303`).
- Asset images need `tester.runAsync(() => precacheImage(...))` (`admin_redesign_golden_test.dart:42-50` for `assets/images/logo.png`).
- **Viewport: use `tester.view.physicalSize` + `devicePixelRatio = 1.0`, never `setSurfaceSize` alone.** `test/responsive_overflow_test.dart:19-39` documents the trap: `setSurfaceSize(Size(390, 900))` "DOES NOT make the app think it is on a 390px phone ... `MediaQuery.sizeOf()` ... returned **800.0**", so the app picks its desktop layout and paints it into a 390 surface: "a state that cannot exist". `phase1_goldens_test.dart:165-169` and `admin_menu_drawer_test.dart:70-72` do it correctly. `tool/shots/campaign_shot_test.dart:119-124` sets both, which is the safest pattern.

**Route B: a standalone shot rig outside `test/`.** `tool/shots/campaign_shot_test.dart` (public campaign page) "writes `build/shots/*.png` and passes whatever the page looks like. It lives OUTSIDE test/ so the default `flutter test` never picks it up" (`:14-21`). It captures the first `RenderRepaintBoundary` with `toImage(pixelRatio: 2.0)` (`:160-178`) at 1440x950, 1440x5200, 390x844 and 390x6400 (`:184-191`). This is the template to copy for the console.

**Route C: real browser against the Firebase emulators.** `tool/demo/admin-shot.mjs`: "Screenshots of the ADMIN DESK only — seeded data, real login" (`:1-6`). It seeds Firestore and Auth emulators with firebase-admin, serves `build/web`, drives Playwright Chromium, types the seeded staff login, clicks "Procurement Desk" via `flt-semantics`, and writes `tool/demo/proof/desk-desktop.png` (1600 wide) and `desk-laptop.png` (1000 wide) (`:74-124`). It needs a web build made with the emulator defines (`lib/data/firebase/firebase_bootstrap.dart:113-132`: `--dart-define=FIRESTORE_EMULATOR=127.0.0.1:8080` and `AUTH_EMULATOR`), Java 21 for the emulator, and Playwright at a hard-coded path (`:11`). It is the only route that renders screens whose widgets call `FirebaseFirestore.instance` directly, and the only one that shows the real CanvasKit rendering. It is slow and heavy; this audit did not run it.

### 4.2 What the 17 existing "before" screenshots really show

`docs/admin-redesign/screenshots/before/` holds 17 PNGs (8 copies of `test/goldens/console-*` and `phase1-*`, 9 `redesign-*` from `admin_redesign_golden_test.dart`). Three cautions before anyone uses them as the baseline:

1. **The 9 `redesign-*` shots were rendered with `setSurfaceSize` only** (`admin_redesign_golden_test.dart:110`, `:128`, `:146`, `:166`, `:208`, `:217`, `:228`, `:252`, `:263`), i.e. in the mismatched state section 4.1 warns about. Evidence: `redesign-quotation-list.png` is 3840x2400, which is the 1280x800 surface at the test default device pixel ratio 3.0, while `MediaQuery` still reported the default 800x600 view. In that image the "New quotation" button sits on a second row under the filters, which is consistent with a narrow layout painted on a wide canvas (I viewed this one image; the other eight were not opened). Treat all nine as unreliable pictures of the console at 1280 until re-rendered with `tester.view.physicalSize`.
2. **`redesign-quotation-list.png` is labelled "empty state" but shows the error state.** The test pumps `AdminQuotationList(viewer: _demoUser)` with no adapter (`:207-214`); the default is `LiveQuotationAdapter()` (`admin_quotation_list.dart:84`), which calls Firestore with no Firebase app. The image shows "Could not load quotations / Could not load the quotations. Check the connection and try again. / Try again". The same applies to `redesign-vouchers-scope.png` and the builder shots where no adapter is passed.
3. **The 3 `console-booking-*` shots are a mock screen, not the Booking CRM.** `golden_console_test.dart:145-212` builds a `SectionToolbar` + `AppTable` by hand from 7 invented rows (`:45-60`); it does not pump `AdminBookingCrmSection`. They show the kit, not the real section with its lens tiles, filters and calendar toggle.

Only the 5 `phase1-*` shots are true 1440x900 renders of real screens with a fake adapter. **No screenshot at 390 wide exists for any console screen.** No full-shell screenshot (sidebar + top bar + section) exists.

### 4.3 The rule about business figures in screenshots

`test/admin_redesign_golden_test.dart:5-6`: "Content policy: empty states and generic component labels only; **no business figures are invented for these screenshots.**" and `:32-37`: "Demo identity for screenshots only — never a real staff record" (`demo@example.invalid`, "Demo User"). KPI cards are rendered with label "Sample KPI" and value "—" (`:181-191`).

Older files do not follow it and should not be copied: `golden_console_test.dart:45-60` invents seven named customers with booking numbers and PKR amounts ("Ayesha Khan", "MF-BKG-260823-0007", 480000, "refund PKR 120000 owed"); `phase1_goldens_test.dart:236-258` uses "TEST WALKTHROUGH 2" with `netTotalPkr: 336105`; `tool/demo/admin-shot.mjs` seeds a "Demo Customer" with rate 250000 and uses a real-looking staff email address as the seeded login.

For the redesign harness: populated states are needed to judge tables, so the rule needs an owner-level reading. The safe interpretation is: (a) empty, loading and error states for every section with no data at all; (b) populated states only with data that cannot be mistaken for the business's own: customers named "Sample customer 1…n", obviously round placeholder amounts, numbers in the real format but a reserved range (the tests already use `MFLY-UMR-2026-0001`), a "SAMPLE DATA" caption burned into the frame; (c) never real names, real phone numbers, real staff emails or figures copied from production. Flag (b) for approval before building fixtures.

### 4.4 Why most sections render offline with no new fakes (their EMPTY state)

Every Firestore-backed provider the console reads returns an empty value when Firebase is not initialised. There are 73 `FirebaseBootstrap.initialized` gates in `lib/`, for example `lib/data/cms_providers.dart:19` and `lib/data/finance_providers.dart:14` (`if (!FirebaseBootstrap.initialized) return Stream.value(const []);`), `lib/features/admin/admin_providers.dart:128,151,159,173,215,228,389,417,430,443`, `admin_hotel_desk.dart:63,76,94,132,142,186,7865,8138`, `booking_providers.dart:46,62`, `admin_marketing.dart:39,52`, `admin_logs.dart:36`, `admin_wa_vendor_templates.dart:58`, `admin_delivery.dart:112,153`. `AdminRepo` only touches Firestore lazily (`FirebaseFirestore get _db => FirebaseFirestore.instance;`, `admin_providers.dart:503`), so constructing it is safe; calling a write is not.

The one provider that must be overridden for anything to show is `staffSelfProvider`: offline it emits `null` (`admin_providers.dart:46`), which is the lockout screen. `test/admin_menu_drawer_test.dart:38-65` shows the working recipe: override `staffSelfProvider`, `leadsProvider`, `activityProvider`, `notificationsProvider`, `deskMetricsProvider`, `finTxnsProvider`, `partiesProvider`, `finAccountsProvider`, then `MaterialApp(home: AdminDashboard())`. That test is the proof that the whole shell plus the Dashboard section builds offline.

There is no route or parameter to open a given section: `AdminDashboard` keeps the selection in private state (`int _index = 0;`, `admin_dashboard.dart:297`) and the layout switches on `MediaQuery.sizeOf(context).width >= 980` (`:488`; below it the rail is a `Drawer(width: 264)`, `:530-532`). A harness reaches a section by tapping its label in the sidebar (wide) or tapping `Icons.menu` then the label (narrow).

The Quotations module does not use providers at all. It takes a `QuotationAdapter` through its constructor (`widgets/admin_quotation_button.dart:33-38`, `quotation/admin_quotation_list.dart:81-87`), and four test files already implement fakes (`phase1_goldens_test.dart:35-94 _GoldenFake`, `phase1_wizard_test.dart:30 FakeQuotationAdapter`, `quotation_phase2_test.dart:28 _FakeAdapter`, `quotation_console_phase1_test.dart:45 _FakeTransport`). But `AdminDashboard` builds it as `AdminQuotationModule(viewer: me)` with no adapter (`admin_dashboard.dart:479-480`), so inside the full shell it always gets `LiveQuotationAdapter()` and shows the error state offline. To screenshot Quotations with data inside the shell, the harness must pump `AdminQuotationModule(viewer:, adapter: fake)` in its own frame, or the shell needs an injection seam (a small code change, to be decided in the plan).

### 4.5 Section by section: providers read, direct Firestore use, what a harness needs

How to read this table. "Providers" lists what the section's own file passes to `ref.watch/read` (extracted by grep; counts omitted). "Direct Firebase in widget code" lists `FirebaseFirestore.instance` / `FirebaseAuth.instance` call sites that are NOT inside a provider body, so `ProviderScope(overrides:)` cannot replace them; I classified each as build-time (runs when the screen or dialog builds) or action-time (runs on a tap) by reading the enclosing code. For `admin_hotel_desk.dart` (41 sites in 8,145 lines) I read the enclosing context of each site, not every line of the file. "Offline today" is what Route A is expected to show with only the `staffSelfProvider` override; apart from Dashboard and the Quotations pieces this is deduced from the gates in 4.4 and has NOT been run.

| # | Section (sidebar label) | Widget, file:line | Providers read | Direct Firebase in widget code | Offline today (Route A) | New fakes for a populated shot |
|---|---|---|---|---|---|---|
| 1 | Dashboard | `AdminDashboardHome`, `admin_dashboard_home.dart:25` | `leadsProvider`, `activityProvider`, `staffSelfProvider`, `partiesProvider`, `finTxnsProvider`, `finAccountsProvider`, `deskMetricsProvider` | none | **Proven**: empty dashboard (`admin_menu_drawer_test.dart`) | `Lead`, `ActivityEntry`, `FinTxn`, `Party`, `FinAccount` lists; `DeskMetrics` (constructor already shown in the drawer test) |
| 2 | Quotations | `AdminQuotationModule`, `widgets/admin_quotation_button.dart:30` (tabs: list, bookings/vouchers, masters; builder; new-quotation popup) | none (constructor `QuotationAdapter`) | none in the screens; `LiveQuotationAdapter` reads Firestore (`quotation_adapter.dart:924`, `:983`) | Error state unless a fake adapter is passed. **Proven** with fakes: list rows, list skeleton, builder step 7, vouchers tab, PDF actions (`phase1_goldens_test.dart`) | none new: reuse `_GoldenFake`; add rows for KPI strip, draft store entry for "Continue where you left off", masters rows |
| 3 | Leads & CRM | `AdminLeadsSection`, `admin_leads.dart:56` | `staffSelfProvider`, `adminRepoProvider`, `leadsWindowProvider`, `staffListProvider`, `leadsProvider`, `leadNotesProvider` | build-time in the lead detail dialog: `FutureBuilder(future: FirebaseFirestore.instance.collection('bookings').doc(..).collection('documents')` (`:1534`); action-time: `BookingRepo(FirebaseFirestore.instance, …)` on Convert (`:1624`), `FirebaseAuth.instance.currentUser` in an error path (`:621`) | List: empty. Lead detail dialog for a booking-type lead: throws (no Firebase app) | `Lead` list, `StaffMember` list, notes. Detail-with-documents needs Route C or a seam |
| 4 | CRM Insights | `AdminCrmInsights`, `admin_crm_insights.dart:23` | `leadsProvider`, `staffListProvider`, `activityProvider` | none | empty | `Lead`, `StaffMember`, `ActivityEntry` (shared with 1 and 3) |
| 5 | Booking CRM | `AdminBookingCrmSection`, `admin_booking_crm.dart:216` | `confirmedBookingsProvider`, `bookingWindowProvider`, `staffSelfProvider`, `myBookingsProvider`, `invoicesProvider` | none in the list. Booking detail dialog: build-time `BookingRepo(FirebaseFirestore.instance, …)` (`booking_detail.dart:82`) and a timeline `StreamBuilder` on `FirebaseFirestore.instance.collection('confirmedBookings')…collection('timeline')` (`:754`); quick-add save (`booking_quick_add.dart:617`), costing save (`booking_costing.dart:219`), documents repo (`booking_documents_panel.dart:31`) | List, lens tiles, calendar: empty. Add booking form: **proven** to build (`booking_quick_add_widget_test.dart`). Booking detail: throws offline | `ConfirmedBooking` list (+ `InvoiceDoc`) for list/calendar. **Booking detail needs Route C or a seam** |
| 6 | Marketing Pages | `AdminMarketingSection`, `admin_marketing.dart:65` | `marketingPagesProvider`, `staffSelfProvider`, `campaignRoutingProvider` | action-time writes (`:398`, `:478`, `:563`, `:1006`); routing panel stream `campaignRequestsStream` is ungated (`campaign_routing_panel.dart:507-511`) | empty list; campaign routing panel throws if it mounts the requests stream | `MarketingPage` list, routing map; routing panel needs Route C or a seam |
| 7 | Google Sheets | `AdminSheetsSection`, `admin_sheets.dart:26` | `staffSelfProvider`, `adminRepoProvider`, `sheetConnectionsProvider`, `sheetsSyncProvider`, `integrationSettingsProvider` (`lib/data/sheets/sheets_sync.dart:36,53,477`) | none | empty / not connected | sheet connection docs, integration settings map |
| 8 | Invoices & Receipts | `AdminInvoicesSection`, `admin_invoices.dart:51` | `staffSelfProvider`, `invoicesProvider`, `adminRepoProvider`, `paymentSettingsProvider`, `invoicesWindowProvider`, `finPermsProvider`, `docSettingsProvider` | action-time only (`FirebaseAuth.instance.currentUser` in a delete error path, `:391`) | empty | `InvoiceDoc` list; doc/payment settings maps |
| 9 | Packages & Services | `AdminPackagesSection`, `admin_packages.dart:40` | `adminRepoProvider`, `staffSelfProvider`, `adminPackagesProvider` | none | empty | `TravelPackage` list (do NOT reuse `lib/data/sample_data.dart` prices as if real; see 1.6) |
| 10 | Group Tickets | `AdminGroupTicketsSection`, `admin_group_tickets.dart:36` | `staffSelfProvider`, `adminRepoProvider`, `groupTicketsProvider` (`lib/data/group_tickets_providers.dart:8`) | none | empty | `GroupTicket` list |
| 11 | Services & Rates | `AdminServicesCms`, `admin_services_cms.dart:18` | `adminRepoProvider`, `servicesProvider`, `categoriesProvider`, `rateOptionsProvider` (`lib/data/cms_providers.dart:36-42`) | none | empty | `ServiceCategory`, `ServiceItem`, `RateOption` |
| 12 | Visas | `AdminVisasScreen`, `admin_visas.dart:17` | `visaProductsProvider` (`cms_providers.dart:103`), `adminRepoProvider` | none | empty | `VisaCountry` list |
| 13 | Procurement Desk | `AdminHotelDesk`, `admin_hotel_desk.dart:474` | `adminRepoProvider`, `vendorsProvider`, `staffSelfProvider`, `hotelRequestsProvider`, `hotelQuotesProvider`, `procurementFxProvider`, `sheetsSyncProvider`, `marginPolicyProvider`, `integrationSettingsProvider`, `marketingPagesProvider`, `legacyVendorsProvider`, `docSettingsProvider`, `deskMetricsProvider`, `bookingMirrorFailuresProvider`, `adminHotelsProvider` | 41 direct `FirebaseFirestore.instance` sites + `adminGateway(...)` HTTP calls. Those I checked are action-time or in sub-dialogs: connection health panel (`:1160-1330`, calls the gateway and reads `settings/integrations`), send-to-vendors ledger (`:3040-3044`), approve-quote batch (`:5150`), vendor sheet create/share (`:6433`, `:7071`), `_showSheetCodes` (`:1601`). Also `vendor_pipeline_dialogs.dart:64,293,756,883` and delivery streams (gated). | Board and tabs: empty (expected). Health panel, send, approve, vendor dialogs: throw or hang offline | `HotelRequest`, `VendorQuote`, `Vendor` lists, FX and margin maps, `DeskMetrics`. **Sub-dialogs need Route C.** This is the largest and least mockable section |
| 14 | Finance Dashboard | `FinanceDashboardScreen`, `admin_finance.dart:41` | `finTxnsProvider`, `finPermsProvider`, `finAccountsProvider`, `adminRepoProvider`, `partiesProvider`, `bookingFilesProvider`, `serviceCostsProvider` (file-level list for all `admin_finance.dart` screens) | none at build | empty | `FinTxn`, `FinAccount`, `Party` |
| 15 | Chart of Accounts | `ChartOfAccountsScreen`, `admin_finance.dart:92` | as 14 | none at build | empty | `FinAccount` |
| 16 | Journal Entry | `JournalEntryScreen`, `admin_journal.dart:33` | `finPermsProvider`, `adminRepoProvider`, `finAccountsProvider` | action-time batch write (`:102`) | empty form | `FinAccount` |
| 17 | Bank Reconciliation | `BankReconcileScreen`, `admin_reconcile.dart:20` | `finTxnsProvider`, `finAccountsProvider` | none | empty | `FinTxn`, `FinAccount` |
| 18 | Customers | `FinPartiesScreen(type: 'customer')`, `admin_finance.dart:76` | as 14 | action-time `parties` read on import (`:1771`) | empty | `Party` (type customer), `FinTxn` |
| 19 | Vendors | `FinPartiesScreen(type: 'vendor')`, `admin_finance.dart:76` | as 14 | as 18 | empty | `Party` (type vendor), `FinTxn` |
| 20 | Statements | `PartyStatementsScreen`, `finance_statement.dart:23` | `partiesProvider`, `finTxnsProvider`, `finPermsProvider`, `docSettingsProvider`, `adminRepoProvider` | action-time import loop (`:571`) | empty | `Party`, `FinTxn`, doc settings |
| 21 | Posting Center | `PostingCenterScreen`, `admin_finance_saas.dart:59` | `finPermsProvider`, `adminRepoProvider`, `staffSelfProvider`, `staffListProvider`, `serviceCostsProvider`, `rateOptionsProvider`, `pricingSettingsProvider`, `financeUsersProvider`, `docSettingsProvider`, `adminPackagesProvider` (file-level list for all `admin_finance_saas.dart` screens) | none | empty | depends on what it posts from: `InvoiceDoc`/`FinTxn` |
| 22 | Vouchers | `VouchersScreen`, `admin_finance.dart:66` | as 14 | action-time: attachment blob read (`:663`), voucher create (`:1464`) | empty register | `FinTxn` of each voucher type |
| 23 | Bank & Cash | `BankCashScreen`, `admin_finance.dart:108` | as 14 | none at build | empty | `FinAccount` (bank/cash), `FinTxn` |
| 24 | File Costing | `FileCostingScreen`, `admin_finance.dart:85` | as 14 (`bookingFilesProvider`) | action-time: "From Booking" reads `bookings` (`:2110`), new file write (`:2189`) | empty | `BookingFile` list |
| 25 | Service Costing | `ServiceCostingScreen`, `admin_finance_saas.dart:264` | as 21 (`serviceCostsProvider`, `rateOptionsProvider`) | none | empty | `ServiceCost`, `RateOption` |
| 26 | Reports & Statements | `FinanceReportsScreen`, `admin_finance.dart:99` | as 14 | none at build | empty reports | `FinTxn`, `FinAccount`, `Party` |
| 27 | Tax & Charges | `TaxChargesScreen`, `admin_finance_saas.dart:631` | as 21 (`pricingSettingsProvider`) | none | defaults | pricing settings map |
| 28 | Document Branding | `DocBrandingScreen`, `admin_finance_saas.dart:878` | as 21 (`docSettingsProvider`) | none | defaults | doc settings map. Hard constraint: this screen configures PDF documents; restyle the screen, not the documents |
| 29 | Finance Users | `FinanceUsersScreen`, `admin_finance_saas.dart:1275` | as 21 (`financeUsersProvider`, `staffListProvider`) | none | empty | `FinanceUser`, `StaffMember` |
| 30 | Website Content | `AdminContentCms`, `admin_content_cms.dart:17` | `adminRepoProvider`, `siteSettingsProvider`, `pricingSettingsProvider`, `heroSettingsProvider`, `botSettingsProvider` | none | empty / defaults | settings maps |
| 31 | User Management | `AdminStaffSection`, `admin_staff.dart:64` | `adminRepoProvider`, `staffSelfProvider`, `staffListProvider` | action-time: create user through a secondary Firebase app (`:36-41`), password reset email (`:268`) | list: empty | `StaffMember` list (demo identities only, per 4.3) |
| 32 | WhatsApp Templates | `AdminWhatsAppTemplates`, `admin_whatsapp_templates.dart:20` | `waTemplatesProvider` (`lib/data/notifications.dart:207`), `adminRepoProvider` | none | defaults | templates map |
| 33 | Vendor WA Templates | `AdminVendorWaTemplates`, `admin_wa_vendor_templates.dart:68` | `vendorWaTemplatesProvider` (`:56`, gated) | action-time: save (`:459`), delete (`:874`); API calls at `:92-313` | empty | template docs |
| 34 | Twilio / WhatsApp Setup | `AdminTwilioSetup`, `admin_twilio.dart:23` | `notificationSettingsProvider` (`notifications.dart:196`), `adminRepoProvider` | action-time API call (`:148`) | defaults | settings map (never real credentials) |
| 35 | Email & AI Setup | `AdminEmailAiSetup`, `admin_email_ai.dart:28` | `adminRepoProvider`, `notificationSettingsProvider` | action-time API call (`:175`) | defaults | settings map (never real credentials) |
| 36 | System Logs | `AdminSystemLogs`, `admin_logs.dart:63` | `notificationOutboxProvider`, `internalQueueProvider`, `gatewayJobsProvider`, `emailLogProvider` (`:54-60`, shared stream helper gated at `:36`) | none outside the providers | empty | four log lists |
| 37 | Settings | `AdminSettingsSection`, `admin_settings.dart:243` | `adminRepoProvider`, `paymentSettingsProvider`, `notificationSettingsProvider`, `currencyRatesProvider` | **build-time, ungated:** `_MarketingTrackingCard.initState` calls `FirebaseFirestore.instance.doc('settings/marketing').get()` (`:741-746`), and the card is mounted directly in the section (`:388`). Also a read-back at `:790`. | **Expected to throw** when that card builds (no Firebase app). The only section whose first screen cannot be rendered by provider overrides | Needs Route C, or a one-line gate (`if (!FirebaseBootstrap.initialized) return;`) / moving the read into a provider. That is a code change: plan decision |

Shell and gate (not sidebar sections but needed in the pack):

| Surface | File | Offline today | Note |
|---|---|---|---|
| Sidebar, expanded and collapsed | `widgets/admin_sidebar.dart`, fed by `kAdminNavItems` (`widgets/admin_nav_config.dart:72`) | **Proven** (`admin_redesign_golden_test.dart:109-143`) | no providers |
| Top bar | `widgets/admin_topbar.dart` | **Proven** (`:145-163`) | no providers; `dueCount` passed in |
| Notification centre ("My notifications") | `admin_dashboard.dart` + `admin_notify_matrix.dart` | needs `notificationsProvider` override; `myNotifyPrefsProvider` is NOT gated (`admin_notify_matrix.dart:442-449` goes to `FirebaseFirestore.instance` whenever a staff member is present), so it must be overridden too | new fake: `AppNotification` list, prefs map |
| "Awaiting access" lockout | `admin_dashboard.dart:448-461` | reads `FirebaseAuth.instance.currentUser?.email` at build: throws offline | Route C only |
| Sign-in gate | `admin_screen.dart:21-34` | offline it shows the "backend not connected" waiting state, not the login form | login form needs Route C |

Summary of 4.5: with one override (`staffSelfProvider`) Route A should render the first screen of **36 of 37 sections in their empty state** (2 proven by existing tests, 34 deduced, not run). Settings is the exception. Populated states need new fixtures for 23 model types (listed in 4.6). Surfaces that need the emulator route or a small injection seam: Settings (first screen), Booking detail, Lead detail documents, Marketing routing panel, Procurement sub-dialogs (health, send, approve, vendor sheet), the lockout screen and the login form.

### 4.6 Proposed harness for before/after screenshots

One rig, two viewports, same file used for "before" (run on today's code) and "after" (run on each redesign batch).

**Location and invocation.** `tool/shots/admin_console_shot_test.dart`, outside `test/` so `flutter test` and CI never pick it up (the convention `campaign_shot_test.dart:14-21` set). Run with `flutter test tool/shots/admin_console_shot_test.dart --dart-define=SHOT_SET=before` (or `after-batch-N`). Output: `docs/admin-redesign/screenshots/<set>/<nn>-<section-slug>--<state>--<1440x900|390x844>.png`. It asserts nothing about pixels; it fails only if a screen throws.

**Setup (copy, do not reinvent).**
1. Register the 10 bundled faces under `<Family>_<weight>` and the bare family, plus `MaterialIcons` from the SDK cache, exactly as `golden_console_test.dart:226-285` and `campaign_shot_test.dart:47-77`. Fail loudly if `MaterialIcons-Regular.otf` is not found (today it is skipped silently and icons become boxes).
2. `GoogleFonts.config.allowRuntimeFetching = false` (already suite-wide via `test/flutter_test_config.dart` only for files under `test/`; a rig under `tool/shots/` must set it itself).
3. Viewport: `tester.view.physicalSize = size; tester.view.devicePixelRatio = 1.0; await tester.binding.setSurfaceSize(size);` with both torn down (`campaign_shot_test.dart:119-124`). Sizes: `Size(1440, 900)` and `Size(390, 844)`.
4. Theme: `AppTheme.light` for the light set; a second pass with `consoleBrightness.value = true` + `consoleTheme(ConsolePalette.night, AppTheme.light)` for the dark set (`golden_console_test.dart:137-143`, `:303-304`). The console has a dark mode today; the pack should show whether the redesign keeps it.
5. `precacheImage(AssetImage('assets/images/logo.png'))` inside `tester.runAsync` (`admin_redesign_golden_test.dart:42-50`).
6. Do not use `pumpAndSettle` on screens with a skeleton shimmer or any repeating animation (it never settles); pump a fixed number of frames as `campaign_shot_test.dart:157-159` and `admin_menu_drawer_test.dart:76-78` do.
7. Capture: find the root `RenderRepaintBoundary`, `toImage(pixelRatio: 2.0)`, write PNG (`campaign_shot_test.dart:160-178`).

**Frame.** Pump the real shell so the picture includes navigation:

```dart
ProviderScope(
  overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(demoStaff)),   // 'Demo User', demo@example.invalid, superAdmin
    ...fixtureOverrides(state),                                          // per state, below
  ],
  child: MaterialApp(theme: AppTheme.light, debugShowCheckedModeBanner: false,
      home: const AdminDashboard()),
)
```

then select the section: at 1440 tap `find.text('<sidebar label>')` in the rail; at 390 tap `find.byIcon(Icons.menu)` first (the drawer recipe from `admin_menu_drawer_test.dart:81-95`), capture the open drawer once, then tap the label. For Quotations pump `AdminQuotationModule(viewer: demoStaff, adapter: fake)` inside a small stand-in frame, until the shell can inject an adapter.

**States per section (the matrix the redesign brief asks for).**

| State | How |
|---|---|
| empty | no data overrides (providers return empty offline) |
| loading | override the section's main provider with a stream that never emits (`const Stream.empty()`); for Quotations a `Completer` gate as `phase1_goldens_test.dart:218` |
| error: no access | `Stream.error(Exception('[cloud_firestore/permission-denied] missing'))` (the string `console_states_test.dart:53` uses) |
| error: connection | `Stream.error(Exception('unavailable'))` |
| populated | fixture lists (subject to 4.3) |
| primary dialog / editor open | tap the section's primary action after the populated shot |
| department view | same with `demoStaff` in a non-admin department, to show the reduced sidebar |

That is 37 sections x 2 widths x at least 3 states (empty, loading or error, populated) = 222 images minimum per set, before dialogs and dark mode. Generate them in a loop over a table of `(label, slug, provider overrides)` so adding a state is one row.

**Fixtures.** One file, `tool/shots/admin_fixtures.dart`, exporting typed sample lists per model and a `fixtureOverrides(state)` function. Model types needing a fixture builder (none exists today outside the quotation fakes): `Lead`, `ActivityEntry`, `StaffMember`, `AppNotification`, `ConfirmedBooking`, `InvoiceDoc`, `MarketingPage`, `TravelPackage`, `GroupTicket`, `ServiceCategory`, `ServiceItem`, `RateOption`, `VisaCountry`, `HotelRequest`, `VendorQuote`, `Vendor`, `DeskMetrics`, `FinTxn`, `FinAccount`, `Party`, `BookingFile`, `ServiceCost`, `FinanceUser`, and the settings maps (doc, payment, pricing, site, hero, bot, notification, integration, WA templates). Keep fixtures out of `lib/` so they never enter the web bundle (bundle budget, section 1.7).

**What Route A cannot show, and the fallback.** For Settings, Booking detail, Lead detail documents, the Marketing routing panel, Procurement sub-dialogs, the lockout screen and the login form, either (a) extend `tool/demo/admin-shot.mjs` (Route C): seed the emulators with the same fixture data, build once with the emulator defines, and loop over the sidebar labels through `flt-semantics` at viewports 1440x900 and 390x844; or (b) add narrow injection seams during the redesign (a `firestoreProvider`, or moving the seven in-widget reads listed in 4.5 behind providers). Option (b) is a behaviour-neutral refactor of UI-layer files but it is still a code change to the data access of those widgets, so it needs to be named in the plan and approved. Route C also gives the only true-browser check (CanvasKit text rendering, real scroll and hover) and should be used for a final sample of 8 to 10 key screens per batch even where Route A works.

**Known limits to state in the approval pack.** Route A renders with the Flutter test engine, not CanvasKit in Chrome: text anti-aliasing and shadows differ slightly from production. PNGs are SDK-dependent at the sub-percent level (`golden_console_test.dart:11-16`), so "before" and "after" must be rendered on the same Flutter version. A widget render cannot show hover, focus rings in motion, or scroll behaviour.

**This machine.** I did not check whether a Flutter SDK is installed here, and did not run any `flutter` command (the assignment forbids builds and long-running processes). The harness above is a proposal from reading the code, not a tested script.

---

## 5. UX decisions already made (docs/specs) that the redesign should honour or consciously revisit

### 5.1 `docs/specs/backend-app-ux.md` ("The console stops being a website", shipped in `1e8bd66`, PR #212)

The design spine of the last console overhaul. Its six principles (`backend-app-ux.md:15-37`) are compatible with the Linear/Stripe/HubSpot target and should be treated as standing decisions:

| # | Decision | Where | Honour or revisit |
|---|---|---|---|
| 1 | "The workspace never goes away": open a panel over the list and come back to the same filter, scroll position and selected row | `:18-21` | Honour. This is why row click opens a quick view beside the table instead of navigating (`:413-434` of `app_table_widget_test.dart`). A redesign that turns every row click into a page navigation reverses it. |
| 2 | "Entry is a station, not a trip": Save / Save & New / Save & Duplicate, the last saved records listed beside the form | `:22-25`, click counts `:57-61` | Honour. Pinned by `booking_quick_add_widget_test.dart` ("Save & Open", "Save & New", "Save & Duplicate", "ADDED IN THIS SITTING"). Conflict to resolve with the brief's "one clear primary action per screen": three save buttons need a primary + split/secondary treatment, not removal. |
| 3 | "The list is a tool, not a report": search, sort, filter, choose columns, select many, bulk act, export, in the list | `:29-31` | Honour. Delivered by `AppTable<T>` (`lib/features/admin/widgets/app_table.dart`). Three claims "each pinned by a test" (`:112-121`): export = filtered rows + visible columns; select-all takes the filtered set; hidden selections are declared ("4 selected (2 not shown by this filter)"). |
| 4 | "Density is respect": "dense where data lives, generous where decisions are made" | `:32-34`; enforced by `check_density.mjs` | Revisit consciously. Premium SaaS spacing tends to be more generous than this console's 16px panels and 11.5px dense body. Keep the principle (20 rows visible, not 6) and re-express it in the new tokens; update or retire the guard in the same batch (section 1.8). |
| 5 | "Feedback is immediate and specific": a saved indicator beside the thing saved "beats a toast that has already gone" | `:35-37` | Honour, with one correction: the spec's example text is "✓ Saved 12:42". The character U+2713 is in neither bundled font (section 1.2) and would fail `check_glyphs` if rendered as text. Use `Icons.check` + "Saved 12:42". |
| 6 | "Nothing changes what the code DOES. Every panel is redrawn around the mechanism underneath it" | `:41-44` | Honour. Same as this redesign's hard constraints. |
| 7 | "No screen is left half-migrated. A wave finishes a pattern everywhere it applies, or it is not in the wave." | `:45-46` | Honour, and note it has NOT held: two visual systems live side by side today. The redesign's batches should each finish a pattern across all 37 sections. |
| 8 | "Keyboard is an accelerator, never a requirement. Every shortcut has a visible control that does the same thing." | `:47-48` | Honour (Ctrl+S / Ctrl+Enter in the builder are pinned by `quotation_phase2_test.dart`). |
| 9 | "Density has a floor. Contrast and hit targets stay accessible; `check_contrast.mjs` still has to pass." | `:49-50` | Honour; extend the contrast guard to the new palette (section 1.4). |
| 10 | One click on a row peeks; the explicit "Open" control goes through. `onDoubleTap` was removed because every click paid the 300ms double-tap wait | `:138-147` | Honour. Do not add double-click-to-open. |
| 11 | Table state (search, sort, hidden columns, page, selection) is remembered per `stateKey`, in memory only, per session. "a filter somebody set three weeks ago silently hiding rows today is a support call" | `:128-131` | Honour: do not persist list filters to local storage or the server. (Autosave DRAFTS for quotations are a separate, kept feature.) |
| 12 | Table search is debounced at 250ms in the kit; clearing is instant | `:245-261` | Honour; pinned by two tests. |
| 13 | Booking CRM: a hidden searchable `_deep` column keeps PNR / confirmation / visa number / supplier search working and never exports | `:176-188` | Honour; pinned by `booking_crm_table_test.dart`. Any new table component needs "searchable but never rendered or exported" columns. |
| 14 | Booking CRM columns "Needs doing" and "In" (days to travel, coloured by tier) exist "because a list should answer without being opened"; no-date sorts last | `:169-172`, `:190-194` | Honour. |
| 15 | Leads: bulk actions stay one batched write each behind `runGuarded`; a non-overseer gets no checkbox column at all ("the absence of a control rather than a disabled one") | `:224-236` | Honour. Design rule to carry: permission-gated controls are hidden, not disabled, in this console. (The desk audit's finding 6 argues the opposite for lead delete; see 5.3.) |
| 16 | Leads keeps its own 19-column Excel/PDF export, gated on `crm.export`; the table's export is switched OFF there. "Two export buttons producing different files is worse than one." | `:238-243` | Honour: one export per screen. Same on the procurement board (`:333-335`). |
| 17 | Procurement board: two derived states ("To suppliers", "To customer") are sortable columns, sorted by RANK (broken first, then waiting, then done), not alphabetically; the quick view says in words why a request is held | `:303-325` | Honour; pinned by `request_state_test.dart`. Status labels are upper-case words from `request_state.dart`. |
| 18 | Procurement board keeps all row actions (send/re-send, internal costing PDF, communications log, delete, conditional send-to-vendors, repair-row, retry-customer) | `:327-335` | Honour: restyle, never remove. |
| 19 | Accounts: every money column is numeric, right-aligned, tabular figures, with a `sortKey`; Outstanding reads the model's `balancePkr`; overpayment shows negative; a receipt does not show an invoice status | `:351-365` | Honour; pinned by `invoice_table_test.dart`. Tabular figures depend on the `tnum` feature kept in the font subsets (`assets/google_fonts/README.md`). |
| 20 | Domain-specific delete confirmations must survive: invoice delete explains that the document AND its auto-posted ledger entries go together and that a paid invoice's receipt stays; leads bulk delete counts inquiries and bookings separately and warns about passport/CNIC scans. `AppBulkAction.confirms: false` suppresses the generic dialog when an action has a better one | `:380-393` | Honour. The brief's "confirmation on destructive actions" must NOT be met with one generic "Delete N rows?" dialog; that exact regression already happened once. |
| 21 | "Read what a widget does before deleting it, not just whether anything still points at it." | `:403-410` | Honour as a process rule for every batch. |

Numbers recorded there that are now stale and should not be quoted: "41,097 lines across lib/features/admin/" and "934 Dart tests · 174 node suites · 14 build guards" (`:91`, `:371-372`). `deploy.yml:75` says 1,011 tests; `tool/build/` has 19 `check_*.mjs` guards today; `admin_hotel_desk.dart` alone is 8,145 lines.

### 5.2 `docs/specs/booking-crm-ux.md` ("Booking CRM UX + backend UI — the audit, and what it decided")

| # | Decision | Where | Honour or revisit |
|---|---|---|---|
| 1 | Cost and margin are hidden from the desk. Gate: `accounts.costing` (`canSeeBookingCosts(me)`: Accounts department by membership, Super Admin / system admins, or an explicit grant). Behind it: Cost and Margin figures, the cost input in the component editor, the costing panel, four profit reports. Never behind it: selling price, paid, outstanding | `:33-35`, `:50-60` | Honour. Privacy rule, pinned by `booking_quick_add_widget_test.dart` (no "Cost", "Margin", "Profit" text in the form) and `booking_costs_test.dart`. Screenshots for a desk user must be taken with a non-Accounts demo staff to prove it. |
| 2 | "Hidden is not zeroed — the cost controller carries the stored figure through an edit made by someone who cannot see it." | `:62-63` | Honour: a restyled editor must keep the hidden field in the form state. |
| 3 | The Procurement Desk still shows supplier cost and margin to the buying desk ("Not touched") | `:65-68` | Honour: do not "harmonise" by hiding cost there. |
| 4 | One-click Add Booking: customer, phone (optional), service, that service's own fields, selling price, save; one write at the end; nothing created until Save | `:70-75` | Honour (`booking_quick_add.dart`). |
| 5 | The quick form and the component editor share `booking_service_form.dart`, rendered from `BookingSpec`, so fields cannot drift | `:77-78`, `:14` | Honour: forms are generated from the spec; the redesign styles the generated fields, it does not hand-lay-out per service. |
| 6 | Converting a lead opens the same form through `BookingPrefill.fromLead` | `:80-82` | Honour; pinned by `booking_lens_test.dart`. |
| 7 | Selling price is authoritative from the linked invoice when one exists; "Nothing new posts to the ledger" from the Booking CRM | `:40-44`, `:99-104` | Honour (hard constraint: money rules). The money panel text "read from the invoice and the ledger" is pinned. |
| 8 | Reports behind the costing gate: profit per booking, by service, by day, by month, each with a TOTAL row | `:106-107` | Honour. |
| 9 | Console: "A search on the rail that filters what is drawn rather than what exists; a group heading only when something under it survived; the department named in the footer." Payment and travel-window filters on the booking list; selling figure on every row | `:109-114` | **Revisit consciously.** The rail search no longer exists: `test/console_states_test.dart:181-190` records that the 30 Oct 2026 redesign "rewrote the dashboard and moved the rail into `AdminSidebar`, dropping the search entirely" and says: "If the search comes back, that is a feature decision, not a test fix". With 37 destinations, a command palette or rail search is an obvious candidate for the new navigation model; it must be decided, not drifted into. The other two (no empty group headings, department named in the rail footer) are still true and pinned by source-read. |

### 5.3 `docs/specs/desk-audit.json` (7 findings on the Procurement Desk and Leads; added in `421f7df`, fixes in `35139bd`)

Line numbers inside the JSON are stale (it cites `admin_hotel_desk.dart:95-104`, `:1171-1176` from when the file was far shorter). The UX-relevant decisions and open items:

| # | Priority | Finding (title) | UX consequence for the redesign |
|---|---|---|---|
| 1 | P0 | "One malformed hotelQuotes doc silently blanks ALL quotes in the admin" | The root UX fault: lists read `ref.watch(provider).value ?? const []`, so an error renders as "nothing here". The fix pattern exists (`AsyncSection`, `admin_ui.dart:339`, pinned by `console_states_test.dart`) and is used in 18 admin files, but `.value ?? const […]` still appears on 83 lines under `lib/features/admin/`. "Designed empty/loading/error states" means migrating those call sites, which is UI-layer work. |
| 2 | P0 | "Join mismatch: importer keys quotes by UPPERCASED requestRef…" | Data bug, not UI. Do not touch in the redesign; do not paper over it with UI copy. |
| 3 | P1 | "Per-quote delete action is missing — a bad imported quote can never be removed" | A per-quote delete was asked for, with a confirm. `admin_hotel_desk.dart` has `Icons.delete_outline` actions at `:2694` and `:5802` today; whether one of them is the per-quote delete is for the procurement audit (G05/G06) to confirm. If present, keep it (destructive, needs confirmation). |
| 4 | P1 | "hotelQuotesProvider truncates at 2000 docs in documentId order" | Data bug. Out of scope; flag only. |
| 5 | P2 | "Request delete exists but only on the list row; dialog lacks it…" | Decision asked for: the delete action should also be reachable from the request dialog where the operator inspects the request. Carry into the request detail design. |
| 6 | P2 | "Lead delete exists but is superAdmin-only, buried in the detail dialog, and orphans the notes subcollection" | Asks to "decide the intended audience" and suggests "show a disabled button with a tooltip so the capability is discoverable", plus a list-row delete. This conflicts with decision 5.1 #15 (hide, do not disable). The redesign needs ONE rule for permission-gated actions (hidden vs disabled-with-reason) and should get the owner to choose. |
| 7 | P2 | "Empty-state copy sends gateway-mode operators to a dead-end remedy" | The copy "No quotations yet. Sync vendor sheets or copy the request into them." is still in the code today (`admin_hotel_desk.dart:4046`). The audit proposed branching the text for gateway-managed vendors ("the server pull imports them automatically every 15 minutes… check the request reference on their sheet matches"). Empty states in the redesign must name a next step that actually works for that mode. Note `check_sharing.mjs` when rewording anything about sheets. |

### 5.4 Decisions recorded in tests and guards rather than specs (found while reading for sections 1 to 3)

- Loading is a skeleton that holds the page shape, never a bare spinner (`console_states_test.dart:31-47`; quotation list/bookings `quotation_console_phase1_test.dart` "item 4 — table skeletons, no bare spinner").
- A denied read "names the door, and does not look like an outage": different copy for permission-denied vs connection failure; a retry button only when a retry exists ("no retry callback means no dead button") (`console_states_test.dart:49-88`).
- A dialog never exceeds the viewport minus 48px and never goes below 280px (`dialogWidth`, `admin_ui.dart:566-569`).
- Each status tone has its own colour; "needs review" is the warning colour, not a blue (`console_states_test.dart:138-170`).
- Errors shown to staff never contain raw exception text (`quotation_console_phase1_test.dart` item 18: no "PlatformException"; "Could not build the PDF on this device. Try again.").
- Quotation numbers are issued by the server on save; the UI never invents one ("4-step builder · number issued on save", `quotation_phase2_test.dart`; on-screen notice in the list). Hard constraint.
- No copy may tell anyone to share a sheet with "anyone with the link" (`check_sharing.mjs`).
- No toolbar may lose its right-hand buttons on a narrow window (`check_toolbars.mjs`), and no dialog may put a Flex child in `actions` (`check_dialog_actions.mjs`).
- The owner's written instructions (`docs/OWNER-TODO.md`, `docs/COWORK-OWNER-TASKS.md`) name console sections and buttons; `check_owner_docs.mjs` fails the build when they stop matching. A new navigation model therefore includes rewriting those two documents.
