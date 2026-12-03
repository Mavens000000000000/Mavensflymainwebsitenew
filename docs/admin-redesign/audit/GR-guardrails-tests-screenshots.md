# GR: Guardrails, pinned tests and screenshot capability for the admin console redesign

Phase 0 audit, read-only. Branch `claude/homepage-travel-redesign-lceb3b`, HEAD `fc8d596`, read and run on 2026-12-03.

## Summary for synthesis

SUMMARY_PLACEHOLDER (written last; if you are reading this line the run was cut off before the summary was written. Sections below are complete as far as they go.)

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

This is the popup-guided "new quotation" dialog (added in `504019a feat(console): Phase 2 — autosave drafts, popup flow, validity rail, list actions`). The line has no `// density: generous` acknowledgement. Because `deploy.yml:246-247` runs this guard, the GitHub workflow step "The console stays dense" is red for this branch as it stands. The redesign must either append `// density: generous` to that line or drop the padding to `AppSpace.md`; it should not inherit a red baseline silently. (The Coolify image does not run this guard, so the admin console still builds and ships.)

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
- **What it does not see:** `IconButton`, `PopupMenuButton`, `DropdownButtonFormField`... wait, `DropdownButtonFormField` does not match `\bDropdownButton\b` (word boundary), custom buttons (for example a new `AdminButton` widget), and widgets built by a helper method. It is a text scan: the block is matched by counting parentheses only, so a `Spacer()` in a nested Row counts against the outer Row too, and a nested `Expanded(` anywhere inside excuses the outer Row.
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
- **Brand colours against the guard's grounds:** navy `#102748` is `textPrimary` today (9.22:1 worst case). Blue `#004577` is `ink500` (6.12:1). Ice blue `#0E7BDA` is not a token the guard checks; computed by hand with the guard's own formula it is roughly 4.2:1 on white, which is under 4.5:1, so ice blue is NOT safe as body-size text on white or on `F2F6FC`. Use it for fills, icons, focus rings and large type; for text links use `gold700 #0052A6` (4.70:1 worst case) or darker.
- **How to comply:** change values in `tokens.dart` only with the guard run after; add any new semantic colour pair the redesign introduces (for example AdminColors text on AdminColors surface) to the script's lists in the same commit, otherwise the new palette ships unmeasured.
- **Bad / good:**

```dart
static const lineStrong = Color(0xFF8FB0D1);   // BAD: ~2.2:1 on F2F6FC, guard fails (needs 3:1)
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

Run by `deploy.yml` and able to fail on files near the console: `check_spa_fallback.mjs` (`deploy.yml:136`), `check_indexes.mjs` (`:196`), `check_sharing.mjs` (`:205`, bans copy that tells anyone to publish a sheet: relevant to any re-worded helper text on the Google Sheets and Vendors screens), `check_intake.mjs` (`:214`, intake form field keys vs vendor columns), `check_campaign_fields.mjs` (`:258`), `check_owner_docs.mjs` (`:274`, walks every in-console navigation path the owner's instructions tell them to follow: see section 2.4). These are detailed in section 2 where they pin strings.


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
| `admin_menu_drawer_test.dart` (1 testWidgets) | Pumps the real `AdminDashboard` at 960x700 with 8 provider overrides (`:40-63`). **By icon:** `find.byIcon(Icons.menu)` must find exactly one (`:81`). **By type:** `find.byType(Scaffold).first` must be the Scaffold whose `isDrawerOpen` flips to true after the tap (`:84-95`). Implies: below 980px the nav is a Material `Drawer` on the first `Scaffold`, opened by an `Icons.menu` button. | **YES** if the redesign changes the hamburger icon, uses a bottom sheet / custom overlay / `NavigationDrawer` on a different Scaffold, or changes the 980 breakpoint above 960. Update deliberately. |
| `console_states_test.dart` (9 testWidgets, 10 tests) | `AsyncSection` states. **By Key:** `ValueKey('console-skeleton')` present while loading (`:43`); **by type:** `CircularProgressIndicator` must be ABSENT while loading and with data (`:45`, `:99`). **Exact/partial labels:** "Could not load the leads", "does not have access", "Ask an admin", must NOT say "connection problem" for a denied read (`:58-64`); "not lost data" for other failures; exact button label **"Try again"** (`:77`, `:87`). `dialogWidth(c, ideal)`: 560 on desktop, `390 - 48` on a 390 phone, >= 280 at 300 wide, 380 stays 380 (`:113-135`). `StatusTone` colours: all distinct; `needsReview == AppColors.warning`; `good == AppColors.success`; `bad == AppColors.error`; `idle == AppColors.textTertiary`; `StatusPill.tone('WON', StatusTone.good).color == AppColors.success` (`:141-169`). **Source-read** of `widgets/admin_sidebar.dart`: must contain `if (inGroup.isEmpty) continue;`, `message: widget.item.label`, `me.department.label`, the comment text `Pre-filtered, permission-visible destinations in nav order.`, `active: i == selected,`, `_CollapseToggle`, `onToggleCollapse` (`:199-230`). | **YES**, several ways: rewording the error copy or "Try again"; a loading state that uses a spinner or drops the `console-skeleton` key; changing dialog margins (the 48px rule); re-mapping status colours to AdminColors; and ANY rewrite or move of `admin_sidebar.dart` (the source-read fails on a renamed private class or even a reworded comment). |
| `app_table_widget_test.dart` (16 testWidgets, 6 tests) | The shared `AppTable<T>`. **Widget types:** first `TextField` is the search; first `Checkbox` is select-all; `find.widgetWithText(FilledButton, 'Open')`, `(FilledButton, 'Tag')`, `(OutlinedButton, 'Delete')`, `(TextButton, 'Cancel')`; narrow quick view is a `BottomSheet`. **Tooltips:** 'Next page', 'Clear search'. **Exact labels:** "4 rows", "2 of 4", "4 selected", "2 selected", "4 selected (2 not shown by this filter)", "1–10 of 25", "11–20 of 25", "21–25 of 25", "1 / 3", "Clear the search", "No bookings yet"; partial: "Nothing matches", "4 rows are loaded", "Delete 4 rows?". Behaviour: 250ms search debounce (unfiltered at 50ms, filtered at 300ms); state remembered per `stateKey`; lays out at laptop height. | **YES**, heavily. Any change to the table's counter wording, pager format, bulk-bar wording, button widget types (FilledButton vs a custom button) or replacing the mobile peek `BottomSheet` with a full-screen page breaks it. This is the single most restyle-sensitive test. |
| `booking_quick_add_widget_test.dart` (9 testWidgets) | The Add booking form. **Exact labels:** "Add booking", "Customer name *", "WhatsApp number", "What was booked *", "Selling price (PKR) *", "Airline *", "Hotel *", "City *", "Save & Open", "Save & New", "Save & Duplicate"; partial "needs a customer name", "ADDED IN THIS SITTING" (present wide, absent narrow). Must NOT find text containing "Cost", "Margin", "Profit". `find.byType(TextButton).first` is tapped (`:` in the validation test). | **YES** on any field label change (including the " *" required marker style), the three save-button labels, or the "ADDED IN THIS SITTING" heading. The no-Cost/Margin/Profit assertion is a privacy rule: keep it. |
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
| `phase1_goldens_test.dart` (5 + 1 PDF) | Builder step 7, list skeleton, list rows, vouchers tab, PDF actions panel at a true 1440x900. Same labels and keys as `phase1_wizard_test`. Implements all 13 members of `QuotationAdapter` in `_GoldenFake` (`:35-94`). | Same. Also breaks to compile if the `QuotationAdapter` interface changes (hard constraint says it should not). |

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
