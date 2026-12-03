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

**Decisions you need to make** (full list in section 7): BF-18, BF-19 and BF-20 (how money and percentage boxes read what is typed); BF-88, BF-84, BF-89, BF-111, BF-94 and BF-144 (status colours, tile counts, brackets on balances); and four new ones raised here: D2-Q1 finish dark mode (recommended) or drop the switch, D2-Q2 where the new colours are declared so the contrast check measures them, D2-Q3 a size budget for the console's own part, D2-Q4 three small extensions to the build checks so they can see the new parts.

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

1. **Ice blue #0E7BDA is never text below 24 px and never the background of white text** (4.32:1 on white, 3.98:1 on the page, white on it 4.32:1; GR §1.4). Its jobs: the focus ring, the selected-row edge, the selected KPI segment and tab underline, progress bars, chart series, and icons (icons need 3:1).
2. **Navy #102748 is the colour of action and of the main text.** The one main button per page is a navy fill with white text (14.94:1).
3. **Blue #004577 is the "figure that matters" and the "in progress" status**, and the light end of the navy rail (unchanged).
4. **Links and small interactive text are #0063BE** (today's `gold600`, 5.95:1 on white), the only brand-family blue that passes as small text and is visibly different from navy (DS1 §9.1).
5. **Colour never stands alone.** A status always has a word; an error always has an icon and a sentence (RS principle 4; ui-refactor colour rule).
6. **No new hex in screens.** Screens use role names only; the role layer is the only place a hex value appears (section 6).

**The roles, light and dark.** "Today's token" is the existing value the role aliases, so most roles change no pixel and are already measured by `check_contrast`. "New" marks the ten values that do not exist today.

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

**Resolves:** G01-P34 (8 and 8.5 px in the shell, G01-S17), G05-P11 (8.5 px status pills, G05-S3), G06-P29 (G05-S25), G10-P60 (G10-S25), G07-P81 (9.5 px channel names, G07-S18), G14-P14 (9 px permission headings, G14-S6), G02-P21 (G02-S2), G02-P6 (32 px KPI figure truncating, G02-S11), and DS2 gap 5 (375 hand-typed sizes).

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

**Resolves:** G03-P25 (the autosave chip that animates trust it has not earned is a wording problem, but its 160 ms literal goes, DS2 §12), DS1 item 20 (motion tokens unused, `AppMotion.reduced` trap), DS2 §12 (16 literal durations in the console).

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
