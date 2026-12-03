# D2. Design system v2 for the staff console (draft)

Phase 0d plan document, written 3 December 2026. **Nothing in the console has been changed.** This draft says what the console's single design system should be: its colours, type, spacing, motion, and the 22 shared parts every screen is built from. It is the "design system first" step the request asks for, before any screen is touched. The screen-by-screen batches live in the screen plan; navigation and page anatomy live in [D1](D1-navigation-and-flows.md), which this draft follows.

Evidence: [AUDIT.md](../AUDIT.md), [DS1](../audit/DS1-design-system-tokens-components.md), [DS2](../audit/DS2-design-system-usage-drift.md), [RS](../audit/RS-best-in-class-patterns.md), [GR](../audit/GR-guardrails-tests-screenshots.md), [BL](../audit/BL-baseline.md), [KP](../audit/KP-keep-list.md), [BF](../audit/BF-business-flags.md), [INDEX.json](../audit/INDEX.json). Screen ids (G04-S2) and problem ids (G04-P7) are from INDEX.json. Every contrast figure below was computed with the same WCAG formula as `tool/build/check_contrast.mjs` (lines 25-32). Font facts in section 2.2 were measured from the ten bundled TTF files, not assumed.

**Contents.** 0 The plan on one page · 1 Direction · 2 Tokens · 3 Components · 4 One kit instead of two · 5 Guards and size budget · 6 Where it lives in the code · 7 Decisions this draft needs · 8 What each design skill changed

---

## 0. The plan on one page

**In plain words.**

- **One kit, not two.** The console already paints from one set of colours and type sizes; the newer "Mavens Live" token file is used by nothing (DS1 §0.1). v2 keeps what works (the brand colours, the two fonts, the spacing steps, the shared table), gives every colour and size a *job name* ("text you read", "a button you press", "a problem"), and replaces the 1,241 hand-typed values and the many home-made copies of cards, pills, tiles and dialogs with 22 shared parts (DS2 §11).
- **Calm and exact, like an airline operations desk.** Navy for the things you act on, white working surfaces, ice blue only where the eye must land (the focused field, the selected row), colour for meaning only. Dense where data lives, roomy where decisions are made.
- **Words before colour.** Every status is a word in sentence case at 12 px, on one of six fixed meanings. Nothing on screen is smaller than 11 px; today 62 sizes are (DS2 item 9).
- **Every action answers.** A pressed button shows it is working, then a short message says what happened, with "Undo" only where undo is real. Errors say what failed, whether anything changed, and what to do; technical text goes behind "Details".
- **Numbers are never silently changed.** One money box for the whole console that understands "85,000" and never saves an unreadable amount as 0. What it does with commas and paisa is your decision (BF-18); until then it refuses, with a message, anything today's code would misread.
- **Phones are a working desk.** Below 600 px, lists become cards, forms open full screen, the main button sits within thumb reach, and nothing scrolls sideways except inside a table.
- **Kept, restyled, never removed:** autosave with restore, the guided new-quotation popup, the validity indicator, the list KPI strip, the per-row Open / Edit, Download, Print, WhatsApp and Duplicate, the voucher picker, the dark-mode switch, and every label the tests pin (KP-001, 002, 003, 017, 018, 057, 161; GR §3.4).
- **Size.** The file every visitor downloads first is 1,007,011 of 1,050,000 bytes (BL). All v2 code goes into the console's own part, which loads only at `/admin`, so the first file does not grow. A budget for the console's part is proposed (section 5.8).

**Decisions you need to make** (full list in section 7): BF-18, BF-19 and BF-20 (how money and percentage boxes read what is typed); BF-88, BF-84, BF-89, BF-111, BF-94 and BF-144 (status colours, tile counts, brackets on balances); and four new ones raised here: D2-Q1 finish dark mode (recommended) or drop the switch, D2-Q2 where the new colours are declared so the contrast check measures them, D2-Q3 a size budget for the console's own part, D2-Q4 two small extensions to the build checks so they can see the new parts.

---

## 1. Direction

**In plain words.** Before choosing a colour, this section says who the console is for and what it should feel like, so that every later choice can be checked against it.

**Who, and what they must do.** A sales agent at a desk in Lahore with a customer on WhatsApp, or on a phone at the airport, who must find a quotation, booking or PNR in seconds, act on it, and know it worked. An operations officer chasing suppliers. An accountant posting and matching money at the end of the day. All of them use the console for hours; none of them is technical.

**What it should feel like.** An airline operations desk: calm chrome, exact figures, nothing shouting. Dense where people scan (tables, ledgers), roomy where people decide (confirmations, approvals, empty states). The density guard already states this intent: "Dense where data lives, generous where decisions are made — and say which is which on the line" (`check_density.mjs:108-110`, GR §1.8).

**The world it comes from.** Navy night over the Haram; the ice blue of a boarding pass; the white paper of a voucher; the ink stamp of "Confirmed" or "Cancelled"; the strip of a ticket stub with its reference number. These give the palette (navy, ice blue, paper white, three stamp colours) and the one signature element below.

**Signature: the reference chip.** Every quotation, booking, voucher, invoice and request number appears in the same small "ticket stub": Montserrat 600 at 13 px with tabular figures, navy on a pale blue ground, a 3 px ice-blue edge on the left, and a one-click Copy with a "Copied" confirmation. Staff copy these numbers all day (the voucher picker, WhatsApp, the supplier sheets, KP-057). The chip only displays the number exactly as issued; numbering formats are untouched (hard constraint). Specified in section 3.22.

**Defaults rejected, and what replaces them.**

| The usual admin-template choice | What v2 does instead | Why |
|---|---|---|
| A bright accent colour on every button, grey everywhere else | Navy fills the one main button; ice blue marks only focus and selection; colour otherwise means a status | Ice blue fails as text (4.32:1, DS1 §2.2); one accent used with intent reads premium; colour for meaning only (RS §8) |
| Uppercase, letter-spaced labels everywhere | Sentence case; hierarchy carried by weight and colour | 138 labels are typed in capitals and 42 more upper-cased in code (DS2 item 15); capitals at 8.5 px are the hardest type in the console to read (G05-P11, G01-P34) |
| A row of identical floating KPI boxes, icon left, big number right | One joined strip of segments on a single surface, each segment a saved view that filters the list | "The number on a tile is the number of rows it opens" (RS principle 3); three KPI card designs today (DS1 §5.4) |
| Shadows on every card | Hairline borders for things on the page; shadows only for things above it (menus, sheets, dialogs, toasts) | One depth strategy, not two; today a KPI card floats higher than the table under it (DS1 §4.3) |

---

## 2. Tokens

### 2.1 Colour roles

**In plain words.** Each colour gets a job. Staff will see four kinds of text (main, supporting, quiet, unavailable), white working surfaces on a pale blue page, navy for the one main button, ice blue as the ring around whatever you are typing in or have selected, and six status colours, each always meaning the same thing. Every colour that carries text was measured against every ground it sits on; all pass the build's contrast rule (4.5:1 for text, 3:1 for borders and icons).

**Rules that matter most.**

1. **Ice blue #0E7BDA is never text below 24 px and never the background of white text** (4.32:1 on white, 3.98:1 on the page, white on it 4.32:1; GR §1.4). Its jobs: the focus ring, the selected-row edge, the selected KPI segment, progress bars, chart series, and icons (icons need 3:1). The tab underline stays `link` #0063BE, which `console_theme_test` pins (tab indicator = `gold600`).
2. **Navy #102748 is the colour of action and of the main text.** The one main button per page is a navy fill with white text (14.94:1).
3. **Blue #004577 is the "figure that matters" and the "in progress" status**, and the light end of the navy rail (unchanged).
4. **Links and small interactive text are #0063BE** (today's `gold600`, 5.95:1 on white), the only brand-family blue that passes as small text and is visibly different from navy (DS1 §9.1).
5. **Colour never stands alone.** A status always has a word; an error always has an icon and a sentence (RS principle 4; ui-refactor colour rule).
6. **No new hex in screens.** Screens use role names only; the role layer is the only place a hex value appears (section 6).

**The roles, light and dark.** "Today's token" is the existing value the role aliases, so most roles change no pixel and are already declared in `tokens.dart`; the pairs they form that the check does not yet measure are added to it (5.4). "New" marks the ten values that do not exist today.

| Role | What it is for | Light | Today's token | Dark | Today's dark token |
|---|---|---|---|---|---|
| `page` | the ground behind everything | #F2F6FC | `paper` | #0A1420 | `ConsoleDark.paper` |
| `surface` | cards, tables, sheets, dialogs | #FFFFFF | `surface` | #121F30 | `ConsoleDark.surface` |
| `surfaceSunken` | table header band, skeleton bars, inset groups | #F2F6FC | `paper` | #1A2A3D | `ConsoleDark.mist` |
| `rowHover` | a table row or card under the pointer | #F6F9FD **new** | — | #1A2A3D | `ConsoleDark.mist` |
| `selected` | a selected row, segment or option | #E8F2FC | `gold100` | #16314D | `ConsoleDark.gold100` |
| `textPrimary` | main text, headings, values | #102748 | `textPrimary` / `ink800` | #E8EFF7 | `ConsoleDark.textPrimary` |
| `textSecondary` | supporting text, field labels | #2E425C | `textSecondary` | #B4C6DA | `ConsoleDark.textSecondary` |
| `textMuted` | captions, table headers, meta | #3F5875 | `textTertiary` | #8FA6BF | `ConsoleDark.textTertiary` |
| `textDisabled` | unavailable controls only (WCAG exempts them) | #6D94BA | `ink300` (guard-exempt) | #4E8FC9 | `ConsoleDark.ink300` |
| `onFill` | text and icons on a navy, danger or strong-status fill | #FFFFFF | `white` | #0A1420 | `onAccent` (dark) |
| `link` | links, small interactive text, checked boxes, tab text | #0063BE | `gold600` | #6FB4F2 | `ConsoleDark.accent` |
| `linkPressed` | link hover and press | #0052A6 | `gold700` | #93CBF8 | `ConsoleDark.accentStrong` |
| `actionPrimary` | the main button's fill | #102748 | `ink800` | #6FB4F2 | `ConsoleDark.accent` |
| `actionPrimaryHover` | its hover | #063C69 | `ink600` | #93CBF8 | `ConsoleDark.accentStrong` |
| `actionPrimaryPressed` | its press | #0A1B33 | `ink900` | #93CBF8 | `ConsoleDark.accentStrong` |
| `actionDisabled` | the fill of a disabled filled button | #D6E1EE | `ink100` | #1E3550 | `ConsoleDark.ink100` |
| `actionDanger` | the confirm button of a destructive dialog | #B3442E | `error` | #FF9483 | `ConsoleDark.error` |
| `actionDangerHover` | its hover | #9C3B28 **new** | — | #FF9483 under an 8% `onFill` overlay | `ConsoleDark.error` |
| `actionDangerPressed` | its press | #85321F **new** | — | #FF9483 under a 12% `onFill` overlay | `ConsoleDark.error` |
| `borderSubtle` | card edges, row dividers (decorative) | #C9D7E9 | `line` | #24374D | `ConsoleDark.line` |
| `borderControl` | the edge of every field, outlined button, checkbox | #6991B8 | `lineStrong` | #6D8FBB | `ConsoleDark.lineStrong` |
| `focusRing` | the 2 px ring around whatever has keyboard focus | #0E7BDA (ice blue) | `gold500` | #5FA6E8 | `ConsoleDark.gold500` |
| `selectionEdge` | 3 px edge on a selected row or the reference chip | #0E7BDA (ice blue) | `gold500` | #5FA6E8 | `ConsoleDark.gold500` |
| `scrim` | behind a dialog or sheet | #102748 at 40% | `ink800` | #000000 at 60% | — |
| `inverseSurface` | toast ground | #102748 | `ink800` | #E8EFF7 | `ConsoleDark.textPrimary` |
| `rail` | the navigation rail, navy in both modes (KP-161, KP-166) | `inkGradient` | unchanged | `inkGradient` | unchanged |

**Status tones.** Six meanings, kept from today's `StatusTone` (`admin_ui.dart:108-135`), which already names them well; v2 gives each a fixed text colour and a fixed *opaque* ground, so a pill reads the same on a white card, the page or a selected row (today the "good" pill drops to 3.94:1 on a selected row, DS1 §2.2). The light grounds are exactly the opaque equivalents of the tints `check_contrast` already computes (success 9%, error 9%, warning 10% over white), so three of the six pairs are measured by the guard today.

| Tone (plain name) | Meaning (today's `StatusTone` doc) | Light text on ground | Ratio | Dark text on ground | Ratio | Strong variant (white on fill) |
|---|---|---|---|---|---|---|
| `waiting` "Waiting" | raised, nobody has touched it | #0052A6 on #E8F2FC (`gold100`) | 6.72 | #93CBF8 on #24374C **new** | 7.03 | white on #0052A6: 7.62 |
| `working` "In progress" | somebody is working on it | #004577 on #E2EAF6 (`mist`) | 8.19 | #B1D0EE on #28384B **new** | 7.47 | white on #102748: 14.94 |
| `needsReview` "Needs you" | stopped, waiting on a person | #8A5A00 on #F3EEE6 (guard's warning tint) | 5.13 | #E9B44C on #303434 **new** | 6.66 | white on #8A5A00: 5.93 |
| `good` "Done" | finished as intended | #1A7A4C on #EAF3EF (guard's success tint) | 4.72 | #5FD39B on #1D383F **new** | 6.67 | white on #1A7A4C: 5.34 |
| `bad` "Problem" | finished the way it should not | #B3442E on #F8EEEC (guard's error tint) | 4.87 | #FF9483 on #332F3C **new** | 6.09 | white on #B3442E: 5.55 |
| `idle` "Closed" | cancelled, switched off, just over | #3F5875 on #EEF0F3 **new** | 6.42 | #8FA6BF on #243244 **new** | 5.19 | not used |

The dark grounds are the tone's dark text at 14% over the dark surface #121F30. The strong variant is for the one case RS §8 adds: urgent ("departs today, not ready"), never for routine states. Which tone each screen's status word gets is listed in section 3.10; the procurement and booking mappings wait for BF-88 and BF-84.

**Every pair, computed.** Light console (needs 4.5 for text, 3.0 for borders, icons and the focus ring):

| Foreground | on surface #FFFFFF | on page #F2F6FC | on selected #E8F2FC | Other ground |
|---|---|---|---|---|
| textPrimary #102748 | 14.94 | 13.77 | 13.19 | rowHover #F6F9FD 14.15 |
| textSecondary #2E425C | 10.24 | 9.45 | 9.04 | |
| textMuted #3F5875 | 7.33 | 6.76 | 6.47 | surfaceSunken = page 6.76 |
| textDisabled #6D94BA | 3.18 | 2.94 | | exempt (WCAG 1.4.3 inactive); already exempt in the guard (`DECORATIVE_ONLY`) |
| link #0063BE | 5.95 | 5.49 | 5.25 | |
| linkPressed #0052A6 | 7.62 | 7.02 | 6.72 | |
| actionDanger text #B3442E | 5.55 | 5.12 | | used for "Delete" as a quiet text button |
| success #1A7A4C / warning #8A5A00 | 5.34 / 5.93 | 4.92 / 5.47 | | as text outside a pill |
| borderControl #6991B8 (3:1) | 3.31 | 3.05 | | |
| focusRing / selectionEdge #0E7BDA (3:1) | 4.32 | 3.98 | 3.81 | on the navy rail 3.46; the rail uses a white ring instead (14.94) |
| borderSubtle #C9D7E9 | 1.46 | | | decorative only, like today |

| White (`onFill`) on | Ratio |
|---|---|
| actionPrimary #102748 · hover #063C69 · pressed #0A1B33 | 14.94 · 11.30 · 17.25 |
| actionDanger #B3442E · hover #9C3B28 · pressed #85321F | 5.55 · 6.84 · 8.49 |
| ice blue #0E7BDA | **4.32: fails; never used** |

| Toast (inverse) on #102748 | Ratio | | Dark-mode toast on #E8EFF7 | Ratio |
|---|---|---|---|---|
| text white | 14.94 | | text #102748 | 12.89 |
| action "Undo" #7FBFF6 (`gold300`) | 7.60 | | action #0052A6 | 6.57 |
| success icon #5FD39B · error #FF9483 · warning #E9B44C · info #6FB4F2 | 8.02 · 6.98 · 7.89 · 6.75 | | success #1A7A4C · error #B3442E · warning #8A5A00 · info #0063BE | 4.61 · 4.79 · 5.11 · 5.14 |

Inline banners put `textPrimary` on the tone's ground: 12.33 to 13.21 in light, 10.31 to 11.24 in dark.

Dark console (computed against the four dark grounds; the existing ones are already in the guard's dark block):

| Foreground | paper #0A1420 | surface #121F30 | mist #1A2A3D | selected #16314D |
|---|---|---|---|---|
| textPrimary #E8EFF7 | 15.98 | 14.33 | 12.56 | 11.46 |
| textSecondary #B4C6DA | 10.61 | 9.51 | 8.34 | 7.61 |
| textMuted #8FA6BF | 7.39 | 6.62 | 5.81 | 5.30 |
| link #6FB4F2 | 8.37 | 7.50 | 6.58 | 6.00 |
| danger #FF9483 · success #5FD39B · warning #E9B44C (text) | 8.66 · 9.95 · 9.79 | 7.76 · 8.92 · 8.78 | 6.80 · 7.82 · 7.69 | 6.21 · 7.13 · 7.02 |
| borderControl #6D8FBB (3:1) | 5.55 | 4.98 | | |
| focusRing #5FA6E8 (3:1) | 7.15 | 6.41 | | selected 5.13 |
| `onFill` #0A1420 on primary #6FB4F2 · on hover #93CBF8 · on danger #FF9483 | 8.37 · 10.71 · 8.66 | | | |

**Material colour scheme, pinned in full.** Switches, checkboxes, chips, segmented buttons, date pickers and popup menus currently take colours generated from a seed that no token names, and in dark they take Material's purple-grey defaults (DS1 §1.3, item 22). v2 sets every `ColorScheme` role in both brightnesses from the table above (primary = `actionPrimary`, secondary = `link`, outline = `borderControl`, outlineVariant = `borderSubtle`, surface containers = `surface` / `surfaceSunken`, error = `actionDanger`, and so on), so no Material widget can show an unnamed colour.

**How the guard will measure the new values.** The ten new values (`rowHover`, two danger states, `idle` light ground, six dark tone grounds; the `scrim` is an alpha of navy) must be measured by `check_contrast`, which today reads only `lib/core/design/tokens.dart` (GR §1.4). Two ways; both need your approval (D2-Q2, section 7): (a) declare them in `tokens.dart` inside a new `abstract final class ConsoleRoles {` block in the exact syntax the guard parses, touching no existing line of that owner-locked file; or (b) keep them in the console's own token file and add that file as a second input to the guard. Either way, every pair in the tables above is added to the guard's lists in the same commit (GR §1.4: "otherwise the new palette ships unmeasured").

**Resolves:** G02-P4 and G02-P5 (white KPI cards and a 2.77:1 label in dark and light, G02-S11), G01-P40 (dark mode loses the console's styling, G01-S17), G05-P11, G06-P29, G10-P60, G01-P34 (status and label colours at tiny sizes), and the "two blues one step apart mean waiting and working" confusion (DS1 §1.6 item 4).

### 2.2 Type

**In plain words.** Two fonts, as today: Montserrat for things you act on or look up (titles, buttons, column headings, big figures, record numbers), Nunito for things you read (body text, table cells, field labels, messages). Nine sizes from 11 to 24 px replace the 28 sizes typed by hand today. Body text is 14 px; nothing is smaller than 11 px; statuses and table headings rise from 8.5 and 9 px to 12 px. Money lines up in columns.

**Two measured facts that decide the money face.** Read from the bundled files in `assets/google_fonts/`:
- **Nunito's digits are already fixed-width.** All ten digits are 600 units wide in all five weights, so every Nunito number lines up in a column with no setting. Nunito has no `tnum` feature to switch on (its feature list is `aalt calt case ccmp dnom frac liga locl numr onum ordn salt sinf ss01 ss02 subs sups`); `onum` (old-style figures) must never be switched on.
- **Montserrat's digits are proportional** ("1" is 361 units, "0" is 662 at Regular), but every weight carries `tnum`. Any Montserrat figure that can change or sits in a column must set `FontFeature.tabularFigures()`.
- So: **money in tables, forms and detail lists is Nunito** (tabular for free); **KPI figures, record totals and the reference chip are Montserrat with tabular figures**. This settles DS1 §9.1 decision 3 with no new font weight.

**The scale.** A ratio of about 1.2 from a 14 px body (interface-design: "~1.2 for dense, calm UI"), rounded to whole pixels; line heights stated in pixels so every style has one (today `eyebrow`, `button` and `price` have none, DS1 §3.6).

| Role | Used for | Face | Size / line | Weight | Tracking | Figures | Replaces today |
|---|---|---|---|---|---|---|---|
| `pageTitle` | the page header title (D1 §2.5) | Montserrat | 24 / 30 | 700 | −0.3 | | `h2Page` (24, pinned by `console_theme_test`); the 19, 22 and 24 px titles typed by hand (DS1 §5.9) |
| `sectionTitle` | a section inside a page; dialog and sheet titles | Montserrat | 18 / 24 | 700 | −0.1 | | `h3` 18 (pinned); dialog title 18 (pinned) |
| `cardTitle` | card and panel titles; the record name in a peek | Montserrat | 16 / 22 | 600 | 0 | | `h3().copyWith(fontSize: 15)` ×36; DashboardPanel's 11 px capitals |
| `kpiFigure` | the figure in a KPI segment | Montserrat | 22 / 28 | 700 | −0.2 | tabular | StatCard 24, DashboardKpiCard 32, finance `_Kpi` 21, `price` 26/800 |
| `moneyTotal` | a record's grand total (for example the quotation's net total band) | Montserrat | 20 / 26 | 700 | 0 | tabular | `price` copies |
| `body` | everything you read; typed text on desktop | Nunito | 14 / 20 | 500 | 0 | fixed by the font | `bodySmall` 14.5/1.65 (503 calls); field text 16.5/1.75 (DS1 §3.2) |
| `bodyRead` | messages of two lines or more: dialog bodies, empty-state text, banners | Nunito | 14 / 21 | 500 | 0 | | `confirmDialog`'s 16.5 px body |
| `bodyStrong` | a value in a detail list; a name in a row | Nunito | 14 / 20 | 700 | 0 | | DetailRow value 14.5 |
| `cell` | table cells, card lines | Nunito | 13 / 18 | 500 | 0 | | `bodyDense` 11.5 and the 63 hand-typed 11.5s |
| `cellStrong` | the first column; money in a table | Nunito | 13 / 18 | 700 | 0 | | |
| `columnHeader` | table column headings, sentence case | Montserrat | 12 / 16 | 600 | +0.1 | | AppTable's 9 px capitals |
| `label` | field labels, filter chip text, segment labels | Nunito | 13 / 18 | 600 | 0 | | field labels at 14.5 inside the box |
| `caption` | helper text, timestamps, meta lines, KPI labels | Nunito | 12 / 16 | 500 | 0 | | `labelSmall` 9, StatCard label 9, KPI captions 10-10.5 |
| `errorText` | the message under a field that is wrong | Nunito | 12 / 16 | 600 | 0 | | (5 `errorText:` in the console, DS1 §5.2) |
| `badge` | status pills, counts on tabs | Nunito | 12 / 16 | 600 | 0 | | StatusPill 8.5 px capitals |
| `badgeTight` | the bell count only, where space forces it | Nunito | 11 / 14 | 700 | 0 | | bell count 8.5 |
| `button` | labels of normal buttons | Montserrat | 14 / 20 | 600 | +0.1 | | `button` 14.5/700; 12 px Nunito labels in the desk (DS1 §5.1) |
| `buttonSmall` | labels of small buttons in toolbars and rows | Montserrat | 13 / 18 | 600 | +0.1 | | row buttons at 12.5 (DS2 §12) |
| `reference` | record numbers in the reference chip | Montserrat | 13 / 18 | 600 | +0.2 | tabular | numbers in mixed faces and sizes |
| `inputCompact` | typed text below 600 px wide | Nunito | 16 / 22 | 500 | 0 | | mobile browsers zoom into fields under 16 px; to be confirmed on a real phone in the first form batch |

**Rules.**
1. **Floor 11 px**, used once (`badgeTight`); 12 px is the smallest everyday size.
2. **Sentence case everywhere.** No `toUpperCase()`, no letter-spaced capitals as labels. A label that must stand out gets weight, not capitals (interface-design: "weight and color do more hierarchy work than size"). Exact labels pinned by tests in capitals ("DRAFTS", "SENT TO CUSTOMER", "FOLLOW-UP NEEDED", "VOUCHERS") change case only with the same-commit test update GR §3.4 requires; the words stay.
3. **Hierarchy uses at most two levers between neighbours** (web-typography: size, weight, colour; never all three): a KPI label is `caption` in `textMuted`, its figure `kpiFigure` in `textPrimary`; a row's name is `cellStrong`, its meta `cell` in `textMuted`.
4. **Weights in the console:** Nunito 500, 600, 700; Montserrat 600, 700. The 400 and 800 files stay bundled for the public site and are not used here. **No italics** (none bundled; the dashboard greeting's synthesized italic goes, DS1 §3.7).
5. **Reading width.** Multi-line text (dialog bodies, empty states, banners) stops at 520 px, about 65 characters at 14 px (web-typography measure rule). Titles get two lines, then an ellipsis with the full text in a tooltip.
6. **Typed text and its label differ by weight, not size:** label `label` 13/600 above the field, typed text `body` 14/500 (web-typography: "Label: 600 weight, input: 400 weight").
7. **The typed-in style is set once in the theme** (`bodyLarge`, `bodyMedium`, `titleMedium`, `labelLarge`), so an unstyled `Text` or a bare `TextField` can never fall back to the public site's 16.5 px at 1.75 (DS1 §3.2).

**Resolves:** G01-P34 (8 and 8.5 px in the shell, G01-S17), G05-P11 (8.5 px status pills, G05-S3), G06-P29 (G06-S8), G10-P60 (G10-S25), G07-P81 (9.5 px channel names, G07-S18), G14-P14 (9 px permission headings, G14-S6), G02-P21 (G02-S2), G02-P6 (32 px KPI figure truncating, G02-S11), and DS2 gap 5 (375 hand-typed sizes).

### 2.3 Spacing and density

**In plain words.** One ruler: 2, 4, 6, 8, 10, 12, 16, 24, 32, 48 pixels, the steps the console already has (`AppSpace`). Tables and lists are tight; dialogs, confirmations and empty states breathe. Every page has the same 24 px margin (16 px on a phone).

The scale is today's `AppSpace` unchanged (DS1 §4.1: "the 4pt scale is fine"). It is **not renamed**, because `check_density` reads the names `AppSpace.lg|xl|xxl` (GR §1.8) and because the unused `AdminSpacing` gives `md`, `lg` and `xl` different numbers (DS1 item 21). 2, 6 and 10 are for small inner gaps only (icon to text, pill padding).

| Layout value | Size | Where |
|---|---|---|
| page gutter | 24 (16 below 600) | page edges, as D1's page anatomy |
| between page layers | 24 (16 below 600) | header, tabs, KPI strip, filter bar, list |
| card padding | 16 (12 below 600) | every card and panel |
| form row gap | 16 | between fields |
| stack gap | 12 | between items inside a card |
| inline gap | 8 | between buttons, chips, icon and text in a button |
| control padding | 12 sides (fields, small buttons), 16 sides (normal buttons) | |
| table cell padding | 12 sides | |
| dialog and sheet padding | 24 (16 below 600) | marked `// density: generous` where written |

**Control heights.**

| Size | Height | Used for |
|---|---|---|
| `sm` | 32 | buttons and icon buttons inside table rows and dense toolbars |
| `md` | 36 | every button, field, select, date field and filter chip on desktop, so a filter bar lines up |
| `lg` | 44 | every control below 600 px; the sticky footer buttons of sheets at every width |
| table row | 40 (desktop) | today 38 with 32 px icon buttons (DS1 §4.7); RS §9 "desktop rows 40 px" |
| table header | 36 | sticky |
| phone card | 72 minimum | list-as-cards, three lines (section 3.8) |

**Touch and click targets.** Below 600 px every interactive thing has a 44 × 44 target (WCAG 2.5.5; make-interfaces-feel-better rule 16). On desktop the visible control may be 32 px but its target is at least 40 px tall; two targets never overlap. Today the only controls meeting 44 px at 390 wide are rail rows and ConsoleSelectCard (DS1 §4.7).

**The density guard.** The generous paddings (24 and up) are written once, inside the shared parts that need them (dialog, sheet, empty state, confirm dialog), as `EdgeInsets.all(AppSpace.lg)` with `// density: generous` on the line, so `check_density` still sees each one and screens never need to write one (section 5.6).

### 2.4 Corners

**In plain words.** Three roundnesses: small for things you press or type in, medium for things that float (menus, toasts), large for containers (cards, tables, dialogs). Today 8, 12 and 16 are all used for controls side by side (DS1 §4.2).

| Corner | Size | Used for |
|---|---|---|
| control | 8 (`AppRadius.xs`) | buttons, fields, selects, checkboxes' frame, filter chips, the reference chip |
| float | 12 (`AppRadius.sm`) | menus, popovers, tooltips, toasts, the selected KPI segment's inner highlight |
| container | 16 (`AppRadius.md`) | cards, tables, dialogs, side sheets, the top corners of bottom sheets (today's card and dialog radius, pinned by `console_theme_test`) |
| pill | 999 (`AppRadius.pill`) | status pills, count badges, avatars |

**Concentric rule** (make-interfaces-feel-better rule 1): an inner corner is the outer corner minus the gap. A selected KPI segment inset 4 px inside a 16 px strip is 12; a field 8 px inside a card's 16 px edge is 8. Full-screen sheets on a phone have square corners.

### 2.5 Depth: borders on the page, shadows above it

**In plain words.** Anything that sits on the page (cards, tables, the KPI strip) has a fine border and no shadow. Anything that floats above the page (a menu, a dialog, a sheet, a message) has a soft shadow. That one rule replaces today's mix, where a KPI card floats higher than the table under it (DS1 §4.3).

| Level | What | Light | Dark |
|---|---|---|---|
| 0 page plane | cards, tables, KPI strip, filter bar | 1 px `borderSubtle`, no shadow | 1 px `borderSubtle` |
| 1 attached | a table header once the rows scroll under it; a sticky sheet footer | `AppShadows.e1` (#004577 6%, blur 10, y 2) | 1 px `borderControl` rule |
| 2 floating | menus, popovers, tooltips, toasts, the peek panel | `AppShadows.e2` | surface one step lighter (`mist` #1A2A3D) plus 1 px `borderSubtle` |
| 3 over | dialogs, side sheets, full-screen sheets | `AppShadows.e3` plus the scrim | `mist` surface, 1 px `borderSubtle`, scrim |

`AppShadows.rest` (the marketing card shadow the tokens file itself calls "far too heavy for a data table", tokens.dart:357) leaves the console: StatCard, AdminPanel, finance `_Kpi` and `_PanelCard` (DS1 §9.5). In dark, shadows do not read, so floating layers step up one surface shade instead (interface-design: "Dark mode: shadows are weak, lean on borders").

**Borders.** Three widths only: 1 px for every border; 2 px for the focus ring, a focused field and the selected tab underline; 3 px for the selection edge. Today 0.6, 0.8, 1, 1.2, 1.4, 1.5, 1.6 and 2 all occur (DS1 §9.2). Row dividers stay `borderSubtle` (decorative); the table frame and every field use `borderControl` at 3:1, which fixes "borders you can see on controls, nearly invisible on containers and table rows" (DS1 item 8) where it matters: a field's edge must be findable (WCAG 1.4.11).

### 2.6 Motion

**In plain words.** Motion only says "your click landed" or "this came from there". It is quick (a tenth to a fifth of a second), never plays on keyboard shortcuts or on numbers, and stops entirely for anyone whose computer or phone asks for less motion.

| Token | Duration | Curve | Used for |
|---|---|---|---|
| `instant` | 0 | none | keyboard-initiated actions, section and page changes (a cut), list re-sorts, row insertions, numbers changing (RS §15: "what never animates") |
| `fast` | 110 ms (= `AppMotion.uiFast`) | `standard` | hover and press tints, checkbox and switch, press scale |
| `base` | 160 ms (= `AppMotion.uiBase`) | `standard` | selection, expand and collapse, tooltip and menu in, toast in |
| `move` | 160 ms | `move` | the tab underline and the selected KPI highlight sliding to their new place |
| `overlayIn` / `overlayOut` | 200 / 150 ms | `sheet` in, `standard` out | dialogs, side sheets, bottom and full-screen sheets, the peek panel; exits are faster than entrances (emil-design-eng) |
| `toastLife` | 4 s, 6 s with an action; failure toasts stay until closed | | RS §5.1 |
| `tooltipWait` | 400 ms for the first, 0 for the next one within 600 ms | | emil-design-eng: skip the delay on neighbouring tooltips; today 250 and 300 ms (DS1 §4.5) |
| `skeletonPulse` | 1,100 ms cycle, opacity 0.45 to 0.80, starts after 200 ms | linear | today's skeleton, unchanged (KP-170) |
| `debounce` | 250 ms | | table search, unchanged (pinned by `app_table_widget_test`) |

**Curves.** `standard` = `Cubic(0.23, 1, 0.32, 1)` (a strong ease-out; Flutter's built-in `easeOut` is too weak, emil-design-eng); `move` = `Cubic(0.77, 0, 0.175, 1)`; `sheet` = `Cubic(0.32, 0.72, 0, 1)`. Never an ease-in for anything the user is watching.

**How things move.** Menus and popovers grow from their trigger, from 97% size and transparent; dialogs stay centred and grow from 98%; sheets slide from their edge by their own size; toasts rise 8 px while fading in. Nothing starts from zero size. Buttons shrink to 97% while pressed (make-interfaces-feel-better and emil-design-eng agree on 0.96 to 0.97; table rows and chips do not do this, they are crossed too often). Only size and transparency animate, never width, height or padding.

**Reduced motion.** One helper, `ConsoleMotion.reduced(context)`, reads `MediaQuery.maybeDisableAnimationsOf(context) ?? false`. It deliberately does **not** call `AppMotion.reduced`, which returns true for everyone while the public site's `ambient` switch is off (`tokens.dart:497-498`, DS1 §4.5), so every console animation gated on it would never run. When reduced: no sliding, growing or press scale; dialogs, sheets and toasts appear with a 110 ms fade only; the tab underline jumps; the skeleton stands still at 60%; colour and transparency changes stay (emil-design-eng: "fewer and gentler, not zero"). How this passes `check_motion` is in section 5.5.

**Resolves:** DS1 item 20 (motion tokens unused; the `AppMotion.reduced` trap) and DS2 §12 (16 literal durations in the console, among them the step chips of the validity rail, KP-003).

### 2.7 Widths and breakpoints

**In plain words.** Four widths instead of the ten numbers in use today (400, 420, 560, 640, 760, 900, 940, 980, 1080, 1180, plus 720 and 1100 in the unused file; DS1 item 19). Every part of the console changes at the same four points.

| Name | Window width | What changes |
|---|---|---|
| `compact` (phone) | below 600 | lists become cards; forms, filters, the peek and record pages open full screen; the main button is a sticky bar at the bottom; controls are 44 px; typed text is 16 px; page gutter 16 |
| `medium` (tablet, small laptop) | 600 to 979 | the navigation is a drawer opened from the menu icon; tables; the peek opens as a bottom sheet; forms open as side sheets |
| `expanded` (laptop) | 980 to 1199 | the navigation rail appears (KP-157: at 960 the drawer must still open, pinned by `admin_menu_drawer_test`); peek as a bottom sheet |
| `wide` (desktop) | 1200 and up | the peek opens beside the list, 380 px wide (today at 1180; D1 §2.5 and RS §12 use 1200) |

Pins that hold these numbers in place: the drawer below 980 (`admin_menu_drawer_test.dart:70`, KP-157), the narrow quick view being a Material `BottomSheet` at 700 wide (`app_table_widget_test`), and `dialogWidth`'s 48 px margin and 280 px floor (`console_states_test.dart:111-135`, KP-169). All three hold under this table. `SectionToolbar`'s 640 and the top bar's 760 become 600. The two classes named `AdminBreakpoints` (`admin_responsive.dart:24` and the unused `admin_tokens.dart:189`) become one, `ConsoleBreakpoints`.

**Resolves** (the width rules, with the components that carry them): G01-P39 (the top bar's own 761/980 steps, G01-S17), G04-P21 (G04-S1), G05-P9 (G05-S1), and RS §12 (eleven breakpoints that disagree).

### 2.8 Icons and characters

**In plain words.** One icon family, three sizes, every icon-only button named. Only characters both fonts can draw.

- **Family:** Material Icons, outlined by default, filled only for the active state of the same control (make-interfaces-feel-better rules 17-18). Both styles are in the one MaterialIcons font the build already tree-shakes, so no font is added.
- **Sizes:** 16 (inside table rows, small buttons, pills, beside 12-13 px text), 20 (normal buttons, fields, icon buttons, navigation), 24 (empty states, dialog headers). Today 13 to 44 px in 13 steps (DS1 §9.2).
- **Colour:** an icon takes the colour of the text beside it, or `textMuted` when alone and decorative (7.33:1); status icons take their tone's text colour.
- **Characters** (`check_glyphs`, GR §1.2): allowed in copy: `›` U+203A (breadcrumbs, "Booking › Quotation" in the voucher picker), `‹`, `–` (ranges: "1–50 of 312"), `—`, `·` (meta separators), `•`, `…`, `×`, `≈`, `≤`, `≥`, `±`, curly quotes. Never: any arrow (U+2192 and friends), ticks and crosses, stars, the warning and info signs, the rupee sign (write "Rs" or "PKR"), emoji. Ticks, crosses, warnings and arrows are Material icons.

### 2.9 Layers

Page 0 · sticky table header and sticky footers 10 · peek panel 20 · navigation drawer 30 · dialogs and sheets with their scrim 40 · menus and popovers 50 · **toasts 60, above dialogs** (today results raised inside a dialog appear under its scrim and nobody sees them: G05-P32, G06-P5, G10-P12) · tooltips 70. The connection banner (G01-S21) is not a layer; it sits in the page flow above the top bar (D1 §2.4, KP-163).

---

## 3. Components

**In plain words.** These are the 22 parts every screen is built from. Each one is specified once, with every state it can be in, so that a button, a box or a message behaves the same on every screen. Where today's console has a part that works (the shared table, the skeleton, the confirmation), v2 upgrades it in place instead of starting again.

### 3.0 The contract every part keeps

**Every interactive part has these states, drawn the same way everywhere** (interface-design: "states are not optional"; microinteractions: feedback within 100 ms):

| State | How it looks | Notes |
|---|---|---|
| default | as specified per part | |
| hover (mouse only) | the part's hover token, `fast` 110 ms | never on touch (Flutter reports hover only for a mouse) |
| focus (keyboard only) | 2 px `focusRing` drawn 2 px outside the part, following its corner (radius + 2) | today the main button's focus border is navy on navy, 1.00:1, so it cannot be seen (DS1 §2.2, item 17) |
| pressed | the pressed token; buttons also shrink to 97% | |
| disabled | `textDisabled` content, no hover; **always with the reason** in a tooltip or a caption ("No PDF yet — save the PDF to Drive first") | no dead buttons; today's "PDF actions disabled with the reason" is the model (KP-018) |
| loading | keeps its size; a 16 px spinner replaces the icon; the label shows the stage and, after 2 s, the elapsed seconds ("Rendering PDF… (12s)", RS §5.4); cannot be pressed twice | the only place a spinner is allowed (RS §7) |
| error | fields: `actionDanger` border at 2 px, an icon and a sentence under the field. Buttons have no error state: the result of an action is a banner or a toast (3.17, 3.18) | |

**Accessibility.** Every icon-only part has a tooltip and the same words as its screen-reader label (today there is one semantic label in the whole console, DS2 item 11). Keyboard: Tab order follows reading order, Enter activates, Esc closes the top-most layer.

**The test-pin rule** (GR §3.4). Every v2 part **renders the Material widget the tests look for inside itself**: a v2 button is a `FilledButton`, `OutlinedButton` or `TextButton` inside; a field is a `TextField` or `TextFormField`; a row menu is a `PopupMenuButton<String>`; the narrow peek is a `BottomSheet`; a row tick is a `Checkbox`. Keys (`console-skeleton`, `console-table-skeleton`, `visa-<id>-type|-pax|-rate`) and the ~60 pinned labels stay. So `find.widgetWithText(FilledButton, 'Create draft & open builder')` keeps working without a test edit, and tests change only where words deliberately change.

### 3.1 Button

**In plain words.** One navy button per page for the main job; outlined buttons for other choices; plain text buttons for the quiet ones; red only inside the box that asks "are you sure?".

| Variant | Look | Renders | When |
|---|---|---|---|
| `primary` | `actionPrimary` fill, white `button` label | `FilledButton` | the one main action of a page, sheet or dialog (D1 §2.5) |
| `secondary` | white fill, 1 px `borderControl`, `textPrimary` label | `OutlinedButton` | other choices of equal weight; "Open / Edit" on a row |
| `quiet` | no container, `textPrimary` label; `link` colour when it navigates | `TextButton` | Cancel, Clear filters, Undo, secondary links |
| `danger` | `actionDanger` fill, white label | `FilledButton` | **only** the confirm button of a destructive dialog (3.16) |
| `dangerQuiet` | no container, `actionDanger` label | `TextButton` | the entry point to a destructive action ("Delete invoice…"), placed apart, never beside Close (RS principle 7) |

Sizes: `sm` 32 px (`buttonSmall`, 12 px sides) for rows and dense toolbars; `md` 36 px (`button`, 16 px sides); `lg` 44 px for phones and sticky footers, full width below 600. Optional leading icon (16 for `sm`, 20 otherwise), 8 px gap.

| State | primary | secondary | quiet | danger |
|---|---|---|---|---|
| hover | `actionPrimaryHover` #063C69 | fill `rowHover`, border `textMuted` | fill `selected` | `actionDangerHover` |
| pressed | `actionPrimaryPressed` + 97% | fill `surfaceSunken` + 97% | fill `selected` + 97% | `actionDangerPressed` + 97% |
| disabled | fill `actionDisabled`, label `textDisabled`, reason in tooltip | border `borderSubtle`, label `textDisabled` | label `textDisabled` | not shown disabled: the dialog explains what is missing |
| loading | spinner + stage label; width held | same | same | same |

**Rules.**
1. **One `primary` per view.** Rows never carry a filled button (G04-P17: a filled "Open / Edit" on each of 50 rows competes with "New quotation"). Sheets and dialogs have one main button in their footer.
2. **Labels are a verb and a thing, 1 to 3 words** ("Save quotation", "Issue voucher", "Add supplier"), never "OK", "Yes" or "Submit" (RS §10). Pinned labels stay word for word (GR §3.4).
3. **Footers:** quiet Cancel on the left of the main button; the main button rightmost; a destructive entry point at the far left, spaced by `actionsAlignment: spaceBetween`, never a `Spacer` (`check_dialog_actions`).
4. **Never two intrinsic-width buttons after a `Spacer` in a `Row`** (`check_toolbars`): button groups are laid out by the page header, sheet footer or `Wrap`.
5. **Wait for the server on money, numbers and statuses** (RS §5.2: "never optimistic money"): the button stays in loading until the real result is back, so nobody double-clicks Save into two quotation numbers.

**Resolves:** G04-P17 (G04-S5), G05-P47 (G05-S16), G06-P11 (G06-S1), G07-P42 (G07-S1), G05-P1, G05-P2 and G05-P55 (no busy state on long calls, G05-S7, G05-S8, G05-S25), DS2 gap 10 (no button hierarchy, 38 local overrides, delete styled three ways), DS1 item 17 (invisible focus). **Replaces:** 139 `FilledButton`, 99 `OutlinedButton` and 155 `TextButton` call sites styled per screen (DS1 §5.1), `GoldButton` in the console, the nine hand-made spinner sizes.

### 3.2 Icon button (always named)

**In plain words.** A small button showing only a picture always tells you its name when you point at it, and a phone screen reader says the same name. Rows show at most four of them; the rest go under "More actions".

- **Anatomy:** a 20 px outlined icon (16 in `sm`) centred in a 32 (`sm`), 36 (`md`) or 44 (`lg`, all of them below 600) square; tooltip and screen-reader label from one required `label`; the tooltip adds the keyboard shortcut where one exists (RS §13, D1).
- **Variants:** `plain` (no container), `outlined` (toolbar, 1 px `borderControl`), `toggle` (filled icon and `selected` ground when on, `aria-pressed`), `dangerQuiet` (red icon; always opens a confirmation or offers Undo).
- **States:** as 3.0; hover fill `selected`; pressed `surfaceSunken`; disabled `textDisabled` with the reason as the tooltip.
- **Rules:** the `label` parameter is required, so an unnamed icon button cannot be written; more than four icon actions on a row become a "More actions" menu (`PopupMenuButton<String>`, pinned); two icons never sit closer than 4 px; icons that send something to a customer or supplier (WhatsApp, email) are never icon-only on a phone card, they carry their word.

**Resolves:** DS2 §5.2 (22 icon buttons with no tooltip), G06-P75 (G06-S23), G08-P39 (G08-S10), G08-P43 (G08-S18), G09-P28 (G09-S13), G10-P35 (G10-S9), G11-P25 (G11-S8), G11-P55 (G11-S13), G13-P39 (G13-S33), G07-P52 (six unnamed 16 px icons, one of which sends a real WhatsApp, G07-S10). **Replaces:** 147 `IconButton` call sites, `InfoHint`'s 23 px target (DS1 §5.10).

### 3.3 Text field

**In plain words.** The label sits above the box and stays visible while you type. Mistakes are explained under the box in plain words, the moment you leave the box, and again all together when you press Save, so a form never "does nothing".

- **Anatomy:** label (`label`, `textSecondary`; a required field ends in " *", the style tests pin: "Customer name *", "Selling price (PKR) *"); the box (`md` 36 px, `lg` 44 px below 600; white `surface`, 1 px `borderControl`, `control` corner, 12 px sides); optional prefix or suffix (icon or unit text in `textMuted`); typed text (`body`, `inputCompact` below 600); helper line (`caption`, `textMuted`); error line replacing the helper (`errorText`, `actionDanger`, with `Icons.error_outline` 16).
- **Technical:** the label is passed as the field's own decoration label with `floatingLabelBehavior: always`, so it stays inside the `TextField` subtree and `find.widgetWithText(TextField, 'Customer name')` (pinned) keeps finding it.
- **Variants:** single line; multi-line (grows to 6 lines, then scrolls); search (leading search icon, clear button "Clear search", pinned); password (show / hide toggle named "Show password"); read-only (no box, value in `bodyStrong`, a Copy icon button where people copy it).

| State | Look |
|---|---|
| default | 1 px `borderControl` (3.31:1) |
| hover | border `textMuted` |
| focus | 2 px `focusRing` border (ice blue, 4.32:1 on white) |
| filled | as default, value in `textPrimary` |
| disabled | `surfaceSunken` fill, `textDisabled` value, reason in the helper |
| read-only | see variant |
| error | 2 px `actionDanger` border, error line with icon; the screen reader announces the message |

**Validation rules.**
1. **When:** a field is checked when you leave it, then re-checked on every keystroke until it is right (it does not nag on first typing); on Save every field is checked, every wrong field shows its message, a banner at the top of the form says how many things need fixing with a link to each, and focus moves to the first. The Save button is never greyed out for an incomplete form: pressing it is how you find out what is missing.
2. **What:** a message says what to do, in the shop's words: "Enter the customer's name", "Type the amount in numbers, for example 85000". Never "Invalid input", never an exception.
3. **Which rules:** only the rules the save code already enforces are shown earlier as inline messages. A rule the code does not have today (for example a required phone number on a desk request) is a business decision and is flagged, not added (BF-136).
4. **Never in a toast behind a dialog** (G10-P12, G05-P28).

**Resolves:** DS1 item 1 and DS2 gap 4 (257 inputs, 10 validators, 6 inline errors), G10-P12 (G10-S8), G05-P28 (G05-S9), G06-P58 (G06-S18: only for rules that exist), G01-P16 (sign-in failures with no message, G01-S6). **Replaces:** 238 `TextField`, 15 `TextFormField`, 299 hand-built `InputDecoration`s; the theme's 16.5 px typed text.

### 3.4 Select, searchable select and choice cards

**In plain words.** A box that opens a list. Long lists can be searched by typing. A select never picks an answer for you: an empty one says "Choose…" until you choose.

- **Anatomy:** as the text field, with a trailing `Icons.expand_more` 20; an open list of options (`float` corner, level 2), each option in `body`, the chosen one with a check icon and `selected` ground.
- **Variants:** `select` (up to 7 options; renders `DropdownButtonFormField`); `searchable` (more than 7, or people and records: customer, supplier, account, quotation; type to filter, arrow keys, Enter; built on Flutter's `Autocomplete`, already in the build for the party search, G10-S28); `free` (searchable, but a typed value is kept if nothing matches: the voucher picker, KP-057, "the typed number stays as the fallback"); `multi` (chosen values shown as removable chips); `choice cards` (2 to 6 options with an icon, for decisions like quotation type or voucher scope; today's `ConsoleSelectCard`, kept and fixed so its selected state is not white on near-white in dark, DS1 §6).
- **States:** as the text field, plus: options loading (two skeleton rows and "Loading suppliers…"), options failed ("Couldn't load the list." with "Try again"), no match ("No supplier called 'xyz'"; in `free`, "Use 'xyz'").
- **Rules:** **no pre-selection**: an empty value shows "Choose…" in `textMuted` and stays empty when saved, if the save accepts an empty value; where it does not, the field is required and says so (G08-P20 is a blocker because empty dropdowns are silently set to their first option and saved; the screen batch checks each save before removing that behaviour). Options show the value only ("Sent", not "Status: Sent" in every line; DS1 §5.2). Below 600 the list opens as a full-screen picker with a search box.

**Resolves:** G08-P20 (blocker, G08-S18), G10-P4 (blocker: the cash or bank box shows one account while the voucher posts to another, G10-S8; the select shows only the account that will be used), G06-P74 (free-text categories, G06-S24), G04-P30 (the voucher form showing only a bare number, G04-S9, with 3.22). **Keeps:** KP-057 (voucher picker), the quotation selectors on `ConsoleSelectCard` (DS1 §10). **Replaces:** 56 `DropdownButtonFormField`, 10 `DropdownButton`, `FilterDropdown`'s option text.

### 3.5 Date field

**In plain words.** Dates look the same everywhere ("21 Aug 2026"). You can type a date or pick it from a calendar. A date that was never set says "Not set", never today's date.

- **Anatomy:** a text field showing `dayOf` format (KP-172: "21 Aug 2026"); a trailing calendar icon button labelled "Pick a date" opening the Material date picker the console already uses (15 call sites), themed by v2; helper with the allowed range when the code has one.
- **Typing accepted:** 21/08/2026, 21-8-2026, 21 Aug 2026, 21 August 2026; read on leaving the box and shown back in `dayOf` format, so the reading is visible before Save.
- **Variants:** date; date and time (`momentOf`: "21 Aug, 14:30", with the Pakistan time label where the code shows one, BF-115); date range for reports and statements (G10-S22, G10-S27, G11-S29), shown as "1 Nov 2026 – 30 Nov 2026".
- **States:** as the text field; error messages "Enter a date like 21/08/2026" and, only where a limit already exists, "The date can't be after today" (limits are not changed: BF-39).
- **Rules:** an empty date stays empty and shows "Not set" (BF-104 asks this for rows that briefly show today's date); one format everywhere replaces the typed-text dates on the booking services and campaign forms.

**Resolves:** G08-P55 (dates typed as free text, G08-S22), G12-P16 (two formats on one form, G12-S23); restyles G03-S23, G08-S23, G10-S26, G11-S30.

### 3.6 Money, percentage and count fields

**In plain words.** One box for every amount, percentage and count in the console. Under the box it always shows the number that will be saved. If that is not what you typed, Save stops and tells you why. So "85,000" can never again be saved as 0, and "185000.50" can never be saved as 18,500,050 (BF-18). What the box should *accept* (commas, paisa) is your decision; until you decide, it only stops the misreads.

**Why.** 27 problems are numbers typed normally and saved as 0 or another number, 10 of them blockers (AUDIT §6 technical note lists all 27: G03-P10, G05-P4, G05-P5, G05-P6, G06-P58, G06-P80, G07-P12, G07-P25, G08-P3, G08-P4, G10-P6, G10-P34, G11-P1, G11-P4, G11-P49, G11-P54, G11-P61, G11-P65, G12-P38, G12-P55, G13-P2, G13-P3, G13-P22, G13-P28, G13-P37, G14-P16, G14-P37). Each screen parses on its own: some read "85,000" as 0 (`int.tryParse`), others strip every non-digit so "185000.50" becomes 18500050 (BF-18).

**Anatomy.** Label (" *" if required) · box with a fixed unit inside it that is never typed ("PKR", "SAR", "%", "nights") · the number right-aligned in Nunito (fixed-width digits, section 2.2) · the **read-back line** under the box in `caption`: "Will be saved as Rs 85,000" (using `rs()`, KP-172) · helper or error line.

**Variants.**

| Variant | For | Typed | Notes |
|---|---|---|---|
| `money` | prices, costs, payments, refunds, opening balances | whole rupees | the read-back uses `rs()`; brackets for negatives stay on accounts screens (BF-144) |
| `rate` | currency rates (SAR, USD, AED) | a number with a decimal point | blank has a meaning here ("Leave blank to remove the SAR rate"), and removing asks first (BF-19) |
| `percent` | margins, tax, discount | a number, a "%" sign allowed | 0% versus "no deal" is BF-20; the helper says what 0 means on that box |
| `count` | travellers, seats, nights, stars, priority | whole numbers | − and + buttons named "Fewer adults" / "More adults" (today unnamed, DS2 §12); "0 = not applicable" written in the helper where the code means that (G13-P28) |

**How a typed value is read** (technical, the part that never changes what is stored for a correct entry):
1. The box is given the **screen's own existing parse** (the function the save code uses today) and compares its result with a strict reading of what was typed (digits, optionally grouped by commas or spaces, optionally a decimal part).
2. If they agree, the read-back line shows the value and Save proceeds exactly as today; the save code receives the same type and value it would have received.
3. If they disagree, or the text holds letters, the box shows an error and Save is stopped with the form banner: "This box would save Rs 0 for '85,000'. Type it as 85000." (until BF-18 is answered) or, after BF-18 (a), it reads "85,000" as 85000 itself and shows "Will be saved as Rs 85,000".
4. Blank is never 0. A blank required box says "Enter the selling price"; a blank optional box saves blank, or, where blank means something, says what in the helper.

**Messages** (examples, final copy in the screen batches): "Type the amount in numbers, for example 85000" · "Paisa can't be saved here: type whole rupees, for example 185000" (BF-18 b) or "Paisa will be rounded: saved as Rs 185,001" (BF-18 a; how a half rupee rounds is part of that answer) · "A booking can't be saved with a selling price of 0" (only where that rule exists today, BF-33) · "Margin is a number, for example 12 or 12%".

**States:** as the text field, plus the read-back line in `textMuted` (agrees) or `actionDanger` with an icon (disagrees). Formatting with commas happens only on leaving the box and only once the shared reading is approved (BF-18 a); before that the typed digits are left as typed, so the screen's own parse still sees what it expects.

**Hard constraints:** no pricing maths, money rule or stored field changes; the box can only stop a save that would have stored a different number from the one typed. Read-back and error copy never print an exception.

**Resolves:** the 27 problems above, among them the blockers G11-P61 (G11-S8), G08-P3 (G08-S17), G08-P4 (G08-S18), G13-P2 (G13-S14), G13-P3 (G13-S8), G10-P6 (G10-S16), G11-P1 (G11-S13), G05-P4 and G05-P5 (G05-S12). **Needs:** BF-18, BF-19, BF-20 (and BF-33, BF-144 kept as they are). **Replaces:** `MoneyText` (unused) and every per-screen `tryParse` at the point of entry.

### 3.7 Table

**In plain words.** One table for every list, built on today's shared table (search, sort, columns, export, 50 per page, quick view, remembered state), which only 6 screens use. It now scrolls down with its column headings fixed at the top, never needs sideways scrolling on a laptop, and keeps each row's own buttons within one click.

**Kept exactly** (pinned by `app_table_widget_test`, `booking_crm_table_test`, `invoice_table_test`; KP-018, KP-025): the search with 250 ms debounce and "Clear search"; the counts "12 rows" / "3 of 12"; sort by header with a second click reversing; the "Columns" chooser; "Export" of exactly what is on screen, one per screen; bulk select with honest counts ("4 selected (2 not shown by this filter)") and the bulk confirm wording ("Delete 4 rows?"); 50 rows per page and the pager format; a row click peeks, never navigates (GR §5); the narrow peek is a `BottomSheet`; remembered search, sort, columns, page and selection per session (`stateKey`); the hidden deep-search column of Booking CRM.

**Changed.**

| | Today | v2 |
|---|---|---|
| Vertical scroll | none: the table sits in a fixed box and rows past the first screen cannot be reached (G04-P1, G04-P2, blockers) | the table owns a vertical scroller; header sticky at the top, with the `e1` shadow once rows pass under it |
| Header | 9 px capitals on `mist` | `columnHeader` 12 px sentence case on `surfaceSunken`, 36 px; sort shown by an arrow icon (never the → character) |
| Rows | 38 px, 11.5 px text, 32 px buttons | 40 px; `cell` 13 px; first column `cellStrong`; money `cellStrong` right-aligned (Nunito digits line up); hover `rowHover`; selected and peeked `selected` with a 3 px `selectionEdge` |
| Row actions | a fixed slot of 76 to 560 px (G04-P3, G04-P28, G05-P23) | measured from its content: at most one `secondary sm` button ("Open / Edit"), up to four named icon buttons, then "More actions" |
| Narrow widths | keeps a minimum width (the quotation table needs 1,640 px) and scrolls sideways | each column has a priority; low-priority columns hide (still in Columns and in Export) from 1199 down; sideways scroll only if still needed, with the first column frozen; below 600 the list becomes cards (3.8) |
| Loading, error, empty | the caller wraps it | built in: table skeleton (3.20) inside the frame with the header visible; error state with "Try again" (3.19); first-use, filtered and all-clear empty states (3.19) |
| Filters | live outside the table, so a filtered list says "No quotations" (G04-P13) | the filter bar (3.12) is passed in, so the table knows when filters hid every row |
| Bulk destructive confirm | navy button (DS1 item 11) | the destructive confirm (3.16), red, naming the count |

**Quotation row actions (KP-018), exactly:** "Open / Edit" (`secondary sm`) · Download PDF · Print PDF · Share on WhatsApp · Duplicate (four named icon buttons) · "More actions" (Preview PDF, Copy link, Email). PDF actions stay disabled with the reason until a PDF is stored. That is about 250 px instead of 560.

**Also moves onto it** (DS1 §5.3): the finance `_ReportTable` (navy header band, 10 px capitals), the two Material `DataTable`s (CRM Insights, booking reports), and the list-of-cards screens that are really tables (finance vouchers, staff, packages, group tickets). Report tables gain right-aligned tabular money; no totals row is added unless the screen shows one today.

**Resolves:** G04-P1 and G04-P2 (blockers, G04-S1, G04-S8), G04-P3 and G04-P28 (G04-S5, G04-S8), G04-P17, G05-P23 (G05-S4), G02-P24 (four 13-column tables with 9.5 px headings, G02-S18), G11-P22 (raw money in the table, G11-S1), G10-P49 (search matches "12500" but not "12,500" as printed, G10-S3: search also matches the formatted amount), G05-P13 and G11-P9 (two search boxes; with 3.12), DS1 item 3 (four table grammars).

### 3.8 List as cards (phones)

**In plain words.** Below 600 px every table becomes a stack of cards, one per row, three lines each: who and what state, which number and when, how much and what to do. Tap a card to open it full screen.

- **Anatomy:** card (`surface`, 1 px `borderSubtle`, `container` corner, 12 px padding, 72 px minimum, 8 px apart): line 1 the row's name (`bodyStrong`) and its status pill on the right; line 2 the reference (`reference` style, no chip) and date in `caption`; line 3 the amount (`cellStrong`, right) and the row's main action or icons.
- **Row actions on a phone:** "Open / Edit" plus Download, Print, Share on WhatsApp and Duplicate as 44 px icon buttons with the word under each when space allows (four fit in 358 px), then "More actions"; all one tap from the card, as KP-018 requires.
- **States:** hover and focus as 3.0; pressed `rowHover`; selected (in select mode) `selected` ground, 3 px `selectionEdge`, a tick `Checkbox` at the left.
- **Rules:** same data, same filters, same order and same memory as the desktop table (one component, two layouts, RS §12); bulk actions appear through a "Select" button in the filter bar; the pager stays at the end; the KPI strip above is a 2-column grid (3.11).

**Resolves:** G04-P1 and G04-P3 at phone width, G04-P21 (G04-S1), G12-P12 (the Leads header and table on a phone, G12-S1), G13-S2 and G13-S7 (package and group ticket rows that break), G14-S2 (user rows that break), DS2 gap 3 (every table scrolls sideways at 390 px).

### 3.9 Card and detail list

**In plain words.** One kind of card for everything that groups information, instead of three card recipes and 136 hand-drawn boxes (DS2 gap 9). Inside cards, "label: value" facts line up in two columns on a computer and stack on a phone.

- **Card anatomy:** optional header (`cardTitle`, optional one-line description in `caption`, up to two `quiet` actions or a "More" menu on the right) · body · optional footer. 16 px padding (12 below 600), `surface`, 1 px `borderSubtle`, `container` corner, no shadow.
- **Variants:** `plain`; `interactive` (the whole card is one button: hover `rowHover` and border `borderControl`, focus ring, pressed 99%; used for "Continue where you left off", KP-001); `selected` (`selected` ground, 3 px `selectionEdge`); `inset` (`surfaceSunken`, no border: a group inside a card, a sheet or a dialog).
- **Detail list:** label column 140 px (`label`, `textMuted`), value `bodyStrong`, 12 px between rows; stacks label-over-value below 600 (today a fixed 150 px label leaves half a phone dialog for the value, DS1 §5.10); an empty value is hidden as today, or shows "Not set" where the absence matters (BF-104); references in the chip (3.22); money right-aligned only inside tables. The class stays `DetailRow` (`attribution_labels_test` reads `DetailRow('Source', …)` from source).
- **Dark mode:** cards read their colours from the role layer only; the four dashboard widgets that hard-code white today (G02-P4) cannot recur because the card takes no colour arguments.

**Resolves:** G02-P4 (G02-S11, G02-S12), DS2 gap 9, DS1 item 5 (three panels). **Replaces:** `AdminPanel`, `DashboardPanel`, finance `_PanelCard`, 33 Material `Card`s, `DashboardSectionHeader`, `_DashboardEmpty`'s box. `DashboardPanel`, `DashboardKpiCard` and `DashboardSectionHeader` keep their constructors as thin wrappers until the golden test file that builds them is updated in the same commit (KP-168; a compile error there fails `flutter analyze`).

### 3.10 Status pill and its fixed vocabulary

**In plain words.** Every status is a short word in a soft coloured pill with a small dot. The colour has one of six meanings and no screen chooses its own colour. Pills only show; to filter by status you use the filter bar.

- **Anatomy:** 6 px dot (drawn, not a character; `idle` is a hollow ring so it differs by shape as well as colour) · word in `badge` (12 px Nunito 600, sentence case) · 8 px sides, 20 px tall, `pill` corner, the tone's opaque ground and a 1 px border of the tone's text colour at 16%, so a pill still has an edge on a selected row.
- **Variants:** `subtle` (default); `strong` (white on the tone's colour) only for urgent states ("Departs today, not ready", RS §8); `with count` ("Overdue · 2").
- **States:** none: pills are not buttons (Stripe: "badges are read-only"). Two pills that can contradict each other on one row (G07-P54: green "Active" beside red "Rejected by Meta") become one pill with the word that matters.
- **Rules:** a screen maps its status words to a tone in one table; the pill draws the tone. The **stored or sent value never changes**: statuses, client types and voucher scopes are sent to the server as their display labels (AUDIT §9), so sentence case is applied at the pill by a display map, never in the stored value, and never in derived labels that tests pin ("NO VENDOR MATCHED", "HELD", "DELIVERY FAILED" in `request_state_test`: change the display at the pill, GR §3.3).

**The vocabulary.** Today's mappings are kept where a written decision exists; the rest are proposals that wait for the flag named.

| Domain (where the words live) | Words as stored | Tone | Status of the mapping |
|---|---|---|---|
| Quotation (`admin_quotation_models.dart:66-74`) | Draft | waiting | kept (decision at `admin_quotation_list.dart:191-215`) |
| | Sent · Partially Paid | working | kept |
| | Follow-up | needsReview | kept |
| | Confirmed · Fully Paid · Paid Closed | good | kept |
| | Expired | bad | kept |
| | Cancelled | idle | kept |
| Booking stage (`booking_crm.dart:62-90`) | Confirmed | waiting | proposal; stages never move today (BF-84) |
| | Processing · Travelling | working | proposal (BF-84) |
| | On hold | needsReview | proposal (BF-84) |
| | Ready for travel · Travel completed · Completed | good | proposal (BF-84) |
| | Cancelled | idle | proposal (BF-84) |
| Supplier request (`procurement.dart:90-102`) | New · Sent to vendors · Waiting for vendor response · Some vendors have replied | waiting | proposal, only if BF-88 (a); today ten of these share one gold |
| | Quotations received · Under review · Rate selected | working | proposal (BF-88) |
| | Awaiting customer confirmation · Payment pending | needsReview | proposal (BF-88) |
| | Confirmed · Completed | good | proposal (BF-88); the "Completed" filter stops including cancelled requests only if BF-88 (a) |
| | Cancelled | idle | proposal (BF-88) |
| Request pipeline and delivery (`request_state.dart`, its own `RequestTone`: bad, warn, good, quiet) | NO VENDOR MATCHED · DELIVERY FAILED … | bad › bad, warn › needsReview, good › good, quiet › idle | kept meanings; `RequestTone` folds into `StatusTone`; "not set up" versus "failed" waits for BF-94 |
| Supplier and customer sheet words (`functions/vendor-status.js`, `functions/track.js`, glossary in `procurement_settings.dart`) | AWAITING VENDOR RESPONSE, NEED BOOKING … | per the request mapping | words untouchable: written to suppliers' sheets by the server and pinned as literals by `check_glossary` |
| Leads, invoices, campaigns, staff, templates | as stored per screen | mapped in each screen batch | each mapping is a one-line meaning decision; anything that changes a filter's grouping is flagged |

**Resolves:** G05-P11 (8.5 px pills, G05-S3), G06-P29 (G06-S8), G02-P32 (a green tick on "queued", G02-S21), G07-P54 (G07-S10), G09-P6 (calendar chip colours that disagree with their legend, G09-S9), G05-P16 (with BF-88), DS1 item 9 and DS2 gap 9 (11 pill builders, colour chosen at the call site). **Replaces:** `StatusPill(text, color)` (the colour argument goes; `StatusPill.tone` stays, as `console_states_test` pins it), the 10 private pill builders, `AdminColors.statusColors`.

### 3.11 KPI strip

**In plain words.** The row of numbers above a list is one strip divided into segments. Each segment is a saved view: tap it and the list shows exactly the rows it counted, and the segment stays highlighted. A figure that is still loading shows a grey bar, never a confident "0".

- **Anatomy:** one surface (`surface`, 1 px `borderSubtle`, `container` corner), segments divided by 1 px `borderSubtle`; each segment: label (`caption`, `textMuted`, sentence case), figure (`kpiFigure`, tabular), optional one-line explanation of what is counted (`caption`), optional tone dot for a count that needs action.
- **States:** hover `rowHover`; focus ring around the segment; pressed `surfaceSunken`; **selected**: `selected` ground inset 4 px with a 12 px corner and a 2 px ice-blue underline, the figure unchanged; **loading**: a skeleton bar in place of the figure; **error**: "—" with "Couldn't load" and the segment offers "Try again"; **partial**: when the figure counts a window, the explanation says so ("of the newest 300", BF-79).
- **Layout:** up to 5 segments in one row from 980 px; 600 to 979 px wraps to two rows; below 600 a 2-column grid (never one tile per row and never sideways scrolling, which today push the list below the fold, G04-P21). The Dashboard keeps its 5/4/3/2 columns by the content pane's width (KP-171).
- **Rules:** a segment and the list share one filter function, so the number is the number of rows it opens (RS principle 3); where today's counts and filters differ, the owner decides first (BF-89 for the quotation tiles, BF-111 for the dashboard tiles' wording). A segment's figure never animates or counts up (2.6).

**Resolves:** G04-P7 (with BF-89, G04-S2), G04-P21 (G04-S1), G02-P1 ("Rs 0" while loading, G02-S6), G02-P5 and G02-P6 (G02-S11), G05-P11 (G05-S3), G10-P60 (G10-S25). **Keeps:** KP-017 (Drafts, Sent to customer, Confirmed, Follow-up needed; the test's capitals change with the test, GR §3.4), KP-171. **Replaces:** `StatCard`, `DashboardKpiCard`, finance `_Kpi`, `_kpi`, `_stat`, `_kpiStrip`, `_kpiRow`, `_KpiWrap`, `_tiles`, `_fig` (DS2 gap 9); restyles G02-S17, G02-S30, G08-S2, G12-S2.

### 3.12 Filter bar (with the one search box)

**In plain words.** Above every list: one search box, the filters as small buttons that show what they are set to ("Status: Sent"), and "Clear filters". Filters stay as you left them when you switch tabs and come back.

- **Anatomy:** search field (says what it searches: "Search number, customer, phone or PNR"; clear button "Clear search"; 250 ms debounce) · filter chips (`md` 36 px; reads "Status" when unset, "Status: Sent" when set, with an × named "Clear status filter") · "Clear filters" (`quiet`, shown when any filter is set) · result count ("12 of 312", `caption`) · on the right, the table's Columns and Export.
- **Below 600:** search full width, then a "Filters (2)" button opening a full-screen sheet with the selects and a sticky "Show 12 results" button.
- **States:** chip hover, focus, pressed as `secondary` buttons; set chips use `selected` ground; a chip whose options failed to load shows the select's failed state.
- **Rules:** one search per page (today two on the desk, the invoices page and others); filters are kept in the table's per-session memory (KP-025, GR §5) and survive tab switches (G04-P61); laid out in a `Wrap`, never a `Row` with a `Spacer` (G05-P14 is today's case: five chips, a `Spacer`, a 220 px search and two icons in one `Row`).

**Resolves:** G05-P13 (G05-S4), G11-P9 (G11-S1), G04-P61 (G04-S1), G05-P14 (G05-S4), G04-P13 with 3.19, DS1 item 13 (two search styles; "Status: All" repeated in every option). **Replaces:** `ToolbarSearch`, `FilterDropdown`, the AppTable search as a separate box.

### 3.13 Tabs

**In plain words.** Tabs switch between areas of one page. They are written in normal sentence case, can show a count, and never sit inside another set of tabs.

- **Anatomy:** labels in `label` (13 px Nunito 600; selected `textPrimary`, others `textMuted`), 40 px tall (44 below 600); optional count in a neutral `badge`; 2 px `link` underline under the selected tab (the colour `console_theme_test` pins), sliding with `move` 160 ms; a hairline `borderSubtle` under the whole row.
- **States:** hover `rowHover` behind the label; focus ring; disabled with the reason as tooltip.
- **Rules:** sentence case ("Bookings and vouchers", not "BOOKINGS & VOUCHERS"); scrolls sideways with a fade at the edge when the row overflows; more than six tabs is a sign the page should be split (Website Content has ten, screen plan); a tab's content area shows a skeleton while loading but the tab row never disappears (Stripe, RS §7); a segmented control is used only to switch views of the same data (List / Calendar, pinned `label: Text('Calendar')`), never for navigation; no tabs inside tabs (G04-P23); each tab has an address (D1 §2.7).

**Resolves:** G04-P23 (G04-S7), G02-P35 (system words in capitals as tab names, G02-S23), DS1 item 10 (three casings, tabs versus segmented buttons). **Replaces:** 7 bare `TabBar`s, the quotation module's own indicator override.

### 3.14 Page header

**In plain words.** The top of every page: its name, one line that says what it is for or whose records you are seeing, and the one main button on the right (at the bottom of the screen on a phone). Everything else is under "More".

- **Anatomy** (D1 §2.5): title (`pageTitle`) with an optional count badge · description (`body`, `textSecondary`, one line: "Showing your quotations" / "Showing all staff's quotations", RS §11) · on the right: up to two `secondary` or `quiet` buttons, a "More" menu (`PopupMenuButton<String>`: import, export, settings, guides), and the one `primary` button.
- **Below 600:** title and description wrap; secondary actions move into More; the primary becomes a sticky `lg` bar at the bottom of the screen, and toasts appear just above it.
- **Rules:** a read-only page has no primary button rather than an invented one (D1); the parameters are named `primary`, `secondary` and `more`, **not `actions`**, because `check_dialog_actions` fails any `actions: [` list with an `Expanded` child (GR §1.9) and the title block needs one; `SectionToolbar(title:, subtitle:, count:)` keeps working as a wrapper for the golden test.

**Resolves:** G05-P7 (toolbar of 5 to 12 chips and five buttons, G05-S1), G12-P12 (header taller than a phone, G12-S1), G11-P9 (three export buttons), G04-P17, DS1 item 6 (page titles at 19, 22, 24 px or none). **Replaces:** `SectionToolbar`'s layout, the 11 hand-written page titles, `DashboardSectionHeader`.

### 3.15 Dialog, side sheet and full-screen sheet

**In plain words.** Three kinds of window, chosen by size of task (D1 §2.5): a small box for a question or up to three fields; a panel sliding in from the right for forms; the whole screen on a phone. All three keep your typing if you click outside by mistake, and show their result inside themselves, never behind.

| Kind | When | Size | Renders |
|---|---|---|---|
| Small dialog | a yes/no, a confirmation, up to 3 fields | 400 or 560 wide by `dialogWidth` (48 px margin, 280 floor, KP-169) | `Dialog` / `AlertDialog` |
| Side sheet | create and edit forms on 600 px and wider | 560 (forms), 720 (wide forms); full height; from the right | a route above the page |
| Full-screen sheet | every form, the peek, filters and pickers below 600 | full screen, square corners | a full-height `BottomSheet` (keeps the pinned type) |

The quotation builder stays its own full page (KP-001, KP-002, KP-003; D1).

- **Anatomy:** header (`sectionTitle`, the reference chip when it concerns a record, close button named "Close"); scrolling body (24 px padding, 16 below 600, marked generous); sticky footer (quiet Cancel, one primary; a destructive entry point at the far left via `actionsAlignment`). Full-screen sheets put close on the left of the header and the primary as an `lg` bar at the bottom.
- **States:** opening (`overlayIn`); loading content (skeleton in the body, primary disabled with "Loading…"); saving (primary in loading, fields read-only); failed (a danger banner at the top of the body, focus on the first wrong field, nothing closes); done (closes and shows a toast, or stays with a success banner when the result must be read, as the journal's "Journal <ref> posted" does today, G11-S26).
- **Rules:** clicking outside or Esc closes only an untouched window; with changes, the leave check asks first (D1 §2.9: "Keep editing" / "Leave without saving"); 19 different widths become three (400, 560, 720); `Spacer` and `Expanded` never sit directly in `actions:`.

**Resolves:** G10-P58 (one click outside a finance form discards it, G10-S8), G12-P6 (G12-S23), G03-P4 (blocker, with D1, G03-S5), G05-P46 and G06-P6 (footers that overflow, G05-S16, G06-S1), G03-P27 (the new-quotation popup is 262 px wide inside on a phone, G03-S3: full-screen sheet below 600, same two questions, KP-002), G05-P32, G06-P5, G10-P12 (results behind the dialog), DS1 item 12 (19 widths, no shell, no phone behaviour).

### 3.16 Confirm before damage

**In plain words.** The console asks before it does something that cannot be undone, names the record and the consequence, and puts the action's own name on the red button ("Cancel booking", "Keep booking"). For things that can be undone it does not ask; it offers "Undo".

| Level (RS §10) | When | What appears |
|---|---|---|
| 1 reversible | removing a line before Save, discarding a browser-kept draft, clearing filters | no question; a toast with "Undo" for 6 s |
| 2 one record, permanent | deleting an invoice, cancelling a booking, suspending a colleague, deleting a cost line | a small dialog: title "Cancel booking MFLY-BKG-…?"; body says what happens and what is not undone; buttons "Keep booking" (quiet, focused by default) and "Cancel booking" (`danger`) |
| 3 many records, or wide reach | bulk delete, deleting a party with ledger history | as level 2, plus "Type 4 to confirm" (the count, or the record number) before the red button wakes |
| irreversible, not destructive | issuing a number: a voucher, a status that creates a booking number | a small dialog with a `primary` (navy) button naming what will be created; the voucher repeat case waits for BF-08 |

- **Rules:** Enter never confirms a level 2 or 3 dialog by default; the safe button has focus; destructive entry points never sit beside Close (G08-P31); the Urdu / English pre-print choice is **not** a confirmation and stays exactly as it is (KP-009); sends that skip a preview are an owner decision (BF-129).
- **Keeps the pins:** `confirmDialog` keeps its API with `confirmLabel` now required; AppTable's "Delete 4 rows?" title stays, its button becomes red.

**Resolves:** the 11 actions that act at once (DS2 §6.2), among them G09-P2 (blocker, G09-S11), G04-P6 and G03-P7 (discard draft: Undo, not a dialog, KP-001), G14-P3 (G14-S2), G03-P6 (G03-S11), G14-P44 (G14-S22); G04-P30 (G04-S9) and G03-P8 (G03-S19) at the "irreversible" level; G05-P49 and G06-P8 (status chips that publish to the customer's tracker) are given level 2 in their screen batch. Two implementations and 11 button wordings become one (DS2 gap 6).

### 3.17 Toast, and the guarded action behind it

**In plain words.** After every action, a short message at the bottom says what happened: "Quotation saved · MFLY-UMR-2026-0042". If something failed it says what failed, whether anything changed and what to do, with "Details" for the technical part. Messages appear above any open window, one at a time.

- **Anatomy:** `inverseSurface` (navy; the theme pin "snackbar ground = ink800, floating" holds), `float` corner, level 2; tone icon 20 (success, error, warning, info colours in section 2.1); text 14 px Nunito 600, aim for 40 characters or fewer (record numbers excepted; RS §5.1); one action ("Undo", "View", "Try again") in `gold300`; a close button on failure toasts.
- **Placement:** bottom centre on desktop, full width minus 16 px on a phone above the sticky main button; on the root overlay at layer 60, so a result raised inside a dialog is seen (G05-P32, G06-P5).
- **Timing:** 4 s; 6 s with an action; failure toasts stay until closed; timers pause on hover and while the browser tab is hidden (emil-design-eng, Sonner); a new toast replaces the current one, except that a failure is never replaced by a success.
- **The guarded action** (`runGuarded` upgraded in place, 40 call sites): pending → the pressed button shows loading; success → **always** a toast (17 of 40 call sites show nothing today, DS1 §5.7); failure inside a dialog or sheet → a banner in it (3.18); failure on a page → a failure toast. Failure words come from a code-to-words map: what failed in business words, whether anything changed, what to do next; the server's error codes are unchanged and shown behind "Details", copyable for the owner (RS §5.3). The pinned sentences stay: "Your account does not have permission for this action. Ask an admin to grant it under User Management." and "… not lost data" (`console_states_test`). `Failed: $e` disappears.
- **Undo only when real** (RS §5.1): a browser-kept draft discard, a line removed before Save, a filter change. Never on a number issued, a status that creates a booking, or a voucher posted.

**Resolves:** DS2 gap 2 (157 snackbars, 126 with no colour, 48 printing the raw exception, 0 with Undo), G04-P52 (G04-S19), G10-P15, G08-P47, G02-P48 (G02-S1), G08-P5, G12-P2, G14-P2 (saves with no message), G13-P27 and G07-P50 (silent success), G05-P53 (progress only behind a dialog, G05-S22), G06-P38 (G06-S11). FC's 15 accounts and admin actions with no message are covered by the same rule.

### 3.18 Inline banner

**In plain words.** A message that stays on the page, at the top of the thing it is about, until the situation changes: a draft you can restore, a list that could not load, a save that failed inside a form, sample data on screen.

- **Anatomy:** tone icon 20 · title (`bodyStrong`) · message (`bodyRead`, two lines at most, 520 px reading width) · up to two actions (`quiet` or one `secondary`) · a close button only if the banner may be dismissed. Tone ground from section 2.1, `textPrimary` text (12.33 to 13.21:1), a 3 px left edge in the tone's text colour.
- **Variants:** info, success, needs-you, problem, and **pending** (a thin progress bar and elapsed time for jobs that outlive their button: "Storing in Drive… (14s)"); the **system** variant is the connection banner above the top bar (G01-S21, G02-S20; its timing rules stay, KP-163, BF-108).
- **Rules:** a banner's action does what its words promise (G02-P30: "retry" with no retry); a long explanation goes here, not in a toast; at most one banner per area.

**Restyles, keeping their words:** the autosave restore banner (G03-S8, KP-001: "Restore draft"), "Masters could not load …" (G03-S26), the save result box with "Retry save with the SAME number" (G03-S27, pinned), the sample-rows notice (G04-S22), the numbering notice (G04-S4). **Resolves:** G02-P30 (G02-S20), G04-P44 (sample rows that look real, G04-S13), G06-P15 (a small italic line that hides a failed document read, G06-S3), G05-P32, G06-P5, G10-P12.

### 3.19 Empty, error and no-access states

**In plain words.** An empty list says why it is empty and what to do next. "You have no quotations yet" and "Your filters hide every quotation" are different messages. A list that failed to load says so and offers "Try again"; it never pretends to be empty.

| Variant | Title | Message | Action |
|---|---|---|---|
| first use | "No quotations yet" | what the page is for, under 14 words | the page's main action, named like the title ("New quotation") |
| filtered empty | "No quotations match these filters" | which filters are set | "Clear filters" (never the create button) |
| all clear | "Nothing needs attention" | the Booking CRM model: "This is the state to aim for." | none |
| could not load | "Couldn't load quotations" | "This is a connection problem, not lost data." | "Try again" (pinned) and "Details" |
| no access | "You don't have access to this list" | the permission sentence in business words, never a permission key | none |

- **Anatomy:** 24 px icon in a 48 px circle of `selected` · title `cardTitle` · message `bodyRead` · one action. 24 px padding, marked generous. No illustrations (bytes, and they say nothing; RS §6).
- **Order of truth:** loading first, then error, then empty, then content (Stripe, RS §6): a list never shows "No vendors yet" while it is still loading or after it failed.

**Resolves:** G12-P1 (blocker, G12-S20), G04-P13 (G04-S1), G05-P15 (G05-S4), G06-P85 (G06-S13), G08-P21 (G08-S4), G10-P16 (G10-S3), G13-P12 and G13-P13 (G13-S1, G13-S6), G14-P4 (G14-S1), G04-P42 (a tab that promises a log and shows nothing, G04-S15), G06-P42 and G06-P71 (loading shown as empty, G06-S13, G06-S23), G02-P39 (G02-S26), G09-P3 (G09-S1), G10-P27 (G10-S14), G13-P11 (G13-S10), G12-P9 (permission keys on screen, G12-S8). **Replaces:** `EmptyState` (upgraded in place), AppTable's empty, `_DashboardEmpty`, six empty-state builders and 143 ad-hoc "No … yet" strings (DS2 gap 13); `AsyncSection`'s error text drops the exception into Details.

### 3.20 Skeleton

**In plain words.** While data loads, a grey outline of the page appears in its place, so nothing jumps when the data arrives. The page title, tabs and filters appear at once; only the data area waits.

- **Shapes** (four, not one): table rows (header plus 8 rows; key `console-table-skeleton`), phone cards (5 cards), detail (header plus two sections), KPI figures (a bar per segment). The generic `AsyncSection` skeleton (key `console-skeleton`) becomes the shape of what it wraps instead of three KPI blocks over every screen (DS1 §5.8).
- **Look:** `surfaceSunken` bars, `control` corners, pulsing 0.45 to 0.80 over 1,100 ms, appearing only after 200 ms (RS §7); still at 0.60 under reduced motion.
- **Rules:** no spinner for a page or a list (tests pin the absence of `CircularProgressIndicator` in loading states); a form opened from a saved record is skeleton and locked until its data is there, so Save cannot overwrite real data with a blank form (G03-P22; G05-P60 with BF-19).

**Resolves:** G03-P22 (G03-S9), G05-P60 (blocker, with BF-19, G05-S12), G02-P1 (G02-S6), G10-P8 (blocker, no sign on "From Booking", G10-S15: button loading), DS2 gap 1 (106 reads that fall back to "empty"). **Keeps:** KP-170 and both skeleton keys.

### 3.21 Pager

**In plain words.** Below a long list: where you are ("1–50 of 312") and buttons for the previous and next page.

- **Anatomy:** "1–50 of 312" (`caption`, en dash, pinned) · previous and next icon buttons named "Previous page" and "Next page" (pinned) · "1 / 7" (pinned) · 50 rows per page (pinned default). Below 600 the buttons are 44 px and centred.
- **States:** a button at the end of the list is disabled with the reason "This is the last page".
- **Rules:** where the console loads only a window of records, the pager says so ("Showing the newest 300 · Load older", D1; BF-79); report previews keep "Load more" and "The export contains all of them." (pinned by `booking_reports_test`).

**Resolves:** the 9 px pager text (DS1 §3.4), G02-P7 (counts from the newest 250 shown as totals, with BF-79).

### 3.22 Reference chip (the signature)

**In plain words.** Every record number looks like a small ticket stub you can copy with one click.

- **Anatomy:** `selected` ground #E8F2FC, 3 px ice-blue left edge, the number in `reference` (Montserrat 600, 13 px, tabular, `textPrimary`, 13.19:1), a copy icon button named "Copy number", `control` corner, 24 px tall inline or 28 px in headers.
- **States:** hover shows a `borderControl` edge; focus ring; after copying, the icon becomes a tick for 1.5 s and the screen reader says "Copied" (no toast, to avoid two messages for one tap).
- **Rules:** displays the number exactly as issued; never formats, shortens or re-cases it (numbering is a hard constraint); in dense table cells the number is plain `cellStrong` text and the chip appears in headers, peeks, cards, dialogs, toasts and the voucher picker; where a record has no number yet, the chip says "No number yet · issued on save" (the builder's wording, pinned "number issued on save").

**Resolves:** G04-P30 (the voucher form shows only a quotation number in a text box with no customer, G04-S9: the picker rows read "MFLY-BKG-… › MFLY-UMR-… · Customer"), and supports D1's Related strip (§2.8).

### 3.23 How the kept quotation features sit on these parts

| Kept feature | Restyled with | What does not change |
|---|---|---|
| KP-001 autosave and restore | the builder's chip as a `caption` line with a cloud icon ("Autosave on" / "Autosaved 14:32"); restore as an info banner (3.18); "Continue where you left off" as an interactive card (3.9) with "Continue building" and "Discard draft" (Undo, 3.16 level 1) | 4 s autosave, one slot, never applied silently, all pinned labels; whether drafts cover edits of saved quotations is BF-68 |
| KP-002 guided new quotation | small dialog on desktop, full-screen sheet on a phone (3.15); service choices as choice cards (3.4) | the two questions, the step counts, "Create draft & open builder", cancelling opens nothing |
| KP-003 validity indicator | a step rail: each step with a state icon (done: check icon in `good`; incomplete: `error_outline` in `needsReview` with the reason under its label in `caption`; to do: hollow circle), horizontal from 980 px, a vertical list below (no sideways scroll, G03-S7) | the reasons' words; display only; never blocks moving between steps |
| KP-017 list KPI strip | 3.11 | the four views and their filters (counts per BF-89) |
| KP-018 per-row actions | 3.7 and 3.8 | all six one click from the row; PDF actions disabled with the reason |
| KP-057 voucher picker | `free` searchable select (3.4) with reference chips (3.22) | typed number as fallback; fills the number |
| KP-008, KP-009 PDF themes and language gate | the theme and language pickers (G03-S17) as choice cards | the PDF designs, the themes and the gate dialog itself are not touched |
| KP-161 dark mode | the full dark column of section 2.1 | toggle, storage key `mf.console.dark`, navy rail, reset on leaving (D2-Q1) |

---

## 4. One kit instead of two

**In plain words.** The "two kits" are really one: the older console kit carries every screen, and the newer "Mavens Live" token file is used by nothing (0 imports; DS1 §0.1, DS2 item 2). What makes the console look like two systems is the newest screens (sidebar, top bar, dashboard cards, quotations) typing their own numbers instead of using either (DS2 §11). So v2 deletes the unused file, keeps the older kit's working parts and upgrades them in place, then moves screens over family by family, deleting each home-made copy as its replacement lands.

### 4.1 What each old piece becomes

**Tokens.**

| Today | Uses | Becomes | How |
|---|---|---|---|
| `AdminColors`, `AdminSpacing`, `AdminRadius`, `AdminShadow`, `AdminType`, `AdminBreakpoints` in `design/admin_tokens.dart` | 0 | deleted; the file becomes the v2 role layer (section 6) | its colours fail contrast (textTertiary 2.57:1) and its `md`, `lg`, `xl` mean different numbers from `AppSpace` and `AppRadius` (DS1 item 21): adopting any of it would move every gap |
| `cc.ink800` | 52 | `textPrimary` (text) or `actionPrimary` (fill) | by hand where it is a fill under white content (DS1 §6 point 4) |
| `cc.ink500` | 57 | `working` tone, "figure that matters", rail end | |
| `cc.gold600` / `gold700` ("gold" that has been blue since 2026-07-07) | 73 / 56 | `link` / `linkPressed` (also the `waiting` tone text) | |
| `cc.gold500` (ice blue) | 7 | `focusRing`, `selectionEdge`, charts | |
| `cc.gold100`, `cc.mist`, `cc.paper`, `cc.surface` | 17, 19, 10, 33 | `selected`, `surfaceSunken` / `working` ground, `page`, `surface` | |
| `cc.line` / `cc.lineStrong` | 71 / 1 | `borderSubtle` / `borderControl` (fields, outlined buttons, table header rule) | |
| `cc.textSecondary` / `textTertiary` | 70 / 169 | `textSecondary` / `textMuted` | |
| `cc.success`, `error`, `warning`, `info` | 118, 203, 22, 1 | the six tones (3.10); `error` as a fill becomes `actionDanger` | |
| `Colors.white` on a fill | 43 | `onFill` | so dark mode cannot paint white on near-white again |
| raw `Color(0x…)` in screens | 22 (DS1 §1.4) | roles; the retired success green #1E8E5A in five literals becomes the `good` tone | the WhatsApp bubble mock-up colours in `admin_whatsapp_templates.dart` stay: they imitate WhatsApp on purpose |
| `AppColors.*` read directly in console screens | 72 | roles, except the sign-in panel and the rail, which stay navy in both modes on purpose (DS1 §6 point 2, KP-166) | |
| `AppType` 12 styles + 375 hand-typed sizes in 28 values | 830 + 375 | the 20 type roles (2.2) | `h2Page` › `pageTitle`; `h3` › `sectionTitle`; `h3().copyWith(fontSize: 15)` › `cardTitle`; `bodySmall` › `body`; `bodyDense` › `cell`; `labelSmall` › `caption`; `eyebrow` (91 calls at five sizes) › `caption`, `columnHeader` or `badge` by what it labels; `price` › `kpiFigure` or `moneyTotal`; `button` › `button`. The unambiguous ones can be moved by search (DS1 §9.5) |
| `AppSpace`, `AppRadius` | 971, 128 | kept as they are | 253 raw `EdgeInsets` and 18 `circular(8)` move onto them |
| `AppShadows.rest` / `e1`-`e3` | 5 / 8 | `rest` leaves the console; `e1`-`e3` are the levels of 2.5 | |
| `AppMotion.uiFast`, `uiBase`; 16 literal durations; `AppMotion.reduced` | 2 (theme only) | `fast`, `base` and the other motion tokens; `ConsoleMotion.reduced` | |
| 10 breakpoint numbers, two `AdminBreakpoints` classes | | `ConsoleBreakpoints` with four widths (2.7) | |
| `AppTheme.console` (in the first-loaded file) and `consoleTheme()` for dark (built from Flutter's stock dark theme) | 1 + 1 | one `ConsoleTheme` with light and dark built from the same roles, inside the console's own part | fixes G01-P40 in one file; `console_theme_test` moves with it |

**Components.**

| Today | Call sites (DS1 §5) | Becomes | In place? |
|---|---|---|---|
| `AppTable`, `AppColumn`, `AppBulkAction` | 6 screens | Table (3.7), cards on phones (3.8), pager (3.21) | yes, same names and constructors |
| `StatusPill`, `StatusTone`; `RequestTone`; `AdminColors.statusColors`; 10 private pill builders | 45; 1; 0; 10 | Status pill (3.10) | `StatusPill.tone` stays (pinned); the raw-colour constructor goes |
| `StatCard`, `DashboardKpiCard`, finance `_Kpi` and seven more tile builders | 25; 4; … | KPI strip (3.11) | `DashboardKpiCard` kept as a wrapper until its golden test is updated (KP-168) |
| `AdminPanel`, `DashboardPanel`, finance `_PanelCard`, Material `Card`, 136 hand-drawn boxes | 29; 4; …; 33; 136 | Card (3.9) | `AdminPanel` in place; `DashboardPanel` wrapper as above |
| `DetailRow` | 59 | Detail list (3.9) | yes (source-pinned name) |
| `SectionToolbar`, `DashboardSectionHeader`, 11 hand-written titles | 17; 1; 11 | Page header (3.14) | `SectionToolbar` becomes a wrapper |
| `EmptyState`, AppTable's empty, `_DashboardEmpty`, 6 builders, 143 strings | 14; …; … | Empty, error and no-access states (3.19) | `EmptyState` in place |
| `AsyncSection`, `_ConsoleSkeleton`, `ConsoleTableSkeleton`, 24 bare spinners | 25; …; 2; 24 | Skeleton (3.20) and states (3.19) | yes; keys kept (KP-170) |
| `confirmDialog`, AppTable's bulk confirm, 89 hand-built `AlertDialog`s | 20; 1; 89 | Confirm before damage (3.16), dialog shell (3.15) | `confirmDialog` in place |
| `dialogWidth`, 19 widths, `quotation_new_flow`'s own constraints | 70 | Dialog sizes 400 / 560 / 720 (3.15) | `dialogWidth` kept (KP-169) |
| `runGuarded`, ~150 inline `SnackBar`s | 40; ~150 | Guarded action and toast (3.17) | `runGuarded` in place |
| `FilterDropdown`, `ToolbarSearch`, AppTable's search | 21; 5 | Filter bar (3.12) | replaced |
| `ConsoleSelectCard` | 4 | Choice cards (3.4) | yes |
| `InfoHint` | 12 | a named `plain` icon button with a 40 px target, or the helper line under a field | replaced |
| 139 / 99 / 155 Material buttons, 147 `IconButton`s | | Button (3.1), Icon button (3.2) | new; render the Material widget inside |
| 238 `TextField`, 15 `TextFormField`, 66 dropdowns, 15 date pickers | | Field (3.3), Select (3.4), Date field (3.5), Money field (3.6) | new |
| 7 `TabBar`, 6 `SegmentedButton` | | Tabs (3.13) | new |
| `AppMeter`, `MoneyText`, `ResponsivePage`, `AdminQuotationButton`, `kAdminNavItems` | 0 each | deleted (the last two update the golden test file in the same commit, KP-168; `kAdminNavItems` is D1's) | |
| `AdaptiveRow`, `DualPane` | 1 each | kept, reading `ConsoleBreakpoints` | |
| `rs`, `rsBare`, `dayOf`, `momentOf` | 4, 1, 4, 1 files | kept as the only formatters (KP-172) | the builder's price summary keeps its pinned "PKR 15400" format (`phase1_wizard_test`) |

### 4.2 Where the drift is concentrated

From DS2 §11 (raw values = hand-typed colours, sizes, gaps and corners).

| File | Lines | Raw values | Share raw | Why it matters for the order |
|---|---|---|---|---|
| `admin_hotel_desk.dart` (Procurement Desk) | 8,145 | 218 | 36% | the largest: 85 hand-typed font sizes in 16 values, 33 dialogs, private pills; 13 rule rigs in `tool/rules/` read its source, so their strings are extracted before it is touched (GR item 13) |
| `quotation/admin_quotation_builder.dart` | 3,833 | 131 | 38% | no responsive logic at all; holds KP-001, KP-003 and the price summary pins |
| `admin_finance.dart` | 3,652 | 58 | 21% | its own KPI, panel, tile and report table; no page titles |
| `quotation/admin_quotation_bookings.dart` | 822 | 40 | 47% | KP-057, the vouchers tab |
| `widgets/admin_sidebar.dart` | 433 | 47 | 80% | source-pinned line by line by `console_states_test`; D1's shell batch |
| `admin_marketing.dart` · `campaign_routing_panel.dart` · `campaign_form_panel.dart` | 1,544 · 516 · 431 | 36 · 31 · 20 | 45% · 42% · 56% | outside both kits; `campaign_*` tests read the save code |
| `admin_screen.dart` (sign-in) | 745 | 32 | 37% | light-locked on purpose |
| `admin_delivery.dart` · `admin_dashboard_home.dart` · `admin_finance_saas.dart` · `vendor_pipeline_dialogs.dart` | 429 · 909 · 1,511 · 1,172 | 30 · 27 · 27 · 27 | 32% · 25% · 17% · 38% | |
| `(procurement)/new_request_dialog.dart` · `booking_service_form.dart` | 418 · 225 | 11 · 5 | 100% · 83% | no tokens at all today |

21 UI files use none of the shared kit today (DS2 §11 item 6): the quotation builder and new-quotation flow, settings, journal, reconciliation, delivery, sign-in, both campaign panels, the booking service form, the connection banner, the quotation PDF actions, the four dashboard widgets and the shell widgets.

### 4.3 The order of migration

Every step is a batch that builds, passes the analyzer, the tests (goldens excluded, as the pipeline does), all 17 source checks and the size check, with screenshots at 1440 and 390 px (light and dark) before and after, and a plain-language changelog. The screen plan turns steps 5 and 6 into one-screen batches; this is the order and the reasons.

| Step | What | Visible change | Why this order |
|---|---|---|---|
| 0 Housekeeping | the one-line density repair (BL); delete the unused classes in `admin_tokens.dart`, `AppMeter`, `MoneyText`, `ResponsivePage`; one `ConsoleBreakpoints`; the screenshot harness (GR §4.6); extract the `tool/rules/` strings for every file to be touched | none | a green, measured baseline; nothing visible changes before the owner sees "before" pictures |
| 1 Role layer | roles, type roles, motion, breakpoints and layout values as aliases of today's tokens; the new contrast pairs added to the guard (D2-Q2) | none | every later change is a choice of role, not a hex |
| 2 Theme | the console theme, light and dark from the same roles, inside the console's part: buttons, fields, dialogs, tabs, chips, menus, snackbars, the full colour scheme | every raw Material widget at once (DS1 §9.5: "the largest visual gain per line changed"); dark mode stops changing shapes | `console_theme_test` re-pointed in the same commit, its pinned values changed only where intended |
| 3 Upgrade in place | Table v2 first (vertical scroll and sticky header end the G04-P1 and G04-P2 blockers), then status pill, states and skeleton, empty states, card, page header, KPI strip, confirm, guarded action and toast, filter bar, detail list, choice cards | the six table screens and the 17 `SectionToolbar` screens restyle with no screen edits | 16 shared parts already sit behind 400-odd call sites (DS1 §9.5) |
| 4 New parts | button, icon button, field, select, date field, money field (interim read-back mode), dialog and sheets, banner, tabs, reference chip, pager | none until a screen adopts them | built and tested in isolation, with the money field's reading table as unit tests |
| 5 Screens by family | (a) Quotations list, bookings and vouchers (KEEP list, most pinned, most used); (b) the quotation builder and the new-quotation flow; (c) Leads, Invoices, Booking CRM; (d) the shell, with D1 and the "re-point the pins" commit (GR item 9); (e) finance (most bespoke after the desk); (f) the Procurement Desk, dialog by dialog; (g) catalogue and content; (h) settings, staff and integrations | per screen | highest use and reuse first; the two largest bespoke files once the parts are proven |
| 6 Trim | delete each old piece as its last user moves; shrink `AppTheme.console` in the first-loaded file; lower the size budgets to the new measurements ("trim, never raise") | none | the bundle check's own rule |

---

## 5. Guards and the size budget

**In plain words.** Every build check that passes today keeps passing. Two of them cannot see the new parts by themselves, so this section says how each rule is kept by design, what is checked by eye at 390 px, and which small check changes need your yes (D2-Q4).

### 5.1 Characters (`check_glyphs`)
- v2 copy uses ASCII plus `› ‹ – — · • … × ≈ ≤ ≥ ±` and curly quotes, all present in both fonts (GR §1.2). Breadcrumbs and the voucher picker use `›` U+203A, never U+2192. Ranges use the en dash ("1–50 of 312", pinned).
- Ticks, crosses, warnings, sort arrows and the status dot are Material icons or drawn shapes, never characters. Amounts say "Rs" or "PKR", never the rupee sign. No emoji in console copy, although the check lets them through (they need a font download).
- The Urdu option label "Urdu — اردو" stays exactly as it is (DS2 §12).

### 5.2 Toolbars (`check_toolbars`)
- The check fails a `Row` holding a `Spacer` and two or more of `FilledButton`, `OutlinedButton`, `TextButton`, `ElevatedButton`, `SegmentedButton`, `DropdownButton` with nothing that can shrink (`check_toolbars.mjs:63-64`). The pattern is word-bounded, so a call to a v2 button class is invisible to it.
- By design: no v2 part lays out buttons in a `Row` with a `Spacer`; page headers, filter bars, sheet footers and card headers use `Wrap` or an `Expanded` title. Screens place actions only through those parts.
- Held by eye and by test: every batch renders its screens at 390 px in the screenshot harness and runs `test/responsive_overflow_test.dart`.
- D2-Q4 (a): add the v2 button class names to the check's list, a one-line change in `tool/build/`, so the rule is machine-checked again.

### 5.3 Dialog actions (`check_dialog_actions`)
- No `Spacer` or `Expanded` directly inside any `actions: [`. A destructive entry point on the left of a footer uses `actionsAlignment: MainAxisAlignment.spaceBetween` (GR §1.9).
- The page header's parameters are `primary`, `secondary` and `more`, and the sheet footer's are `cancel`, `confirm` and `destructive`, never `actions`, because the check matches any parameter named `actions:`.

### 5.4 Contrast (`check_contrast`)
- Passes by construction: every role except ten reuses a value already declared in `tokens.dart`, and every pair in section 2.1 meets 4.5:1 (text) or 3:1 (borders, icons, focus ring). Many of those pairs are not in the check's lists today (text on the `selected` ground, the `waiting`, `working` and `idle` pills, the toast, the focus ring, white on the danger states), so they are added to it with the new values. The thinnest margins are the `good` pill at 4.72 (already the guard's figure), `borderControl` on the page at 3.05, and the ice-blue focus ring on the selected-row ground at 3.81.
- No existing token name is renamed or removed (about 45 names are read by the check; renaming one fails the build, GR §1.4) and no existing value changes.
- The ten new values and every new pair are added to the check in the same commit, by one of the two routes in D2-Q2.

### 5.5 Motion (`check_motion`)
- The check skips `lib/features/admin` (`check_motion.mjs:27`), so it passes today whatever the console does. v2 holds the console to the rule anyway.
- The only looping animation in v2 is the skeleton pulse. Its file reads `ConsoleMotion.reduced(context)` and carries a `reduced-motion-exempt:` comment stating why it does not call `AppMotion.reduced` (which is always true while the public site's ambient motion is off, `tokens.dart:497-498`). So the file would pass even if the skip were removed. No v2 code is placed under `lib/core`, where the check does apply.
- D2-Q4 (b): extend the check to the console and accept `ConsoleMotion.reduced(` as a valid gate.

### 5.6 Density (`check_density`)
- The check reads `EdgeInsets.all(AppSpace.lg|xl|xxl)` without `// density: generous`, and a bare `AppType.h2()` (GR §1.8). v2 keeps `AppSpace` names (no renaming, so the check keeps working), writes the generous paddings once inside the dialog, sheet, empty state and confirm parts with the marker on the line, and never uses `h2()` (`pageTitle` is 24).
- The failing line (`quotation_new_flow.dart:139`) is repaired in step 0 with the one-line marker BL describes; when that reaches `main` is the owner's decision and is handled outside this design system.

### 5.7 Other checks a restyle can trip
- **Package consistency:** no change to `lib/data/sample_data.dart`, not even for screenshots (GR §1.6).
- **Glossary:** the supplier and customer status words stay as single-quoted literals in `procurement_settings.dart` (GR §1.10); the pill only changes their display case.
- **Dead fields:** a restyle that stops showing a Booking CRM field makes it "read by nothing" and fails the check (GR §1.11); dropping a field from view is flagged as a product decision, never done as styling.
- **Vouchers:** `admin_providers.dart` is not touched (voucher money rules).
- **Owner documents, route parity, page fallback:** D1's shell batch.

### 5.8 Size

**Today** (BL): `main.dart.js.br`, the file every visitor downloads first, is **1,007,011** of **1,050,000** bytes (42,989 left). The console loads later as its own part, **394,518** bytes compressed, with **no budget** at all.

**Where v2 lands.** All v2 code lives under `lib/features/admin/`, which is reached only through the deferred import of the console (`app_router.dart:13`, KP-164), so it is compiled into the console's part. Nothing is added to `lib/core/` (the core design files are imported by the first-loaded file: `app_router.dart` uses `AppTheme.console`, and `typography.dart` imports `console_palette.dart`). **Target: the first-loaded file does not grow by a byte**, and shrinks a little in step 6 when `AppTheme.console`'s console block (`app_theme.dart:168-331`) leaves it.

**Estimate for the console's part** (rough; measured after every batch). Method: the part is 394,518 compressed bytes for 61,461 lines of console source (DS2 scope), about 6.4 bytes per line; an upper bound, since the part also carries framework code only the console uses.

| Change | Source lines (estimate) | Compressed bytes (estimate) |
|---|---|---|
| role layer and the light and dark theme | about +700 | about +4.5 KB |
| the 22 parts, including the upgraded table | about +3,600 | about +23 KB |
| the old shared kit they replace in place (`admin_ui.dart` 1,030, `app_table.dart` 1,047, `dashboard_*` 261, `admin_responsive.dart` 216) | about −2,550 | about −16 KB |
| **after the foundation steps (0 to 4)** | | **about +11 KB** (range +5 to +20) |
| screens moved: 10 KPI builders, 11 pill builders, 6 empty builders, 3 dialog shells, ~150 inline snackbars, 136 hand-drawn boxes, 375 size overrides become calls to shared parts | about −1,500 to −3,000 | about −10 to −19 KB |
| **end state** | | **about −8 KB to +10 KB** against 394,518 |

**How it stays small.**
1. No new packages, fonts or font weights; no illustrations (RS §6).
2. Build on Flutter widgets the console already compiles (`DropdownButtonFormField`, `Autocomplete`, `showDatePicker`, `PopupMenuButton`, `showModalBottomSheet`, `Overlay`); a widget new to the build (`DropdownMenu`, `SearchAnchor`, `NavigationDrawer`) is used only after measuring what it adds.
3. Delete in the same batch as you replace (GR §1.7).
4. Icons: outlined Material icons from the one icon font, which the release build already trims to the icons used.

**Proposed budget** (D2-Q3; changing a build check is your decision, BL): add the console's part to `check_bundle_size` at today's 394,518 bytes, lowered after each trim and never raised. The foundation steps may need a temporary allowance of about 20 KB, written down with its reason and paid back by the end of step 5, or they are reordered so each upgrade deletes before it adds.

**Measured, not assumed:** every batch runs `flutter build web --release --no-web-resources-cdn`, `node tool/build/precompress.mjs`, `node tool/build/check_bundle_size.mjs`, and records the compressed size of the console part next to the main file in its changelog.

---

## 6. Where it lives in the code

**In plain words.** Everything new sits in the console's own folders, which load only when someone opens the console. The shared brand files are not edited, so the public website cannot change by accident.

```
lib/features/admin/design/
  admin_tokens.dart     the role layer (GR item 8 names this file for new console tokens): colour roles
                        for light and dark read through `cc`, status tones, layout values, ConsoleBreakpoints.
                        Its unused AdminColors/AdminSpacing/AdminRadius/AdminShadow/AdminType classes go.
  console_type.dart     the 20 type roles, calling GoogleFonts exactly as typography.dart does, colours via roles
  console_motion.dart   durations, curves, ConsoleMotion.reduced
  console_theme.dart    one ThemeData for light and one for dark, built from the same roles, full ColorScheme

lib/features/admin/widgets/
  admin_ui.dart         upgraded in place (StatusPill, EmptyState, AsyncSection, DetailRow, confirmDialog,
                        runGuarded, dialogWidth, ConsoleSelectCard, rs/dayOf/momentOf), and re-exports the
                        files below so no existing import breaks
  app_table.dart        Table v2, the phone card layout, the pager
  console_buttons.dart  Button, Icon button
  console_fields.dart   Field, Select, Date field, Money / percentage / count field
  console_overlays.dart Dialog, side sheet, full-screen sheet, toast host, banner, leave check
  console_page.dart     Page header, tabs, filter bar, KPI strip, card, detail list
  console_reference.dart Reference chip
  admin_responsive.dart AdaptiveRow, DualPane, reading ConsoleBreakpoints
```

- **Theme wiring.** The console root (`AdminDashboard`, `admin_dashboard.dart:359-365`) wraps the signed-in console in the v2 theme for the current brightness, replacing `consoleTheme()`'s dark theme built from Flutter's stock one. The router's `Theme(data: AppTheme.console)` (`app_router.dart:96`) stays until step 6, so the first-loaded file is untouched until it can shrink.
- **Not touched:** `lib/core/design/tokens.dart` and `typography.dart` (owner-locked; the only exception is D2-Q2 route (a), which adds a new block and changes no existing line), `console_palette.dart` (`cc` stays the light/dark switch the roles read), `lib/features/admin/quotation/document/` (the seven PDF files, excluded from every sweep, DS2 §12), the lines that make document numbers inside screen files (DS2 §12 lists them), `admin_providers.dart`, `server/`, `firestore.rules`, `tool/seo`, the public routes, the staff Android app.
- **Tests.** New unit tests for the money field's reading table, the status vocabulary maps and the contrast pairs; widget tests per part at 1440 and 390 px; the screenshot harness at `tool/shots/admin_console_shot_test.dart`, outside `test/` (GR §4.6). Existing tests change only where words or values change on purpose, in the same commit (GR §3.4).

---

## 7. Decisions this draft needs

| Id | Question | Recommendation | What waits for it |
|---|---|---|---|
| **D2-Q1** | Dark mode: finish it, or remove the switch? The switch is on the keep list (KP-161), but today it drops the console's styling and paints white cards under pale text (G01-P40, G02-P4). | **Finish it**: every role in section 2.1 has a measured dark value, and the dark theme is built from the same roles as light. Removing it would change the keep list. | the dark column of every part; step 2 |
| **D2-Q2** | Where the ten new colour values are declared so `check_contrast` measures them: (a) a new `ConsoleRoles` block in `tokens.dart`, no existing line changed; or (b) the console's own token file, added as a second input to the check (a change in `tool/build/`) | **(a)**: one file stays the single source the check reads, with no change to any tool; it needs your yes because `tokens.dart` is locked by your 2026-07-03 directive | step 1 |
| **D2-Q3** | Add a size budget for the console's own part at today's 394,518 bytes, lowered after each trim (BL) | **Yes**, with a written temporary allowance of at most 20 KB during steps 3 and 4 if measurements need it | step 0 |
| **D2-Q4** | Two small check extensions: (a) `check_toolbars` also recognises the v2 button names; (b) `check_motion` also covers the console and accepts `ConsoleMotion.reduced` | **Yes to both** (each one line or two in `tool/build/`) | steps 3 and 4 hold the rules by hand until then |
| BF-18 | What the money boxes accept (commas, paisa) | as BF lists; the box runs in read-back mode until answered (3.6) | the money field's final reading |
| BF-19 · BF-20 | Wait for stored margins before Save, ask before deleting a currency rate · a 0% supplier deal | as BF lists | the `rate` and `percent` variants |
| BF-88 · BF-84 · BF-94 | Procurement status colours and filters · booking stages · "not set up" versus "failed" | as BF lists | the vocabulary rows marked "proposal" (3.10) |
| BF-89 · BF-111 · BF-79 | Quotation tile counts · dashboard tile wording · totals over a partial window | as BF lists | the KPI strip's counts and explanations (3.11) |
| BF-144 | Brackets for negative balances, plus "credit" / "owed" for sales staff | as BF lists | the money read-back and money text |
| BF-104 | Show "Not set" where a date is missing | as BF lists | the date field (3.5) |
| BF-08 · BF-129 | Re-issuing a voucher · one-click "Send to vendors now" | as BF lists | the "irreversible" confirmation level (3.16) |
| BF-136 | Any field that would become required | as BF lists | field validation (3.3) |
| BF-68 | Drafts for edits of saved quotations | as BF lists | KP-001's restyle stays as is meanwhile |

Kept as they are, without a new question: BF-33 (no zero-price bookings), BF-39 (date limits), BF-115 (time zones), BF-108 (connection banner timing), KP-009 (the language gate).

---

## 8. What each design skill changed in this draft

- **interface-design.** Started from the person and the task (an agent between WhatsApp calls, an accountant at month end) and the product's own world (navy night, boarding-pass ice blue, voucher paper, ink stamps), which produced the signature reference chip and the role names. It made me name and reject three template defaults (accent everywhere, shouting capitals, floating icon-number tiles), commit to **one** depth strategy (borders on the page, shadows above it), use four text levels, give controls their own border token, and write every state for every part.
- **web-typography.** Split the two fonts by job: "type for a moment" (Montserrat: titles, buttons, headings, figures, numbers) and "type to live with" (Nunito: body, cells, labels). Gave every style an explicit line height, a 520 px reading width for messages, and the rule of changing at most two levers between neighbouring levels. Its 16 px body minimum is deliberately not followed on desktop (a dense console at 14 px, the size the code already votes for, DS1 §9.1), but is followed for typed text on phones.
- **make-interfaces-feel-better.** Tabular numbers led me to measure the bundled fonts, which settled the money face (Nunito digits are already fixed-width; Montserrat needs `tnum`). Also: the concentric corner rule, 44 px targets on phones and 40 px on desktop, outline icons with a filled active state, the 97% press, and "every animated change also has a static cue".
- **microinteractions.** Treated each action as trigger, rules, feedback: the money field's read-back line is feedback before the rule bites; the pressed button carries the loading state; feedback is scaled to the event (a tick on the copy icon, not a toast); modes are visible (select mode on phone cards); Undo is offered only where the rule allows it.
- **emil-design-eng.** Decided motion by frequency: nothing animates on keyboard actions, section changes, re-sorts or numbers; custom strong ease-out curves; exits faster than entrances; menus grow from their trigger and never from zero; no delay on neighbouring tooltips; toast timers pause on hover and on a hidden tab; reduced motion means gentler, not none.
- **ui-refactor.** Systems before screens: limited choices (four widths, three corner sizes, nine type sizes, one ruler); de-emphasise to emphasise (KPI labels quiet, figures strong; labels as supporting content); red only where the destructive action is the primary one (the confirm dialog), a quiet red link elsewhere; colour never alone; blue-tinted neutrals kept from today's palette.
